// Server-side membership state: verification against Google Play and the authoritative "is this account
// Pendamping right now?" answer used by both the `membership` and the `ai-proxy` Edge Functions.
import { GooglePlayClient, parseServiceAccount } from './google_play.ts';
import {
  type AccessState, type MembershipConfig, type StoredToken, type Tier,
  evaluateSubscription, grantsAccess, pickBest, shouldRecover, storedDecision,
} from './membership_policy.ts';
import type { LookupResult } from './google_play.ts';

// Minimal shape of the supabase-js client we use (keeps this file independent of the npm: import).
// deno-lint-ignore no-explicit-any
export type Admin = any;

export interface Membership {
  tier: Tier;
  state: AccessState;
  expiresAt: string | null;
  autoRenewing: boolean;
  productId: string | null;
  basePlanId: string | null;
  verifiedAt: string | null;
  /** 'ok' = decided from fresh/valid data; 'unavailable' = could not verify, so the free tier applies. */
  verification: 'ok' | 'unavailable';
}

export type VerifyOutcome = 'verified' | 'inactive' | 'rejected' | 'owned_by_other' | 'unavailable';

export interface VerifyResult {
  outcome: VerifyOutcome;
  state?: AccessState;
  reason?: string;
  acknowledged?: boolean;
}

/** A `membership_purchase_tokens` row exactly as PostgREST returns it (snake_case). */
interface DbTokenRow {
  purchase_token: string;
  product_id: string | null;
  base_plan_id: string | null;
  state: string;
  expires_at: string | null;
  auto_renewing: boolean | null;
  verified_at: string | null;
}

/** Row mapped to the camelCase shape the policy functions consume. */
interface TokenRow extends StoredToken {
  purchaseToken: string;
  productId: string | null;
  basePlanId: string | null;
  autoRenewing: boolean;
}

/** The parts of [GooglePlayClient] this service uses; lets tests inject a fake provider. */
export interface PlayPort {
  getSubscription(token: string): Promise<LookupResult>;
  acknowledge(productId: string, token: string): Promise<boolean>;
}

const KNOWN_STATES: readonly string[] = ['active', 'canceled', 'grace', 'pending', 'on_hold', 'paused', 'expired', 'unknown'];

export function mapTokenRow(r: DbTokenRow): TokenRow {
  return {
    purchaseToken: r.purchase_token,
    productId: r.product_id,
    basePlanId: r.base_plan_id,
    state: (KNOWN_STATES.includes(r.state) ? r.state : 'unknown') as AccessState,
    expiresAt: r.expires_at,
    autoRenewing: r.auto_renewing === true,
    verifiedAt: r.verified_at,
  };
}

const MAX_REVALIDATIONS = 3;
/** Per-instance throttle so a Google outage does not turn every request into a recovery lookup. */
const RECOVERY_RETRY_MS = 60_000;
const recoveryAttempts = new Map<string, number>();

export class MembershipService {
  private admin: Admin;
  private cfg: MembershipConfig;
  private play: PlayPort | null;

  constructor(admin: Admin, cfg: MembershipConfig, serviceAccountJson: string, play?: PlayPort) {
    this.admin = admin;
    this.cfg = cfg;
    const sa = serviceAccountJson ? parseServiceAccount(serviceAccountJson) : null;
    this.play = play ?? (sa ? new GooglePlayClient(sa, cfg.packageName) : null);
  }

  /** Purchases only make sense when we can verify them afterwards. */
  get purchaseAvailable(): boolean {
    return this.play !== null && !!this.cfg.productId && this.cfg.basePlans.length > 0;
  }

  /** Verifies one Play purchase token with Google and records the outcome. Never returns the token. */
  async verifyToken(userId: string, token: string, claim: boolean): Promise<VerifyResult> {
    if (!this.play) return { outcome: 'unavailable', reason: 'not_configured' };
    const lookup = await this.play.getSubscription(token);
    if (lookup.kind === 'unavailable') return { outcome: 'unavailable', reason: 'provider_unavailable' };
    if (lookup.kind === 'not_found') {
      if (claim) return this.rejectClaim(userId, token, 'unknown_token');
      await this.apply(userId, token, false, 'expired', null, null, null, false, false);
      return { outcome: 'inactive', state: 'expired' };
    }
    const ev = evaluateSubscription(lookup.subscription, userId, this.cfg, Date.now());
    if (ev.rejection) {
      // A stored token that no longer passes must not keep premium alive.
      if (claim) return this.rejectClaim(userId, token, ev.rejection);
      await this.apply(userId, token, false, 'expired', null, null, null, false, false);
      return { outcome: 'rejected', reason: ev.rejection };
    }
    const applied = await this.apply(
      userId, token, claim, ev.state, ev.productId ?? null, ev.basePlanId ?? null, ev.expiresAt ?? null, ev.autoRenewing, ev.isTest,
    );
    if (applied === 'owned_by_other') return { outcome: 'owned_by_other', reason: 'owned_by_other' };
    if (applied === 'error') return { outcome: 'unavailable', reason: 'storage_error' };
    if (!ev.grants) return { outcome: 'inactive', state: ev.state };
    // Entitlement is recorded; now acknowledge so Google does not refund after 3 days. Retried by the next verify/restore.
    let acknowledged = !ev.needsAcknowledge;
    if (ev.needsAcknowledge && ev.productId) acknowledged = await this.play.acknowledge(ev.productId, token);
    return { outcome: 'verified', state: ev.state, acknowledged };
  }

