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
  AuthEndpointPolicy,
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
 * Two values can become an identity, and which one is used is a per-route decision from the
 * policy table's `identityFrom`, never inferred from the request: the user id of the verified
 * access token for routes that declare 'token' (password/change), and the `email` field of the
 * request body for routes that declare 'email' (every public credential and code route, even
 * when the request carries a valid bearer token). Every other body field (password, code,
 * newPassword, refreshToken) is ignored on purpose. Routes with no identity dimension (refresh,
 * logout) declare neither and are ip-only. The policy is resolved per route as
 * `Controller.method`, so the entry that applies is the one written for the controller the
 * request was routed to.
 */

export interface AuthRateLimitRequest extends ClientIpRequest, RequestSecurity {
  body?: unknown;
}

const sha256 = (value: string): string => createHash('sha256').update(value).digest('hex');

/**
 * The identity this request is charged to, or undefined when the route has no identity dimension
 * or the request presents none. The source comes from the route's policy: a public credential
 * route is always charged to the body email even when it carries a valid bearer token, and an
 * authenticated route is always charged to the verified token's user id even when the body
 * carries an email. There is no fallback between the two sources, so neither a token holder nor
 * a body field can move a request onto the other identity. The `user:` prefix keeps a user id
 * from ever colliding with an email address in the same bucket space.
 */
export function authIdentityOf(
  req: AuthRateLimitRequest,
  policy: AuthEndpointPolicy,
): string | undefined {
  switch (policy.identityFrom) {
    case 'token': {
      const userId = req.auth?.userId;
      return typeof userId === 'string' && userId !== '' ? `user:${userId}` : undefined;
    }
    case 'email': {
      const body = req.body as { email?: unknown } | undefined;
      return normalizeAuthIdentity(body?.email);
    }
    default:
      // No identity dimension on this route (refresh, logout): the body carries a secret.
      return undefined;
  }
}

/** Origin bucket tracker: the trusted client IP only. */
export function authIpTracker(req: AuthRateLimitRequest, config: AppConfig): string {
  return resolveClientIp(req, config.authRateLimit.trustedProxy, DEFAULT_IPV6_SUBNET_PREFIX);
}

/**
 * Identity bucket tracker: the hashed identity only, with no client IP in it, so the same
 * account shares one budget across every origin it is tried from.
 */
export function authIdentityTracker(
  req: AuthRateLimitRequest,
  policy: AuthEndpointPolicy,
): string | undefined {
  const identity = authIdentityOf(req, policy);
  return identity === undefined ? undefined : sha256(identity);
}

function requestOf(context: ExecutionContext): AuthRateLimitRequest {
  return context.switchToHttp().getRequest<AuthRateLimitRequest>();
}

/**
 * The policy for the route Nest is executing: the controller class and the handler method the
 * request was routed to, never the bare handler name. Every resolution path in this file (the
 * ip limit, the identity limit, both trackers, the skip rule, and the header values they
 * produce) goes through this one function, so no path can resolve a different entry than the
 * others, and a route on another controller can never inherit this module's entry for the same
 * method name (MINOR-1).
 */
export function authPolicyForContext(context: ExecutionContext): AuthEndpointPolicy {
  return authPolicyFor({
    controller: context.getClass().name,
    method: context.getHandler().name,
  });
}

/**
 * The throttler options for the auth module: per-route limits resolved from the policy table,
 * the configured window and block durations, and the two independent trackers above. Exported
 * so the tests exercise the production wiring instead of a copy of it.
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
        limit: (context) => authPolicyForContext(context).ip,
        ttl: config.authRateLimit.windowMs,
        blockDuration: config.authRateLimit.ipBlockMs,
        getTracker: (req) => authIpTracker(req as AuthRateLimitRequest, config),
      },
      {
        // Identity bucket (default, unnamed: suffix-free Retry-After / X-RateLimit-* headers).
        limit: (context) =>
          authPolicyForContext(context).identity ?? (AUTH_RATE_LIMIT_FALLBACK.identity as number),
        ttl: config.authRateLimit.windowMs,
        blockDuration: config.authRateLimit.identityBlockMs,
        getTracker: (req, context) =>
          authIdentityTracker(req as AuthRateLimitRequest, authPolicyForContext(context)) ?? '',
        // Two reasons to skip the identity bucket: the handler's policy has no identity
        // dimension at all (refresh, logout: their body carries a secret), or the request
        // presents no identity for the source that policy declares. A policy with no identity
        // dimension is skipped even when the body carries an email, so a client cannot create
        // an identity bucket for those routes.
        skipIf: (context) => {
          const policy = authPolicyForContext(context);
          if (policy.identity === undefined) return true;
          return authIdentityOf(requestOf(context), policy) === undefined;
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

  /**
   * Fallback tracker, used only for a throttler that has no getTracker of its own (both auth
   * throttlers define one). It resolves the identity from the same per-route policy, so this
   * path cannot pick a different identity source than the configured buckets.
   */
  protected override async getTracker(
    req: AuthRateLimitRequest,
    context?: ExecutionContext,
  ): Promise<string> {
    const policy = context === undefined ? undefined : authPolicyForContext(context);
    const identity = policy === undefined ? undefined : authIdentityTracker(req, policy);
    return identity ?? authIpTracker(req, this.config);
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
