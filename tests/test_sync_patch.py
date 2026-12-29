import ast
import pathlib
import unittest
ROOT=pathlib.Path(__file__).resolve().parents[1]
class SyncPatch(unittest.TestCase):
    def test_existing_installation_is_updated_once(self):
        patch=(ROOT/'crm-deploy/patch.py').read_text()
        block=patch[patch.index('# Explicit account-linking and revisioned customer state;'):patch.index('# Public reusable MININA THREADS20 promo;')]
        state={'src':'def dispatch(data,header):\n    return {"orders":True}\n','ast':ast}
        exec(block,state)
        once=state['src']
        exec(block,state)
        self.assertEqual(once,state['src'])
        self.assertEqual(once.count('def _dispatch_before_customer_sync_v1('),1)
        module=next(n for n in ast.parse(once).body if isinstance(n,ast.Expr) and isinstance(n.value,ast.Call) and isinstance(n.value.func,ast.Name) and n.value.func.id=='exec')
        self.assertEqual(ast.literal_eval(module.value.args[0].args[0]),(ROOT/'crm-deploy/customer_sync.py').read_text())
        # Simulate a previously installed, older embedded version.
        previous=once.replace('customerSyncCartPromoV2=ready','oldCapability=True')
        state['src']=previous;exec(block,state)
        self.assertEqual(state['src'],once)
if __name__=='__main__':unittest.main()
