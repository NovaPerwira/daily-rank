// Run: node --test supabase/functions/_shared/membership_service.test.ts   (Node >= 22.18, type stripping)
// Service-level tests with a fake Supabase admin (rows are snake_case like PostgREST) and a fake Google provider.
import test from 'node:test';
import assert from 'node:assert/strict';
import { MembershipService } from './membership_service.ts';
import type { PlayPort } from './membership_service.ts';
import { loadConfig, obfuscatedAccountId } from './membership_policy.ts';
import type { GoogleSubscription } from './membership_policy.ts';
import type { LookupResult } from './google_play.ts';

const USER = 'user-a';
const OTHER = 'user-b';
const DAY = 86_400_000;
const cfg = loadConfig(() => undefined);
const iso = (ms: number) => new Date(ms).toISOString();

interface Row { purchase_token: string; user_id: string; product_id: string | null; base_plan_id: string | null; state: string;
  expires_at: string | null; auto_renewing: boolean; verified_at: string | null }

const row = (token: string, over: Partial<Row> = {}): Row => ({
  purchase_token: token, user_id: USER, product_id: 'liferank_pendamping', base_plan_id: 'monthly', state: 'active',
  expires_at: iso(Date.now() + 10 * DAY), auto_renewing: true, verified_at: iso(Date.now() - 60_000), ...over,
});

/** Fake admin: select/eq reads, and membership_apply with the same ownership rules as the SQL function. */
function fakeAdmin(rows: Row[], opts: { readError?: boolean; applyError?: boolean } = {}) {
  const calls: Array<Record<string, unknown>> = [];
  return {
    rows, calls,
    from: () => ({ select: () => ({ eq: async (_c: string, id: string) =>
      opts.readError ? { data: null, error: { message: 'down' } } : { data: rows.filter((r) => r.user_id === id).map((r) => ({ ...r })), error: null } }) }),
    rpc: async (_fn: string, a: Record<string, unknown>) => {
      calls.push(a);
      if (opts.applyError) return { error: { message: 'boom', code: 'XX000' } };
      const existing = rows.find((r) => r.purchase_token === a.p_token);
      if (existing && existing.user_id !== a.p_user) return { error: { message: 'token_owned_by_other' } };
      if (!existing && !a.p_claim) return { error: { message: 'token_unknown' } };
      const next = { purchase_token: a.p_token as string, user_id: a.p_user as string, product_id: a.p_product as string | null,
        base_plan_id: a.p_base_plan as string | null, state: a.p_state as string, expires_at: a.p_expires as string | null,
        auto_renewing: a.p_auto_renewing as boolean, verified_at: iso(Date.now()) };
      if (existing) Object.assign(existing, next); else rows.push(next);
      return { error: null };
    },
  };
}

function googleSub(over: { state?: string; expiry?: string; account?: string } = {}): GoogleSubscription {
  return {
    subscriptionState: over.state ?? 'SUBSCRIPTION_STATE_ACTIVE',
    acknowledgementState: 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
    externalAccountIdentifiers: { obfuscatedExternalAccountId: over.account ?? obfuscatedAccountId(USER) },
    lineItems: [{ productId: 'liferank_pendamping', expiryTime: over.expiry ?? iso(Date.now() + 30 * DAY),
      autoRenewingPlan: { autoRenewEnabled: true }, offerDetails: { basePlanId: 'monthly' } }],
  };
}

function fakePlay(answer: (token: string) => LookupResult) {
  const looked: string[] = [];
  const play: PlayPort = { getSubscription: async (t) => { looked.push(t); return answer(t); }, acknowledge: async () => true };
  return { play, looked };
}

const svc = (admin: unknown, play: PlayPort) => new MembershipService(admin, cfg, '', play);
const noGoogle = () => fakePlay(() => { throw new Error('Google must not be called'); });

test('resolve: active + freshly verified row => paid (snake_case DB row mapped)', async () => {
  const g = noGoogle();
  const m = await svc(fakeAdmin([row('t1')]), g.play).resolve(USER);
  assert.equal(m.tier, 'pendamping');
  assert.equal(m.state, 'active');
  assert.equal(m.verification, 'ok');
  assert.equal(m.productId, 'liferank_pendamping');
  assert.equal(m.basePlanId, 'monthly');
  assert.equal(m.autoRenewing, true);
  assert.ok(m.expiresAt && m.verifiedAt);
});

test('resolve: canceled and grace rows that are fresh still grant', async () => {
  for (const state of ['canceled', 'grace']) {
    const m = await svc(fakeAdmin([row('t1', { state })]), noGoogle().play).resolve(USER);
    assert.equal(m.tier, 'pendamping', state);
  }
});

