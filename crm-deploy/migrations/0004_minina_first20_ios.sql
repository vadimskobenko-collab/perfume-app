-- MININA only: link a verified iOS account to its Telegram subscriber without a public bearer link.
CREATE TABLE IF NOT EXISTS crm.first20_ios_links_v1 (
 account_id uuid PRIMARY KEY,
 proof text NOT NULL UNIQUE CHECK(proof ~ '^[A-Za-z0-9_-]{43}$'),
 telegram_id bigint UNIQUE CHECK(telegram_id>0),
 created_at timestamptz NOT NULL DEFAULT now(),
 linked_at timestamptz,
 CHECK ((telegram_id IS NULL)=(linked_at IS NULL))
);
REVOKE ALL ON crm.first20_ios_links_v1 FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE ON crm.first20_ios_links_v1 TO crm_orders;
