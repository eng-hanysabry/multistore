import { Controller, Get, UseFilters, UseGuards, UseInterceptors } from '@nestjs/common';
import { PrivateNoStoreInterceptor } from '../../../common/http/private-no-store.interceptor';
import { AdminStatusService } from '../application/admin-status-service';
import { AdminErrorFilter } from './admin-error.filter';
import { AdminThrottlerGuard } from './admin-throttler.guard';
import { SuperAdminGuard } from './super-admin.guard';

/**
 * S6 (spec 19.3): system status. Database readiness and mail status, read from the ports the
 * health endpoints already use. No Gmail call, no credential, no driver message, and no audit
 * row (the specification marks this operation as not audited).
 *
 * The handler needs no actor of its own; SuperAdminGuard still requires one and still audits a
 * refusal.
 */
@Controller('admin/status')
@UseGuards(AdminThrottlerGuard, SuperAdminGuard)
@UseFilters(AdminErrorFilter)
@UseInterceptors(PrivateNoStoreInterceptor)
export class AdminStatusController {
  constructor(private readonly status: AdminStatusService) {}

  @Get()
  getStatus() {
    return this.status.status();
  }
}
