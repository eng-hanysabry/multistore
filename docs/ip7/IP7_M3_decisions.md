# IP-7 M3 decisions (Merchant Products + Draft/Publish)

Approved by the project owner on M3 implementation HEAD 4da472d. Docs only.

## E-1. No null clearing on product edit (known temporary limitation)
- The edit form sends changed fields only. Nothing changed means no request.
- Price amount and currency are sent together as a pair on any price change.
- Emptying a field that already has a value is blocked with an explanation. The app never sends null to clear a column.
- Reason: the backend would clear a column on null (prisma-product-repository.ts updateDraft, catalog-service.ts updateProduct), but no backend test proves a successful clear. Clearing is not offered until it is proven.
- Known temporary limitation: a merchant cannot remove a description, category or price once set. Revisit when the backend behavior is covered by a test.

## E-2. Create 404 is an item-level error
- A 404 on create means the chosen category is missing. It is not an access loss.
- handleTenantRequestFailure and the F-1 rule are unchanged.

## E-3. Shell Products tile
- The merchant shell Products tile is enabled and opens /m/:tenantCode/products. The shell test expects it enabled.
