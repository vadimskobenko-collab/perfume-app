CREATE TABLE crm.pwa_login_pilot_v1 (
    singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
    phone text NOT NULL CHECK (phone ~ '^7[0-9]{10}$')
);
REVOKE ALL ON crm.pwa_login_pilot_v1 FROM PUBLIC;
GRANT SELECT, INSERT ON crm.pwa_login_pilot_v1 TO crm_orders;
