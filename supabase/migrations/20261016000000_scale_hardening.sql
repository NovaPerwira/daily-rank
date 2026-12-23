-- Scale hardening for thousands of users. ADDITIVE and re-runnable. Not applied to any Supabase project.
-- Rollback: supabase/rollbacks/20261016000000_scale_hardening.down.sql
-- Rationale and numbers: architecture/scale-and-reliability.md
--
-- 1. Indexes on user_id for tables that had none (row-level security filters by user_id, and deleting an account
--    cascades through every one of these tables; without an index each cascade scans the whole table).
-- 2. RLS policies rewritten from `user_id = auth.uid()` to `user_id = (select auth.uid())` so Postgres evaluates
--    auth.uid() once per statement instead of once per row. Same meaning, same access.
-- 3. Leaderboard: no-op writes are skipped (every XP event used to rewrite the row even when nothing changed), the table
--    leaves the Realtime publication (every change was pushed to every connected client, which then re-queried the top 100:
--    N clients x M events), and a rank function answers "where am I" without loading the board.
-- 4. monthly_cashflow(): the server-computed income / expense / savings rate of financial-data-model.md section 12
--    (formula fv1), so a client no longer needs every transaction ever recorded to show the month.
-- 5. SECURITY FIX: seed_daily_financial_todos(p_user_id) was SECURITY DEFINER, trusted the user id the caller passed,
--    had no fixed search_path and was executable by everyone (anon included). It now only acts for the caller.

begin;

-- ── 1. Missing indexes ─────────────────────────────────────────────────────────────────────────────────
create index if not exists career_entries_user_idx   on public.career_entries   (user_id);
create index if not exists knowledge_entries_user_idx on public.knowledge_entries (user_id);
create index if not exists health_entries_user_date_idx on public.health_entries (user_id, date desc);
create index if not exists achievements_user_idx     on public.achievements     (user_id);
create index if not exists quests_user_date_idx      on public.quests           (user_id, date desc);
create index if not exists finance_reward_events_user_time_idx on public.finance_reward_events (user_id, created_at desc);

-- ── 2. RLS: evaluate auth.uid() once per statement ─────────────────────────────────────────────────────
drop policy if exists finance_plan_owner on public.finance_plans;
create policy finance_plan_owner on public.finance_plans for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists finance_reward_owner on public.finance_reward_events;
create policy finance_reward_owner on public.finance_reward_events for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists web3_wallet_owner_read on public.web3_wallets;
create policy web3_wallet_owner_read on public.web3_wallets for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists web3_wallet_owner_toggle on public.web3_wallets;
create policy web3_wallet_owner_toggle on public.web3_wallets for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

drop policy if exists web3_activity_owner on public.web3_activity;
create policy web3_activity_owner on public.web3_activity for select to authenticated
  using (user_id = (select auth.uid()));

-- ── 3. Leaderboard ─────────────────────────────────────────────────────────────────────────────────────
-- Same function as 202609120001_leaderboard.sql, except the upsert only writes when something visible changed.
create or replace function public.sync_leaderboard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.leaderboard_entries(id, display_name, anonymous, total_xp)
  select p.leaderboard_id,
    case when p.leaderboard_anonymous then 'Anonim' else p.username end,
    p.leaderboard_anonymous,
    coalesce(s.financial_xp::bigint + s.career_xp + s.habit_xp + s.knowledge_xp + s.health_xp, 0)
  from public.profiles p left join public.user_stats s on s.user_id = p.user_id
  where p.user_id = case when TG_OP = 'DELETE' then OLD.user_id else NEW.user_id end
  on conflict (id) do update set display_name = excluded.display_name,
    anonymous = excluded.anonymous, total_xp = excluded.total_xp
  where (public.leaderboard_entries.display_name, public.leaderboard_entries.anonymous, public.leaderboard_entries.total_xp)
        is distinct from (excluded.display_name, excluded.anonymous, excluded.total_xp);
  return null;
end;
$$;
revoke all on function public.sync_leaderboard() from public, anon, authenticated;

-- Stop pushing every leaderboard change to every connected client. Clients read the top list on open / on refresh.
do $$
begin
  if exists (select 1 from pg_publication_tables
             where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'leaderboard_entries') then
    alter publication supabase_realtime drop table public.leaderboard_entries;
  end if;
end $$;

-- The caller's own place on the board: {rank, total_xp, players}. One index range count, no list transferred.
create or replace function public.leaderboard_my_rank()
returns table (rank bigint, total_xp bigint, players bigint)
language sql stable security invoker set search_path = public, pg_temp as $$
  with me as (
    select e.total_xp
    from public.leaderboard_entries e
    join public.profiles p on p.leaderboard_id = e.id
    where p.user_id = (select auth.uid())
  )
  select 1 + (select count(*) from public.leaderboard_entries x where x.total_xp > me.total_xp),
         me.total_xp,
         (select count(*) from public.leaderboard_entries)
  from me;
