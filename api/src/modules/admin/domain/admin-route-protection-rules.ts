import {
  ADMIN_ROUTE_EXEMPTIONS,
  ADMIN_ROUTE_INVENTORY,
  AdminRouteSpec,
  adminRouteKey,
  isAdminPath,
} from './admin-route-inventory';

/**
 * IP-8 Phase 3 (plan section 7.2, 7.5): the pure half of the admin route protection check.
 *
 * It lives in the domain layer, with no framework import, for the same reason the rest of the
 * domain does: the rule "every /admin route is inventoried and guarded" must be testable without
 * booting Nest, and the guard identities are passed in rather than imported so the check can be
 * driven with the exact mistakes it exists to catch.
 */

export interface RegisteredRoute {
  readonly method: string;
  readonly path: string;
  readonly controller: string;
  readonly handler: string;
  /** Effective guards for this handler: controller-level plus handler-level, in Nest's order. */
  readonly guards: readonly unknown[];
}

export interface RouteProtectionOffender {
  readonly route: string;
  readonly problem:
    | 'not_in_inventory'
    | 'inventory_entry_not_registered'
    | 'missing_throttle_guard'
    | 'missing_super_admin_guard'
    | 'guard_order_wrong'
    | 'missing_step_up_guard'
    | 'unexpected_step_up_guard';
  readonly detail: string;
}

export interface RouteProtectionGuardTokens {
  /** Must run first, so a refused call cannot flood the audit table. */
  readonly throttle: unknown;
  readonly superAdmin: unknown;
  readonly stepUp: unknown;
}

export interface RouteProtectionOptions {
  readonly inventory?: readonly AdminRouteSpec[];
  readonly exemptions?: readonly string[];
  readonly guards: RouteProtectionGuardTokens;
}

/** Effective guards for a handler, controller level first, exactly as Nest resolves them. */
export function effectiveGuards(
  controllerGuards: readonly unknown[],
  handlerGuards: readonly unknown[],
): readonly unknown[] {
  return [...controllerGuards, ...handlerGuards];
}

/**
 * The whole check, as a pure function over the registered routes. Three things are enforced per
 * registered admin route:
 * 1. It appears in the inventory, or in the documented exemption list.
 * 2. Its effective guard list contains the throttle guard and the Super Admin guard, in that order.
 * 3. The step-up guard is present exactly when the inventory says the operation needs step-up (D3).
 */
export function auditAdminRouteProtection(
  registered: readonly RegisteredRoute[],
  options: RouteProtectionOptions,
): RouteProtectionOffender[] {
  const inventory = options.inventory ?? ADMIN_ROUTE_INVENTORY;
  const exemptions = options.exemptions ?? ADMIN_ROUTE_EXEMPTIONS;
  const { throttle, superAdmin, stepUp } = options.guards;
  const offenders: RouteProtectionOffender[] = [];
  const byKey = new Map(inventory.map((r) => [adminRouteKey(r), r]));
  const seen = new Set<string>();

  for (const route of registered) {
    const key = adminRouteKey(route);
    if (!isAdminPath(route.path)) continue;
    seen.add(key);

    if (exemptions.includes(key)) continue;

    const spec = byKey.get(key);
    if (!spec) {
      offenders.push({
        route: key,
        problem: 'not_in_inventory',
        detail: `${route.controller}.${route.handler} is registered under /admin but has no inventory row`,
      });
      continue;
    }

    const guards = route.guards;
    const throttleAt = guards.indexOf(throttle);
    const superAdminAt = guards.indexOf(superAdmin);
    const stepUpAt = guards.indexOf(stepUp);

    if (throttleAt === -1) {
      offenders.push({
        route: key,
        problem: 'missing_throttle_guard',
        detail: 'the admin throttle guard is not in the effective guard list',
      });
    }
    if (superAdminAt === -1) {
      offenders.push({
        route: key,
        problem: 'missing_super_admin_guard',
        detail: 'the Super Admin guard is not in the effective guard list',
      });
    }
    if (throttleAt !== -1 && superAdminAt !== -1 && throttleAt > superAdminAt) {
      offenders.push({
        route: key,
        problem: 'guard_order_wrong',
        detail: 'the admin throttle guard must run before the Super Admin guard',
      });
    }
    if (spec.stepUp && stepUpAt === -1) {
      offenders.push({
        route: key,
        problem: 'missing_step_up_guard',
        detail: `${spec.operation ?? key} requires step-up (D3) and the step-up guard is absent`,
      });
    }
    if (!spec.stepUp && stepUpAt !== -1) {
      offenders.push({
        route: key,
        problem: 'unexpected_step_up_guard',
        detail: 'the step-up guard is present on a route the inventory does not put behind step-up',
      });
    }
  }

  for (const spec of inventory) {
    const key = adminRouteKey(spec);
    if (!seen.has(key) && !exemptions.includes(key)) {
      offenders.push({
        route: key,
        problem: 'inventory_entry_not_registered',
        detail: `${spec.controller}.${spec.handler} is in the inventory but Nest registered no such route`,
      });
    }
  }

  return offenders;
}
