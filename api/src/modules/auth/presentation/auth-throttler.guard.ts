import { ExecutionContext, Inject, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import {
  DEFAULT_IPV6_SUBNET_PREFIX,
  InjectThrottlerOptions,
  InjectThrottlerStorage,
  ThrottlerGuard,
  ThrottlerModuleOptions,
  ThrottlerStorage,
} from '@nestjs/throttler';
import { createHash } from 'node:crypto';
import { RequestSecurity } from '../../../common/auth/request-security';
import { AppConfig } from '../../../common/config/app-config';
import { APP_CONFIG } from '../../../common/config/config.token';
import { ClientIpRequest, resolveClientIp } from '../../../common/http/trusted-client-ip';
import {
  AUTH_RATE_LIMIT_FALLBACK,
  authPolicyFor,
  normalizeAuthIdentity,
} from '../domain/auth-rate-limit-policy';

/**
 * G-12: rate limiting for the auth endpoints (section 9). Every /auth route is covered by
 * @UseGuards(AuthThrottlerGuard) on AuthController; nothing else in the app is affected,
 * because there is no global APP_GUARD here (the same shape as the public catalog guard).
 *
 * Two buckets run on each request (see auth-rate-limit-policy.ts for the values and the
 * rationale): the unnamed default throttler is the identity bucket, and 'ip' is the origin
 * bucket. The default stays unnamed so the standard suffix-free Retry-After and
 * X-RateLimit-* headers are emitted, as the public catalog limiter does (B5).
 *
 * Tracking keys: the library hashes `${controller}-${handler}-${throttler}-${tracker}` into
 * a sha256 key, and this module hashes the identity into the tracker before that, so no
 * email address, password, code, refresh token or access token is ever stored in a counter
 * key or written to a log line. Only two values can become an identity:
 * - the `email` field of the request body (the address the flow will actually act on), and
 * - the user id of the already-verified access token, for the one authenticated route.
 * Every other body field (password, code, newPassword, refreshToken) is ignored on purpose.
 */

export interface AuthRateLimitRequest extends ClientIpRequest, RequestSecurity {
  body?: unknown;
}

const sha256 = (value: string): string => createHash('sha256').update(value).digest('hex');

/**
 * The identity this request is charged to, or undefined when it presents none. The `user:`
 * prefix keeps a user id from ever colliding with an email address in the same bucket space.
 */
export function authIdentityOf(req: AuthRateLimitRequest): string | undefined {
  const body = req.body as { email?: unknown } | undefined;
  const email = normalizeAuthIdentity(body?.email);
  if (email !== undefined) return email;
  const userId = req.auth?.userId;
  return typeof userId === 'string' && userId !== '' ? `user:${userId}` : undefined;
}

/** Origin bucket tracker: the trusted client IP only. */
export function authIpTracker(req: AuthRateLimitRequest, config: AppConfig): string {
  return resolveClientIp(req, config.authRateLimit.trustedProxy, DEFAULT_IPV6_SUBNET_PREFIX);
}

/**
 * Identity bucket tracker: the trusted client IP plus the hashed identity. Pairing the two
 * means one origin cannot spend another origin's identity budget, and one identity cannot be
 * guessed at from many origins without also filling each origin's bucket.
 */
export function authIdentityTracker(req: AuthRateLimitRequest, config: AppConfig): string {
  const ip = authIpTracker(req, config);
  const identity = authIdentityOf(req);
  return identity === undefined ? ip : `${ip}|${sha256(identity)}`;
}

function requestOf(context: ExecutionContext): AuthRateLimitRequest {
  return context.switchToHttp().getRequest<AuthRateLimitRequest>();
}

/**
 * The throttler options for the auth module: per-handler limits resolved from the policy
 * table, the configured window and block durations, and the two trackers above. Exported so
 * the tests exercise the production wiring instead of a copy of it.
 */
export function authThrottlerOptions(config: AppConfig): ThrottlerModuleOptions {
  return {
    ipv6SubnetPrefix: DEFAULT_IPV6_SUBNET_PREFIX,
    throttlers: [
      {
        // Identity bucket (default, unnamed: suffix-free Retry-After / X-RateLimit-* headers).
        limit: (context) =>
          authPolicyFor(context.getHandler().name).identity ??
          (AUTH_RATE_LIMIT_FALLBACK.identity as number),
        ttl: config.authRateLimit.windowMs,
        blockDuration: config.authRateLimit.identityBlockMs,
        getTracker: (req) => authIdentityTracker(req as AuthRateLimitRequest, config),
        // Endpoints whose body carries a secret instead of an identity (refresh, logout)
        // have no identity dimension: the origin bucket is the only one that applies.
        skipIf: (context) => authIdentityOf(requestOf(context)) === undefined,
      },
      {
        name: 'ip',
        limit: (context) => authPolicyFor(context.getHandler().name).ip,
        ttl: config.authRateLimit.windowMs,
        blockDuration: config.authRateLimit.ipBlockMs,
        getTracker: (req) => authIpTracker(req as AuthRateLimitRequest, config),
      },
    ],
  };
}

/** Throttler guard for the auth endpoints. Behaviour comes from authThrottlerOptions. */
@Injectable()
export class AuthThrottlerGuard extends ThrottlerGuard {
  constructor(
    @InjectThrottlerOptions() options: ThrottlerModuleOptions,
    @InjectThrottlerStorage() storage: ThrottlerStorage,
    reflector: Reflector,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {
    super(options, storage, reflector);
  }

  protected override async getTracker(req: AuthRateLimitRequest): Promise<string> {
    return authIdentityTracker(req, this.config);
  }

  /**
   * @nestjs/throttler suffixes header names with the throttler name ('-ip' here). The auth
   * contract keeps the standard Retry-After name whichever bucket was exceeded, so a client
   * and the documented 429 shape never depend on which of the two buckets tripped. The
   * informational X-RateLimit-* headers keep their suffix so both buckets stay observable.
   */
  protected override setResponseHeader(
    res: Record<string, unknown>,
    name: string,
    value: string | number,
  ): void {
    super.setResponseHeader(res, name === 'Retry-After-ip' ? 'Retry-After' : name, value);
  }
}
