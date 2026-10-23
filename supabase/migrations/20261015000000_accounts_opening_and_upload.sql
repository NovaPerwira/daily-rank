-- Daily Rank — M2: unknown opening balances and idempotent upload of device accounts. Safe to re-run.
-- Builds on 20261014000000_core_accounts_ledger.sql. Additive; no existing row is rewritten.
-- Rollback: supabase/rollbacks/20261015000000_accounts_opening_and_upload.down.sql

-- ── 1. "Unknown is not zero" for opening balances ──────────────────────────
-- An account may be created before the user knows its starting balance. The stored number is then 0, but the
-- flag says it is NOT a confirmed zero, so screens show "Belum diisi" and net worth is marked incomplete.
alter table public.accounts add column if not exists opening_balance_known boolean not null default true;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'accounts_unknown_opening_is_zero' and conrelid = 'public.accounts'::regclass) then
    alter table public.accounts add constraint accounts_unknown_opening_is_zero check (opening_balance_known or opening_balance = 0) not valid;
  end if;
end;
$$;
alter table public.accounts validate constraint accounts_unknown_opening_is_zero;

-- The balances view gains columns at the END (the only change CREATE OR REPLACE VIEW allows).
create or replace view public.account_balances with (security_invoker = true) as
  select a.id, a.user_id, a.name, a.type, a.scope, a.currency, a.is_liability, a.is_liquid, a.is_investable,
         public.account_balance(a.id, current_date) as balance,
         a.opening_balance_known, a.opening_balance, a.opening_date, a.legacy_pocket_id
  from public.accounts a
  where a.archived_at is null;
revoke all on table public.account_balances from public, anon;
grant select on table public.account_balances to authenticated;

-- ── 2. Upload of accounts that so far lived only on the user's device ─────
-- Idempotent: an account is identified by (user, legacy_pocket_id), so sending the same pockets again changes nothing.
-- One bad item is reported and does not stop the others. Every account is created in the personal scope: a
-- "trading" device pocket must be mapped by the client to another type (the trading module is optional and
-- cannot be entered through this door).
-- Item fields: legacy_id, name, type, currency, opening_balance, opening_known, opening_date (optional).
create or replace function public.upload_device_accounts(p_items jsonb)
returns table (out_legacy_id text, out_account_id uuid, out_result text, out_code text)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  r jsonb;
  v_legacy text;
  v_type text;
  v_known boolean;
  v_balance numeric;
  v_id uuid;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '42501', detail = 'E_UNAUTHENTICATED';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'items must be an array' using errcode = '22023', detail = 'E_ACCOUNT_INVALID';
  end if;
  if jsonb_array_length(p_items) > 50 then
    raise exception 'too many accounts in one call (max 50)' using errcode = '22023', detail = 'E_BATCH_TOO_LARGE';
  end if;

  for r in select value from jsonb_array_elements(p_items) loop
    v_legacy := r ->> 'legacy_id';
    begin
      if v_legacy is null or char_length(v_legacy) not between 1 and 64 then
        raise exception 'invalid legacy id' using errcode = '22023', detail = 'E_ACCOUNT_INVALID';
      end if;
      v_type := r ->> 'type';
      v_known := coalesce((r ->> 'opening_known')::boolean, false);
      v_balance := case when v_known then coalesce((r ->> 'opening_balance')::numeric, 0) else 0 end;
      if v_balance <> round(v_balance, 2) or abs(v_balance) >= 10000000000000 then
        raise exception 'invalid opening balance' using errcode = '22023', detail = 'E_AMOUNT_INVALID';
      end if;

      insert into public.accounts
        (user_id, name, type, scope, currency, opening_balance, opening_balance_known, opening_date, is_liquid, is_investable, legacy_pocket_id)
      values
        (v_user, btrim(r ->> 'name'), v_type, 'personal', coalesce(r ->> 'currency', 'IDR'), v_balance, v_known,
         coalesce((r ->> 'opening_date')::date, current_date), v_type in ('cash', 'bank', 'ewallet', 'savings'), v_type = 'investment', v_legacy)
      on conflict (user_id, legacy_pocket_id) where legacy_pocket_id is not null do nothing
      returning id into v_id;

      if v_id is null then
        select a.id into v_id from public.accounts a where a.user_id = v_user and a.legacy_pocket_id = v_legacy;
        out_legacy_id := v_legacy; out_account_id := v_id; out_result := 'exists'; out_code := null; return next;
      else
        out_legacy_id := v_legacy; out_account_id := v_id; out_result := 'created'; out_code := null; return next;
      end if;
      v_id := null;
    exception when check_violation or not_null_violation or invalid_text_representation or numeric_value_out_of_range
              or datetime_field_overflow or invalid_datetime_format or invalid_parameter_value or string_data_right_truncation then
      -- The block rolled back its own insert. Report this item and carry on.
      out_legacy_id := v_legacy; out_account_id := null; out_result := 'rejected';
      out_code := case when sqlerrm like 'invalid opening balance%' then 'E_AMOUNT_INVALID' else 'E_ACCOUNT_INVALID' end;
      return next;
      v_id := null;
    end;
  end loop;
end;
$$;

revoke all on function public.upload_device_accounts(jsonb) from public, anon;
grant execute on function public.upload_device_accounts(jsonb) to authenticated;
