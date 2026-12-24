# SMS.RU call-based authentication (staging)

Provider adapter: crm-deploy/smsru_call.py. Shared by both shops. The old OTP prototype is not activated and is superseded by this proposed call-based flow.

Set SMS_RU_API_ID in the private CRM process environment, never in the browser, repository, workflow logs or command-line arguments. Rotate any key previously transmitted in chat. The adapter does not store a secret or expose an endpoint. POST to fixed HTTPS provider URLs, reject redirects, ignore provider HTML, fail closed on unknown status. No actual provider calls or charges are made by tests.

Integration prerequisites:
- Access to full live CRM source and a staging instance with test storage, private environment configuration.
- Server creates a high-entropy challenge token (only hash stored), binds it to shop, normalized phone, provider check ID, browser challenge/session and expiry (max 300s). The frontend receives only the opaque challenge and dynamic primary/backup dial numbers, never the API key or provider check ID.
- Rate-limit creation by trusted IP, phone and global budget; protect against automated abuse; enforce per-challenge polling intervals; don't auto-retry a failed create.
- Server polls the provider using its stored check ID. Only a verified 401 check status can consume the pending challenge atomically and issue a new revocable authenticated session. Expired, replayed, swapped and cross-shop challenges must fail. A webhook, if added, only triggers a server recheck.
- No automatic account linking by phone number. Verify control of existing Telegram identity before linking. Existing orders and shops remain isolated.
- Add clear privacy notice, consent where required, retention and deletion; review customer-data handling before public deployment.
- Keep pwaAccountV1 and pwaCheckoutV1 off until end-to-end testing succeeds. Do not put the adapter in the live patch blindly. No production changes are made by this branch.
