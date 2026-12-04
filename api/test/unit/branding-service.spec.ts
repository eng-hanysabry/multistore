import { BrandingService } from '../../src/modules/branding/application/branding-service';
import {
  BrandingRepository,
  BrandingRow,
  LogoMediaRow,
} from '../../src/modules/branding/domain/branding-repository';
import { BrandingError } from '../../src/modules/branding/domain/branding-errors';
import { StorageProvider } from '../../src/modules/media/domain/storage-provider';
import { TxHandle } from '../../src/common/tenancy/tenant-transaction-runner';

/** Unit tests for branding use cases: validation policies, logo serving paths, scope mapping. */

const TENANT = '11111111-1111-4111-8111-111111111111';
const LOGO = '22222222-2222-4222-8222-222222222222';

const row = (over: Partial<BrandingRow> = {}): BrandingRow => ({
  tenantId: TENANT,
  displayName: 'Alpha',
  primaryColor: '#a1B2c3',
  secondaryColor: null,
  logoMediaId: null,
  updatedAt: '2026-11-28',
  ...over,
});

const logoMedia = (over: Partial<LogoMediaRow> = {}): LogoMediaRow => ({
  id: LOGO,
  status: 'ACTIVE',
  kind: 'STORE_LOGO',
  contentType: 'image/webp',
  driveFileKey: 'obj/logo/original',
  variants: { display: { key: 'obj/logo/display' }, thumb: { key: 'obj/logo/thumb' } },
  ...over,
});

class FakeRepo implements BrandingRepository {
  branding: BrandingRow | null = null;
  contact: unknown = null;
  media: LogoMediaRow | null = null;
  upserted: Omit<BrandingRow, 'updatedAt'>[] = [];
  contactWrites: unknown[] = [];
  findPublicBranding(): Promise<BrandingRow | null> {
    return Promise.resolve(this.branding);
  }
  findPublicContactDetails(): Promise<unknown | null> {
    return Promise.resolve(this.contact);
  }
  findForMerchant(): Promise<BrandingRow | null> {
    return Promise.resolve(this.branding);
  }
  findContactForMerchant(): Promise<unknown | null> {
    return Promise.resolve(this.contact);
  }
  upsert(_tx: TxHandle, r: Omit<BrandingRow, 'updatedAt'>): Promise<void> {
    this.upserted.push(r);
    this.branding = { ...r, updatedAt: '2026-11-28' };
    return Promise.resolve();
  }
  updateContactDetails(_tx: TxHandle, d: unknown): Promise<void> {
    this.contactWrites.push(d);
    this.contact = d;
    return Promise.resolve();
  }
  findMediaById(): Promise<LogoMediaRow | null> {
    return Promise.resolve(this.media);
  }
}

class FakeStorage implements StorageProvider {
  objects = new Map<string, Uint8Array>();
  store(): Promise<{ key: string; contentType: string; byteSize: number }> {
    throw new Error('unused');
  }
  retrieve(
    key: string,
  ): Promise<{ key: string; contentType: string; byteSize: number; bytes: Uint8Array } | null> {
    const bytes = this.objects.get(key);
    return Promise.resolve(
      bytes ? { key, contentType: 'image/webp', byteSize: bytes.length, bytes } : null,
    );
  }
  delete(): Promise<boolean> {
    throw new Error('unused');
  }
}

const runner = {
  run: <T>(_ctx: unknown, work: (tx: TxHandle) => Promise<T>): Promise<T> => work({} as TxHandle),
};

const pub = { tenantId: TENANT, tenantCode: 'alpha' };
const mer = { tenantId: TENANT, userId: '33333333-3333-4333-8333-333333333333' };

const make = () => {
  const repo = new FakeRepo();
  const storage = new FakeStorage();
  const svc = new BrandingService(runner as never, repo, storage);
  return { repo, storage, svc };
};

