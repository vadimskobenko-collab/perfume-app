import sys
from pathlib import Path
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"scripts"))
from pwa_release_gate import evaluate
class GateTests(unittest.TestCase):
    def test_existing_crm_diagnostic_not_customer_release(self):
        body=dict(orders=True,samplesV1=True,pwaCallAdminTestV1=True,shop="gagarin")
        for key in ("pwaServerV1","pwaStorageV1","pwaCallV1","pwaAccountV1","pwaCheckoutV1","phone consent version","shop policy URL"):
            self.assertIn(key,evaluate("gagarin",body))
    def test_all_capabilities(self):
        body=dict(orders=True,samplesV1=True,pwaCallV1=True,pwaAccountV1=True,pwaCheckoutV1=True,shop="minina")
        body.update(pwaServerV1=True,pwaStorageV1=True,pwaPolicyVersion="pwa-phone-v1-20261225",
                    policy="https://perfume-crm.duckdns.org/policy/by_minina")
        self.assertEqual(evaluate("minina",body),[])
        for field in ("policy","pwaPolicyVersion","pwaStorageV1","pwaServerV1"):
            self.assertTrue(evaluate("minina",{**body,field:None}))
        self.assertEqual(evaluate("gagarin",body),["explicit shop scope","shop policy URL"])
    def test_non_boolean_rejected(self):
        self.assertIn("pwaCallV1",evaluate("minina",dict(pwaCallV1="true")))
