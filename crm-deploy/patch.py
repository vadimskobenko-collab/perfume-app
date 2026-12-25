import ast,sys
from pathlib import Path
src=Path(sys.argv[1]).read_text()
if 'def _quote_before_samples_v1(' not in src:
    raise RuntimeError('Install samples V1 before gift upgrade')
if 'def _quote_before_gift_v1(' not in src:
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='quote')
    old=ast.get_source_segment(src,q)
    new=r'''
def quote(data,catalog,shop,check_amount=True):
    if data.get("sampleGiftV1") is not True:
        return _quote_before_gift_v1(data,catalog,shop,check_amount)
    from decimal import Decimal
    def validate(total,detail):
        amount=data.get("amount")
        if check_amount and (type(amount) not in (int,float) or not Decimal(str(amount)).is_finite() or Decimal(str(amount))!=total):
            raise Bad(409,"Catalog price mismatch")
        return total,detail
    items=data.get("items")
    if not isinstance(items,list):
        return _quote_before_gift_v1(data,catalog,shop,check_amount)
    if data.get("set") is True:
        if len(items)==3:
            return _quote_before_gift_v1(data,catalog,shop,check_amount)
        if len(items)!=4:
            raise Bad(400,"Invalid gift set")
        gift=items[3]
        if not isinstance(gift,dict) or set(gift)!={"id","qty"} or type(gift["id"]) not in (str,int) or type(gift["qty"]) is not int or gift["qty"]!=3:
            raise Bad(400,"Invalid sample")
        p=catalog.get(str(gift["id"]))
        if p is None or (p.get("category") or "").strip().casefold()=="подарочная упаковка":
            raise Bad(400,"Invalid sample")
        total,detail=_quote_before_gift_v1(dict(data,items=items[:3]),catalog,shop,False)
        rate=Decimal(str(p["price_per_ml"]))
        if not rate.is_finite() or rate<0:
            raise Bad(400,"Invalid catalog price")
        if sale_flag(p):
            rate=Decimal(100)
        elif data.get("promo"):
            rate=min(rate,Decimal(100))
        free=total>=4500
        return validate(total+(0 if free else 3*rate),detail+f", {p['name']}: 3 ml (пробник"+(", подарок)" if free else ")"))
    total,detail=_quote_before_gift_v1(data,catalog,shop,False)
    normal=[]
    samples=[]
    volume=0
    for item in items:
        p=catalog[str(item["id"])]
        if (p.get("category") or "").strip().casefold()=="подарочная упаковка":
            continue
        volume+=item["qty"]
        (samples if item["qty"]==3 else normal).append((item,p))
    def rate(p):
        price=Decimal(str(p["price_per_ml"]))
        return Decimal(100) if sale_flag(p) or (volume>=100 and price==150) else min(price,Decimal(100)) if data.get("promo") else price
    main=sum((item["qty"]*rate(p) for item,p in normal),Decimal(0))
    if samples and main>=4500:
        gift=max(samples,key=lambda x:rate(x[1]))
        total-=3*rate(gift[1])
        marker=f"{gift[1]['name']}: 3 ml (пробник)"
        assert marker in detail
        detail=detail.replace(marker,marker[:-1]+", подарок)",1)
    return validate(total,detail)
'''
    src=src.replace(old,old.replace('def quote(','def _quote_before_gift_v1(',1)+'\n\n'+new,1)
    import re
    src,n=re.subn(r'("samplesV1"\s*:\s*True)',r'\1,"sampleGiftV1":True',src,count=1)
    assert n==1,'CRM config capability not found'
    # Accept new flag only for the two price-validation actions.
    for action in ('order','promo_quote'):
        pattern=r'("'+action+r'"\s*:\s*\{[^\n{}]*)(\})'
        src,n=re.subn(pattern,r'\1,"sampleGiftV1"\2',src,count=1)
        assert n==1,'Missing request schema '+action
    src=src.replace('("items","method","set","box","bottle","promo")','("items","method","set","box","bottle","promo","sampleGiftV1")')
if 'def _quote_before_gift_v2(' not in src:
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='quote')
    old=ast.get_source_segment(src,q)
    new=r'''
def quote(data,catalog,shop,check_amount=True):
    if data.get("sampleGiftV2") is not True:
        return _quote_before_gift_v2(data,catalog,shop,check_amount)
    from decimal import Decimal
    if data.get("sampleGiftV1") is True:
        raise Bad(400,"Conflicting gift modes")
    items=data.get("items")
    if not isinstance(items,list) or not 1<=len(items)<=101:
        raise Bad(400,"Invalid items")
    normal=[]
    gifts=[]
    for item in items:
        if not isinstance(item,dict) or set(item)!={"id","qty"} or type(item["id"]) not in (str,int) or type(item["qty"]) is not int:
            raise Bad(400,"Invalid item")
        p=catalog.get(str(item["id"]))
        if p is None:
            raise Bad(400,"Invalid product")
        pack=(p.get("category") or "").strip().casefold()=="подарочная упаковка"
        (gifts if not pack and item["qty"]==5 else normal).append(item)
    if len(gifts)>1 or len(normal)>100:
        raise Bad(400,"Only one gift allowed")
    total,detail=_quote_before_gift_v2(dict(data,items=normal),catalog,shop,False)
    if gifts:
        if data.get("set") is True:
            main=total
        else:
            volume=sum(i["qty"] for i in normal if (catalog[str(i["id"])].get("category") or "").strip().casefold()!="подарочная упаковка")
            main=Decimal(0)
            for i in normal:
                p=catalog[str(i["id"])]
                if i["qty"]==3 or (p.get("category") or "").strip().casefold()=="подарочная упаковка":
                    continue
                price=Decimal(str(p["price_per_ml"]))
                rate=Decimal(100) if sale_flag(p) or (volume>=100 and price==150) else min(price,Decimal(100)) if data.get("promo") else price
                main+=i["qty"]*rate
        if main<4500:
            if check_amount:
                raise Bad(400,"Подарок доступен при заказе от 4 500 ₽")
        else:
            p=catalog[str(gifts[0]["id"])]
            detail+=f", {p['name']}: 5 ml (комплимент, подарок, 0 ₽)"
    amount=data.get("amount")
    if check_amount and (type(amount) not in (int,float) or not Decimal(str(amount)).is_finite() or Decimal(str(amount))!=total):
        raise Bad(409,"Catalog price mismatch")
    return total,detail
'''
    src=src.replace(old,old.replace('def quote(','def _quote_before_gift_v2(',1)+'\n\n'+new,1)
    import re
    src,n=re.subn(r'("sampleGiftV1"\s*:\s*True)',r'\1,"sampleGiftV2":True',src,count=1)
    assert n==1,'CRM gift capability not found'
    for action in ('order','promo_quote'):
        pattern=r'("'+action+r'"\s*:\s*\{[^\n{}]*)(\})'
        src,n=re.subn(pattern,r'\1,"sampleGiftV2"\2',src,count=1)
        assert n==1,'Missing request schema '+action
    src=src.replace('("items","method","set","box","bottle","promo","sampleGiftV1")','("items","method","set","box","bottle","promo","sampleGiftV1","sampleGiftV2")')
