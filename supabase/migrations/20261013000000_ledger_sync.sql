-- Optional cloud copy of the on-device capture ledger. Safe to re-run.
--
-- Separate from public.transactions on purpose: the on-device ledger has refunds, reversals and soft
-- deletes that the existing transactions model cannot express without distorting income/expense totals.
-- Nothing here touches existing tables, policies or data.
--
-- Privacy: only normalized values are stored (no notification text, no notification key, no package
-- name, no bank reference or its hash). Rows exist only for users who switched cloud sync on.
-- Security: row level security on every table, owner-only policies, no anon access, no
-- security-definer functions, no service-role use. The mobile app only ever holds the anon key.

-- ── 1. Tables ──────────────────────────────────────────────────────────────
create table if not exists public.ledger_transactions (
  id             uuid primary key,                              -- deterministic id minted on the device
  user_id        uuid not null references auth.users (id) on delete cascade,
  direction      text not null check (direction in ('DEBIT', 'CREDIT')),
  kind           text not null check (kind in ('PAYMENT', 'REFUND', 'REVERSAL')),
  amount_minor   bigint not null check (amount_minor > 0 and amount_minor < 1000000000000000), -- 1/100 units
  currency       text not null check (currency ~ '^[A-Z]{3}$'),
  merchant       text check (merchant is null or char_length(merchant) <= 60),
  occurred_on    date not null check (occurred_on between date '1990-01-01' and date '2100-12-31'),
  pocket_id      text not null check (char_length(pocket_id) between 1 and 64),
  related_tx_id  uuid,                                          -- original of a refund/reversal
  category       text not null check (category in ('bank', 'wallet', 'commerce')),
  origin         text not null check (origin in ('capture', 'review')),
  status         text not null check (status in ('active', 'deleted')),
  revision       bigint not null check (revision >= 1),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  check (kind = 'PAYMENT' or related_tx_id is not null)
);
create index if not exists ledger_transactions_user_day_idx on public.ledger_transactions (user_id, occurred_on);

-- One row per operation the device sent, so a retried batch is recognised and answered, not re-applied.
create table if not exists public.ledger_sync_ops (
  user_id      uuid not null references auth.users (id) on delete cascade,
  op_id        uuid not null,
  tx_id        uuid not null,
  revision     bigint not null,
  result       text not null check (result in ('applied', 'stale')),
  received_at  timestamptz not null default now(),
  primary key (user_id, op_id)
);

-- ── 2. Row level security and grants ───────────────────────────────────────
alter table public.ledger_transactions enable row level security;
alter table public.ledger_sync_ops enable row level security;

revoke all on table public.ledger_transactions, public.ledger_sync_ops from public, anon, authenticated;
grant select, insert, update, delete on table public.ledger_transactions to authenticated;
grant select, insert, delete on table public.ledger_sync_ops to authenticated;

drop policy if exists ledger_transactions_select_own on public.ledger_transactions;
drop policy if exists ledger_transactions_insert_own on public.ledger_transactions;
drop policy if exists ledger_transactions_update_own on public.ledger_transactions;
drop policy if exists ledger_transactions_delete_own on public.ledger_transactions;
create policy ledger_transactions_select_own on public.ledger_transactions for select to authenticated
  using (user_id = (select auth.uid()));
create policy ledger_transactions_insert_own on public.ledger_transactions for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy ledger_transactions_update_own on public.ledger_transactions for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy ledger_transactions_delete_own on public.ledger_transactions for delete to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists ledger_sync_ops_select_own on public.ledger_sync_ops;
drop policy if exists ledger_sync_ops_insert_own on public.ledger_sync_ops;
drop policy if exists ledger_sync_ops_delete_own on public.ledger_sync_ops;
create policy ledger_sync_ops_select_own on public.ledger_sync_ops for select to authenticated
  using (user_id = (select auth.uid()));
create policy ledger_sync_ops_insert_own on public.ledger_sync_ops for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy ledger_sync_ops_delete_own on public.ledger_sync_ops for delete to authenticated
  using (user_id = (select auth.uid()));

