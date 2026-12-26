import ast
import pathlib
import sys
import unittest

root=pathlib.Path(__file__).resolve().parents[1]
src=(root/"crm-deploy"/"patch.py").read_text()
start=src.index("# Phone-only PWA customer flow;")
end=src.index("compile(src,'orders.py','exec')",start)
block=src[start:end]

class Bad(Exception):
    pass

class TestGate(unittest.TestCase):
    def setUp(self):
        ns={"src":"def dispatch(data,header):\n    return {'legacy':True}\n","ast":ast,"sys":sys}
        exec(block,ns)
        exec(block,ns)
        self.runtime={"Bad":Bad}
        exec(compile(ns["src"],"test","exec"),self.runtime)
    def test_release_fails_closed_without_storage(self):
        self.assertTrue(self.runtime["_PWA_RELEASE_ENABLED_V1"])
        for shop in ("gagarin","minina"):
            r=self.runtime["dispatch"]({"action":"config","shop":shop},"")
            self.assertFalse(r["pwaCallV1"])
            self.assertFalse(r["pwaAccountV1"])
            self.assertTrue(r["pwaServerV1"])
            self.assertFalse(r["pwaStorageV1"])
            self.assertFalse(r["pwaCheckoutV1"])
        with self.assertRaises(Bad) as cm:
            self.runtime["dispatch"]({"action":"pwa_order_v1","shop":"gagarin"},"")
        self.assertEqual(cm.exception.args[0],503)
        self.assertEqual(self.runtime["dispatch"]({"action":"order","shop":"minina"},""),{"legacy":True})
    def test_bundled_sources_compile(self):
        for name in ("_pwa_customer_src_v1","_pwa_customer_provider_src_v1"):
            compile(self.runtime[name],name,"exec")