if 'def _shop_catalog_v1(' not in src:
    import re
    # Reuse the server-side catalog module's existing public REST credentials.
    helper=r'''
def _shop_catalog_v1(shop):
    from urllib.parse import urlencode
    from urllib.request import Request
    source=fetch_catalog.__globals__
    catalog=fetch_catalog()
    key={"gagarin":"gagarin","minina":"minina","by_minina":"minina"}.get(shop)
    if key is None:
        raise RuntimeError("Unknown shop")
    endpoint=source["SUPABASE_URL"]+"/rest/v1/product_shop_settings?"
    opener=source["build_opener"](source["NoRedirect"]())
    sale_ids=set()
    page_size=100
    for offset in range(0,10000,page_size):
        params=urlencode({"select":"product_id","shop":"eq."+key,"sale":"eq.true","order":"product_id.asc","limit":page_size,"offset":offset})
        request=Request(endpoint+params,headers={"apikey":source["PUBLISHABLE_KEY"],"Accept":"application/json"})
        with opener.open(request,timeout=15) as response:
            raw=response.read(1000001)
        if len(raw)>1000000:
            raise RuntimeError("Shop settings response too large")
        page=json.loads(raw)
        if not isinstance(page,list) or len(page)>page_size:
            raise RuntimeError("Invalid shop settings")
        for p in page:
            if not isinstance(p,dict) or not isinstance(p.get("product_id"),str) or p["product_id"] in sale_ids:
                raise RuntimeError("Invalid shop settings row")
            sale_ids.add(p["product_id"])
        if len(page)<page_size:
            return {k:dict(p,_shop_sale=k in sale_ids) for k,p in catalog.items()}
    raise RuntimeError("Shop settings limit exceeded")
'''
    assert src.count('def sale_flag(p):')==1,'Sale function not found'
    src=src.replace('def sale_flag(p):',helper+'\ndef sale_flag(p):\n    if "_shop_sale" in p:\n        return p["_shop_sale"] is True',1)
    src,n=re.subn(r'(\bproducts\s*=\s*)fetch_catalog\(\)',r'\1_shop_catalog_v1(shop)',src)
    assert n>=2,'Order and promo catalog calls not found'
    src,n=re.subn(r'("sampleGiftV2"\s*:\s*True)',r'\1,"shopSettingsV1":True',src,count=1)
    assert n==1,'Shop capability location not found'
if 'def _quote_before_gift_v3(' not in src:
    import re
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='quote')
    old=ast.get_source_segment(src,q)
    new=r'''
def quote(data,catalog,shop,check_amount=True):
    if data.get("sampleGiftV3") is not True:
        if data.get("sampleGiftV2") is True and isinstance(data.get("items"),list) and any(isinstance(i,dict) and i.get("qty")==5 and (catalog.get(str(i.get("id")),{}).get("category") or "").strip().casefold()!="подарочная упаковка" for i in data["items"]):
            raise Bad(409,"Gift volume changed; reopen store")
        return _quote_before_gift_v3(data,catalog,shop,check_amount)
    from decimal import Decimal
    if data.get("sampleGiftV1") is True or data.get("sampleGiftV2") is True:
        raise Bad(400,"Conflicting gift modes")
    items=data.get("items")
    if not isinstance(items,list) or not 2<=len(items)<=101:
        raise Bad(400,"Invalid gift order")
    gift=items[-1]
    if not isinstance(gift,dict) or set(gift)!={"id","qty"} or type(gift["id"]) not in (str,int) or type(gift["qty"]) is not int or gift["qty"]!=3:
        raise Bad(400,"Invalid gift")
    p=catalog.get(str(gift["id"]))
    if p is None or (p.get("category") or "").strip().casefold()=="подарочная упаковка":
        raise Bad(400,"Invalid gift product")
    normal=items[:-1]
    total,detail=_quote_before_gift_v3(dict(data,items=normal),catalog,shop,False)
    if data.get("set") is True:
        main=total
    else:
        volume=sum(i["qty"] for i in normal if (catalog[str(i["id"])].get("category") or "").strip().casefold()!="подарочная упаковка")
        main=Decimal(0)
        for i in normal:
            product=catalog[str(i["id"])]
            if i["qty"]==3 or (product.get("category") or "").strip().casefold()=="подарочная упаковка":
                continue
            price=Decimal(str(product["price_per_ml"]))
            rate=Decimal(100) if sale_flag(product) or (volume>=100 and price==150) else min(price,Decimal(100)) if data.get("promo") else price
            main+=i["qty"]*rate
    if main<4500:
        if check_amount:
            raise Bad(400,"Подарок доступен при заказе от 4 500 ₽")
    else:
        detail+=f", {p['name']}: 3 ml (комплимент, подарок, 0 ₽)"
    amount=data.get("amount")
    if check_amount and (type(amount) not in (int,float) or not Decimal(str(amount)).is_finite() or Decimal(str(amount))!=total):
        raise Bad(409,"Catalog price mismatch")
    return total,detail
'''
    src=src.replace(old,old.replace('def quote(','def _quote_before_gift_v3(',1)+'\n\n'+new,1)
    src,n=re.subn(r'"sampleGiftV2"\s*:\s*True','"sampleGiftV2":False,"sampleGiftV3":True',src,count=1)
    assert n==1,'Gift capability not found'
    for action in ('order','promo_quote'):
        pattern=r'("'+action+r'"\s*:\s*\{[^\n{}]*)(\})'
        src,n=re.subn(pattern,r'\1,"sampleGiftV3"\2',src,count=1)
        assert n==1,'Missing request schema '+action
    src=src.replace('("items","method","set","box","bottle","promo","sampleGiftV1","sampleGiftV2")','("items","method","set","box","bottle","promo","sampleGiftV1","sampleGiftV2","sampleGiftV3")')
