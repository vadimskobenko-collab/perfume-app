#!/usr/bin/env python3
"""Read-only public verification of live CRM, without credentials or calls."""
import argparse
import json
import time
from urllib import request, error

BASE = "https://perfume-crm.duckdns.org"
SHOPS = ("gagarin", "minina")

class NoRedirect(request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise RuntimeError("Unexpected HTTP redirect")

def get_status(opener, path, body=None):
    data=None if body is None else json.dumps(body).encode("utf-8")
    headers={"Accept":"application/json","Content-Type":"application/json",
             "Origin":"https://vadimskobenko-collab.github.io"}
    req=request.Request(BASE+path,data=data,headers=headers)
    try:
        with opener.open(req,timeout=10) as res:
            status=res.status
            raw=res.read(32769)
            if len(raw)>32768:
                raise RuntimeError("Response too long")
            try:
                payload=json.loads(raw)
            except ValueError:
                payload=None
            return status,payload
    except error.HTTPError as exc:
        # Never output the remote response body.
        return exc.code,None

def check(opener):
    status,_=get_status(opener,"/health")
    if status!=200:
        return "Health HTTP "+str(status)
    for shop in SHOPS:
        status,body=get_status(opener,"/api",{"action":"config","shop":shop})
        if status!=200 or not isinstance(body,dict):
            return shop+" config HTTP "+str(status)
        if body.get("orders") is not True or body.get("samplesV1") is not True:
            return shop+" existing order capabilities missing"
        if body.get("blogerZeroTotalV1") is not True:
            return shop+" BLOGER zero-total policy not yet deployed"
        if body.get("orderCancelBeforeReadyV2") is not True:
            return shop+" order cancellation policy not yet deployed"
        if body.get("pwaCallAdminTestV1") is not True or body.get("pwaCallAdminDiagnosticsV2") is not True:
            return shop+" SMS.RU diagnostic not yet deployed"
        if body.get("pwaLoginPilotV1") is not True:
            return shop+" closed login pilot not yet deployed"
        if body.get("pwaPilotCheckoutV2") is not True:
            return shop+" closed checkout not yet deployed"
        if body.get("pwaPilotAccountIdV1") is not True:
            return shop+" scoped account preferences not yet deployed"
        if body.get("pwaActiveChallengeV2") is not True:
            return shop+" cross-shop login cooldown fix not yet deployed"
        if not all(body.get(k) is True for k in ("pwaCheckoutV1","pwaCallV1","pwaAccountV1","pwaStorageV1")):
            return shop+" public customer release not ready"
        if shop=="minina" and body.get("first20IosV1") is not True:
            return shop+" FIRST20 iOS not ready"
        if body.get("customerSyncV1") is not True:
            return shop+" customer sync storage or server not ready"
        for action in ("customer_sync_status_v1","customer_sync_read_v1","customer_sync_issue_v1"):
            status,_=get_status(opener,"/api",{"action":action,"shop":shop})
            if status not in (401,403):
                return shop+" unauthorized sync "+action+" HTTP "+str(status)
        for action in ("pwa_pilot_history_v1","pwa_pilot_order_v1","pwa_pilot_cancel_v1"):
            status,_=get_status(opener,"/api",{"action":action,"shop":shop})
            if status not in (401,403):
                return shop+" unauthorized pilot "+action+" HTTP "+str(status)
        if body.get("pwaServerV1") is not True:
            return shop+" customer account server not yet deployed"
        print(shop+" customer storage ready: "+str(body.get("pwaStorageV1") is True)+", schema owner required: "+str(body.get("pwaStorageSetupRequiredV1") is True),flush=True)
        # This is deliberately unauthenticated and never requests a call.
        status,_=get_status(opener,"/api",{"action":"pwa_call_admin_check_v1","shop":shop})
        if status not in (401,403):
            return shop+" diagnostic authorization check HTTP "+str(status)
    return None

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--attempts",type=int,default=1)
    parser.add_argument("--interval",type=int,default=15)
    args=parser.parse_args()
    opener=request.build_opener(NoRedirect())
    for i in range(args.attempts):
        try:
            reason=check(opener)
        except Exception as exc:
            reason="HTTPS verification failed: "+type(exc).__name__
        if reason is None:
            print("LIVE CRM VERIFIED: both shop configs, legacy order capabilities, protected SMS.RU diagnostic",flush=True)
            return
        print("Attempt "+str(i+1)+": "+reason,flush=True)
        if i+1<args.attempts:
            time.sleep(args.interval)
    raise SystemExit(1)

if __name__=="__main__":
    main()
