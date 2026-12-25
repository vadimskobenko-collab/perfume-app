import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from urllib.parse import parse_qs

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"crm-deploy"))
import setup_smsru
KEY="aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"

class Opener:
    def __init__(self,result):
        self.result=result
    def open(self,req,timeout):
        assert req.full_url=="https://sms.ru/auth/check"
        assert req.get_method()=="POST"
        assert parse_qs(req.data.decode())["api_id"]==[KEY]
        return io.BytesIO(json.dumps(self.result).encode())

class SetupTests(unittest.TestCase):
    def test_verify(self):
        setup_smsru.verify(KEY,Opener({"status":"OK","status_code":100}))
        with self.assertRaises(RuntimeError):
            setup_smsru.verify(KEY,Opener({"status":"ERROR","status_code":200}))
        with self.assertRaises(ValueError):
            setup_smsru.verify("bad")
    def test_secret_permissions_and_repeat(self):
        with tempfile.TemporaryDirectory() as d:
            config=Path(d)/"config"
            unit=Path(d)/"unit.d"
            setup_smsru.configure(KEY,config,unit)
            setup_smsru.configure(KEY,config,unit)
            self.assertEqual((config/"smsru.env").stat().st_mode & 0o777,0o600)
            self.assertEqual((config/"smsru.env").read_text(),"SMS_RU_API_ID="+KEY+"\n")
            self.assertNotIn(KEY,(unit/"90-smsru.conf").read_text())
            self.assertIn("EnvironmentFile=",(unit/"90-smsru.conf").read_text())
    def test_existing_unexpected_dropin_preserved(self):
        with tempfile.TemporaryDirectory() as d:
            config=Path(d)/"config"
            unit=Path(d)/"unit.d"
            unit.mkdir()
            (unit/"90-smsru.conf").write_text("custom")
            with self.assertRaises(RuntimeError):
                setup_smsru.configure(KEY,config,unit)
            self.assertEqual((unit/"90-smsru.conf").read_text(),"custom")
            self.assertFalse((config/"smsru.env").exists())
