# GAGARIN and MININA iOS — development prototypes only

Two independent app targets share a SwiftUI / WKWebView shell. Each points only to its own existing storefront as a development preview. No production storefront code or database is modified. Do not place real or test orders using these previews. Do not distribute to customers.

## Build
On macOS with Xcode and XcodeGen:
```sh
cd ios
xcodegen generate
open PerfumeStores.xcodeproj
```
Select Gagarin or Minina and an iPhone simulator. Alternatively run `bash ios/build-simulators.sh` from the repository root. Both bundle IDs are provisional. Device installation needs signing. The prototypes have not yet been compiled or run on iOS.

## Independent stores, shared engineering
| App target | Canonical storefront | Shop scope |
| --- | --- | --- |
| Gagarin | vadimskobenko-collab/perfume-app | gagarin |
| Minina | vadimskobenko-collab/Perfume-by-Minina | minina |

Keep separate app identities, storage, brand assets, customer accounts, catalogs, order routing, privacy disclosures, and financial records. Never fall back to the other shop. Both targets use the same native source files. For releases, bundle the reviewed storefront build from each respective source revision; do not download executable UI changes to bypass Apple review. Catalog data is live and independent of binary releases. Use separate storefront revision pins in CI and publish iOS updates via TestFlight / App Review when needed. Cross-repository build automation is not yet implemented.

## Release blockers
- Both storefronts currently require verified Telegram initData for personal accounts, history and inbox. Implement independent server-verified iOS sessions with explicit account linking, account deletion and correct shop scoping; do not spoof initData.
- Checkout currently records a request and opens Telegram to deliver the customer's order details. Implement and verify server-side order fulfillment without Telegram, including delivery address, telephone, comment, server pricing validation, idempotency, confirmation and admin routing. Test in staging only.
- Add native sharing, verified universal links, shop-specific push notifications, distinct branding/app icons, privacy labels and accessibility, and validate on real iPhones.
- Apple guidelines 4.2 and 4.3 can reject thin wrappers and substantially similar apps. Separate brand identities alone may not suffice. Evaluate distinct customer value for both before separate submissions; approval is not guaranteed.
- Sign, build, test and submit separately. No production publication from this branch.

Apple review guidelines: https://developer.apple.com/app-store/review/guidelines/
