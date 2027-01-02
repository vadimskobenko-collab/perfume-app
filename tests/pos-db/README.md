# Isolated POS database checks

Run `npm ci --prefix tests/pos-db --ignore-scripts` and `node tests/pos-db/test.mjs` from the repository root.

The fixture contains schema and function definitions read from the deployed database on 2027-01-02. It contains no production rows, credentials, or customer data. It is necessary because several previously deployed functions were absent from the repository migration history. Tests run PostgreSQL 17 in a local PGlite database, apply the operating-day and mixing-precision migrations, and roll back every scenario. No production service is contacted.

The suite covers both shops: operating days, report/chart/export agreement, expense-rate history, retail sales and retries, insufficient-stock rollback, free items' cost, refunds, historical sale cost, online completion, inventory, cash/SBP, and shop isolation. `--baseline` reproduces the deployed defects without the fixes; new expense-setting API tests necessarily fail in that mode.

PGlite uses a single connection. These tests do not establish multi-session concurrency, CRM synchronization against the live VPS, native Telegram/iOS behavior, supplier freshness, or complete raw-material accounting.

Rollback definitions for the changed functions are under `supabase/rollback/`. Restoring the expense functions leaves the new rate table intact so configuration history is preserved.
