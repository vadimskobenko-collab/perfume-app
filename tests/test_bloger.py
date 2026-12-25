import ast
import pathlib
import unittest
from decimal import Decimal
src=(pathlib.Path(__file__).resolve().parents[1]/"crm-deploy"/"patch.py").read_text()
block=src[src.index("# BLOGER: validate"):src.index("# Cancellation policy:")]
class Bad(Exception): pass
class Bloger(unittest.TestCase):
    def setUp(self):
        ns={"ast":ast,"src":"""def quote(data,catalog,shop,check_amount=True):
    if not data.get("items") or any(i["id"] not in catalog for i in data["items"]):
        raise Bad(400,"invalid items")
    if data.get("promo") and data["promo"]!="TEST":
        raise Bad(400,"invalid promo")
    if check_amount and data.get("amount")!=1500:
        raise Bad(409,"mismatch")
    return Decimal(1500),"validated basket"
def dispatch(data,header):
    return {"orders":True}
"""}
        exec(block,ns)
        first=ns["src"]
        exec(block,ns)
        self.assertEqual(first,ns["src"])
        self.runtime={"Bad":Bad,"Decimal":Decimal}
        exec(compile(first,"fixture","exec"),self.runtime)
    def test_bloger(self):
        for shop in ("gagarin","by_minina","minina"):
            self.assertEqual(self.runtime["quote"]({"items":[{"id":"a","qty":10}],"promo":"BLOGER","amount":0},{"a":{}},shop)[0],0)
    def test_other_zero_rejected(self):
        for promo in (None,"TEST","FAKE"):
            with self.assertRaises(Bad):
                self.runtime["quote"]({"items":[{"id":"a","qty":10}],"promo":promo,"amount":0},{"a":{}},"gagarin")
    def test_bad_items_rejected(self):
        with self.assertRaises(Bad):
            self.runtime["quote"]({"items":[{"id":"bad","qty":10}],"promo":"BLOGER","amount":0},{"a":{}},"gagarin")
    def test_wrong_amount_rejected(self):
        with self.assertRaises(Bad):
            self.runtime["quote"]({"items":[{"id":"a","qty":10}],"promo":"BLOGER","amount":1},{"a":{}},"gagarin")
    def test_config(self):
        self.assertTrue(self.runtime["dispatch"]({"action":"config","shop":"minina"},"")["blogerZeroTotalV1"])
