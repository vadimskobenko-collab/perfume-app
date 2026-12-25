import tempfile
import unittest
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"crm-deploy"))
from pwa_call_sessions import CallSessions, LoginError, SESSION_TTL

class FakeProvider:
    def __init__(self):
        self.count=0
        self.polls=0
        self.answer="pending"
        self.fail=False
        self.repeat=False
    def start(self,phone,ip):
        self.count+=1
        if self.fail: raise RuntimeError("offline")
        return {"check_id":"202650-"+str(1 if self.repeat else self.count),
                "dial":"+78000000000","backup_dial":None}
    def status(self,check):
        self.polls+=1
        return self.answer

class Tests(unittest.TestCase):
    def setUp(self):
        self.dir=tempfile.TemporaryDirectory()
        self.now=100000
        self.provider=FakeProvider()
        self.auth=CallSessions(Path(self.dir.name)/"test.db",self.provider,lambda:self.now)
    def tearDown(self):
        self.dir.cleanup()
    def start(self,shop="gagarin",phone="79990000000",ip="192.0.2.1"):
        return self.auth.start(shop,phone,ip)
    def verify(self,shop="gagarin"):
        c=self.start(shop)
        self.now+=3
        self.provider.answer="verified"
        return c,self.auth.poll(shop,c["challenge"])
    def test_verified_session_only(self):
        c=self.start()
        self.assertNotIn("provider_id",c)
        self.assertEqual(self.auth.poll("gagarin",c["challenge"])["status"],"pending")
        self.assertEqual(self.provider.polls,0)
        self.now+=3
        self.assertEqual(self.auth.poll("gagarin",c["challenge"])["status"],"pending")
        self.provider.answer="verified"
        self.now+=3
        s=self.auth.poll("gagarin",c["challenge"])
        self.assertEqual(s["status"],"verified")
        self.assertEqual(self.auth.identity("gagarin",s["session_token"])["verified_phone"],"+79990000000")
        self.assertEqual(self.auth.poll("gagarin",c["challenge"])["status"],"expired")
        with self.assertRaises(LoginError):
            self.auth.identity("minina",s["session_token"])
        self.auth.revoke("minina",s["session_token"])
        self.auth.identity("gagarin",s["session_token"])
        self.auth.revoke("gagarin",s["session_token"])
        with self.assertRaises(LoginError):
            self.auth.identity("gagarin",s["session_token"])
    def test_expired_and_wrong_shop(self):
        c=self.start()
        with self.assertRaises(LoginError):
            self.auth.poll("minina",c["challenge"])
        self.provider.answer="verified"
        self.now+=301
        self.assertEqual(self.auth.poll("gagarin",c["challenge"])["status"],"expired")
        self.assertEqual(self.provider.polls,0)
    def test_one_pending_across_shops_and_failed_request(self):
        self.provider.fail=True
        with self.assertRaises(LoginError):
            self.start()
        self.provider.fail=False
        with self.assertRaises(LoginError):
            self.start("minina")
        self.assertEqual(self.provider.count,1)
        self.now+=301
        self.start("minina")
    def test_duplicate_provider_id_denied(self):
        self.provider.repeat=True
        self.start()
        self.now+=301
        with self.assertRaises(LoginError):
            self.start("minina")
    def test_session_expires_and_survives_reopen(self):
        _,s=self.verify("minina")
        reopened=CallSessions(Path(self.dir.name)/"test.db",self.provider,lambda:self.now)
        reopened.identity("minina",s["session_token"])
        self.now+=SESSION_TTL+1
        with self.assertRaises(LoginError):
            reopened.identity("minina",s["session_token"])
    def test_rate_limit(self):
        for i in range(20):
            self.start(phone="7999000"+str(i).zfill(4))
        with self.assertRaises(LoginError):
            self.start(phone="79991111111")
        self.assertEqual(self.provider.count,20)
    def test_db_private(self):
        self.assertEqual((Path(self.dir.name)/"test.db").stat().st_mode&0o777,0o600)
        with self.assertRaises(LoginError):
            self.auth.identity("gagarin","invalid")
