import io
import json
import sys
import unittest
from pathlib import Path
from urllib.parse import parse_qs

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "crm-deploy"))
from smsru_call import SmsRu, ProviderError, normalize_phone, NoRedirect

class FakeOpener:
    def __init__(self, data):
        self.data = data
        self.requests = []
    def open(self, req, timeout):
        self.requests.append(req)
        return io.BytesIO(json.dumps(self.data).encode())

def response(**kwargs):
    return {"status": "OK", "status_code": 100, **kwargs}

class ProviderTests(unittest.TestCase):
    def test_phone(self):
        self.assertEqual(normalize_phone("8 (999) 000-00-00"), "79990000000")
        for value in ("123", "+49123456789", "abc79990000000"):
            with self.assertRaises(ValueError):
                normalize_phone(value)
    def test_start(self):
        fake = FakeOpener(response(check_id="202650-1", call_phone="+78000000000", call_phone2="+74950000000"))
        result = SmsRu("mock-key", fake).start("+79990000000", "8.8.8.8")
        self.assertEqual(result["expires_in"], 300)
        self.assertEqual(result["backup_dial"], "+74950000000")
        req = fake.requests[0]
        self.assertEqual(req.full_url, "https://sms.ru/callcheck/add")
        self.assertEqual(req.get_method(), "POST")
        self.assertEqual(parse_qs(req.data.decode())["api_id"], ["mock-key"])
        self.assertEqual(parse_qs(req.data.decode())["ip"], ["8.8.8.8"])
        self.assertNotIn("mock-key", req.full_url)
    def test_no_backup(self):
        result = SmsRu("mock", FakeOpener(response(check_id="202650-2", call_phone="+78000000000"))).start("79990000000")
        self.assertIsNone(result["backup_dial"])
    def test_status(self):
        for code, expected in [(400, "pending"), ("401", "verified"), (402, "expired")]:
            fake = FakeOpener(response(check_status=code))
            self.assertEqual(SmsRu("mock", fake).status("202650-1"), expected)
            self.assertEqual(parse_qs(fake.requests[0].data.decode())["check_id"], ["202650-1"])
    def test_unknown_status_fails_closed(self):
        for data in [response(check_status=100), response(check_status="wrong"), {"status":"ERROR","status_code": 200, "check_status":401}]:
            with self.assertRaises(ProviderError):
                SmsRu("mock", FakeOpener(data)).status("202650-1")
    def test_invalid_dial_number(self):
        with self.assertRaises(ProviderError):
            SmsRu("mock", FakeOpener(response(check_id="202650-1", call_phone="javascript:bad"))).start("79990000000")
    def test_redirect(self):
        with self.assertRaises(ProviderError):
            NoRedirect().redirect_request(None,None,302,None,None,"https://other.invalid/")
    def test_missing_secret(self):
        with self.assertRaises(ProviderError):
            SmsRu("")
    def test_invalid_check_id(self):
        with self.assertRaises(ValueError):
            SmsRu("mock", FakeOpener({})).status("bad")

if __name__ == "__main__":
    unittest.main()
