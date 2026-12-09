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
import {
  ApiBearerAuth,
  ApiBody,
  ApiConflictResponse,
  ApiForbiddenResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiParam,
  ApiServiceUnavailableResponse,
  ApiTags,
  ApiTooManyRequestsResponse,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import { AdminErrorDto, AdminMembershipGrantDto, AdminMembershipViewDto } from './admin-dto';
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
@ApiTags('admin')
@ApiBearerAuth()
@ApiUnauthorizedResponse({
  type: AdminErrorDto,
  description: 'UNAUTHENTICATED: no usable session. Audited as REJECTED.',
})
@ApiForbiddenResponse({
  type: AdminErrorDto,
  description: 'FORBIDDEN or STEP_UP_REQUIRED. Audited as REJECTED.',
})
@ApiTooManyRequestsResponse({
  type: AdminErrorDto,
  description: 'Admin throttle (STM-24). Retry-After carries the seconds to wait.',
})
@ApiServiceUnavailableResponse({
  type: AdminErrorDto,
  description: 'UNAVAILABLE: the admin database is not configured or not reachable.',
})
@Controller('admin/tenants/:tenantId/memberships')
@UseGuards(AdminThrottlerGuard, SuperAdminGuard, StepUpGuard)
@UseFilters(AdminErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class AdminMembershipController {
  constructor(private readonly admin: AdminService) {}

  @Post()
  @ApiOperation({
    summary: 'S4 grant a Merchant membership',
    description: 'Requires a fresh D3 step-up. The tenant comes from the path and must exist.',
  })
  @ApiParam({ name: 'tenantId', format: 'uuid' })
  @ApiBody({ type: AdminMembershipGrantDto })
  @ApiOkResponse({ type: AdminMembershipViewDto })
  @ApiNotFoundResponse({ type: AdminErrorDto, description: 'NOT_FOUND: tenant or user missing.' })
  @ApiConflictResponse({ type: AdminErrorDto, description: 'CONFLICT: the membership exists.' })
  @AdminActionName(ADMIN_ACTIONS.membershipGrant)
  grantMembership(
    @Param('tenantId') tenantId: string,
    @Body() body: unknown,
    @Req() req: AdminRequest,
  ) {
    return this.admin.grantMembership(adminActorOf(req), tenantId, body);
  }

  @Delete(':userId')
  @ApiOperation({
    summary: 'S4 revoke a Merchant membership',
    description:
      'Requires a fresh D3 step-up. The row is kept and its status set, so a later grant reuses it.',
  })
  @ApiParam({ name: 'tenantId', format: 'uuid' })
  @ApiParam({ name: 'userId', format: 'uuid' })
  @ApiOkResponse({
    type: AdminMembershipViewDto,
    description: 'Revoked: the membership row is kept with status REVOKED. Audited as ALLOWED.',
  })
  @ApiNotFoundResponse({ type: AdminErrorDto, description: 'NOT_FOUND: no such membership.' })
  @AdminActionName(ADMIN_ACTIONS.membershipRevoke)
  revokeMembership(
    @Param('tenantId') tenantId: string,
    @Param('userId') userId: string,
    @Req() req: AdminRequest,
  ) {
    return this.admin.revokeMembership(adminActorOf(req), tenantId, userId);
  }
}
