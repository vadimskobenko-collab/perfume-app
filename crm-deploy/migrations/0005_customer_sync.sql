-- Explicit dual-authentication binding; never infer ownership from a contact phone.
CREATE TABLE IF NOT EXISTS crm.customer_sync_links_v1 (
 shop text NOT NULL CHECK(shop IN ('gagarin','by_minina')),
 account_id uuid NOT NULL,
 telegram_id bigint CHECK(telegram_id>0),
 challenge_hash text UNIQUE CHECK(challenge_hash ~ '^[0-9a-f]{64}$'),
 challenge_until timestamptz,
 linked_at timestamptz,
 PRIMARY KEY(shop,account_id),
 UNIQUE(shop,telegram_id),
 FOREIGN KEY(shop,account_id) REFERENCES crm.pwa_phone_accounts_v1(shop,id) ON DELETE CASCADE,
 CHECK ((telegram_id IS NULL)=(linked_at IS NULL)),
 CHECK ((challenge_hash IS NULL)=(challenge_until IS NULL))
);
CREATE TABLE IF NOT EXISTS crm.customer_sync_state_v1 (
 shop text NOT NULL,
 account_id uuid NOT NULL,
 resource text NOT NULL CHECK(resource IN ('favorites','cart','points')),
 revision bigint NOT NULL CHECK(revision>0),
 value jsonb NOT NULL,
 updated_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(shop,account_id,resource),
 FOREIGN KEY(shop,account_id) REFERENCES crm.pwa_phone_accounts_v1(shop,id) ON DELETE CASCADE
);
REVOKE ALL ON crm.customer_sync_links_v1,crm.customer_sync_state_v1 FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE,DELETE ON crm.customer_sync_links_v1,crm.customer_sync_state_v1 TO crm_orders;
