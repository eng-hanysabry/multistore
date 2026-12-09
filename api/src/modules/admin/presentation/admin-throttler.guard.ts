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
  ADMIN_RATE_LIMIT_IDENTITY_BLOCK_MS,
  ADMIN_RATE_LIMIT_IP_BLOCK_MS,
  ADMIN_RATE_LIMIT_WINDOW_MS,
  AdminEndpointPolicy,
  adminPolicyFor,
} from '../domain/admin-rate-limit-policy';

/**
 * The admin rate limiter: the same @nestjs/throttler wiring the auth endpoints use, with its
 * own policy table. Two buckets, both resolved per route from the controller and handler Nest
 * actually selected:
 *
 * - 'ip' (evaluated first): the trusted client IP. Every admin request counts, including an
 *   unauthenticated one, which is what bounds the audit write a refusal performs.
 * - identity: only routes whose policy declares it (the step-up verification). The tracker is
 *   the sha256 of the verified token's user id, so a body field can never choose the bucket and
 *   no identifier is stored in a counter key.
 *
 * Storage is in-memory and therefore per instance; see the policy file. Authorization never
 * depends on this guard.
 */

export interface AdminRateLimitRequest extends ClientIpRequest, RequestSecurity {}

export function adminPolicyForContext(context: ExecutionContext): AdminEndpointPolicy {
  return adminPolicyFor({
    controller: context.getClass().name,
    method: context.getHandler().name,
  });
}

const sha256 = (value: string): string => createHash('sha256').update(value).digest('hex');

function ipTracker(req: AdminRateLimitRequest, config: AppConfig): string {
  return resolveClientIp(req, config.authRateLimit.trustedProxy, DEFAULT_IPV6_SUBNET_PREFIX);
}

function identityTracker(req: AdminRateLimitRequest): string | undefined {
  const userId = req.auth?.userId;
  return typeof userId === 'string' && userId !== '' ? sha256(`user:${userId}`) : undefined;
}

export function adminThrottlerOptions(config: AppConfig): ThrottlerModuleOptions {
  return {
    ipv6SubnetPrefix: DEFAULT_IPV6_SUBNET_PREFIX,
    throttlers: [
      {
        name: 'ip',
        limit: (context) => adminPolicyForContext(context).ip,
        ttl: ADMIN_RATE_LIMIT_WINDOW_MS,
        blockDuration: ADMIN_RATE_LIMIT_IP_BLOCK_MS,
        getTracker: (req) => ipTracker(req as AdminRateLimitRequest, config),
      },
      {
        limit: (context) => adminPolicyForContext(context).identity ?? 0,
        ttl: ADMIN_RATE_LIMIT_WINDOW_MS,
        blockDuration: ADMIN_RATE_LIMIT_IDENTITY_BLOCK_MS,
        getTracker: (req) => identityTracker(req as AdminRateLimitRequest) ?? '',
        // A route with no identity dimension is skipped entirely, and so is a request with no
        // verified user: an unauthenticated caller cannot mint identity buckets.
        skipIf: (context) => {
          const policy = adminPolicyForContext(context);
          if (policy.identity === undefined) return true;
          return (
            identityTracker(context.switchToHttp().getRequest<AdminRateLimitRequest>()) ===
            undefined
          );
        },
      },
    ],
  };
}

@Injectable()
export class AdminThrottlerGuard extends ThrottlerGuard {
  constructor(
    @InjectThrottlerOptions() options: ThrottlerModuleOptions,
    @InjectThrottlerStorage() storage: ThrottlerStorage,
    reflector: Reflector,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {
    super(options, storage, reflector);
  }

  /** Fallback tracker for a throttler without its own; both admin throttlers define one. */
  protected override async getTracker(req: AdminRateLimitRequest): Promise<string> {
    return identityTracker(req) ?? ipTracker(req, this.config);
  }

  /** The client-facing contract keeps the standard header name whichever bucket tripped. */
  protected override setResponseHeader(
    res: Record<string, unknown>,
    name: string,
    value: string | number,
  ): void {
    super.setResponseHeader(res, name === 'Retry-After-ip' ? 'Retry-After' : name, value);
  }

  /** Report the bucket that actually blocked, not the one evaluated before it. */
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
