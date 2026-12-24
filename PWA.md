# PWA: GAGARIN PARFUM

Development branch only. Production is unchanged. Install URL after release: https://vadimskobenko-collab.github.io/perfume-app/install.html

The existing storefront stays canonical; no duplicate catalog or business logic. Manifest scope and service worker are restricted to this shop. Only offline notice is cached; orders, authentication, prices and catalog responses are not cached. Test on iPhone Safari and Android Chrome before release. SVG icon uses existing brand artwork; verify appearance and add square PNG icons (180/192/512) for reliable Apple/Android support before public release. The current backend still requires Telegram for accounts and order handoff. Do not claim independent checkout or push support until server changes and staging tests are complete.

## Build checks
Run `python -m pip install Pillow`, `python scripts/generate-pwa-icons.py`, `python scripts/check-pwa.py`, `node --check assets/pwa-install.js` and `node --check sw.js`. Preview CI generates PNG icon artifacts for visual approval; after approval, commit them and change manifest and Apple touch icon references to PNG before production release. The workflow never publishes or writes to the repository.

## Committed install icons
Square 180/192/512 PNGs generated from existing brand assets are now committed. Apple uses the 180px touch icon. The manifest uses 192/512 PNGs. Branding and on-device layout still need visual approval. CI verifies committed PNG dimensions and format without replacing them. Do not publish until independent account/checkout behavior and install testing are accepted.
