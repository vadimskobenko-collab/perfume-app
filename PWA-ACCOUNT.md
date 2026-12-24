# PWA independent customer access — staging contract

Not deployed. The existing CRM implementation is not fully present in this repository; crm-deploy/patch.py patches an externally hosted orders.py. Do not patch live CRM blindly. Supabase project currently accessible does not expose a crm schema through list_tables. No SMS provider or production changes authorized by this commit.

## Login
Preferred candidate: phone OTP via Supabase Auth. Requires a provider delivering to Russian +7 numbers, CAPTCHA, rate limits and verified SMS budget; test before enabling. Use a separate auth storage key per shop and a pinned SDK. No password or Telegram dependency; never trust browser phone/metadata. Server validates Bearer token against trusted Supabase Auth /user and derives subject from response; verified phone only. A durable CRM mapping (shop, auth_subject) is required. Existing Telegram accounts may be linked only after proving control of both identities; never auto-link by a matching order phone. Cross-shop access must be denied. Revocation, deletion, consent and audit are required.

## CRM API contract (not yet implemented server-side)
Existing config response must explicitly advertise shop, pwaAccountV1 and pwaCheckoutV1 after staging acceptance. Client stays disconnected until then. Actions pwa_identity_v1, pwa_profile_v1, pwa_history_v1, pwa_cancel_v1 and pwa_order_v1 must use server-verified identity and shop authorization. Existing Telegram endpoint behavior remains unchanged. Allow Authorization in CORS for trusted storefront origins; enforce authorization independently of CORS. Do not log tokens or OTPs. Return 401 for invalid sessions and 403/404 for unauthorized resources.

Orders must reuse existing authoritative quote logic and CRM insert transaction, generate the normal order number, validate delivery city/address or pickup, telephone and comment, store all fulfillment fields, and return a confirmed order ID/number. Require UUID idempotency per shop and account; reject differing payload under same UUID. Notification is a separate retryable step, not required for order acceptance. Admin must see confirmed orders even if Telegram is unavailable. Test in staging only. Do not simulate success or send test orders to production.

## Acceptance
Valid/invalid/expired token; wrong shop; no account link by phone alone; duplicate order retry; price changed; Ozon and pickup; saved profile; history/cancel only own orders; Telegram regression; Telegram unavailable; iPhone installed PWA. Server code and staging environment access required before implementation and end-to-end testing. 
