import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

/**
 * STM-18: the ordinary API runtime must not read the admin credential. IP-8 introduces the
 * admin connection, so the tripwire now bounds it instead of forbidding it: only the config
 * parser and the admin module tree may mention the admin URL, the admin client or the
 * multistore_admin role, and the root module may import AdminModule to register it. Any
 * other module reaching for the admin credential still fails this test.
 */

const src = join(__dirname, '..', '..', 'src');
const adminTree = join('modules', 'admin') + '/';
const configParser = join('common', 'config', 'app-config.ts');
const rootModule = join('src', 'app.module.ts');

const sources = (dir: string): string[] =>
  readdirSync(dir).flatMap((name) => {
    const p = join(dir, name);
    return statSync(p).isDirectory() ? sources(p) : p.endsWith('.ts') ? [p] : [];
  });

const allowedForAdminCredential = (p: string): boolean =>
  p.endsWith(configParser) || p.includes(adminTree);

describe('STM-18: credential isolation (configuration)', () => {
  it('only the config parser and the admin module tree reference the admin database URL', () => {
    const offenders = sources(src).filter((p) => {
      if (allowedForAdminCredential(p)) return false;
      const text = readFileSync(p, 'utf8');
      return /ADMIN_DATABASE_URL|adminDatabaseUrl/.test(text);
    });
    expect(offenders).toEqual([]);
  });

  it('only the admin module tree defines an admin client or names the admin role', () => {
    const offenders = sources(src).filter((p) => {
      if (allowedForAdminCredential(p)) return false;
      if (p.endsWith(rootModule)) return !/import \{ AdminModule \}/.test(readFileSync(p, 'utf8'));
      return /AdminPrisma|AdminModule|multistore_admin/.test(readFileSync(p, 'utf8'));
    });
    expect(offenders).toEqual([]);
  });

  it('the admin module tree is the only importer of the admin Prisma client', () => {
    const importers = sources(src).filter(
      (p) => !allowedForAdminCredential(p) && /prisma-admin-database/.test(readFileSync(p, 'utf8')),
    );
    expect(importers).toEqual([]);
  });

  it('the runtime database URL logs in as multistore_app (config rule)', () => {
    const config = readFileSync(join(src, 'common', 'config', 'app-config.ts'), 'utf8');
    expect(config).toContain("REQUIRED_APP_ROLE = 'multistore_app'");
    expect(config).toContain('ADMIN_DATABASE_URL must log in as multistore_admin');
  });
});
