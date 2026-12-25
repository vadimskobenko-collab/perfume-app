import ast
import pathlib
import sys
import unittest

root=pathlib.Path(__file__).resolve().parents[1]
patch=(root/"crm-deploy"/"patch.py").read_text()
block=patch[patch.index("# Cancellation policy:"):patch.index("# Add a closed admin-only call diagnostic.")]

SOURCE = """
def dispatch(data,header):
    return {'orders':True}
def cancel(c,reason,shop,oid,person):
    c.execute("UPDATE crm.orders SET state='cancelled',cancel_reason=%s WHERE shop=%s AND id=%s AND person=%s AND state IN ('new', 'confirmed') RETURNING id",(reason,shop,oid,person))
def change(c,state,shop,oid,previous):
    c.execute("UPDATE crm.orders SET state=%s WHERE shop=%s AND id=%s AND state=%s RETURNING id",(state,shop,oid,previous))
"""

class Cursor:
    def execute(self,sql,args):
        self.sql,self.args=sql,args

class CancellationPolicy(unittest.TestCase):
    def setUp(self):
        ns={"src":SOURCE,"ast":ast,"sys":sys}
        exec(block,ns)
        first=ns["src"]
        exec(block,ns)
        self.assertEqual(first,ns["src"])
        self.runtime={}
        exec(compile(first,"fixture","exec"),self.runtime)
    def test_customer_update(self):
        c=Cursor()
        self.runtime["cancel"](c,"reason","gagarin","id","owner")
        self.assertIn("state IN ('new','confirmed','assembling')",c.sql)
        self.assertEqual(c.args,("reason","gagarin","id","owner"))
        self.assertIn("person=%s",c.sql)
    def test_admin_guard_and_parameter_order(self):
        c=Cursor()
        self.runtime["change"](c,"cancelled","gagarin","id","sent")
        self.assertIn("(state NOT IN ('ready','sent','done') OR %s IN ('ready','sent','done'))",c.sql)
        self.assertIn("AND state=%s",c.sql)
        self.assertEqual(c.args,("cancelled","cancelled","gagarin","id","sent"))
        self.assertEqual(c.sql.count("%s"),len(c.args))
    def test_config(self):
        self.assertTrue(self.runtime["dispatch"]({"action":"config"},"")["orderCancelBeforeReadyV2"])
        self.assertNotIn("orderCancelBeforeReadyV2",self.runtime["dispatch"]({"action":"order"},""))
