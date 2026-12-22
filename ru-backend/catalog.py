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
