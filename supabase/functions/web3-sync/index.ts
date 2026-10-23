// web3-sync: pulls on-chain activity for wallet-login accounts and records it
// as app transactions. Two callers:
//   * the app, with the user's JWT  -> syncs that user's verified wallet(s)
//   * pg_cron, with x-cron-secret    -> syncs the stalest tracked wallets
// Secrets: ETHERSCAN_API_KEY (required), WEB3_SYNC_CRON_SECRET (cron),
// COINGECKO_API_KEY (optional demo key), WEB3_CHAINS (default all supported).
import { createClient } from 'npm:@supabase/supabase-js@2';
import {
  buildActivities, Chain, CHAINS, constantTimeEqual, InternalTx, MissingPrice,
  nearestPrice, NormalTx, safeEndBlock, TokenTx, walletAddressesOf,
} from './logic.ts';

const PAGE = 1000;
const BACKFILL_DAYS = 30;
const USER_THROTTLE_MS = 60_000;
const CRON_BATCH = 20;

const env = (k: string) => Deno.env.get(k)?.trim() ?? '';
const admin = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), {
  auth: { persistSession: false },
});
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

interface WalletRow { id: string; user_id: string; address: string; cursors: Record<string, number>; last_synced_at: string | null }

// ── Etherscan V2 (one key, many chains), spaced to stay under 5 req/s ──────
let lastCall = 0;
async function etherscan<T>(chainId: number, params: Record<string, string>): Promise<T> {
  const wait = lastCall + 250 - Date.now();
  if (wait > 0) await new Promise((r) => setTimeout(r, wait));
  lastCall = Date.now();
  const url = new URL('https://api.etherscan.io/v2/api');
  url.search = new URLSearchParams({ chainid: String(chainId), ...params, apikey: env('ETHERSCAN_API_KEY') }).toString();
  const res = await fetch(url);
  if (!res.ok) throw new Error(`etherscan HTTP ${res.status}`);
  const body = await res.json();
  if (params.module === 'proxy') {
    if (typeof body.result !== 'string') throw new Error('etherscan proxy error');
    return body.result as T;
  }
  if (body.status === '1') return body.result as T;
  if (typeof body.message === 'string' && body.message.startsWith('No ')) return [] as T;
  throw new Error(`etherscan: ${typeof body.result === 'string' ? body.result : body.message}`);
}

const list = <T>(chain: Chain, action: string, address: string, start: number, end: number) =>
  etherscan<T[]>(chain.id, {
    module: 'account', action, address,
    startblock: String(start), endblock: String(end), page: '1', offset: String(PAGE), sort: 'asc',
  });

// ── Prices in IDR ──────────────────────────────────────────────────────────
async function coingeckoRange(coin: string, from: number, to: number): Promise<[number, number][]> {
  const url = `https://api.coingecko.com/api/v3/coins/${coin}/market_chart/range?vs_currency=idr&from=${from - 7200}&to=${to + 7200}`;
  const key = env('COINGECKO_API_KEY');
  const res = await fetch(url, { headers: key ? { 'x-cg-demo-api-key': key } : {} });
  if (!res.ok) throw new MissingPrice(`coingecko HTTP ${res.status}`);
  const body = await res.json();
  return Array.isArray(body.prices) ? body.prices : [];
}

let usdIdr: number | undefined;
async function usdToIdr(): Promise<number> {
  if (usdIdr) return usdIdr;
  for (const url of ['https://open.er-api.com/v6/latest/USD', 'https://api.exchangerate-api.com/v4/latest/USD']) {
    try {
      const rate = (await (await fetch(url)).json())?.rates?.IDR;
      if (typeof rate === 'number' && rate > 0) return (usdIdr = rate);
    } catch { /* try the next source */ }
  }
  throw new MissingPrice('USD/IDR');
}

// ── Sync ───────────────────────────────────────────────────────────────────
function configuredChains(): Chain[] {
  const ids = (env('WEB3_CHAINS') || Object.keys(CHAINS).join(',')).split(',').map(Number);
  return ids.filter((id) => CHAINS[id]).map((id) => CHAINS[id]);
}

