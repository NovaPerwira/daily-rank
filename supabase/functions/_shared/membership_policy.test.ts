// Run: node --test supabase/functions/_shared/membership_policy.test.ts   (Node >= 22.18, type stripping)
import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import {
  dailyLimitFor, evaluateSubscription, grantsAccess, loadConfig, nextResetUtc, obfuscatedAccountId, pickBest, quotaInfo,
  storedDecision, tokenOwnership,
} from './membership_policy.ts';
import type { GoogleSubscription } from './membership_policy.ts';
import { signAssertion } from './google_play.ts';

const NOW = Date.parse('2026-10-12T10:00:00Z');
const USER = '11111111-2222-3333-4444-555555555555';
const cfg = loadConfig(() => undefined);
const iso = (ms: number) => new Date(ms).toISOString();
const DAY = 86_400_000;

function sub(over: Partial<GoogleSubscription> & { expiry?: string; basePlan?: string; product?: string; account?: string | null } = {}): GoogleSubscription {
  const account = over.account === undefined ? obfuscatedAccountId(USER) : over.account;
  return {
    subscriptionState: over.subscriptionState ?? 'SUBSCRIPTION_STATE_ACTIVE',
    acknowledgementState: over.acknowledgementState ?? 'ACKNOWLEDGEMENT_STATE_PENDING',
    testPurchase: over.testPurchase,
    externalAccountIdentifiers: account ? { obfuscatedExternalAccountId: account } : {},
    lineItems: over.lineItems ?? [{
      productId: over.product ?? 'liferank_pendamping',
      expiryTime: over.expiry ?? iso(NOW + 20 * DAY),
      autoRenewingPlan: { autoRenewEnabled: true },
      offerDetails: { basePlanId: over.basePlan ?? 'monthly' },
    }],
  };
}

test('defaults match the product spec', () => {
  assert.equal(cfg.productId, 'liferank_pendamping');
  assert.deepEqual(cfg.basePlans, ['monthly', 'yearly']);
  assert.equal(dailyLimitFor('free', cfg), 5);
  assert.equal(dailyLimitFor('pendamping', cfg), 30);
});

test('limits are configurable and bad values fall back', () => {
  const c = loadConfig((k) => ({ AI_FREE_DAILY_LIMIT: '8', AI_PENDAMPING_DAILY_LIMIT: '-3' } as Record<string, string>)[k]);
  assert.equal(c.freeDailyLimit, 8);
  assert.equal(c.pendampingDailyLimit, 30);
  assert.equal(dailyLimitFor('pendamping', { freeDailyLimit: 50, pendampingDailyLimit: 30 }), 50); // paid is never below free
});

test('obfuscated account id is stable and matches the Kotlin test vector', () => {
  assert.equal(obfuscatedAccountId(USER), '99d51f1e2b5bcb9303560cc47a2f93bc1c91515cf84d4b69f05c7cc8db47c7b1');
  assert.notEqual(obfuscatedAccountId(USER), obfuscatedAccountId('other-user'));
});

test('active subscription for the right account grants access with Google expiry', () => {
  const ev = evaluateSubscription(sub(), USER, cfg, NOW);
  assert.equal(ev.grants, true);
  assert.equal(ev.state, 'active');
  assert.equal(ev.basePlanId, 'monthly');
  assert.equal(ev.needsAcknowledge, true);
  assert.equal(ev.autoRenewing, true);
});