test('resolve: non-granting states and expired rows => free, no stale grant', async () => {
  for (const state of ['pending', 'on_hold', 'paused', 'expired', 'unknown', 'garbage']) {
    const m = await svc(fakeAdmin([row('t1', { state, verified_at: iso(Date.now()) })]), fakePlay(() => ({ kind: 'unavailable' })).play).resolve(USER);
    assert.equal(m.tier, 'free', state);
  }
  const past = await svc(fakeAdmin([row('t1', { expires_at: iso(Date.now() - 1000) })]), fakePlay(() => ({ kind: 'unavailable' })).play).resolve(USER);
  assert.equal(past.tier, 'free');
  assert.equal(past.state, 'expired');
  assert.equal((await svc(fakeAdmin([]), noGoogle().play).resolve(USER)).tier, 'free');
});

test('resolve: other users\' rows never count', async () => {
  const m = await svc(fakeAdmin([row('t1', { user_id: OTHER })]), noGoogle().play).resolve(USER);
  assert.equal(m.tier, 'free');
});

test('resolve: stale granting row is re-verified with Google, then paid', async () => {
  const admin = fakeAdmin([row('t1', { verified_at: iso(Date.now() - 3600_000) })]);
  const g = fakePlay(() => ({ kind: 'ok', subscription: googleSub() }));
  const m = await svc(admin, g.play).resolve(USER);
  assert.deepEqual(g.looked, ['t1']);
  assert.equal(m.tier, 'pendamping');
  assert.equal(m.verification, 'ok');
});

test('resolve: stale row and Google says refunded/expired => free', async () => {
  const admin = fakeAdmin([row('t1', { verified_at: iso(Date.now() - 3600_000) })]);
  const g = fakePlay(() => ({ kind: 'ok', subscription: googleSub({ state: 'SUBSCRIPTION_STATE_EXPIRED' }) }));
  const m = await svc(admin, g.play).resolve(USER);
  assert.equal(m.tier, 'free');
  assert.equal(admin.rows[0].state, 'expired');
});

test('resolve: provider unavailable on stale row => free + unavailable, never granted', async () => {
  const admin = fakeAdmin([row('t1', { verified_at: iso(Date.now() - 3600_000) })]);
  const m = await svc(admin, fakePlay(() => ({ kind: 'unavailable' })).play).resolve(USER);
  assert.equal(m.tier, 'free');
  assert.equal(m.verification, 'unavailable');
});

test('resolve: stale row, Google ok but storage write fails => free', async () => {
  const admin = fakeAdmin([row('t1', { verified_at: iso(Date.now() - 3600_000) })], { applyError: true });
  const m = await svc(admin, fakePlay(() => ({ kind: 'ok', subscription: googleSub() })).play).resolve(USER);
  assert.equal(m.tier, 'free');
});

test('resolve: storage read failure => free + unavailable', async () => {
  const m = await svc(fakeAdmin([row('t1')], { readError: true }), noGoogle().play).resolve(USER);
  assert.equal(m.tier, 'free');
  assert.equal(m.verification, 'unavailable');
});

test('resolve: expired token is re-checked and recovers after Google reports a renewal', async () => {
  const admin = fakeAdmin([row('renewed', { state: 'expired', expires_at: iso(Date.now() - 2 * DAY), verified_at: iso(Date.now() - 3 * DAY) })]);
  const g = fakePlay(() => ({ kind: 'ok', subscription: googleSub() }));
  const m = await svc(admin, g.play).resolve(USER);
  assert.deepEqual(g.looked, ['renewed']);
  assert.equal(m.tier, 'pendamping');
  assert.equal(admin.rows[0].state, 'active');
});

test('resolve: on_hold token recovers; recently checked, very old, or revoked tokens are not polled', async () => {
  const hold = fakeAdmin([row('hold', { state: 'on_hold', expires_at: iso(Date.now() - DAY), verified_at: iso(Date.now() - DAY) })]);
  assert.equal((await svc(hold, fakePlay(() => ({ kind: 'ok', subscription: googleSub() })).play).resolve(USER)).tier, 'pendamping');

  for (const r of [
    row('recent', { state: 'expired', expires_at: iso(Date.now() - DAY), verified_at: iso(Date.now() - 60_000) }),
    row('ancient', { state: 'expired', expires_at: iso(Date.now() - 90 * DAY), verified_at: iso(Date.now() - 80 * DAY) }),
    row('revoked', { state: 'expired', expires_at: null, verified_at: iso(Date.now() - 5 * DAY) }),
  ]) {
    const g = noGoogle();
    assert.equal((await svc(fakeAdmin([r]), g.play).resolve(USER)).tier, 'free', r.purchase_token);
  }
});

