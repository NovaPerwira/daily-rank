// membership: verify / restore Google Play subscriptions and report the account's real membership + AI quota.
// Auth: caller's Supabase JWT, checked with auth.getUser. The client only sends purchase tokens; product, base plan,
// expiry, account binding and tier are all decided here from Google's answer.
// Secrets (names only): SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, GOOGLE_PLAY_SERVICE_ACCOUNT_JSON, PLAY_PACKAGE_NAME,
//   MEMBERSHIP_PRODUCT_ID, MEMBERSHIP_BASE_PLANS, MEMBERSHIP_REVALIDATE_SECONDS, MEMBERSHIP_ALLOW_TEST_PURCHASES,
//   AI_FREE_DAILY_LIMIT, AI_PENDAMPING_DAILY_LIMIT.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { MembershipService, type VerifyResult } from '../_shared/membership_service.ts';
import { dailyLimitFor, loadConfig, quotaInfo, utcDay } from '../_shared/membership_policy.ts';

const env = (k: string) => Deno.env.get(k)?.trim() ?? '';
const admin = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
const cfg = loadConfig(env);
const service = new MembershipService(admin, cfg, Deno.env.get('GOOGLE_PLAY_SERVICE_ACCOUNT_JSON') ?? '');

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

const MAX_TOKENS = 5;
const MAX_TOKEN_CHARS = 4096;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'method not allowed' }, 405);

  const jwt = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  const { data: auth, error: authError } = await admin.auth.getUser(jwt);
  if (authError || !auth?.user) return json({ error: 'unauthorized' }, 401);
  const userId = auth.user.id;

  let input: { action?: unknown; purchases?: unknown };
  try {
    input = await req.json();
  } catch {
    return json({ error: 'invalid json' }, 400);
  }
  const action = input.action;
  if (action !== 'status' && action !== 'verify' && action !== 'restore') return json({ error: 'invalid action' }, 400);

  const tokens: string[] = [];
  if (action !== 'status') {
    const list = Array.isArray(input.purchases) ? input.purchases : [];
    for (const p of list.slice(0, MAX_TOKENS)) {
      const t = (p as { purchaseToken?: unknown })?.purchaseToken;
      if (typeof t === 'string' && t.length > 0 && t.length <= MAX_TOKEN_CHARS && !tokens.includes(t)) tokens.push(t);
    }
  }

  const results: VerifyResult[] = [];
  for (const t of tokens) results.push(await service.verifyToken(userId, t, true));

  const membership = await service.resolve(userId);
  // Quota shown to the user: same numbers ai-proxy enforces.
  const limit = dailyLimitFor(membership.tier, cfg);
  const { data: usage } = await admin.from('ai_usage').select('calls').eq('user_id', userId).eq('day', utcDay(Date.now())).maybeSingle();
  const quota = quotaInfo(membership.tier, limit, Number(usage?.calls ?? 0), Date.now());

  // Log counts only: never tokens, never identities beyond the opaque user id.
  console.log(JSON.stringify({ fn: 'membership', action, user: userId, tokens: tokens.length, outcomes: results.map((r) => r.outcome), tier: membership.tier }));
  return json({
    membership,
    quota,
    purchaseAvailable: service.purchaseAvailable,
    // The configured daily AI allowances, so the app can compare plans without hardcoding numbers.
    allowances: { free: dailyLimitFor('free', cfg), pendamping: dailyLimitFor('pendamping', cfg) },
    results: results.map((r) => ({ outcome: r.outcome, state: r.state ?? null, reason: r.reason ?? null, acknowledged: r.acknowledged ?? null })),
  });
});
