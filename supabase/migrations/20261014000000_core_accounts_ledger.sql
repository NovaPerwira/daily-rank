-- Daily Rank — core accounts and ledger semantics (Phase 3). Safe to re-run. Additive: no existing row is rewritten.
--
-- Implements architecture/financial-data-model.md for the core modules: accounts, income sources, transfers,
-- refunds/reversals, voiding, balances, imports, audit and idempotency.
--
-- Backward compatibility: rows written by the current app (kind IS NULL, account_id IS NULL) keep working
-- exactly as before. New-model rows (kind IS NOT NULL) are bound by the constraints below. A new-model transfer
-- is stored with category 'Transfer' and type expense/income so that the existing client, which recognises
-- transfers by that category, still excludes it from income and spending.
--
-- Rollback: supabase/rollbacks/20261014000000_core_accounts_ledger.down.sql (drops the new objects; the new
-- columns and tables hold data, so take a backup first).

-- ── 0. Shared helper (same definition as earlier migrations) ───────────────
create or replace function public.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ── 1. Accounts ────────────────────────────────────────────────────────────
-- Balance sign convention: asset-positive. A liability account (credit, loan) is negative when money is owed.
create table if not exists public.accounts (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null references auth.users (id) on delete cascade,
  name            text not null check (char_length(btrim(name)) between 1 and 80),
  type            text not null check (type in ('cash', 'bank', 'ewallet', 'savings', 'credit', 'loan', 'investment', 'trading', 'other')),
  scope           text not null default 'personal' check (scope in ('personal', 'business', 'trading')),
  is_liability    boolean generated always as (type in ('credit', 'loan')) stored,
  currency        text not null default 'IDR' check (currency ~ '^[A-Z]{3}$'),
  opening_balance numeric(20, 2) not null default 0,
  opening_date    date not null default current_date check (opening_date between date '1990-01-01' and date '2100-12-31'),
  is_liquid       boolean not null default false,
  is_investable   boolean not null default false,
  legacy_pocket_id text check (legacy_pocket_id is null or char_length(legacy_pocket_id) <= 64), -- device pocket id, for idempotent upload
  archived_at     timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (id, user_id),
  check ((type = 'trading') = (scope = 'trading')),
  check (type not in ('credit', 'loan') or opening_balance <= 0)
);
create unique index if not exists accounts_legacy_pocket_uq on public.accounts (user_id, legacy_pocket_id) where legacy_pocket_id is not null;
create index if not exists accounts_user_idx on public.accounts (user_id) where archived_at is null;

-- ── 2. Income sources ──────────────────────────────────────────────────────
create table if not exists public.income_sources (
  id                      uuid primary key default gen_random_uuid(),
  user_id                 uuid not null references auth.users (id) on delete cascade,
  name                    text not null check (char_length(btrim(name)) between 1 and 80),
  kind                    text not null check (kind in ('salary', 'allowance', 'freelance', 'business_distribution', 'trading_profit', 'investment_income', 'other')),
  continues_without_work  boolean not null default false,
  active                  boolean not null default true,
  created_at              timestamptz not null default now(),
  unique (id, user_id),
  unique (user_id, name)
);

-- ── 3. Import traceability ─────────────────────────────────────────────────
create table if not exists public.import_jobs (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  source_kind    text not null check (source_kind in ('csv', 'xlsx', 'xls', 'pdf', 'paste', 'ocr', 'notification')),
  parser_id      text not null check (char_length(parser_id) between 1 and 60),
  parser_version text not null check (char_length(parser_version) between 1 and 30),
  file_name      text check (file_name is null or char_length(file_name) <= 200),
  file_sha256    text check (file_sha256 is null or file_sha256 ~ '^[0-9a-f]{64}$'),
  storage_path   text check (storage_path is null or char_length(storage_path) <= 300),
  status         text not null default 'uploaded' check (status in ('uploaded', 'parsed', 'in_review', 'confirmed', 'failed', 'undone')),
  rows_total     integer not null default 0 check (rows_total >= 0),
  rows_accepted  integer not null default 0 check (rows_accepted >= 0),
  rows_rejected  integer not null default 0 check (rows_rejected >= 0),
  error_code     text check (error_code is null or char_length(error_code) <= 60),
  created_at     timestamptz not null default now(),
  finished_at    timestamptz,
  unique (id, user_id)
);
create index if not exists import_jobs_user_idx on public.import_jobs (user_id, created_at desc);

