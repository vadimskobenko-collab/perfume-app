# GAGARIN iOS — development prototype (not for distribution)

The SwiftUI / WKWebView shell previews the existing GAGARIN storefront using its live public HTTPS URL, without copying storefront CSS or HTML. No production files or database are changed by this branch. It is not a finished app and must not be distributed to customers as-is.

## Local build
On macOS with Xcode and XcodeGen installed:
```sh
cd ios
xcodegen generate
open Gagarin.xcodeproj
```
Select an iPhone simulator. Device installation requires signing; the provisional bundle ID must be confirmed before release. This prototype has not been compiled or run on iOS.

## Shared release architecture
- Keep the existing storefront source as the canonical UI and shared business logic; produce both Telegram and iOS builds from the same commit, rather than maintaining copied storefronts.
- Use current GAGARIN catalog, prices, orders and settings only; MININA remains separate. Live database content can update independently of app binary releases.
- For release, package the reviewed web UI with the app, and build native functionality (secure account session, universal links, share sheet, order push notifications). Do not use remote code loading to bypass Apple review. Review App Store guidelines 2.5.2 and 4.2.
- Introduce a platform adapter. Telegram uses verified initData as today; iOS needs a server-verified independent customer session, safe account linking and account deletion. Never fabricate Telegram initData or trust a client-supplied identity. Existing CRM endpoints for profile, history, cancel and inbox require verified Telegram initData and are currently not available in the prototype. Checkout must be verified and made independent of Telegram before release.
- Keep secrets out of the app, enforce shop scope and server-side authorization. Use a staging/test environment for test orders.
- Add CI for simulator build and regression tests; after successful tests, publish the Telegram build and create an iOS build for TestFlight from the same source revision. UI and functionality changes requiring app releases must pass App Review. Catalog content changes do not require new binary releases.
- Release gates: real iPhone test, checkout and fulfillment end-to-end, profile/auth, account deletion, deep links, privacy disclosures, app icon, signing, TestFlight, App Review.

The current shell is a development preview only; it is not an App Store submission.
