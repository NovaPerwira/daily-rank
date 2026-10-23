-- Rollback for 20261014000000_core_accounts_ledger.sql.
-- WARNING: this deletes the new columns and tables and everything stored in them (accounts, transfers' links,
-- voids, audit trail, import traceability). Legacy transaction rows and amounts are kept. Take a backup first.
-- Rows that were written with kind IS NOT NULL stay as ordinary income/expense rows (their type and amount remain).

drop view if exists public.account_balances;
drop function if exists public.void_transaction(uuid, uuid);
drop function if exists public.create_transfer(uuid, uuid, uuid, numeric, date, text, numeric, numeric, date, text);
drop function if exists public.create_transaction(uuid, uuid, text, numeric, date, text, text, uuid, uuid, text);
drop function if exists public.reconciliation_difference(uuid, date);
drop function if exists public.account_balance(uuid, date);
drop function if exists public.purge_old_idempotency_keys(interval);

drop trigger if exists transactions_audit on public.transactions;
drop trigger if exists transactions_reversal_integrity on public.transactions;
drop trigger if exists transactions_transfer_integrity_w on public.transactions;
drop trigger if exists transactions_transfer_integrity_d on public.transactions;
drop trigger if exists transactions_before_write on public.transactions;
drop trigger if exists accounts_audit on public.accounts;
drop trigger if exists accounts_guard on public.accounts;
drop function if exists public.check_reversal_link();
drop function if exists public.check_transfer_group();
drop function if exists public.transactions_before_write();
drop function if exists public.audit_row();
drop function if exists public.accounts_guard();

-- Restore the original DELETE policy (it referenced "kind", which is dropped below).
drop policy if exists transactions_delete_own on public.transactions;
create policy transactions_delete_own on public.transactions for delete to authenticated using (auth.uid() = user_id);

alter table public.transactions
  drop constraint if exists transactions_account_owner_fk,
  drop constraint if exists transactions_reverses_owner_fk,
  drop constraint if exists transactions_income_source_owner_fk,
  drop constraint if exists transactions_import_record_owner_fk,
  drop constraint if exists transactions_kind_known,
  drop constraint if exists transactions_status_known,
  drop constraint if exists transactions_currency_format,
  drop constraint if exists transactions_kind_needs_account,
  drop constraint if exists transactions_account_type_ok,
  drop constraint if exists transactions_kind_amount_positive,
  drop constraint if exists transactions_transfer_shape,
  drop constraint if exists transactions_link_shape,
  drop constraint if exists transactions_void_shape,
  drop constraint if exists transactions_fx_shape,
  drop constraint if exists transactions_income_source_shape;

drop index if exists public.transactions_id_user_uq;
drop index if exists public.transactions_import_record_uq;
drop index if exists public.transactions_account_date_idx;
drop index if exists public.transactions_transfer_idx;
drop index if exists public.transactions_reverses_idx;
drop index if exists public.transactions_income_source_idx;

alter table public.transactions
  drop column if exists account_id, drop column if exists kind, drop column if exists status, drop column if exists currency,
  drop column if exists transfer_group_id, drop column if exists reverses_id, drop column if exists income_source_id,
  drop column if exists import_record_id, drop column if exists fx_rate, drop column if exists fx_rate_date,
  drop column if exists fx_source, drop column if exists revision, drop column if exists updated_at, drop column if exists voided_at;

drop table if exists public.idempotency_keys;
drop table if exists public.audit_logs;
drop table if exists public.balance_snapshots;
drop table if exists public.imported_records;
drop table if exists public.import_jobs;
drop table if exists public.income_sources;
drop table if exists public.accounts;
