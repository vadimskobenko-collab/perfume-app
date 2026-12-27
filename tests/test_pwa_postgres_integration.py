"""Real PostgreSQL integration test. NEVER connect to a production database."""
import ast, pathlib, os, sys, unittest, time, uuid
from decimal import Decimal
import psycopg2
ROOT=pathlib.Path(__file__).resolve().parents[1]
assert os.environ.get("PWA_FIXTURE_DB")=="pwa_test","Run only against the isolated CI database"
def db(user="postgres"):
    return psycopg2.connect(host="127.0.0.1",port=5432,dbname="pwa_test",user=user,password="fixture-only",connect_timeout=3)
class Bad(Exception):
    pass
class AuthError(Exception):
    pass
def require_admin(header):
    if header!="fixture-admin":raise AuthError()
def quote(data,catalog,shop):
    if not data.get("items") or any(i["id"] not in catalog or type(i["qty"]) is not int or i["qty"]<1 for i in data["items"]):raise Bad(400,"invalid items")
    if data.get("promo") not in (None,"BLIZKIE100","BLOGER"):raise Bad(400,"invalid promo")
    rate=0 if data.get("promo")=="BLOGER" else 100 if data.get("promo")=="BLIZKIE100" else 150
    total=Decimal(sum(i["qty"]*rate for i in data["items"]))
    if Decimal(str(data["amount"]))!=total:raise Bad(409,"price mismatch")
    return total,"Fixture aroma"
class FakeProvider:
    def __init__(self):self.calls=0
    def start(self,phone):
        self.calls+=1
        return {"check_id":f"100-{self.calls}","dial":"+78000000000","backup_dial":None}
    def status(self,check_id):return "verified"
