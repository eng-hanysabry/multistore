import {
  Body,
  Controller,
  Delete,
  Param,
  Post,
  Req,
  UseFilters,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { AdminService } from '../application/admin-service';
import { ADMIN_ACTIONS } from '../domain/admin-rules';
import { AdminErrorFilter } from './admin-error.filter';
import { AdminThrottlerGuard } from './admin-throttler.guard';
import {
  AdminActionName,
  AdminRequest,
  StepUpGuard,
  SuperAdminGuard,
  adminActorOf,
} from './super-admin.guard';

/**
 * S4 (spec 19.3): grant or revoke a Merchant membership for an explicit tenant. Both directions
 * require a fresh D3 step-up, enforced by the guard and again inside the service transaction.
 *
 * The tenant comes from the path and is validated server-side (the tenant must exist); a body
 * carrying a tenant value is rejected as an unknown field. A revoke keeps the membership row
 * and sets its status, so a later grant reuses the same row instead of duplicating it.
 */
@Controller('admin/tenants/:tenantId/memberships')
@UseGuards(AdminThrottlerGuard, SuperAdminGuard, StepUpGuard)
@UseFilters(AdminErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class AdminMembershipController {
  constructor(private readonly admin: AdminService) {}

  @Post()
  @AdminActionName(ADMIN_ACTIONS.membershipGrant)
  grantMembership(
    @Param('tenantId') tenantId: string,
    @Body() body: unknown,
    @Req() req: AdminRequest,
  ) {
    return this.admin.grantMembership(adminActorOf(req), tenantId, body);
  }

  @Delete(':userId')
  @AdminActionName(ADMIN_ACTIONS.membershipRevoke)
  revokeMembership(
    @Param('tenantId') tenantId: string,
    @Param('userId') userId: string,
    @Req() req: AdminRequest,
  ) {
    return this.admin.revokeMembership(adminActorOf(req), tenantId, userId);
  }
}
