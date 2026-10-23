// Pure logic for web3-sync: no I/O, no imports, so it runs under Deno (Edge
// Function) and Node (`node --experimental-strip-types`, see test/).

export interface Chain {
  id: number;
  name: string;
  symbol: string;
  /** CoinGecko id of the native coin, priced in IDR. */
  coingecko: string;
}

export const CHAINS: Record<number, Chain> = {
  1: { id: 1, name: 'Ethereum', symbol: 'ETH', coingecko: 'ethereum' },
  10: { id: 10, name: 'Optimism', symbol: 'ETH', coingecko: 'ethereum' },
  56: { id: 56, name: 'BNB Chain', symbol: 'BNB', coingecko: 'binancecoin' },
  137: { id: 137, name: 'Polygon', symbol: 'POL', coingecko: 'polygon-ecosystem-token' },
  8453: { id: 8453, name: 'Base', symbol: 'ETH', coingecko: 'ethereum' },
  42161: { id: 42161, name: 'Arbitrum', symbol: 'ETH', coingecko: 'ethereum' },
};

/**
 * USD stablecoins priced at 1 USD, matched by contract address only: scam
 * tokens routinely reuse the symbols "USDT"/"USDC", so symbols are never
 * trusted. Other tokens are skipped (their value cannot be priced reliably).
 */
export const STABLECOINS: Record<number, string[]> = {
  1: [
    '0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48', // USDC
    '0xdac17f958d2ee523a2206206994597c13d831ec7', // USDT
    '0x6b175474e89094c44da98b954eedeac495271d0f', // DAI
  ],
  10: [
    '0x0b2c639c533813f4aa9d7837caf62653d097ff85', // USDC
    '0x94b008aa00579c1307b0ef2c499ad98a8ce58e58', // USDT
    '0xda10009cbd5d07dd0cecc66161fc93d7c9000da1', // DAI
  ],
  56: [
    '0x55d398326f99059ff775485246999027b3197955', // USDT
    '0x8ac76a51cc950d9822d68b83fe1ad97b32cd580d', // USDC
  ],
  137: [
    '0x3c499c542cef5e3811e1192ce70d8cc03d5c3359', // USDC
    '0x2791bca1f2de4661ed88a30c99a7a9449aa84174', // USDC.e
    '0xc2132d05d31c914a87c6611c10748aeb04b58e8f', // USDT
    '0x8f3cf7ad23cd3cadbd9735aff958023239c6a063', // DAI
  ],
  8453: [
    '0x833589fcd6edb6e08f4c7c32d4f71b54bda02913', // USDC
    '0xd9aaec86b65d86f6a7b5b1b0c42ffa531710b6ca', // USDbC
    '0x50c5725949a6f0c72e6c4a641f24049a917db0cb', // DAI
  ],
  42161: [
    '0xaf88d065e77c8cc2239327c5edb3a432268e5831', // USDC
    '0xff970a61a04b1ca14834a43f5de4533ebddb5cc8', // USDC.e
    '0xfd086bc7cd5c481dcc9c85ebe478a1c0b69fcbb9', // USDT
    '0xda10009cbd5d07dd0cecc66161fc93d7c9000da1', // DAI
  ],
};

/** Etherscan V2 `txlist` row (fields used here). */
export interface NormalTx {
  hash: string; from: string; to: string; value: string;
  timeStamp: string; blockNumber: string; isError?: string;
  gasUsed: string; gasPrice: string;
}
/** Etherscan V2 `txlistinternal` row. */
export interface InternalTx {
  hash: string; from: string; to: string; value: string;
  timeStamp: string; blockNumber: string; isError?: string;
}
/** Etherscan V2 `tokentx` (ERC-20) row. */
export interface TokenTx {
  hash: string; from: string; to: string; value: string;
  timeStamp: string; blockNumber: string;
  contractAddress: string; tokenSymbol: string; tokenDecimal: string;
}

export interface Leg { dir: 'in' | 'out'; symbol: string; amount: string; idr: number }

