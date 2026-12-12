import { Inject, Injectable, Logger, OnModuleInit, Optional } from '@nestjs/common';
import { GUARDS_METADATA, METHOD_METADATA, PATH_METADATA } from '@nestjs/common/constants';
import { RequestMethod } from '@nestjs/common';
import { ModulesContainer } from '@nestjs/core';
import { isAdminPath } from '../domain/admin-route-inventory';
import {
  RegisteredRoute,
  RouteProtectionGuardTokens,
  auditAdminRouteProtection,
} from '../domain/admin-route-protection-rules';
import { AdminThrottlerGuard } from './admin-throttler.guard';
import { StepUpGuard, SuperAdminGuard } from './super-admin.guard';

/**
 * IP-8 Phase 3: prove at boot that every registered `/admin/*` route is protected, not that a
 * guard class exists somewhere (plan section 7.2 and 7.5).
 *
 * The failure this exists for is specific: a controller-level `@UseGuards` protects the handlers
 * that were registered when it was written. A route added later on a different controller, a
 * handler that overrides the guard list, or a route mounted outside the admin module all look
 * protected in review and are not. So the check reads what Nest actually registered, compares it
 * with the inventory, and refuses to boot on any mismatch. The rules themselves live in
 * `domain/admin-route-protection-rules.ts`; this file only reads Nest's registry and supplies the
 * real guard classes. It sits in the presentation layer because it names the guards, and the
 * application layer must not depend on presentation (the import-boundary check enforces that).
 */

export const ADMIN_ROUTE_GUARDS: RouteProtectionGuardTokens = Object.freeze({
  throttle: AdminThrottlerGuard,
  superAdmin: SuperAdminGuard,
  stepUp: StepUpGuard,
});

const methodName = (method: number): string => RequestMethod[method] ?? String(method);

const toArray = (value: unknown): string[] => {
  if (value === undefined) return [''];
  if (Array.isArray(value)) return value.map((v) => String(v));
  return [String(value)];
};

const joinPaths = (base: string, path: string): string => {
  const parts = [base, path].map((p) => p.replace(/^\/+|\/+$/g, '')).filter((p) => p !== '');
  return `/${parts.join('/')}`;
};

/** Reads the registered routes out of the Nest module container (controllers, paths, guards). */
export function registeredRoutesOf(modules: ModulesContainer): RegisteredRoute[] {
  const out: RegisteredRoute[] = [];
  for (const moduleRef of modules.values()) {
    for (const wrapper of moduleRef.controllers.values()) {
      const instance = wrapper.instance as object | undefined;
      if (!instance) continue;
      const target = instance.constructor as { name: string; prototype: object };
      const controllerPaths = toArray(Reflect.getMetadata(PATH_METADATA, target) as unknown);
      const controllerGuards =
        (Reflect.getMetadata(GUARDS_METADATA, target) as unknown[] | undefined) ?? [];
      const prototype = target.prototype;
      for (const name of Object.getOwnPropertyNames(prototype)) {
        if (name === 'constructor') continue;
        const handler = (prototype as Record<string, unknown>)[name];
        if (typeof handler !== 'function') continue;
        const methodMeta = Reflect.getMetadata(METHOD_METADATA, handler) as number | undefined;
        if (methodMeta === undefined) continue;
        const handlerPaths = toArray(Reflect.getMetadata(PATH_METADATA, handler) as unknown);
        const handlerGuards =
          (Reflect.getMetadata(GUARDS_METADATA, handler) as unknown[] | undefined) ?? [];
        for (const base of controllerPaths) {
          for (const path of handlerPaths) {
            out.push({
              method: methodName(methodMeta),
              path: joinPaths(base, path),
              controller: target.name,
              handler: name,
              guards: [...controllerGuards, ...handlerGuards],
            });
          }
        }
      }
    }
  }
  return out;
}

/**
 * Boot-time enforcement. It runs before the app serves a request: an unprotected admin route is a
 * startup failure, which is the only moment it is still cheap to stop.
 */
@Injectable()
export class AdminRouteProtectionAssertion implements OnModuleInit {
  private readonly logger = new Logger(AdminRouteProtectionAssertion.name);

  constructor(@Optional() @Inject(ModulesContainer) private readonly modules?: ModulesContainer) {}

  onModuleInit(): void {
    if (!this.modules) return;
    const registered = registeredRoutesOf(this.modules);
    const offenders = auditAdminRouteProtection(registered, { guards: ADMIN_ROUTE_GUARDS });
    if (offenders.length === 0) {
      const adminRoutes = registered.filter((r) => isAdminPath(r.path));
      this.logger.log(
        `admin route protection verified: ${adminRoutes.length} routes, all inventoried and guarded`,
      );
      return;
    }
    const summary = offenders.map((o) => `${o.route}: ${o.problem} (${o.detail})`).join('; ');
    throw new Error(`Admin route protection check failed: ${summary}`);
  }
}
