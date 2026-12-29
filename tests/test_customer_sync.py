"""Only isolated CI PostgreSQL. No calls, credentials or production orders."""
import json, os, pathlib, sys, time, unittest, uuid, hashlib
from datetime import datetime, timezone
from urllib.parse import urlencode
import psycopg2
from psycopg2.extras import Json
ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"crm-deploy"))
from pwa_customer import PwaCustomer, PwaError, POLICY
import customer_sync as sync
assert os.environ.get("CUSTOMER_SYNC_TEST_DB")=="sync_test"
def db():
    return psycopg2.connect(host="127.0.0.1",port=5432,dbname="sync_test",user="postgres",password="fixture-only",connect_timeout=3)
def appdb():
    conn=db();conn.autocommit=True
    with conn.cursor() as c:c.execute("SET ROLE crm_orders")
    conn.autocommit=False
    return conn
class Bad(Exception):pass
class Integration(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with db() as con,con.cursor() as c:
            c.execute("SELECT current_database()");assert c.fetchone()[0]=="sync_test"
            c.execute("""CREATE ROLE crm_orders;CREATE ROLE crm_migrator;
             CREATE SCHEMA crm AUTHORIZATION crm_migrator;
             CREATE TABLE crm.orders(id uuid PRIMARY KEY,shop text NOT NULL,at timestamptz NOT NULL DEFAULT GREATEST(now(),to_timestamp(1798103775)),amount integer,detail text,state text DEFAULT 'new',payload jsonb,person bigint,order_no bigint,contact_phone text,cancel_reason text,cancelled_at timestamptz);
             GRANT USAGE ON SCHEMA crm TO crm_orders;
             GRANT SELECT,INSERT,UPDATE ON crm.orders TO crm_orders;
             GRANT REFERENCES(id) ON crm.orders TO crm_migrator;
             SET ROLE crm_migrator;""")
            for name in ("0001_pwa_customer.sql","0005_customer_sync.sql"):
                c.execute((ROOT/"crm-deploy/migrations"/name).read_text())
            c.execute("RESET ROLE")
    def setUp(self):
        with db() as con,con.cursor() as c:
            c.execute("TRUNCATE crm.customer_sync_links_v1,crm.customer_sync_state_v1,crm.pwa_order_owners_v1,crm.pwa_sessions_v1,crm.pwa_phone_accounts_v1,crm.orders")
        self.profile=dict(firstName="Fixture",lastName="Buyer",patronymic="",birthDate="2000-02-29")
        self.legacy_profiles={};self.tokens={}
        self.app=PwaCustomer(appdb,None,None,None)
        self.app.error_type=PwaError
        self.g,self.ga=self.login("gagarin","79990000001")
        self.m,self.ma=self.login("by_minina","79990000001")
        self.other,self.oa=self.login("gagarin","79990000002")
        self.tg=self.telegram("gagarin",101,"79990000001")
        self.tm=self.telegram("minina",101,"79990000001")
        self.to=self.telegram("gagarin",102,"79990000002")
    def login(self,shop,phone):
        aid=str(uuid.uuid4());token=uuid.uuid4().hex+"X"*11
        with db() as con,con.cursor() as c:
            c.execute("INSERT INTO crm.pwa_phone_accounts_v1(id,shop,phone,consent_version,profile) VALUES(%s,%s,%s,%s,%s)",(aid,shop,phone,POLICY,Json(self.profile)))
            c.execute("INSERT INTO crm.pwa_sessions_v1(id,shop,account_id,expires) VALUES(%s,%s,%s,%s)",(sync.digest(token),shop,aid,int(time.time())+600))
        return "Bearer "+token,aid
    def telegram(self,shop,uid,phone):
        init=urlencode({"user":json.dumps({"id":uid}),"auth_date":int(time.time()),"hash":hashlib.sha256((shop+str(uid)).encode()).hexdigest()})
        self.tokens[(shop,init)]=uid;self.legacy_profiles[(shop,uid)]=dict(self.profile,phone=phone)
        return init
    def legacy(self,data,header):
        a=data["action"];shop=data["shop"]
        if a=="config":return {"shop":shop,"orders":True}
        if a.startswith("pwa_"):return {"shop":shop,"orders":[]}
        uid=self.tokens.get((shop,data.get("init")))
        if not uid:raise Bad(401,"Invalid signed Telegram proof")
        p=self.legacy_profiles.get((shop,uid))
        if a=="account_enable":
            p=data["profile"];self.legacy_profiles[(shop,uid)]=p
        if a=="account_disable":
            self.legacy_profiles.pop((shop,uid),None);p=None
        return dict(ok=True,active=p is not None,profile=p,orders=[],sub=False)
    def call(self,action,shop="gagarin",header="",**kw):
        return sync.execute(dict(action=action,shop=shop,**kw),header,self.legacy,lambda:self.app,True)
    def denied(self,status,action,shop="gagarin",header="",**kw):
        with self.assertRaises((sync.SyncError,Bad)) as cm:self.call(action,shop,header,**kw)
        self.assertEqual(getattr(cm.exception,"status",cm.exception.args[0]),status)
    def bind(self):
        code=self.call("customer_sync_issue_v1",header=self.g)["code"]
        self.assertTrue(self.call("customer_sync_accept_v1",init=self.tg,code=code)["linked"])
        return code
    def order(self,shop,person=None,owner=None,state="new",number=1,phone="79990000001"):
        oid=str(uuid.uuid4())
        with db() as con,con.cursor() as c:
            c.execute("INSERT INTO crm.orders(id,shop,amount,detail,payload,person,order_no,contact_phone,state) VALUES(%s,%s,1500,'Fixture',%s,%s,%s,%s,%s)",(oid,shop,Json({"items":[{"id":"one","qty":10}],"method":"ozon"}),person,number,phone,state))
            if owner:c.execute("INSERT INTO crm.pwa_order_owners_v1 VALUES(%s,%s,%s,%s)",(oid,shop,owner,"a"*64))
        return oid
    def test_dual_proof_and_shop_isolation(self):
        self.assertTrue(self.call("config")["customerSyncV1"])
        self.denied(401,"customer_sync_issue_v1")
        self.denied(401,"customer_sync_issue_v1","minina",self.g)
        code=self.call("customer_sync_issue_v1",header=self.g)["code"]
        self.denied(409,"customer_sync_accept_v1",init=self.to,code=code)
        self.denied(409,"customer_sync_accept_v1","minina",init=self.tm,code=code)
        self.denied(401,"customer_sync_accept_v1",init=self.tg.replace("101","103"),code=code)
        self.assertTrue(self.call("customer_sync_accept_v1",init=self.tg,code=code)["linked"])
        self.denied(409,"customer_sync_accept_v1",init=self.tg,code=code)
        self.assertFalse(self.call("customer_sync_status_v1","minina",self.m)["linked"])
        self.assertFalse(self.call("customer_sync_status_v1",header=self.other)["linked"])
        self.assertTrue(self.call("customer_sync_status_v1",header=self.g)["linked"])
        self.assertTrue(self.call("customer_sync_status_v1",init=self.tg)["linked"])
    def test_call_to_telegram_login_and_resume(self):
        class Provider:
            calls=0
            def start(self,phone):
                self.calls+=1
                return dict(check_id="100-"+str(self.calls),dial="+78000000000")
            def status(self,check_id):return "verified"
        provider=Provider()
        now=int(time.time())
        app=PwaCustomer(appdb,provider,None,None,clock=lambda:now)
        app.error_type=PwaError
        def legacy(data,header):
            if data["action"].startswith("pwa_"):
                return app.dispatch(data,header)
            return self.legacy(data,header)
        def request(action,shop,header="",**kw):
            return sync.execute(dict(action=action,shop=shop,**kw),header,legacy,lambda:app,True)
        for shop,dbshop,uid,phone in (("gagarin","gagarin",201,"79990000003"),("minina","by_minina",202,"79990000004")):
            init=self.telegram(shop,uid,phone)
            self.legacy_profiles.pop((shop,uid))
            start=request("pwa_call_start_v1",shop,phone="+"+phone,accept=True,version=POLICY)
            now+=6
            verified=request("pwa_call_status_v1",shop,challenge=start["challenge"])
            self.assertEqual(verified["status"],"verified")
            bearer="Bearer "+verified["session_token"]
            self.assertEqual(request("pwa_identity_v1",shop,bearer)["verifiedPhone"],"+"+phone)
            self.assertFalse(request("customer_sync_status_v1",shop,bearer)["linked"])
            self.assertEqual(request("pwa_profile_v1",shop,bearer,profile=self.profile)["profile"],self.profile)
            request("account_enable",shop,init=init,accept=True,version="fixture",profile=dict(self.profile,phone=phone))
            code=request("customer_sync_issue_v1",shop,bearer)["code"]
            self.assertTrue(request("customer_sync_accept_v1",shop,init=init,code=code)["linked"])
            self.assertTrue(request("customer_sync_status_v1",shop,bearer)["linked"])
            self.assertTrue(request("customer_sync_status_v1",shop,init=init)["linked"])
            self.assertEqual(request("identity",shop,init=init)["profile"]["phone"],phone)
            self.assertTrue(request("customer_sync_issue_v1",shop,bearer)["linked"])
        self.assertEqual(provider.calls,2)
    def test_expired_code(self):
        code=self.call("customer_sync_issue_v1",header=self.g)["code"]
        with db() as con,con.cursor() as c:c.execute("UPDATE crm.customer_sync_links_v1 SET challenge_until=now()-interval '1 second'")
        self.denied(409,"customer_sync_accept_v1",init=self.tg,code=code)
    def test_state_revisions_and_unlink(self):
        self.bind()
        a=self.call("customer_sync_write_v1",header=self.g,resource="favorites",revision=0,value=["one"])
        self.assertEqual(a["revision"],1)
        self.assertEqual(self.call("customer_sync_read_v1",init=self.tg)["state"]["favorites"]["value"],["one"])
        self.assertTrue(self.call("customer_sync_write_v1",init=self.tg,resource="favorites",revision=0,value=["two"])["conflict"])
        self.call("customer_sync_write_v1",init=self.tg,resource="favorites",revision=1,value=["one","two"])
        self.assertEqual(self.call("customer_sync_read_v1",header=self.g)["state"]["favorites"]["value"],["one","two"])
        self.assertEqual(self.call("customer_sync_read_v1",header=self.other)["state"],{})
        self.assertEqual(self.call("customer_sync_read_v1","minina",self.m)["state"],{})
        self.denied(400,"customer_sync_write_v1",header=self.g,resource="cart",revision=0,value={"cart":{"one":999999},"samples":{},"slots":[None]*3,"choices":{}})
        self.call("customer_sync_unlink_v1",init=self.tg)
        self.denied(409,"customer_sync_read_v1",init=self.tg)
    def test_shared_profile_history_and_cancel(self):
        self.bind()
        updated=dict(self.profile,firstName="Changed",phone="79990000001")
        self.call("account_enable",init=self.tg,profile=updated)
        with self.app.tx() as c:
            row,_=self.app.authenticate(c,"gagarin",self.g)
            self.assertEqual(row[2]["firstName"],"Changed")
        with db() as con,con.cursor() as c:c.execute("UPDATE crm.pwa_phone_accounts_v1 SET profile=%s WHERE id=%s",(Json(dict(self.profile,firstName="Phone changed")),self.ga))
        self.assertEqual(self.call("identity",init=self.tg)["profile"]["firstName"],"Phone changed")
        self.denied(409,"account_enable",init=self.tg,profile=dict(updated,phone="79990000002"))
        tg=self.order("gagarin",person=101,number=1)
        ios=self.order("gagarin",owner=self.ga,number=2)
        ready=self.order("gagarin",owner=self.ga,state="ready",number=3)
        foreign=self.order("gagarin",person=102,number=4) # SAME contact phone, not owned
        cross=self.order("by_minina",person=101,number=5)
        for history in (self.call("history",init=self.tg),self.call("pwa_history_v1",header=self.g)):
            self.assertEqual({o["id"] for o in history["orders"]},{tg,ios,ready})
        self.assertEqual(self.call("customer_cancel",init=self.tg,id=ios,reason="Fixture")["state"],"cancelled")
        self.assertEqual(self.call("pwa_cancel_v1",header=self.g,id=tg,reason="Fixture")["state"],"cancelled")
        for oid in (ready,foreign,cross):self.denied(409,"pwa_cancel_v1",header=self.g,id=oid,reason="Fixture")
        self.call("account_disable",init=self.tg)
        self.assertFalse(self.call("customer_sync_status_v1",header=self.g)["linked"])
    def test_cart_promo_and_authoritative_identity(self):
        self.bind()
        cart=dict(cart={"one":30},samples={},slots=[None]*3,choices={},gift=None,promo={"code":"BLIZKIE100","set":False})
        self.call("customer_sync_write_v1",header=self.g,resource="cart",revision=0,value=cart)
        state=self.call("customer_sync_read_v1",init=self.tg)
        self.assertEqual(state["state"]["cart"]["value"]["promo"],cart["promo"])
        self.assertEqual(state["identity"],dict(accountId=self.ga,verifiedPhone="+79990000001",profile=self.profile))
        self.assertTrue(self.call("config")["customerSyncCartPromoV2"])
        for promo in ("BLIZKIE100",{"code":"<script>","set":False},{"code":"BLIZKIE100","set":1},{"code":"BLIZKIE100","set":False,"amount":0}):
            self.denied(400,"customer_sync_write_v1",header=self.g,resource="cart",revision=1,value=dict(cart,promo=promo))
        self.call("customer_sync_write_v1",header=self.g,resource="cart",revision=1,value=dict(cart,promo=None))
        self.assertIsNone(self.call("customer_sync_read_v1",init=self.tg)["state"]["cart"]["value"]["promo"])
    def test_stale_profile_save_cannot_overwrite_newer_profile(self):
        self.bind()
        newer=dict(self.profile,firstName="Newer")
        payload=dict(action="pwa_profile_v1",shop="gagarin",profile=newer,expectedProfile=self.profile)
        self.app.save_profile("gagarin",self.g,payload)
        with self.assertRaises(PwaError) as cm:
            self.app.save_profile("gagarin",self.g,dict(payload,profile=dict(self.profile,lastName="Stale")))
        self.assertEqual(cm.exception.status,409)
        self.denied(409,"account_enable",init=self.tg,profile=dict(self.profile,phone="79990000001"),expectedProfile=self.profile)
        changed=dict(newer,lastName="Telegram")
        self.call("account_enable",init=self.tg,profile=dict(changed,phone="79990000001"),expectedProfile=newer)
        self.assertEqual(self.call("customer_sync_read_v1",header=self.g)["identity"]["profile"],changed)
    def test_deletion_cascades(self):
        self.bind();self.call("customer_sync_write_v1",header=self.g,resource="favorites",revision=0,value=["one"])
        with db() as con,con.cursor() as c:
            c.execute("DELETE FROM crm.pwa_phone_accounts_v1 WHERE id=%s",(self.ga,))
            for table in ("customer_sync_links_v1","customer_sync_state_v1"):
                c.execute("SELECT count(*) FROM crm."+table+" WHERE account_id=%s",(self.ga,))
                self.assertEqual(c.fetchone()[0],0)
if __name__=="__main__":unittest.main()