-- ── 3. Batch upload ────────────────────────────────────────────────────────
-- Conflict rule: the higher revision wins; at equal revision a delete wins over an edit. A repeated
-- operation id is answered 'duplicate' and changes nothing. Invalid operations are answered 'rejected'
-- without failing the rest of the batch. user_id always comes from the session, never from the payload.
-- Runs as the caller (security invoker), so row level security applies to every statement.
create or replace function public.sync_ledger_batch(p_ops jsonb)
returns table (out_op_id uuid, out_result text)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  r jsonb;
  v_op uuid;
  v_tx uuid;
  v_rev bigint;
  v_cur_rev bigint;
  v_cur_status text;
  v_result text;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if p_ops is null or jsonb_typeof(p_ops) <> 'array' then
    raise exception 'ops must be an array' using errcode = '22023';
  end if;
  if jsonb_array_length(p_ops) > 200 then
    raise exception 'too many operations (max 200)' using errcode = '22023';
  end if;

  for r in select value from jsonb_array_elements(p_ops) loop
    begin
      v_op := (r ->> 'op_id')::uuid;
      v_tx := (r ->> 'tx_id')::uuid;
      v_rev := (r ->> 'revision')::bigint;

      if exists (select 1 from public.ledger_sync_ops o where o.user_id = v_user and o.op_id = v_op) then
        out_op_id := v_op; out_result := 'duplicate'; return next;
        continue;
      end if;

      select t.revision, t.status into v_cur_rev, v_cur_status
      from public.ledger_transactions t where t.id = v_tx and t.user_id = v_user for update;

      if not found then
        insert into public.ledger_transactions
          (id, user_id, direction, kind, amount_minor, currency, merchant, occurred_on, pocket_id, related_tx_id, category, origin, status, revision)
        values
          (v_tx, v_user, r ->> 'direction', r ->> 'kind', (r ->> 'amount_minor')::bigint, r ->> 'currency', nullif(r ->> 'merchant', ''),
           (r ->> 'occurred_on')::date, r ->> 'pocket_id', nullif(r ->> 'related_tx_id', '')::uuid, r ->> 'category', r ->> 'origin',
           r ->> 'status', v_rev);
        v_result := 'applied';
      elsif v_rev > v_cur_rev or (v_rev = v_cur_rev and r ->> 'status' = 'deleted' and v_cur_status <> 'deleted') then
        update public.ledger_transactions set
          direction = r ->> 'direction', kind = r ->> 'kind', amount_minor = (r ->> 'amount_minor')::bigint, currency = r ->> 'currency',
          merchant = nullif(r ->> 'merchant', ''), occurred_on = (r ->> 'occurred_on')::date, pocket_id = r ->> 'pocket_id',
          related_tx_id = nullif(r ->> 'related_tx_id', '')::uuid, category = r ->> 'category', origin = r ->> 'origin',
          status = r ->> 'status', revision = v_rev, updated_at = now()
        where id = v_tx and user_id = v_user;
        v_result := 'applied';
      else
        v_result := 'stale';
      end if;

      insert into public.ledger_sync_ops (user_id, op_id, tx_id, revision, result) values (v_user, v_op, v_tx, v_rev, v_result);
      out_op_id := v_op; out_result := v_result; return next;
    exception when check_violation or not_null_violation or invalid_text_representation or numeric_value_out_of_range
              or datetime_field_overflow or invalid_datetime_format or unique_violation or null_value_not_allowed
              or invalid_parameter_value or insufficient_privilege then
      -- The block above rolled back its own changes. Report the operation, keep going.
      out_op_id := v_op; out_result := 'rejected'; return next;
    end;
  end loop;
end;
$$;

revoke all on function public.sync_ledger_batch(jsonb) from public, anon;
grant execute on function public.sync_ledger_batch(jsonb) to authenticated;

-- ── 4. The user's own way out ──────────────────────────────────────────────
-- Removes this user's cloud copy. The on-device ledger is not affected.
create or replace function public.purge_my_ledger()
returns integer
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_count integer;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  delete from public.ledger_sync_ops where user_id = v_user;
  delete from public.ledger_transactions where user_id = v_user;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.purge_my_ledger() from public, anon;
grant execute on function public.purge_my_ledger() to authenticated;
