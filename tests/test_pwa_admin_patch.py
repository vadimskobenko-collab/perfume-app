import ast
import pathlib
import unittest
from unittest.mock import patch

root=pathlib.Path(__file__).resolve().parents[1]
src=(root/"crm-deploy"/"patch.py").read_text()
start=src.index("# Add a closed admin-only call diagnostic.")
end=src.index("compile(src,'orders.py','exec')",start)
block=src[start:end]

class Bad(Exception):
    pass
class AuthError(Exception):
    pass

class TestPatch(unittest.TestCase):
    def setUp(self):
        import sys
        ns={"src":"def dispatch(data,header):\n    return {'legacy':True}\n","ast":ast,"sys":sys}
        exec(block,ns)
        exec(block,ns) # Idempotent
        self.assertEqual(ns["src"].count("def _dispatch_before_pwa_admin_test_v1("),1)
        self.assertEqual(ns["src"].count("def _dispatch_before_pwa_capability_v1("),1)
        def admin(header):
            if header!="admin":
                raise AuthError()
        self.runtime={"Bad":Bad,"AuthError":AuthError,"require_admin":admin}
        exec(compile(ns["src"],"test","exec"),self.runtime)
    def test_existing_actions_unchanged(self):
        self.assertEqual(self.runtime["dispatch"]({"action":"order"},"user"),{"legacy":True})
    def test_capability_is_only_in_config(self):
        for shop in ("gagarin","minina"):
            result=self.runtime["dispatch"]({"action":"config","shop":shop},"user")
            self.assertTrue(result["legacy"])
            self.assertTrue(result["pwaCallAdminTestV1"])
            self.assertTrue(result["pwaServerV1"])
            self.assertFalse(result["pwaCallV1"])
            self.assertFalse(result["pwaAccountV1"])
            self.assertFalse(result["pwaCheckoutV1"])
            self.assertEqual(result["shop"],shop)
        self.assertEqual(self.runtime["dispatch"]({"action":"order","shop":"gagarin"},"user"),{"legacy":True})
        self.assertEqual(self.runtime["dispatch"]({"action":"config","shop":"wrong"},"user"),{"legacy":True})
    def test_no_access_without_admin(self):
        for action in ("pwa_call_admin_check_v1","pwa_call_admin_start_v1","pwa_call_admin_status_v1","pwa_call_admin_storage_v1"):
            with self.assertRaises(Bad) as cm:
                self.runtime["dispatch"]({"action":action,"shop":"gagarin"},"user")
            self.assertEqual(cm.exception.args[0],401)
    def test_missing_secret(self):
        with patch.dict("os.environ",{},clear=True):
            result=self.runtime["dispatch"]({"action":"pwa_call_admin_check_v1","shop":"gagarin"},"admin")
            self.assertFalse(result["ready"])
    def test_never_returns_customer_session(self):
        class Fake:
            def poll(self,shop,challenge):
                return {"shop":shop,"status":"verified","session_token":"test-session"}
            def revoke(self,shop,session):
                self.revoked=(shop,session)
        fake=Fake()
        self.runtime["_pwa_test_init_v1"]=lambda:fake
        result=self.runtime["dispatch"]({"action":"pwa_call_admin_status_v1","shop":"minina","challenge":"x"},"admin")
        self.assertEqual(result,{"shop":"minina","status":"verified"})
        self.assertEqual(fake.revoked,("minina","test-session"))
    def test_embedded_code_compiles(self):
        for name in ("provider","core","setup"):
            compile(self.runtime["_pwa_test_"+name+"_src_v1"],name,"exec")

    def test_provider_rejection_and_local_cooldown(self):
        import io
        import os
        from unittest.mock import Mock
        with patch.dict(os.environ, {"SMS_RU_API_ID":"unit-test-key"}):
            auth=self.runtime["_pwa_test_init_v1"]()
            self.addCleanup(self.runtime["_pwa_test_state_v1"][0].cleanup)
            remote=Mock()
            auth.provider._opener=remote
            remote.open.return_value=io.BytesIO(b'{"status":"ERROR","status_code":202,"status_text":"private-provider-details"}')
            request={"action":"pwa_call_admin_start_v1","shop":"gagarin","phone":"+79990000000"}
            with self.assertRaises(Bad) as rejected:
                self.runtime["dispatch"](request,"admin")
            self.assertEqual(rejected.exception.args,(502,"SMS.RU отклонил запрос. Код 202. Проверьте номер телефона."))
            with self.assertRaises(Bad) as limited:
                self.runtime["dispatch"]({**request,"shop":"minina"},"admin")
            self.assertEqual(limited.exception.args[0],429)
            self.assertEqual(remote.open.call_count,1)
            remote.open.return_value=io.BytesIO(b'{"status":"OK","status_code":100,"check_id":"123-456","call_phone":"+78000000000"}')
            started=self.runtime["dispatch"]({**request,"phone":"+79990000001"},"admin")
            self.assertEqual((started["status"],started["dial"]),("pending","+78000000000"))

    def test_closed_pilot_enrollment_and_boundaries(self):
        from contextlib import contextmanager
        class PilotError(Exception):
            def __init__(self,status,message):
                self.status,self.message=status,message
        class Store:
            error_type=PilotError
            phone=None
            def __init__(self):
                self.dispatched=[]
            @contextmanager
            def tx(self):
                yield self
            def execute(self,sql,args=()):
                if sql.startswith("INSERT") and self.phone is None:
                    self.phone=args[0]
                self.result=(self.phone,) if self.phone else None
                if "call_challenges_v1" in sql:
                    self.result=None
            def fetchone(self):
                return self.result
            def authenticate(self,c,shop,header):
                if header not in ("Bearer allowed-"+shop,"Bearer other-"+shop):
                    raise PilotError(401,"Unauthorized")
                phone=self.phone if header=="Bearer allowed-"+shop else "79990000002"
                return (("account",phone,{}),"session")
            def dispatch(self,data,header):
                self.dispatched.append(data["action"])
                return {"shop":data["shop"]}
        store=Store()
        # Exercise the explicitly closed pilot independently of public release.
        self.runtime["_PWA_RELEASE_ENABLED_V1"]=False
        self.runtime["_pwa_customer_v1"]=lambda:store
        self.runtime["_pwa_provision_once_v1"]=lambda:"ready"
        dispatch=self.runtime["dispatch"]
        enroll={"shop":"gagarin","action":"pwa_call_admin_enroll_v1","phone":"+79990000001"}
        start={**enroll,"action":"pwa_pilot_start_v1","accept":True,"version":"pwa-phone-v1-20261225"}
        def blocked(payload,header,status):
            with self.assertRaises(Bad) as cm:
                dispatch(payload,header)
            self.assertEqual(cm.exception.args[0],status)
        blocked(enroll,"user",401)
        blocked(start,"",403)
        self.assertTrue(dispatch(enroll,"admin")["enrolled"])
        self.assertTrue(dispatch(dict(enroll,shop="minina"),"admin")["enrolled"])
        blocked(dict(enroll,phone="+79990000002"),"admin",409)
        for shop in ("gagarin","minina"):
            self.assertEqual(dispatch(dict(start,shop=shop),""),{"shop":shop})
            blocked(dict(start,shop=shop,phone="+79990000002"),"",403)
            blocked({"action":"pwa_pilot_status_v1","shop":shop,"challenge":"x"*43},"",403)
            for name in ("pwa_order_v1","pwa_call_start_v1"):
                blocked(dict(start,shop=shop,action=name),"",403)
            internal="by_minina" if shop=="minina" else "gagarin"
            for name in ("order","history","cancel"):
                request={"shop":shop,"action":"pwa_pilot_"+name+"_v1"}
                blocked(request,"",401)
                blocked(request,"Bearer other-"+internal,403)
                self.assertEqual(dispatch(request,"Bearer allowed-"+internal),{"shop":shop})
        self.assertEqual(store.dispatched,["pwa_call_start_v1","pwa_order_v1","pwa_history_v1","pwa_cancel_v1"]*2)
