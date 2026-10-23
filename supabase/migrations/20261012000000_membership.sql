-- LifeRank Pendamping membership (Google Play subscriptions).
-- Everything is written by Edge Functions with the service role after Google confirmed the purchase.
-- Clients may only read their own entitlement summary; raw purchase tokens are never readable by them.
-- Run order: after 20261010000000_inbox_goals_pulse.sql (reuses ai_usage / ai_usage_take).

-- ── 1. Raw purchase tokens (server only) ───────────────────────────────────
-- One row per Play purchase token. The token is the primary key, so it can belong to one account only.
create table if not exists public.membership_purchase_tokens (
  purchase_token text primary key,
  user_id        uuid not null references auth.users (id) on delete cascade,
  product_id     text,
  base_plan_id   text,
  state          text not null check (state in ('active', 'canceled', 'grace', 'pending', 'on_hold', 'paused', 'expired', 'unknown')),
  expires_at     timestamptz,
  auto_renewing  boolean not null default false,
  is_test        boolean not null default false,
  verified_at    timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create index if not exists membership_purchase_tokens_user_idx on public.membership_purchase_tokens (user_id);

alter table public.membership_purchase_tokens enable row level security;
-- No policy on purpose: neither anon nor authenticated can touch this table.
revoke all on table public.membership_purchase_tokens from anon, authenticated;

-- ── 2. Entitlement summary per account (owner can read, nobody but the service role writes) ──
create table if not exists public.membership_entitlements (
  user_id       uuid primary key references auth.users (id) on delete cascade,
  tier          text not null default 'free' check (tier in ('free', 'pendamping')),
  state         text not null default 'unknown' check (state in ('active', 'canceled', 'grace', 'pending', 'on_hold', 'paused', 'expired', 'unknown')),
  product_id    text,
  base_plan_id  text,
  expires_at    timestamptz,
  auto_renewing boolean not null default false,
  verified_at   timestamptz,
  updated_at    timestamptz not null default now()
);

alter table public.membership_entitlements enable row level security;
drop policy if exists membership_entitlements_owner_select on public.membership_entitlements;
create policy membership_entitlements_owner_select on public.membership_entitlements
  for select to authenticated using ((select auth.uid()) = user_id);
revoke all on table public.membership_entitlements from anon, authenticated;
grant select on table public.membership_entitlements to authenticated;

-- ── 3. Atomic claim / update used by the `membership` Edge Function ─────────
-- p_claim = true  : the caller just proved ownership with a Google check that matched the account binding;
--                   a token already owned by another account is refused.
-- p_claim = false : re-verification of a token that must already belong to p_user.
-- Serialised per user and per token, so parallel restores cannot create duplicates or hand a token to two accounts.
create or replace function public.membership_apply(
  p_user uuid, p_token text, p_claim boolean,
  p_state text, p_product text, p_base_plan text,
  p_expires timestamptz, p_auto_renewing boolean, p_is_test boolean
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_owner uuid;
  v_best  record;
begin
  perform pg_advisory_xact_lock(hashtextextended('membership:user:' || p_user::text, 0));
  perform pg_advisory_xact_lock(hashtextextended('membership:token:' || p_token, 0));

  select user_id into v_owner from public.membership_purchase_tokens where purchase_token = p_token;
  if v_owner is not null and v_owner <> p_user then
    raise exception 'token_owned_by_other' using errcode = 'P0001';
  end if;
  if v_owner is null and not p_claim then
    raise exception 'token_unknown' using errcode = 'P0001';
  end if;

  insert into public.membership_purchase_tokens as t
    (purchase_token, user_id, product_id, base_plan_id, state, expires_at, auto_renewing, is_test, verified_at)
  values (p_token, p_user, p_product, p_base_plan, p_state, p_expires, p_auto_renewing, p_is_test, now())
  on conflict (purchase_token) do update set
    product_id = excluded.product_id, base_plan_id = excluded.base_plan_id, state = excluded.state,
    expires_at = excluded.expires_at, auto_renewing = excluded.auto_renewing, is_test = excluded.is_test,
    verified_at = now(), updated_at = now()
  where t.user_id = p_user;

  -- The account's entitlement is whichever of its tokens still grants access the longest.
  select * into v_best from public.membership_purchase_tokens
  where user_id = p_user
  order by (state in ('active', 'canceled', 'grace') and expires_at > now()) desc, expires_at desc nulls last
  limit 1;

  insert into public.membership_entitlements as e (user_id, tier, state, product_id, base_plan_id, expires_at, auto_renewing, verified_at, updated_at)
  values (
    p_user,
    case when v_best.state in ('active', 'canceled', 'grace') and v_best.expires_at > now() then 'pendamping' else 'free' end,
    case when v_best.state in ('active', 'canceled', 'grace') and v_best.expires_at <= now() then 'expired' else v_best.state end,
    v_best.product_id, v_best.base_plan_id, v_best.expires_at, v_best.auto_renewing, v_best.verified_at, now()
  )
  on conflict (user_id) do update set
    tier = excluded.tier, state = excluded.state, product_id = excluded.product_id, base_plan_id = excluded.base_plan_id,
    expires_at = excluded.expires_at, auto_renewing = excluded.auto_renewing, verified_at = excluded.verified_at, updated_at = now();
end;
$$;
revoke all on function public.membership_apply(uuid, text, boolean, text, text, text, timestamptz, boolean, boolean) from public, anon, authenticated;
grant execute on function public.membership_apply(uuid, text, boolean, text, text, text, timestamptz, boolean, boolean) to service_role;