# Archive pre-reset customer orders from every active order-history read.
# No client profile or CRM order record is deleted; existing order IDs remain unique.
if '# ORDER_HISTORY_RESET_20261224' not in src:
    import re
    cutoff="TIMESTAMPTZ '2026-12-24 09:16:14.291341+00'"
    tree=ast.parse(src)
    raw=src.encode('utf-8')
    offsets=[0]
    for line in raw.splitlines(keepends=True):offsets.append(offsets[-1]+len(line))
    edits=[];reads=0;status_writes=0
    for node in ast.walk(tree):
        if not (isinstance(node,ast.Call) and isinstance(node.func,ast.Attribute) and node.func.attr=='execute' and node.args and isinstance(node.args[0],ast.Constant) and isinstance(node.args[0].value,str)):continue
        arg=node.args[0];sql=arg.value;new=sql
        if re.match(r'\s*SELECT\b',sql,re.I):
            new,n=re.subn(r'(\bFROM\s+crm\.orders\s+WHERE\s+)(?=shop\s*=\s*%s)',lambda m:m.group(1)+'at >= '+cutoff+' AND ',new,flags=re.I)
            reads+=n
            new,n=re.subn(r'(\bJOIN\s+crm\.orders\s+o\s+ON\s+)',lambda m:m.group(1)+'o.at >= '+cutoff+' AND ',new,flags=re.I)
        elif re.match(r'\s*UPDATE\s+crm\.orders\s+SET\s+state\s*=',sql,re.I):
            new,n=re.subn(r'(\bWHERE\s+)(?=shop\s*=\s*%s)',lambda m:m.group(1)+'at >= '+cutoff+' AND ',new,flags=re.I)
            assert n==1,'Order status update predicate not recognized'
            status_writes+=n
        elif re.match(r'\s*UPDATE\s+crm\.customer_inbox\b',sql,re.I):
            new,n=re.subn(r'(\bFROM\s+crm\.orders\s+o\s+WHERE\s+)',lambda m:m.group(1)+'o.at >= '+cutoff+' AND ',new,flags=re.I)
        if new!=sql:
            edits.append((offsets[arg.lineno-1]+arg.col_offset,offsets[arg.end_lineno-1]+arg.end_col_offset,repr(new).encode('utf-8')))
    assert reads>=2 and status_writes>=1,'Required order history queries not found'
    for a,b,v in sorted(edits,reverse=True):raw=raw[:a]+v+raw[b:]
    src=raw.decode('utf-8')
    src,n=re.subn(r'("shopSettingsV1"\s*:\s*True)',r'\1,"ordersResetAt":1798103774291',src,count=1)
    assert n==1,'Missing config capability'
    src+='\n# ORDER_HISTORY_RESET_20261224\n'
    print('Order history archive filters verified',file=sys.stderr)
