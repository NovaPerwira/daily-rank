-- Universal Transaction Importer — server-side validation, atomic import, undo, synced history/corrections.
-- Builds on the existing public.transactions table (no duplicate transaction table). Safe to re-run.

-- ── 1. Decimal amounts (widening BIGINT → NUMERIC(18,2)) ───────────────────
-- Skipped with a notice if a view or rule depends on the column; the importer then rounds to rupiah.
do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'transactions' and column_name = 'amount' and data_type = 'bigint'
  ) then
    begin
      alter table public.transactions alter column amount type numeric(18, 2) using amount::numeric(18, 2);
    exception when others then
      raise notice 'transactions.amount kept as bigint (%): imports will round to whole rupiah', sqlerrm;
    end;
  end if;
end;
$$;

-- ── 2. Validation for every new/changed transaction (existing rows untouched: NOT VALID) ──
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'transactions_amount_positive') then
    alter table public.transactions add constraint transactions_amount_positive check (amount > 0 and amount < 10000000000000) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'transactions_type_known') then
    alter table public.transactions add constraint transactions_type_known check (type in ('income', 'expense', 'saving', 'investment')) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'transactions_date_sane') then
    alter table public.transactions add constraint transactions_date_sane check (date between '1990-01-01' and '2100-12-31') not valid;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'transactions_text_lengths') then
    alter table public.transactions add constraint transactions_text_lengths
      check (char_length(coalesce(category, '')) <= 80 and char_length(coalesce(note, '')) <= 4000) not valid;
  end if;
end;
$$;

-- ── 3. Import history (for undo) and category corrections ──────────────────
create table if not exists public.import_batches (
  id          uuid primary key,
  user_id     uuid not null references auth.users (id) on delete cascade,
  file_name   text not null check (char_length(file_name) <= 200),
  tx_ids      uuid[] not null default '{}',
  tx_count    integer not null default 0 check (tx_count >= 0),
  expense     numeric(18, 2) not null default 0,
  created_at  timestamptz not null default now()
);
create index if not exists import_batches_user_idx on public.import_batches (user_id, created_at desc);

create table if not exists public.import_category_memory (
  user_id      uuid not null references auth.users (id) on delete cascade,
  merchant_key text not null check (char_length(merchant_key) between 3 and 120),
  category     text not null check (char_length(category) between 1 and 80),
  updated_at   timestamptz not null default now(),
  primary key (user_id, merchant_key)
);

do $$
declare t text;
begin
  foreach t in array array['import_batches', 'import_category_memory'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_owner_all', t);
    execute format(
      'create policy %I on public.%I for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)',
      t || '_owner_all', t
    );
  end loop;
end;
$$;

revoke all on table public.import_batches, public.import_category_memory from anon;
grant select, insert, update, delete on table public.import_batches, public.import_category_memory to authenticated;

-- ── 4. Atomic, validated import ────────────────────────────────────────────
-- SECURITY INVOKER: runs as the caller, so RLS on transactions still applies. One statement = one
-- database transaction: either every valid row of the batch is stored, or nothing is.
create or replace function public.import_transactions(p_batch_id uuid, p_file_name text, p_rows jsonb)
returns setof uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_ids uuid[];
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then
    raise exception 'rows must be a non-empty array' using errcode = '22023';
  end if;
  if jsonb_array_length(p_rows) > 5000 then
    raise exception 'too many rows (max 5000 per import)' using errcode = '22023';
  end if;
  if exists (select 1 from public.import_batches b where b.id = p_batch_id) then
    -- Same batch sent twice (retry): idempotent, nothing new.
    return;
  end if;

  -- Validate the whole batch first; any invalid row rejects the import (nothing is written).
  -- Malformed ids/numbers/dates also fail here through their casts.
  if exists (
    select 1
    from jsonb_array_elements(p_rows) as r
    where (r->>'id') is null
       or (r->>'type') is null or (r->>'type') not in ('income', 'expense')
       or (r->>'amount') is null or (r->>'amount')::numeric <= 0 or (r->>'amount')::numeric >= 10000000000000
       or (r->>'date') is null or (r->>'date')::date < date '1990-01-01' or (r->>'date')::date > current_date + 1
       or (nullif(r->>'income_type', '') is not null and r->>'income_type' not in ('fixed', 'side'))
  ) then
    raise exception 'batch rejected: at least one row has an invalid type, amount or date' using errcode = '22023';
  end if;

  with ins as (
    insert into public.transactions (id, user_id, type, amount, category, date, income_type, note)
    select (r->>'id')::uuid, v_user, r->>'type', (r->>'amount')::numeric, left(coalesce(r->>'category', ''), 80),
           (r->>'date')::date, nullif(r->>'income_type', ''), left(r->>'note', 4000)
    from jsonb_array_elements(p_rows) as r
    on conflict (id) do nothing -- never overwrite an existing transaction
    returning id
  )
  select coalesce(array_agg(id), '{}') into v_ids from ins;

  insert into public.import_batches (id, user_id, file_name, tx_ids, tx_count, expense)
  select p_batch_id, v_user, left(coalesce(p_file_name, 'import'), 200), v_ids, coalesce(array_length(v_ids, 1), 0),
         coalesce((select sum(t.amount) from public.transactions t where t.id = any (v_ids) and t.type = 'expense' and t.category <> 'Transfer'), 0);

  return query select unnest(v_ids);
end;
$$;

-- Deletes exactly the rows a batch created, then the batch itself (one transaction).
create or replace function public.undo_import(p_batch_id uuid)
returns integer
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_count integer;
begin
  with b as (
    select tx_ids from public.import_batches where id = p_batch_id and user_id = v_user
  ), del as (
    delete from public.transactions t using b
    where t.user_id = v_user and t.id = any (b.tx_ids)
    returning 1
  )
  select count(*) into v_count from del;
  delete from public.import_batches where id = p_batch_id and user_id = v_user;
  return v_count;
end;
$$;

revoke all on function public.import_transactions(uuid, text, jsonb) from public, anon;
revoke all on function public.undo_import(uuid) from public, anon;
grant execute on function public.import_transactions(uuid, text, jsonb) to authenticated;
grant execute on function public.undo_import(uuid) to authenticated;