class Integration(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with db() as con,con.cursor() as c:
            c.execute("SELECT current_database()");assert c.fetchone()[0]=="pwa_test"
            c.execute("""CREATE ROLE crm_orders LOGIN PASSWORD 'fixture-only';
              CREATE SCHEMA crm;
              CREATE TABLE crm.orders (
                id uuid PRIMARY KEY,shop text NOT NULL,amount integer NOT NULL,detail text NOT NULL,
                state text NOT NULL DEFAULT 'new',payload jsonb NOT NULL,person text,
                order_no bigint NOT NULL UNIQUE,contact_phone text NOT NULL,
                at timestamptz NOT NULL DEFAULT GREATEST(now(),to_timestamp(1798103775)),
                cancel_reason text,cancelled_at timestamptz
              );
              CREATE TABLE crm.order_number_counter(singleton boolean PRIMARY KEY CHECK(singleton),next_no bigint NOT NULL);
              INSERT INTO crm.order_number_counter VALUES(true,1);
              GRANT USAGE ON SCHEMA crm TO crm_orders;
              GRANT SELECT,INSERT,UPDATE ON crm.orders,crm.order_number_counter TO crm_orders;
            """)
            for path in ("0001_pwa_customer.sql","0002_pwa_login_pilot.sql"):
                c.execute((ROOT/"crm-deploy"/"migrations"/path).read_text())
        patch=(ROOT/"crm-deploy"/"patch.py").read_text()
        block=patch[patch.index("# Add a closed admin-only call diagnostic."):patch.index("compile(src,'orders.py','exec')")]
        ns={"src":"def dispatch(data,header):\n    return {'legacy':True}\n","ast":ast,"sys":sys}
        exec(block,ns);exec(block,ns)
        runtime={"Bad":Bad,"AuthError":AuthError,"require_admin":require_admin}
        exec(compile(ns["src"],"patched fixture","exec"),runtime)
        module={"__name__":"pwa_fixture"}
        exec(compile(runtime["_pwa_customer_provider_src_v1"],"provider","exec"),module)
        exec(compile(runtime["_pwa_customer_src_v1"],"customer","exec"),module)
        cls.provider=FakeProvider()
        cls.now=int(time.time())
        cls.instance=module["PwaCustomer"](lambda:db("crm_orders"),cls.provider,lambda shop:{"a":{"name":"Fixture aroma","price_per_ml":150}},quote,lambda:cls.now)
        cls.instance.error_type=module["PwaError"]
        runtime["_pwa_customer_v1"]=lambda:cls.instance
        runtime["_pwa_provision_once_v1"]=lambda:"ready" if cls.instance.ready() else "not_ready"
        # This scenario verifies closed pilot enrollment and isolation.
        runtime["_PWA_RELEASE_ENABLED_V1"]=False
        cls.runtime=runtime
        assert cls.instance.ready(),"database contract or migrations invalid"
    def action(self,shop,action,header="",**data):
        return self.runtime["dispatch"]({"shop":shop,"action":action,**data},header)
    def denied(self,status,shop,action,header="",**data):
        with self.assertRaises(Bad) as cm:self.action(shop,action,header,**data)
        self.assertEqual(cm.exception.args[0],status)
    def login(self,shop):
        started=self.action(shop,"pwa_pilot_start_v1",phone="+79990000001",accept=True,version="pwa-phone-v1-20261225")
        type(self).now+=6
        result=self.action(shop,"pwa_pilot_status_v1",challenge=started["challenge"])
        self.assertEqual(result["status"],"verified")
        return "Bearer "+result["session_token"]
    def test_end_to_end(self):
        for shop in ("gagarin","minina"):
            self.assertTrue(self.action(shop,"config")["pwaActiveChallengeV2"])
            self.assertTrue(self.action(shop,"config")["pwaPickupV1"])
            self.assertFalse(self.action(shop,"config")["pwaCheckoutV1"])
            self.denied(403,shop,"pwa_call_start_v1",phone="+79990000001",accept=True,version="pwa-phone-v1-20261225")
        self.denied(401,"gagarin","pwa_call_admin_enroll_v1",phone="+79990000001")
        self.assertTrue(self.action("gagarin","pwa_call_admin_enroll_v1","fixture-admin",phone="+79990000001")["enrolled"])
        self.denied(403,"gagarin","pwa_pilot_start_v1",phone="+79990000002",accept=True,version="pwa-phone-v1-20261225")
        g=self.login("gagarin")
        m=self.login("minina") # completed call no longer prevents a second store login
        self.assertEqual(self.provider.calls,2)
        self.denied(401,"minina","pwa_pilot_identity_v1",g)
        self.denied(401,"gagarin","pwa_pilot_identity_v1",m)
        profile={"firstName":"Fixture","lastName":"Buyer","patronymic":"","birthDate":"2000-02-29"}
        ga=self.action("gagarin","pwa_pilot_profile_v1",g,profile=profile)["accountId"]
        ma=self.action("minina","pwa_pilot_profile_v1",m,profile=profile)["accountId"]
        self.assertNotEqual(ga,ma)
        self.assertEqual(self.action("gagarin","pwa_pilot_identity_v1",g)["accountId"],ga)
        self.denied(400,"gagarin","pwa_pilot_profile_v1",g,profile=dict(profile,birthDate="2001-02-29"))
        base=dict(id=str(uuid.uuid4()),items=[{"id":"a","qty":10}],amount=1500,method="pickup",set=False,phone="+79990000001",city="",address="",comment="")
        self.denied(400,"gagarin","pwa_pilot_order_v1",g,**dict(base,phone="+79990000002"))
        self.denied(409,"gagarin","pwa_pilot_order_v1",g,**dict(base,amount=1))
        first=self.action("gagarin","pwa_pilot_order_v1",g,**base)
        self.assertEqual(first["orderNo"],"000001")
        self.assertEqual(first,self.action("gagarin","pwa_pilot_order_v1",g,**base))
        self.denied(409,"gagarin","pwa_pilot_order_v1",g,**dict(base,comment="changed"))
        mz=dict(base,id=str(uuid.uuid4()),method="ozon",city="Fixture city",address="Fixture point",promo="BLIZKIE100",amount=1000)
        second=self.action("minina","pwa_pilot_order_v1",m,**mz)
        self.assertEqual(second["orderNo"],"000002")
        mp=dict(base,id=str(uuid.uuid4()))
        pickup=self.action("minina","pwa_pilot_order_v1",m,**mp)
        self.assertEqual(pickup["orderNo"],"000003")
        self.denied(409,"minina","pwa_pilot_cancel_v1",m,id=base["id"],reason="Not owner")
        self.assertEqual([x["id"] for x in self.action("gagarin","pwa_pilot_history_v1",g)["orders"]],[base["id"]])
        self.assertEqual({x["id"] for x in self.action("minina","pwa_pilot_history_v1",m)["orders"]},{mz["id"],mp["id"]})
        with db() as con,con.cursor() as c:
            c.execute("UPDATE crm.orders SET state='ready' WHERE id=%s",(base["id"],))
        self.denied(409,"gagarin","pwa_pilot_cancel_v1",g,id=base["id"],reason="Too late")
        with db() as con,con.cursor() as c:c.execute("UPDATE crm.orders SET state='assembling' WHERE id=%s",(mz["id"],))
        self.assertEqual(self.action("minina","pwa_pilot_cancel_v1",m,id=mz["id"],reason="Fixture cancel")["state"],"cancelled")
        zero=dict(base,id=str(uuid.uuid4()),amount=0)
        self.denied(400,"gagarin","pwa_pilot_order_v1",g,**zero)
        self.assertEqual(self.action("gagarin","pwa_pilot_order_v1",g,**dict(zero,promo="BLOGER"))["orderNo"],"000004")
        with db() as con,con.cursor() as c:
            c.execute("SELECT shop,amount,state FROM crm.orders ORDER BY order_no")
            self.assertEqual(c.fetchall(),[("gagarin",1500,"ready"),("by_minina",1000,"cancelled"),("by_minina",1500,"new"),("gagarin",0,"new")])
            c.execute("SELECT next_no FROM crm.order_number_counter");self.assertEqual(c.fetchone()[0],5)
        self.action("minina","pwa_pilot_delete_v1",m,confirm=True)
        self.denied(401,"minina","pwa_pilot_identity_v1",m)
        with db() as con,con.cursor() as c:
            c.execute("SELECT count(*) FROM crm.orders");self.assertEqual(c.fetchone()[0],4)
        self.action("gagarin","pwa_pilot_logout_v1",g)
        self.denied(401,"gagarin","pwa_pilot_identity_v1",g)
if __name__=="__main__":unittest.main(verbosity=2)
