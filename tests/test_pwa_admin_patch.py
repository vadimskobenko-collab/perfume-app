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
