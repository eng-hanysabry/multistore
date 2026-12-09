import { ExecutionContext, Inject, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import {
  DEFAULT_IPV6_SUBNET_PREFIX,
  InjectThrottlerOptions,
  InjectThrottlerStorage,
  ThrottlerGuard,
  ThrottlerLimitDetail,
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
 * Two INDEPENDENT buckets run on each request (see auth-rate-limit-policy.ts for the values,
 * the rationale and the documented limitations):
 * - 'ip' (evaluated first): tracker is the trusted client IP alone.
 * - default (identity): tracker is the sha256 of the normalized identity alone. The client IP
 *   is deliberately NOT part of this key, so distributing attempts across many IPs does not
 *   buy a fresh identity budget.
 * Both keys are then hashed again by the library as
 * `${controller}-${handler}-${throttler}-${tracker}`, so no email address, password, code,
 * refresh token or access token is ever stored in a counter key or written to a log line.
 *
 * Only two values can become an identity: the user id of the already-verified access token
 * (which wins whenever it is present, so an authenticated caller cannot pick its own bucket by
 * changing a body field) and, for unauthenticated flows, the `email` field of the request body.
 * Every other body field (password, code, newPassword, refreshToken) is ignored on purpose.
 */

export interface AuthRateLimitRequest extends ClientIpRequest, RequestSecurity {
  body?: unknown;
}

const sha256 = (value: string): string => createHash('sha256').update(value).digest('hex');

/**
 * The identity this request is charged to, or undefined when it presents none. A verified
 * token wins before any body field is read: `password/change` is keyed on the caller's user id
 * no matter what the body says. The `user:` prefix keeps a user id from ever colliding with an
 * email address in the same bucket space.
 */
export function authIdentityOf(req: AuthRateLimitRequest): string | undefined {
  const userId = req.auth?.userId;
  if (typeof userId === 'string' && userId !== '') return `user:${userId}`;
  const body = req.body as { email?: unknown } | undefined;
  return normalizeAuthIdentity(body?.email);
}

/** Origin bucket tracker: the trusted client IP only. */
export function authIpTracker(req: AuthRateLimitRequest, config: AppConfig): string {
  return resolveClientIp(req, config.authRateLimit.trustedProxy, DEFAULT_IPV6_SUBNET_PREFIX);
}

/**
 * Identity bucket tracker: the hashed identity only, with no client IP in it, so the same
 * account shares one budget across every origin it is tried from.
 */
export function authIdentityTracker(req: AuthRateLimitRequest): string | undefined {
  const identity = authIdentityOf(req);
  return identity === undefined ? undefined : sha256(identity);
}

function requestOf(context: ExecutionContext): AuthRateLimitRequest {
  return context.switchToHttp().getRequest<AuthRateLimitRequest>();
}

/**
 * The throttler options for the auth module: per-handler limits resolved from the policy
 * table, the configured window and block durations, and the two independent trackers above.
 * Exported so the tests exercise the production wiring instead of a copy of it.
 *
 * Order matters: 'ip' is first, so every request that reaches the guard is counted against its
 * origin before the identity bucket is considered. A request the identity bucket then rejects
 * has still been counted by the ip bucket, which is what makes the ip counter a true per-origin
 * request ceiling (the reverse order would let a blocked identity generate uncounted requests).
 */
export function authThrottlerOptions(config: AppConfig): ThrottlerModuleOptions {
  return {
    ipv6SubnetPrefix: DEFAULT_IPV6_SUBNET_PREFIX,
    throttlers: [
      {
        name: 'ip',
        limit: (context) => authPolicyFor(context.getHandler().name).ip,
        ttl: config.authRateLimit.windowMs,
        blockDuration: config.authRateLimit.ipBlockMs,
        getTracker: (req) => authIpTracker(req as AuthRateLimitRequest, config),
      },
      {
        // Identity bucket (default, unnamed: suffix-free Retry-After / X-RateLimit-* headers).
        limit: (context) =>
          authPolicyFor(context.getHandler().name).identity ??
          (AUTH_RATE_LIMIT_FALLBACK.identity as number),
        ttl: config.authRateLimit.windowMs,
        blockDuration: config.authRateLimit.identityBlockMs,
        getTracker: (req) => authIdentityTracker(req as AuthRateLimitRequest) ?? '',
        // Two reasons to skip the identity bucket: the handler's policy has no identity
        // dimension at all (refresh, logout: their body carries a secret), or the request
        // presents no identity. A policy with no identity dimension is skipped even when the
        // body carries an email, so a client cannot create an identity bucket for those routes.
        skipIf: (context) => {
          const policy = authPolicyFor(context.getHandler().name);
          if (policy.identity === undefined) return true;
          return authIdentityOf(requestOf(context)) === undefined;
        },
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
    return authIdentityTracker(req) ?? authIpTracker(req, this.config);
  }

  /**
   * @nestjs/throttler suffixes header names with the throttler name ('-ip' here). The auth
   * contract keeps the standard Retry-After name whichever bucket was exceeded, so a client
   * and the documented 429 shape never depend on which of the two buckets tripped.
   */
  protected override setResponseHeader(
    res: Record<string, unknown>,
    name: string,
    value: string | number,
  ): void {
    super.setResponseHeader(res, name === 'Retry-After-ip' ? 'Retry-After' : name, value);
  }

  /**
   * On a 429 the library has only written Retry-After for the blocking bucket; the
   * X-RateLimit-* headers still describe whichever bucket was evaluated before it, which is
   * misleading. Rewrite all four standard headers from the detail of the bucket that actually
   * blocked the request, then throw as before (same ThrottlerException, same filter, same
   * RATE_LIMITED envelope).
   */
  protected override async throwThrottlingException(
    context: ExecutionContext,
    detail: ThrottlerLimitDetail,
  ): Promise<void> {
    const { res } = this.getRequestResponse(context);
    this.setResponseHeader(res, 'X-RateLimit-Limit', detail.limit);
    this.setResponseHeader(res, 'X-RateLimit-Remaining', 0);
    this.setResponseHeader(res, 'X-RateLimit-Reset', detail.timeToExpire);
    this.setResponseHeader(res, 'Retry-After', detail.timeToBlockExpire);
    await super.throwThrottlingException(context, detail);
  }
}
