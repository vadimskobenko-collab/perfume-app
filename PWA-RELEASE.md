# iOS / Android customer release acceptance

**NOT APPROVED FOR PUBLIC RELEASE** until the tests below pass for GAGARIN and MININA separately. Installation is not authentication or checkout acceptance.

## Automated read-only gate
- Run static manifest/icon/scope and phone client tests.
- Run `python scripts/pwa_release_gate.py SHOP` against live CRM.
- The admin-only SMS.RU diagnostic does not grant customer access.
- Missing explicit shop or customer call/account/checkout capability must block release.

## Server implementation
- Persist revocable, shop-scoped sessions; verify every account/order action.
- Do not automatically merge existing Telegram identities by telephone number.
- Validate prices, promotions, quantities and gift eligibility using the existing authoritative quote.
- Save pickup or Ozon city/PVZ address, verified contact phone, comment, order owner and normal order number durably in CRM.
- Retry of the same UUID must return the same order, not a second order. Different payload with same UUID rejected.
- Confirm orders from the admin panel; notifications are secondary and must not control order acceptance.
- Ensure data retention, customer consent, deletion/revocation, abuse controls and absence of secrets in logs.
- Keep existing Telegram routes and separate shop financial records unchanged.

## Physical-device acceptance (requires real iPhone)
1. Open shop installation page in Safari, add to home screen; inspect icon and standalone layout.
2. Enter own phone and complete actual SMS.RU call, including returning from Phone app.
3. Reopen after closing: session restored securely or clear login request. Never silently show someone else's data.
4. In test environment: pickup order, Ozon order, address/comment visible in CRM, idempotent retry, correct order number, history and cancellation rights.
5. Check wrong shop, expired session, price change, offline/timeout, and Telegram unavailable.
6. Only publish customer-facing install announcement after all are confirmed. No test production orders.

The existing full orders.py implementation lives on VPS and is not in this repository. Do not assert direct checkout is implemented until its storage/transaction contract has been verified.