create table if not exists public.imported_records (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  import_job_id  uuid not null,
  row_number     integer not null check (row_number >= 1),
  row_hash       text not null check (row_hash ~ '^[0-9a-f]{64}$'),
  status         text not null default 'parsed' check (status in ('parsed', 'duplicate_suspected', 'needs_review', 'rejected', 'accepted')),
  error_code     text check (error_code is null or char_length(error_code) <= 60),
  normalized     jsonb not null default '{}' check (octet_length(normalized::text) <= 8000), -- normalized fields only, never raw file text
  created_at     timestamptz not null default now(),
  unique (id, user_id),
  unique (import_job_id, row_number),
  foreign key (import_job_id, user_id) references public.import_jobs (id, user_id) on delete cascade
);
create index if not exists imported_records_job_idx on public.imported_records (import_job_id, status);
create index if not exists imported_records_hash_idx on public.imported_records (user_id, row_hash);

-- ── 4. Transactions: new columns (all nullable or defaulted; legacy rows unaffected) ──
alter table public.transactions
  add column if not exists account_id        uuid,
  add column if not exists kind              text,
  add column if not exists status            text not null default 'posted',
  add column if not exists currency          text not null default 'IDR',
  add column if not exists transfer_group_id uuid,
  add column if not exists reverses_id       uuid,
  add column if not exists income_source_id  uuid,
  add column if not exists import_record_id  uuid,
  add column if not exists fx_rate           numeric(20, 8),
  add column if not exists fx_rate_date      date,
  add column if not exists fx_source         text,
  add column if not exists revision          integer not null default 1,
  add column if not exists updated_at        timestamptz not null default now(),
  add column if not exists voided_at         timestamptz;

create unique index if not exists transactions_id_user_uq on public.transactions (id, user_id);
create unique index if not exists transactions_import_record_uq on public.transactions (import_record_id) where import_record_id is not null;
create index if not exists transactions_account_date_idx on public.transactions (user_id, account_id, date) where status = 'posted';
create index if not exists transactions_transfer_idx on public.transactions (transfer_group_id) where transfer_group_id is not null;
create index if not exists transactions_reverses_idx on public.transactions (reverses_id) where reverses_id is not null;
create index if not exists transactions_income_source_idx on public.transactions (income_source_id) where income_source_id is not null;

-- Constraints are added NOT VALID, then validated. Every legacy row satisfies them (new columns are null/default).
do $$
declare
  c record;
begin
  for c in
    select * from (values
      ('transactions_account_owner_fk', 'foreign key (account_id, user_id) references public.accounts (id, user_id)'),
      ('transactions_reverses_owner_fk', 'foreign key (reverses_id, user_id) references public.transactions (id, user_id)'),
      ('transactions_income_source_owner_fk', 'foreign key (income_source_id, user_id) references public.income_sources (id, user_id)'),
      ('transactions_import_record_owner_fk', 'foreign key (import_record_id, user_id) references public.imported_records (id, user_id)'),
      ('transactions_kind_known', 'check (kind is null or kind in (''income'', ''expense'', ''transfer'', ''refund'', ''reversal'', ''adjustment''))'),
      ('transactions_status_known', 'check (status in (''posted'', ''voided''))'),
      ('transactions_currency_format', 'check (currency ~ ''^[A-Z]{3}$'')'),
      ('transactions_kind_needs_account', 'check (kind is null or account_id is not null)'),
      ('transactions_account_type_ok', 'check (account_id is null or type in (''income'', ''expense''))'),
      ('transactions_kind_amount_positive', 'check (kind is null or (amount > 0 and amount < 10000000000000 and amount = round(amount, 2)))'),
      ('transactions_transfer_shape', 'check ((kind = ''transfer'') = (transfer_group_id is not null))'),
      ('transactions_link_shape', 'check ((kind in (''refund'', ''reversal'')) = (reverses_id is not null))'),
      ('transactions_void_shape', 'check ((status = ''voided'') = (voided_at is not null))'),
      ('transactions_fx_shape', 'check ((fx_rate is null) = (fx_rate_date is null) and (fx_rate is null or fx_rate > 0))'),
      ('transactions_income_source_shape', 'check (income_source_id is null or (type = ''income'' and kind = ''income''))')
    ) as t(name, def)
  loop
    if not exists (select 1 from pg_constraint where conname = c.name and conrelid = 'public.transactions'::regclass) then
      execute format('alter table public.transactions add constraint %I %s not valid', c.name, c.def);
    end if;
  end loop;
  for c in
    select conname from pg_constraint
    where conrelid = 'public.transactions'::regclass and not convalidated
      and conname in ('transactions_account_owner_fk', 'transactions_reverses_owner_fk', 'transactions_income_source_owner_fk',
                      'transactions_import_record_owner_fk', 'transactions_kind_known', 'transactions_status_known',
                      'transactions_currency_format', 'transactions_kind_needs_account', 'transactions_account_type_ok',
                      'transactions_kind_amount_positive', 'transactions_transfer_shape', 'transactions_link_shape',
                      'transactions_void_shape', 'transactions_fx_shape', 'transactions_income_source_shape')
  loop
    execute format('alter table public.transactions validate constraint %I', c.conname);
  end loop;
