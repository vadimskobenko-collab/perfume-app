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
