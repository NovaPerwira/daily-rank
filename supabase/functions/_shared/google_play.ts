// Google Play Developer API client (service account) for subscription verification.
// Credentials come from the GOOGLE_PLAY_SERVICE_ACCOUNT_JSON secret; nothing is hardcoded and no token is logged.
import type { GoogleSubscription } from './membership_policy.ts';

const SCOPE = 'https://www.googleapis.com/auth/androidpublisher';
const REQUEST_TIMEOUT_MS = 8000;
const API = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications';

export interface ServiceAccount {
  client_email: string;
  private_key: string;
  token_uri?: string;
}

export type LookupResult =
  | { kind: 'ok'; subscription: GoogleSubscription }
  | { kind: 'not_found' }     // Google does not know this token (invalid / too old)
  | { kind: 'unavailable' };  // credentials, quota, network or any 5xx: we cannot tell

export const b64url = (data: ArrayBuffer | string): string => {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : new Uint8Array(data);
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};

export function parseServiceAccount(raw: string): ServiceAccount | null {
  try {
    const o = JSON.parse(raw);
    if (typeof o.client_email === 'string' && typeof o.private_key === 'string') return o as ServiceAccount;
  } catch { /* fall through */ }
  return null;
}

/** Builds the signed OAuth assertion (RS256). Exported for tests. */
export async function signAssertion(sa: ServiceAccount, nowSec: number): Promise<string> {
  const header = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email, scope: SCOPE, aud: sa.token_uri || 'https://oauth2.googleapis.com/token',
    iat: nowSec, exp: nowSec + 3300,
  }));
  const pem = sa.private_key.replace(/-----[A-Z ]+-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${header}.${claims}`));
  return `${header}.${claims}.${b64url(sig)}`;
}

export class GooglePlayClient {
  private cached: { token: string; expiresAt: number } | null = null;
  private sa: ServiceAccount;
  private packageName: string;

  constructor(sa: ServiceAccount, packageName: string) {
    this.sa = sa;
    this.packageName = packageName;
  }

  private async accessToken(): Promise<string | null> {
    const now = Date.now();
    if (this.cached && this.cached.expiresAt - 60_000 > now) return this.cached.token;
    try {
      const assertion = await signAssertion(this.sa, Math.floor(now / 1000));
      const res = await fetch(this.sa.token_uri || 'https://oauth2.googleapis.com/token', {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }),
        signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
      });
      if (!res.ok) return null;
      const body = await res.json();
      this.cached = { token: body.access_token, expiresAt: now + (Number(body.expires_in) || 3000) * 1000 };
      return this.cached.token;
    } catch {
      return null;
    }
  }

  /** purchases.subscriptionsv2.get for [token] under the configured package. */
  async getSubscription(purchaseToken: string): Promise<LookupResult> {
    const at = await this.accessToken();
    if (!at) return { kind: 'unavailable' };
    try {
      const res = await fetch(
        `${API}/${encodeURIComponent(this.packageName)}/purchases/subscriptionsv2/tokens/${encodeURIComponent(purchaseToken)}`,
        { headers: { Authorization: `Bearer ${at}` }, signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS) },
      );
      if (res.status === 400 || res.status === 404 || res.status === 410) return { kind: 'not_found' };
      if (!res.ok) return { kind: 'unavailable' };
      return { kind: 'ok', subscription: await res.json() };
    } catch {
      return { kind: 'unavailable' };
    }
  }

  /** Acknowledges a verified purchase. Idempotent: acknowledging twice is not an error for us. */
  async acknowledge(productId: string, purchaseToken: string): Promise<boolean> {
    const at = await this.accessToken();
    if (!at) return false;
    try {
      const res = await fetch(
        `${API}/${encodeURIComponent(this.packageName)}/purchases/subscriptions/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(purchaseToken)}:acknowledge`,
        { method: 'POST', headers: { Authorization: `Bearer ${at}`, 'Content-Type': 'application/json' }, body: '{}', signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS) },
      );
      return res.ok;
    } catch {
      return false;
    }
  }
}