end;
$$;

-- ── 5. Reconciliation snapshots, audit trail, idempotency ──────────────────
create table if not exists public.balance_snapshots (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users (id) on delete cascade,
  account_id  uuid not null,
  as_of       date not null check (as_of between date '1990-01-01' and date '2100-12-31'),
  balance     numeric(20, 2) not null,
  source      text not null default 'user' check (source in ('user', 'import')),
  created_at  timestamptz not null default now(),
  unique (account_id, as_of),
  foreign key (account_id, user_id) references public.accounts (id, user_id) on delete cascade
);

-- Written only by triggers. Holds normalized values (no notes, no raw text). Retention: see database/schema.md.
create table if not exists public.audit_logs (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  entity     text not null check (entity in ('transaction', 'account')),
  entity_id  uuid not null,
  action     text not null check (action in ('created', 'updated', 'voided')),
  revision   integer,
  detail     jsonb not null default '{}',
  at         timestamptz not null default now()
);
create index if not exists audit_logs_user_idx on public.audit_logs (user_id, at desc);
create index if not exists audit_logs_entity_idx on public.audit_logs (entity, entity_id);

create table if not exists public.idempotency_keys (
  user_id       uuid not null references auth.users (id) on delete cascade,
  key           uuid not null,
  operation     text not null check (char_length(operation) <= 40),
  request_hash  text not null,
  response      jsonb,
  created_at    timestamptz not null default now(),
  primary key (user_id, key)
);
create index if not exists idempotency_keys_age_idx on public.idempotency_keys (created_at);

