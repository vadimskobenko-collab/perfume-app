"""Server-only SMS.RU call verification. Staging adapter, not an auth endpoint."""
import ipaddress
import json
import os
import re
from urllib import request, parse

class ProviderError(Exception):
    pass

class NoRedirect(request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise ProviderError("Unexpected provider redirect")

def normalize_phone(value):
    if not isinstance(value, str) or not re.fullmatch(r"[+\d ()-]+", value.strip(), re.ASCII):
        raise ValueError("Invalid telephone number")
    digits = re.sub(r"\D", "", value)
    if len(digits) == 11 and digits.startswith("8"):
        digits = "7" + digits[1:]
    if not re.fullmatch(r"7[0-9]{10}", digits):
        raise ValueError("Invalid telephone number")
    return digits

def _dial_number(value):
    if not isinstance(value, str) or not re.fullmatch(r"\+[1-9][0-9]{6,14}", value):
        raise ProviderError("Invalid provider dial number")
    return value

class SmsRu:
    def __init__(self, api_key=None, opener=None):
        self._key = api_key if api_key is not None else os.environ.get("SMS_RU_API_ID")
        if not self._key or not self._key.strip():
            raise ProviderError("SMS.RU is not configured")
        self._opener = opener or request.build_opener(NoRedirect())

    def _call(self, operation, **fields):
        if operation not in {"add", "status"}:
            raise ValueError("Invalid operation")
        data = parse.urlencode({"api_id": self._key, "json": "1", **fields}).encode("ascii")
        req = request.Request("https://sms.ru/callcheck/" + operation, data=data,
                              headers={"Accept": "application/json",
                                       "Content-Type": "application/x-www-form-urlencoded"},
                              method="POST")
        try:
            with self._opener.open(req, timeout=10) as response:
                raw = response.read(32769)
            if len(raw) > 32768:
                raise ValueError("Response too long")
            result = json.loads(raw)
        except Exception:
            # Never include provider body, key, request or telephone in errors/logs.
            raise ProviderError("SMS.RU unavailable or invalid response") from None
        if not isinstance(result, dict) or result.get("status") != "OK" or str(result.get("status_code")) != "100":
            raise ProviderError("SMS.RU rejected request")
        return result

    def start(self, phone, trusted_ip=None):
        fields = {"phone": normalize_phone(phone)}
        if trusted_ip:
            # Caller must derive this from trusted proxy metadata, not client JSON.
            try:
                ip = ipaddress.ip_address(trusted_ip)
                if ip.is_global:
                    fields["ip"] = str(ip)
            except ValueError:
                pass
        result = self._call("add", **fields)
        check_id = result.get("check_id")
        if not isinstance(check_id, str) or not re.fullmatch(r"[0-9]+-[0-9]+", check_id) or len(check_id) > 80:
            raise ProviderError("Invalid provider verification ID")
        main = _dial_number(result.get("call_phone"))
        backup = _dial_number(result["call_phone2"]) if result.get("call_phone2") else None
        # Keep check_id on server. Never authorize by provider HTML or client callback.
        return {"check_id": check_id, "dial": main, "backup_dial": backup, "expires_in": 300}

    def status(self, check_id):
        if not isinstance(check_id, str) or not re.fullmatch(r"[0-9]+-[0-9]+", check_id) or len(check_id) > 80:
            raise ValueError("Invalid verification ID")
        result = self._call("status", check_id=check_id)
        code = str(result.get("check_status"))
        if code not in {"400", "401", "402"}:
            raise ProviderError("Unknown verification status")
        return {"400": "pending", "401": "verified", "402": "expired"}[code]
