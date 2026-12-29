"""Real PostgreSQL integration test; never connect to production."""
import os
import pathlib
import sys
import unittest
import uuid
from decimal import Decimal
from datetime import datetime, timezone
import psycopg2
from psycopg2.extras import Json

root=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/"crm-deploy"))
from pwa_customer import PwaCustomer, PwaError, POLICY, SHOP_MAP

DSN=os.environ["PWA_TEST_DATABASE"]
def connect():
    return psycopg2.connect(DSN)

def app_connect():
    conn=connect()
    conn.autocommit=True
    with conn.cursor() as c:
        c.execute('SET ROLE crm_orders')
    conn.autocommit=False
    return conn

class Provider:
    def __init__(self):
        self.counter=0
        self.result="pending"
    def start(self,phone):
        self.counter+=1
        return dict(check_id="123-"+str(self.counter),dial="+78000000000",backup_dial=None)
    def status(self,check_id):
        return self.result

class PwaTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with connect() as db,db.cursor() as c:
            c.execute("SELECT current_database()")
            assert c.fetchone()[0]=="pwa_test","Refusing non-test database"
            c.execute("CREATE ROLE crm_orders")
            c.execute("CREATE SCHEMA crm")
            c.execute("""CREATE TABLE crm.orders (
                id uuid PRIMARY KEY, shop text NOT NULL CHECK(shop IN ('gagarin','by_minina')),
                at timestamptz NOT NULL DEFAULT now(),amount integer NOT NULL CHECK(amount>0),
                detail text NOT NULL,payload jsonb NOT NULL,person bigint,order_no bigint UNIQUE,
                contact_phone text,state text NOT NULL DEFAULT 'new',cancel_reason text,cancelled_at timestamptz)""")
            c.execute("CREATE TABLE crm.order_number_counter(singleton boolean PRIMARY KEY,next_no bigint NOT NULL)")
            c.execute("INSERT INTO crm.order_number_counter VALUES(true,1)")
            c.execute("GRANT USAGE ON SCHEMA crm TO crm_orders")
            c.execute("GRANT SELECT,INSERT,UPDATE ON crm.orders TO crm_orders")
            c.execute("GRANT SELECT,UPDATE ON crm.order_number_counter TO crm_orders")
            c.execute((root/"crm-deploy/pwa-v1.sql").read_text())
            c.execute((root/"crm-deploy/pwa-v1.sql").read_text())
    def setUp(self):
        with connect() as db,db.cursor() as c:
            c.execute("TRUNCATE crm.pwa_order_owners_v1,crm.pwa_sessions_v1,crm.pwa_call_challenges_v1,crm.pwa_phone_accounts_v1,crm.orders")
            c.execute("UPDATE crm.order_number_counter SET next_no=1")
        self.now=1798170000
        self.provider=Provider()
        def quote(data,catalog,shop):
            if data["items"]!=[{"id":"a","qty":10}]:
                raise PwaError(400,"Wrong items")
            if data["amount"]!=1500:
                raise PwaError(409,"Wrong price")
            return Decimal(1500),"Test: 10 ml"
        self.catalog_shops=[]
        def catalog(shop):
            self.catalog_shops.append(shop)
            return {"a":{}}
        self.app=PwaCustomer(app_connect,self.provider,catalog,quote,clock=lambda:self.now)
    def request(self,action,shop="gagarin",header="",**kw):
        return self.app.dispatch(dict(action=action,shop=shop,**kw),header)
    def begin(self,shop="gagarin",phone="+79990000000"):
        return self.request("pwa_call_start_v1",shop,phone=phone,accept=True,version=POLICY)
    def login(self,shop="gagarin",phone="+79990000000"):
        self.provider.result="verified"
        result=self.begin(shop,phone)
        self.now+=5
        result=self.request("pwa_call_status_v1",shop,challenge=result["challenge"])
        assert result["status"]=="verified"
        return "Bearer "+result["session_token"]
    def profile(self,shop,header):
        return self.request("pwa_profile_v1",shop,header,profile=dict(firstName="Test",lastName="Buyer",patronymic="",birthDate="1990-01-01"))
    def order(self,shop,header,oid=None,**kw):
        d=dict(id=oid or str(uuid.uuid4()),items=[{"id":"a","qty":10}],amount=1500,method="ozon",set=False,phone="+79990000000",city="Moscow",address="Pickup 1",comment="Test")
        d.update(kw)
        return self.request("pwa_order_v1",shop,header,**d)
    def test_ready_and_consent(self):
        self.assertTrue(self.app.ready())
        with self.assertRaises(PwaError):
            self.request("pwa_call_start_v1",phone="+79990000000",accept=False,version=POLICY)
    def test_storage_contract_and_idempotent_provision(self):
        self.assertEqual(self.app.provision("THIS MUST NOT EXECUTE"),"ready")
        with connect() as db,db.cursor() as c:
            c.execute("ALTER TABLE crm.orders ADD COLUMN unexpected_required text NOT NULL")
        try:
            self.assertFalse(self.app.ready())
            self.assertEqual(self.app.provision("THIS MUST NOT EXECUTE"),"legacy_contract_mismatch")
        finally:
            with connect() as db,db.cursor() as c:
                c.execute("ALTER TABLE crm.orders DROP COLUMN unexpected_required")
        self.assertTrue(self.app.ready())

    def test_missing_storage_requires_existing_schema_privileges(self):
        # The production role normally has no CREATE. Do not silently elevate it.
        with connect() as db,db.cursor() as c:
            c.execute("ALTER TABLE crm.pwa_order_owners_v1 RENAME TO pwa_order_owners_v1_test")
        try:
            self.assertFalse(self.app.ready())
            self.assertEqual(self.app.provision("THIS MUST NOT EXECUTE"),"schema_owner_required")
        finally:
            with connect() as db,db.cursor() as c:
                c.execute("ALTER TABLE crm.pwa_order_owners_v1_test RENAME TO pwa_order_owners_v1")
        self.assertTrue(self.app.ready())

    def test_one_call_and_no_replay(self):
        c=self.begin()
        self.assertNotIn("provider_id",c)
        self.assertEqual(self.request("pwa_call_status_v1",challenge=c["challenge"])["status"],"pending")
        with self.assertRaises(PwaError):
            self.begin("minina")
        self.now+=5;self.provider.result="verified"
        with self.assertRaises(PwaError):
            self.request("pwa_call_status_v1","minina",challenge=c["challenge"])
        s=self.request("pwa_call_status_v1",challenge=c["challenge"])
        self.assertEqual(s["status"],"verified")
        self.assertEqual(self.request("pwa_call_status_v1",challenge=c["challenge"])["status"],"expired")
        with connect() as db,db.cursor() as cur:
            cur.execute("SELECT id FROM crm.pwa_sessions_v1")
            self.assertNotEqual(cur.fetchone()[0],s["session_token"])
    def test_expiry_retry_normalization_and_existing_account(self):
        start=self.begin(phone="8 (999) 000-00-00")
        self.now+=301
        self.assertEqual(self.request("pwa_call_status_v1",challenge=start["challenge"])["status"],"expired")
        with self.assertRaises(PwaError):self.request("pwa_call_status_v1",challenge="invalid")
        first=self.login();identity=self.request("pwa_identity_v1",header=first)
        second=self.login(phone="89990000000")
        self.assertEqual(self.request("pwa_identity_v1",header=second)["accountId"],identity["accountId"])
        self.now+=31*86400
        with self.assertRaises(PwaError) as cm:self.request("pwa_identity_v1",header=second)
        self.assertEqual(cm.exception.status,401)
    def test_session_and_logout(self):
        h=self.login()
        self.assertEqual(self.request("pwa_identity_v1",header=h)["verifiedPhone"],"+79990000000")
        with self.assertRaises(PwaError):
            self.request("pwa_identity_v1","minina",h)
        self.request("pwa_logout_v1",header=h)
        with self.assertRaises(PwaError):
            self.request("pwa_identity_v1",header=h)
    def test_profile_order_and_idempotency(self):
        h=self.login()
        with self.assertRaises(PwaError):
            self.order("gagarin",h)
        self.profile("gagarin",h)
        oid=str(uuid.uuid4())
        a=self.order("gagarin",h,oid)
        self.assertEqual(a["orderNo"],"000001")
        self.assertEqual(a,self.order("gagarin",h,oid))
        with self.assertRaises(PwaError):
            self.order("gagarin",h,oid,address="Other address")
        with self.assertRaises(PwaError):
            self.order("gagarin",h,amount=1)
        with self.assertRaises(PwaError):
            self.order("gagarin",h,phone="+79991111111")
        hist=self.request("pwa_history_v1",header=h)["orders"]
        self.assertEqual(len(hist),1)
        self.assertEqual(hist[0]["delivery"]["address"],"Pickup 1")
        with connect() as db,db.cursor() as cur:
            cur.execute("SELECT person,detail,contact_phone FROM crm.orders")
            person,detail,phone=cur.fetchone()
            self.assertIsNone(person)
            self.assertIn("Pickup 1",detail)
            self.assertEqual(phone,"79990000000")
    def test_separate_shop_and_legacy_order(self):
        g=self.login();self.profile("gagarin",g)
        order=self.order("gagarin",g)
        self.now+=301
        m=self.login("minina");self.profile("minina",m)
        self.assertEqual(self.request("pwa_history_v1","minina",m)["orders"],[])
        with self.assertRaises(PwaError):
            self.order("minina",m,order["id"])
        pickup=self.order("minina",m,method="pickup",city="",address="")
        self.assertEqual(pickup["orderNo"],"000002")
        minina_orders=self.request("pwa_history_v1","minina",m)["orders"]
        self.assertEqual(len(minina_orders),1)
        self.assertEqual(minina_orders[0]["method"],"pickup")
        with self.assertRaises(PwaError):
            self.request("pwa_cancel_v1","minina",m,id=order["id"],reason="Test")
        with connect() as db,db.cursor() as cur:
            cur.execute("INSERT INTO crm.orders(id,shop,amount,detail,payload,person,order_no,contact_phone) VALUES(%s,'gagarin',10,'Telegram',%s,123,100,'79990000000')",(str(uuid.uuid4()),Json({})))
        self.assertEqual(len(self.request("pwa_history_v1",header=g)["orders"]),1)
        self.assertEqual(self.order("minina",m)["orderNo"],"000003")
        self.assertIn("gagarin",self.catalog_shops)
        self.assertIn("by_minina",self.catalog_shops)
    def test_cancel_before_dispatch_only(self):
        h=self.login();self.profile("gagarin",h)
        for state in ("new","confirmed","assembling","ready","sent","done","cancelled"):
            with self.subTest(state=state):
                order=self.order("gagarin",h)
                with connect() as db,db.cursor() as cur:
                    cur.execute("UPDATE crm.orders SET state=%s WHERE id=%s",(state,order["id"]))
                if state in ("new","confirmed","assembling"):
                    self.assertEqual(self.request("pwa_cancel_v1",header=h,id=order["id"],reason="Test")["state"],"cancelled")
                else:
                    with self.assertRaises(PwaError):
                        self.request("pwa_cancel_v1",header=h,id=order["id"],reason="Test")
                    with connect() as db,db.cursor() as cur:
                        cur.execute("SELECT state FROM crm.orders WHERE id=%s",(order["id"],))
                        self.assertEqual(cur.fetchone()[0],state)
    def test_cancellation_and_account_delete_preserves_order(self):
        h=self.login();self.profile("gagarin",h)
        a=self.order("gagarin",h)
        self.request("pwa_cancel_v1",header=h,id=a["id"],reason="Test")
        self.assertEqual(self.request("pwa_history_v1",header=h)["orders"][0]["state"],"cancelled")
        with self.assertRaises(PwaError):
            self.request("pwa_cancel_v1",header=h,id=a["id"],reason="Again")
        self.request("pwa_delete_v1",header=h,confirm=True)
        with connect() as db,db.cursor() as cur:
            cur.execute("SELECT count(*) FROM crm.orders")
            self.assertEqual(cur.fetchone()[0],1)