describe('BrandingService.getStoreProfile', () => {
  it('returns null when neither branding nor contact details exist', async () => {
    const { svc } = make();
    await expect(svc.getStoreProfile(pub)).resolves.toBeNull();
  });

  it('maps the public projection and builds logoUrl from the verified tenant code', async () => {
    const { repo, svc } = make();
    repo.branding = row({ logoMediaId: LOGO });
    repo.contact = { phone: '+201098055971' };
    const profile = await svc.getStoreProfile(pub);
    expect(profile).toEqual({
      displayName: 'Alpha',
      primaryColor: '#a1B2c3',
      secondaryColor: null,
      logoUrl: '/t/alpha/branding/logo',
      contactDetails: { phone: '+201098055971' },
    });
  });

  it('serves a profile when only contact details exist', async () => {
    const { repo, svc } = make();
    repo.contact = { email: 'store@example.com' };
    const profile = await svc.getStoreProfile(pub);
    expect(profile?.displayName).toBe('');
    expect(profile?.contactDetails).toEqual({ email: 'store@example.com' });
  });
});

describe('BrandingService.serveLogo', () => {
  it('streams the requested variant bytes with the stored content type', async () => {
    const { repo, storage, svc } = make();
    repo.branding = row({ logoMediaId: LOGO });
    repo.media = logoMedia();
    storage.objects.set('obj/logo/display', new Uint8Array([1, 2, 3]));
    const served = await svc.serveLogo(pub, 'display');
    expect(served.contentType).toBe('image/webp');
    expect(Array.from(served.bytes)).toEqual([1, 2, 3]);
  });

  it('falls back to the original object key when the variant is missing', async () => {
    const { repo, storage, svc } = make();
    repo.branding = row({ logoMediaId: LOGO });
    repo.media = logoMedia({ variants: null });
    storage.objects.set('obj/logo/original', new Uint8Array([9]));
    const served = await svc.serveLogo(pub, 'display');
    expect(Array.from(served.bytes)).toEqual([9]);
  });

  it('404s without branding, with a wrong-kind or inactive asset, or missing bytes', async () => {
    const { repo, svc } = make();
    await expect(svc.serveLogo(pub, 'display')).rejects.toMatchObject({ code: 'NOT_FOUND' });
    repo.branding = row({ logoMediaId: LOGO });
    repo.media = logoMedia({ kind: 'PRODUCT_IMAGE' });
    await expect(svc.serveLogo(pub, 'display')).rejects.toMatchObject({ code: 'NOT_FOUND' });
    repo.media = logoMedia({ status: 'UPLOADING' });
    await expect(svc.serveLogo(pub, 'display')).rejects.toMatchObject({ code: 'NOT_FOUND' });
    repo.media = logoMedia();
    await expect(svc.serveLogo(pub, 'display')).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });
});

describe('BrandingService.updateBranding', () => {
  it('validates every field with its own policy and upserts', async () => {
    const { repo, svc } = make();
    await expect(
      svc.updateBranding(mer, { displayName: 'x'.repeat(201), primaryColor: '#a1B2c3' }),
    ).rejects.toBeInstanceOf(BrandingError);
    await expect(
      svc.updateBranding(mer, { displayName: 'A', primaryColor: 'javascript:alert(1)' }),
    ).rejects.toBeInstanceOf(BrandingError);
    await svc.updateBranding(mer, { displayName: '<b>bold</b>', primaryColor: '#a1B2c3' });
    expect(repo.upserted[0]?.displayName).toBe('<b>bold</b>');
  });

  it('requires an ACTIVE STORE_LOGO of the visible tenant for logoMediaId', async () => {
    const { repo, svc } = make();
    repo.media = logoMedia({ kind: 'PRODUCT_IMAGE' });
    await expect(
      svc.updateBranding(mer, { displayName: 'A', primaryColor: '#a1B2c3', logoMediaId: LOGO }),
    ).rejects.toMatchObject({ code: 'VALIDATION' });
    repo.media = logoMedia();
    await svc.updateBranding(mer, { displayName: 'A', primaryColor: '#a1B2c3', logoMediaId: LOGO });
    expect(repo.upserted[0]?.logoMediaId).toBe(LOGO);
  });
});

