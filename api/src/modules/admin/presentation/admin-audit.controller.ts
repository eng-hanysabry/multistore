import {
  Controller,
  Get,
  Query,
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
import { AdminActionName, AdminRequest, SuperAdminGuard, adminActorOf } from './super-admin.guard';

/**
 * S5 (spec 19.3): read the audit log. The read is itself audited, so this controller never
 * bypasses the audit trail it exposes.
 *
 * Bounded and filtered on the server: keyset pagination with a maximum page of 100 rows, only
 * the known admin actions are filterable, and `detail` is never returned - the operator sees
 * who/what/when/outcome, never a stored payload.
 */
@Controller('admin/audit-log')
@UseGuards(AdminThrottlerGuard, SuperAdminGuard)
@UseFilters(AdminErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class AdminAuditController {
  constructor(private readonly admin: AdminService) {}

  @Get()
  @AdminActionName(ADMIN_ACTIONS.auditRead)
  listAuditLog(@Query() query: unknown, @Req() req: AdminRequest) {
    return this.admin.listAuditLog(adminActorOf(req), query);
  }
}