async function syncWallet(wallet: WalletRow) {
  const items: unknown[] = [];
  const cursors: Record<string, number> = {};
  const errors: string[] = [];
  for (const chain of configuredChains()) {
    try {
      const head = parseInt(await etherscan<string>(chain.id, { module: 'proxy', action: 'eth_blockNumber' }), 16);
      const cursor = wallet.cursors?.[String(chain.id)];
      const start = cursor != null ? cursor + 1 : Number(await etherscan<string>(chain.id, {
        module: 'block', action: 'getblocknobytime', closest: 'after',
        timestamp: String(Math.floor(Date.now() / 1000) - BACKFILL_DAYS * 86400),
      }));
      if (!Number.isFinite(start) || start > head) continue;

      const normal = await list<NormalTx>(chain, 'txlist', wallet.address, start, head);
      const internal = await list<InternalTx>(chain, 'txlistinternal', wallet.address, start, head);
      const tokens = await list<TokenTx>(chain, 'tokentx', wallet.address, start, head);
      const end = safeEndBlock(head, [normal, internal, tokens], PAGE);
      const inRange = <T extends { blockNumber: string }>(rows: T[]) => rows.filter((r) => Number(r.blockNumber) <= end);
      const rows = { normal: inRange(normal), internal: inRange(internal), tokens: inRange(tokens) };

      const times = [...rows.normal, ...rows.internal, ...rows.tokens].map((r) => Number(r.timeStamp));
      let native: [number, number][] = [];
      if (rows.normal.length || rows.internal.length) {
        native = await coingeckoRange(chain.coingecko, Math.min(...times), Math.max(...times));
      }
      const usd = rows.tokens.length ? await usdToIdr() : undefined;

      items.push(...buildActivities(wallet.address, chain, rows, (asset, ts) =>
        asset === 'usd' ? usd : nearestPrice(native, ts)));
      cursors[String(chain.id)] = end;
    } catch (e) {
      // Cursor for this chain stays put, so the same range is retried next run.
      errors.push(`${chain.name}: ${e instanceof Error ? e.message : String(e)}`);
    }
  }
  const { data, error } = await admin.rpc('ingest_web3_activity', {
    p_wallet: wallet.id, p_items: items, p_cursors: cursors,
    p_error: errors.length ? errors.join('; ') : null,
  });
  if (error) throw new Error(`ingest failed: ${error.message}`);
  return { wallet: wallet.id, added: data as number, errors };
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (!env('ETHERSCAN_API_KEY')) return json({ error: 'ETHERSCAN_API_KEY not configured' }, 503);

  let wallets: WalletRow[] = [];
  const cronSecret = env('WEB3_SYNC_CRON_SECRET');
  const presented = req.headers.get('x-cron-secret') ?? '';

  if (presented && cronSecret && constantTimeEqual(presented, cronSecret)) {
    const { data, error } = await admin.from('web3_wallets')
      .select('id,user_id,address,cursors,last_synced_at')
      .eq('tracking_enabled', true)
      .order('last_synced_at', { ascending: true, nullsFirst: true })
      .limit(CRON_BATCH);
    if (error) return json({ error: error.message }, 500);
    wallets = data ?? [];
  } else {
    const jwt = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
    const { data: { user }, error } = await admin.auth.getUser(jwt);
    if (error || !user) return json({ error: 'unauthorized' }, 401);

    // Only addresses Supabase Auth verified via SIWE are ever tracked.
    const addresses = walletAddressesOf(user);
    if (!addresses.length) return json({ tracked: false, results: [] });
    const { error: upsertError } = await admin.from('web3_wallets').upsert(
      addresses.map((address) => ({ user_id: user.id, address })),
      { onConflict: 'user_id,address', ignoreDuplicates: true },
    );
    if (upsertError) return json({ error: upsertError.message }, 500);
    const { data, error: readError } = await admin.from('web3_wallets')
      .select('id,user_id,address,cursors,last_synced_at')
      .eq('user_id', user.id).eq('tracking_enabled', true);
    if (readError) return json({ error: readError.message }, 500);
    wallets = (data ?? []).filter((w) =>
      !w.last_synced_at || Date.now() - Date.parse(w.last_synced_at) > USER_THROTTLE_MS);
  }

  const results = [];
  for (const wallet of wallets) {
    try {
      results.push(await syncWallet(wallet));
    } catch (e) {
      results.push({ wallet: wallet.id, added: 0, errors: [e instanceof Error ? e.message : String(e)] });
    }
  }
  return json({ tracked: true, results });
});
