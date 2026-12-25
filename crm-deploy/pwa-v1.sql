-- Dedicated phone accounts. Existing Telegram identities and orders are not migrated.
BEGIN;
CREATE TABLE IF NOT EXISTS crm.pwa_phone_accounts_v1 (
 id uuid PRIMARY KEY,
 shop text NOT NULL CHECK (shop IN ('gagarin','by_minina')),
 phone text NOT NULL CHECK (phone ~ '^7[0-9]{10}$'),
 consent_version text NOT NULL,
 consent_at timestamptz NOT NULL DEFAULT now(),
 profile jsonb,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(shop,phone),
 UNIQUE(shop,id)
);
CREATE TABLE IF NOT EXISTS crm.pwa_call_challenges_v1 (
 id text PRIMARY KEY CHECK (id ~ '^[0-9a-f]{64}$'),
 shop text NOT NULL CHECK (shop IN ('gagarin','by_minina')),
 phone text NOT NULL CHECK (phone ~ '^7[0-9]{10}$'),
 consent_version text NOT NULL,
 created bigint NOT NULL,
 expires bigint NOT NULL CHECK(expires>created),
 state text NOT NULL CHECK(state IN ('starting','pending','failed','expired','consumed')),
 provider_id text UNIQUE,
 next_poll bigint NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS pwa_calls_phone_time ON crm.pwa_call_challenges_v1(phone,created);
CREATE INDEX IF NOT EXISTS pwa_calls_created ON crm.pwa_call_challenges_v1(created);
CREATE TABLE IF NOT EXISTS crm.pwa_sessions_v1 (
 id text PRIMARY KEY CHECK (id ~ '^[0-9a-f]{64}$'),
 shop text NOT NULL,
 account_id uuid NOT NULL,
 expires bigint NOT NULL,
 FOREIGN KEY(shop,account_id) REFERENCES crm.pwa_phone_accounts_v1(shop,id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS pwa_sessions_account ON crm.pwa_sessions_v1(shop,account_id);
CREATE TABLE IF NOT EXISTS crm.pwa_order_owners_v1 (
 order_id uuid PRIMARY KEY REFERENCES crm.orders(id),
 shop text NOT NULL,
 account_id uuid NOT NULL,
 request_hash text NOT NULL CHECK (request_hash ~ '^[0-9a-f]{64}$'),
 FOREIGN KEY(shop,account_id) REFERENCES crm.pwa_phone_accounts_v1(shop,id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS pwa_orders_account ON crm.pwa_order_owners_v1(shop,account_id);
REVOKE ALL ON crm.pwa_phone_accounts_v1,crm.pwa_call_challenges_v1,crm.pwa_sessions_v1,crm.pwa_order_owners_v1 FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE,DELETE ON crm.pwa_phone_accounts_v1,crm.pwa_call_challenges_v1,crm.pwa_sessions_v1,crm.pwa_order_owners_v1 TO crm_orders;
COMMIT;