test('resolve: failed recovery lookup stays free and does not flag a verification outage', async () => {
  const admin = fakeAdmin([row('down', { state: 'expired', expires_at: iso(Date.now() - 2 * DAY), verified_at: iso(Date.now() - 3 * DAY) })]);
  const m = await svc(admin, fakePlay(() => ({ kind: 'unavailable' })).play).resolve(USER);
  assert.equal(m.tier, 'free');
  assert.equal(m.verification, 'ok');
});

test('verify claim=true: Google not_found on a token the caller already owns revokes exactly that token', async () => {
  const admin = fakeAdmin([row('mine'), row('other-valid', { expires_at: iso(Date.now() + 20 * DAY) })]);
  const r = await svc(admin, fakePlay(() => ({ kind: 'not_found' })).play).verifyToken(USER, 'mine', true);
  assert.equal(r.outcome, 'rejected');
  assert.equal(admin.rows.find((x) => x.purchase_token === 'mine')!.state, 'expired');
  assert.equal(admin.rows.find((x) => x.purchase_token === 'mine')!.expires_at, null);
  assert.equal(admin.rows.find((x) => x.purchase_token === 'other-valid')!.state, 'active');
  // the unrelated valid subscription still gives paid access, the revoked one does not
  assert.equal((await svc(admin, noGoogle().play).resolve(USER)).tier, 'pendamping');
});

test('verify claim=true: Google rejection (wrong account binding) on an owned token revokes it', async () => {
  const admin = fakeAdmin([row('mine')]);
  const g = fakePlay(() => ({ kind: 'ok', subscription: googleSub({ account: obfuscatedAccountId(OTHER) }) }));
  const r = await svc(admin, g.play).verifyToken(USER, 'mine', true);
  assert.deepEqual([r.outcome, r.reason], ['rejected', 'wrong_account']);
  assert.equal(admin.rows[0].state, 'expired');
  assert.equal((await svc(admin, noGoogle().play).resolve(USER)).tier, 'free');
});

test('verify claim=true: nonexistent token is rejected and nothing is created', async () => {
  const admin = fakeAdmin([]);
  const r = await svc(admin, fakePlay(() => ({ kind: 'not_found' })).play).verifyToken(USER, 'ghost', true);
  assert.equal(r.outcome, 'rejected');
  assert.equal(admin.rows.length, 0);
});

test('verify claim=true: another user\'s token is rejected but never revoked', async () => {
  const admin = fakeAdmin([row('theirs', { user_id: OTHER })]);
  const before = JSON.stringify(admin.rows);
  const r = await svc(admin, fakePlay(() => ({ kind: 'not_found' })).play).verifyToken(USER, 'theirs', true);
  assert.equal(r.outcome, 'rejected');
  assert.equal(JSON.stringify(admin.rows), before);
});

test('verify claim=true: provider outage or revoke storage failure does not revoke or grant', async () => {
  const admin = fakeAdmin([row('mine')]);
  assert.equal((await svc(admin, fakePlay(() => ({ kind: 'unavailable' })).play).verifyToken(USER, 'mine', true)).outcome, 'unavailable');
  assert.equal(admin.rows[0].state, 'active');
  const broken = fakeAdmin([row('mine')], { applyError: true });
  assert.equal((await svc(broken, fakePlay(() => ({ kind: 'not_found' })).play).verifyToken(USER, 'mine', true)).outcome, 'unavailable');
});

test('verify claim=true: valid new purchase is stored and grants; another owner is refused', async () => {
  const admin = fakeAdmin([]);
  const g = fakePlay(() => ({ kind: 'ok', subscription: googleSub() }));
  assert.equal((await svc(admin, g.play).verifyToken(USER, 'new', true)).outcome, 'verified');
  assert.equal((await svc(admin, noGoogle().play).resolve(USER)).tier, 'pendamping');
  const forOther = fakePlay(() => ({ kind: 'ok', subscription: googleSub({ account: obfuscatedAccountId(OTHER) }) }));
  assert.equal((await svc(admin, forOther.play).verifyToken(OTHER, 'new', true)).outcome, 'owned_by_other');
  assert.equal(admin.rows[0].user_id, USER);
  assert.equal(admin.rows[0].state, 'active');
});
