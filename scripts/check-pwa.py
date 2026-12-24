import json
from pathlib import Path
from html.parser import HTMLParser

root = Path(__file__).resolve().parents[1]
manifest = json.loads((root / "manifest.webmanifest").read_text())
assert manifest["scope"] == manifest["start_url"] == "./"
assert manifest["display"] == "standalone"
for icon in manifest["icons"]:
    assert (root / icon["src"]).is_file()

class Inspector(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = []
        self.manifest = False
    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if "id" in a:
            self.ids.append(a["id"])
        if tag == "link" and a.get("rel") == "manifest":
            self.manifest = a.get("href") == "./manifest.webmanifest"

for path, required in [
    ("index.html", ["pwaInstallLink", "pcOpen", "v2Nav"]),
    ("install.html", ["pwaIOS", "pwaAndroid", "pwaNativeInstall", "pwaCopy", "pwaCopyFallback"])
]:
    p = Inspector()
    p.feed((root / path).read_text())
    assert p.manifest, path
    for id in required:
        assert p.ids.count(id) == 1, (path, id)
assert (root / "offline.html").is_file()
print("Static PWA checks passed; physical-device testing still required.")

from PIL import Image
for size in (180,192,512):
    p=root / 'assets' / f'pwa-icon-{size}.png'
    with Image.open(p) as icon:
        assert icon.format == 'PNG' and icon.size == (size,size), p
for page in ('index.html','install.html'):
    assert 'href="./assets/pwa-icon-180.png"' in (root/page).read_text()
assert {i['sizes'] for i in manifest['icons']} == {'192x192','512x512'}
print('Committed home screen PNGs verified.')
