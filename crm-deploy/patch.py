import ast,sys
from pathlib import Path
src=Path(sys.argv[1]).read_text()
if 'def _quote_before_samples_v1(' not in src:
    raise RuntimeError('Install samples V1 before gift upgrade')
# Paid samples require a scent of at least 10 ml; keep all existing price validation.
def _upgrade_sample_volume_v2(source):
    replacement='not any(type(i.get("qty")) is int and i["qty"]>=10 and str(catalog.get(str(i.get("id")),{}).get("category") or "").strip().casefold()!="подарочная упаковка" for i in data.get("items",[]) if isinstance(i,dict))'
    tree=ast.parse(source)
    legacy='_quote_before_gift_v1' if any(isinstance(n,ast.FunctionDef) and n.name=='_quote_before_gift_v1' for n in tree.body) else 'quote'
    for node in tree.body:
        if not isinstance(node,ast.FunctionDef) or node.name not in (legacy,'_first20_price_v1','_threads20_price_v1'):continue
        old=ast.get_source_segment(source,node)
        candidates=[]
        for n in ast.walk(node):
            if not isinstance(n,ast.Compare) or len(n.ops)!=1 or not isinstance(n.ops[0],ast.Lt):continue
            v=n.comparators[0]
            if isinstance(v,ast.Call) and isinstance(v.func,ast.Name) and v.func.id=='Decimal' and len(v.args)==1:v=v.args[0]
            if not isinstance(v,ast.Constant) or str(v.value)!='1500':continue
            # FIRST20's own order minimum is independent of paid-sample eligibility.
            if isinstance(n.left,ast.Name) and n.left.id=='base':continue
            candidates.append(n)
        if not candidates:
            assert replacement in old, 'Paid sample guard not recognized in '+node.name
            continue
        assert len(candidates)==1, 'Ambiguous paid sample guard in '+node.name
        new=old.replace(ast.get_source_segment(source,candidates[0]),replacement,1)
        source=source.replace(old,new,1)
    compile(source,'orders.py','exec')
    return source
src=_upgrade_sample_volume_v2(src)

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
# BLOGER: validate the full basket at ordinary prices, then waive the payable amount.
if 'def _quote_before_bloger_v1(' not in src:
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='quote')
    old=ast.get_source_segment(src,q)
    new=r'''
def quote(data,catalog,shop,check_amount=True):
    if data.get("promo")!="BLOGER":
        return _quote_before_bloger_v1(data,catalog,shop,check_amount)
    from decimal import Decimal
    if shop not in ("gagarin","minina","by_minina"):
        raise Bad(400,"Unknown store")
    normal=dict(data)
    normal.pop("promo",None)
    if any(normal.get(k) is True for k in ("sampleGiftV1","sampleGiftV2","sampleGiftV3")):
        raise Bad(400,"Compliment unavailable with BLOGER")
    total,detail=_quote_before_bloger_v1(normal,catalog,shop,False)
    amount=data.get("amount")
    if check_amount and (type(amount) not in (int,float) or not Decimal(str(amount)).is_finite() or Decimal(str(amount))!=0):
        raise Bad(409,"Catalog price mismatch")
    return Decimal(0),detail+"; BLOGER: скидка 100%, к оплате 0 ₽"
'''
    src=src.replace(old,old.replace('def quote(','def _quote_before_bloger_v1(',1)+'\n\n'+new,1)
