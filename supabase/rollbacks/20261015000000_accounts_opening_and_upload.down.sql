-- Rollback for 20261015000000_accounts_opening_and_upload.sql.
-- WARNING: drops the "opening balance is unknown" flag. Accounts keep their stored opening balance (0 for unknown ones),
-- so after rollback an unknown opening balance reads as a confirmed zero. Take a backup first.

drop function if exists public.upload_device_accounts(jsonb);

-- Back to the view of 20261014000000 (same leading columns, without the appended ones).
drop view if exists public.account_balances;
create view public.account_balances with (security_invoker = true) as
  select a.id, a.user_id, a.name, a.type, a.scope, a.currency, a.is_liability, a.is_liquid, a.is_investable,
         public.account_balance(a.id, current_date) as balance
  from public.accounts a
  where a.archived_at is null;
revoke all on table public.account_balances from public, anon;
grant select on table public.account_balances to authenticated;

alter table public.accounts drop constraint if exists accounts_unknown_opening_is_zero;
alter table public.accounts drop column if exists opening_balance_known;
