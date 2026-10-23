// ai-proxy: server-side AI calls for the app (AI Coach, AI Feedback, importer AI fallback).
// The Gemini/OpenRouter key stays here as a secret instead of shipping inside the APK.
// Auth: the caller's Supabase JWT (verify_jwt). Rate limit: ai_usage_take() per user per day.
// Daily allowance is decided here from the server-verified membership: AI_FREE_DAILY_LIMIT (default 5) or
// AI_PENDAMPING_DAILY_LIMIT (default 30), shared by coach, feedback and AI receipt calls. Nothing the client sends picks the tier.
// Secrets: GEMINI_API_KEY (or OPENROUTER_API_KEY + AI_PROVIDER=openrouter), OPENROUTER_MODEL (optional),
//          AI_FREE_DAILY_LIMIT, AI_PENDAMPING_DAILY_LIMIT and the membership secrets (see supabase/functions/membership).
import { createClient } from 'npm:@supabase/supabase-js@2';
import { MembershipService } from '../_shared/membership_service.ts';
import { dailyLimitFor, loadConfig, quotaInfo, type Tier } from '../_shared/membership_policy.ts';

const env = (k: string) => Deno.env.get(k)?.trim() ?? '';
const admin = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } });
const cfg = loadConfig(env);
const memberships = new MembershipService(admin, cfg, Deno.env.get('GOOGLE_PLAY_SERVICE_ACCOUNT_JSON') ?? '');
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

const MAX_PROMPT = 20_000;
const MAX_IMAGE_B64 = 6_000_000; // ~4.5 MB image

async function gemini(prompt: string, image?: { data: string; mime: string }): Promise<string> {
  const parts: unknown[] = [{ text: prompt }];
  if (image) parts.push({ inline_data: { mime_type: image.mime, data: image.data } });
  const res = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=${env('GEMINI_API_KEY')}`,
    { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ contents: [{ role: 'user', parts }] }) },
  );
  if (!res.ok) throw new Error(`gemini HTTP ${res.status}`);
  const body = await res.json();
  return (body.candidates?.[0]?.content?.parts ?? []).map((p: { text?: string }) => p.text ?? '').join('');
}

async function openrouter(prompt: string, image?: { data: string; mime: string }): Promise<string> {
  const content: unknown[] = [{ type: 'text', text: prompt }];
  if (image) content.push({ type: 'image_url', image_url: { url: `data:${image.mime};base64,${image.data}` } });
  const res = await fetch('https://openrouter.ai/api/v1/chat/completions', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${env('OPENROUTER_API_KEY')}` },
    body: JSON.stringify({ model: env('OPENROUTER_MODEL') || 'google/gemini-2.5-flash-lite', messages: [{ role: 'user', content }] }),
  });
  if (!res.ok) throw new Error(`openrouter HTTP ${res.status}`);
  const body = await res.json();
  return body.choices?.[0]?.message?.content ?? '';
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'method not allowed' }, 405);

  const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  const { data: auth, error: authError } = await admin.auth.getUser(token);
  if (authError || !auth?.user) return json({ error: 'unauthorized' }, 401);

  let input: { prompt?: unknown; image?: unknown; mimeType?: unknown };
  try {
    input = await req.json();
  } catch {
    return json({ error: 'invalid json' }, 400);
  }
  const prompt = typeof input.prompt === 'string' ? input.prompt : '';
  if (!prompt || prompt.length > MAX_PROMPT) return json({ error: 'prompt missing or too long' }, 400);
  let image: { data: string; mime: string } | undefined;
  if (typeof input.image === 'string') {
    const mime = typeof input.mimeType === 'string' ? input.mimeType : '';
    if (!/^image\/(jpeg|png|webp)$/.test(mime) || input.image.length > MAX_IMAGE_B64) return json({ error: 'invalid image' }, 400);
    image = { data: input.image, mime };
  }

  // Tier comes from authoritative server state (tokens re-verified with Google when stale). Any failure → free allowance.
  let tier: Tier = 'free';
  let membershipState = 'free';
  let expiresAt: string | null = null;
  try {
    const m = await memberships.resolve(auth.user.id);
    tier = m.tier;
    membershipState = m.state;
    expiresAt = m.expiresAt;
  } catch (e) {
    console.error('ai-proxy membership check failed', (e as Error).message);
  }
  const limit = dailyLimitFor(tier, cfg);

  // Per-user daily quota (atomic; raises when exceeded and rolls the increment back).
  const { data: used, error: quotaError } = await admin.rpc('ai_usage_take', { p_user: auth.user.id, p_limit: limit });
  if (quotaError) {
    if (quotaError.code === 'P0001' || /limit reached/i.test(quotaError.message ?? '')) {
      return json({ error: 'daily AI limit reached', code: 'ai_quota_exceeded', quota: quotaInfo(tier, limit, limit, Date.now()) }, 429);
    }
    console.error('ai-proxy quota error', quotaError.code ?? '');
    return json({ error: 'quota unavailable' }, 503);
  }
  const quota = quotaInfo(tier, limit, Number(used) || 0, Date.now());

  try {
    const text = env('AI_PROVIDER').toLowerCase() === 'openrouter' ? await openrouter(prompt, image) : await gemini(prompt, image);
    // Log size only — never the prompt (it contains financial summaries).
    console.log(JSON.stringify({ user: auth.user.id, promptChars: prompt.length, hasImage: !!image, outChars: text.length }));
    return json({ text, quota, membership: { tier, state: membershipState, expiresAt } });
  } catch (e) {
    console.error('ai-proxy upstream error', (e as Error).message);
    return json({ error: 'AI service unavailable' }, 502);
  }
});
