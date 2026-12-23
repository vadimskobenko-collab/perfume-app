#!/usr/bin/env bash
set -euo pipefail
[[ "$(id -u)" = 0 ]] || { echo "Run as root"; exit 1; }
conf=/etc/nginx/conf.d/perfume-crm-public.conf
auth=/opt/perfume-crm-orders/auth.py
base=/opt/perfume-aroma-preview
state=/var/lib/perfume-aroma-preview
[[ -f "$conf" && -f "$auth" ]]
systemctl is-active --quiet nginx
work=$(mktemp -d)
changed=0
cleanup(){
 if [[ "$changed" = 1 ]]; then
   cp -a "$work/nginx.original" "$conf"
   nginx -t && systemctl reload nginx || true
 fi
 rm -rf "$work"
}
trap cleanup EXIT
cp -a "$conf" "$work/nginx.original"
install -d -m 0755 "$base"
install -d -o nobody -g nogroup -m 0755 "$state" "$state/public"
# Extract only the existing public browser configuration; never load customer DB credentials.
python3 - "$auth" "$work/public-config.json" <<'PYCFG'
import ast,json,sys
from pathlib import Path
src=ast.parse(Path(sys.argv[1]).read_text())
cfg={}
for node in src.body:
    if isinstance(node,ast.Assign):
        for target in node.targets:
            if isinstance(target,ast.Name) and target.id in {"SUPABASE_URL","PUBLISHABLE_KEY"}:
                cfg[target.id]=ast.literal_eval(node.value)
assert cfg["SUPABASE_URL"]=="https://lsfvqgbcgykyyrdbgdtn.supabase.co"
key=cfg["PUBLISHABLE_KEY"]
if not key.startswith("sb_publishable_"):
    import base64
    parts=key.split(".")
    assert len(parts)==3
    payload=json.loads(base64.urlsafe_b64decode(parts[1]+"="*(-len(parts[1])%4)))
    assert payload.get("role")=="anon","Refusing non-public key"
Path(sys.argv[2]).write_text(json.dumps(cfg))
PYCFG
install -m 0644 "$work/public-config.json" "$base/public-config.json"
cat > "$work/generate.py" <<'PYGEN'
#!/usr/bin/env python3
"""Generate public fragrance link previews from active, public catalog records only."""
import html,json,re,os,tempfile
from pathlib import Path
from urllib.parse import quote,urlencode,urlsplit
from urllib.request import Request, build_opener, HTTPRedirectHandler

BASE=Path("/opt/perfume-aroma-preview")
OUT=Path("/var/lib/perfume-aroma-preview/public")
CFG=json.loads((BASE/"public-config.json").read_text())
URL=CFG["SUPABASE_URL"]
KEY=CFG["PUBLISHABLE_KEY"]
PUBLIC="https://perfume-crm.duckdns.org/aroma/"
STORES={
 "minina":("Perfume by Minina","https://vadimskobenko-collab.github.io/Perfume-by-Minina/","by_Minina_bot","#faf7f3","#30251f","#80563f"),
 "gagarin":("GAGARIN PARFUM","https://vadimskobenko-collab.github.io/perfume-app/","Gagarin_Parfum_bot","#1d1b18","#ffffff","#d5b77e"),
}
class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self,*a,**kw):
        raise RuntimeError("Unexpected redirect")
