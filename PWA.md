# PWA: GAGARIN PARFUM

Development branch only. Production is unchanged. Install URL after release: https://vadimskobenko-collab.github.io/perfume-app/install.html

The existing storefront stays canonical; no duplicate catalog or business logic. Manifest scope and service worker are restricted to this shop. Only offline notice is cached; orders, authentication, prices and catalog responses are not cached. Test on iPhone Safari and Android Chrome before release. SVG icon uses existing brand artwork; verify appearance and add square PNG icons (180/192/512) for reliable Apple/Android support before public release. The current backend still requires Telegram for accounts and order handoff. Do not claim independent checkout or push support until server changes and staging tests are complete.
