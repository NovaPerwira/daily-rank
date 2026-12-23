-- Rollback for 20261016000000_scale_hardening.sql. Loses no data: it only removes indexes/functions and restores the
-- previous policy text, leaderboard trigger function and Realtime membership.

begin;

drop function if exists public.monthly_cashflow(date);
drop function if exists public.leaderboard_my_rank();

-- Original sync_leaderboard (202609120001_leaderboard.sql): always writes, even when nothing changed.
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
    anonymous = excluded.anonymous, total_xp = excluded.total_xp;
  return null;
end;
$$;
revoke all on function public.sync_leaderboard() from public, anon, authenticated;

do $$
begin
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'leaderboard_entries') then
    alter publication supabase_realtime add table public.leaderboard_entries;
  end if;
end $$;

-- Original policies (bare auth.uid()).
drop policy if exists finance_plan_owner on public.finance_plans;
create policy finance_plan_owner on public.finance_plans for select to authenticated using (user_id = auth.uid());
drop policy if exists finance_reward_owner on public.finance_reward_events;
create policy finance_reward_owner on public.finance_reward_events for select to authenticated using (user_id = auth.uid());
drop policy if exists web3_wallet_owner_read on public.web3_wallets;
create policy web3_wallet_owner_read on public.web3_wallets for select to authenticated using (user_id = auth.uid());
drop policy if exists web3_wallet_owner_toggle on public.web3_wallets;
create policy web3_wallet_owner_toggle on public.web3_wallets for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists web3_activity_owner on public.web3_activity;
create policy web3_activity_owner on public.web3_activity for select to authenticated using (user_id = auth.uid());

-- WARNING: this puts back the ORIGINAL seed_daily_financial_todos, which trusts the caller-supplied user id and is
-- executable by everyone. Roll back only if you must; re-apply the migration as soon as possible.
create or replace function public.seed_daily_financial_todos(p_user_id uuid)
returns void as $$
declare
  today date := current_date;
begin
  if exists (select 1 from public.financial_todos where user_id = p_user_id and todo_type = 'preset' and todo_date = today) then
    return;
  end if;
  insert into public.financial_todos (user_id, title, description, icon, points, todo_type, preset_id, todo_date) values
    (p_user_id, 'Catat pengeluaran hari ini',    'Track setiap rupiah yang keluar',          '📝', 50,  'preset', 'todo-f1', today),
    (p_user_id, 'Review saldo rekening tabungan', 'Cek apakah sesuai target bulan ini',       '🏦', 30,  'preset', 'todo-f2', today),
    (p_user_id, 'Pelajari satu konsep investasi', 'Saham, reksa dana, atau crypto 15 menit',  '📚', 40,  'preset', 'todo-f3', today),
    (p_user_id, 'Hindari pembelian impulsif',     'Tahan diri dari 1 keinginan hari ini',     '🛑', 60,  'preset', 'todo-f4', today),
    (p_user_id, 'Update net worth tracker',       'Input data keuangan terkini kamu',         '💰', 100, 'preset', 'todo-f5', today);
end;
$$ language plpgsql security definer;
grant execute on function public.seed_daily_financial_todos(uuid) to public;

drop index if exists public.career_entries_user_idx;
drop index if exists public.knowledge_entries_user_idx;
drop index if exists public.health_entries_user_date_idx;
drop index if exists public.achievements_user_idx;
drop index if exists public.quests_user_date_idx;
drop index if exists public.finance_reward_events_user_time_idx;

commit;
