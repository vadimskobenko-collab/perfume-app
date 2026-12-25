#!/usr/bin/env python3
"""One-time root-only SMS.RU setup. No restart, no change to orders.py."""
import getpass
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from urllib import parse, request, error

class NoRedirect(request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise RuntimeError("Unexpected redirect")

def verify(key, opener=None):
    if not re.fullmatch(r"[A-Fa-f0-9]{8}(?:-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}", key):
        raise ValueError("Invalid API key format")
    opener = opener or request.build_opener(NoRedirect())
    req = request.Request("https://sms.ru/auth/check",
                          data=parse.urlencode({"api_id":key,"json":"1"}).encode("ascii"),
                          method="POST")
    try:
        with opener.open(req, timeout=15) as response:
            result = json.loads(response.read(16384))
    except error.HTTPError as exc:
        raise RuntimeError("SMS.RU HTTP status: "+str(exc.code)) from None
    except error.URLError as exc:
        raise RuntimeError("SMS.RU connection: "+type(exc.reason).__name__) from None
    except (TimeoutError, OSError) as exc:
        raise RuntimeError("SMS.RU network: "+type(exc).__name__) from None
    except (ValueError, UnicodeError):
        raise RuntimeError("SMS.RU returned non-JSON data") from None
    if not isinstance(result, dict):
        raise RuntimeError("SMS.RU returned an unexpected response")
    code=str(result.get("status_code",""))
    if result.get("status") != "OK" or code != "100":
        raise RuntimeError("SMS.RU API status: "+(code if re.fullmatch(r"[0-9]{3}",code) else "unknown"))

def atomic_write(path, data, mode):
    fd, temp = tempfile.mkstemp(prefix=".smsru-", dir=path.parent)
    try:
        with os.fdopen(fd,"w") as file:
            os.fchmod(file.fileno(),mode)
            file.write(data)
            file.flush()
            os.fsync(file.fileno())
        os.replace(temp,path)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)

def configure(key, config_dir, dropin_dir):
    config_dir.mkdir(mode=0o700,parents=True,exist_ok=True)
    dropin_dir.mkdir(mode=0o755,parents=True,exist_ok=True)
    env=config_dir/"smsru.env"
    dropin=dropin_dir/"90-smsru.conf"
    definition="[Service]\nEnvironmentFile="+str(env)+"\n"
    if dropin.exists() and dropin.read_text()!=definition:
        raise RuntimeError("Existing SMS.RU systemd settings differ; stopped without replacing them")
    atomic_write(env,"SMS_RU_API_ID="+key+"\n",0o600)
    atomic_write(dropin,definition,0o644)

def main():
    if os.geteuid()!=0:
        raise SystemExit("Run as root")
    service="perfume-crm-orders.service"
    if subprocess.run(["systemctl","is-active","--quiet",service]).returncode!=0:
        raise SystemExit("CRM service inactive; no changes made")
    key=getpass.getpass("SMS.RU API key: ").strip()
    try:
        verify(key)
    except (ValueError, RuntimeError) as exc:
        # Only locally constructed messages containing safe status codes or class names.
        raise SystemExit(str(exc)) from None
    print("SMS.RU API VERIFIED",flush=True)
    try:
        configure(key,Path("/etc/perfume-crm-orders"),Path("/etc/systemd/system/"+service+".d"))
        subprocess.run(["systemctl","daemon-reload"],check=True)
    except (RuntimeError, OSError, subprocess.CalledProcessError) as exc:
        raise SystemExit("Server configuration failed: "+type(exc).__name__) from None
    print("SMS.RU KEY VERIFIED AND STORED")
    print("CRM restart not requested. Authorization not enabled.")

if __name__=="__main__":
    main()
