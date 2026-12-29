import ast
import pathlib
import unittest
from decimal import Decimal
PATCH=(pathlib.Path(__file__).resolve().parents[1]/'crm-deploy/patch.py').read_text()
class Bad(Exception):pass
class PaidSamples(unittest.TestCase):
    def setUp(self):
        node=next(n for n in ast.parse(PATCH).body if isinstance(n,ast.FunctionDef) and n.name=='_upgrade_sample_volume_v2')
        ns={'ast':ast};exec(compile(ast.Module(body=[node],type_ignores=[]),'upgrade','exec'),ns)
        self.upgrade=ns[node.name]
    def test_existing_guard_and_idempotence(self):
        source='''def _quote_before_gift_v1(data,catalog,shop,check_amount=True):
    samples=any(i['qty']==3 for i in data['items'])
    main=sum(i['qty']*catalog[i['id']]['price_per_ml'] for i in data['items'] if i['qty']!=3)
    if samples and main<1500:raise Bad(400,'sample condition')
    return main
'''
        changed=self.upgrade(source);self.assertEqual(changed,self.upgrade(changed))
        ns={'Bad':Bad};exec(changed,ns);quote=ns['_quote_before_gift_v1']
        catalog={'a':dict(price_per_ml=100),'s':dict(price_per_ml=150),'p':dict(price_per_ml=1000,category='Подарочная упаковка')}
        def data(*pairs):return {'items':[dict(id=k,qty=q) for k,q in pairs]}
        for pairs in ((('a',10),('a',3)),(('a',10),('s',3))):quote(data(*pairs),catalog,'gagarin')
        for pairs in ((('s',3),),(('p',10),('s',3)),(('a',5),('s',3))):
            with self.assertRaises(Bad):quote(data(*pairs),catalog,'gagarin')
    def test_unknown_legacy_guard_stops_deployment(self):
        with self.assertRaises(AssertionError):self.upgrade('def quote(data,catalog,shop):\n    return 0\n')
    def test_percentage_discounts_samples_and_shop_scope(self):
        pricing=[]
        for n in ast.walk(ast.parse(PATCH)):
            if isinstance(n,ast.Constant) and isinstance(n.value,str) and 'def _threads20_price_v1(' in n.value and n.value.startswith('\ndef '):pricing.append(n.value)
        code=pricing[-1];ns={'Decimal':Decimal,'Bad':Bad,'sale_flag':lambda p:p.get('sale',False)}
        def base(d,c,s,check=False):
            total=sum(Decimal(str(c[i['id']]['price_per_ml']))*i['qty'] for i in d['items'])
            return total,'basket'
        ns['_quote_before_first20_v1']=base;exec(code,ns)
        c={'a':dict(price_per_ml=100),'b':dict(price_per_ml=150)}
        d={'items':[dict(id='a',qty=10),dict(id='b',qty=3)],'promo':'THREADS20','amount':1160}
        self.assertEqual(ns['_threads20_price_v1'](d,c,'minina')[0],1160)
        with self.assertRaises(Bad):ns['_threads20_price_v1'](d,c,'gagarin')
        with self.assertRaises(Bad):ns['_threads20_price_v1'](dict(d,items=[dict(id='b',qty=3)],amount=360),c,'minina')
if __name__=='__main__':unittest.main()