# Expose the BLOGER revision through the read-only configuration endpoint.
if 'def _dispatch_before_bloger_config_v1(' not in src:
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    old=ast.get_source_segment(src,q)
    helper=r'''
def dispatch(data,header):
    result=_dispatch_before_bloger_config_v1(data,header)
    if isinstance(data,dict) and data.get("action")=="config" and data.get("shop") in ("gagarin","minina") and isinstance(result,dict):
        result=dict(result,blogerZeroTotalV1=True)
    return result
'''
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_bloger_config_v1(',1)+'\n'+helper,1)
# Cancellation policy: all pre-dispatch statuses, never after dispatch.
# Patch the actual legacy SQL, preserving order ownership and compare-and-set conditions.
if '# ORDER_CANCEL_BEFORE_SENT_V1' not in src:
    import re
    tree=ast.parse(src)
    raw=src.encode('utf-8')
    offsets=[0]
    for line in raw.splitlines(keepends=True):offsets.append(offsets[-1]+len(line))
    edits=[];customer_writes=0;admin_writes=0
    def _cancel_edit_v1(node,replacement):
        edits.append((offsets[node.lineno-1]+node.col_offset,offsets[node.end_lineno-1]+node.end_col_offset,replacement.encode('utf-8')))
    for node in ast.walk(tree):
        if not (isinstance(node,ast.Call) and isinstance(node.func,ast.Attribute) and node.func.attr=='execute' and node.args and isinstance(node.args[0],ast.Constant) and isinstance(node.args[0].value,str)):continue
        arg=node.args[0];sql=arg.value
        if not re.match(r'\s*UPDATE\s+crm\.orders\b',sql,re.I):continue
        if re.search(r"\bSET\s+state\s*=\s*'cancelled'",sql,re.I):
            new,n=re.subn(r"(\bstate\s+IN\s*)\(\s*'new'\s*,\s*'confirmed'\s*\)",lambda m:m.group(1)+"('new','confirmed','assembling')",sql,flags=re.I)
            if n:
                _cancel_edit_v1(arg,repr(new))
                customer_writes+=n
        elif re.match(r'\s*UPDATE\s+crm\.orders\s+SET\s+state\s*=\s*%s',sql,re.I):
            where=re.search(r'\bWHERE\b',sql,re.I)
            assert where and len(node.args)>=2 and isinstance(node.args[1],(ast.Tuple,ast.List)), 'Order state query shape changed'
            params=node.args[1]
            before=sql[:where.end()].count('%s')
            assert len(params.elts)==sql.count('%s') and before>=1,'Order state parameter mismatch'
            # Once sent or completed, do not permit cancellation or a rollback that would re-enable it.
            new=sql[:where.end()]+" (state NOT IN ('ready','sent','done') OR %s IN ('ready','sent','done')) AND"+sql[where.end():]
            values=list(params.elts)
            values.insert(before,values[0])
            _cancel_edit_v1(arg,repr(new))
            _cancel_edit_v1(params,ast.unparse(ast.Tuple(elts=values,ctx=ast.Load())))
            admin_writes+=1
    assert customer_writes>=1 and admin_writes>=1,'Order cancellation SQL anchors missing; deployment stopped'
    for a,b,v in sorted(edits,reverse=True):raw=raw[:a]+v+raw[b:]
    src=raw.decode('utf-8')
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    old=ast.get_source_segment(src,q)
    helper=r'''
def dispatch(data,header):
    result=_dispatch_before_order_cancel_policy_v1(data,header)
    if isinstance(data,dict) and data.get("action")=="config" and isinstance(result,dict):
        result=dict(result,orderCancelBeforeReadyV2=True)
    return result
'''
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_order_cancel_policy_v1(',1)+'\n'+helper,1)
    src+='\n# ORDER_CANCEL_BEFORE_SENT_V1\n'
    print('Customer and admin order cancellation policy patched',file=sys.stderr)

# Upgrade existing installations of the earlier cancellation policy.
src=src.replace("('new','confirmed','assembling','ready')","('new','confirmed','assembling')")
src=src.replace("(state NOT IN ('sent','done') OR %s IN ('sent','done'))","(state NOT IN ('ready','sent','done') OR %s IN ('ready','sent','done'))")
src=src.replace("orderCancelBeforeSentV1","orderCancelBeforeReadyV2")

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

# Upgrade the admin diagnostic on both existing and first-time deployments.
if 'def _pwa_admin_call_error_v2(' not in src:
    def update_test_source(name, replacements):
        node=next(n for n in ast.parse(src).body if isinstance(n,ast.Assign)
                  and any(isinstance(t,ast.Name) and t.id==name for t in n.targets))
        code=ast.literal_eval(node.value)
        for old,new in replacements:
            if code.count(old)!=1:
                raise RuntimeError('Unexpected admin diagnostic source: '+name)
            code=code.replace(old,new)
        return src.replace(ast.get_source_segment(src,node),name+'='+repr(code),1)

    src=update_test_source('_pwa_test_provider_src_v1', [
        ('raise ProviderError("SMS.RU rejected request")',
         'code = str(result.get("status_code", "")) if isinstance(result, dict) else ""\n'
         '            if re.fullmatch(r"[0-9]{3}", code):\n'
         '                raise ProviderError("SMS.RU code " + code)\n'
         '            raise ProviderError("SMS.RU rejected request")'),
    ])
    src=update_test_source('_pwa_test_core_src_v1', [
        ('        except Exception:\n            # Retain reservation',
         '        except Exception as exc:\n            # Retain reservation'),
        ('            raise LoginError("Verification temporarily unavailable") from None',
         '            if isinstance(exc, ProviderError):\n                raise\n'
         '            raise LoginError("Verification temporarily unavailable") from None'),
        ('        except Exception:\n            raise LoginError("Verification status temporarily unavailable")',
         '        except ProviderError:\n            raise\n'
         '        except Exception:\n            raise LoginError("Verification status temporarily unavailable")'),
    ])
    diagnostic=r'''
def _pwa_admin_call_error_v2(exc):
    import re
    # Return only local fixed messages or a three-digit service code.
    message=str(exc)
    if type(exc).__name__=="ProviderError":
        code=re.fullmatch(r"SMS\.RU code ([0-9]{3})",message)
        if code:
            detail={"202":"Проверьте номер телефона."}.get(code[1],"")
            return Bad(502,("SMS.RU отклонил запрос. Код "+code[1]+". "+detail).strip())
        if message in ("Invalid provider dial number","Invalid provider verification ID","Unknown verification status"):
            return Bad(502,"SMS.RU вернул неожиданный формат данных проверки.")
        return Bad(502,"Не удалось получить корректный ответ от SMS.RU.")
    if type(exc).__name__=="LoginError":
        errors={
            "Invalid login parameters":(400,"Введите телефон в формате +7 и десять цифр."),
            "Verification already requested; wait before retrying":(429,"Для этого номера уже был запрос. Между попытками должно пройти 5 минут."),
            "Too many verification requests":(429,"Достигнут часовой лимит попыток. Повторите через час."),
            "Unknown verification":(404,"Проверка не найдена. Начните заново."),
        }
        if message in errors:
            return Bad(*errors[message])
    return Bad(503,"Внутренняя ошибка проверки звонка в CRM.")
'''
    target='def _pwa_test_dispatch_v1(data,header):'
    old='    except Exception:\n        raise Bad(503,"SMS.RU test unavailable or rate limited. Try later.") from None'
    assert src.count(target)==1 and src.count(old)==1,'Unknown admin diagnostic handler'
    src=src.replace(target,diagnostic+'\n'+target,1).replace(old,
        '    except Bad:\n        raise\n    except Exception as exc:\n        raise _pwa_admin_call_error_v2(exc) from None',1)
    cap='        result["pwaCallAdminTestV1"]=True'
    assert src.count(cap)==1,'Missing admin test capability'
    src=src.replace(cap,cap+'\n        result["pwaCallAdminDiagnosticsV2"]=True',1)

# Phone-only PWA customer flow; disabled in this staging build.
if 'def _dispatch_before_pwa_customer_v1(' not in src:
    tree=ast.parse(src)
    q=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    assert [a.arg for a in q.args.args]==['data','header'],'Unknown CRM dispatch interface'
    old=ast.get_source_segment(src,q)
    helper="_pwa_customer_provider_src_v1=\"\\\"\\\"\\\"Server-only SMS.RU call verification. Staging adapter, not an auth endpoint.\\\"\\\"\\\"\\nimport ipaddress\\nimport json\\nimport os\\nimport re\\nfrom urllib import request, parse\\n\\nclass ProviderError(Exception):\\n    pass\\n\\nclass NoRedirect(request.HTTPRedirectHandler):\\n    def redirect_request(self, req, fp, code, msg, headers, newurl):\\n        raise ProviderError(\\\"Unexpected provider redirect\\\")\\n\\ndef normalize_phone(value):\\n    if not isinstance(value, str) or not re.fullmatch(r\\\"[+\\\\d ()-]+\\\", value.strip(), re.ASCII):\\n        raise ValueError(\\\"Invalid telephone number\\\")\\n    digits = re.sub(r\\\"\\\\D\\\", \\\"\\\", value)\\n    if len(digits) == 11 and digits.startswith(\\\"8\\\"):\\n        digits = \\\"7\\\" + digits[1:]\\n    if not re.fullmatch(r\\\"7[0-9]{10}\\\", digits):\\n        raise ValueError(\\\"Invalid telephone number\\\")\\n    return digits\\n\\ndef _dial_number(value):\\n    if not isinstance(value, str) or not re.fullmatch(r\\\"\\\\+[1-9][0-9]{6,14}\\\", value):\\n        raise ProviderError(\\\"Invalid provider dial number\\\")\\n    return value\\n\\nclass SmsRu:\\n    def __init__(self, api_key=None, opener=None):\\n        self._key = api_key if api_key is not None else os.environ.get(\\\"SMS_RU_API_ID\\\")\\n        if not self._key or not self._key.strip():\\n            raise ProviderError(\\\"SMS.RU is not configured\\\")\\n        self._opener = opener or request.build_opener(NoRedirect())\\n\\n    def _call(self, operation, **fields):\\n        if operation not in {\\\"add\\\", \\\"status\\\"}:\\n            raise ValueError(\\\"Invalid operation\\\")\\n        data = parse.urlencode({\\\"api_id\\\": self._key, \\\"json\\\": \\\"1\\\", **fields}).encode(\\\"ascii\\\")\\n        req = request.Request(\\\"https://sms.ru/callcheck/\\\" + operation, data=data,\\n                              headers={\\\"Accept\\\": \\\"application/json\\\",\\n                                       \\\"Content-Type\\\": \\\"application/x-www-form-urlencoded\\\"},\\n                              method=\\\"POST\\\")\\n        try:\\n            with self._opener.open(req, timeout=10) as response:\\n                raw = response.read(32769)\\n            if len(raw) > 32768:\\n                raise ValueError(\\\"Response too long\\\")\\n            result = json.loads(raw)\\n        except Exception:\\n            # Never include provider body, key, request or telephone in errors/logs.\\n            raise ProviderError(\\\"SMS.RU unavailable or invalid response\\\") from None\\n        if not isinstance(result, dict) or result.get(\\\"status\\\") != \\\"OK\\\" or str(result.get(\\\"status_code\\\")) != \\\"100\\\":\\n            raise ProviderError(\\\"SMS.RU rejected request\\\")\\n        return result\\n\\n    def start(self, phone, trusted_ip=None):\\n        fields = {\\\"phone\\\": normalize_phone(phone)}\\n        if trusted_ip:\\n            # Caller must derive this from trusted proxy metadata, not client JSON.\\n            try:\\n                ip = ipaddress.ip_address(trusted_ip)\\n                if ip.is_global:\\n                    fields[\\\"ip\\\"] = str(ip)\\n            except ValueError:\\n                pass\\n        result = self._call(\\\"add\\\", **fields)\\n        check_id = result.get(\\\"check_id\\\")\\n        if not isinstance(check_id, str) or not re.fullmatch(r\\\"[0-9]+-[0-9]+\\\", check_id) or len(check_id) > 80:\\n            raise ProviderError(\\\"Invalid provider verification ID\\\")\\n        main = _dial_number(result.get(\\\"call_phone\\\"))\\n        backup = _dial_number(result[\\\"call_phone2\\\"]) if result.get(\\\"call_phone2\\\") else None\\n        # Keep check_id on server. Never authorize by provider HTML or client callback.\\n        return {\\\"check_id\\\": check_id, \\\"dial\\\": main, \\\"backup_dial\\\": backup, \\\"expires_in\\\": 300}\\n\\n    def status(self, check_id):\\n        if not isinstance(check_id, str) or not re.fullmatch(r\\\"[0-9]+-[0-9]+\\\", check_id) or len(check_id) > 80:\\n            raise ValueError(\\\"Invalid verification ID\\\")\\n        result = self._call(\\\"status\\\", check_id=check_id)\\n        code = str(result.get(\\\"check_status\\\"))\\n        if code not in {\\\"400\\\", \\\"401\\\", \\\"402\\\"}:\\n            raise ProviderError(\\\"Unknown verification status\\\")\\n        return {\\\"400\\\": \\\"pending\\\", \\\"401\\\": \\\"verified\\\", \\\"402\\\": \\\"expired\\\"}[code]\\n\"\n_pwa_customer_src_v1=\"\\\"\\\"\\\"Independent PWA accounts and atomic orders, using the existing CRM database.\\n\\nNo Telegram identifier is synthesized, and phone matching never claims Telegram orders.\\nThe production wrapper must keep this module disabled until the separate SQL migration,\\nprivacy notice and launch validation are complete. No credentials enter source control.\\n\\\"\\\"\\\"\\nfrom contextlib import contextmanager, closing\\nfrom datetime import date\\nfrom decimal import Decimal\\nimport hashlib\\nimport json\\nimport re\\nimport secrets\\nimport time\\nimport uuid\\n\\nfrom psycopg2.extras import Json\\n\\n\\nSHOP_MAP={\\\"gagarin\\\":\\\"gagarin\\\",\\\"minina\\\":\\\"by_minina\\\"}\\nPOLICY=\\\"pwa-phone-v1-20261225\\\"\\nTTL=30*86400\\nTOKEN=re.compile(r\\\"[A-Za-z0-9_-]{43}\\\")\\nCALL_LOCK=81372120261225\\nORDER_KEYS={\\\"id\\\",\\\"items\\\",\\\"amount\\\",\\\"method\\\",\\\"set\\\",\\\"box\\\",\\\"bottle\\\",\\\"promo\\\",\\\"sampleGiftV3\\\",\\\"city\\\",\\\"address\\\",\\\"comment\\\",\\\"phone\\\"}\\n\\nclass PwaError(Exception):\\n    def __init__(self,status,message):\\n        super().__init__(message)\\n        self.status=status\\n        self.message=message\\n\\ndef fail(status,message):\\n    raise PwaError(status,message)\\n\\ndef hash_token(t):\\n    return hashlib.sha256(t.encode(\\\"ascii\\\")).hexdigest()\\n\\ndef opaque():\\n    return secrets.token_urlsafe(32)\\n\\ndef token_hash(t):\\n    if not isinstance(t,str) or not TOKEN.fullmatch(t):\\n        fail(401,\\\"Войдите по номеру телефона\\\")\\n    return hash_token(t)\\n\\ndef text(value,maxlen,required=True):\\n    if not isinstance(value,str):\\n        fail(400,\\\"Проверьте заполненные поля\\\")\\n    v=value.strip()\\n    if len(v)>maxlen or (required and not v) or any(ord(c)<32 or ord(c)==127 for c in v):\\n        fail(400,\\\"Проверьте заполненные поля\\\")\\n    return v\\n\\ndef phone_number(value):\\n    try:\\n        return normalize_phone(value)\\n    except (ValueError,TypeError):\\n        fail(400,\\\"Введите российский номер телефона\\\")\\n\\ndef order_uuid(value):\\n    try:\\n        if not isinstance(value,str):\\n            raise ValueError()\\n        return str(uuid.UUID(value))\\n    except (ValueError,TypeError):\\n        fail(400,\\\"Неверный номер заявки\\\")\\n\\ndef profile_fields(p):\\n    if not isinstance(p,dict) or set(p)!={\\\"firstName\\\",\\\"lastName\\\",\\\"patronymic\\\",\\\"birthDate\\\"}:\\n        fail(400,\\\"Заполните личные данные\\\")\\n    try:\\n        birth=date.fromisoformat(p[\\\"birthDate\\\"])\\n        if birth.year<1900 or birth>date.today():\\n            raise ValueError()\\n    except (ValueError,TypeError):\\n        fail(400,\\\"Проверьте дату рождения\\\")\\n    return {\\\"firstName\\\":text(p[\\\"firstName\\\"],100),\\\"lastName\\\":text(p[\\\"lastName\\\"],100),\\n            \\\"patronymic\\\":text(p[\\\"patronymic\\\"],100,False),\\\"birthDate\\\":birth.isoformat()}\\n\\nclass PwaCustomer:\\n    def __init__(self,connect,provider,catalog,quote,clock=time.time):\\n        self.connect,self.provider,self.catalog,self.quote,self.clock=connect,provider,catalog,quote,clock\\n\\n    @contextmanager\\n    def tx(self):\\n        with closing(self.connect()) as conn:\\n            with conn,conn.cursor() as cur:\\n                yield cur\\n\\n    def legacy_contract(self,c):\\n        # Validate the existing database without changing or reading personal data.\\n        c.execute(\\\"\\\"\\\"SELECT column_name,udt_name,is_nullable,column_default,is_identity,is_generated\\n            FROM information_schema.columns WHERE table_schema='crm' AND table_name='orders'\\\"\\\"\\\")\\n        cols={row[0]:row[1:] for row in c.fetchall()}\\n        required={\\\"id\\\":\\\"uuid\\\",\\\"shop\\\":\\\"text\\\",\\\"payload\\\":\\\"jsonb\\\",\\\"detail\\\":\\\"text\\\",\\n                  \\\"contact_phone\\\":\\\"text\\\",\\\"state\\\":\\\"text\\\",\\\"cancel_reason\\\":\\\"text\\\",\\\"at\\\":\\\"timestamptz\\\",\\n                  \\\"cancelled_at\\\":\\\"timestamptz\\\"}\\n        if any(name not in cols or cols[name][0]!=kind for name,kind in required.items()):\\n            return False\\n        if any(name not in cols or cols[name][0] not in (\\\"int2\\\",\\\"int4\\\",\\\"int8\\\",\\\"numeric\\\") for name in (\\\"amount\\\",\\\"order_no\\\")):\\n            return False\\n        if \\\"person\\\" not in cols or cols[\\\"person\\\"][1]!=\\\"YES\\\":\\n            return False\\n        supplied={\\\"id\\\",\\\"shop\\\",\\\"amount\\\",\\\"detail\\\",\\\"payload\\\",\\\"person\\\",\\\"order_no\\\",\\\"contact_phone\\\"}\\n        if any(name not in supplied and v[1]==\\\"NO\\\" and v[2] is None and v[3]!=\\\"YES\\\" and v[4]!=\\\"ALWAYS\\\"\\n               for name,v in cols.items()):\\n            return False\\n        if cols[\\\"at\\\"][2] is None or cols[\\\"state\\\"][2] is None:\\n            return False\\n        c.execute(\\\"SELECT next_no FROM crm.order_number_counter WHERE singleton=true\\\")\\n        rows=c.fetchall()\\n        if len(rows)!=1 or not isinstance(rows[0][0],int) or rows[0][0]<1:\\n            return False\\n        c.execute(\\\"\\\"\\\"SELECT has_table_privilege(current_user,'crm.orders','SELECT'),\\n            has_table_privilege(current_user,'crm.orders','INSERT'),\\n            has_table_privilege(current_user,'crm.orders','UPDATE'),\\n            has_table_privilege(current_user,'crm.order_number_counter','SELECT'),\\n            has_table_privilege(current_user,'crm.order_number_counter','UPDATE')\\\"\\\"\\\")\\n        return all(c.fetchone())\\n\\n    def ready(self):\\n        try:\\n            with self.tx() as c:\\n                if not self.legacy_contract(c):\\n                    return False\\n                c.execute(\\\"SELECT id,shop,phone,consent_version,profile FROM crm.pwa_phone_accounts_v1 LIMIT 0\\\")\\n                c.execute(\\\"SELECT id,provider_id,next_poll FROM crm.pwa_call_challenges_v1 LIMIT 0\\\")\\n                c.execute(\\\"SELECT id,account_id,expires FROM crm.pwa_sessions_v1 LIMIT 0\\\")\\n                c.execute(\\\"SELECT order_id,account_id,request_hash FROM crm.pwa_order_owners_v1 LIMIT 0\\\")\\n                for name in (\\\"pwa_phone_accounts_v1\\\",\\\"pwa_call_challenges_v1\\\",\\\"pwa_sessions_v1\\\",\\\"pwa_order_owners_v1\\\"):\\n                    for action in (\\\"SELECT\\\",\\\"INSERT\\\",\\\"UPDATE\\\",\\\"DELETE\\\"):\\n                        c.execute(\\\"SELECT has_table_privilege(current_user,%s,%s)\\\",(\\\"crm.\\\"+name,action))\\n                        if not c.fetchone()[0]:\\n                            return False\\n            return True\\n        except Exception:\\n            return False\\n\\n    def provision(self,migration):\\n        # Fixed, additive DDL only. Never elevate the CRM database role.\\n        if self.ready():\\n            return \\\"ready\\\"\\n        try:\\n            with self.tx() as c:\\n                c.execute(\\\"SET LOCAL lock_timeout='2s'\\\")\\n                c.execute(\\\"SET LOCAL statement_timeout='5s'\\\")\\n                c.execute(\\\"SELECT pg_advisory_xact_lock(%s)\\\",(CALL_LOCK+1,))\\n                if not self.legacy_contract(c):\\n                    return \\\"legacy_contract_mismatch\\\"\\n                c.execute(\\\"SELECT has_schema_privilege(current_user,'crm','CREATE')\\\")\\n                if not c.fetchone()[0]:\\n                    return \\\"schema_owner_required\\\"\\n                # Caller supplies reviewed migration without transaction boundaries.\\n                c.execute(migration)\\n            return \\\"ready\\\" if self.ready() else \\\"storage_check_failed\\\"\\n        except Exception:\\n            return \\\"migration_failed\\\"\\n\\n    def authenticate(self,c,shop,header):\\n        if not isinstance(header,str) or not header.startswith(\\\"Bearer \\\"):\\n            fail(401,\\\"Войдите по номеру телефона\\\")\\n        key=token_hash(header[7:])\\n        c.execute(\\\"\\\"\\\"SELECT a.id::text,a.phone,a.profile FROM crm.pwa_sessions_v1 s\\n            JOIN crm.pwa_phone_accounts_v1 a ON a.shop=s.shop AND a.id=s.account_id\\n            WHERE s.id=%s AND s.shop=%s AND s.expires>%s AND a.consent_version=%s\\n            FOR SHARE OF s,a\\\"\\\"\\\",(key,shop,int(self.clock()),POLICY))\\n        row=c.fetchone()\\n        if row is None:\\n            fail(401,\\\"Срок входа истёк. Подтвердите телефон\\\")\\n        return row,key\\n\\n    def start(self,external,data):\\n        if set(data)!={\\\"action\\\",\\\"shop\\\",\\\"phone\\\",\\\"accept\\\",\\\"version\\\"} or data.get(\\\"accept\\\") is not True or data.get(\\\"version\\\")!=POLICY:\\n            fail(400,\\\"Подтвердите условия обработки данных\\\")\\n        shop=SHOP_MAP[external]\\n        phone=phone_number(data[\\\"phone\\\"])\\n        now=int(self.clock())\\n        challenge=opaque()\\n        key=hash_token(challenge)\\n        with self.tx() as c:\\n            c.execute(\\\"SELECT pg_advisory_xact_lock(%s)\\\",(CALL_LOCK,))\\n            c.execute(\\\"DELETE FROM crm.pwa_call_challenges_v1 WHERE expires<%s\\\",(now-7*86400,))\\n            c.execute(\\\"DELETE FROM crm.pwa_sessions_v1 WHERE expires<=%s\\\",(now,))\\n            c.execute(\\\"SELECT count(*) FROM crm.pwa_call_challenges_v1 WHERE phone=%s AND expires>%s\\\",(phone,now))\\n            if c.fetchone()[0]:\\n                fail(429,\\\"Проверка уже запрошена. Повторите после её окончания\\\")\\n            c.execute(\\\"SELECT count(*) FROM crm.pwa_call_challenges_v1 WHERE phone=%s AND created>%s\\\",(phone,now-3600))\\n            if c.fetchone()[0]>=6:\\n                fail(429,\\\"Слишком много попыток. Попробуйте позже\\\")\\n            c.execute(\\\"SELECT count(*) FROM crm.pwa_call_challenges_v1 WHERE created>%s\\\",(now-3600,))\\n            if c.fetchone()[0]>=100:\\n                fail(429,\\\"Сервис временно занят\\\")\\n            c.execute(\\\"\\\"\\\"INSERT INTO crm.pwa_call_challenges_v1\\n                (id,shop,phone,consent_version,created,expires,state)\\n                VALUES(%s,%s,%s,%s,%s,%s,'starting')\\\"\\\"\\\",(key,shop,phone,POLICY,now,now+300))\\n        try:\\n            result=self.provider.start(phone)\\n            pid=result[\\\"check_id\\\"]\\n            dial=result[\\\"dial\\\"]\\n            backup=result.get(\\\"backup_dial\\\")\\n            if not isinstance(pid,str) or not re.fullmatch(r\\\"[0-9]+-[0-9]+\\\",pid) or len(pid)>80:\\n                raise ValueError()\\n            if not isinstance(dial,str) or not re.fullmatch(r\\\"\\\\+[1-9][0-9]{6,14}\\\",dial):\\n                raise ValueError()\\n            if backup is not None and (not isinstance(backup,str) or not re.fullmatch(r\\\"\\\\+[1-9][0-9]{6,14}\\\",backup)):\\n                raise ValueError()\\n            now2=int(self.clock())\\n            if now2>=now+300:\\n                raise ValueError()\\n            with self.tx() as c:\\n                c.execute(\\\"\\\"\\\"UPDATE crm.pwa_call_challenges_v1 SET provider_id=%s,state='pending',next_poll=%s\\n                    WHERE id=%s AND state='starting'\\\"\\\"\\\",(pid,now2+5,key))\\n                if c.rowcount!=1:\\n                    raise ValueError()\\n        except Exception:\\n            with self.tx() as c:\\n                c.execute(\\\"UPDATE crm.pwa_call_challenges_v1 SET state='failed' WHERE id=%s AND state='starting'\\\",(key,))\\n            fail(503,\\\"Не удалось начать проверку звонком\\\")\\n        return {\\\"shop\\\":external,\\\"status\\\":\\\"pending\\\",\\\"challenge\\\":challenge,\\\"dial\\\":dial,\\n                \\\"backup_dial\\\":backup,\\\"expires_in\\\":now+300-now2}\\n\\n    def poll(self,external,data):\\n        if set(data)!={\\\"action\\\",\\\"shop\\\",\\\"challenge\\\"}:\\n            fail(400,\\\"Некорректная проверка\\\")\\n        key=token_hash(data[\\\"challenge\\\"])\\n        shop=SHOP_MAP[external]\\n        now=int(self.clock())\\n        with self.tx() as c:\\n            c.execute(\\\"\\\"\\\"SELECT provider_id,state,expires,next_poll FROM crm.pwa_call_challenges_v1\\n                WHERE id=%s AND shop=%s FOR UPDATE\\\"\\\"\\\",(key,shop))\\n            row=c.fetchone()\\n            if not row:\\n                fail(401,\\\"Проверка недоступна\\\")\\n            if row[1]!=\\\"pending\\\" or row[2]<=now:\\n                return {\\\"shop\\\":external,\\\"status\\\":\\\"expired\\\"}\\n            if row[3]>now:\\n                return {\\\"shop\\\":external,\\\"status\\\":\\\"pending\\\"}\\n            c.execute(\\\"UPDATE crm.pwa_call_challenges_v1 SET next_poll=%s WHERE id=%s\\\",(now+15,key))\\n            pid=row[0]\\n        try:\\n            status=self.provider.status(pid)\\n        except Exception:\\n            fail(503,\\\"Не удалось получить статус звонка\\\")\\n        with self.tx() as c:\\n            now=int(self.clock())\\n            c.execute(\\\"\\\"\\\"SELECT state,expires,phone,consent_version FROM crm.pwa_call_challenges_v1\\n                WHERE id=%s AND shop=%s FOR UPDATE\\\"\\\"\\\",(key,shop))\\n            row=c.fetchone()\\n            if not row or row[0]!=\\\"pending\\\" or row[1]<=now:\\n                return {\\\"shop\\\":external,\\\"status\\\":\\\"expired\\\"}\\n            if status==\\\"pending\\\":\\n                c.execute(\\\"UPDATE crm.pwa_call_challenges_v1 SET next_poll=%s WHERE id=%s\\\",(now+5,key))\\n                return {\\\"shop\\\":external,\\\"status\\\":\\\"pending\\\"}\\n            if status==\\\"expired\\\":\\n                c.execute(\\\"UPDATE crm.pwa_call_challenges_v1 SET state='expired' WHERE id=%s\\\",(key,))\\n                return {\\\"shop\\\":external,\\\"status\\\":\\\"expired\\\"}\\n            if status!=\\\"verified\\\" or row[3]!=POLICY:\\n                fail(503,\\\"Некорректный статус проверки\\\")\\n            c.execute(\\\"\\\"\\\"INSERT INTO crm.pwa_phone_accounts_v1(id,shop,phone,consent_version)\\n                VALUES(%s,%s,%s,%s) ON CONFLICT(shop,phone) DO UPDATE SET\\n                consent_version=EXCLUDED.consent_version,\\n                consent_at=CASE WHEN crm.pwa_phone_accounts_v1.consent_version=EXCLUDED.consent_version\\n                    THEN crm.pwa_phone_accounts_v1.consent_at ELSE now() END\\n                RETURNING id::text\\\"\\\"\\\",(str(uuid.uuid4()),shop,row[2],POLICY))\\n            account=c.fetchone()[0]\\n            session=opaque()\\n            c.execute(\\\"INSERT INTO crm.pwa_sessions_v1(id,shop,account_id,expires) VALUES(%s,%s,%s,%s)\\\",\\n                      (hash_token(session),shop,account,now+TTL))\\n            c.execute(\\\"UPDATE crm.pwa_call_challenges_v1 SET state='consumed' WHERE id=%s\\\",(key,))\\n        return {\\\"shop\\\":external,\\\"status\\\":\\\"verified\\\",\\\"session_token\\\":session}\\n\\n    def identity(self,external,header):\\n        with self.tx() as c:\\n            (aid,phone,profile),_=self.authenticate(c,SHOP_MAP[external],header)\\n        return {\\\"shop\\\":external,\\\"verifiedPhone\\\":\\\"+\\\"+phone,\\\"profile\\\":profile}\\n\\n    def save_profile(self,external,header,data):\\n        if set(data)!={\\\"action\\\",\\\"shop\\\",\\\"profile\\\"}:\\n            fail(400,\\\"Некорректные данные\\\")\\n        profile=profile_fields(data[\\\"profile\\\"])\\n        shop=SHOP_MAP[external]\\n        with self.tx() as c:\\n            (aid,phone,_),_=self.authenticate(c,shop,header)\\n            c.execute(\\\"UPDATE crm.pwa_phone_accounts_v1 SET profile=%s WHERE shop=%s AND id=%s\\\",(Json(profile),shop,aid))\\n        return {\\\"shop\\\":external,\\\"verifiedPhone\\\":\\\"+\\\"+phone,\\\"profile\\\":profile}\\n\\n    def logout(self,external,header,delete=False):\\n        shop=SHOP_MAP[external]\\n        with self.tx() as c:\\n            (aid,_,_),key=self.authenticate(c,shop,header)\\n            if delete:\\n                c.execute(\\\"DELETE FROM crm.pwa_phone_accounts_v1 WHERE shop=%s AND id=%s\\\",(shop,aid))\\n            else:\\n                c.execute(\\\"DELETE FROM crm.pwa_sessions_v1 WHERE shop=%s AND id=%s\\\",(shop,key))\\n        return {\\\"shop\\\":external,\\\"ok\\\":True}\\n\\n    def order(self,external,header,data):\\n        if set(data)-({\\\"shop\\\",\\\"action\\\"}|ORDER_KEYS):\\n            fail(400,\\\"Недопустимые поля заказа\\\")\\n        shop=SHOP_MAP[external]\\n        oid=order_uuid(data.get(\\\"id\\\"))\\n        method=data.get(\\\"method\\\")\\n        if method not in (\\\"pickup\\\",\\\"ozon\\\") or (external==\\\"minina\\\" and method!=\\\"ozon\\\"):\\n            fail(400,\\\"Выберите доступный способ получения\\\")\\n        city=text(data.get(\\\"city\\\",\\\"\\\"),100,method==\\\"ozon\\\") if method==\\\"ozon\\\" else \\\"\\\"\\n        address=text(data.get(\\\"address\\\",\\\"\\\"),250,method==\\\"ozon\\\") if method==\\\"ozon\\\" else \\\"\\\"\\n        comment=text(data.get(\\\"comment\\\",\\\"\\\"),500,False)\\n        submitted_phone=phone_number(data.get(\\\"phone\\\"))\\n        # Only the existing catalog quote determines the final total, not the client.\\n        payload={k:data[k] for k in (\\\"items\\\",\\\"method\\\",\\\"set\\\",\\\"box\\\",\\\"bottle\\\",\\\"promo\\\",\\\"sampleGiftV3\\\") if k in data}\\n        payload[\\\"delivery\\\"]={\\\"city\\\":city,\\\"address\\\":address,\\\"comment\\\":comment}\\n        payload[\\\"source\\\"]=\\\"pwa\\\"\\n        try:\\n            amount=Decimal(str(data[\\\"amount\\\"]))\\n            if type(data[\\\"amount\\\"]) not in (int,float) or not amount.is_finite() or amount!=amount.to_integral_value() or not 0<amount<=10000000:\\n                raise ValueError()\\n            fingerprint=hashlib.sha256(json.dumps([payload,int(amount),submitted_phone],sort_keys=True,ensure_ascii=False,allow_nan=False,separators=(\\\",\\\",\\\":\\\")).encode()).hexdigest()\\n        except (ValueError,TypeError,KeyError,ArithmeticError):\\n            fail(400,\\\"Некорректная сумма или состав заказа\\\")\\n        def existing(c,aid):\\n            c.execute(\\\"\\\"\\\"SELECT o.shop,o.state,o.order_no,x.account_id::text,x.request_hash\\n                FROM crm.orders o LEFT JOIN crm.pwa_order_owners_v1 x ON x.order_id=o.id\\n                WHERE o.id=%s\\\"\\\"\\\",(oid,))\\n            row=c.fetchone()\\n            if row is None:\\n                return None\\n            if row[0]!=shop or row[3]!=aid or row[4]!=fingerprint:\\n                fail(409,\\\"Номер заявки уже использован\\\")\\n            return {\\\"shop\\\":external,\\\"id\\\":oid,\\\"state\\\":row[1],\\\"orderNo\\\":str(row[2]).zfill(6)}\\n        with self.tx() as c:\\n            (aid,phone,profile),_=self.authenticate(c,shop,header)\\n            if phone!=submitted_phone or not profile:\\n                fail(400,\\\"Подтвердите телефон и заполните профиль\\\")\\n            previous=existing(c,aid)\\n            if previous is not None:\\n                return previous\\n        try:\\n            catalog=self.catalog(shop)\\n        except Exception:\\n            fail(503,\\\"Каталог временно недоступен\\\")\\n        quote_data={k:data[k] for k in (\\\"items\\\",\\\"amount\\\",\\\"method\\\",\\\"set\\\",\\\"box\\\",\\\"bottle\\\",\\\"promo\\\",\\\"sampleGiftV3\\\") if k in data}\\n        total,detail=self.quote(quote_data,catalog,shop)\\n        if Decimal(str(total))!=amount:\\n            fail(409,\\\"Цена заказа изменилась\\\")\\n        with self.tx() as c:\\n            (current,phone,profile),_=self.authenticate(c,shop,header)\\n            if current!=aid or phone!=submitted_phone or not profile:\\n                fail(401,\\\"Войдите заново\\\")\\n            # Same counter lock and sequence as every Telegram order.\\n            c.execute(\\\"SELECT next_no FROM crm.order_number_counter WHERE singleton=true FOR UPDATE\\\")\\n            row=c.fetchone()\\n            if not row:\\n                fail(503,\\\"Нумерация заказов недоступна\\\")\\n            number=row[0]\\n            previous=existing(c,aid)\\n            if previous is not None:\\n                return previous\\n            buyer=\\\" \\\".join(profile[k] for k in (\\\"lastName\\\",\\\"firstName\\\",\\\"patronymic\\\") if profile.get(k))\\n            info=[\\\"Покупатель: \\\"+buyer,\\\"Самовывоз\\\" if method==\\\"pickup\\\" else \\\"ПВЗ Ozon: \\\"+city+\\\", \\\"+address]\\n            if comment:\\n                info.append(\\\"Комментарий: \\\"+comment)\\n            detail=detail+\\\"; \\\"+\\\"; \\\".join(info)\\n            c.execute(\\\"\\\"\\\"INSERT INTO crm.orders(id,shop,amount,detail,payload,person,order_no,contact_phone)\\n                VALUES(%s,%s,%s,%s,%s,NULL,%s,%s)\\\"\\\"\\\",(oid,shop,int(amount),detail,Json(payload),number,phone))\\n            c.execute(\\\"INSERT INTO crm.pwa_order_owners_v1(order_id,shop,account_id,request_hash) VALUES(%s,%s,%s,%s)\\\",(oid,shop,aid,fingerprint))\\n            c.execute(\\\"UPDATE crm.order_number_counter SET next_no=next_no+1 WHERE singleton=true\\\")\\n        return {\\\"shop\\\":external,\\\"id\\\":oid,\\\"state\\\":\\\"new\\\",\\\"orderNo\\\":str(number).zfill(6)}\\n\\n    def history(self,external,header):\\n        shop=SHOP_MAP[external]\\n        with self.tx() as c:\\n            (aid,_,_),_=self.authenticate(c,shop,header)\\n            c.execute(\\\"\\\"\\\"SELECT o.id::text,o.at,o.amount,o.detail,o.state,o.payload,o.order_no,o.cancel_reason,o.cancelled_at\\n                FROM crm.orders o JOIN crm.pwa_order_owners_v1 x ON x.order_id=o.id AND x.shop=o.shop\\n                WHERE x.shop=%s AND x.account_id=%s AND o.at>=to_timestamp(1798103774.291)\\n                ORDER BY o.at DESC LIMIT 101\\\"\\\"\\\",(shop,aid))\\n            rows=c.fetchall()\\n        out=[]\\n        for oid,at,amount,detail,state,payload,number,reason,ct in rows[:100]:\\n            item={k:payload[k] for k in (\\\"items\\\",\\\"method\\\",\\\"set\\\",\\\"box\\\",\\\"bottle\\\",\\\"promo\\\",\\\"sampleGiftV3\\\",\\\"delivery\\\") if k in payload}\\n            item.update(id=oid,at=int(at.timestamp()*1000),amount=float(amount),detail=detail,state=state,orderNo=str(number).zfill(6),cancelReason=reason,cancelledAt=int(ct.timestamp()*1000) if ct else None)\\n            out.append(item)\\n        return {\\\"shop\\\":external,\\\"orders\\\":out,\\\"truncated\\\":len(rows)>100}\\n\\n    def cancel(self,external,header,data):\\n        if set(data)!={\\\"action\\\",\\\"shop\\\",\\\"id\\\",\\\"reason\\\"}:\\n            fail(400,\\\"Некорректная заявка\\\")\\n        shop=SHOP_MAP[external]\\n        reason=text(data[\\\"reason\\\"],250)\\n        oid=order_uuid(data[\\\"id\\\"])\\n        with self.tx() as c:\\n            (aid,_,_),_=self.authenticate(c,shop,header)\\n            c.execute(\\\"\\\"\\\"UPDATE crm.orders o SET state='cancelled',cancel_reason=%s,cancelled_at=now()\\n                FROM crm.pwa_order_owners_v1 x WHERE o.id=x.order_id AND o.shop=x.shop\\n                AND x.shop=%s AND x.account_id=%s AND o.id=%s AND o.state IN ('new','confirmed','assembling')\\n                RETURNING o.id::text,o.state\\\"\\\"\\\",(reason,shop,aid,oid))\\n            row=c.fetchone()\\n            if not row:\\n                fail(409,\\\"Заказ недоступен для отмены\\\")\\n        return {\\\"shop\\\":external,\\\"id\\\":row[0],\\\"state\\\":row[1]}\\n\\n    def dispatch(self,data,header):\\n        external=data.get(\\\"shop\\\")\\n        if external not in SHOP_MAP:\\n            fail(400,\\\"Неизвестный магазин\\\")\\n        action=data.get(\\\"action\\\")\\n        if action==\\\"pwa_call_start_v1\\\":\\n            return self.start(external,data)\\n        if action==\\\"pwa_call_status_v1\\\":\\n            return self.poll(external,data)\\n        if action==\\\"pwa_profile_v1\\\":\\n            return self.save_profile(external,header,data)\\n        if action==\\\"pwa_order_v1\\\":\\n            return self.order(external,header,data)\\n        if action==\\\"pwa_cancel_v1\\\":\\n            return self.cancel(external,header,data)\\n        if set(data)!={\\\"action\\\",\\\"shop\\\"} and not (action==\\\"pwa_delete_v1\\\" and set(data)=={\\\"action\\\",\\\"shop\\\",\\\"confirm\\\"} and data[\\\"confirm\\\"] is True):\\n            fail(400,\\\"Некорректный запрос\\\")\\n        if action==\\\"pwa_identity_v1\\\":\\n            return self.identity(external,header)\\n        if action==\\\"pwa_history_v1\\\":\\n            return self.history(external,header)\\n        if action==\\\"pwa_logout_v1\\\":\\n            return self.logout(external,header)\\n        if action==\\\"pwa_delete_v1\\\" and data.get(\\\"confirm\\\") is True:\\n            return self.logout(external,header,True)\\n        fail(403,\\\"Действие недоступно\\\")\\n\"\n_pwa_customer_migration_v1=\"-- Dedicated phone accounts. Existing Telegram identities and orders are not migrated.\\n\\nCREATE TABLE IF NOT EXISTS crm.pwa_phone_accounts_v1 (\\n id uuid PRIMARY KEY,\\n shop text NOT NULL CHECK (shop IN ('gagarin','by_minina')),\\n phone text NOT NULL CHECK (phone ~ '^7[0-9]{10}$'),\\n consent_version text NOT NULL,\\n consent_at timestamptz NOT NULL DEFAULT now(),\\n profile jsonb,\\n created_at timestamptz NOT NULL DEFAULT now(),\\n UNIQUE(shop,phone),\\n UNIQUE(shop,id)\\n);\\nCREATE TABLE IF NOT EXISTS crm.pwa_call_challenges_v1 (\\n id text PRIMARY KEY CHECK (id ~ '^[0-9a-f]{64}$'),\\n shop text NOT NULL CHECK (shop IN ('gagarin','by_minina')),\\n phone text NOT NULL CHECK (phone ~ '^7[0-9]{10}$'),\\n consent_version text NOT NULL,\\n created bigint NOT NULL,\\n expires bigint NOT NULL CHECK(expires>created),\\n state text NOT NULL CHECK(state IN ('starting','pending','failed','expired','consumed')),\\n provider_id text UNIQUE,\\n next_poll bigint NOT NULL DEFAULT 0\\n);\\nCREATE INDEX IF NOT EXISTS pwa_calls_phone_time ON crm.pwa_call_challenges_v1(phone,created);\\nCREATE INDEX IF NOT EXISTS pwa_calls_created ON crm.pwa_call_challenges_v1(created);\\nCREATE TABLE IF NOT EXISTS crm.pwa_sessions_v1 (\\n id text PRIMARY KEY CHECK (id ~ '^[0-9a-f]{64}$'),\\n shop text NOT NULL,\\n account_id uuid NOT NULL,\\n expires bigint NOT NULL,\\n FOREIGN KEY(shop,account_id) REFERENCES crm.pwa_phone_accounts_v1(shop,id) ON DELETE CASCADE\\n);\\nCREATE INDEX IF NOT EXISTS pwa_sessions_account ON crm.pwa_sessions_v1(shop,account_id);\\nCREATE TABLE IF NOT EXISTS crm.pwa_order_owners_v1 (\\n order_id uuid PRIMARY KEY REFERENCES crm.orders(id),\\n shop text NOT NULL,\\n account_id uuid NOT NULL,\\n request_hash text NOT NULL CHECK (request_hash ~ '^[0-9a-f]{64}$'),\\n FOREIGN KEY(shop,account_id) REFERENCES crm.pwa_phone_accounts_v1(shop,id) ON DELETE CASCADE\\n);\\nCREATE INDEX IF NOT EXISTS pwa_orders_account ON crm.pwa_order_owners_v1(shop,account_id);\\nREVOKE ALL ON crm.pwa_phone_accounts_v1,crm.pwa_call_challenges_v1,crm.pwa_sessions_v1,crm.pwa_order_owners_v1 FROM PUBLIC;\\nGRANT SELECT,INSERT,UPDATE,DELETE ON crm.pwa_phone_accounts_v1,crm.pwa_call_challenges_v1,crm.pwa_sessions_v1,crm.pwa_order_owners_v1 TO crm_orders;\\n\"\n\n# Public entry remains disabled until physical-device and policy acceptance.\n_PWA_RELEASE_ENABLED_V1=False\n_pwa_customer_instance_v1=None\n_pwa_storage_result_v1=\"not_checked\"\n_pwa_storage_lock_v1=__import__(\"threading\").Lock()\ndef _pwa_customer_v1():\n    global _pwa_customer_instance_v1\n    if _pwa_customer_instance_v1 is None:\n        import psycopg2\n        ns={\"__name__\":\"pwa_customer_v1\"}\n        exec(compile(_pwa_customer_provider_src_v1,\"smsru_call.py\",\"exec\"),ns)\n        exec(compile(_pwa_customer_src_v1,\"pwa_customer.py\",\"exec\"),ns)\n        _pwa_customer_instance_v1=ns[\"PwaCustomer\"](\n            lambda:psycopg2.connect(dbname=\"perfume_crm\",connect_timeout=3),\n            ns[\"SmsRu\"](),_shop_catalog_v1,quote)\n        _pwa_customer_instance_v1.error_type=ns[\"PwaError\"]\n    return _pwa_customer_instance_v1\n\ndef _pwa_provision_once_v1():\n    global _pwa_storage_result_v1\n    if _pwa_storage_result_v1!=\"not_checked\":\n        return _pwa_storage_result_v1\n    with _pwa_storage_lock_v1:\n        if _pwa_storage_result_v1==\"not_checked\":\n            try:\n                _pwa_storage_result_v1=_pwa_customer_v1().provision(_pwa_customer_migration_v1)\n            except Exception:\n                _pwa_storage_result_v1=\"initialization_failed\"\n    return _pwa_storage_result_v1\n\ndef dispatch(data,header):\n    actions=(\"pwa_call_start_v1\",\"pwa_call_status_v1\",\"pwa_identity_v1\",\"pwa_profile_v1\",\n             \"pwa_order_v1\",\"pwa_history_v1\",\"pwa_cancel_v1\",\"pwa_logout_v1\",\"pwa_delete_v1\")\n    if isinstance(data,dict) and data.get(\"action\") in actions:\n        if not _PWA_RELEASE_ENABLED_V1 or _pwa_provision_once_v1()!=\"ready\":\n            raise Bad(403,\"Вход в приложение пока недоступен\")\n        try:\n            instance=_pwa_customer_v1()\n        except Exception:\n            raise Bad(503,\"Вход в приложение временно недоступен\") from None\n        try:\n            return instance.dispatch(data,header)\n        except instance.error_type as exc:\n            raise Bad(exc.status,exc.message) from None\n    if isinstance(data,dict) and data.get(\"action\")==\"pwa_call_admin_storage_v1\":\n        try:\n            require_admin(header)\n        except AuthError:\n            raise Bad(401,\"Unauthorized\") from None\n        shop=data.get(\"shop\")\n        if shop not in (\"gagarin\",\"minina\"):\n            raise Bad(400,\"Unknown store\")\n        storage=_pwa_provision_once_v1()\n        return dict(shop=shop,ready=storage==\"ready\",status=storage)\n    result=_dispatch_before_pwa_customer_v1(data,header)\n    if isinstance(data,dict) and data.get(\"action\")==\"config\" and data.get(\"shop\") in (\"gagarin\",\"minina\") and isinstance(result,dict):\n        result=dict(result)\n        result[\"shop\"]=data[\"shop\"]\n        storage=_pwa_provision_once_v1()\n        result[\"pwaServerV1\"]=True\n        result[\"pwaStorageV1\"]=storage==\"ready\"\n        result[\"pwaStorageSetupRequiredV1\"]=storage==\"schema_owner_required\"\n        result[\"pwaCallV1\"]=False\n        result[\"pwaAccountV1\"]=False\n        result[\"pwaCheckoutV1\"]=False\n        if _PWA_RELEASE_ENABLED_V1 and storage==\"ready\":\n            result[\"pwaCallV1\"]=True\n            result[\"pwaAccountV1\"]=True\n            result[\"pwaCheckoutV1\"]=True\n            result[\"pwaPolicyVersion\"]=\"pwa-phone-v1-20261225\"\n    return result\n"
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_pwa_customer_v1(',1)+'\n'+helper,1)
    print('Independent phone account module installed; customer access disabled',file=sys.stderr)

# Public customer release for both stores.
import re as _pwa_release_re
src,n=_pwa_release_re.subn(r'^_PWA_RELEASE_ENABLED_V1=(?:True|False)$','_PWA_RELEASE_ENABLED_V1=True',src,flags=_pwa_release_re.M)
assert n==1,'PWA release state anchor missing'

# Keep a closed release forbidden, but report unavailable storage as temporary.
# Apply to fresh and previously patched orders.py without bypassing the gate.
_pwa_gate_old='''        if not _PWA_RELEASE_ENABLED_V1 or _pwa_provision_once_v1()!="ready":
            raise Bad(403,"Вход в приложение пока недоступен")'''
_pwa_gate_new='''        if not _PWA_RELEASE_ENABLED_V1:
            raise Bad(403,"Вход в приложение пока недоступен")
        if _pwa_provision_once_v1()!="ready":
            raise Bad(503,"Хранилище кабинета пока недоступно")'''
if _pwa_gate_old in src:
    assert src.count(_pwa_gate_old)==1,'Ambiguous PWA gate'
    src=src.replace(_pwa_gate_old,_pwa_gate_new,1)
assert src.count(_pwa_gate_new)==1,'PWA gate anchor missing'
# Upgrade the already deployed embedded PWA cancellation query too.
src=src.replace("o.state IN ('new','confirmed')","o.state IN ('new','confirmed','assembling')").replace("o.state IN ('new','confirmed','assembling','ready')","o.state IN ('new','confirmed','assembling')")

src=src.replace("not 0<amount<=10000000","not 0<=amount<=10000000 or (amount==0 and data.get('promo')!='BLOGER')")
# Install a separate, one-number pilot alongside the closed public release.
if 'def _pwa_pilot_dispatch_v1(' not in src:
    node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    old=ast.get_source_segment(src,node)
    pilot=r'''
def _pwa_pilot_phone_v1(value):
    import re
    if not isinstance(value,str) or not re.fullmatch(r"[+0-9 ()-]{10,22}",value.strip()):
        raise Bad(400,"Введите российский номер телефона целиком.")
    digits=re.sub(r"[^0-9]","",value)
    if not re.fullmatch(r"[78][0-9]{10}",digits):
        raise Bad(400,"Введите российский номер телефона целиком.")
    return "7"+digits[1:]

def _pwa_pilot_dispatch_v1(data,header):
    shop=data.get("shop")
    if shop not in ("gagarin","minina"):
        raise Bad(400,"Неизвестный магазин")
    action=data["action"]
    enroll=action=="pwa_call_admin_enroll_v1"
    if enroll:
        try:
            require_admin(header)
        except AuthError:
            raise Bad(401,"Войдите в админку") from None
        if set(data)!={"shop","action","phone"}:
            raise Bad(400,"Проверьте параметры запроса")
    routes={"pwa_pilot_start_v1":"pwa_call_start_v1","pwa_pilot_status_v1":"pwa_call_status_v1",
            "pwa_pilot_identity_v1":"pwa_identity_v1","pwa_pilot_profile_v1":"pwa_profile_v1",
            "pwa_pilot_logout_v1":"pwa_logout_v1","pwa_pilot_delete_v1":"pwa_delete_v1"}
    if not enroll and action not in routes:
        raise Bad(403,"Действие недоступно в закрытой проверке")
    if _pwa_provision_once_v1()!="ready":
        raise Bad(503,"Хранилище кабинета пока недоступно")
    instance=_pwa_customer_v1()
    try:
        with instance.tx() as c:
            if enroll:
                phone=_pwa_pilot_phone_v1(data["phone"])
                c.execute("INSERT INTO crm.pwa_login_pilot_v1(singleton,phone) VALUES(true,%s) ON CONFLICT(singleton) DO NOTHING",(phone,))
            c.execute("SELECT phone FROM crm.pwa_login_pilot_v1 WHERE singleton")
            row=c.fetchone()
            if enroll:
                if not row or row[0]!=phone:
                    raise Bad(409,"Для проверки уже назначен другой номер.")
                return {"shop":shop,"enrolled":True}
            if not row:
                raise Bad(403,"Владелец ещё не подключил номер в админке.")
            allowed=row[0]
            store="by_minina" if shop=="minina" else "gagarin"
            if action=="pwa_pilot_start_v1":
                permitted=_pwa_pilot_phone_v1(data.get("phone"))==allowed
            elif action=="pwa_pilot_status_v1":
                import re,hashlib
                token=data.get("challenge")
                if not isinstance(token,str) or not re.fullmatch(r"[A-Za-z0-9_-]{43}",token):
                    raise Bad(401,"Проверка недоступна")
                c.execute("SELECT 1 FROM crm.pwa_call_challenges_v1 WHERE id=%s AND shop=%s AND phone=%s",
                          (hashlib.sha256(token.encode("ascii")).hexdigest(),store,allowed))
                permitted=bool(c.fetchone())
            else:
                (_,phone,_),_=instance.authenticate(c,store,header)
                permitted=phone==allowed
            if not permitted:
                raise Bad(403,"Вход доступен только с номера закрытой проверки.")
        return instance.dispatch(dict(data,action=routes[action]),header)
    except instance.error_type as exc:
        raise Bad(exc.status,exc.message) from None

def dispatch(data,header):
    action=data.get("action") if isinstance(data,dict) else None
    if isinstance(action,str) and (action=="pwa_call_admin_enroll_v1" or action.startswith("pwa_pilot_")):
        return _pwa_pilot_dispatch_v1(data,header)
    result=_dispatch_before_pwa_pilot_v1(data,header)
    if action=="config" and isinstance(result,dict) and result.get("pwaStorageV1") is True:
        try:
            with _pwa_customer_v1().tx() as c:
                c.execute("SELECT to_regclass('crm.pwa_login_pilot_v1') IS NOT NULL")
                result["pwaLoginPilotV1"]=bool(c.fetchone()[0])
        except Exception:
            result["pwaLoginPilotV1"]=False
        if result["pwaLoginPilotV1"]:
            result["pwaPilotPolicyVersion"]="pwa-phone-v1-20261225"
    return result
'''
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_pwa_pilot_v1(',1)+'\n'+pilot,1)


# Extend the existing closed pilot to real, account-owned orders without enabling
# public PWA endpoints. Apply to both clean deployments and already patched VPS.
if '"pwa_pilot_order_v1":"pwa_order_v1"' not in src:
    old='"pwa_pilot_logout_v1":"pwa_logout_v1","pwa_pilot_delete_v1":"pwa_delete_v1"}'
    new='"pwa_pilot_logout_v1":"pwa_logout_v1","pwa_pilot_delete_v1":"pwa_delete_v1",\n            "pwa_pilot_order_v1":"pwa_order_v1","pwa_pilot_history_v1":"pwa_history_v1",\n            "pwa_pilot_cancel_v1":"pwa_cancel_v1"}'
    assert src.count(old)==1,'Unknown pilot route table'
    src=src.replace(old,new,1)
if 'result["pwaPilotCheckoutV2"]=True' not in src:
    old='result["pwaPilotPolicyVersion"]="pwa-phone-v1-20261225"'
    assert src.count(old)==1,'Missing pilot config'
    src=src.replace(old,old+'\n            result["pwaPilotCheckoutV2"]=True',1)

# Existing server calculates the authoritative amount with quote(); allow the
# established BLOGER zero-total promo, but never arbitrary zero-total orders.
_pwa_module=next(n for n in ast.parse(src).body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=="_pwa_customer_src_v1" for t in n.targets))
_pwa_code=ast.literal_eval(_pwa_module.value)
# The preceding BLOGER upgrade already normalizes this check in the
# embedded source on fresh and repeat deployments.
assert "not 0<=amount<=10000000 or (amount==0 and data.get('promo')!='BLOGER')" in _pwa_code
# Expose an opaque account identifier (not a phone-derived key) for scoped
# device preferences; never use the identifier itself as authentication.
_pwa_identity_old='return {"shop":external,"verifiedPhone":"+"+phone,"profile":profile}'
_pwa_identity_new='return {"shop":external,"verifiedPhone":"+"+phone,"profile":profile,"accountId":aid}'
if _pwa_identity_old in _pwa_code:
    assert _pwa_code.count(_pwa_identity_old)==2
    _pwa_code=_pwa_code.replace(_pwa_identity_old,_pwa_identity_new)
assert _pwa_code.count(_pwa_identity_new)==2
# A completed/failed challenge must not block signing in to the other store.
# Keep the per-phone and global hourly rate limits unchanged.
_pwa_active_old="SELECT count(*) FROM crm.pwa_call_challenges_v1 WHERE phone=%s AND expires>%s"
_pwa_active_new=_pwa_active_old+" AND state IN ('starting','pending')"
if _pwa_active_new not in _pwa_code:
    assert _pwa_code.count(_pwa_active_old)==1
    _pwa_code=_pwa_code.replace(_pwa_active_old,_pwa_active_new,1)
if 'result["pwaActiveChallengeV2"]=True' not in src:
    old='result["pwaPilotAccountIdV1"]=True'
    # This marker is inserted immediately below on first deployment.
    if old in src:
        src=src.replace(old,old+'\n            result["pwaActiveChallengeV2"]=True',1)

if 'result["pwaPilotAccountIdV1"]=True' not in src:
    old='result["pwaPilotCheckoutV2"]=True'
    assert src.count(old)==1
    src=src.replace(old,old+'\n            result["pwaPilotAccountIdV1"]=True',1)
if 'result["pwaActiveChallengeV2"]=True' not in src:
    old='result["pwaPilotAccountIdV1"]=True'
    assert src.count(old)==1
    src=src.replace(old,old+'\n            result["pwaActiveChallengeV2"]=True',1)
# Allow agreed pickup for both online shops, without changing order ownership.
_pickup_old='if method not in ("pickup","ozon") or (external=="minina" and method!="ozon"):'
_pickup_new='if method not in ("pickup","ozon"):'
if _pickup_old in _pwa_code:
    assert _pwa_code.count(_pickup_old)==1
    _pwa_code=_pwa_code.replace(_pickup_old,_pickup_new,1)
assert _pickup_new in _pwa_code
if 'result["pwaPickupV1"]=True' not in src:
    old='result["pwaActiveChallengeV2"]=True'
    assert src.count(old)==1
    src=src.replace(old,old+'\n            result["pwaPickupV1"]=True',1)
_pwa_assignment=ast.get_source_segment(src,_pwa_module)
src=src.replace(_pwa_assignment,'_pwa_customer_src_v1='+repr(_pwa_code),1)
compile(_pwa_code,'pwa_customer.py','exec')

compile(src,'orders.py','exec')
from decimal import Decimal
class Bad(Exception):
    pass
ns=dict(Decimal=Decimal,Bad=Bad,PROMOS={'gagarin':('TEST',)},sale_flag=lambda p: p.get('sale',False))
tree=ast.parse(src)
funcs=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in ('_quote_before_samples_v1','_quote_before_gift_v1','_quote_before_gift_v2','_quote_before_gift_v3','_quote_before_bloger_v1','quote')]
# Existing price regression tests must exercise the unchanged pre-FIRST20 engine.
if any(isinstance(n,ast.FunctionDef) and n.name=='_quote_before_first20_v1' for n in tree.body):
    funcs=[n for n in funcs if n.name!='quote']
    legacy=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='_quote_before_first20_v1')
    legacy.name='quote'
    funcs.append(legacy)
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
assert test([('b',10),('a',3)],1450)[0]==1450
assert test([('b',10),('b',3)],1300)[0]==1300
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
for shop in ('gagarin','by_minina'):
    d=dict(items=[dict(id='a',qty=10)],method='pickup',set=False,amount=0,promo='BLOGER')
    assert ns['quote'](d,catalog,shop)[0]==0
print('BLOGER quote tests passed',file=sys.stderr)
print('Gift 3 ml quote tests passed',file=sys.stderr)
print('Independent shop SALE tests passed',file=sys.stderr)
print('Gift 5 ml quote tests passed',file=sys.stderr)
print('Gift quote tests passed',file=sys.stderr)

# FIRST20 secure Telegram checkout: no access from phone-only PWA or other shops.
if 'def _quote_before_first20_v1(' not in src:
    node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name=='quote')
    old=ast.get_source_segment(src,node)
    pricing=r'''
from contextvars import ContextVar as _First20Context
_first20_context_v1=_First20Context("minina_first20_v1",default=False)

def _first20_price_v1(data,catalog,shop,check_amount=True):
    from decimal import Decimal
    if shop not in ("minina","by_minina"):
        raise Bad(400,"FIRST20 действует только в MININA")
    if any(data.get(k) is True for k in ("sampleGiftV1","sampleGiftV2")):
        raise Bad(400,"Обновите приложение")
    normal=dict(data)
    normal.pop("promo",None)
    gift=normal.pop("sampleGiftV3",False) is True
    items=normal.get("items")
    if not isinstance(items,list) or not items:
        raise Bad(400,"Invalid items")
    if gift:
        if len(items)<2:raise Bad(400,"Invalid gift")
        gift_item=items[-1]
        if not isinstance(gift_item,dict) or set(gift_item)!={"id","qty"} or type(gift_item.get("qty")) is not int or gift_item["qty"]!=3 or type(gift_item.get("id")) not in (str,int):
            raise Bad(400,"Invalid gift")
        gp=catalog.get(str(gift_item["id"]))
        if gp is None or (gp.get("category") or "").strip().casefold()=="подарочная упаковка":
            raise Bad(400,"Invalid gift")
        normal["items"]=items=items[:-1]
    base,detail=_quote_before_first20_v1(normal,catalog,shop,False)
    if base<Decimal(1500):
        raise Bad(400,"FIRST20 действует при заказе от 1 500 ₽")
    def packaging(p):
        return (p.get("category") or "").strip().casefold()=="подарочная упаковка"
    if normal.get("set") is True:
        if any(sale_flag(catalog[str(i["id"])]) for i in items):
            raise Bad(400,"FIRST20 не суммируется со скидкой SALE в наборе")
        total=base*Decimal("0.8")
        main=total
    else:
        volume=sum(i["qty"] for i in items if not packaging(catalog[str(i["id"])]))
        def rate(p):
            raw=Decimal(str(p["price_per_ml"]))
            if packaging(p):return raw,raw
            if sale_flag(p) or (volume>=100 and raw==150):return Decimal(100),Decimal(100)
            return raw,(raw*Decimal("0.8")).quantize(Decimal("0.01"))
        saving=Decimal(0)
        main=Decimal(0)
        samples=False
        for i in items:
            p=catalog[str(i["id"])]
            regular,discounted=rate(p)
            saving+=(regular-discounted)*i["qty"]
            if not packaging(p):
                if i["qty"]==3:samples=True
                else:main+=discounted*i["qty"]
        total=base-saving
        if samples and not any(type(i.get("qty")) is int and i["qty"]>=10 and str(catalog.get(str(i.get("id")),{}).get("category") or "").strip().casefold()!="подарочная упаковка" for i in data.get("items",[]) if isinstance(i,dict)):
            raise Bad(400,"Пробники доступны вместе с ароматом от 10 мл")
    if total>=base or total<=0:
        raise Bad(400,"В корзине нет товаров, на которые действует FIRST20")
    if gift:
        if main<4500:
            if check_amount:raise Bad(400,"Комплимент доступен от 4 500 ₽ после скидки")
        else:detail+=f", {gp['name']}: 3 ml (комплимент, подарок, 0 ₽)"
    if check_amount:
        amount=data.get("amount")
        if type(amount) not in (int,float) or not Decimal(str(amount)).is_finite() or Decimal(str(amount))!=total:
            raise Bad(409,"Catalog price mismatch")
    return total,detail+f"; FIRST20: скидка {base-total} ₽, к оплате {total} ₽"

def quote(data,catalog,shop,check_amount=True):
    if data.get("promo")!="FIRST20":
        return _quote_before_first20_v1(data,catalog,shop,check_amount)
    if not _first20_context_v1.get():
        raise Bad(403,"FIRST20 доступен только подтверждённым участникам в Telegram")
    return _first20_price_v1(data,catalog,shop,check_amount)
'''
    src=src.replace(old,old.replace('def quote(','def _quote_before_first20_v1(',1)+'\n'+pricing,1)
