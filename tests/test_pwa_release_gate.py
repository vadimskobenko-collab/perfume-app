import sys
from pathlib import Path
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"scripts"))
from pwa_release_gate import evaluate
class GateTests(unittest.TestCase):
    def test_existing_crm_diagnostic_not_customer_release(self):
        body=dict(orders=True,samplesV1=True,pwaCallAdminTestV1=True,shop="gagarin")
        self.assertEqual(evaluate("gagarin",body),["pwaCallV1","pwaAccountV1","pwaCheckoutV1"])
    def test_all_capabilities(self):
        body=dict(orders=True,samplesV1=True,pwaCallV1=True,pwaAccountV1=True,pwaCheckoutV1=True,shop="minina")
        self.assertEqual(evaluate("minina",body),[])
        self.assertEqual(evaluate("gagarin",body),["explicit shop scope"])
    def test_non_boolean_rejected(self):
        self.assertIn("pwaCallV1",evaluate("minina",dict(pwaCallV1="true")))