$$;
revoke all on function public.leaderboard_my_rank() from public, anon;
grant execute on function public.leaderboard_my_rank() to authenticated;

-- ── 4. Server-computed month summary (personal lens, formula fv1) ──────────────────────────────────────
-- Only rows of the new ledger model (kind is not null) are summed. Legacy rows (kind is null) are NOT guessed:
-- they are counted in `legacy_rows` so the client knows the figure is partial until the M3 backfill has run.
--   income  = received income legs                       (a reversal of income reduces it)
--   expense = expense legs - refunds                      (a reversal of an expense reduces it; of a refund raises it)
--   transfers and adjustments are never income or expense; voided rows are excluded; non-personal scopes are excluded.
--   savings_rate = (income - expense) / income, null when income is 0 (never 0 or infinity).
create or replace function public.monthly_cashflow(p_month date)
returns jsonb
language sql stable security invoker set search_path = public, pg_temp as $$
  with b as (
    select date_trunc('month', p_month)::date as m0,
           (date_trunc('month', p_month) + interval '1 month')::date as m1
  ), t as (
    select x.kind, x.amount, o.kind as orig_kind
    from public.transactions x
    cross join b
    left join public.accounts a on a.id = x.account_id and a.user_id = x.user_id
    left join public.transactions o on o.id = x.reverses_id and o.user_id = x.user_id
    where x.user_id = (select auth.uid())
      and x.status = 'posted'
      and x.date >= b.m0 and x.date < b.m1
      and (x.kind is null or a.scope = 'personal')
  ), s as (
    select
      coalesce(sum(case when kind = 'income' then amount
                        when kind = 'reversal' and orig_kind = 'income' then -amount end), 0) as income,
      coalesce(sum(case when kind = 'expense' then amount
                        when kind = 'refund' then -amount
                        when kind = 'reversal' and orig_kind = 'expense' then -amount
                        when kind = 'reversal' and orig_kind = 'refund' then amount end), 0) as expense,
      count(*) filter (where kind is null)     as legacy_rows,
      count(*) filter (where kind is not null) as ledger_rows
    from t
  )
  select jsonb_build_object(
    'formula_version', 'fv1',
    'month',           b.m0,
    'income',          s.income,
    'expense',         s.expense,
    'net_saving',      s.income - s.expense,
    'savings_rate',    case when s.income > 0 then round((s.income - s.expense) / s.income, 6) end,
    'ledger_rows',     s.ledger_rows,
    'legacy_rows',     s.legacy_rows,
    'complete',        s.legacy_rows = 0
  )
  from s cross join b
  where p_month is not null;
$$;
revoke all on function public.monthly_cashflow(date) from public, anon;
grant execute on function public.monthly_cashflow(date) to authenticated;

-- ── 5. seed_daily_financial_todos: act only for the caller ─────────────────────────────────────────────
-- Same signature and same effect for a legitimate call (the app passes its own id), so existing clients keep working.
create or replace function public.seed_daily_financial_todos(p_user_id uuid)
returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  today date := current_date;
begin
  if (select auth.uid()) is null or p_user_id is distinct from (select auth.uid()) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  -- Do not seed twice for the same day.
  if exists (select 1 from public.financial_todos
             where user_id = p_user_id and todo_type = 'preset' and todo_date = today) then
    return;
  end if;
  insert into public.financial_todos (user_id, title, description, icon, points, todo_type, preset_id, todo_date) values
    (p_user_id, 'Catat pengeluaran hari ini',    'Track setiap rupiah yang keluar',          '📝', 50,  'preset', 'todo-f1', today),
    (p_user_id, 'Review saldo rekening tabungan', 'Cek apakah sesuai target bulan ini',       '🏦', 30,  'preset', 'todo-f2', today),
    (p_user_id, 'Pelajari satu konsep investasi', 'Saham, reksa dana, atau crypto 15 menit',  '📚', 40,  'preset', 'todo-f3', today),
    (p_user_id, 'Hindari pembelian impulsif',     'Tahan diri dari 1 keinginan hari ini',     '🛑', 60,  'preset', 'todo-f4', today),
    (p_user_id, 'Update net worth tracker',       'Input data keuangan terkini kamu',         '💰', 100, 'preset', 'todo-f5', today);
end;
$$;
revoke all on function public.seed_daily_financial_todos(uuid) from public, anon;
grant execute on function public.seed_daily_financial_todos(uuid) to authenticated;

commit;