if 'def _dispatch_before_first20_v1(' not in src:
    node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    old=ast.get_source_segment(src,node)
    helper=r'''
def _first20_db_v1():
    import psycopg2
    return psycopg2.connect(dbname="perfume_crm",connect_timeout=3)

def _first20_promo_allowed_v1():
    # Keep the ordinary promo validation in place. Extend only the MININA entries.
    mapping=globals().get("PROMOS")
    if not isinstance(mapping,dict):return False
    keys=[key for key in ("minina","by_minina") if key in mapping]
    if not keys or any(not isinstance(mapping[k],(tuple,list,set,frozenset)) for k in keys):return False
    for key in keys:
        v=mapping[key]
        if "FIRST20" not in v:
            mapping[key]=type(v)(list(v)+["FIRST20"])
    return True

def _first20_ready_v1():
    from contextlib import closing
    try:
        if not _first20_promo_allowed_v1():return False
        with closing(_first20_db_v1()) as db,db,db.cursor() as c:
            c.execute("SELECT telegram_id,order_id,request_hash,completed_at FROM crm.first20_claims_v1 LIMIT 0")
            c.execute("SELECT has_table_privilege(current_user,'crm.first20_claims_v1','SELECT,INSERT,UPDATE,DELETE')")
            return bool(c.fetchone()[0])
    except Exception:return False

def _first20_identity_v1(init):
    import json
    from urllib import request,error
    if not isinstance(init,str) or not 1<=len(init)<=16000:
        raise Bad(401,"Откройте магазин через Telegram")
    class NoRedirect(request.HTTPRedirectHandler):
        def redirect_request(self,*args,**kw):raise RuntimeError("Unexpected redirect")
    req=request.Request("https://lsfvqgbcgykyyrdbgdtn.supabase.co/functions/v1/minina-first20",
        data=json.dumps({"action":"check","shop":"minina","init":init}).encode(),
        headers={"Content-Type":"application/json","Accept":"application/json"})
    try:
        with request.build_opener(NoRedirect()).open(req,timeout=12) as res:
            raw=res.read(8193)
            if len(raw)>8192:raise ValueError("Too long")
            out=json.loads(raw)
    except error.HTTPError as exc:
        if exc.code in (401,403):raise Bad(exc.code,"FIRST20 доступен первым 100 новым подписчикам, получившим промокод в боте") from None
        raise Bad(503,"Проверка подписки временно недоступна") from None
    except Exception:raise Bad(503,"Проверка подписки временно недоступна") from None
    user=out.get("telegramId")
    if out.get("eligible") is not True or type(user) is not int or not 0<user<2**53:
        raise Bad(403,"FIRST20 недоступен для этого аккаунта")
    return user

def _first20_history_v1(init,header,order_id=None):
    out=_dispatch_before_first20_v1({"action":"history","shop":"minina","init":init},header)
    if not isinstance(out,dict) or out.get("active") is not True or not isinstance(out.get("orders"),list):
        raise Bad(403,"Подключите личный кабинет MININA, чтобы использовать FIRST20")
    if any(not isinstance(o,dict) or str(o.get("id"))!=order_id for o in out["orders"]):
        raise Bad(403,"FIRST20 действует только на первый заказ в MININA")

def _first20_quote_v1(data,header):
    from contextlib import closing
    allowed={"shop","action","init","promo","items","set","method","box","bottle","sampleGiftV3"}
    if set(data)-allowed:raise Bad(400,"Invalid quote")
    user=_first20_identity_v1(data.get("init"))
    with closing(_first20_db_v1()) as db,db,db.cursor() as c:
        c.execute("SELECT 1 FROM crm.first20_claims_v1 WHERE telegram_id=%s",(user,))
        if c.fetchone():raise Bad(403,"FIRST20 уже использован или заказ оформляется")
    _first20_history_v1(data["init"],header)
    total,_=_first20_price_v1(data,_shop_catalog_v1("minina"),"minina",False)
    return dict(promo="FIRST20",amount=float(total))

def _first20_order_v1(data,header):
    from contextlib import closing
    import hashlib,json,uuid
    try:oid=str(uuid.UUID(data.get("id","")))
    except (ValueError,TypeError,AttributeError):raise Bad(400,"Invalid order id") from None
    if oid!=data.get("id"):raise Bad(400,"Invalid order id")
    user=_first20_identity_v1(data.get("init"))
    total,_=_first20_price_v1(data,_shop_catalog_v1("minina"),"minina",True)
    clean={k:v for k,v in data.items() if k!="init"}
    try:fingerprint=hashlib.sha256(json.dumps(clean,sort_keys=True,ensure_ascii=False,allow_nan=False,separators=(",",":")).encode()).hexdigest()
    except (ValueError,TypeError):raise Bad(400,"Invalid order") from None
    with closing(_first20_db_v1()) as db:
        with db.cursor() as c:
            c.execute("SELECT pg_try_advisory_lock(hashtextextended(%s,0))",("minina-first20:"+str(user),))
            if not c.fetchone()[0]:raise Bad(409,"Заказ уже оформляется. Повторите попытку")
            c.execute("SELECT order_id::text,request_hash FROM crm.first20_claims_v1 WHERE telegram_id=%s",(user,))
            row=c.fetchone()
            if row and tuple(row)!=(oid,fingerprint):
                raise Bad(403,"FIRST20 уже использован или предыдущий заказ ожидает подтверждения")
            _first20_history_v1(data["init"],header,oid if row else None)
            if not row:
                c.execute("INSERT INTO crm.first20_claims_v1(telegram_id,order_id,request_hash) VALUES(%s,%s,%s)",(user,oid,fingerprint))
            db.commit()
            # Reservation is durable before invoking the existing order transaction.
            # Retrying the identical request is safe; a second UUID is not.
            token=_first20_context_v1.set(True)
            try:
                result=_dispatch_before_first20_v1(data,header)
            except Bad as exc:
                # A definitive client error with no persisted order may be retried.
                # Uncertain server errors retain the reservation and original UUID.
                db.rollback()
                if not row and 400<=getattr(exc,"status",0)<500:
                    c.execute("DELETE FROM crm.first20_claims_v1 WHERE telegram_id=%s AND order_id=%s AND NOT EXISTS (SELECT 1 FROM crm.orders WHERE id=%s)",(user,oid,oid))
                    db.commit()
                raise
            finally:_first20_context_v1.reset(token)
            if not isinstance(result,dict) or str(result.get("id"))!=oid:
                raise Bad(503,"Подтверждение заказа не получено; повторите ту же заявку")
            c.execute("SELECT amount,payload->>'promo' FROM crm.orders WHERE id=%s AND shop='by_minina'",(oid,))
            saved=c.fetchone()
            if not saved or saved[0]!=total or saved[1]!="FIRST20":
                raise Bad(503,"Не удалось подтвердить применение FIRST20 в CRM")
            c.execute("UPDATE crm.first20_claims_v1 SET completed_at=coalesce(completed_at,now()) WHERE telegram_id=%s AND order_id=%s",(user,oid))
            db.commit()
            return result

def dispatch(data,header):
    action=data.get("action") if isinstance(data,dict) else None
    if isinstance(data,dict) and data.get("promo")=="FIRST20":
        if data.get("shop")!="minina" or action not in ("promo_quote","order"):
            raise Bad(403,"FIRST20 доступен только в магазине MININA через Telegram")
        if not _first20_ready_v1():raise Bad(503,"Акция FIRST20 пока не открыта")
        if action=="promo_quote":return _first20_quote_v1(data,header)
        return _first20_order_v1(data,header)
    if action=="first20_stats_v1":
        if data.get("shop")!="minina":raise Bad(403,"Unknown shop")
        try:require_admin(header)
        except AuthError:raise Bad(401,"Unauthorized") from None
        from contextlib import closing
        with closing(_first20_db_v1()) as db,db,db.cursor() as c:
            c.execute("SELECT count(*),count(completed_at) FROM crm.first20_claims_v1")
            reserved,completed=c.fetchone()
        return dict(shop="minina",reserved=reserved,completed=completed)
    result=_dispatch_before_first20_v1(data,header)
    if action=="config" and isinstance(result,dict) and data.get("shop")=="minina":
        result=dict(result,first20CheckoutV1=_first20_ready_v1())
    return result
'''
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_first20_v1(',1)+'\n'+helper,1)

# Execute discount tests using the real pre-FIRST20 price engine and sale flags.
_first20_test_node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name=='_first20_price_v1')
ns['_quote_before_first20_v1']=ns['quote']
exec(compile(ast.Module(body=[_first20_test_node],type_ignores=[]),'first20-price-tests','exec'),ns)
_f20=ns['_first20_price_v1']
def _f20_data(items,amount,**kw):
    d=dict(items=[dict(id=k,qty=q) for k,q in items],method='pickup',set=False,amount=amount,promo='FIRST20')
    d.update(kw)
    return d
