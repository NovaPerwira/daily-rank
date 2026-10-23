-- Financial Freedom Journey (P0) — server tables for data the app currently keeps on-device
-- (feature/journey/Journey.kt → JourneyStore). Run with `supabase db push` or in the SQL editor.
-- Every table is owned by one user and isolated with row-level security.

-- ── Financial freedom profile (onboarding steps 2–5) ───────────────────────
create table if not exists public.financial_freedom_profiles (
  user_id            uuid primary key references auth.users (id) on delete cascade,
  main_goal          text,
  monthly_income     numeric(18, 2) not null default 0 check (monthly_income >= 0),
  income_type        text not null default 'salary' check (income_type in ('salary', 'freelance', 'business', 'mixed')),
  payday             smallint not null default 25 check (payday between 1 and 31),
  balance            numeric(18, 2) not null default 0 check (balance >= 0),
  savings            numeric(18, 2) not null default 0 check (savings >= 0),
  investments        numeric(18, 2) not null default 0 check (investments >= 0),
  debt               numeric(18, 2) not null default 0 check (debt >= 0),
  essential_expense  numeric(18, 2) not null default 0 check (essential_expense >= 0),
  passive_income     numeric(18, 2) not null default 0 check (passive_income >= 0),
  expected_return    numeric(5, 2) not null default 7 check (expected_return between -50 and 50),
  inflation          numeric(5, 2) not null default 3 check (inflation between -20 and 50),
  withdrawal_rate    numeric(5, 2) not null default 4 check (withdrawal_rate > 0 and withdrawal_rate <= 20),
  dream              text check (char_length(dream) <= 500),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

-- ── Savings goals + contributions ──────────────────────────────────────────
create table if not exists public.financial_goals (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users (id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 80),
  emoji       text not null default '🎯',
  target      numeric(18, 2) not null check (target > 0),
  deadline    date,
  achieved_at timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists financial_goals_user_idx on public.financial_goals (user_id);

create table if not exists public.goal_contributions (
  id         uuid primary key default gen_random_uuid(),
  goal_id    uuid not null references public.financial_goals (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  amount     numeric(18, 2) not null check (amount > 0),
  created_at timestamptz not null default now()
);
create index if not exists goal_contributions_goal_idx on public.goal_contributions (goal_id);
create index if not exists goal_contributions_user_idx on public.goal_contributions (user_id);

-- ── Budgets per category per month ─────────────────────────────────────────
create table if not exists public.budgets (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  category   text not null,
  period     char(7) not null check (period ~ '^\d{4}-\d{2}$'), -- 'YYYY-MM'
  amount     numeric(18, 2) not null check (amount > 0),
  created_at timestamptz not null default now(),
  unique (user_id, category, period)
);
create index if not exists budgets_user_period_idx on public.budgets (user_id, period);

-- ── Monthly financial health snapshots (compare with yourself, not others) ─
create table if not exists public.financial_health_scores (
  user_id    uuid not null references auth.users (id) on delete cascade,
  period     char(7) not null check (period ~ '^\d{4}-\d{2}$'),
  total      smallint not null check (total between 0 and 100),
  spending   smallint not null check (spending between 0 and 100),
  saving     smallint not null check (saving between 0 and 100),
  emergency  smallint not null check (emergency between 0 and 100),
  debt       smallint not null check (debt between 0 and 100),
  investing  smallint not null check (investing between 0 and 100),
  created_at timestamptz not null default now(),
  primary key (user_id, period)
);

-- ── XP ledger: every reward has a unique key so it is paid only once ───────
create table if not exists public.xp_transactions (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  reward_key text not null,               -- e.g. 'daily:2026-10-08:track', 'ach:first_step'
  xp         integer not null check (xp >= 0 and xp <= 5000),
  created_at timestamptz not null default now(),
  unique (user_id, reward_key)
);
create index if not exists xp_transactions_user_idx on public.xp_transactions (user_id, created_at desc);

-- ── Daily check-ins (streak) ───────────────────────────────────────────────
create table if not exists public.financial_check_ins (
  user_id    uuid not null references auth.users (id) on delete cascade,
  day        date not null,
  created_at timestamptz not null default now(),
  primary key (user_id, day)
);

-- ── updated_at maintenance ─────────────────────────────────────────────────
create or replace function public.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists financial_freedom_profiles_touch on public.financial_freedom_profiles;
create trigger financial_freedom_profiles_touch before update on public.financial_freedom_profiles
  for each row execute function public.touch_updated_at();
drop trigger if exists financial_goals_touch on public.financial_goals;
create trigger financial_goals_touch before update on public.financial_goals
  for each row execute function public.touch_updated_at();

-- ── Row-level security: each user can only see and change their own rows ──
do $$
declare t text;
begin
  foreach t in array array[
    'financial_freedom_profiles', 'financial_goals', 'goal_contributions', 'budgets',
    'financial_health_scores', 'xp_transactions', 'financial_check_ins'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_owner_select', t);
    execute format('drop policy if exists %I on public.%I', t || '_owner_insert', t);
    execute format('drop policy if exists %I on public.%I', t || '_owner_update', t);
    execute format('drop policy if exists %I on public.%I', t || '_owner_delete', t);
    execute format('create policy %I on public.%I for select to authenticated using ((select auth.uid()) = user_id)', t || '_owner_select', t);
    execute format('create policy %I on public.%I for insert to authenticated with check ((select auth.uid()) = user_id)', t || '_owner_insert', t);
    execute format('create policy %I on public.%I for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)', t || '_owner_update', t);
    execute format('create policy %I on public.%I for delete to authenticated using ((select auth.uid()) = user_id)', t || '_owner_delete', t);
  end loop;
end;
$$;

-- XP rows are append-only from the client: no updates or deletes.
drop policy if exists xp_transactions_owner_update on public.xp_transactions;
drop policy if exists xp_transactions_owner_delete on public.xp_transactions;

-- A contribution must point at one of the caller's own goals.
drop policy if exists goal_contributions_owner_insert on public.goal_contributions;
create policy goal_contributions_owner_insert on public.goal_contributions for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.financial_goals g where g.id = goal_id and g.user_id = (select auth.uid()))
  );

-- ── P1: debts, investments, recurring transactions, net worth history ──────
create table if not exists public.debts (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null references auth.users (id) on delete cascade,
  name            text not null check (char_length(name) between 1 and 80),
  total           numeric(18, 2) not null check (total > 0),
  remaining       numeric(18, 2) not null check (remaining >= 0),
  interest        numeric(6, 2) not null default 0 check (interest between 0 and 200),
  monthly_payment numeric(18, 2) not null default 0 check (monthly_payment >= 0),
  due_day         smallint check (due_day between 1 and 31),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index if not exists debts_user_idx on public.debts (user_id);

create table if not exists public.debt_payments (
  id         uuid primary key default gen_random_uuid(),
  debt_id    uuid not null references public.debts (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  amount     numeric(18, 2) not null check (amount > 0),
  remaining  numeric(18, 2) not null check (remaining >= 0),
  paid_on    date not null default current_date
);
create index if not exists debt_payments_debt_idx on public.debt_payments (debt_id);

create table if not exists public.investments (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references auth.users (id) on delete cascade,
  name          text not null check (char_length(name) between 1 and 60),
  asset_type    text not null check (asset_type in ('stock', 'crypto', 'gold', 'fund', 'other')),
  quantity      numeric(24, 8) not null check (quantity > 0),
  avg_price     numeric(18, 2) not null check (avg_price >= 0),
  current_price numeric(18, 2) not null check (current_price >= 0),
  updated_at    timestamptz not null default now()
);
create index if not exists investments_user_idx on public.investments (user_id);

create table if not exists public.recurring_transactions (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users (id) on delete cascade,
  type         text not null check (type in ('income', 'expense')),
  amount       numeric(18, 2) not null check (amount > 0),
  category     text not null,
  note         text check (char_length(note) <= 300),
  account_id   text,
  day_of_month smallint not null check (day_of_month between 1 and 31),
  starts_on    date not null,
  last_run     date
);
create index if not exists recurring_transactions_user_idx on public.recurring_transactions (user_id);

create table if not exists public.net_worth_snapshots (
  user_id     uuid not null references auth.users (id) on delete cascade,
  period      char(7) not null check (period ~ '^\d{4}-\d{2}$'),
  assets      numeric(18, 2) not null,
  liabilities numeric(18, 2) not null,
  created_at  timestamptz not null default now(),
  primary key (user_id, period)
);

drop trigger if exists debts_touch on public.debts;
create trigger debts_touch before update on public.debts for each row execute function public.touch_updated_at();

do $$
declare t text;
begin
  foreach t in array array['debts', 'debt_payments', 'investments', 'recurring_transactions', 'net_worth_snapshots'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_owner_all', t);
    execute format(
      'create policy %I on public.%I for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)',
      t || '_owner_all', t
    );
  end loop;
end;
$$;

-- ── Data API access ────────────────────────────────────────────────────────
-- Tables created in SQL are not always exposed to the Data API automatically. Only signed-in users
-- get access (RLS above still limits them to their own rows); anonymous visitors get none.
revoke all on table
  public.financial_freedom_profiles, public.financial_goals, public.goal_contributions, public.budgets,
  public.financial_health_scores, public.xp_transactions, public.financial_check_ins, public.debts,
  public.debt_payments, public.investments, public.recurring_transactions, public.net_worth_snapshots
from anon;

grant select, insert, update, delete on table
  public.financial_freedom_profiles, public.financial_goals, public.goal_contributions, public.budgets,
  public.financial_health_scores, public.financial_check_ins, public.debts, public.debt_payments,
  public.investments, public.recurring_transactions, public.net_worth_snapshots
to authenticated;

-- The XP ledger is append-only for clients.
revoke update, delete, truncate on table public.xp_transactions from authenticated;
grant select, insert on table public.xp_transactions to authenticated;

-- A debt payment must belong to one of the caller's own debts.
drop policy if exists debt_payments_owner_all on public.debt_payments;
drop policy if exists debt_payments_owner_select on public.debt_payments;
drop policy if exists debt_payments_owner_insert on public.debt_payments;
drop policy if exists debt_payments_owner_delete on public.debt_payments;
drop policy if exists debt_payments_owner_update on public.debt_payments;
create policy debt_payments_owner_select on public.debt_payments for select to authenticated
  using ((select auth.uid()) = user_id);
create policy debt_payments_owner_insert on public.debt_payments for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and exists (select 1 from public.debts d where d.id = debt_id and d.user_id = (select auth.uid()))
  );
create policy debt_payments_owner_delete on public.debt_payments for delete to authenticated
  using ((select auth.uid()) = user_id);
create policy debt_payments_owner_update on public.debt_payments for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