describe('BrandingService contact details', () => {
  it('rejects unknown channels and persists the validated shape', async () => {
    const { repo, svc } = make();
    await expect(svc.updateContactDetails(mer, { website: 'https://x.co' })).rejects.toBeInstanceOf(
      BrandingError,
    );
    await expect(
      svc.updateContactDetails(mer, { phone: 'javascript:alert(1)' }),
    ).rejects.toBeInstanceOf(BrandingError);
    const out = await svc.updateContactDetails(mer, { phone: '+201098055971' });
    expect(out).toEqual({ phone: '+201098055971' });
    expect(repo.contactWrites[0]).toEqual({ phone: '+201098055971' });
  });
});

describe('BrandingService contact details: GET and full replacement (IP-7 M6)', () => {
  it('GET returns the stored object, and {} when nothing is stored', async () => {
    const { repo, svc } = make();
    expect(await svc.getMerchantContact(mer)).toEqual({});
    repo.contact = { phone: '+201098055971', email: 'store@example.com' };
    expect(await svc.getMerchantContact(mer)).toEqual({
      phone: '+201098055971',
      email: 'store@example.com',
    });
  });

  it('PATCH with three fields stores all three', async () => {
    const { repo, svc } = make();
    const all = { phone: '+201098055971', whatsapp: '201098055971', email: 'a@example.com' };
    expect(await svc.updateContactDetails(mer, all)).toEqual(all);
    expect(repo.contactWrites.at(-1)).toEqual(all);
  });

  it('PATCH with one field REPLACES the object: unsent fields are cleared, not merged', async () => {
    const { repo, svc } = make();
    repo.contact = { phone: '+201098055971', whatsapp: '201098055971', email: 'a@example.com' };
    const out = await svc.updateContactDetails(mer, { email: 'a@example.com' });
    expect(out).toEqual({ email: 'a@example.com' });
    expect(repo.contactWrites.at(-1)).toEqual({ email: 'a@example.com' });
  });

  it('an omitted key is deleted while the keys that were sent stay', async () => {
    const { repo, svc } = make();
    repo.contact = { phone: '+201098055971', whatsapp: '201098055971', email: 'a@example.com' };
    const out = await svc.updateContactDetails(mer, {
      whatsapp: '201098055971',
      email: 'a@example.com',
    });
    expect(out).toEqual({ whatsapp: '201098055971', email: 'a@example.com' });
    expect(out).not.toHaveProperty('phone');
  });

  it('PATCH {} clears everything', async () => {
    const { repo, svc } = make();
    repo.contact = { phone: '+201098055971' };
    expect(await svc.updateContactDetails(mer, {})).toEqual({});
    expect(repo.contactWrites.at(-1)).toEqual({});
  });

  it('null and empty strings are rejected and nothing is written', async () => {
    const { repo, svc } = make();
    repo.contact = { phone: '+201098055971' };
    for (const bad of [{ phone: null }, { phone: '' }, { email: '' }, { whatsapp: null }])
      await expect(svc.updateContactDetails(mer, bad)).rejects.toBeInstanceOf(BrandingError);
    expect(repo.contactWrites).toHaveLength(0);
    expect(repo.contact).toEqual({ phone: '+201098055971' });
  });

  it('new contact data shows in the public store profile', async () => {
    const { repo, svc } = make();
    repo.branding = row();
    await svc.updateContactDetails(mer, { phone: '+201098055971' });
    const profile = await svc.getStoreProfile(pub);
    expect(profile?.contactDetails).toEqual({ phone: '+201098055971' });
  });
});