assert _f20(_f20_data([('a',10)],1200),catalog,'by_minina')[0]==1200
assert _f20(_f20_data([('a',20)],2400),catalog,'by_minina')[0]==2400
catalog['b']['_shop_sale']=True
assert _f20(_f20_data([('a',10),('b',10)],2200),catalog,'minina')[0]==2200
catalog['b']['_shop_sale']=False
assert _f20(_f20_data([('a',10),('a',10),('b',10)],3920,set=True,box='Красный',bottle='Белый'),catalog,'by_minina')[0]==3920
assert _f20(_f20_data([('a',40),('b',3)],4800,sampleGiftV3=True),catalog,'minina')[0]==4800
for d,shop in [(_f20_data([('b',10)],800),'minina'),(_f20_data([('a',10)],1199),'minina'),(_f20_data([('a',10)],1200),'gagarin'),(_f20_data([('a',30),('b',3)],3600,sampleGiftV3=True),'minina'),(_f20_data([('a',100)],8000),'minina')]:
    try:_f20(d,catalog,shop)
    except Bad:pass
    else:raise AssertionError('FIRST20 price or shop validation bypass')
compile(src,'orders.py','exec')
print('FIRST20 pricing tests passed',file=sys.stderr)


# FIRST20 iOS shared checkout v2. Both clients use the same durable Telegram-ID reservation.
if 'def _dispatch_before_first20_ios_v2(' not in src:
    node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    old=ast.get_source_segment(src,node)
    helper=r'''
def _first20_ios_ready_v2():
    from contextlib import closing
    try:
        if not _first20_ready_v1():return False
        with closing(_first20_db_v1()) as db,db,db.cursor() as c:
            c.execute("SELECT account_id,proof,telegram_id,created_at,linked_at FROM crm.first20_ios_links_v1 LIMIT 0")
            c.execute("SELECT has_table_privilege(current_user,'crm.first20_ios_links_v1','SELECT,INSERT,UPDATE')")
            return bool(c.fetchone()[0])
    except Exception:return False

def _first20_ios_auth_v2(header,action=None):
    route="pwa_identity_v1" if action=="pwa_order_v1" or (action is None and _PWA_RELEASE_ENABLED_V1) else "pwa_pilot_identity_v1"
    result=_dispatch_before_first20_v1(dict(action=route,shop="minina"),header)
    import re,uuid
    if not isinstance(result,dict) or not result.get("profile") or not re.fullmatch(r"\+7[0-9]{10}",str(result.get("verifiedPhone",""))):
        raise Bad(403,"Войдите в личный кабинет MININA и заполните профиль")
    try:aid=str(uuid.UUID(str(result["accountId"])))
    except (ValueError,TypeError,KeyError):raise Bad(503,"Аккаунт временно недоступен") from None
    return aid,result["verifiedPhone"][1:]

def _first20_ios_edge_v2(proof):
    import json
    from urllib import request,error
    class NoRedirect(request.HTTPRedirectHandler):
        def redirect_request(self,*args,**kw):raise RuntimeError("Unexpected redirect")
    req=request.Request("https://lsfvqgbcgykyyrdbgdtn.supabase.co/functions/v1/minina-first20",
        data=json.dumps({"action":"ios_check","shop":"minina","proof":proof}).encode(),
        headers={"Content-Type":"application/json","Accept":"application/json"})
    try:
        with request.build_opener(NoRedirect()).open(req,timeout=12) as res:
            raw=res.read(8193)
            if len(raw)>8192:raise ValueError("Too long")
            out=json.loads(raw)
    except error.HTTPError as exc:
        if exc.code in (400,401,403):raise Bad(403,"FIRST20 недоступен: проверьте подписку и участие в первой сотне") from None
        raise Bad(503,"Проверка подписки временно недоступна") from None
    except Exception:raise Bad(503,"Проверка подписки временно недоступна") from None
    if not isinstance(out,dict):raise Bad(503,"Проверка подписки временно недоступна")
    return out

def _first20_ios_link_v2(aid,allow_create):
    from contextlib import closing
    from datetime import datetime,timezone,timedelta
    import base64,hashlib,secrets
    now=datetime.now(timezone.utc)
    with closing(_first20_db_v1()) as db,db,db.cursor() as c:
        c.execute("SELECT proof,telegram_id,created_at FROM crm.first20_ios_links_v1 WHERE account_id=%s FOR UPDATE",(aid,))
        row=c.fetchone()
        if row is None or (row[1] is None and now-row[2]>timedelta(minutes=15)):
            if not allow_create:raise Bad(403,"Подтвердите подписку через бот MININA")
            proof=secrets.token_urlsafe(32)
            c.execute("INSERT INTO crm.first20_ios_links_v1(account_id,proof,created_at) VALUES(%s,%s,%s) ON CONFLICT(account_id) DO UPDATE SET proof=excluded.proof,created_at=excluded.created_at WHERE crm.first20_ios_links_v1.telegram_id IS NULL",(aid,proof,now))
            c.execute("SELECT proof,telegram_id,created_at FROM crm.first20_ios_links_v1 WHERE account_id=%s FOR UPDATE",(aid,))
            row=c.fetchone()
        proof,previous,created=row
    result=_first20_ios_edge_v2(proof)
    if result.get("eligible") is not True:
        if previous is not None:raise Bad(403,"FIRST20 недоступен для этого аккаунта")
        if not allow_create:raise Bad(403,"Подтвердите подписку через бот MININA")
        challenge=base64.urlsafe_b64encode(hashlib.sha256(proof.encode("ascii")).digest()).decode("ascii").rstrip("=")
        return dict(linked=False,url="https://t.me/by_Minina_bot?start=f20_"+challenge)
    uid=result.get("telegramId")
    if type(uid) is not int or not 0<uid<2**53:raise Bad(503,"Проверка подписки временно недоступна")
    if previous is not None and previous!=uid:raise Bad(403,"Другой Telegram-аккаунт уже связан")
    if previous is None:
        try:approved=datetime.fromisoformat(str(result["linkedAt"]).replace("Z","+00:00"))
        except (ValueError,TypeError,KeyError):raise Bad(503,"Проверка подписки временно недоступна") from None
        if approved<created-timedelta(seconds=5) or approved>created+timedelta(minutes=15) or now-created>timedelta(minutes=15):
            raise Bad(403,"Ссылка устарела. Откройте подтверждение заново")
        try:
            with closing(_first20_db_v1()) as db,db,db.cursor() as c:
                c.execute("UPDATE crm.first20_ios_links_v1 SET telegram_id=%s,linked_at=now() WHERE account_id=%s AND proof=%s AND (telegram_id IS NULL OR telegram_id=%s) RETURNING telegram_id",(uid,aid,proof,uid))
                if not c.fetchone():raise Bad(409,"Повторите подтверждение")
        except Exception as exc:
            if isinstance(exc,Bad):raise
            if getattr(exc,"pgcode",None)=="23505":raise Bad(403,"Этот Telegram-аккаунт уже связан с другим кабинетом MININA") from None
            raise Bad(503,"Привязка временно недоступна") from None
    return dict(linked=True,telegramId=uid,slot=result.get("slot"))

def _first20_prior_order_v2(c,user,phone=None,aid=None,ignore=None):
    import re
    digits=re.sub(r"[^0-9]","",phone) if isinstance(phone,str) else ""
    if len(digits)==11 and digits.startswith("8"):digits="7"+digits[1:]
    if not re.fullmatch(r"7[0-9]{10}",digits):digits=None
    c.execute("""SELECT 1 FROM crm.orders o
        LEFT JOIN crm.pwa_order_owners_v1 x ON x.order_id=o.id
        WHERE o.shop='by_minina' AND o.at>=to_timestamp(1798103774.291)
        AND (%s::uuid IS NULL OR o.id<>%s::uuid)
        AND (o.person=%s OR (%s::text IS NOT NULL AND regexp_replace(coalesce(o.contact_phone,''),'[^0-9]','','g') IN (%s,%s)) OR (%s::uuid IS NOT NULL AND x.account_id=%s::uuid))
        LIMIT 1""",(ignore,ignore,user,digits,digits,("8"+digits[1:]) if digits else None,aid,aid))
    if c.fetchone():raise Bad(403,"FIRST20 действует только на первый заказ в MININA")

def _first20_shared_order_v2(data,header,user,phone=None,aid=None):
    from contextlib import closing
    import hashlib,json,uuid
    try:oid=str(uuid.UUID(data.get("id","")))
    except (ValueError,TypeError,AttributeError):raise Bad(400,"Invalid order id") from None
    if oid!=data.get("id"):raise Bad(400,"Invalid order id")
    total,_=_first20_price_v1(data,_shop_catalog_v1("minina"),"minina",True)
    clean={k:v for k,v in data.items() if k!="init"}
    try:fingerprint=hashlib.sha256(json.dumps([clean,aid],sort_keys=True,ensure_ascii=False,allow_nan=False,separators=(",",":")).encode()).hexdigest()
    except (ValueError,TypeError):raise Bad(400,"Invalid order") from None
    with closing(_first20_db_v1()) as db:
        with db.cursor() as c:
            c.execute("SELECT pg_try_advisory_lock(hashtextextended(%s,0))",("minina-first20:"+str(user),))
            if not c.fetchone()[0]:raise Bad(409,"Заказ уже оформляется. Повторите попытку")
            c.execute("SELECT order_id::text,request_hash FROM crm.first20_claims_v1 WHERE telegram_id=%s",(user,))
            row=c.fetchone()
            if row and tuple(row)!=(oid,fingerprint):raise Bad(403,"FIRST20 уже использован или предыдущий заказ ожидает подтверждения")
            if aid is None:_first20_history_v1(data["init"],header,oid if row else None)
            _first20_prior_order_v2(c,user,phone,aid,oid if row else None)
            if not row:
                c.execute("INSERT INTO crm.first20_claims_v1(telegram_id,order_id,request_hash) VALUES(%s,%s,%s)",(user,oid,fingerprint))
            db.commit()
            token=_first20_context_v1.set(True)
            try:
                result=_dispatch_before_first20_v1(data,header)
            except Bad as exc:
                db.rollback()
                if not row and 400<=getattr(exc,"status",0)<500:
                    c.execute("DELETE FROM crm.first20_claims_v1 WHERE telegram_id=%s AND order_id=%s AND NOT EXISTS (SELECT 1 FROM crm.orders WHERE id=%s)",(user,oid,oid))
                    db.commit()
                raise
            finally:_first20_context_v1.reset(token)
            if not isinstance(result,dict) or str(result.get("id"))!=oid:raise Bad(503,"Подтверждение заказа не получено; повторите ту же заявку")
            c.execute("SELECT amount,payload->>'promo' FROM crm.orders WHERE id=%s AND shop='by_minina'",(oid,))
            saved=c.fetchone()
            if not saved or saved[0]!=total or saved[1]!="FIRST20":raise Bad(503,"Не удалось подтвердить применение FIRST20 в CRM")
            c.execute("UPDATE crm.first20_claims_v1 SET completed_at=coalesce(completed_at,now()) WHERE telegram_id=%s AND order_id=%s",(user,oid))
            db.commit()
            return result

def dispatch(data,header):
    action=data.get("action") if isinstance(data,dict) else None
    promo=data.get("promo") if isinstance(data,dict) else None
    ios_action=action in ("first20_ios_link_v1","first20_ios_quote_v1") or (promo=="FIRST20" and action in ("pwa_order_v1","pwa_pilot_order_v1"))
    if ios_action:
        if data.get("shop")!="minina":raise Bad(403,"FIRST20 доступен только в MININA")
        if not _first20_ios_ready_v2():raise Bad(503,"FIRST20 пока недоступен в приложении")
        aid,phone=_first20_ios_auth_v2(header,action if action in ("pwa_order_v1","pwa_pilot_order_v1") else None)
        if action=="first20_ios_link_v1":
            if set(data)!={"shop","action"}:raise Bad(400,"Invalid link request")
            result=_first20_ios_link_v2(aid,True)
            if not result["linked"]:return dict(shop="minina",linked=False,url=result["url"])
            with _pwa_customer_v1().tx() as c:
                c.execute("SELECT 1 FROM crm.first20_claims_v1 WHERE telegram_id=%s",(result["telegramId"],))
                if c.fetchone():raise Bad(403,"FIRST20 уже использован")
                _first20_prior_order_v2(c,result["telegramId"],phone,aid)
            return dict(shop="minina",linked=True)
        user=_first20_ios_link_v2(aid,False)["telegramId"]
        if action=="first20_ios_quote_v1":
            if promo!="FIRST20" or set(data)-{"shop","action","promo","items","set","method","box","bottle","sampleGiftV3"}:raise Bad(400,"Invalid quote")
            with _pwa_customer_v1().tx() as c:
                c.execute("SELECT 1 FROM crm.first20_claims_v1 WHERE telegram_id=%s",(user,))
                if c.fetchone():raise Bad(403,"FIRST20 уже использован")
                _first20_prior_order_v2(c,user,phone,aid)
            amount,_=_first20_price_v1(data,_shop_catalog_v1("minina"),"minina",False)
            return dict(shop="minina",promo="FIRST20",amount=float(amount))
        return _first20_shared_order_v2(data,header,user,phone,aid)
    if promo=="FIRST20" and action=="order" and data.get("shop")=="minina":
        if not _first20_ready_v1():raise Bad(503,"Акция FIRST20 пока не открыта")
        user=_first20_identity_v1(data.get("init"))
        return _first20_shared_order_v2(data,header,user,data.get("phone"))
    result=_dispatch_before_first20_ios_v2(data,header)
    if action=="config" and isinstance(result,dict) and data.get("shop")=="minina":
        result=dict(result,first20IosV1=_first20_ios_ready_v2())
    return result
'''
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_first20_ios_v2(',1)+'\n'+helper,1)
compile(src,'orders.py','exec')
print('FIRST20 shared iOS/Telegram gate compiled',file=sys.stderr)


# Replace only the reviewed profile method; preserve the other installed upgrades.
_profile_module=next(n for n in ast.parse(src).body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='_pwa_customer_src_v1' for t in n.targets))
_profile_code=ast.literal_eval(_profile_module.value)
_profile_method=next(n for n in ast.walk(ast.parse(_profile_code)) if isinstance(n,ast.FunctionDef) and n.name=='save_profile')
_profile_code=_profile_code.replace(ast.get_source_segment(_profile_code,_profile_method),'def save_profile(self,external,header,data):\n        if set(data)-{"action","shop","profile","expectedProfile"} or not {"action","shop","profile"}<=set(data):\n            fail(400,"Некорректные данные")\n        profile=profile_fields(data["profile"])\n        shop=SHOP_MAP[external]\n        with self.tx() as c:\n            (aid,phone,_),_=self.authenticate(c,shop,header)\n            if "expectedProfile" in data:\n                expected=data["expectedProfile"]\n                if expected is not None:expected=profile_fields(expected)\n                c.execute("UPDATE crm.pwa_phone_accounts_v1 SET profile=%s WHERE shop=%s AND id=%s AND profile IS NOT DISTINCT FROM %s::jsonb",(Json(profile),shop,aid,Json(expected) if expected is not None else None))\n                if c.rowcount!=1:fail(409,"Профиль изменён на другом устройстве. Откройте личные данные заново.")\n            else:\n                c.execute("UPDATE crm.pwa_phone_accounts_v1 SET profile=%s WHERE shop=%s AND id=%s",(Json(profile),shop,aid))\n        return {"shop":external,"verifiedPhone":"+"+phone,"profile":profile,"accountId":aid}',1).replace('FOR SHARE OF s,a','FOR SHARE OF s')
src=src.replace(ast.get_source_segment(src,_profile_module),'_pwa_customer_src_v1='+repr(_profile_code),1)