export interface Activity {
  chain_id: number;
  tx_hash: string;
  timestamp: number;
  kind: 'receive' | 'send' | 'swap' | 'contract' | 'failed';
  legs: Leg[];
  net_idr: number;
  gas_idr: number;
  category: 'Kripto Masuk' | 'Kripto Keluar' | 'Swap Kripto' | null;
  label: string;
}

/** IDR per 1 unit of the asset at `timestamp` (seconds), or undefined. */
export type PriceAt = (asset: 'native' | 'usd', timestamp: number) => number | undefined;

export class MissingPrice extends Error {}

/** Exact decimal string for a raw integer amount (wei / token units). */
export function units(raw: string, decimals: number): string {
  const v = BigInt(raw || '0');
  if (decimals === 0) return v.toString();
  const base = 10n ** BigInt(decimals);
  const whole = v / base;
  const frac = (v % base).toString().padStart(decimals, '0').replace(/0+$/, '');
  return frac ? `${whole}.${frac}` : whole.toString();
}

function shortAmount(amount: string): string {
  const n = Number(amount);
  if (n === 0) return '0';
  if (n >= 1000) return n.toLocaleString('en-US', { maximumFractionDigits: 2 });
  return Number(n.toPrecision(6)).toString();
}

const lower = (s: string | undefined) => (s ?? '').toLowerCase();

/**
 * Groups one chain's Etherscan rows by tx hash into wallet activity with IDR
 * values. Self-transfers are ignored; gas is charged only when this wallet
 * sent the transaction (including failed ones). Throws [MissingPrice] if any
 * value cannot be priced, so the caller keeps the cursor and retries later.
 */