  /**
   * Google authoritatively refused a token the caller presented. If that exact token is already stored for the
   * caller, revoke it (claim=false is atomic and ownership-checked in SQL); an unknown token is left alone and
   * another account's token is never touched. Other tokens of the caller are unaffected.
   */
  private async rejectClaim(userId: string, token: string, reason: string): Promise<VerifyResult> {
    const revoked = await this.apply(userId, token, false, 'expired', null, null, null, false, false);
    if (revoked === 'error') return { outcome: 'unavailable', reason: 'storage_error' };
    return { outcome: 'rejected', reason };
  }

  private async apply(
    userId: string, token: string, claim: boolean, state: AccessState, product: string | null, basePlan: string | null,
    expires: string | null, autoRenewing: boolean, isTest: boolean,
  ): Promise<'ok' | 'owned_by_other' | 'unknown_token' | 'error'> {
    const { error } = await this.admin.rpc('membership_apply', {
      p_user: userId, p_token: token, p_claim: claim, p_state: state, p_product: product, p_base_plan: basePlan,
      p_expires: expires, p_auto_renewing: autoRenewing, p_is_test: isTest,
    });
    if (!error) return 'ok';
    if (String(error.message ?? '').includes('token_owned_by_other')) return 'owned_by_other';
    if (String(error.message ?? '').includes('token_unknown')) return 'unknown_token';
    console.error('membership_apply failed', error.code ?? '');
    return 'error';
  }

  private async tokens(userId: string): Promise<TokenRow[] | null> {
    const { data, error } = await this.admin
      .from('membership_purchase_tokens')
      .select('purchase_token, product_id, base_plan_id, state, expires_at, auto_renewing, verified_at')
      .eq('user_id', userId);
    if (error) return null;
    return ((data ?? []) as DbTokenRow[]).map(mapTokenRow);
  }

  /**
   * The authoritative membership of [userId] right now. Stored data is only trusted while it was verified
   * recently; otherwise the tokens are re-checked with Google. When that is impossible the account is treated
   * as free (fail closed), never as an unverified "active".
   */
  async resolve(userId: string): Promise<Membership> {
    const free = (state: AccessState = 'unknown', verification: 'ok' | 'unavailable' = 'ok'): Membership => ({
      tier: 'free', state, expiresAt: null, autoRenewing: false, productId: null, basePlanId: null, verifiedAt: null, verification,
    });
    let rows = await this.tokens(userId);
    if (rows === null) return free('unknown', 'unavailable');
    if (rows.length === 0) return free();

    const now = Date.now();
    const stale = rows.filter((r) => storedDecision(r, now, this.cfg.revalidateAfterMs) === 'revalidate');
    // Old non-granting tokens (expired / on hold / paused) may have been renewed or recovered without a client restore.
    const recover = rows.filter((r) => shouldRecover(r, now, this.cfg.revalidateAfterMs)
      && now - (recoveryAttempts.get(r.purchaseToken) ?? 0) > RECOVERY_RETRY_MS);
    const checks = [...stale.map((r) => ({ r, recovery: false })), ...recover.map((r) => ({ r, recovery: true }))].slice(0, MAX_REVALIDATIONS);
    let unavailable = false;
    for (const { r, recovery } of checks) {
      if (recovery) {
        if (recoveryAttempts.size > 500) recoveryAttempts.clear();
        recoveryAttempts.set(r.purchaseToken, now);
      }
      const res = await this.verifyToken(userId, r.purchaseToken, false);
      if (res.outcome === 'unavailable' && !recovery) unavailable = true;
    }
    if (checks.length > 0) {
      const again = await this.tokens(userId);
      if (again === null) return free('unknown', 'unavailable');
      rows = again;
    }

    const at = Date.now();
    // A token only counts when it is both granting and freshly verified; stale ones that could not be re-checked do not.
    const trusted = rows.filter((r) => storedDecision(r, at, this.cfg.revalidateAfterMs) === 'active');
    const best = pickBest(trusted, at);
    if (best) {
      return {
        tier: 'pendamping', state: best.state, expiresAt: best.expiresAt, autoRenewing: best.autoRenewing,
        productId: best.productId, basePlanId: best.basePlanId, verifiedAt: best.verifiedAt, verification: 'ok',
      };
    }
    const shown = pickBest(rows, at);
    const stillGrantingButUnverified = rows.some((r) => grantsAccess(r, at));
    return {
      ...free(shown && !grantsAccess(shown, at) ? (shown.state === 'active' || shown.state === 'canceled' || shown.state === 'grace' ? 'expired' : shown.state) : 'unknown',
        unavailable || stillGrantingButUnverified ? 'unavailable' : 'ok'),
    };
  }
}