# Explicit account-linking and revisioned customer state; gated on migration readiness.
if 'def _dispatch_before_customer_sync_v1(' not in src:
    node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    old=ast.get_source_segment(src,node)
    customer_sync_source='"""Opt-in cross-channel customer account linking and scoped state.\nThe Telegram identity route MUST authenticate signed initData before returning active.\nPhone ownership is verified by the existing PWA bearer session, not a supplied number.\n"""\nimport hashlib\nimport json\nimport re\nimport secrets\nimport time\nimport uuid\nfrom datetime import date\nfrom urllib.parse import parse_qsl\nfrom psycopg2.extras import Json\n\nSHOPS={"gagarin":"gagarin","minina":"by_minina"}\nRESOURCES=("favorites","cart","points")\nID=re.compile(r"[A-Za-z0-9_-]{1,80}")\nTOKEN=re.compile(r"[A-Za-z0-9_-]{43}")\nRESET=1798103774.291\n\nclass SyncError(Exception):\n    def __init__(self,status,message):\n        super().__init__(message)\n        self.status=status\n        self.message=message\n\ndef deny(status,message):\n    raise SyncError(status,message)\n\ndef phone(v):\n    if not isinstance(v,str):return None\n    d=re.sub(r"[^0-9]","",v)\n    if len(d)==11 and d[0] in "78":return "7"+d[1:]\n    return None\n\ndef digest(v):\n    return hashlib.sha256(v.encode("ascii")).hexdigest()\n\ndef verified_telegram(legacy,external,init,header):\n    if not isinstance(init,str) or not 1<=len(init)<=16000:\n        deny(401,"Откройте магазин через Telegram")\n    # Reject ambiguous form fields before passing the exact signed payload to legacy.\n    try:\n        pairs=parse_qsl(init,strict_parsing=True,max_num_fields=40)\n        values=dict(pairs)\n        if len(pairs)!=len(values):raise ValueError()\n        user=json.loads(values["user"])\n        uid=user["id"]\n        auth=int(values["auth_date"])\n        if type(uid) is not int or not 0<uid<2**53 or not -60<=time.time()-auth<=86400:raise ValueError()\n        if not re.fullmatch(r"[a-fA-F0-9]{64}",values["hash"]):raise ValueError()\n    except (ValueError,TypeError,KeyError,AttributeError):\n        deny(401,"Откройте магазин заново через Telegram")\n    status=legacy(dict(action="identity",shop=external,init=init),header)\n    if not isinstance(status,dict) or status.get("ok") is not True or status.get("active") is not True or not isinstance(status.get("profile"),dict):\n        deny(403,"Сначала подключите личный кабинет Telegram")\n    # The legacy route owns HMAC validation with the store-specific bot secret.\n    # Never use this parsed identifier before the legacy call succeeds.\n    return uid,status\n\ndef clean_profile(p):\n    if not isinstance(p,dict):deny(400,"Проверьте профиль")\n    result={}\n    for key in ("firstName","lastName","patronymic"):\n        v=p.get(key,"")\n        if not isinstance(v,str) or len(v.strip())>100 or (key!="patronymic" and not v.strip()) or any(ord(c)<32 for c in v):\n            deny(400,"Проверьте личные данные")\n        result[key]=v.strip()\n    try:\n        b=date.fromisoformat(p["birthDate"])\n        if b.year<1900 or b>date.today():raise ValueError()\n    except (TypeError,ValueError,KeyError):\n        deny(400,"Проверьте дату рождения")\n    result["birthDate"]=b.isoformat()\n    return result\n\ndef clean_state(resource,value):\n    def ident(x):return isinstance(x,str) and bool(ID.fullmatch(x))\n    if resource=="favorites":\n        if not isinstance(value,list) or len(value)>500 or not all(ident(x) for x in value):deny(400,"Некорректное избранное")\n        return list(dict.fromkeys(value))\n    if resource=="points":\n        if not isinstance(value,list) or len(value)>5:deny(400,"Не более пяти ПВЗ")\n        seen=set();out=[]\n        for p in value:\n            if not isinstance(p,dict) or set(p)-{"id","city","address","phone"} or not ident(p.get("id")) or p["id"] in seen:deny(400,"Некорректный ПВЗ")\n            seen.add(p["id"]);item={"id":p["id"]}\n            for k,lim in (("city",100),("address",250),("phone",22)):\n                v=p.get(k,"")\n                if not isinstance(v,str) or len(v)>lim or any(ord(c)<32 for c in v) or (k!="phone" and not v.strip()):deny(400,"Проверьте адрес ПВЗ")\n                item[k]=v.strip()\n            if item["phone"] and not phone(item["phone"]):deny(400,"Проверьте телефон ПВЗ")\n            out.append(item)\n        return out\n    if resource=="cart":\n        if not isinstance(value,dict) or set(value)-{"cart","samples","slots","choices","gift","promo"} or not {"cart","samples","slots","choices"}<=set(value):deny(400,"Некорректная корзина")\n        out={}\n        for k,lim in (("cart",1000),("samples",100)):\n            d=value[k]\n            if not isinstance(d,dict) or len(d)>200 or any(not ident(i) or type(q) is not int or not 0<q<=lim for i,q in d.items()):deny(400,"Некорректное количество")\n            out[k]=d\n        slots=value["slots"]\n        if not isinstance(slots,list) or len(slots)!=3 or any(s is not None and not ident(s) for s in slots):deny(400,"Некорректный набор")\n        out["slots"]=slots\n        choices=value["choices"]\n        if not isinstance(choices,dict) or set(choices)-{"box","bottle"}:deny(400,"Некорректный набор")\n        for k,v in choices.items():\n            allowed={"box":("Красный","Чёрный","Болотный"),"bottle":("Белый","Чёрный","Серебро")}\n            if v not in allowed[k]:deny(400,"Некорректный цвет")\n        out["choices"]=choices\n        gift=value.get("gift")\n        if gift is not None and not ident(gift):deny(400,"Некорректный пробник")\n        out["gift"]=gift\n        promo=value.get("promo")\n        if promo is not None:\n            if not isinstance(promo,dict) or set(promo)!={"code","set"} or not isinstance(promo["code"],str) or not re.fullmatch(r"[A-Z0-9]{1,32}",promo["code"]) or type(promo["set"]) is not bool:\n                deny(400,"Некорректный промокод")\n            promo=dict(code=promo["code"],set=promo["set"])\n        out["promo"]=promo\n        return out\n    deny(400,"Неизвестный раздел")\n\ndef storage_ready(instance):\n    try:\n        with instance.tx() as c:\n            c.execute("SELECT shop,account_id,telegram_id,challenge_hash,challenge_until,linked_at FROM crm.customer_sync_links_v1 LIMIT 0")\n            c.execute("SELECT shop,account_id,resource,revision,value FROM crm.customer_sync_state_v1 LIMIT 0")\n            c.execute("SELECT has_table_privilege(current_user,\'crm.customer_sync_links_v1\',\'SELECT,INSERT,UPDATE,DELETE\'),has_table_privilege(current_user,\'crm.customer_sync_state_v1\',\'SELECT,INSERT,UPDATE,DELETE\')")\n            return all(c.fetchone())\n    except Exception:return False\n\ndef lock(c,shop,aid):\n    c.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s,0))",("customer-sync:"+shop+":"+aid,))\n\ndef by_tg(c,shop,uid):\n    c.execute("""SELECT a.id::text,a.phone,a.profile FROM crm.customer_sync_links_v1 l\n        JOIN crm.pwa_phone_accounts_v1 a ON a.shop=l.shop AND a.id=l.account_id\n        WHERE l.shop=%s AND l.telegram_id=%s""",(shop,uid))\n    return c.fetchone()\n\ndef by_pwa(c,shop,aid):\n    c.execute("SELECT telegram_id FROM crm.customer_sync_links_v1 WHERE shop=%s AND account_id=%s",(shop,aid))\n    row=c.fetchone()\n    return row[0] if row else None\n\ndef read_state(c,shop,aid):\n    c.execute("SELECT resource,revision,value FROM crm.customer_sync_state_v1 WHERE shop=%s AND account_id=%s",(shop,aid))\n    return {k:{"revision":int(r),"value":v} for k,r,v in c.fetchall()}\n\ndef write_state(c,shop,aid,resource,revision,value):\n    value=clean_state(resource,value)\n    if type(revision) is not int or not 0<=revision<2**53:deny(400,"Некорректная версия")\n    lock(c,shop,aid)\n    c.execute("SELECT revision,value FROM crm.customer_sync_state_v1 WHERE shop=%s AND account_id=%s AND resource=%s FOR UPDATE",(shop,aid,resource))\n    row=c.fetchone();actual=int(row[0]) if row else 0\n    if actual!=revision:return {"conflict":True,"revision":actual,"value":row[1] if row else None}\n    c.execute("""INSERT INTO crm.customer_sync_state_v1(shop,account_id,resource,revision,value)\n        VALUES(%s,%s,%s,%s,%s) ON CONFLICT(shop,account_id,resource) DO UPDATE\n        SET revision=EXCLUDED.revision,value=EXCLUDED.value,updated_at=now()""",(shop,aid,resource,actual+1,Json(value)))\n    return {"conflict":False,"revision":actual+1,"value":value}\n\ndef history(c,shop,aid,uid):\n    c.execute("""SELECT o.id::text,o.at,o.amount,o.detail,o.state,o.payload,o.order_no,o.cancel_reason,o.cancelled_at\n        FROM crm.orders o LEFT JOIN crm.pwa_order_owners_v1 x ON x.shop=o.shop AND x.order_id=o.id\n        WHERE o.shop=%s AND o.at>=to_timestamp(%s)\n          AND (x.account_id=%s::uuid OR (%s::text IS NOT NULL AND o.person::text=%s::text))\n        ORDER BY o.at DESC,o.id DESC LIMIT 101""",(shop,RESET,aid,str(uid) if uid else None,str(uid) if uid else None))\n    rows=c.fetchall();out=[]\n    for oid,at,amount,detail,state,payload,number,reason,ct in rows[:100]:\n        payload=payload if isinstance(payload,dict) else {}\n        item={k:payload[k] for k in ("items","method","set","box","bottle","promo","sampleGiftV3","delivery") if k in payload}\n        item.update(id=oid,at=int(at.timestamp()*1000),amount=float(amount),detail=detail,state=state,orderNo=str(number).zfill(6),cancelReason=reason,cancelledAt=int(ct.timestamp()*1000) if ct else None)\n        out.append(item)\n    return dict(orders=out,truncated=len(rows)>100)\n\ndef cancel(c,shop,aid,uid,data):\n    try:oid=str(uuid.UUID(data.get("id","")))\n    except (ValueError,TypeError,AttributeError):deny(400,"Некорректный заказ")\n    reason=data.get("reason")\n    if not isinstance(reason,str) or not 1<=len(reason.strip())<=250 or any(ord(x)<32 for x in reason):deny(400,"Укажите причину отмены")\n    c.execute("""UPDATE crm.orders o SET state=\'cancelled\',cancel_reason=%s,cancelled_at=now()\n        WHERE o.shop=%s AND o.id=%s AND o.at>=to_timestamp(%s)\n          AND o.state IN (\'new\',\'confirmed\',\'assembling\')\n          AND ((%s::text IS NOT NULL AND o.person::text=%s::text) OR EXISTS (\n             SELECT 1 FROM crm.pwa_order_owners_v1 x WHERE x.shop=o.shop AND x.order_id=o.id AND x.account_id=%s::uuid))\n        RETURNING o.id::text,o.state,o.cancel_reason,o.cancelled_at""",(reason.strip(),shop,oid,RESET,str(uid) if uid else None,str(uid) if uid else None,aid))\n    row=c.fetchone()\n    if not row:deny(409,"Заказ недоступен для отмены")\n    return dict(id=row[0],state=row[1],cancelReason=row[2],cancelledAt=int(row[3].timestamp()*1000))\n\ndef execute(data,header,legacy,instance,enabled):\n    action=data.get("action") if isinstance(data,dict) else None\n    external=data.get("shop") if isinstance(data,dict) else None\n    if action=="config":\n        result=legacy(data,header)\n        if external in SHOPS and isinstance(result,dict):\n            try:ready=bool(enabled and storage_ready(instance()))\n            except Exception:ready=False\n            return dict(result,customerSyncV1=ready,customerSyncCartPromoV2=ready,customerSyncProfileCasV2=ready,sampleVolumeRuleV2=True)\n        return result\n    new=isinstance(action,str) and action.startswith("customer_sync_")\n    linked_route=action in ("identity","history","customer_cancel","account_enable","account_disable","pwa_history_v1","pwa_cancel_v1")\n    if not (new or linked_route) or external not in SHOPS:return legacy(data,header)\n    # Feature is additive and fails closed before touching any existing account.\n    try:app=instance() if enabled else None;available=bool(app and storage_ready(app))\n    except Exception:available=False\n    if not available:\n        if new:deny(503,"Синхронизация пока недоступна")\n        return legacy(data,header)\n    shop=SHOPS[external]\n    is_tg="init" in data\n    # Link operations never accept both authentication modes or client-supplied user IDs.\n    if new:\n        fields={\n          "customer_sync_status_v1":set(),\n          "customer_sync_issue_v1":set(),\n          "customer_sync_accept_v1":{"code"},\n          "customer_sync_unlink_v1":set(),\n          "customer_sync_read_v1":set(),\n          "customer_sync_write_v1":{"resource","revision","value"}\n        }\n        if action not in fields or set(data)!={"action","shop"}|fields[action]|({"init"} if is_tg else set()):deny(400,"Некорректные параметры синхронизации")\n        if is_tg and isinstance(header,str) and header.startswith("Bearer "):deny(400,"Используйте один способ входа")\n        if action=="customer_sync_issue_v1" and is_tg:deny(403,"Получите код в приложении")\n        if action=="customer_sync_accept_v1" and not is_tg:deny(403,"Откройте личный кабинет Telegram")\n    if linked_route and action.startswith("pwa_") and is_tg:return legacy(data,header)\n    if linked_route and not action.startswith("pwa_") and not is_tg:return legacy(data,header)\n    if is_tg:\n        # Legacy account enable/disable may also create a new account. Do not require\n        # an already active account for normal, unlinked Telegram operations.\n        if action in ("account_enable","account_disable","identity","history","customer_cancel"):\n            try:uid,status=verified_telegram(legacy,external,data.get("init"),header)\n            except SyncError:return legacy(data,header)\n        else:uid,status=verified_telegram(legacy,external,data.get("init"),header)\n    else:uid,status=None,None\n    with app.tx() as c:\n        if is_tg:row=by_tg(c,shop,uid)\n        else:\n            try:row,_=app.authenticate(c,shop,header)\n            except app.error_type as exc:deny(exc.status,exc.message)\n            uid=by_pwa(c,shop,row[0])\n        if row and action!="customer_sync_accept_v1":\n            lock(c,shop,row[0])\n            if is_tg:\n                before=row[0];row=by_tg(c,shop,uid)\n                if row and row[0]!=before:deny(409,"Связь кабинета изменилась. Повторите запрос")\n            else:uid=by_pwa(c,shop,row[0])\n        if action=="customer_sync_issue_v1":\n            aid,verified,profile=row\n            if not profile:deny(403,"Заполните профиль")\n            lock(c,shop,aid)\n            if by_pwa(c,shop,aid):return dict(shop=external,linked=True)\n            code=secrets.token_urlsafe(32)\n            c.execute("""INSERT INTO crm.customer_sync_links_v1(shop,account_id,challenge_hash,challenge_until)\n              VALUES(%s,%s,%s,now()+interval \'10 minutes\')\n              ON CONFLICT(shop,account_id) DO UPDATE SET challenge_hash=EXCLUDED.challenge_hash,challenge_until=EXCLUDED.challenge_until\n              WHERE crm.customer_sync_links_v1.telegram_id IS NULL""",(shop,aid,digest(code)))\n            return dict(shop=external,linked=False,code=code,expiresIn=600)\n        if action=="customer_sync_accept_v1":\n            code=data["code"]\n            if not isinstance(code,str) or not TOKEN.fullmatch(code):deny(400,"Проверьте код привязки")\n            c.execute("""SELECT l.account_id::text,a.phone,a.profile FROM crm.customer_sync_links_v1 l\n              JOIN crm.pwa_phone_accounts_v1 a ON a.shop=l.shop AND a.id=l.account_id\n              WHERE l.shop=%s AND l.challenge_hash=%s AND l.challenge_until>now() AND l.telegram_id IS NULL""",(shop,digest(code)))\n            target=c.fetchone()\n            if not target:deny(409,"Код истёк или уже использован")\n            aid,verified,profile=target\n            if not profile or phone(status["profile"].get("phone"))!=verified:deny(409,"Номера телефона в двух кабинетах должны совпадать")\n            lock(c,shop,aid)\n            c.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s,0))",("customer-sync-tg:"+shop+":"+str(uid),))\n            previous=by_tg(c,shop,uid)\n            if previous and previous[0]!=aid:deny(409,"Telegram уже связан с другим кабинетом")\n            c.execute("""UPDATE crm.customer_sync_links_v1 SET telegram_id=%s,linked_at=now(),challenge_hash=NULL,challenge_until=NULL\n              WHERE shop=%s AND account_id=%s AND challenge_hash=%s AND challenge_until>now() AND telegram_id IS NULL\n              RETURNING account_id""",(uid,shop,aid,digest(code)))\n            if not c.fetchone():deny(409,"Код истёк или уже использован")\n            return dict(shop=external,linked=True)\n        if action=="customer_sync_status_v1":return dict(shop=external,linked=bool(row and uid))\n        if not row:\n            if new:deny(409,"Свяжите кабинеты")\n            return legacy(data,header)\n        aid,verified,profile=row\n        if new:\n            if action=="customer_sync_unlink_v1":\n                lock(c,shop,aid)\n                c.execute("DELETE FROM crm.customer_sync_links_v1 WHERE shop=%s AND account_id=%s",(shop,aid))\n                return dict(shop=external,linked=False)\n            if action=="customer_sync_read_v1":return dict(shop=external,linked=bool(uid),state=read_state(c,shop,aid),identity=dict(accountId=aid,verifiedPhone="+"+verified,profile=profile))\n            if action=="customer_sync_write_v1":return dict(shop=external,**write_state(c,shop,aid,data["resource"],data["revision"],data["value"]))\n        if not uid:return legacy(data,header)\n        if is_tg and action=="account_disable":\n            # Revoke sharing first; a failed legacy update must never preserve access after revocation.\n            c.execute("DELETE FROM crm.customer_sync_links_v1 WHERE shop=%s AND account_id=%s",(shop,aid))\n        elif is_tg and action=="account_enable":\n            submitted=data.get("profile")\n            if not isinstance(submitted,dict) or phone(submitted.get("phone"))!=verified:deny(409,"Для смены номера сначала отключите связь с приложением")\n            updated=clean_profile(submitted)\n            c.execute("SELECT profile FROM crm.pwa_phone_accounts_v1 WHERE shop=%s AND id=%s FOR UPDATE",(shop,aid))\n            current=c.fetchone()[0]\n            if "expectedProfile" in data and clean_profile(data["expectedProfile"])!=current:\n                deny(409,"Профиль изменён на другом устройстве. Откройте личные данные заново.")\n            result=legacy({k:v for k,v in data.items() if k!="expectedProfile"},header)\n            if not isinstance(result,dict) or result.get("active") is not True: return result\n            c.execute("UPDATE crm.pwa_phone_accounts_v1 SET profile=%s WHERE shop=%s AND id=%s",(Json(updated),shop,aid))\n            return result\n        elif action=="identity" and is_tg:\n            return dict(status,profile=dict(profile,phone=verified) if profile else status["profile"])\n        elif action in ("history","pwa_history_v1"):\n            result=history(c,shop,aid,uid)\n            if is_tg:result=dict(status,**result,profile=dict(profile,phone=verified) if profile else status["profile"])\n            return dict(result,shop=external)\n        elif action in ("customer_cancel","pwa_cancel_v1"):\n            return dict(shop=external,**cancel(c,shop,aid,uid,data))\n    return legacy(data,header)\n'
    compile(customer_sync_source,'customer_sync.py','exec')
    wrapper="\n_customer_sync_ns_v1={\"__name__\":\"customer_sync_v1\"}\nexec(compile("+repr(customer_sync_source)+",\"customer_sync.py\",\"exec\"),_customer_sync_ns_v1)\ndef dispatch(data,header):\n    try:\n        return _customer_sync_ns_v1[\"execute\"](data,header,_dispatch_before_customer_sync_v1,_pwa_customer_v1,_PWA_RELEASE_ENABLED_V1)\n    except _customer_sync_ns_v1[\"SyncError\"] as exc:\n        raise Bad(exc.status,exc.message) from None\n"
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_customer_sync_v1(',1)+'\n'+wrapper,1)
# Refresh a previously installed sync module without wrapping dispatch twice.
_sync_latest_source='"""Opt-in cross-channel customer account linking and scoped state.\nThe Telegram identity route MUST authenticate signed initData before returning active.\nPhone ownership is verified by the existing PWA bearer session, not a supplied number.\n"""\nimport hashlib\nimport json\nimport re\nimport secrets\nimport time\nimport uuid\nfrom datetime import date\nfrom urllib.parse import parse_qsl\nfrom psycopg2.extras import Json\n\nSHOPS={"gagarin":"gagarin","minina":"by_minina"}\nRESOURCES=("favorites","cart","points")\nID=re.compile(r"[A-Za-z0-9_-]{1,80}")\nTOKEN=re.compile(r"[A-Za-z0-9_-]{43}")\nRESET=1798103774.291\n\nclass SyncError(Exception):\n    def __init__(self,status,message):\n        super().__init__(message)\n        self.status=status\n        self.message=message\n\ndef deny(status,message):\n    raise SyncError(status,message)\n\ndef phone(v):\n    if not isinstance(v,str):return None\n    d=re.sub(r"[^0-9]","",v)\n    if len(d)==11 and d[0] in "78":return "7"+d[1:]\n    return None\n\ndef digest(v):\n    return hashlib.sha256(v.encode("ascii")).hexdigest()\n\ndef verified_telegram(legacy,external,init,header):\n    if not isinstance(init,str) or not 1<=len(init)<=16000:\n        deny(401,"Откройте магазин через Telegram")\n    # Reject ambiguous form fields before passing the exact signed payload to legacy.\n    try:\n        pairs=parse_qsl(init,strict_parsing=True,max_num_fields=40)\n        values=dict(pairs)\n        if len(pairs)!=len(values):raise ValueError()\n        user=json.loads(values["user"])\n        uid=user["id"]\n        auth=int(values["auth_date"])\n        if type(uid) is not int or not 0<uid<2**53 or not -60<=time.time()-auth<=86400:raise ValueError()\n        if not re.fullmatch(r"[a-fA-F0-9]{64}",values["hash"]):raise ValueError()\n    except (ValueError,TypeError,KeyError,AttributeError):\n        deny(401,"Откройте магазин заново через Telegram")\n    status=legacy(dict(action="identity",shop=external,init=init),header)\n    if not isinstance(status,dict) or status.get("ok") is not True or status.get("active") is not True or not isinstance(status.get("profile"),dict):\n        deny(403,"Сначала подключите личный кабинет Telegram")\n    # The legacy route owns HMAC validation with the store-specific bot secret.\n    # Never use this parsed identifier before the legacy call succeeds.\n    return uid,status\n\ndef clean_profile(p):\n    if not isinstance(p,dict):deny(400,"Проверьте профиль")\n    result={}\n    for key in ("firstName","lastName","patronymic"):\n        v=p.get(key,"")\n        if not isinstance(v,str) or len(v.strip())>100 or (key!="patronymic" and not v.strip()) or any(ord(c)<32 for c in v):\n            deny(400,"Проверьте личные данные")\n        result[key]=v.strip()\n    try:\n        b=date.fromisoformat(p["birthDate"])\n        if b.year<1900 or b>date.today():raise ValueError()\n    except (TypeError,ValueError,KeyError):\n        deny(400,"Проверьте дату рождения")\n    result["birthDate"]=b.isoformat()\n    return result\n\ndef clean_state(resource,value):\n    def ident(x):return isinstance(x,str) and bool(ID.fullmatch(x))\n    if resource=="favorites":\n        if not isinstance(value,list) or len(value)>500 or not all(ident(x) for x in value):deny(400,"Некорректное избранное")\n        return list(dict.fromkeys(value))\n    if resource=="points":\n        if not isinstance(value,list) or len(value)>5:deny(400,"Не более пяти ПВЗ")\n        seen=set();out=[]\n        for p in value:\n            if not isinstance(p,dict) or set(p)-{"id","city","address","phone"} or not ident(p.get("id")) or p["id"] in seen:deny(400,"Некорректный ПВЗ")\n            seen.add(p["id"]);item={"id":p["id"]}\n            for k,lim in (("city",100),("address",250),("phone",22)):\n                v=p.get(k,"")\n                if not isinstance(v,str) or len(v)>lim or any(ord(c)<32 for c in v) or (k!="phone" and not v.strip()):deny(400,"Проверьте адрес ПВЗ")\n                item[k]=v.strip()\n            if item["phone"] and not phone(item["phone"]):deny(400,"Проверьте телефон ПВЗ")\n            out.append(item)\n        return out\n    if resource=="cart":\n        if not isinstance(value,dict) or set(value)-{"cart","samples","slots","choices","gift","promo"} or not {"cart","samples","slots","choices"}<=set(value):deny(400,"Некорректная корзина")\n        out={}\n        for k,lim in (("cart",1000),("samples",100)):\n            d=value[k]\n            if not isinstance(d,dict) or len(d)>200 or any(not ident(i) or type(q) is not int or not 0<q<=lim for i,q in d.items()):deny(400,"Некорректное количество")\n            out[k]=d\n        slots=value["slots"]\n        if not isinstance(slots,list) or len(slots)!=3 or any(s is not None and not ident(s) for s in slots):deny(400,"Некорректный набор")\n        out["slots"]=slots\n        choices=value["choices"]\n        if not isinstance(choices,dict) or set(choices)-{"box","bottle"}:deny(400,"Некорректный набор")\n        for k,v in choices.items():\n            allowed={"box":("Красный","Чёрный","Болотный"),"bottle":("Белый","Чёрный","Серебро")}\n            if v not in allowed[k]:deny(400,"Некорректный цвет")\n        out["choices"]=choices\n        gift=value.get("gift")\n        if gift is not None and not ident(gift):deny(400,"Некорректный пробник")\n        out["gift"]=gift\n        promo=value.get("promo")\n        if promo is not None:\n            if not isinstance(promo,dict) or set(promo)!={"code","set"} or not isinstance(promo["code"],str) or not re.fullmatch(r"[A-Z0-9]{1,32}",promo["code"]) or type(promo["set"]) is not bool:\n                deny(400,"Некорректный промокод")\n            promo=dict(code=promo["code"],set=promo["set"])\n        out["promo"]=promo\n        return out\n    deny(400,"Неизвестный раздел")\n\ndef storage_ready(instance):\n    try:\n        with instance.tx() as c:\n            c.execute("SELECT shop,account_id,telegram_id,challenge_hash,challenge_until,linked_at FROM crm.customer_sync_links_v1 LIMIT 0")\n            c.execute("SELECT shop,account_id,resource,revision,value FROM crm.customer_sync_state_v1 LIMIT 0")\n            c.execute("SELECT has_table_privilege(current_user,\'crm.customer_sync_links_v1\',\'SELECT,INSERT,UPDATE,DELETE\'),has_table_privilege(current_user,\'crm.customer_sync_state_v1\',\'SELECT,INSERT,UPDATE,DELETE\')")\n            return all(c.fetchone())\n    except Exception:return False\n\ndef lock(c,shop,aid):\n    c.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s,0))",("customer-sync:"+shop+":"+aid,))\n\ndef by_tg(c,shop,uid):\n    c.execute("""SELECT a.id::text,a.phone,a.profile FROM crm.customer_sync_links_v1 l\n        JOIN crm.pwa_phone_accounts_v1 a ON a.shop=l.shop AND a.id=l.account_id\n        WHERE l.shop=%s AND l.telegram_id=%s""",(shop,uid))\n    return c.fetchone()\n\ndef by_pwa(c,shop,aid):\n    c.execute("SELECT telegram_id FROM crm.customer_sync_links_v1 WHERE shop=%s AND account_id=%s",(shop,aid))\n    row=c.fetchone()\n    return row[0] if row else None\n\ndef read_state(c,shop,aid):\n    c.execute("SELECT resource,revision,value FROM crm.customer_sync_state_v1 WHERE shop=%s AND account_id=%s",(shop,aid))\n    return {k:{"revision":int(r),"value":v} for k,r,v in c.fetchall()}\n\ndef write_state(c,shop,aid,resource,revision,value):\n    value=clean_state(resource,value)\n    if type(revision) is not int or not 0<=revision<2**53:deny(400,"Некорректная версия")\n    lock(c,shop,aid)\n    c.execute("SELECT revision,value FROM crm.customer_sync_state_v1 WHERE shop=%s AND account_id=%s AND resource=%s FOR UPDATE",(shop,aid,resource))\n    row=c.fetchone();actual=int(row[0]) if row else 0\n    if actual!=revision:return {"conflict":True,"revision":actual,"value":row[1] if row else None}\n    c.execute("""INSERT INTO crm.customer_sync_state_v1(shop,account_id,resource,revision,value)\n        VALUES(%s,%s,%s,%s,%s) ON CONFLICT(shop,account_id,resource) DO UPDATE\n        SET revision=EXCLUDED.revision,value=EXCLUDED.value,updated_at=now()""",(shop,aid,resource,actual+1,Json(value)))\n    return {"conflict":False,"revision":actual+1,"value":value}\n\ndef history(c,shop,aid,uid):\n    c.execute("""SELECT o.id::text,o.at,o.amount,o.detail,o.state,o.payload,o.order_no,o.cancel_reason,o.cancelled_at\n        FROM crm.orders o LEFT JOIN crm.pwa_order_owners_v1 x ON x.shop=o.shop AND x.order_id=o.id\n        WHERE o.shop=%s AND o.at>=to_timestamp(%s)\n          AND (x.account_id=%s::uuid OR (%s::text IS NOT NULL AND o.person::text=%s::text))\n        ORDER BY o.at DESC,o.id DESC LIMIT 101""",(shop,RESET,aid,str(uid) if uid else None,str(uid) if uid else None))\n    rows=c.fetchall();out=[]\n    for oid,at,amount,detail,state,payload,number,reason,ct in rows[:100]:\n        payload=payload if isinstance(payload,dict) else {}\n        item={k:payload[k] for k in ("items","method","set","box","bottle","promo","sampleGiftV3","delivery") if k in payload}\n        item.update(id=oid,at=int(at.timestamp()*1000),amount=float(amount),detail=detail,state=state,orderNo=str(number).zfill(6),cancelReason=reason,cancelledAt=int(ct.timestamp()*1000) if ct else None)\n        out.append(item)\n    return dict(orders=out,truncated=len(rows)>100)\n\ndef cancel(c,shop,aid,uid,data):\n    try:oid=str(uuid.UUID(data.get("id","")))\n    except (ValueError,TypeError,AttributeError):deny(400,"Некорректный заказ")\n    reason=data.get("reason")\n    if not isinstance(reason,str) or not 1<=len(reason.strip())<=250 or any(ord(x)<32 for x in reason):deny(400,"Укажите причину отмены")\n    c.execute("""UPDATE crm.orders o SET state=\'cancelled\',cancel_reason=%s,cancelled_at=now()\n        WHERE o.shop=%s AND o.id=%s AND o.at>=to_timestamp(%s)\n          AND o.state IN (\'new\',\'confirmed\',\'assembling\')\n          AND ((%s::text IS NOT NULL AND o.person::text=%s::text) OR EXISTS (\n             SELECT 1 FROM crm.pwa_order_owners_v1 x WHERE x.shop=o.shop AND x.order_id=o.id AND x.account_id=%s::uuid))\n        RETURNING o.id::text,o.state,o.cancel_reason,o.cancelled_at""",(reason.strip(),shop,oid,RESET,str(uid) if uid else None,str(uid) if uid else None,aid))\n    row=c.fetchone()\n    if not row:deny(409,"Заказ недоступен для отмены")\n    return dict(id=row[0],state=row[1],cancelReason=row[2],cancelledAt=int(row[3].timestamp()*1000))\n\ndef execute(data,header,legacy,instance,enabled):\n    action=data.get("action") if isinstance(data,dict) else None\n    external=data.get("shop") if isinstance(data,dict) else None\n    if action=="config":\n        result=legacy(data,header)\n        if external in SHOPS and isinstance(result,dict):\n            try:ready=bool(enabled and storage_ready(instance()))\n            except Exception:ready=False\n            return dict(result,customerSyncV1=ready,customerSyncCartPromoV2=ready,customerSyncProfileCasV2=ready,sampleVolumeRuleV2=True)\n        return result\n    new=isinstance(action,str) and action.startswith("customer_sync_")\n    linked_route=action in ("identity","history","customer_cancel","account_enable","account_disable","pwa_history_v1","pwa_cancel_v1")\n    if not (new or linked_route) or external not in SHOPS:return legacy(data,header)\n    # Feature is additive and fails closed before touching any existing account.\n    try:app=instance() if enabled else None;available=bool(app and storage_ready(app))\n    except Exception:available=False\n    if not available:\n        if new:deny(503,"Синхронизация пока недоступна")\n        return legacy(data,header)\n    shop=SHOPS[external]\n    is_tg="init" in data\n    # Link operations never accept both authentication modes or client-supplied user IDs.\n    if new:\n        fields={\n          "customer_sync_status_v1":set(),\n          "customer_sync_issue_v1":set(),\n          "customer_sync_accept_v1":{"code"},\n          "customer_sync_unlink_v1":set(),\n          "customer_sync_read_v1":set(),\n          "customer_sync_write_v1":{"resource","revision","value"}\n        }\n        if action not in fields or set(data)!={"action","shop"}|fields[action]|({"init"} if is_tg else set()):deny(400,"Некорректные параметры синхронизации")\n        if is_tg and isinstance(header,str) and header.startswith("Bearer "):deny(400,"Используйте один способ входа")\n        if action=="customer_sync_issue_v1" and is_tg:deny(403,"Получите код в приложении")\n        if action=="customer_sync_accept_v1" and not is_tg:deny(403,"Откройте личный кабинет Telegram")\n    if linked_route and action.startswith("pwa_") and is_tg:return legacy(data,header)\n    if linked_route and not action.startswith("pwa_") and not is_tg:return legacy(data,header)\n    if is_tg:\n        # Legacy account enable/disable may also create a new account. Do not require\n        # an already active account for normal, unlinked Telegram operations.\n        if action in ("account_enable","account_disable","identity","history","customer_cancel"):\n            try:uid,status=verified_telegram(legacy,external,data.get("init"),header)\n            except SyncError:return legacy(data,header)\n        else:uid,status=verified_telegram(legacy,external,data.get("init"),header)\n    else:uid,status=None,None\n    with app.tx() as c:\n        if is_tg:row=by_tg(c,shop,uid)\n        else:\n            try:row,_=app.authenticate(c,shop,header)\n            except app.error_type as exc:deny(exc.status,exc.message)\n            uid=by_pwa(c,shop,row[0])\n        if row and action!="customer_sync_accept_v1":\n            lock(c,shop,row[0])\n            if is_tg:\n                before=row[0];row=by_tg(c,shop,uid)\n                if row and row[0]!=before:deny(409,"Связь кабинета изменилась. Повторите запрос")\n            else:uid=by_pwa(c,shop,row[0])\n        if action=="customer_sync_issue_v1":\n            aid,verified,profile=row\n            if not profile:deny(403,"Заполните профиль")\n            lock(c,shop,aid)\n            if by_pwa(c,shop,aid):return dict(shop=external,linked=True)\n            code=secrets.token_urlsafe(32)\n            c.execute("""INSERT INTO crm.customer_sync_links_v1(shop,account_id,challenge_hash,challenge_until)\n              VALUES(%s,%s,%s,now()+interval \'10 minutes\')\n              ON CONFLICT(shop,account_id) DO UPDATE SET challenge_hash=EXCLUDED.challenge_hash,challenge_until=EXCLUDED.challenge_until\n              WHERE crm.customer_sync_links_v1.telegram_id IS NULL""",(shop,aid,digest(code)))\n            return dict(shop=external,linked=False,code=code,expiresIn=600)\n        if action=="customer_sync_accept_v1":\n            code=data["code"]\n            if not isinstance(code,str) or not TOKEN.fullmatch(code):deny(400,"Проверьте код привязки")\n            c.execute("""SELECT l.account_id::text,a.phone,a.profile FROM crm.customer_sync_links_v1 l\n              JOIN crm.pwa_phone_accounts_v1 a ON a.shop=l.shop AND a.id=l.account_id\n              WHERE l.shop=%s AND l.challenge_hash=%s AND l.challenge_until>now() AND l.telegram_id IS NULL""",(shop,digest(code)))\n            target=c.fetchone()\n            if not target:deny(409,"Код истёк или уже использован")\n            aid,verified,profile=target\n            if not profile or phone(status["profile"].get("phone"))!=verified:deny(409,"Номера телефона в двух кабинетах должны совпадать")\n            lock(c,shop,aid)\n            c.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s,0))",("customer-sync-tg:"+shop+":"+str(uid),))\n            previous=by_tg(c,shop,uid)\n            if previous and previous[0]!=aid:deny(409,"Telegram уже связан с другим кабинетом")\n            c.execute("""UPDATE crm.customer_sync_links_v1 SET telegram_id=%s,linked_at=now(),challenge_hash=NULL,challenge_until=NULL\n              WHERE shop=%s AND account_id=%s AND challenge_hash=%s AND challenge_until>now() AND telegram_id IS NULL\n              RETURNING account_id""",(uid,shop,aid,digest(code)))\n            if not c.fetchone():deny(409,"Код истёк или уже использован")\n            return dict(shop=external,linked=True)\n        if action=="customer_sync_status_v1":return dict(shop=external,linked=bool(row and uid))\n        if not row:\n            if new:deny(409,"Свяжите кабинеты")\n            return legacy(data,header)\n        aid,verified,profile=row\n        if new:\n            if action=="customer_sync_unlink_v1":\n                lock(c,shop,aid)\n                c.execute("DELETE FROM crm.customer_sync_links_v1 WHERE shop=%s AND account_id=%s",(shop,aid))\n                return dict(shop=external,linked=False)\n            if action=="customer_sync_read_v1":return dict(shop=external,linked=bool(uid),state=read_state(c,shop,aid),identity=dict(accountId=aid,verifiedPhone="+"+verified,profile=profile))\n            if action=="customer_sync_write_v1":return dict(shop=external,**write_state(c,shop,aid,data["resource"],data["revision"],data["value"]))\n        if not uid:return legacy(data,header)\n        if is_tg and action=="account_disable":\n            # Revoke sharing first; a failed legacy update must never preserve access after revocation.\n            c.execute("DELETE FROM crm.customer_sync_links_v1 WHERE shop=%s AND account_id=%s",(shop,aid))\n        elif is_tg and action=="account_enable":\n            submitted=data.get("profile")\n            if not isinstance(submitted,dict) or phone(submitted.get("phone"))!=verified:deny(409,"Для смены номера сначала отключите связь с приложением")\n            updated=clean_profile(submitted)\n            c.execute("SELECT profile FROM crm.pwa_phone_accounts_v1 WHERE shop=%s AND id=%s FOR UPDATE",(shop,aid))\n            current=c.fetchone()[0]\n            if "expectedProfile" in data and clean_profile(data["expectedProfile"])!=current:\n                deny(409,"Профиль изменён на другом устройстве. Откройте личные данные заново.")\n            result=legacy({k:v for k,v in data.items() if k!="expectedProfile"},header)\n            if not isinstance(result,dict) or result.get("active") is not True: return result\n            c.execute("UPDATE crm.pwa_phone_accounts_v1 SET profile=%s WHERE shop=%s AND id=%s",(Json(updated),shop,aid))\n            return result\n        elif action=="identity" and is_tg:\n            return dict(status,profile=dict(profile,phone=verified) if profile else status["profile"])\n        elif action in ("history","pwa_history_v1"):\n            result=history(c,shop,aid,uid)\n            if is_tg:result=dict(status,**result,profile=dict(profile,phone=verified) if profile else status["profile"])\n            return dict(result,shop=external)\n        elif action in ("customer_cancel","pwa_cancel_v1"):\n            return dict(shop=external,**cancel(c,shop,aid,uid,data))\n    return legacy(data,header)\n'
_sync_execs=[n for n in ast.parse(src).body if isinstance(n,ast.Expr) and isinstance(n.value,ast.Call)
    and isinstance(n.value.func,ast.Name) and n.value.func.id=='exec'
    and n.value.args and isinstance(n.value.args[0],ast.Call)
    and isinstance(n.value.args[0].func,ast.Name) and n.value.args[0].func.id=='compile'
    and len(n.value.args[0].args)>=2 and isinstance(n.value.args[0].args[1],ast.Constant)
    and n.value.args[0].args[1].value=='customer_sync.py']
assert len(_sync_execs)==1, 'Expected exactly one installed customer sync module'
_sync_expr=_sync_execs[0]
src=src.replace(ast.get_source_segment(src,_sync_expr),"exec(compile("+repr(_sync_latest_source)+",'customer_sync.py','exec'),_customer_sync_ns_v1)",1)
compile(src,'orders.py','exec')


# Public reusable MININA THREADS20 promo; no subscription, first-order or extra minimum requirement.
if 'def _quote_before_threads20_v1(' not in src:
    node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name=='quote')
    old=ast.get_source_segment(src,node)
    pricing=r'''
def _threads20_price_v1(data,catalog,shop,check_amount=True):
    from decimal import Decimal
    if shop not in ("minina","by_minina"):
        raise Bad(400,"THREADS20 действует только в MININA")
    if any(data.get(k) is True for k in ("sampleGiftV1","sampleGiftV2")):
        raise Bad(400,"Обновите приложение")
    normal=dict(data)
    normal.pop("promo",None)
    gift=normal.pop("sampleGiftV3",False) is True
    items=normal.get("items")
    if not isinstance(items,list) or not items:
        raise Bad(400,"Invalid items")
    if gift:
        if len(items)<2:raise Bad(400,"Invalid gift")
        gift_item=items[-1]
        if not isinstance(gift_item,dict) or set(gift_item)!={"id","qty"} or type(gift_item.get("qty")) is not int or gift_item["qty"]!=3 or type(gift_item.get("id")) not in (str,int):
            raise Bad(400,"Invalid gift")
        gp=catalog.get(str(gift_item["id"]))
        if gp is None or (gp.get("category") or "").strip().casefold()=="подарочная упаковка":
            raise Bad(400,"Invalid gift")
        normal["items"]=items=items[:-1]
    base,detail=_quote_before_first20_v1(normal,catalog,shop,False)
    def packaging(p):
        return (p.get("category") or "").strip().casefold()=="подарочная упаковка"
    if normal.get("set") is True:
        if any(sale_flag(catalog[str(i["id"])]) for i in items):
            raise Bad(400,"THREADS20 не суммируется со скидкой SALE в наборе")
        total=base*Decimal("0.8")
        main=total
    else:
        volume=sum(i["qty"] for i in items if not packaging(catalog[str(i["id"])]))
        def rate(p):
            raw=Decimal(str(p["price_per_ml"]))
            if packaging(p):return raw,raw
            if sale_flag(p) or (volume>=100 and raw==150):return Decimal(100),Decimal(100)
            return raw,(raw*Decimal("0.8")).quantize(Decimal("0.01"))
        saving=Decimal(0)
        main=Decimal(0)
        samples=False
        for i in items:
            p=catalog[str(i["id"])]
            regular,discounted=rate(p)
            saving+=(regular-discounted)*i["qty"]
            if not packaging(p):
                if i["qty"]==3:samples=True
                else:main+=discounted*i["qty"]
        total=base-saving
        if samples and not any(type(i.get("qty")) is int and i["qty"]>=10 and str(catalog.get(str(i.get("id")),{}).get("category") or "").strip().casefold()!="подарочная упаковка" for i in data.get("items",[]) if isinstance(i,dict)):
            raise Bad(400,"Пробники доступны вместе с ароматом от 10 мл")
    if total>=base or total<=0:
        raise Bad(400,"В корзине нет товаров, на которые действует THREADS20")
    if gift:
        if main<4500:
            if check_amount:raise Bad(400,"Комплимент доступен от 4 500 ₽ после скидки")
        else:detail+=f", {gp['name']}: 3 ml (комплимент, подарок, 0 ₽)"
    if check_amount:
        amount=data.get("amount")
        if type(amount) not in (int,float) or not Decimal(str(amount)).is_finite() or Decimal(str(amount))!=total:
            raise Bad(409,"Catalog price mismatch")
    return total,detail+f"; THREADS20: скидка {base-total} ₽, к оплате {total} ₽"

def quote(data,catalog,shop,check_amount=True):
    if data.get("promo")=="THREADS20":
        return _threads20_price_v1(data,catalog,shop,check_amount)
    return _quote_before_threads20_v1(data,catalog,shop,check_amount)
'''
    src=src.replace(old,old.replace('def quote(','def _quote_before_threads20_v1(',1)+'\n'+pricing,1)