def fetch():
    rows=[]; seen=set(); opener=build_opener(NoRedirect())
    for offset in range(0,10000,100):
        q=urlencode({"select":"id,name,category,is_active,product_images(storage_path,sort_order)","is_active":"eq.true","order":"id.asc","limit":100,"offset":offset})
        req=Request(URL+"/rest/v1/products?"+q,headers={"apikey":KEY,"Accept":"application/json"})
        with opener.open(req,timeout=20) as r:
            raw=r.read(4000001)
        if len(raw)>4000000:raise RuntimeError("Catalog response too large")
        page=json.loads(raw)
        if not isinstance(page,list) or len(page)>100:raise RuntimeError("Invalid response")
        for p in page:
            if p.get("is_active") is not True:raise RuntimeError("Invalid active product")
            ident=str(p.get("id",""))
            if not re.fullmatch(r"[A-Za-z0-9_-]{1,80}",ident) or ident in seen:raise RuntimeError("Invalid or duplicate identifier")
            seen.add(ident);rows.append(p)
        if len(page)<100:
            if not rows:raise RuntimeError("Empty catalog: retaining last good pages")
            return rows
    raise RuntimeError("Catalog limit exceeded")
def image(p):
    for item in sorted(p.get("product_images") or [],key=lambda i:i.get("sort_order") or 0):
        path=item.get("storage_path")
        if not isinstance(path,str) or not path:continue
        parsed=urlsplit(path)
        if parsed.scheme=="https" and parsed.hostname and not parsed.username and not parsed.password:
            return path
        if not parsed.scheme and not parsed.netloc and not path.startswith("/") and ".." not in path.split("/"):
            return URL+"/storage/v1/object/public/product-images/"+quote(path,safe="/")
    return ""
def render(shop,p):
    brand,store,bot,bg,ink,accent=STORES[shop]
    ident=str(p["id"]);name=str(p.get("name") or "Аромат")[:250]
    photo=image(p);desc="Аромат из коллекции "+brand+". Откройте карточку, чтобы посмотреть описание и выбрать объём."
    canonical=PUBLIC+shop+"/"+quote(ident,safe="")+".html"
    direct=store+"?aroma="+quote(ident,safe="")
    telegram="https://t.me/"+bot+"?startapp=aroma_"+quote(ident,safe="")
    esc=lambda v:html.escape(str(v),quote=True)
    ogphoto='<meta property="og:image" content="'+esc(photo)+'"><meta property="og:image:alt" content="'+esc(name)+'"><meta name="twitter:card" content="summary_large_image">' if photo else '<meta name="twitter:card" content="summary">'
    picture='<img src="'+esc(photo)+'" alt="'+esc(name)+'" width="640" height="640">' if photo else ""
    return f"""<!doctype html><html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>{esc(name)} · {esc(brand)}</title><meta name="description" content="{esc(desc)}"><meta property="og:type" content="website"><meta property="og:site_name" content="{esc(brand)}"><meta property="og:title" content="{esc(name)} · {esc(brand)}"><meta property="og:description" content="{esc(desc)}"><meta property="og:url" content="{esc(canonical)}">{ogphoto}<link rel="canonical" href="{esc(canonical)}"><style> *{{box-sizing:border-box}}body{{margin:0;padding:24px;background:{bg};color:{ink};font:16px/1.5 system-ui,sans-serif}}main{{max-width:440px;margin:auto}}.brand{{font-weight:750;letter-spacing:2px;color:{accent};font-size:12px}}h1{{font:600 30px/1.2 Georgia,serif;margin:12px 0 20px;overflow-wrap:anywhere}}img{{display:block;width:100%;height:auto;max-height:430px;object-fit:contain;background:white;border-radius:20px}}a.button{{display:block;margin:14px 0;padding:14px;text-align:center;border-radius:12px;background:{accent};color:{'#1d1b18' if shop=='gagarin' else '#fff'};text-decoration:none;font-weight:700}}a.secondary{{display:block;color:{accent};text-align:center;padding:10px}}p{{font-size:14px}}</style></head><body><main><div class="brand">{esc(brand)}</div><h1>{esc(name)}</h1>{picture}<p>Откройте аромат в магазине, чтобы выбрать объём и оформить заказ.</p><a class="button" href="{esc(telegram)}">Открыть в Telegram</a><a class="secondary" href="{esc(direct)}">Посмотреть в браузере</a></main></body></html>"""
