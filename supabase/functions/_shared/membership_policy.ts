// Pure membership policy for the `membership` and `ai-proxy` Edge Functions.
// No Deno / network / database access in this file, so it can be unit-tested with plain Node
// (`node --test supabase/functions/_shared/membership_policy.test.ts`, type stripping).
import { createHash } from 'node:crypto';

export type Tier = 'free' | 'pendamping';

/** Entitlement states we store. Only the first three grant access. */
export type AccessState = 'active' | 'canceled' | 'grace' | 'pending' | 'on_hold' | 'paused' | 'expired' | 'unknown';
const GRANTING: readonly AccessState[] = ['active', 'canceled', 'grace'];

export interface MembershipConfig {
  packageName: string;
  productId: string;
  basePlans: string[];
  freeDailyLimit: number;
  pendampingDailyLimit: number;
  /** How long a successful Google check may be reused before the token is re-verified. */
  revalidateAfterMs: number;
  allowTestPurchases: boolean;
}

const positiveInt = (raw: string | undefined, fallback: number, max: number): number => {
  const n = Number(raw);
  return Number.isInteger(n) && n > 0 && n <= max ? n : fallback;
};

export function loadConfig(get: (key: string) => string | undefined): MembershipConfig {
  const basePlans = (get('MEMBERSHIP_BASE_PLANS') || 'monthly,yearly')
    .split(',').map((s) => s.trim()).filter(Boolean);
  return {
    packageName: (get('PLAY_PACKAGE_NAME') || 'com.kavushion.liferank').trim(),
    productId: (get('MEMBERSHIP_PRODUCT_ID') || 'liferank_pendamping').trim(),
    basePlans,
    freeDailyLimit: positiveInt(get('AI_FREE_DAILY_LIMIT'), 5, 1000),
    pendampingDailyLimit: positiveInt(get('AI_PENDAMPING_DAILY_LIMIT'), 30, 1000),
    revalidateAfterMs: positiveInt(get('MEMBERSHIP_REVALIDATE_SECONDS'), 600, 86_400) * 1000,
    allowTestPurchases: (get('MEMBERSHIP_ALLOW_TEST_PURCHASES') || '').toLowerCase() === 'true',
  };
}

/** Server-determined daily AI allowance. The tier must come from verified server state only. */
export function dailyLimitFor(tier: Tier, cfg: Pick<MembershipConfig, 'freeDailyLimit' | 'pendampingDailyLimit'>): number {
  return tier === 'pendamping' ? Math.max(cfg.pendampingDailyLimit, cfg.freeDailyLimit) : cfg.freeDailyLimit;
}

/** Id Play receives as obfuscatedAccountId. Must match LifeRank's `MembershipPolicy.obfuscatedAccountId` (Kotlin). */
export function obfuscatedAccountId(userId: string): string {
  return createHash('sha256').update(`liferank-membership:${userId}`).digest('hex');
}

export function mapGoogleState(state: string | undefined): AccessState {
  switch (state) {
    case 'SUBSCRIPTION_STATE_ACTIVE': return 'active';
    case 'SUBSCRIPTION_STATE_CANCELED': return 'canceled'; // auto-renew off, access until expiry
    case 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD': return 'grace';
    case 'SUBSCRIPTION_STATE_PENDING':
    case 'SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED': return 'pending';
    case 'SUBSCRIPTION_STATE_ON_HOLD': return 'on_hold';
    case 'SUBSCRIPTION_STATE_PAUSED': return 'paused';
    case 'SUBSCRIPTION_STATE_EXPIRED': return 'expired';
    default: return 'unknown';
  }
}

/** Subset of the Google `purchases.subscriptionsv2` resource that we read. */
export interface GoogleSubscription {
  subscriptionState?: string;
  acknowledgementState?: string;
  testPurchase?: Record<string, never> | object;
  externalAccountIdentifiers?: { obfuscatedExternalAccountId?: string };
  lineItems?: Array<{
    productId?: string;
    expiryTime?: string;
    autoRenewingPlan?: { autoRenewEnabled?: boolean };
    offerDetails?: { basePlanId?: string };
  }>;
}

export type Rejection =
  | 'wrong_product' | 'wrong_base_plan' | 'wrong_account' | 'no_account_binding' | 'test_purchase_not_allowed'
  | 'multiple_line_items' | 'no_line_item' | 'bad_expiry';

export interface Evaluation {
  state: AccessState;
  grants: boolean;
  rejection?: Rejection;
  productId?: string;
  basePlanId?: string;
  expiresAt?: string; // ISO
  autoRenewing: boolean;
  needsAcknowledge: boolean;
  isTest: boolean;
}

/**
 * Decides what a Google subscription is worth for [userId]. Never trusts anything the client sent:
 * product, base plan, expiry and the account binding all come from Google's response.
 */