if 'def _dispatch_before_threads20_v1(' not in src:
    node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name=='dispatch')
    old=ast.get_source_segment(src,node)
    helper=r'''
def _threads20_allowed_v1():
    mapping=globals().get("PROMOS")
    if not isinstance(mapping,dict):return False
    keys=[key for key in ("minina","by_minina") if key in mapping]
    if not keys or any(not isinstance(mapping[k],(tuple,list,set,frozenset)) for k in keys):return False
    for key in keys:
        v=mapping[key]
        if "THREADS20" not in v:
            mapping[key]=type(v)(list(v)+["THREADS20"])
    return True

def dispatch(data,header):
    action=data.get("action") if isinstance(data,dict) else None
    if isinstance(data,dict) and data.get("promo")=="THREADS20":
        if data.get("shop")!="minina" or action not in ("promo_quote","order","pwa_order_v1","pwa_pilot_order_v1"):
            raise Bad(400,"THREADS20 действует только в MININA")
        if not _threads20_allowed_v1():raise Bad(503,"Промокод пока недоступен")
    result=_dispatch_before_threads20_v1(data,header)
    if action=="config" and isinstance(result,dict):
        result=dict(result,threads20V1=data.get("shop")=="minina" and _threads20_allowed_v1())
    return result
'''
    src=src.replace(old,old.replace('def dispatch(','def _dispatch_before_threads20_v1(',1)+'\n'+helper,1)

