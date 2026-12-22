#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C.UTF-8
trap 'echo "CATALOG CHECK FAILED at line $LINENO" >&2' ERR
[[ $EUID -eq 0 ]] || exit 1
[[ -f /opt/perfume-crm-stage/orders.py && -f /opt/perfume-crm-stage/auth.py ]]
cat > /opt/perfume-crm-stage/catalog.py <<'PYMODULE'
"""Read active products from the shared public Supabase catalog.

No customer information, authentication tokens or service-role credentials are sent.
This module is intended for the server-side order pricing layer.
"""
import json
from urllib.parse import urlencode
from urllib.request import Request, build_opener
from auth import SUPABASE_URL, PUBLISHABLE_KEY, NoRedirect

def fetch_catalog():
    rows = {}
    page_size = 100
    opener = build_opener(NoRedirect())
    for offset in range(0, 10000, page_size):
        query = urlencode({
            "select": "id,name,category,description,price_per_ml,is_active",
            "is_active": "eq.true",
            "order": "id.asc",
            "limit": page_size,
            "offset": offset,
        })
        request = Request(SUPABASE_URL + "/rest/v1/products?" + query,
                          headers={"apikey": PUBLISHABLE_KEY, "Accept": "application/json"})
        with opener.open(request, timeout=15) as response:
            raw = response.read(4000001)
        if len(raw) > 4000000:
            raise RuntimeError("Catalog response is too large")
        page = json.loads(raw)
        if not isinstance(page, list) or len(page) > page_size:
            raise RuntimeError("Unexpected catalog response")
        for p in page:
            if not isinstance(p, dict) or p.get("is_active") is not True:
                raise RuntimeError("Unexpected product record")
            if type(p.get("id")) not in (int, str) or not isinstance(p.get("name"), str):
                raise RuntimeError("Invalid product identifier")
            key = str(p["id"])
            if key in rows:
                raise RuntimeError("Catalog changed during pagination; retry")
            rows[key] = p
        if not page:
            if not rows:
                raise RuntimeError("No active products found")
            return rows
        # Continue even on short pages, in case the server limits page sizes.
        # Offset must count the rows actually returned.
        if len(page) < page_size:
            return rows
    raise RuntimeError("Catalog limit exceeded")

def live_quote(data):
    from orders import quote
    return quote(data, fetch_catalog())
PYMODULE
chmod 0644 /opt/perfume-crm-stage/catalog.py
python3 -m py_compile /opt/perfume-crm-stage/catalog.py
runuser -u crm_stage -- python3 - <<'PYTEST'
import sys
sys.path.insert(0,"/opt/perfume-crm-stage")
from catalog import fetch_catalog
from orders import quote,sale_flag,Bad
from decimal import Decimal
products=fetch_catalog()
def packaging(p):
    return (p.get("category") or "").strip().casefold()=="подарочная упаковка"
normal=[(i,p) for i,p in products.items() if not packaging(p) and not sale_flag(p) and Decimal(str(p["price_per_ml"]))==150]
sales=[(i,p) for i,p in products.items() if not packaging(p) and sale_flag(p)]
packs=[(i,p) for i,p in products.items() if packaging(p)]
print("Live active catalog:",len(products))
print("Packaging products and actual catalog prices:")
for i,p in packs:
    print(" -",p["name"],":",p["price_per_ml"],"RUB")
if not packs:
    print("No active packaging products")
def check(items,amount,**extra):
    data=dict(items=items,amount=amount,method="pickup",set=False)
    data.update(extra)
    assert quote(data,products)[0]==amount
    try:
        quote(dict(data,amount=amount+1),products)
    except Bad as e:
        assert e.status==409
    else:
        raise AssertionError("Wrong amount accepted")
if normal:
    i,p=normal[0]
    check([dict(id=i,qty=90)],13500)
    check([dict(id=i,qty=100)],10000)
    print("Volume discount: OK")
    if sales and packs:
        j,s=sales[0]
        for k,b in packs:
            price=Decimal(str(b["price_per_ml"]))
            expected=Decimal(10000)+price
            if expected!=expected.to_integral_value():
                raise RuntimeError("Fractional ruble packaging price requires pricing review")
            check([dict(id=i,qty=90),dict(id=j,qty=10),dict(id=k,qty=1)],int(expected))
        print("Mixed basket using ACTUAL packaging prices: OK")
    elif not sales:
        print("Mixed SALE basket skipped: no active SALE")
else:
    print("150 RUB/ml volume discount skipped: no matching active product")
scents=[i for i,p in products.items() if not packaging(p)]
if scents:
    check([dict(id=scents[0],qty=10)]*3,4900,set=True,box="Красный",bottle="Белый")
    print("Gift set: OK")
else:
    raise RuntimeError("No active fragrances")
print("CRM LIVE CATALOG OK")
PYTEST
echo "Read-only catalog verification. No customer data or storefront changes."