-- ── 6. Row level security and grants ───────────────────────────────────────
do $$
declare t text;
begin
  foreach t in array array['accounts', 'income_sources', 'import_jobs', 'imported_records', 'balance_snapshots', 'audit_logs', 'idempotency_keys'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
  end loop;

  -- Full owner access (select/insert/update/delete) on user-managed tables.
  foreach t in array array['accounts', 'income_sources', 'import_jobs', 'imported_records', 'balance_snapshots'] loop
    execute format('grant select, insert, update, delete on table public.%I to authenticated', t);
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

-- audit_logs: read-only for the owner. Rows are written by a trigger, never by a client.
grant select on table public.audit_logs to authenticated;
drop policy if exists audit_logs_owner_select on public.audit_logs;
create policy audit_logs_owner_select on public.audit_logs for select to authenticated using ((select auth.uid()) = user_id);

-- idempotency_keys: the caller's own keys, read/insert/update (no delete: a scheduled job expires them).
grant select, insert, update on table public.idempotency_keys to authenticated;
drop policy if exists idempotency_keys_owner_select on public.idempotency_keys;
drop policy if exists idempotency_keys_owner_insert on public.idempotency_keys;
drop policy if exists idempotency_keys_owner_update on public.idempotency_keys;
create policy idempotency_keys_owner_select on public.idempotency_keys for select to authenticated using ((select auth.uid()) = user_id);
create policy idempotency_keys_owner_insert on public.idempotency_keys for insert to authenticated with check ((select auth.uid()) = user_id);
create policy idempotency_keys_owner_update on public.idempotency_keys for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- transactions: tighten DELETE. Legacy rows can still be hard-deleted; new-model rows must be voided
-- (so audit and links stay intact). Cascades from account deletion bypass RLS, so user deletion still works.
drop policy if exists transactions_delete_own on public.transactions;
create policy transactions_delete_own on public.transactions for delete to authenticated
  using ((select auth.uid()) = user_id and kind is null);

-- ── 7. Triggers ────────────────────────────────────────────────────────────
drop trigger if exists accounts_touch on public.accounts;

create or replace function public.accounts_guard() returns trigger
language plpgsql set search_path = '' as $$
begin
  -- Changing what an account is would silently change the meaning of its history.
  if (new.type <> old.type or new.scope <> old.scope or new.currency <> old.currency or new.user_id <> old.user_id)
     and exists (select 1 from public.transactions t where t.account_id = old.id) then
    raise exception 'account type, scope and currency cannot change once it has transactions' using errcode = '23514', detail = 'E_ACCOUNT_LOCKED';
  end if;
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists accounts_guard on public.accounts;
create trigger accounts_guard before update on public.accounts for each row execute function public.accounts_guard();

create or replace function public.transactions_before_write() returns trigger
language plpgsql set search_path = '' as $$
declare
  v_currency text;
begin
  if tg_op = 'UPDATE' then
    if old.kind is not null then
      if new.user_id <> old.user_id or new.kind is distinct from old.kind or new.type <> old.type
         or new.transfer_group_id is distinct from old.transfer_group_id or new.reverses_id is distinct from old.reverses_id
         or new.import_record_id is distinct from old.import_record_id then
        raise exception 'kind, direction, links and owner of a transaction cannot change' using errcode = '23514', detail = 'E_IMMUTABLE';
      end if;
      if old.status = 'voided' then
        raise exception 'a voided transaction cannot be changed' using errcode = '23514', detail = 'E_VOIDED_IMMUTABLE';
      end if;
      if new.status = 'voided' then
        if exists (select 1 from public.transactions r where r.reverses_id = old.id and r.status = 'posted') then
          raise exception 'void the linked refunds/reversals first' using errcode = '23514', detail = 'E_VOID_BLOCKED_BY_LINKS';
        end if;
        new.voided_at := coalesce(new.voided_at, now());
      end if;
    end if;
    new.revision := old.revision + 1;
    new.updated_at := now();
  end if;

  if new.account_id is not null then
    select a.currency into v_currency from public.accounts a where a.id = new.account_id and a.user_id = new.user_id;
    if v_currency is distinct from new.currency then
      raise exception 'transaction currency must equal its account currency' using errcode = '23514', detail = 'E_CURRENCY_MISMATCH';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists transactions_before_write on public.transactions;
create trigger transactions_before_write before insert or update on public.transactions
  for each row execute function public.transactions_before_write();

-- A transfer is exactly two legs. Checked at COMMIT, so both legs can be written in one transaction in any order.
create or replace function public.check_transfer_group() returns trigger
language plpgsql set search_path = '' as $$
declare
  g uuid;
  n int; n_posted int; n_users int; n_accounts int; n_types int; n_scopes int;
begin
  g := case when tg_op = 'DELETE' then old.transfer_group_id else new.transfer_group_id end;
  if g is null then return null; end if;

  select count(*), count(*) filter (where t.status = 'posted'), count(distinct t.user_id), count(distinct t.account_id), count(distinct t.type)
    into n, n_posted, n_users, n_accounts, n_types
  from public.transactions t where t.transfer_group_id = g;

  if n = 0 then return null; end if; -- the whole group is gone (e.g. account deletion)
  if n <> 2 then
    raise exception 'a transfer must have exactly two legs (found %)', n using errcode = '23514', detail = 'E_TRANSFER_INVALID';
  end if;
  if n_posted not in (0, 2) then
    raise exception 'both legs of a transfer must be posted or voided together' using errcode = '23514', detail = 'E_TRANSFER_INVALID';
  end if;
  if n_users <> 1 or n_accounts <> 2 or n_types <> 2 then
    raise exception 'a transfer needs one owner, two different accounts and opposite directions' using errcode = '23514', detail = 'E_TRANSFER_INVALID';
  end if;
  if exists (
    select 1 from public.transactions a join public.transactions b on b.transfer_group_id = a.transfer_group_id and a.id < b.id
    where a.transfer_group_id = g
      and ((a.currency = b.currency and a.amount <> b.amount) or (a.currency <> b.currency and (a.fx_rate is null or b.fx_rate is null)))
  ) then
    raise exception 'transfer legs must have equal amounts, or carry an exchange rate when currencies differ' using errcode = '23514', detail = 'E_TRANSFER_AMOUNT_MISMATCH';
  end if;
  select count(distinct ac.scope) into n_scopes
  from public.transactions t join public.accounts ac on ac.id = t.account_id and ac.user_id = t.user_id
  where t.transfer_group_id = g;
  if n_scopes <> 1 then
    raise exception 'transfers between personal, business and trading accounts need a boundary purpose (not supported yet)' using errcode = '23514', detail = 'E_TRANSFER_SCOPE';
  end if;
  return null;
end;
$$;
drop trigger if exists transactions_transfer_integrity_w on public.transactions;
drop trigger if exists transactions_transfer_integrity_d on public.transactions;
create constraint trigger transactions_transfer_integrity_w after insert or update on public.transactions
  deferrable initially deferred for each row when (new.kind = 'transfer') execute function public.check_transfer_group();
create constraint trigger transactions_transfer_integrity_d after delete on public.transactions
  deferrable initially deferred for each row when (old.kind = 'transfer') execute function public.check_transfer_group();

-- Refunds and reversals must point at a real, posted original and never exceed it in total.
-- The original row is locked first so two concurrent refunds are checked one after the other.
create or replace function public.check_reversal_link() returns trigger
language plpgsql set search_path = '' as $$
declare
  o record;
  v_total numeric;
begin
  if new.status <> 'posted' then return null; end if;
  select * into o from public.transactions t where t.id = new.reverses_id and t.user_id = new.user_id for update;
  if not found then
    raise exception 'the original transaction does not exist' using errcode = '23503', detail = 'E_ORIGINAL_NOT_FOUND';
  end if;
  if o.status <> 'posted' then
    raise exception 'the original transaction is voided' using errcode = '23514', detail = 'E_ORIGINAL_VOIDED';
  end if;
  if o.currency <> new.currency then
    raise exception 'a refund/reversal must use the original currency' using errcode = '23514', detail = 'E_CURRENCY_MISMATCH';
  end if;
  if new.kind = 'refund' then
    if o.type <> 'expense' or o.kind not in ('expense') or new.type <> 'income' then
      raise exception 'a refund must refer to an expense' using errcode = '23514', detail = 'E_REFUND_TARGET_INVALID';
    end if;
  else
    if o.kind in ('reversal') or new.type = o.type or new.account_id <> o.account_id then
      raise exception 'a reversal must be the opposite direction, in the same account, of a non-reversal transaction' using errcode = '23514', detail = 'E_REVERSAL_INVALID';
    end if;
  end if;
  select coalesce(sum(t.amount), 0) into v_total
  from public.transactions t where t.reverses_id = o.id and t.status = 'posted';
  if v_total > o.amount then
    raise exception 'refunds and reversals (%) exceed the original amount (%)', v_total, o.amount using errcode = '23514', detail = 'E_REFUND_EXCEEDS_ORIGINAL';
  end if;
  return null;
end;
$$;
drop trigger if exists transactions_reversal_integrity on public.transactions;
create constraint trigger transactions_reversal_integrity after insert or update on public.transactions
  deferrable initially deferred for each row when (new.reverses_id is not null) execute function public.check_reversal_link();

-- Audit trail. SECURITY DEFINER on purpose: clients have no INSERT right on audit_logs. It writes
-- normalized values only (never notes or raw text) and takes no input except the row being audited.
create or replace function public.audit_row() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_detail jsonb := '{}';
  v_action text;
begin
  if tg_table_name = 'transactions' then
    if tg_op = 'INSERT' then
      insert into public.audit_logs (user_id, entity, entity_id, action, revision, detail)
      values (new.user_id, 'transaction', new.id, 'created', new.revision,
              jsonb_build_object('kind', new.kind, 'type', new.type, 'amount', new.amount, 'currency', new.currency, 'account_id', new.account_id));
    else
      v_action := case when old.status = 'posted' and new.status = 'voided' then 'voided' else 'updated' end;
      if new.amount is distinct from old.amount then v_detail := v_detail || jsonb_build_object('amount', jsonb_build_array(old.amount, new.amount)); end if;
      if new.date is distinct from old.date then v_detail := v_detail || jsonb_build_object('date', jsonb_build_array(old.date, new.date)); end if;
      if new.account_id is distinct from old.account_id then v_detail := v_detail || jsonb_build_object('account_id', jsonb_build_array(old.account_id, new.account_id)); end if;
      if new.category is distinct from old.category then v_detail := v_detail || jsonb_build_object('category', jsonb_build_array(old.category, new.category)); end if;
      if new.income_source_id is distinct from old.income_source_id then v_detail := v_detail || jsonb_build_object('income_source_id', jsonb_build_array(old.income_source_id, new.income_source_id)); end if;
      insert into public.audit_logs (user_id, entity, entity_id, action, revision, detail)
      values (new.user_id, 'transaction', new.id, v_action, new.revision, v_detail);
    end if;
  else
    if new.opening_balance is distinct from old.opening_balance or new.opening_date is distinct from old.opening_date then
      insert into public.audit_logs (user_id, entity, entity_id, action, detail)
      values (new.user_id, 'account', new.id, 'updated',
              jsonb_build_object('opening_balance', jsonb_build_array(old.opening_balance, new.opening_balance),
                                 'opening_date', jsonb_build_array(old.opening_date, new.opening_date)));
    end if;
  end if;
  return null;
end;
$$;
revoke all on function public.audit_row() from public, anon, authenticated;
drop trigger if exists transactions_audit on public.transactions;
create trigger transactions_audit after insert or update on public.transactions
  for each row when (new.kind is not null) execute function public.audit_row();
drop trigger if exists accounts_audit on public.accounts;
create trigger accounts_audit after update on public.accounts for each row execute function public.audit_row();

-- ── 8. Reads: balances and reconciliation ──────────────────────────────────
-- balance = opening balance + posted income - posted expense since the opening date (data model §10).
create or replace function public.account_balance(p_account uuid, p_on date default current_date)
returns numeric
language sql stable security invoker set search_path = '' as $$
  select a.opening_balance + coalesce(sum(case t.type when 'income' then t.amount when 'expense' then -t.amount end), 0)
  from public.accounts a
  left join public.transactions t
    on t.account_id = a.id and t.user_id = a.user_id and t.status = 'posted' and t.date >= a.opening_date and t.date <= p_on
  where a.id = p_account
  group by a.id, a.opening_balance;
$$;

-- Created only if absent: later migrations (20261015…) extend this view, and re-running this file must not strip their columns.
do $$
begin
  if to_regclass('public.account_balances') is null then
    execute $v$
      create view public.account_balances with (security_invoker = true) as
      select a.id, a.user_id, a.name, a.type, a.scope, a.currency, a.is_liability, a.is_liquid, a.is_investable,
      public.account_balance(a.id, current_date) as balance
      from public.accounts a
      where a.archived_at is null
    $v$;
  end if;
end;
$$;

-- snapshot balance minus computed balance on the same day; non-zero means "propose an adjustment".
create or replace function public.reconciliation_difference(p_account uuid, p_as_of date)
returns numeric
language sql stable security invoker set search_path = '' as $$
  select s.balance - public.account_balance(p_account, p_as_of)
  from public.balance_snapshots s where s.account_id = p_account and s.as_of = p_as_of;
$$;

-- ── 9. Writes: idempotent RPCs (security invoker: row level security applies to every statement) ──
create or replace function public.create_transaction(
  p_key uuid, p_account uuid, p_kind text, p_amount numeric, p_date date,
  p_category text default null, p_note text default null, p_income_source uuid default null,
  p_reverses uuid default null, p_direction text default null)
returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
  v_user uuid := (select auth.uid());
  v_hash text; v_prev record; v_rows int;
  v_acct record; v_orig_type text; v_orig_cat text; v_type text; v_cat text; v_id uuid; v_resp jsonb;
begin
  if v_user is null then raise exception 'not authenticated' using errcode = '42501', detail = 'E_UNAUTHENTICATED'; end if;
  if p_key is null then raise exception 'an idempotency key is required' using errcode = '22023', detail = 'E_KEY_REQUIRED'; end if;

  v_hash := md5(concat_ws('|', 'create_transaction', p_account, p_kind, p_amount::text, p_date::text, coalesce(p_category, ''),
                          coalesce(p_note, ''), coalesce(p_income_source::text, ''), coalesce(p_reverses::text, ''), coalesce(p_direction, '')));
  insert into public.idempotency_keys (user_id, key, operation, request_hash)
  values (v_user, p_key, 'create_transaction', v_hash) on conflict (user_id, key) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    select * into v_prev from public.idempotency_keys k where k.user_id = v_user and k.key = p_key;
    if v_prev.operation <> 'create_transaction' or v_prev.request_hash <> v_hash then
      raise exception 'the idempotency key was already used for a different request' using errcode = '22023', detail = 'E_KEY_REUSED';
    end if;
    return v_prev.response;
  end if;

  if p_kind not in ('income', 'expense', 'refund', 'reversal', 'adjustment') then
    raise exception 'unsupported kind % (use create_transfer for transfers)', p_kind using errcode = '22023', detail = 'E_KIND_UNSUPPORTED';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount >= 10000000000000 or p_amount <> round(p_amount, 2) then
    raise exception 'amount must be positive with at most 2 decimals' using errcode = '22023', detail = 'E_AMOUNT_INVALID';
  end if;
  if p_date is null or p_date < date '1990-01-01' or p_date > current_date + 1 then
    raise exception 'date out of range' using errcode = '22023', detail = 'E_DATE_OUT_OF_RANGE';
  end if;
  select * into v_acct from public.accounts a where a.id = p_account and a.user_id = v_user and a.archived_at is null;
  if not found then raise exception 'account not found' using errcode = 'P0002', detail = 'E_ACCOUNT_NOT_FOUND'; end if;

  if p_kind in ('refund', 'reversal') then
    if p_reverses is null then raise exception 'the original transaction is required' using errcode = '22023', detail = 'E_ORIGINAL_REQUIRED'; end if;
    select t.type, t.category into v_orig_type, v_orig_cat from public.transactions t where t.id = p_reverses and t.user_id = v_user;
    if not found then raise exception 'original transaction not found' using errcode = 'P0002', detail = 'E_ORIGINAL_NOT_FOUND'; end if;
  elsif p_reverses is not null then
    raise exception 'only refunds and reversals can reference an original' using errcode = '22023', detail = 'E_LINK_NOT_ALLOWED';
  end if;
  if p_income_source is not null and p_kind <> 'income' then
    raise exception 'only income can have an income source' using errcode = '22023', detail = 'E_SOURCE_NOT_ALLOWED';
  end if;

  v_type := case p_kind
    when 'income' then 'income'
    when 'expense' then 'expense'
    when 'refund' then 'income'
    when 'reversal' then case v_orig_type when 'income' then 'expense' else 'income' end
    else case p_direction when 'inflow' then 'income' when 'outflow' then 'expense' else null end
  end;
  if v_type is null then raise exception 'adjustments need a direction (inflow or outflow)' using errcode = '22023', detail = 'E_DIRECTION_REQUIRED'; end if;

  v_cat := case p_kind
    when 'refund' then 'Refund'
    when 'adjustment' then 'Adjustment'
    when 'reversal' then v_orig_cat
    else coalesce(nullif(btrim(p_category), ''), 'Uncategorized')
  end;

  insert into public.transactions (user_id, account_id, kind, type, amount, currency, category, note, date, income_source_id, reverses_id)
  values (v_user, p_account, p_kind, v_type, p_amount, v_acct.currency, v_cat, p_note, p_date, p_income_source, p_reverses)
  returning id into v_id;

  v_resp := jsonb_build_object('id', v_id, 'revision', 1);
  update public.idempotency_keys k set response = v_resp where k.user_id = v_user and k.key = p_key;
  return v_resp;
end;
$$;

create or replace function public.create_transfer(
  p_key uuid, p_from uuid, p_to uuid, p_amount numeric, p_date date, p_note text default null,
  p_to_amount numeric default null, p_fx_rate numeric default null, p_fx_rate_date date default null, p_fx_source text default null)
returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
  v_user uuid := (select auth.uid());
  v_hash text; v_prev record; v_rows int;
  v_from record; v_to record; v_group uuid := gen_random_uuid(); v_out uuid; v_in uuid; v_in_amount numeric; v_resp jsonb;
begin
  if v_user is null then raise exception 'not authenticated' using errcode = '42501', detail = 'E_UNAUTHENTICATED'; end if;
  if p_key is null then raise exception 'an idempotency key is required' using errcode = '22023', detail = 'E_KEY_REQUIRED'; end if;

  v_hash := md5(concat_ws('|', 'create_transfer', p_from, p_to, p_amount::text, p_date::text, coalesce(p_note, ''), coalesce(p_to_amount::text, ''),
                          coalesce(p_fx_rate::text, ''), coalesce(p_fx_rate_date::text, ''), coalesce(p_fx_source, '')));
  insert into public.idempotency_keys (user_id, key, operation, request_hash)
  values (v_user, p_key, 'create_transfer', v_hash) on conflict (user_id, key) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    select * into v_prev from public.idempotency_keys k where k.user_id = v_user and k.key = p_key;
    if v_prev.operation <> 'create_transfer' or v_prev.request_hash <> v_hash then
      raise exception 'the idempotency key was already used for a different request' using errcode = '22023', detail = 'E_KEY_REUSED';
    end if;
    return v_prev.response;
  end if;

  if p_from is null or p_to is null or p_from = p_to then
    raise exception 'a transfer needs two different accounts' using errcode = '22023', detail = 'E_TRANSFER_SAME_ACCOUNT';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount >= 10000000000000 or p_amount <> round(p_amount, 2) then
    raise exception 'amount must be positive with at most 2 decimals' using errcode = '22023', detail = 'E_AMOUNT_INVALID';
  end if;
  if p_date is null or p_date < date '1990-01-01' or p_date > current_date + 1 then
    raise exception 'date out of range' using errcode = '22023', detail = 'E_DATE_OUT_OF_RANGE';
  end if;
  select * into v_from from public.accounts a where a.id = p_from and a.user_id = v_user and a.archived_at is null;
  if not found then raise exception 'source account not found' using errcode = 'P0002', detail = 'E_SOURCE_ACCOUNT_NOT_FOUND'; end if;
  select * into v_to from public.accounts a where a.id = p_to and a.user_id = v_user and a.archived_at is null;
  if not found then raise exception 'destination account not found' using errcode = 'P0002', detail = 'E_DEST_ACCOUNT_NOT_FOUND'; end if;
  if v_from.scope <> v_to.scope then
    raise exception 'transfers between personal, business and trading accounts are not supported yet' using errcode = '22023', detail = 'E_TRANSFER_SCOPE';
  end if;

  if v_from.currency = v_to.currency then
    if p_to_amount is not null and p_to_amount <> p_amount then
      raise exception 'same-currency transfer legs must be equal' using errcode = '22023', detail = 'E_TRANSFER_AMOUNT_MISMATCH';
    end if;
    v_in_amount := p_amount;
  else
    if p_to_amount is null or p_fx_rate is null or p_fx_rate_date is null or p_fx_source is null then
      raise exception 'a cross-currency transfer needs the received amount and the exchange rate, date and source' using errcode = '22023', detail = 'E_FX_REQUIRED';
    end if;
    if p_to_amount <= 0 or p_to_amount <> round(p_to_amount, 2) then
      raise exception 'received amount must be positive with at most 2 decimals' using errcode = '22023', detail = 'E_AMOUNT_INVALID';
    end if;
    v_in_amount := p_to_amount;
  end if;

  insert into public.transactions (user_id, account_id, kind, type, amount, currency, category, note, date, transfer_group_id, fx_rate, fx_rate_date, fx_source)
  values (v_user, p_from, 'transfer', 'expense', p_amount, v_from.currency, 'Transfer', p_note, p_date, v_group, p_fx_rate, p_fx_rate_date, p_fx_source)
  returning id into v_out;
  insert into public.transactions (user_id, account_id, kind, type, amount, currency, category, note, date, transfer_group_id, fx_rate, fx_rate_date, fx_source)
  values (v_user, p_to, 'transfer', 'income', v_in_amount, v_to.currency, 'Transfer', p_note, p_date, v_group, p_fx_rate, p_fx_rate_date, p_fx_source)
  returning id into v_in;

  v_resp := jsonb_build_object('transfer_group_id', v_group, 'out_id', v_out, 'in_id', v_in);
  update public.idempotency_keys k set response = v_resp where k.user_id = v_user and k.key = p_key;
  return v_resp;
end;
$$;

create or replace function public.void_transaction(p_key uuid, p_id uuid)
returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
  v_user uuid := (select auth.uid());
  v_hash text; v_prev record; v_rows int;
  v_tx record; v_ids uuid[]; v_resp jsonb;
begin
  if v_user is null then raise exception 'not authenticated' using errcode = '42501', detail = 'E_UNAUTHENTICATED'; end if;
  if p_key is null then raise exception 'an idempotency key is required' using errcode = '22023', detail = 'E_KEY_REQUIRED'; end if;

  v_hash := md5(concat_ws('|', 'void_transaction', p_id));
  insert into public.idempotency_keys (user_id, key, operation, request_hash)
  values (v_user, p_key, 'void_transaction', v_hash) on conflict (user_id, key) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    select * into v_prev from public.idempotency_keys k where k.user_id = v_user and k.key = p_key;
    if v_prev.operation <> 'void_transaction' or v_prev.request_hash <> v_hash then
      raise exception 'the idempotency key was already used for a different request' using errcode = '22023', detail = 'E_KEY_REUSED';
    end if;
    return v_prev.response;
  end if;

  select * into v_tx from public.transactions t where t.id = p_id and t.user_id = v_user for update;
  if not found then raise exception 'transaction not found' using errcode = 'P0002', detail = 'E_TRANSACTION_NOT_FOUND'; end if;
  if v_tx.kind is null then
    raise exception 'legacy transactions are deleted, not voided' using errcode = '22023', detail = 'E_LEGACY_VOID';
  end if;

  if v_tx.kind = 'transfer' then
    select array_agg(t.id) into v_ids from public.transactions t where t.transfer_group_id = v_tx.transfer_group_id and t.user_id = v_user and t.status = 'posted';
  else
    v_ids := case when v_tx.status = 'posted' then array[v_tx.id] else array[]::uuid[] end;
  end if;
  if coalesce(array_length(v_ids, 1), 0) > 0 then
    update public.transactions t set status = 'voided' where t.id = any (v_ids) and t.user_id = v_user;
  end if;

  v_resp := jsonb_build_object('voided', to_jsonb(coalesce(v_ids, array[]::uuid[])));
  update public.idempotency_keys k set response = v_resp where k.user_id = v_user and k.key = p_key;
  return v_resp;
end;
$$;

-- Old idempotency keys expire. Callable only by the service role (a scheduled job).
create or replace function public.purge_old_idempotency_keys(p_older_than interval default interval '7 days')
returns integer
language plpgsql set search_path = '' as $$
declare n integer;
begin
  delete from public.idempotency_keys where created_at < now() - p_older_than;
  get diagnostics n = row_count;
  return n;
end;
$$;

revoke all on function public.account_balance(uuid, date), public.reconciliation_difference(uuid, date),
  public.create_transaction(uuid, uuid, text, numeric, date, text, text, uuid, uuid, text),
  public.create_transfer(uuid, uuid, uuid, numeric, date, text, numeric, numeric, date, text),
  public.void_transaction(uuid, uuid) from public, anon;
grant execute on function public.account_balance(uuid, date), public.reconciliation_difference(uuid, date),
  public.create_transaction(uuid, uuid, text, numeric, date, text, text, uuid, uuid, text),
  public.create_transfer(uuid, uuid, uuid, numeric, date, text, numeric, numeric, date, text),
  public.void_transaction(uuid, uuid) to authenticated;
revoke all on function public.purge_old_idempotency_keys(interval) from public, anon, authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.purge_old_idempotency_keys(interval) to service_role;
  end if;
end;
$$;
revoke all on table public.account_balances from public, anon;
grant select on table public.account_balances to authenticated;