export function evaluateSubscription(sub: GoogleSubscription, userId: string, cfg: MembershipConfig, now: number): Evaluation {
  const base: Evaluation = { state: mapGoogleState(sub.subscriptionState), grants: false, autoRenewing: false, needsAcknowledge: false, isTest: !!sub.testPurchase };
  const reject = (r: Rejection): Evaluation => ({ ...base, state: base.state === 'unknown' ? 'unknown' : base.state, grants: false, rejection: r });

  const items = sub.lineItems ?? [];
  if (items.length === 0) return reject('no_line_item');
  if (items.length > 1) return reject('multiple_line_items');
  const item = items[0];
  if (item.productId !== cfg.productId) return reject('wrong_product');
  const basePlanId = item.offerDetails?.basePlanId;
  if (!basePlanId || !cfg.basePlans.includes(basePlanId)) return reject('wrong_base_plan');

  const bound = sub.externalAccountIdentifiers?.obfuscatedExternalAccountId;
  if (!bound) return reject('no_account_binding');
  if (bound !== obfuscatedAccountId(userId)) return reject('wrong_account');
  if (base.isTest && !cfg.allowTestPurchases) return reject('test_purchase_not_allowed');

  const expiryMs = item.expiryTime ? Date.parse(item.expiryTime) : NaN;
  const finite = Number.isFinite(expiryMs);
  const common = {
    ...base, productId: item.productId, basePlanId,
    expiresAt: finite ? new Date(expiryMs).toISOString() : undefined,
    autoRenewing: item.autoRenewingPlan?.autoRenewEnabled === true,
  };
  if (!finite && (GRANTING as readonly string[]).includes(base.state)) return { ...common, rejection: 'bad_expiry', grants: false };

  const grants = (GRANTING as readonly string[]).includes(base.state) && finite && expiryMs > now;
  return {
    ...common,
    grants,
    // Only a verified, granting purchase is acknowledged; unacknowledged purchases are refunded by Google after 3 days.
    needsAcknowledge: grants && sub.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_PENDING',
    // A granting state whose expiry already passed no longer counts.
    state: !grants && (GRANTING as readonly string[]).includes(base.state) ? 'expired' : base.state,
  };
}

export type TokenOwnership = 'new' | 'same' | 'conflict';

/** A purchase token belongs to the first account that proved it; it can never move to another account. */
export function tokenOwnership(existingOwner: string | null | undefined, userId: string): TokenOwnership {
  if (!existingOwner) return 'new';
  return existingOwner === userId ? 'same' : 'conflict';
}

export interface StoredToken {
  state: AccessState;
  expiresAt: string | null;
  verifiedAt: string | null;
}

export function grantsAccess(t: StoredToken, now: number): boolean {
  if (!(GRANTING as readonly string[]).includes(t.state) || !t.expiresAt) return false;
  const exp = Date.parse(t.expiresAt);
  return Number.isFinite(exp) && exp > now;
}

export type StoredDecision = 'free' | 'active' | 'revalidate';

/**
 * What to do with a stored token when the paid state is needed (AI quota, status screen):
 * - not granting / expired → free;
 * - granting and verified recently → active;
 * - granting but the last verification is stale (or missing) → must be re-verified with Google first.
 */
export function storedDecision(t: StoredToken, now: number, revalidateAfterMs: number): StoredDecision {
  if (!grantsAccess(t, now)) return 'free';
  const verified = t.verifiedAt ? Date.parse(t.verifiedAt) : NaN;
  if (!Number.isFinite(verified) || verified > now + 60_000 || now - verified > revalidateAfterMs) return 'revalidate';
  return 'active';
}

/** Non-granting states that Google can still move back to active (renewal, payment recovery, resume). */
const RECOVERABLE: readonly AccessState[] = ['active', 'canceled', 'grace', 'pending', 'on_hold', 'paused', 'expired'];
/** Google keeps expired subscription tokens queryable for a limited time; older ones are not polled. */
export const RECOVERY_WINDOW_MS = 60 * 24 * 3600 * 1000;
export const MIN_RECOVERY_COOLDOWN_MS = 15 * 60 * 1000;

/**
 * Whether a stored token that does NOT currently grant access is worth asking Google about again (a renewal or
 * payment recovery may have happened without any client restore). Bounded: it needs a known expiry within
 * [RECOVERY_WINDOW_MS], and at most one check per cooldown (never shorter than 15 minutes). Tokens that were
 * rejected/revoked have no expiry and are never polled.
 */
export function shouldRecover(t: StoredToken, now: number, revalidateAfterMs: number): boolean {
  if (grantsAccess(t, now) || !(RECOVERABLE as readonly string[]).includes(t.state) || !t.expiresAt) return false;
  const exp = Date.parse(t.expiresAt);
  if (!Number.isFinite(exp) || exp < now - RECOVERY_WINDOW_MS) return false;
  const verified = t.verifiedAt ? Date.parse(t.verifiedAt) : NaN;
  if (!Number.isFinite(verified) || verified > now + 60_000) return true;
  return now - verified > Math.max(revalidateAfterMs, MIN_RECOVERY_COOLDOWN_MS);
}

/** The token that defines the account's membership: granting ones first, longest expiry wins. */
export function pickBest<T extends StoredToken>(tokens: T[], now: number): T | null {
  const granting = tokens.filter((t) => grantsAccess(t, now));
  const pool = granting.length > 0 ? granting : tokens;
  if (pool.length === 0) return null;
  return [...pool].sort((a, b) => (Date.parse(b.expiresAt ?? '') || 0) - (Date.parse(a.expiresAt ?? '') || 0))[0];
}

export interface QuotaInfo {
  tier: Tier;
  limit: number;
  used: number;
  remaining: number;
  resetsAt: string;
}

/** The ai_usage day rolls over at 00:00 UTC (current_date on a UTC database). */
export function nextResetUtc(now: number): string {
  const d = new Date(now);
  return new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate() + 1)).toISOString();
}

export function quotaInfo(tier: Tier, limit: number, used: number, now: number): QuotaInfo {
  const u = Math.max(0, Math.min(used, limit));
  return { tier, limit, used: u, remaining: limit - u, resetsAt: nextResetUtc(now) };
}

export const utcDay = (now: number): string => new Date(now).toISOString().slice(0, 10);