# Run the actual discount engine against the existing validated basket pricing fixture.
_threads_node=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name=='_threads20_price_v1')
exec(compile(ast.Module(body=[_threads_node],type_ignores=[]),'threads20-price-tests','exec'),ns)
_threads=ns['_threads20_price_v1']
def _threads_data(items,amount,**kw):
    d=dict(items=[dict(id=k,qty=q) for k,q in items],method='pickup',set=False,amount=amount,promo='THREADS20')
    d.update(kw)
    return d
assert _threads(_threads_data([('a',10)],1200),catalog,'by_minina')[0]==1200
assert _threads(_threads_data([('b',10),('a',3)],1160),catalog,'minina')[0]==1160
assert _threads(_threads_data([('a',20)],2400),catalog,'minina')[0]==2400
assert _threads(_threads_data([('a',10),('a',10),('b',10)],3920,set=True,box='Красный',bottle='Белый'),catalog,'by_minina')[0]==3920
assert _threads(_threads_data([('a',40),('b',3)],4800,sampleGiftV3=True),catalog,'minina')[0]==4800
catalog['b']['_shop_sale']=True
assert _threads(_threads_data([('a',10),('b',10)],2200),catalog,'minina')[0]==2200
for d,shop in [(_threads_data([('b',10)],800),'minina'),(_threads_data([('a',10)],1000),'minina'),(_threads_data([('a',10)],1200),'gagarin'),(_threads_data([('a',100)],8000),'minina'),(_threads_data([('a',10),('b',3)],1440),'minina'),(_threads_data([('a',30),('b',3)],3600,sampleGiftV3=True),'minina')]:
    try:_threads(d,catalog,shop)
    except Bad:pass
    else:raise AssertionError('THREADS20 price or shop validation bypass')
catalog['b']['_shop_sale']=False
compile(src,'orders.py','exec')
print('THREADS20 pricing tests passed',file=sys.stderr)

sys.stdout.write(src) if sys.argv[2]=="/dev/stdout" else Path(sys.argv[2]).write_text(src)
