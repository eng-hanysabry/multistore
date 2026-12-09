import { normalizeIp } from '@nestjs/throttler';
import { isIP } from 'node:net';

export type TrustedProxyMode = 'none' | 'vercel';

export interface ClientIpRequest {
  headers: Record<string, string | string[] | undefined>;
  socket?: { remoteAddress?: string };
  ip?: string;
}

/**
 * The client IP that a rate limiter may use as a tracking dimension (B4). Extracted from
 * PublicCatalogThrottlerGuard unchanged in G-12 so the public throttler and the auth
 * throttler (AuthThrottlerGuard) resolve the client through exactly the same rules and
 * cannot drift apart:
 * - trustedProxy 'none' (default; local runs, tests, and any deployment where the API
 *   origin is reachable directly from the internet): the tracker is the socket IP and
 *   every client-sent forwarded header is ignored, so a spoofed header can never mint a
 *   fresh counter identity.
 * - trustedProxy 'vercel': only the leftmost value of x-vercel-forwarded-for is trusted,
 *   because Vercel overwrites that header at its edge with the client IP it observed;
 *   x-forwarded-for is never read. This mode is valid only while the origin cannot be
 *   reached except through Vercel — see docs/ip5/IP5_step9_notes.md.
 * - A missing or malformed header value falls back to the socket IP (fail-closed: the
 *   fallback shares one counter instead of handing out fresh ones).
 * - IPv4 is used as observed; IPv6 is normalized to its /64 subnet so rotating interface
 *   identifiers within a subscriber prefix cannot reset the quota.
 */
export function resolveClientIp(
  req: ClientIpRequest,
  trustedProxy: TrustedProxyMode,
  ipv6SubnetPrefix: number,
): string {
  const socketIp = req.socket?.remoteAddress ?? req.ip ?? '';
  if (trustedProxy === 'vercel') {
    const header = req.headers['x-vercel-forwarded-for'];
    const first = (Array.isArray(header) ? header[0] : header)?.split(',')[0]?.trim();
    if (first && isIP(first) !== 0) {
      return normalizeIp(first, ipv6SubnetPrefix);
    }
  }
  return normalizeIp(socketIp, ipv6SubnetPrefix);
}
