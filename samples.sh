#!/usr/bin/env bash
set -Eeuo pipefail
app=/opt/perfume-crm-orders
file="$app/orders.py"
service=perfume-crm-orders.service
[[ $EUID -eq 0 && -f "$file" ]] || { echo 'Run as root on existing CRM server'; exit 1; }
systemctl is-active --quiet "$service"
backup="$file.before-samples-$(date +%Y%m%d-%H%M%S)"
cp -a "$file" "$backup"
work=$(mktemp "$app/.orders-samples-XXXXXX.py")
trap 'rm -f "$work"' EXIT
python3 - "$file" "$work" <<'PY'
import ast,sys
from pathlib import Path
src=Path(sys.argv[1]).read_text()
if 'def _quote_before_samples_v1(' in src:
    print('Sample patch already present')
    Path(sys.argv[2]).write_text(src)
    sys.exit(0)
tree=ast.parse(src)
q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='quote')
old=ast.get_source_segment(src,q)
assert 'Duplicate product' in old and 'volume>=100' in old and 'Invalid quantity' in old and 'check_amount=True' in old, 'Unexpected quote version; stopped without modifying CRM'
new=r'''
def quote(data,catalog,shop,check_amount=True):
    items=data.get("items")
    if data.get("set") is True or not isinstance(items,list):
        return _quote_before_samples_v1(data,catalog,shop,check_amount)
    normal=[]
    samples=[]
    regular_ids=set()
    for item in items:
        if not isinstance(item,dict) or set(item)!={"id","qty"} or type(item["id"]) not in (str,int) or type(item["qty"]) is not int:
            return _quote_before_samples_v1(data,catalog,shop,check_amount)
        key=str(item["id"])
        p=catalog.get(key)
        if p is None:
            return _quote_before_samples_v1(data,catalog,shop,check_amount)
        pack=(p.get("category") or "").strip().casefold()=="подарочная упаковка"
        qty=item["qty"]
        if not pack and qty==3:
            samples.append(item)
        else:
            if key in regular_ids:
                raise Bad(400,"Duplicate product")
            regular_ids.add(key)
            normal.append(item)
    if not samples:
        return _quote_before_samples_v1(data,catalog,shop,check_amount)
    if not 1<=len(items)<=100:
        raise Bad(400,"Invalid items")
    # Existing quote still validates catalog, promo, quantities and final amount.
    merged={}
    for item in normal+samples:
        key=str(item["id"])
        if not 1<=item["qty"]<=1000:
            raise Bad(400,"Invalid quantity")
        merged[key]=merged.get(key,0)+item["qty"]
    aggregate=dict(data,items=[{"id":k,"qty":v} for k,v in merged.items()])
    total,_=_quote_before_samples_v1(aggregate,catalog,shop,check_amount)
    volume=sum(q for k,q in merged.items() if (catalog[k].get("category") or "").strip().casefold()!="подарочная упаковка")
    main=Decimal(0)
    detail=[]
    for item in normal:
        p=catalog[str(item["id"])]
        q=item["qty"]
        pack=(p.get("category") or "").strip().casefold()=="подарочная упаковка"
        price=Decimal(str(p["price_per_ml"]))
        sale=sale_flag(p) and not pack
        rate=Decimal(100) if sale or (volume>=100 and not pack and price==150) else min(price,Decimal(100)) if data.get("promo") and not pack else price
        if not pack:
            main+=q*rate
        detail.append(f"{p['name']}: {q} {'pcs' if pack else 'ml'}")
    if main<1500:
        raise Bad(400,"Пробники доступны при заказе от 1 500 ₽")
    for item in samples:
        detail.append(f"{catalog[str(item['id'])]['name']}: 3 ml (пробник)")
    if data.get("promo"):
        detail.append("Промокод: "+data["promo"])
    return total,", ".join(detail)
'''
src=src.replace(old,old.replace('def quote(','def _quote_before_samples_v1(',1)+'\n\n'+new,1)
import re
src,n=re.subn(r'("promoCodes"\s*:\s*True)',r'\1,"samplesV1":True',src,count=1)
assert n==1,'CRM config capability not found'
compile(src,'orders.py','exec')
Path(sys.argv[2]).write_text(src)
# Run isolated quote functions from the patched source, without importing server code.
from decimal import Decimal
class Bad(Exception):
    pass
ns=dict(Decimal=Decimal,Bad=Bad,PROMOS={'gagarin':('TEST',)},sale_flag=lambda p: p.get('sale',False))
tree=ast.parse(src)
funcs=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in ('_quote_before_samples_v1','quote')]
exec(compile(ast.Module(body=funcs,type_ignores=[]),'quote-test','exec'),ns)
catalog={'a':{'name':'A','price_per_ml':150},'b':{'name':'B','price_per_ml':100},'p':{'name':'P','price_per_ml':1000,'category':'Подарочная упаковка'}}
def test(items,total,promo=None):
    data=dict(items=[dict(id=k,qty=q) for k,q in items],method='pickup',set=False,amount=total)
    if promo:data['promo']=promo
    return ns['quote'](data,catalog,'gagarin')
assert test([('a',10),('a',3)],1950)[0]==1950
assert test([('a',10),('b',3),('b',3)],2100)[0]==2100
assert test([('a',10)],1500)[0]==1500
assert test([('a',20),('a',3)],2300,'TEST')[0]==2300
for items,total in [([('a',3)],450),([('b',10),('a',3)],1450),([('b',10),('p',1),('a',3)],2450)]:
    try:test(items,total)
    except Bad:pass
    else:raise AssertionError('Sample threshold bypass')
print('Sample quote tests passed')
PY
python3 -m py_compile "$work"
chmod --reference="$file" "$work"
chown --reference="$file" "$work"
mv "$work" "$file"
if ! systemctl restart "$service" || ! systemctl is-active --quiet "$service"; then
  cp -a "$backup" "$file"
  systemctl restart "$service"
  echo 'CRM restored from backup'
  exit 1
fi
echo 'CRM SAMPLES CONNECTED OK'
