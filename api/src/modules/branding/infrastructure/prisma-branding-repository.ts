import { PrismaClient } from '@prisma/client';
import { TxHandle } from '../../../common/tenancy/tenant-transaction-runner';
import { BrandingRepository, BrandingRow, LogoMediaRow } from '../domain/branding-repository';

const txOf = (tx: TxHandle): PrismaClient => tx as PrismaClient;

interface Row {
  tenant_id: string;
  display_name: string;
  primary_color: string;
  secondary_color: string | null;
  logo_media_id: string | null;
  updated_at: string;
}

interface MediaRow {
  id: string;
  status: string;
  kind: string;
  content_type: string;
  drive_file_key: string | null;
  variants: unknown;
}

const SELECT =
  'SELECT tenant_id::text, display_name, primary_color, secondary_color, logo_media_id::text, updated_at::text FROM store_branding';

const map = (r: Row): BrandingRow => ({
  tenantId: r.tenant_id,
  displayName: r.display_name,
  primaryColor: r.primary_color,
  secondaryColor: r.secondary_color,
  logoMediaId: r.logo_media_id,
  updatedAt: r.updated_at,
});

const mapMedia = (r: MediaRow): LogoMediaRow => ({
  id: r.id,
  status: r.status,
  kind: r.kind,
  contentType: r.content_type,
  driveFileKey: r.drive_file_key,
  variants: r.variants,
});

/**
 * Branding persistence (IP-6 Step 2). RLS is the tenant + visibility boundary: public
 * reads see only ACTIVE tenants' rows (store_branding_public_read + tenant_self /
 * tenant_resolve), merchant reads see only the resolved tenant. The SELECT lists only
 * contract fields, so no internal column can be serialized by accident. All values are
 * bound parameters (STM-21).
 */
export class PrismaBrandingRepository implements BrandingRepository {
  async findPublicBranding(tx: TxHandle): Promise<BrandingRow | null> {
    const rows = await txOf(tx).$queryRawUnsafe<Row[]>(`${SELECT} LIMIT 1`);
    return rows[0] ? map(rows[0]) : null;
  }

  async findPublicContactDetails(tx: TxHandle): Promise<unknown | null> {
    const rows = await txOf(tx).$queryRawUnsafe<{ contact_details: unknown }[]>(
      'SELECT contact_details FROM tenants LIMIT 1',
    );
    return rows[0]?.contact_details ?? null;
  }

  async findForMerchant(tx: TxHandle): Promise<BrandingRow | null> {
    const rows = await txOf(tx).$queryRawUnsafe<Row[]>(`${SELECT} LIMIT 1`);
    return rows[0] ? map(rows[0]) : null;
  }

  async findContactForMerchant(tx: TxHandle): Promise<unknown | null> {
    const rows = await txOf(tx).$queryRawUnsafe<{ contact_details: unknown }[]>(
      'SELECT contact_details FROM tenants LIMIT 1',
    );
    return rows[0]?.contact_details ?? null;
  }

  /**
   * Branding fields only (DI-2): `logo_media_id` is never in this statement, so this legacy
   * path cannot move, clear or overwrite the merchant logo. A first insert leaves the column
   * at its default (null: a store has no logo until the lifecycle assigns one), and an
   * update leaves whatever the lifecycle last committed. The logo pointer is written only by
   * the merchant logo lifecycle (`MediaService` upload, removal and branding assignment),
   * under the `store_branding` row lock.
   */
  async upsert(tx: TxHandle, row: Omit<BrandingRow, 'updatedAt' | 'logoMediaId'>): Promise<void> {
    await txOf(tx).$executeRaw`
      INSERT INTO store_branding (tenant_id, display_name, primary_color, secondary_color, updated_at)
      VALUES (${row.tenantId}::uuid, ${row.displayName}, ${row.primaryColor}, ${row.secondaryColor}, now())
      ON CONFLICT (tenant_id) DO UPDATE SET
        display_name = EXCLUDED.display_name,
        primary_color = EXCLUDED.primary_color,
        secondary_color = EXCLUDED.secondary_color,
        updated_at = now()`;
  }

  async updateContactDetails(tx: TxHandle, details: unknown): Promise<void> {
    const json = JSON.stringify(details);
    await txOf(tx).$executeRaw`
      UPDATE tenants SET contact_details = ${json}::jsonb, updated_at = now()`;
  }

  async findMediaById(tx: TxHandle, mediaId: string): Promise<LogoMediaRow | null> {
    const rows = await txOf(tx).$queryRawUnsafe<MediaRow[]>(
      `SELECT id::text, status, kind, content_type, drive_file_key, variants FROM media_assets WHERE id = $1::uuid`,
      mediaId,
    );
    return rows[0] ? mapMedia(rows[0]) : null;
  }
}