test('already acknowledged purchases are not acknowledged again', () => {
  const ev = evaluateSubscription(sub({ acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED' }), USER, cfg, NOW);
  assert.equal(ev.grants, true);
  assert.equal(ev.needsAcknowledge, false);
});

test('canceled auto-renew keeps access until expiry, then ends', () => {
  const s = { subscriptionState: 'SUBSCRIPTION_STATE_CANCELED' };
  assert.equal(evaluateSubscription(sub({ ...s, expiry: iso(NOW + DAY) }), USER, cfg, NOW).grants, true);
  const past = evaluateSubscription(sub({ ...s, expiry: iso(NOW - 1000) }), USER, cfg, NOW);
  assert.equal(past.grants, false);
  assert.equal(past.state, 'expired');
});

test('grace period grants while Google reports a future expiry', () => {
  assert.equal(evaluateSubscription(sub({ subscriptionState: 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD' }), USER, cfg, NOW).grants, true);
});

test('pending, on hold, paused, expired and unknown states never grant', () => {
  for (const state of [
    'SUBSCRIPTION_STATE_PENDING', 'SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED', 'SUBSCRIPTION_STATE_ON_HOLD',
    'SUBSCRIPTION_STATE_PAUSED', 'SUBSCRIPTION_STATE_EXPIRED', 'SUBSCRIPTION_STATE_UNSPECIFIED', 'SOME_FUTURE_STATE',
  ]) {
    const ev = evaluateSubscription(sub({ subscriptionState: state }), USER, cfg, NOW);
    assert.equal(ev.grants, false, String(state));
    assert.equal(ev.needsAcknowledge, false, String(state));
  }
});

test('wrong account, missing binding and foreign products are rejected', () => {
  assert.equal(evaluateSubscription(sub({ account: obfuscatedAccountId('someone-else') }), USER, cfg, NOW).rejection, 'wrong_account');
  assert.equal(evaluateSubscription(sub({ account: null }), USER, cfg, NOW).rejection, 'no_account_binding');
  assert.equal(evaluateSubscription(sub({ product: 'other_product' }), USER, cfg, NOW).rejection, 'wrong_product');
  assert.equal(evaluateSubscription(sub({ basePlan: 'lifetime' }), USER, cfg, NOW).rejection, 'wrong_base_plan');
  for (const r of ['wrong_account', 'no_account_binding'] as const) {
    const ev = evaluateSubscription(sub({ account: r === 'wrong_account' ? obfuscatedAccountId('x') : null }), USER, cfg, NOW);
    assert.equal(ev.grants, false);
  }
});

test('missing or invalid expiry never grants', () => {
  const noExpiry = sub({ lineItems: [{ productId: 'liferank_pendamping', offerDetails: { basePlanId: 'yearly' } }] });
  const ev = evaluateSubscription(noExpiry, USER, cfg, NOW);
  assert.equal(ev.grants, false);
  assert.equal(ev.rejection, 'bad_expiry');
  assert.equal(evaluateSubscription(sub({ expiry: 'not a date' }), USER, cfg, NOW).grants, false);
});

test('multiple or zero line items are rejected', () => {
  const one = sub().lineItems![0];
  assert.equal(evaluateSubscription(sub({ lineItems: [one, one] }), USER, cfg, NOW).rejection, 'multiple_line_items');
  assert.equal(evaluateSubscription(sub({ lineItems: [] }), USER, cfg, NOW).rejection, 'no_line_item');
});

test('test purchases need explicit opt-in', () => {
  const t = sub({ testPurchase: {} });
  assert.equal(evaluateSubscription(t, USER, cfg, NOW).rejection, 'test_purchase_not_allowed');
  const allowed = loadConfig((k) => (k === 'MEMBERSHIP_ALLOW_TEST_PURCHASES' ? 'true' : undefined));
  const ev = evaluateSubscription(t, USER, allowed, NOW);
  assert.equal(ev.grants, true);
  assert.equal(ev.isTest, true);
});

test('purchase token ownership never moves between accounts', () => {
  assert.equal(tokenOwnership(null, 'a'), 'new');
  assert.equal(tokenOwnership(undefined, 'a'), 'new');
  assert.equal(tokenOwnership('a', 'a'), 'same');
  assert.equal(tokenOwnership('a', 'b'), 'conflict');
});

test('stored tokens: expired or non-granting are free; stale verification must be rechecked', () => {
  const ten = 600_000;
  const fresh = { state: 'active' as const, expiresAt: iso(NOW + DAY), verifiedAt: iso(NOW - 60_000) };
  assert.equal(storedDecision(fresh, NOW, ten), 'active');
  assert.equal(storedDecision({ ...fresh, verifiedAt: iso(NOW - 2 * ten) }, NOW, ten), 'revalidate');
  assert.equal(storedDecision({ ...fresh, verifiedAt: null }, NOW, ten), 'revalidate');
  assert.equal(storedDecision({ ...fresh, verifiedAt: iso(NOW + DAY) }, NOW, ten), 'revalidate'); // future timestamp is not trusted
  assert.equal(storedDecision({ ...fresh, expiresAt: iso(NOW - 1) }, NOW, ten), 'free');
  assert.equal(storedDecision({ ...fresh, expiresAt: null }, NOW, ten), 'free');
  for (const state of ['pending', 'on_hold', 'paused', 'expired', 'unknown'] as const) {
    assert.equal(storedDecision({ ...fresh, state }, NOW, ten), 'free', state);
  }
  assert.equal(grantsAccess({ ...fresh, state: 'canceled' }, NOW), true);
});

test('best token: granting beats expired, longest expiry wins', () => {
  const a = { state: 'expired' as const, expiresAt: iso(NOW - DAY), verifiedAt: null, id: 'a' };
  const b = { state: 'active' as const, expiresAt: iso(NOW + DAY), verifiedAt: null, id: 'b' };
  const c = { state: 'canceled' as const, expiresAt: iso(NOW + 5 * DAY), verifiedAt: null, id: 'c' };
  assert.equal(pickBest([a, b, c], NOW)?.id, 'c');
  assert.equal(pickBest([a], NOW)?.id, 'a');
  assert.equal(pickBest([], NOW), null);
});

test('quota info is bounded and resets at UTC midnight', () => {
  const q = quotaInfo('free', 5, 9, NOW);
  assert.deepEqual([q.limit, q.used, q.remaining], [5, 5, 0]);
  assert.equal(quotaInfo('pendamping', 30, 12, NOW).remaining, 18);
  assert.equal(nextResetUtc(NOW), '2026-10-13T00:00:00.000Z');
});

test('service account assertion is a signed RS256 JWT with the Play scope', async () => {
  const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
  const pem = privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
  const jwt = await signAssertion({ client_email: 'svc@example.iam.gserviceaccount.com', private_key: pem }, 1_800_000_000);
  const [h, c, s] = jwt.split('.');
  assert.ok(s.length > 100);
  assert.deepEqual(JSON.parse(Buffer.from(h, 'base64url').toString()), { alg: 'RS256', typ: 'JWT' });
  const claims = JSON.parse(Buffer.from(c, 'base64url').toString());
  assert.equal(claims.scope, 'https://www.googleapis.com/auth/androidpublisher');
  assert.equal(claims.exp - claims.iat, 3300);
});
