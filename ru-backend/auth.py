"""Server-side identity validation. No real credentials or customer data.
Run python3 auth.py for synthetic tests. Not wired to public API yet.
"""
import hashlib
import hmac
import json
import re
import time
from urllib.parse import parse_qsl, urlencode
from urllib.request import Request, build_opener, HTTPRedirectHandler
from urllib.error import HTTPError, URLError

SUPABASE_URL = "https://lsfvqgbcgykyyrdbgdtn.supabase.co"
ADMIN_ID = "790e859f-04ee-414c-8743-f32fa3c7f532"
# Public key already shipped in the storefront; never use service-role here.
PUBLISHABLE_KEY = "sb_publishable_S5pCoXPFy-du30YsyJljHA_AnrGP1cO"

class AuthError(Exception):
    pass

class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

def lookup_user(token):
    request = Request(SUPABASE_URL + "/auth/v1/user", headers={
        "apikey": PUBLISHABLE_KEY,
        "Authorization": "Bearer " + token,
        "Accept": "application/json",
    })
    try:
        with build_opener(NoRedirect()).open(request, timeout=5) as response:
            return json.loads(response.read(65536))
    except (HTTPError, URLError, OSError, ValueError):
        raise AuthError("Authentication unavailable or invalid") from None

def require_admin(header, *, lookup=lookup_user):
    if not isinstance(header, str):
        raise AuthError("Missing credentials")
    match = re.fullmatch(r"Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)", header)
    if not match or len(header) > 8192:
        raise AuthError("Invalid credentials")
    try:
        user = lookup(match[1])
    except Exception:
        raise AuthError("Authentication unavailable or invalid") from None
    if not isinstance(user, dict) or user.get("id") != ADMIN_ID or user.get("role") != "authenticated":
        raise AuthError("Admin access required")
    return ADMIN_ID

def telegram_user(init_data, bot_token, *, now=None, max_age=900):
    if not isinstance(init_data, str) or not 1 <= len(init_data) <= 16384:
        raise AuthError("Invalid Telegram data")
    if not isinstance(bot_token, str) or not bot_token:
        raise AuthError("Bot is not configured")
    try:
        pairs = parse_qsl(init_data, keep_blank_values=True, strict_parsing=True, max_num_fields=40, errors="strict")
        fields = dict(pairs)
        if len(pairs) != len(fields):
            raise AuthError("Duplicate Telegram field")
        actual = fields.pop("hash", "")
        if not re.fullmatch(r"[a-fA-F0-9]{64}", actual):
            raise AuthError("Invalid Telegram hash")
        check = "\n".join(f"{key}={value}" for key, value in sorted(fields.items()))
        secret = hmac.new(b"WebAppData", bot_token.encode(), hashlib.sha256).digest()
        expected = hmac.new(secret, check.encode(), hashlib.sha256).hexdigest()
        if not hmac.compare_digest(expected, actual.lower()):
            raise AuthError("Invalid Telegram signature")
        age = (time.time() if now is None else now) - int(fields["auth_date"])
        if age < -30 or age > max_age:
            raise AuthError("Telegram session expired")
        user = json.loads(fields["user"])
        if not isinstance(user, dict) or type(user.get("id")) is not int or not 0 < user["id"] < 2**63:
            raise AuthError("Invalid Telegram identity")
        return user["id"]
    except (KeyError, ValueError, UnicodeError, TypeError):
        raise AuthError("Invalid Telegram data") from None

if __name__ == "__main__":
    def reject(fn):
        try:
            fn()
        except AuthError:
            return
        raise AssertionError("Invalid credential was accepted")

    assert require_admin("Bearer aaa.bbb.ccc", lookup=lambda _: {"id":ADMIN_ID,"role":"authenticated"}) == ADMIN_ID
    reject(lambda: require_admin("Bearer aaa.bbb.ccc", lookup=lambda _: {"id":"another","role":"authenticated"}))
    reject(lambda: require_admin("Bearer aaa.bbb.ccc", lookup=lambda _: {"id":ADMIN_ID,"role":"anon"}))
    reject(lambda: require_admin(""))
    reject(lambda: require_admin("Bearer aaa.bbb.ccc", lookup=lambda _: None))
    print("Admin: allowlist / wrong user / anonymous / missing / invalid OK")

    fake_token = "test-token-not-a-real-bot"
    stamp = 1800000000
    fields = {"auth_date":str(stamp),"user":json.dumps({"id":12345},separators=(",",":"))}
    message = "\n".join(f"{k}={v}" for k,v in sorted(fields.items()))
    key = hmac.new(b"WebAppData",fake_token.encode(),hashlib.sha256).digest()
    fields["hash"] = hmac.new(key,message.encode(),hashlib.sha256).hexdigest()
    signed = urlencode(fields)
    assert telegram_user(signed,fake_token,now=stamp)==12345
    reject(lambda: telegram_user(signed,"different-bot",now=stamp))
    reject(lambda: telegram_user(signed.replace("12345","54321"),fake_token,now=stamp))
    reject(lambda: telegram_user(signed,fake_token,now=stamp+901))
    reject(lambda: telegram_user(signed,fake_token,now=stamp-31))
    reject(lambda: telegram_user(signed+"&auth_date=1",fake_token,now=stamp))
    print("Telegram: signed / wrong bot / modified / expired / future / duplicate OK")
    print("CRM AUTH UNIT TEST OK (synthetic only)")
