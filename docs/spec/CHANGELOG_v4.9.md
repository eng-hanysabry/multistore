# MultiStore spec v4.9 change log (docs only, on v4.8)

Source: instruction relayed by the main agent on 25 Nov 2026 as the user's Telegram message 16854956 (not independently verified by me) to apply `Spec_patch_note_NULLIF.md` fully plus the IP-4 security note. Baseline: `MultiStore_Final_Technical_Document_v4.8-46206bd5.md`. Result: `MultiStore_Final_Technical_Document_v4.9.md` (43 changed lines).

1. 6.2 policies and 5.6 sentence: `current_setting('app.tenant_id', true)::uuid` becomes `NULLIF(current_setting('app.tenant_id', true), '')::uuid` (5 places).
2. 6.2 personal-table policy and 6.7 Customer data row: `app.user_id` uses the same NULLIF form.
3. 6.2: new paragraph "Empty-string context" with the IP-1 measurement (v4.8 form: 64 of 67 checks; NULLIF form: 67 of 67, Supabase Transaction Pooler).
4. 6.4: missing-context row reworded; new checklist row (reused pooled connection with no context returns zero rows, incl. `/health/ready` canary; migration lint rejects uuid casts without NULLIF).
5. 10.7: canary/empty-context note.
6. 6.6 and IP-4 deliverables: `anon`, `authenticated`, `service_role` must have no privileges on application tables, with a grants-snapshot test.
7. 16.1 and 22.1 and 21.1: G-01 PASSED; Assumptions A and B PASSED (NULLIF form); IP-1 closed.
8. Title, version line and a "What changed from v4.8" block added at the top.

Not changed: all decisions and approvals, other checklist items, the test status register (section 23) totals, the `gen_random_uuid` spike-only note stays only in the spike code (5.6 already forbids DB-side defaults).

3. **Decision register updated (section 17):** D1 to D6 and P-1 to P-4 now show your approved IP-0 decisions (25 Nov 2026, Telegram 16854956): D1 A helmet; D2 A with D2a; D3 A 5 minutes; D4 90 days; D5 A; D6 A; P-1 approved with Phone, WhatsApp, Email; P-2 option B; P-3 approved; P-4 phase by phase. The 17.1 and 17.2 tables, the status vocabulary and the matching checklist row changed. Other sections were not rewritten; section 17 is the current status where they still say recommended or proposed.


## v4.9.1 (IP-3, 26 Nov 2026, docs only)
Source: your Telegram messages 16993295 (IP-3 authorized, dependency decisions) and 20663749 (option B), both relayed by the main agent, not seen by me directly.
1. New 10.6a: hosting moves from Render Free to Vercel Hobby plus GitHub Actions, no card. Immediate send on queue and a scheduled retry about every 5 minutes replace the always-on in-process worker on this host (`OUTBOX_MODE=sweep`). The in-process loop stays the default for always-on hosts.
2. G-02 row reworded for the new host. G-03 unchanged.
3. Section 13: v4.9.1 note (pg and @types/pg dev only, helmet, Prisma pinned 6.19.3, Node 24).
Not edited: 10.3 SMTP text, 10.7 sleep wording, section 21 deliverable names. They describe Render and are read through 10.6a.

## Post-IP-3 correction (26 Nov 2026, user decision Telegram 21319565, relayed)
- Verification and password-reset codes expire after 10 minutes (STM-14, section 9). The 5-minute window is Super Admin step-up (D3) only. Section 10.6a 'Login codes' row corrected; IP-3 evidence caveat 2 corrected.

## v4.9.2 (IP-6, 29 Nov 2026, docs only)
Source: owner's Telegram messages 34213182 / 34213183 / 34213187 (29 Nov 2026), read from the authenticated channel transcript; follows the option-A approval in message 34156253.
1. 5.6 item 1 amended: the UUID primary key column is no longer required to be named `id`; a one-to-one extension table of `tenants` may use `tenant_id` as its UUID primary key. Recorded as a clarification of the general architectural rule for 1:1 tenant-extension tables, not a per-table exception. First approved case: `store_branding` (IP-6 decision D1).
2. 5.6 item 4 amended accordingly: still no justified exceptions; the clarification is part of the rule.
3. 5.6 representation paragraph (`id` is the column name) and the Prisma schema lint row (primary key "named `id`") amended to reference the clarification.
4. Still mandatory and unchanged: every table must actually have a UUID primary key; tables without a primary key are rejected; non-UUID primary keys are rejected; a UUID column not participating in the primary key does not satisfy the rule; database-side UUID defaults remain forbidden; no other STM-20 rule weakened; RLS, FORCE RLS and tenant isolation policies unchanged. The matching migration-lint change (accept any uuid-typed column actually declared PRIMARY KEY) lives in `api/scripts/migration-lints.ts` with tests in `api/test/unit/migration-lints.spec.ts`.
