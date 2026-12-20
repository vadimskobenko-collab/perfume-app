BEGIN;
CREATE SCHEMA IF NOT EXISTS crm;
REVOKE ALL ON SCHEMA crm FROM PUBLIC;
CREATE TABLE crm.customers (
 telegram_id bigint PRIMARY KEY CHECK (telegram_id > 0),
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE crm.customer_contacts (
 telegram_id bigint PRIMARY KEY REFERENCES crm.customers ON DELETE CASCADE,
 phone text,
 display_name text,
 updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE crm.daily_visitors (
 visit_date date NOT NULL,
 store text NOT NULL CHECK (store IN ('gagarin','by_minina')),
 telegram_id bigint NOT NULL REFERENCES crm.customers ON DELETE CASCADE,
 first_seen timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY (visit_date, store, telegram_id)
);
CREATE INDEX daily_visitors_person_date ON crm.daily_visitors (telegram_id, visit_date);
CREATE VIEW crm.daily_store_stats AS
 SELECT visit_date, store, count(*) AS unique_visitors
 FROM crm.daily_visitors GROUP BY visit_date, store;
CREATE VIEW crm.daily_total_stats AS
 SELECT visit_date, count(DISTINCT telegram_id) AS unique_visitors
 FROM crm.daily_visitors GROUP BY visit_date;
REVOKE ALL ON ALL TABLES IN SCHEMA crm FROM PUBLIC;
COMMIT;
