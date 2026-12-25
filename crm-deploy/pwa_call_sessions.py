"""Staging-only call login core. Not wired to the production CRM HTTP handler.

Use a dedicated private SQLite database shared by both shop handlers. The HTTP
adapter must supply a trusted IP, enforce HTTPS, request limits, consent,
anti-bot checks and origin policy; no account or order access is granted here.
"""
from contextlib import contextmanager
import hashlib
import ipaddress
from pathlib import Path
import re
import secrets
import sqlite3
import time

from smsru_call import normalize_phone

SHOPS = frozenset(("gagarin", "minina"))
TOKEN = re.compile(r"[A-Za-z0-9_-]{43}")
SESSION_TTL = 30 * 86400

class LoginError(Exception):
    """Safe error for translation into a generic user-facing response."""

def digest(token):
    return hashlib.sha256(token.encode("ascii")).hexdigest()

def token():
    return secrets.token_urlsafe(32)

def validate_shop(shop):
    if shop not in SHOPS:
        raise LoginError("Invalid shop")

def token_hash(value):
    if not isinstance(value, str) or not TOKEN.fullmatch(value):
        raise LoginError("Invalid token")
    return digest(value)

class CallSessions:
    def __init__(self, path, provider, clock=time.time):
        self.path = Path(path)
        self.provider = provider
        self.clock = clock
        # The deployment must create an owner-only directory and database.
        if not self.path.parent.is_dir() or self.path.parent.stat().st_mode & 0o077:
            raise LoginError("Private storage directory required")
        if self.path.is_symlink():
            raise LoginError("Unexpected database symlink")
        import os
        fd = os.open(self.path, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
        os.close(fd)
        if self.path.stat().st_mode & 0o077:
            raise LoginError("Private database required")
        with self.tx() as db:
            db.execute("""CREATE TABLE IF NOT EXISTS calls(
                id TEXT PRIMARY KEY, shop TEXT NOT NULL, phone TEXT NOT NULL,
                ip TEXT NOT NULL, created INTEGER NOT NULL, expires INTEGER NOT NULL,
                state TEXT NOT NULL, provider_id TEXT UNIQUE,
                next_poll INTEGER NOT NULL DEFAULT 0)""")
            db.execute("CREATE INDEX IF NOT EXISTS calls_phone_time ON calls(phone,created)")
            db.execute("CREATE INDEX IF NOT EXISTS calls_ip_time ON calls(ip,created)")
            db.execute("""CREATE TABLE IF NOT EXISTS sessions(
                id TEXT PRIMARY KEY, shop TEXT NOT NULL, phone TEXT NOT NULL,
                expires INTEGER NOT NULL, created INTEGER NOT NULL)""")

    @contextmanager
    def tx(self):
        db = sqlite3.connect(self.path, timeout=5, isolation_level=None)
        db.row_factory = sqlite3.Row
        try:
            db.execute("BEGIN IMMEDIATE")
            yield db
            db.commit()
        except BaseException:
            db.rollback()
            raise
        finally:
            db.close()

    def start(self, shop, phone, trusted_ip):
        validate_shop(shop)
        try:
            phone = normalize_phone(phone)
            ip = str(ipaddress.ip_address(trusted_ip))
        except (ValueError, TypeError):
            raise LoginError("Invalid login parameters") from None
        now = int(self.clock())
        challenge = token()
        key = digest(challenge)
        with self.tx() as db:
            # One request per phone across BOTH shops while the provider challenge
            # can still be active, even if a network response was lost.
            if db.execute("SELECT 1 FROM calls WHERE phone=? AND expires>? LIMIT 1",
                          (phone, now)).fetchone():
                raise LoginError("Verification already requested; wait before retrying")
            for column, value, limit in (("phone",phone,6),("ip",ip,20)):
                count = db.execute("SELECT count(*) FROM calls WHERE "+column+"=? AND created>?",
                                   (value, now-3600)).fetchone()[0]
                if count >= limit:
                    raise LoginError("Too many verification requests")
            if db.execute("SELECT count(*) FROM calls WHERE created>?",
                          (now-3600,)).fetchone()[0] >= 100:
                raise LoginError("Verification temporarily unavailable")
            db.execute("INSERT INTO calls(id,shop,phone,ip,created,expires,state) VALUES(?,?,?,?,?,?,?)",
                       (key,shop,phone,ip,now,now+300,"starting"))
        try:
            result = self.provider.start(phone, ip)
            provider_id = result["check_id"]
            dial = result["dial"]
            backup = result.get("backup_dial")
            if (not isinstance(provider_id,str) or not re.fullmatch(r"[0-9]+-[0-9]+",provider_id)
                or len(provider_id)>80 or not isinstance(dial,str)
                or not re.fullmatch(r"\+[1-9][0-9]{6,14}",dial)
                or (backup is not None and (not isinstance(backup,str)
                    or not re.fullmatch(r"\+[1-9][0-9]{6,14}",backup)))):
                raise LoginError("Invalid provider response")
            now2=int(self.clock())
            expires=now+300
            if now2>=expires:
                raise LoginError("Verification expired")
            with self.tx() as db:
                db.execute("UPDATE calls SET provider_id=?,state='pending',next_poll=? WHERE id=? AND state='starting'",
                           (provider_id,now2+3,key))
        except Exception:
            # Retain reservation until original expiry; do not retry create.
            with self.tx() as db:
                db.execute("UPDATE calls SET state='failed' WHERE id=? AND state='starting'", (key,))
            raise LoginError("Verification temporarily unavailable") from None
        return dict(shop=shop,status="pending",challenge=challenge,dial=dial,
                    backup_dial=backup,expires_in=expires-now2)

    def poll(self, shop, challenge):
        validate_shop(shop)
        key = token_hash(challenge)
        now=int(self.clock())
        with self.tx() as db:
            row=db.execute("SELECT * FROM calls WHERE id=? AND shop=?", (key,shop)).fetchone()
            if row is None:
                raise LoginError("Unknown verification")
            if row["expires"]<=now or row["state"]!="pending":
                return dict(shop=shop,status="expired")
            if row["next_poll"]>now:
                return dict(shop=shop,status="pending")
            # Lease prevents overlapping provider requests. Provider timeout is 10s.
            db.execute("UPDATE calls SET next_poll=? WHERE id=?", (now+12,key))
            provider_id=row["provider_id"]
        try:
            status=self.provider.status(provider_id)
        except Exception:
            raise LoginError("Verification status temporarily unavailable") from None
        with self.tx() as db:
            now=int(self.clock())
            row=db.execute("SELECT * FROM calls WHERE id=? AND shop=?",(key,shop)).fetchone()
            if row is None or row["state"]!="pending" or row["expires"]<=now:
                return dict(shop=shop,status="expired")
            if status=="pending":
                db.execute("UPDATE calls SET next_poll=? WHERE id=?", (now+3,key))
                return dict(shop=shop,status="pending")
            if status=="expired":
                db.execute("UPDATE calls SET state='expired' WHERE id=?",(key,))
                return dict(shop=shop,status="expired")
            if status!="verified":
                raise LoginError("Unexpected verification status")
            session=token()
            db.execute("INSERT INTO sessions(id,shop,phone,expires,created) VALUES(?,?,?,?,?)",
                       (digest(session),shop,row["phone"],now+SESSION_TTL,now))
            db.execute("UPDATE calls SET state='consumed' WHERE id=?",(key,))
            return dict(shop=shop,status="verified",session_token=session)

    def identity(self, shop, session):
        validate_shop(shop)
        key=token_hash(session)
        with self.tx() as db:
            row=db.execute("SELECT phone FROM sessions WHERE id=? AND shop=? AND expires>?",
                           (key,shop,int(self.clock()))).fetchone()
            if row is None:
                raise LoginError("Invalid session")
            # Verified phone only; never auto-link Telegram accounts or orders.
            return dict(shop=shop,verified_phone="+"+row["phone"])

    def revoke(self, shop, session):
        validate_shop(shop)
        with self.tx() as db:
            db.execute("DELETE FROM sessions WHERE id=? AND shop=?", (token_hash(session),shop))