def atomic(path,text):
    path.parent.mkdir(parents=True,exist_ok=True)
    fd,tmp=tempfile.mkstemp(prefix=".tmp-",dir=path.parent)
    try:
        with os.fdopen(fd,"w",encoding="utf-8") as f:f.write(text)
        os.chmod(tmp,0o644);os.replace(tmp,path)
    finally:
        if os.path.exists(tmp):os.unlink(tmp)
def main():
    rows=fetch()
    manifest={"version":1,"gagarin":[],"minina":[]}
    for shop in STORES:
        for p in rows:
            ident=str(p["id"])
            atomic(OUT/shop/(ident+".html"),render(shop,p))
            manifest[shop].append(ident)
    atomic(OUT/"manifest.json",json.dumps(manifest,separators=(",",":")))
    for shop in STORES:
        keep=set(manifest[shop])
        for path in (OUT/shop).glob("*.html"):
            if path.stem not in keep:path.unlink()
    print("Public fragrance previews:",len(rows),"products per store")
if __name__=="__main__":main()
PYGEN
install -m 0644 "$work/generate.py" "$base/generate.py"
python3 -m py_compile "$base/generate.py"
# Generate first, then expose static public pages. No changes to the CRM process.
runuser -u nobody -- python3 "$base/generate.py"
python3 - "$conf" "$work/nginx.new" <<'PYNGINX'
from pathlib import Path
import sys
src=Path(sys.argv[1]).read_text()
marker="    location / { return 404; }"
if "# perfume-aroma-previews-v1" not in src:
    if src.count(marker)!=1:sys.exit("Unexpected Nginx routing; no changes made")
    src=src.replace(marker,"""    # perfume-aroma-previews-v1
    location ^~ /aroma/ {
        alias /var/lib/perfume-aroma-preview/public/;
        autoindex off;
        default_type text/html;
        charset utf-8;
        limit_except GET { deny all; }
        add_header Access-Control-Allow-Origin "https://vadimskobenko-collab.github.io" always;
        add_header Cache-Control "public, max-age=300" always;
        add_header X-Content-Type-Options nosniff always;
        add_header Content-Security-Policy "default-src 'none'; img-src https:; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'" always;
    }
"""+marker)
Path(sys.argv[2]).write_text(src)
PYNGINX
changed=1
install -m 0644 "$work/nginx.new" "$conf"
nginx -t
systemctl reload nginx
url=https://perfume-crm.duckdns.org/aroma
curl --noproxy '*' -fsS --max-time 10 --resolve perfume-crm.duckdns.org:443:127.0.0.1 -H 'Origin: https://vadimskobenko-collab.github.io' "$url/manifest.json" > "$work/manifest.json"
first=$(python3 - "$work/manifest.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1])); assert d["version"]==1 and d["minina"] and d["gagarin"]
print(d["minina"][0])
PY
)
curl --noproxy '*' -fsS --max-time 10 --resolve perfume-crm.duckdns.org:443:127.0.0.1 "$url/minina/$first.html" > "$work/test.html"
grep -q 'property="og:title"' "$work/test.html"
changed=0
cat > /etc/systemd/system/perfume-aroma-preview.service <<'UNIT'
[Unit]
Description=Generate public fragrance link previews
After=network-online.target
Wants=network-online.target
[Service]
Type=oneshot
User=nobody
Group=nogroup
ExecStart=/usr/bin/python3 /opt/perfume-aroma-preview/generate.py
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/lib/perfume-aroma-preview
UNIT
cat > /etc/systemd/system/perfume-aroma-preview.timer <<'UNIT'
[Unit]
Description=Refresh public fragrance link previews
[Timer]
OnCalendar=hourly
Persistent=true
RandomizedDelaySec=60
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now perfume-aroma-preview.timer
echo "AROMA SHARE PREVIEWS CONNECTED OK"
echo "Public catalog only; existing CRM and orders unchanged."