if 'def _dispatch_before_supplier_v1(' not in src:
    import re
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    old=ast.get_source_segment(src,q)
    helper=r'''
def _ae_supplier_v1(data,header):
    from urllib.request import build_opener,Request,HTTPRedirectHandler
    from urllib.parse import urlsplit,urljoin,urlencode
    from html.parser import HTMLParser
    from datetime import datetime,timezone
    import re
    try:
        require_admin(header)
    except AuthError:
        raise Bad(401,"Unauthorized") from None
    if data.get("shop") not in ("gagarin","minina","by_minina"):
        raise Bad(400,"Unknown store")
    base="https://aroma-euro.ru"
    def safe_url(s,oil=False):
        if not isinstance(s,str) or len(s)>1000:raise ValueError("Некорректная ссылка")
        u=urlsplit(urljoin(base,s))
        if u.scheme!="https" or u.netloc!="aroma-euro.ru" or u.fragment:raise ValueError("Разрешён только сайт aroma-euro.ru")
        if oil and not re.fullmatch(r"/perfume/[^/]+/?",u.path):raise ValueError("Нужна карточка конкретного масла")
        return u.geturl()
    class Redirect(HTTPRedirectHandler):
        def redirect_request(self,req,fp,code,msg,headers,newurl):
            return super().redirect_request(req,fp,code,msg,headers,safe_url(newurl))
    class Parser(HTMLParser):
        def __init__(self):
            super().__init__(convert_charrefs=True);self.skip=0;self.in_h1=False;self.title=[];self.words=[];self.links=[];self.link=None
        def handle_starttag(self,tag,attrs):
            if tag in ("script","style","noscript","template"):self.skip+=1
            if self.skip:return
            if tag=="h1":self.in_h1=True
            if tag=="a":self.link=[dict(attrs).get("href",""),[]]
        def handle_endtag(self,tag):
            if tag in ("script","style","noscript","template"):
                self.skip=max(0,self.skip-1);return
            if self.skip:return
            if tag=="h1":self.in_h1=False
            if tag=="a" and self.link is not None:self.links.append(self.link);self.link=None
        def handle_data(self,d):
            if self.skip:return
            self.words.append(d)
            if self.in_h1:self.title.append(d)
            if self.link is not None:self.link[1].append(d)
    def clean(s):return " ".join(s.split())
    def page(u):
        with build_opener(Redirect()).open(Request(safe_url(u),headers={"User-Agent":"PerfumeInventory/1.0","Accept":"text/html","Accept-Language":"ru-RU,ru;q=0.9","Cache-Control":"no-cache"}),timeout=10) as res:
            final=safe_url(res.geturl());raw=res.read(4000001)
            if len(raw)>4000000:raise ValueError("Страница слишком большая")
            charset=res.headers.get_content_charset() or "utf-8"
        p=Parser();p.feed(raw.decode(charset,errors="replace"));return p,final
    def number(x):return float(x.replace(" ","").replace(",","."))
    def parse_price(p,kind):
        title=clean(" ".join(p.title))
        if not title:raise ValueError("Название товара не найдено")
        all_text=clean(" ".join(p.words))
        area=all_text[all_text.index(title):][:12000]
        if kind=="oil":
            vals={number(m) for m in re.findall(r"(\d+(?:[.,]\d{1,4})?)\s*(?:₽|руб\.?)\s*/?\s*за\s*1\s*грамм",area,re.I)}
            code=re.search(r"КОД:\s*([A-Za-zА-Яа-я0-9._/-]+)",area,re.I)
            if len(vals)!=1 or not code:raise ValueError("Базовая цена за грамм или артикул не распознаны")
            value=vals.pop()
            if not 0<value<=100000:raise ValueError("Некорректная цена")
            return dict(title=title,code=code.group(1),price=value,unit="g",rule="base",availability="Нет в наличии" if "нет в наличии" in area[:2500].lower() else "В наличии" if "в наличии" in area[:2500].lower() else "Не определено")
        if not re.search(r"спирт|база|основа",title,re.I):raise ValueError("Нужна карточка спирта или основы")
        vals=set()
        for m in re.finditer(r"(?:свыше|более)\s*1\s*000\s*мл|1\s*000\s*\+\s*мл",area,re.I):
            hit=re.match(r"\s*[:–—-]?\s*(\d+(?:[.,]\d{1,6})?)\s*(?:₽|руб\.?)\s*(?:/\s*(?:1\s*)?мл|за\s*1\s*мл)",area[m.end():m.end()+130],re.I)
            if hit:vals.add(number(hit.group(1)))
        if len(vals)!=1:raise ValueError("Тариф свыше 1000 мл с явной ценой за 1 мл не распознан")
        value=vals.pop()
        if not 0<value<=100000:raise ValueError("Некорректная цена")
        return dict(title=title,price=value,unit="ml",rule="over_1000_ml")
    try:
        kind=data.get("kind")
        if kind=="search":
            query=str(data.get("query","")).strip()
            if not query or len(query)>150:raise ValueError("Укажите название аромата")
            search=base+"/index.php?"+urlencode({"dispatch":"products.search","search_performed":"Y","q":query})
            p,_=page(search);items={}
            for href,words in p.links:
                try:
                    u=safe_url(href,True);name=clean(" ".join(words))
                    if 5<=len(name)<=250 and re.search(r"[а-яa-z]",name,re.I):items[u]=dict(url=u,title=name)
                except ValueError:pass
            return dict(items=list(items.values())[:50],search_url=search)
        if kind not in ("oil","spirit"):raise ValueError("Неизвестный вид сырья")
        p,final=page(safe_url(data.get("url",""),kind=="oil"))
        safe_url(final,kind=="oil")
        return dict(parse_price(p,kind),url=final,fetched_at=datetime.now(timezone.utc).isoformat())
    except Exception as e:
        if isinstance(e,ValueError):raise Bad(422,str(e)) from None
        raise Bad(503,"Сайт поставщика не ответил или изменил формат карточки") from None

def dispatch(data,header):
    if isinstance(data,dict) and data.get("action")=="supplier_price_v1":
        return _ae_supplier_v1(data,header)
    return _dispatch_before_supplier_v1(data,header)
'''
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_supplier_v1(',1)+'\n'+helper,1)
    print('Aroma Euro supplier adapter installed',file=sys.stderr)

# Upgrade already installed supplier adapter as well as fresh installations.
src=src.replace("[A-Za-zА-Яа-я0-9._-]+","[A-Za-zА-Яа-я0-9._/-]+")
# Add a closed admin-only call diagnostic. Public login capabilities remain disabled.
if 'def _dispatch_before_pwa_admin_test_v1(' not in src:
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    assert [a.arg for a in q.args.args]==['data','header'],'Unknown CRM dispatch interface'
    old=ast.get_source_segment(src,q)
    helper="import threading as _pwa_test_threading_v1\n_pwa_test_lock_v1=_pwa_test_threading_v1.Lock()\n_pwa_test_state_v1=None\n_pwa_test_provider_src_v1=\"\\\"\\\"\\\"Server-only SMS.RU call verification. Staging adapter, not an auth endpoint.\\\"\\\"\\\"\\nimport ipaddress\\nimport json\\nimport os\\nimport re\\nfrom urllib import request, parse\\n\\nclass ProviderError(Exception):\\n    pass\\n\\nclass NoRedirect(request.HTTPRedirectHandler):\\n    def redirect_request(self, req, fp, code, msg, headers, newurl):\\n        raise ProviderError(\\\"Unexpected provider redirect\\\")\\n\\ndef normalize_phone(value):\\n    if not isinstance(value, str) or not re.fullmatch(r\\\"[+\\\\d ()-]+\\\", value.strip(), re.ASCII):\\n        raise ValueError(\\\"Invalid telephone number\\\")\\n    digits = re.sub(r\\\"\\\\D\\\", \\\"\\\", value)\\n    if len(digits) == 11 and digits.startswith(\\\"8\\\"):\\n        digits = \\\"7\\\" + digits[1:]\\n    if not re.fullmatch(r\\\"7[0-9]{10}\\\", digits):\\n        raise ValueError(\\\"Invalid telephone number\\\")\\n    return digits\\n\\ndef _dial_number(value):\\n    if not isinstance(value, str) or not re.fullmatch(r\\\"\\\\+[1-9][0-9]{6,14}\\\", value):\\n        raise ProviderError(\\\"Invalid provider dial number\\\")\\n    return value\\n\\nclass SmsRu:\\n    def __init__(self, api_key=None, opener=None):\\n        self._key = api_key if api_key is not None else os.environ.get(\\\"SMS_RU_API_ID\\\")\\n        if not self._key or not self._key.strip():\\n            raise ProviderError(\\\"SMS.RU is not configured\\\")\\n        self._opener = opener or request.build_opener(NoRedirect())\\n\\n    def _call(self, operation, **fields):\\n        if operation not in {\\\"add\\\", \\\"status\\\"}:\\n            raise ValueError(\\\"Invalid operation\\\")\\n        data = parse.urlencode({\\\"api_id\\\": self._key, \\\"json\\\": \\\"1\\\", **fields}).encode(\\\"ascii\\\")\\n        req = request.Request(\\\"https://sms.ru/callcheck/\\\" + operation, data=data,\\n                              headers={\\\"Accept\\\": \\\"application/json\\\",\\n                                       \\\"Content-Type\\\": \\\"application/x-www-form-urlencoded\\\"},\\n                              method=\\\"POST\\\")\\n        try:\\n            with self._opener.open(req, timeout=10) as response:\\n                raw = response.read(32769)\\n            if len(raw) > 32768:\\n                raise ValueError(\\\"Response too long\\\")\\n            result = json.loads(raw)\\n        except Exception:\\n            # Never include provider body, key, request or telephone in errors/logs.\\n            raise ProviderError(\\\"SMS.RU unavailable or invalid response\\\") from None\\n        if not isinstance(result, dict) or result.get(\\\"status\\\") != \\\"OK\\\" or str(result.get(\\\"status_code\\\")) != \\\"100\\\":\\n            raise ProviderError(\\\"SMS.RU rejected request\\\")\\n        return result\\n\\n    def start(self, phone, trusted_ip=None):\\n        fields = {\\\"phone\\\": normalize_phone(phone)}\\n        if trusted_ip:\\n            # Caller must derive this from trusted proxy metadata, not client JSON.\\n            try:\\n                ip = ipaddress.ip_address(trusted_ip)\\n                if ip.is_global:\\n                    fields[\\\"ip\\\"] = str(ip)\\n            except ValueError:\\n                pass\\n        result = self._call(\\\"add\\\", **fields)\\n        check_id = result.get(\\\"check_id\\\")\\n        if not isinstance(check_id, str) or not re.fullmatch(r\\\"[0-9]+-[0-9]+\\\", check_id) or len(check_id) > 80:\\n            raise ProviderError(\\\"Invalid provider verification ID\\\")\\n        main = _dial_number(result.get(\\\"call_phone\\\"))\\n        backup = _dial_number(result[\\\"call_phone2\\\"]) if result.get(\\\"call_phone2\\\") else None\\n        # Keep check_id on server. Never authorize by provider HTML or client callback.\\n        return {\\\"check_id\\\": check_id, \\\"dial\\\": main, \\\"backup_dial\\\": backup, \\\"expires_in\\\": 300}\\n\\n    def status(self, check_id):\\n        if not isinstance(check_id, str) or not re.fullmatch(r\\\"[0-9]+-[0-9]+\\\", check_id) or len(check_id) > 80:\\n            raise ValueError(\\\"Invalid verification ID\\\")\\n        result = self._call(\\\"status\\\", check_id=check_id)\\n        code = str(result.get(\\\"check_status\\\"))\\n        if code not in {\\\"400\\\", \\\"401\\\", \\\"402\\\"}:\\n            raise ProviderError(\\\"Unknown verification status\\\")\\n        return {\\\"400\\\": \\\"pending\\\", \\\"401\\\": \\\"verified\\\", \\\"402\\\": \\\"expired\\\"}[code]\\n\"\n_pwa_test_core_src_v1=\"\\\"\\\"\\\"Staging-only call login core. Not wired to the production CRM HTTP handler.\\n\\nUse a dedicated private SQLite database shared by both shop handlers. The HTTP\\nadapter must supply a trusted IP, enforce HTTPS, request limits, consent,\\nanti-bot checks and origin policy; no account or order access is granted here.\\n\\\"\\\"\\\"\\nfrom contextlib import contextmanager\\nimport hashlib\\nimport ipaddress\\nfrom pathlib import Path\\nimport re\\nimport secrets\\nimport sqlite3\\nimport time\\n\\n\\n\\nSHOPS = frozenset((\\\"gagarin\\\", \\\"minina\\\"))\\nTOKEN = re.compile(r\\\"[A-Za-z0-9_-]{43}\\\")\\nSESSION_TTL = 30 * 86400\\n\\nclass LoginError(Exception):\\n    \\\"\\\"\\\"Safe error for translation into a generic user-facing response.\\\"\\\"\\\"\\n\\ndef digest(token):\\n    return hashlib.sha256(token.encode(\\\"ascii\\\")).hexdigest()\\n\\ndef token():\\n    return secrets.token_urlsafe(32)\\n\\ndef validate_shop(shop):\\n    if shop not in SHOPS:\\n        raise LoginError(\\\"Invalid shop\\\")\\n\\ndef token_hash(value):\\n    if not isinstance(value, str) or not TOKEN.fullmatch(value):\\n        raise LoginError(\\\"Invalid token\\\")\\n    return digest(value)\\n\\nclass CallSessions:\\n    def __init__(self, path, provider, clock=time.time):\\n        self.path = Path(path)\\n        self.provider = provider\\n        self.clock = clock\\n        # The deployment must create an owner-only directory and database.\\n        if not self.path.parent.is_dir() or self.path.parent.stat().st_mode & 0o077:\\n            raise LoginError(\\\"Private storage directory required\\\")\\n        if self.path.is_symlink():\\n            raise LoginError(\\\"Unexpected database symlink\\\")\\n        import os\\n        fd = os.open(self.path, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)\\n        os.close(fd)\\n        if self.path.stat().st_mode & 0o077:\\n            raise LoginError(\\\"Private database required\\\")\\n        with self.tx() as db:\\n            db.execute(\\\"\\\"\\\"CREATE TABLE IF NOT EXISTS calls(\\n                id TEXT PRIMARY KEY, shop TEXT NOT NULL, phone TEXT NOT NULL,\\n                ip TEXT NOT NULL, created INTEGER NOT NULL, expires INTEGER NOT NULL,\\n                state TEXT NOT NULL, provider_id TEXT UNIQUE,\\n                next_poll INTEGER NOT NULL DEFAULT 0)\\\"\\\"\\\")\\n            db.execute(\\\"CREATE INDEX IF NOT EXISTS calls_phone_time ON calls(phone,created)\\\")\\n            db.execute(\\\"CREATE INDEX IF NOT EXISTS calls_ip_time ON calls(ip,created)\\\")\\n            db.execute(\\\"\\\"\\\"CREATE TABLE IF NOT EXISTS sessions(\\n                id TEXT PRIMARY KEY, shop TEXT NOT NULL, phone TEXT NOT NULL,\\n                expires INTEGER NOT NULL, created INTEGER NOT NULL)\\\"\\\"\\\")\\n\\n    @contextmanager\\n    def tx(self):\\n        db = sqlite3.connect(self.path, timeout=5, isolation_level=None)\\n        db.row_factory = sqlite3.Row\\n        try:\\n            db.execute(\\\"BEGIN IMMEDIATE\\\")\\n            yield db\\n            db.commit()\\n        except BaseException:\\n            db.rollback()\\n            raise\\n        finally:\\n            db.close()\\n\\n    def start(self, shop, phone, trusted_ip):\\n        validate_shop(shop)\\n        try:\\n            phone = normalize_phone(phone)\\n            ip = str(ipaddress.ip_address(trusted_ip))\\n        except (ValueError, TypeError):\\n            raise LoginError(\\\"Invalid login parameters\\\") from None\\n        now = int(self.clock())\\n        challenge = token()\\n        key = digest(challenge)\\n        with self.tx() as db:\\n            # One request per phone across BOTH shops while the provider challenge\\n            # can still be active, even if a network response was lost.\\n            if db.execute(\\\"SELECT 1 FROM calls WHERE phone=? AND expires>? LIMIT 1\\\",\\n                          (phone, now)).fetchone():\\n                raise LoginError(\\\"Verification already requested; wait before retrying\\\")\\n            for column, value, limit in ((\\\"phone\\\",phone,6),(\\\"ip\\\",ip,20)):\\n                count = db.execute(\\\"SELECT count(*) FROM calls WHERE \\\"+column+\\\"=? AND created>?\\\",\\n                                   (value, now-3600)).fetchone()[0]\\n                if count >= limit:\\n                    raise LoginError(\\\"Too many verification requests\\\")\\n            if db.execute(\\\"SELECT count(*) FROM calls WHERE created>?\\\",\\n                          (now-3600,)).fetchone()[0] >= 100:\\n                raise LoginError(\\\"Verification temporarily unavailable\\\")\\n            db.execute(\\\"INSERT INTO calls(id,shop,phone,ip,created,expires,state) VALUES(?,?,?,?,?,?,?)\\\",\\n                       (key,shop,phone,ip,now,now+300,\\\"starting\\\"))\\n        try:\\n            result = self.provider.start(phone, ip)\\n            provider_id = result[\\\"check_id\\\"]\\n            dial = result[\\\"dial\\\"]\\n            backup = result.get(\\\"backup_dial\\\")\\n            if (not isinstance(provider_id,str) or not re.fullmatch(r\\\"[0-9]+-[0-9]+\\\",provider_id)\\n                or len(provider_id)>80 or not isinstance(dial,str)\\n                or not re.fullmatch(r\\\"\\\\+[1-9][0-9]{6,14}\\\",dial)\\n                or (backup is not None and (not isinstance(backup,str)\\n                    or not re.fullmatch(r\\\"\\\\+[1-9][0-9]{6,14}\\\",backup)))):\\n                raise LoginError(\\\"Invalid provider response\\\")\\n            now2=int(self.clock())\\n            expires=now+300\\n            if now2>=expires:\\n                raise LoginError(\\\"Verification expired\\\")\\n            with self.tx() as db:\\n                db.execute(\\\"UPDATE calls SET provider_id=?,state='pending',next_poll=? WHERE id=? AND state='starting'\\\",\\n                           (provider_id,now2+3,key))\\n        except Exception:\\n            # Retain reservation until original expiry; do not retry create.\\n            with self.tx() as db:\\n                db.execute(\\\"UPDATE calls SET state='failed' WHERE id=? AND state='starting'\\\", (key,))\\n            raise LoginError(\\\"Verification temporarily unavailable\\\") from None\\n        return dict(shop=shop,status=\\\"pending\\\",challenge=challenge,dial=dial,\\n                    backup_dial=backup,expires_in=expires-now2)\\n\\n    def poll(self, shop, challenge):\\n        validate_shop(shop)\\n        key = token_hash(challenge)\\n        now=int(self.clock())\\n        with self.tx() as db:\\n            row=db.execute(\\\"SELECT * FROM calls WHERE id=? AND shop=?\\\", (key,shop)).fetchone()\\n            if row is None:\\n                raise LoginError(\\\"Unknown verification\\\")\\n            if row[\\\"expires\\\"]<=now or row[\\\"state\\\"]!=\\\"pending\\\":\\n                return dict(shop=shop,status=\\\"expired\\\")\\n            if row[\\\"next_poll\\\"]>now:\\n                return dict(shop=shop,status=\\\"pending\\\")\\n            # Lease prevents overlapping provider requests. Provider timeout is 10s.\\n            db.execute(\\\"UPDATE calls SET next_poll=? WHERE id=?\\\", (now+12,key))\\n            provider_id=row[\\\"provider_id\\\"]\\n        try:\\n            status=self.provider.status(provider_id)\\n        except Exception:\\n            raise LoginError(\\\"Verification status temporarily unavailable\\\") from None\\n        with self.tx() as db:\\n            now=int(self.clock())\\n            row=db.execute(\\\"SELECT * FROM calls WHERE id=? AND shop=?\\\",(key,shop)).fetchone()\\n            if row is None or row[\\\"state\\\"]!=\\\"pending\\\" or row[\\\"expires\\\"]<=now:\\n                return dict(shop=shop,status=\\\"expired\\\")\\n            if status==\\\"pending\\\":\\n                db.execute(\\\"UPDATE calls SET next_poll=? WHERE id=?\\\", (now+3,key))\\n                return dict(shop=shop,status=\\\"pending\\\")\\n            if status==\\\"expired\\\":\\n                db.execute(\\\"UPDATE calls SET state='expired' WHERE id=?\\\",(key,))\\n                return dict(shop=shop,status=\\\"expired\\\")\\n            if status!=\\\"verified\\\":\\n                raise LoginError(\\\"Unexpected verification status\\\")\\n            session=token()\\n            db.execute(\\\"INSERT INTO sessions(id,shop,phone,expires,created) VALUES(?,?,?,?,?)\\\",\\n                       (digest(session),shop,row[\\\"phone\\\"],now+SESSION_TTL,now))\\n            db.execute(\\\"UPDATE calls SET state='consumed' WHERE id=?\\\",(key,))\\n            return dict(shop=shop,status=\\\"verified\\\",session_token=session)\\n\\n    def identity(self, shop, session):\\n        validate_shop(shop)\\n        key=token_hash(session)\\n        with self.tx() as db:\\n            row=db.execute(\\\"SELECT phone FROM sessions WHERE id=? AND shop=? AND expires>?\\\",\\n                           (key,shop,int(self.clock()))).fetchone()\\n            if row is None:\\n                raise LoginError(\\\"Invalid session\\\")\\n            # Verified phone only; never auto-link Telegram accounts or orders.\\n            return dict(shop=shop,verified_phone=\\\"+\\\"+row[\\\"phone\\\"])\\n\\n    def revoke(self, shop, session):\\n        validate_shop(shop)\\n        with self.tx() as db:\\n            db.execute(\\\"DELETE FROM sessions WHERE id=? AND shop=?\\\", (token_hash(session),shop))\\n\"\n_pwa_test_setup_src_v1=\"#!/usr/bin/env python3\\n\\\"\\\"\\\"One-time root-only SMS.RU setup. No restart, no change to orders.py.\\\"\\\"\\\"\\nimport getpass\\nimport json\\nimport os\\nfrom pathlib import Path\\nimport re\\nimport subprocess\\nimport tempfile\\nfrom urllib import parse, request, error\\n\\nclass NoRedirect(request.HTTPRedirectHandler):\\n    def redirect_request(self, req, fp, code, msg, headers, newurl):\\n        raise RuntimeError(\\\"Unexpected redirect\\\")\\n\\ndef verify(key, opener=None):\\n    if not re.fullmatch(r\\\"[A-Fa-f0-9]{8}(?:-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}\\\", key):\\n        raise ValueError(\\\"Invalid API key format\\\")\\n    opener = opener or request.build_opener(NoRedirect())\\n    req = request.Request(\\\"https://sms.ru/auth/check\\\",\\n                          data=parse.urlencode({\\\"api_id\\\":key,\\\"json\\\":\\\"1\\\"}).encode(\\\"ascii\\\"),\\n                          method=\\\"POST\\\")\\n    try:\\n        with opener.open(req, timeout=15) as response:\\n            result = json.loads(response.read(16384))\\n    except error.HTTPError as exc:\\n        raise RuntimeError(\\\"SMS.RU HTTP status: \\\"+str(exc.code)) from None\\n    except error.URLError as exc:\\n        raise RuntimeError(\\\"SMS.RU connection: \\\"+type(exc.reason).__name__) from None\\n    except (TimeoutError, OSError) as exc:\\n        raise RuntimeError(\\\"SMS.RU network: \\\"+type(exc).__name__) from None\\n    except (ValueError, UnicodeError):\\n        raise RuntimeError(\\\"SMS.RU returned non-JSON data\\\") from None\\n    if not isinstance(result, dict):\\n        raise RuntimeError(\\\"SMS.RU returned an unexpected response\\\")\\n    code=str(result.get(\\\"status_code\\\",\\\"\\\"))\\n    if result.get(\\\"status\\\") != \\\"OK\\\" or code != \\\"100\\\":\\n        raise RuntimeError(\\\"SMS.RU API status: \\\"+(code if re.fullmatch(r\\\"[0-9]{3}\\\",code) else \\\"unknown\\\"))\\n\\ndef atomic_write(path, data, mode):\\n    fd, temp = tempfile.mkstemp(prefix=\\\".smsru-\\\", dir=path.parent)\\n    try:\\n        with os.fdopen(fd,\\\"w\\\") as file:\\n            os.fchmod(file.fileno(),mode)\\n            file.write(data)\\n            file.flush()\\n            os.fsync(file.fileno())\\n        os.replace(temp,path)\\n    finally:\\n        if os.path.exists(temp):\\n            os.unlink(temp)\\n\\ndef configure(key, config_dir, dropin_dir):\\n    config_dir.mkdir(mode=0o700,parents=True,exist_ok=True)\\n    dropin_dir.mkdir(mode=0o755,parents=True,exist_ok=True)\\n    env=config_dir/\\\"smsru.env\\\"\\n    dropin=dropin_dir/\\\"90-smsru.conf\\\"\\n    definition=\\\"[Service]\\\\nEnvironmentFile=\\\"+str(env)+\\\"\\\\n\\\"\\n    if dropin.exists() and dropin.read_text()!=definition:\\n        raise RuntimeError(\\\"Existing SMS.RU systemd settings differ; stopped without replacing them\\\")\\n    atomic_write(env,\\\"SMS_RU_API_ID=\\\"+key+\\\"\\\\n\\\",0o600)\\n    atomic_write(dropin,definition,0o644)\\n\\ndef main():\\n    if os.geteuid()!=0:\\n        raise SystemExit(\\\"Run as root\\\")\\n    service=\\\"perfume-crm-orders.service\\\"\\n    if subprocess.run([\\\"systemctl\\\",\\\"is-active\\\",\\\"--quiet\\\",service]).returncode!=0:\\n        raise SystemExit(\\\"CRM service inactive; no changes made\\\")\\n    key=getpass.getpass(\\\"SMS.RU API key: \\\").strip()\\n    try:\\n        verify(key)\\n    except (ValueError, RuntimeError) as exc:\\n        # Only locally constructed messages containing safe status codes or class names.\\n        raise SystemExit(str(exc)) from None\\n    print(\\\"SMS.RU API VERIFIED\\\",flush=True)\\n    try:\\n        configure(key,Path(\\\"/etc/perfume-crm-orders\\\"),Path(\\\"/etc/systemd/system/\\\"+service+\\\".d\\\"))\\n        subprocess.run([\\\"systemctl\\\",\\\"daemon-reload\\\"],check=True)\\n    except (RuntimeError, OSError, subprocess.CalledProcessError) as exc:\\n        raise SystemExit(\\\"Server configuration failed: \\\"+type(exc).__name__) from None\\n    print(\\\"SMS.RU KEY VERIFIED AND STORED\\\")\\n    print(\\\"CRM restart not requested. Authorization not enabled.\\\")\\n\\n\\n\"\n\n# Admin-only isolated call test; never grants a customer session.\ndef _pwa_test_init_v1():\n    import os, tempfile, threading\n    from pathlib import Path\n    if not os.environ.get(\"SMS_RU_API_ID\"):\n        raise Bad(503,\"SMS.RU key is not loaded by CRM\")\n    global _pwa_test_state_v1\n    with _pwa_test_lock_v1:\n        if _pwa_test_state_v1 is None:\n            ns={\"__name__\":\"pwa_test_provider\"}\n            exec(compile(_pwa_test_provider_src_v1,\"smsru_call.py\",\"exec\"),ns)\n            exec(compile(_pwa_test_core_src_v1,\"pwa_call_sessions.py\",\"exec\"),ns)\n            temp=tempfile.TemporaryDirectory(prefix=\"perfume-call-test-\")\n            try:\n                instance=ns[\"CallSessions\"](Path(temp.name)/\"test.db\",ns[\"SmsRu\"]())\n            except Exception:\n                temp.cleanup()\n                raise\n            _pwa_test_state_v1=(temp,instance)\n        return _pwa_test_state_v1[1]\n\ndef _pwa_test_dispatch_v1(data,header):\n    import os\n    try:\n        require_admin(header)\n    except AuthError:\n        raise Bad(401,\"Unauthorized\") from None\n    shop=data.get(\"shop\")\n    if shop not in (\"gagarin\",\"minina\"):\n        raise Bad(400,\"Unknown store\")\n    action=data.get(\"action\")\n    try:\n        if action==\"pwa_call_admin_check_v1\":\n            key=os.environ.get(\"SMS_RU_API_ID\")\n            if not key:\n                return dict(shop=shop,ready=False,reason=\"SMS.RU key is not loaded\")\n            ns={\"__name__\":\"pwa_test_setup\"}\n            exec(compile(_pwa_test_setup_src_v1,\"setup_smsru.py\",\"exec\"),ns)\n            ns[\"verify\"](key)\n            return dict(shop=shop,ready=True)\n        auth=_pwa_test_init_v1()\n        if action==\"pwa_call_admin_start_v1\":\n            # Admin only; never trust browser IP or forward private IP.\n            return auth.start(shop,data.get(\"phone\"),\"127.0.0.1\")\n        if action==\"pwa_call_admin_status_v1\":\n            result=auth.poll(shop,data.get(\"challenge\"))\n            if result.get(\"status\")==\"verified\":\n                session=result.pop(\"session_token\")\n                auth.revoke(shop,session)\n            return result\n    except Exception:\n        raise Bad(503,\"SMS.RU test unavailable or rate limited. Try later.\") from None\n    raise Bad(400,\"Unknown test action\")\n\ndef dispatch(data,header):\n    if isinstance(data,dict) and data.get(\"action\") in (\"pwa_call_admin_check_v1\",\"pwa_call_admin_start_v1\",\"pwa_call_admin_status_v1\"):\n        return _pwa_test_dispatch_v1(data,header)\n    return _dispatch_before_pwa_admin_test_v1(data,header)\n"
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_pwa_admin_test_v1(',1)+'\n'+helper,1)
    print('Admin-only SMS.RU diagnostic installed',file=sys.stderr)

# Publish a non-sensitive diagnostic capability only when this code is actually running.
if 'def _dispatch_before_pwa_capability_v1(' not in src:
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    assert [a.arg for a in q.args.args]==['data','header'],'Unknown CRM dispatch interface'
    old=ast.get_source_segment(src,q)
    capability=r'''
def dispatch(data,header):
    result=_dispatch_before_pwa_capability_v1(data,header)
    if isinstance(data,dict) and data.get("action")=="config" and data.get("shop") in ("gagarin","minina") and isinstance(result,dict):
        result=dict(result)
        result["pwaCallAdminTestV1"]=True
    return result
'''
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_pwa_capability_v1(',1)+'\n'+capability,1)
    print('CRM diagnostic capability installed',file=sys.stderr)

compile(src,'orders.py','exec')
from decimal import Decimal
class Bad(Exception):
    pass
ns=dict(Decimal=Decimal,Bad=Bad,PROMOS={'gagarin':('TEST',)},sale_flag=lambda p: p.get('sale',False))
tree=ast.parse(src)
funcs=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in ('_quote_before_samples_v1','_quote_before_gift_v1','_quote_before_gift_v2','_quote_before_gift_v3','quote')]
exec(compile(ast.Module(body=funcs,type_ignores=[]),'quote-test','exec'),ns)
catalog={'a':{'name':'A','price_per_ml':150},'b':{'name':'B','price_per_ml':100},'c':{'name':'C','price_per_ml':200},'p':{'name':'P','price_per_ml':1000,'category':'Подарочная упаковка'}}
def test(items,total,promo=None,flag=True,**kw):
    data=dict(items=[dict(id=k,qty=q) for k,q in items],method='pickup',set=False,amount=total,sampleGiftV1=flag)
    data.update(kw)
    if promo:data['promo']=promo
    return ns['quote'](data,catalog,'gagarin')
assert test([('a',30),('a',3)],4500)[0]==4500
assert test([('a',30),('a',3),('c',3)],4950)[0]==4950
assert test([('a',30),('a',3)],4950,flag=False)[0]==4950
assert test([('a',20),('a',3)],3450)[0]==3450
assert test([('a',30),('a',3)],3300,'TEST')[0]==3300
assert test([('a',10),('a',10),('b',10),('c',3)],4900,set=True,box='Красный',bottle='Белый')[0]==4900
assert test([('a',10),('a',10),('b',10),('c',3)],3800,'TEST',set=True,box='Красный',bottle='Белый')[0]==3800
for items,total in [([('a',3)],0),([('a',20),('p',2),('a',3)],5000),([('a',30),('a',3),('a',3)],4500)]:
    try:test(items,total)
    except Bad:pass
    else:raise AssertionError('Sample threshold/amount bypass')
def test_v2(items,total,promo=None,check_amount=True,**kw):
    d=dict(items=[dict(id=k,qty=q) for k,q in items],method='pickup',set=False,amount=total,sampleGiftV2=True)
    d.update(kw)
    if promo:d['promo']=promo
    return ns['_quote_before_gift_v3'](d,catalog,'gagarin',check_amount)
assert test_v2([('a',30),('a',5)],4500)[0]==4500
assert '5 ml (комплимент' in test_v2([('a',30),('a',5)],4500)[1]
assert test_v2([('a',30),('a',3),('a',5)],4950)[0]==4950
assert test_v2([('a',100),('c',5)],10000)[0]==10000
assert test_v2([('a',30),('c',5)],3000,'TEST',False)[0]==3000
assert test_v2([('a',10),('a',10),('b',10),('c',5)],4900,set=True,box='Красный',bottle='Белый')[0]==4900
for items,total in [([('a',20),('a',5)],3000),([('a',30),('a',5),('c',5)],4500),([('a',20),('p',2),('a',5)],5000),([('a',30),('a',3),('a',5)],4500),([('a',90),('a',3),('a',5)],9300)]:
    try:test_v2(items,total)
    except Bad:pass
    else:raise AssertionError('Gift V2 validation bypass')
# Test the real sale function together with the existing quote logic.
import re,json
from urllib.parse import unquote
sale_node=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='sale_flag')
ns.update(re=re,json=json,unquote=unquote)
exec(compile(ast.Module(body=[sale_node],type_ignores=[]),'sale-test','exec'),ns)
catalog['a']['_shop_sale']=True
assert test_v2([('a',30)],3000)[0]==3000
try:test_v2([('a',30),('b',5)],3000)
except Bad:pass
else:raise AssertionError('Gift threshold ignored shop SALE')
catalog['a']['_shop_sale']=False
assert test_v2([('a',30),('b',5)],4500)[0]==4500
def test_v3(items,total,promo=None,check_amount=True,**kw):
    d=dict(items=[dict(id=k,qty=q) for k,q in items],method='pickup',set=False,amount=total,sampleGiftV3=True)
    d.update(kw)
    if promo:d['promo']=promo
    return ns['quote'](d,catalog,'gagarin',check_amount)
assert test_v3([('a',30),('b',3)],4500)[0]==4500
assert '3 ml (комплимент' in test_v3([('a',30),('b',3)],4500)[1]
assert test_v3([('a',30),('b',3),('b',3)],4800)[0]==4800
assert test_v3([('a',30),('b',3)],3000,'TEST',False)[0]==3000
assert test_v3([('a',10),('a',10),('b',10),('c',3)],4900,set=True,box='Красный',bottle='Белый')[0]==4900
for items,total in [([('a',20),('b',3)],3000),([('a',30),('b',3),('b',3)],4500),([('a',30),('b',5)],4500),([('a',20),('p',2),('b',3)],5000)]:
    try:test_v3(items,total)
    except Bad:pass
    else:raise AssertionError('Gift V3 validation bypass')
catalog['a']['_shop_sale']=True
try:test_v3([('a',30),('b',3)],3000)
except Bad:pass
else:raise AssertionError('Gift V3 threshold ignored shop SALE')
catalog['a']['_shop_sale']=False
try:ns['quote'](dict(items=[dict(id='a',qty=30),dict(id='b',qty=5)],method='pickup',set=False,amount=4500,sampleGiftV2=True),catalog,'gagarin')
except Bad:pass
else:raise AssertionError('Old 5 ml gift accepted')
print('Gift 3 ml quote tests passed',file=sys.stderr)
print('Independent shop SALE tests passed',file=sys.stderr)
print('Gift 5 ml quote tests passed',file=sys.stderr)
print('Gift quote tests passed',file=sys.stderr)
sys.stdout.write(src) if sys.argv[2]=="/dev/stdout" else Path(sys.argv[2]).write_text(src)
