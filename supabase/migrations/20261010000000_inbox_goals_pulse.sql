-- Transaction Inbox, import status/source data, goal withdrawals, AI quota, and a transactions RLS fix.
-- Builds on: public.transactions (Flutter migrations.sql), 20261008000000_financial_journey.sql,
-- 20261009000000_transaction_import.sql. Safe to re-run.

-- Run order: 20261008000000 → 20261009000000 → this file. Parts that need tables from the earlier
-- files are skipped with a NOTICE if those files have not been run yet (run them, then re-run this).

-- Shared trigger function (also defined in 20261008000000; repeated so this file stands alone).
create or replace function public.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ── 1. Security fix: UPDATE on transactions must not move a row to another user ──
drop policy if exists "transactions_update_own" on public.transactions;
create policy "transactions_update_own" on public.transactions for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- ── 2. Transaction Inbox: extracted rows that are not (yet) transactions ────
-- Nothing extracted is silently dropped: uncertain, postponed and skipped rows live here
-- until the user imports or explicitly discards them.
create table if not exists public.transaction_inbox (
  id          uuid primary key,                  -- deterministic id of the extracted row
  user_id     uuid not null references auth.users (id) on delete cascade,
  batch_id    uuid,
  status      text not null default 'pending' check (status in ('pending', 'postponed', 'discarded')),
  payload     jsonb not null,                    -- normalized fields (date, amount, kind, category, …)
  raw         text check (char_length(raw) <= 1000), -- original source line, for troubleshooting
  source_file text check (char_length(source_file) <= 200),
  reasons     text[] not null default '{}',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists transaction_inbox_user_status_idx on public.transaction_inbox (user_id, status, created_at desc);

drop trigger if exists transaction_inbox_touch on public.transaction_inbox;
create trigger transaction_inbox_touch before update on public.transaction_inbox
  for each row execute function public.touch_updated_at();

-- ── 3. Import history: status, error details and preserved source lines ────
do $$
begin
  if to_regclass('public.import_batches') is null then
    raise notice 'public.import_batches not found: run 20261009000000_transaction_import.sql first, then re-run this file';
    return;
  end if;
  alter table public.import_batches add column if not exists status text not null default 'completed';
  alter table public.import_batches add column if not exists source_kind text;
  alter table public.import_batches add column if not exists rows_found integer not null default 0;
  alter table public.import_batches add column if not exists sent_to_inbox integer not null default 0;
  alter table public.import_batches add column if not exists issues jsonb not null default '[]';
  alter table public.import_batches add column if not exists sources jsonb not null default '{}'; -- tx id → original line
  if not exists (select 1 from pg_constraint where conname = 'import_batches_status_known') then
    alter table public.import_batches add constraint import_batches_status_known check (status in ('completed', 'partial', 'failed'));
  end if;
end;
$$;

-- ── 4. Goals: linked account and transparent withdrawals ───────────────────
do $$
begin
  if to_regclass('public.financial_goals') is null or to_regclass('public.goal_contributions') is null then
    raise notice 'goal tables not found: run 20261008000000_financial_journey.sql first, then re-run this file';
    return;
  end if;
  alter table public.financial_goals add column if not exists account_id text;
  alter table public.goal_contributions add column if not exists kind text not null default 'deposit';
  alter table public.goal_contributions add column if not exists note text;
  if not exists (select 1 from pg_constraint where conname = 'goal_contributions_kind_known') then
    alter table public.goal_contributions add constraint goal_contributions_kind_known check (kind in ('deposit', 'withdraw'));
  end if;
end;
$$;

-- ── 5. Reviewed days (Catch-up: "nothing to record that day" is a valid answer) ─
-- Reuses financial_check_ins (one row per user per day the user confirmed their records).

-- ── 6. AI usage quota for the ai-proxy Edge Function (server-side rate limit) ─
create table if not exists public.ai_usage (
  user_id uuid not null references auth.users (id) on delete cascade,
  day     date not null default current_date,
  calls   integer not null default 0,
  primary key (user_id, day)
);

-- ── RLS + grants for the new tables ────────────────────────────────────────
do $$
declare t text;
begin
  foreach t in array array['transaction_inbox'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_owner_all', t);
    execute format(
      'create policy %I on public.%I for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)',
      t || '_owner_all', t
    );
  end loop;
end;
$$;
revoke all on table public.transaction_inbox from anon;
grant select, insert, update, delete on table public.transaction_inbox to authenticated;

-- ai_usage is written only by the Edge Function (service role); users may read their own quota.
alter table public.ai_usage enable row level security;
drop policy if exists ai_usage_owner_select on public.ai_usage;
create policy ai_usage_owner_select on public.ai_usage for select to authenticated using ((select auth.uid()) = user_id);
revoke all on table public.ai_usage from anon;
revoke insert, update, delete on table public.ai_usage from authenticated;
grant select on table public.ai_usage to authenticated;

-- Atomic quota increment used by ai-proxy (service role only). Returns the new count.
create or replace function public.ai_usage_take(p_user uuid, p_limit integer)
returns integer
language plpgsql
security invoker
set search_path = ''
as $$
declare v integer;
begin
  insert into public.ai_usage (user_id, day, calls) values (p_user, current_date, 1)
  on conflict (user_id, day) do update set calls = public.ai_usage.calls + 1
  returning calls into v;
  if v > p_limit then
    raise exception 'daily AI limit reached' using errcode = 'P0001';
  end if;
  return v;
end;
$$;
revoke all on function public.ai_usage_take(uuid, integer) from public, anon, authenticated;

-- ── 7. Import v2: same atomic insert, plus status, error details and source lines ──
-- The original 3-argument import_transactions stays for older app builds.
create or replace function public.import_transactions_v2(p_batch_id uuid, p_file_name text, p_rows jsonb, p_meta jsonb)
returns setof uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare v_ids uuid[];
begin
  select coalesce(array_agg(x), '{}') into v_ids from public.import_transactions(p_batch_id, p_file_name, p_rows) as x;
  update public.import_batches set
    status        = case when coalesce((p_meta->>'sent_to_inbox')::int, 0) > 0 or jsonb_array_length(coalesce(p_meta->'issues', '[]')) > 0 then 'partial' else 'completed' end,
    source_kind   = left(p_meta->>'source_kind', 40),
    rows_found    = coalesce((p_meta->>'rows_found')::int, 0),
    sent_to_inbox = coalesce((p_meta->>'sent_to_inbox')::int, 0),
    issues        = coalesce(p_meta->'issues', '[]'),
    sources       = coalesce(p_meta->'sources', '{}')
  where id = p_batch_id and user_id = (select auth.uid());
  return query select unnest(v_ids);
end;
$$;
revoke all on function public.import_transactions_v2(uuid, text, jsonb, jsonb) from public, anon;
grant execute on function public.import_transactions_v2(uuid, text, jsonb, jsonb) to authenticated;