export function buildActivities(
  wallet: string,
  chain: Chain,
  rows: { normal: NormalTx[]; internal: InternalTx[]; tokens: TokenTx[] },
  priceAt: PriceAt,
): Activity[] {
  const me = lower(wallet);
  const stables = new Set(STABLECOINS[chain.id] ?? []);
  const groups = new Map<string, { ts: number; legs: Leg[]; gasWei: bigint; failed: boolean; touched: boolean }>();
  const group = (hash: string, ts: string) => {
    const key = lower(hash);
    let g = groups.get(key);
    if (!g) groups.set(key, (g = { ts: Number(ts), legs: [], gasWei: 0n, failed: false, touched: false }));
    return g;
  };
  const price = (asset: 'native' | 'usd', ts: number) => {
    const p = priceAt(asset, ts);
    if (p === undefined || !Number.isFinite(p) || p <= 0) {
      throw new MissingPrice(`${asset === 'native' ? chain.symbol : 'USD'} @ ${ts}`);
    }
    return p;
  };
  const leg = (g: { ts: number; legs: Leg[] }, dir: 'in' | 'out', symbol: string, amount: string, asset: 'native' | 'usd') => {
    if (Number(amount) === 0) return;
    g.legs.push({ dir, symbol, amount, idr: Number(amount) * price(asset, g.ts) });
  };

  for (const tx of rows.normal) {
    const from = lower(tx.from), to = lower(tx.to);
    if (from !== me && to !== me) continue;
    const g = group(tx.hash, tx.timeStamp);
    g.touched = true;
    const failed = tx.isError === '1';
    if (from === me) {
      g.gasWei += BigInt(tx.gasUsed || '0') * BigInt(tx.gasPrice || '0');
      g.failed ||= failed;
    }
    if (failed || from === to) continue;
    const amount = units(tx.value, 18);
    if (from === me) leg(g, 'out', chain.symbol, amount, 'native');
    else leg(g, 'in', chain.symbol, amount, 'native');
  }
  for (const tx of rows.internal) {
    const from = lower(tx.from), to = lower(tx.to);
    if (tx.isError === '1' || from === to || (from !== me && to !== me)) continue;
    const g = group(tx.hash, tx.timeStamp);
    g.touched = true;
    leg(g, to === me ? 'in' : 'out', chain.symbol, units(tx.value, 18), 'native');
  }
  for (const tx of rows.tokens) {
    const from = lower(tx.from), to = lower(tx.to);
    if (!stables.has(lower(tx.contractAddress))) continue;
    if (from === to || (from !== me && to !== me)) continue;
    const g = group(tx.hash, tx.timeStamp);
    g.touched = true;
    const decimals = Number(tx.tokenDecimal);
    if (!Number.isInteger(decimals) || decimals < 0 || decimals > 36) continue;
    leg(g, to === me ? 'in' : 'out', tx.tokenSymbol.slice(0, 12), units(tx.value, decimals), 'usd');
  }

  const out: Activity[] = [];
  for (const [hash, g] of groups) {
    if (!g.touched || !/^0x[0-9a-f]{64}$/.test(hash)) continue;
    const gasIdr = g.gasWei > 0n ? Math.round(Number(units(g.gasWei.toString(), 18)) * price('native', g.ts)) : 0;
    const inIdr = g.legs.filter((l) => l.dir === 'in').reduce((s, l) => s + l.idr, 0);
    const outIdr = g.legs.filter((l) => l.dir === 'out').reduce((s, l) => s + l.idr, 0);
    const hasIn = g.legs.some((l) => l.dir === 'in'), hasOut = g.legs.some((l) => l.dir === 'out');
    if (!hasIn && !hasOut && gasIdr === 0) continue;
    const kind: Activity['kind'] = g.failed && !hasIn && !hasOut ? 'failed'
      : hasIn && hasOut ? 'swap' : hasIn ? 'receive' : hasOut ? 'send' : 'contract';
    const net = Math.round(inIdr - outIdr);
    const category = net === 0 ? null
      : kind === 'swap' ? 'Swap Kripto' : net > 0 ? 'Kripto Masuk' : 'Kripto Keluar';
    const legText = g.legs.map((l) => `${l.dir === 'in' ? '+' : '−'}${shortAmount(l.amount)} ${l.symbol}`).join(' ');
    const label = [chain.name, legText || (kind === 'failed' ? 'Transaksi gagal' : 'Interaksi kontrak'),
      `${hash.slice(0, 10)}…`].join(' · ');
    out.push({
      chain_id: chain.id,
      tx_hash: hash,
      timestamp: g.ts,
      kind,
      legs: g.legs.map((l) => ({ ...l, idr: Math.round(l.idr) })),
      net_idr: net,
      gas_idr: gasIdr,
      category,
      label,
    });
  }
  return out.sort((a, b) => a.timestamp - b.timestamp);
}

/**
 * Last block whose rows are guaranteed complete. When a list hit the page
 * limit, its last block may be partially returned, so stop one block before.
 */
export function safeEndBlock(head: number, lists: { blockNumber: string }[][], pageSize: number): number {
  let end = head;
  for (const list of lists) {
    if (list.length >= pageSize) {
      end = Math.min(end, Number(list[list.length - 1].blockNumber) - 1);
    }
  }
  return end;
}

/** Nearest price by time from CoinGecko `[ms, price][]` series. */
export function nearestPrice(series: [number, number][], timestamp: number): number | undefined {
  let best: [number, number] | undefined;
  for (const point of series) {
    if (!best || Math.abs(point[0] - timestamp * 1000) < Math.abs(best[0] - timestamp * 1000)) best = point;
  }
  // Reject points more than 2 days away; better to retry than misprice.
  return best && Math.abs(best[0] - timestamp * 1000) <= 2 * 86400_000 ? best[1] : undefined;
}

/** Verified EVM addresses of a Supabase user's "web3" identities. */
export function walletAddressesOf(user: { identities?: { provider?: string }[] | null }): string[] {
  const found = new Set<string>();
  for (const identity of user.identities ?? []) {
    if (identity.provider !== 'web3') continue;
    const match = JSON.stringify(identity).match(/0x[0-9a-fA-F]{40}/);
    if (match) found.add(match[0].toLowerCase());
  }
  return [...found];
}

export function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}
