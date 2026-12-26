-- Durable one-use reservation for MININA FIRST20; never changes legacy orders.
CREATE TABLE IF NOT EXISTS crm.first20_claims_v1 (
 telegram_id bigint PRIMARY KEY CHECK(telegram_id>0),
 order_id uuid NOT NULL UNIQUE,
 request_hash text NOT NULL CHECK(request_hash ~ '^[0-9a-f]{64}$'),
 created_at timestamptz NOT NULL DEFAULT now(),
 completed_at timestamptz
);
REVOKE ALL ON crm.first20_claims_v1 FROM PUBLIC;
GRANT SELECT,INSERT,UPDATE,DELETE ON crm.first20_claims_v1 TO crm_orders;
