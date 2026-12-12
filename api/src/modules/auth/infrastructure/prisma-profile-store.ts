import { PrismaClient } from '@prisma/client';
import { TxHandle } from '../../../common/tenancy/tenant-transaction-runner';
import { ProfileRow, ProfileStore } from '../domain/profile-ports';
import { ProfileLocale, ProfilePatch } from '../domain/profile-rules';

interface Row {
  id: string;
  email: string;
  display_name: string | null;
  locale: string;
}

const toProfile = (row: Row): ProfileRow => ({
  userId: row.id,
  email: row.email,
  displayName: row.display_name,
  locale: row.locale as ProfileLocale,
});

/**
 * The profile row through the ordinary application connection with app.user_id set. The
 * user_self and user_self_update policies do the ownership work: a statement naming another
 * user's id matches no row, which is why the store needs no ownership check of its own.
 */
export class PrismaProfileStore implements ProfileStore {
  async find(tx: TxHandle, userId: string): Promise<ProfileRow | null> {
    const rows = await (tx as PrismaClient).$queryRaw<Row[]>`
      SELECT id::text AS id, email, display_name, locale
      FROM users WHERE id = ${userId}::uuid`;
    const row = rows[0];
    return row ? toProfile(row) : null;
  }

  async update(tx: TxHandle, userId: string, patch: ProfilePatch): Promise<ProfileRow | null> {
    const client = tx as PrismaClient;
    const select = 'SELECT id::text AS id, email, display_name, locale FROM updated';
    let rows: Row[];
    if (patch.displayName !== undefined && patch.locale !== undefined) {
      rows = await client.$queryRawUnsafe<Row[]>(
        `WITH updated AS (UPDATE users SET display_name = $1, locale = $2, updated_at = now()
          WHERE id = $3::uuid RETURNING id, email, display_name, locale) ${select}`,
        patch.displayName,
        patch.locale,
        userId,
      );
    } else if (patch.displayName !== undefined) {
      rows = await client.$queryRawUnsafe<Row[]>(
        `WITH updated AS (UPDATE users SET display_name = $1, updated_at = now()
          WHERE id = $2::uuid RETURNING id, email, display_name, locale) ${select}`,
        patch.displayName,
        userId,
      );
    } else if (patch.locale !== undefined) {
      rows = await client.$queryRawUnsafe<Row[]>(
        `WITH updated AS (UPDATE users SET locale = $1, updated_at = now()
          WHERE id = $2::uuid RETURNING id, email, display_name, locale) ${select}`,
        patch.locale,
        userId,
      );
    } else {
      return this.find(tx, userId);
    }
    const row = rows[0];
    return row ? toProfile(row) : null;
  }
}
