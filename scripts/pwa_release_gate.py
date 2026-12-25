#!/usr/bin/env python3
"""Read-only production launch gate. Never creates an order or initiates a call."""
import json
import sys
from pathlib import Path
from urllib import request,error

class NoRedirect(request.HTTPRedirectHandler):
    def redirect_request(self,req,fp,code,msg,headers,newurl):
        raise RuntimeError("Unexpected redirect")

BASE="https://perfume-crm.duckdns.org"
REQUIRED=("pwaServerV1","pwaStorageV1","pwaCallV1","pwaAccountV1","pwaCheckoutV1")
def evaluate(shop, body):
    if not isinstance(body,dict):
        return ["Invalid config"]
    missing=[key for key in ("orders","samplesV1",*REQUIRED) if body.get(key) is not True]
    if body.get("shop")!=shop:
        missing.append("explicit shop scope")
    if body.get("pwaPolicyVersion")!="pwa-phone-v1-20261225":
        missing.append("phone consent version")
    expected=BASE+"/policy/"+("by_minina" if shop=="minina" else "gagarin")
    if body.get("policy")!=expected:
        missing.append("shop policy URL")
    return missing

def fetch(opener,path,body=None):
    req=request.Request(BASE+path,
        data=json.dumps(body).encode("utf-8") if body is not None else None,
        headers={"Accept":"application/json","Content-Type":"application/json",
                 "Origin":"https://vadimskobenko-collab.github.io"})
    try:
        with opener.open(req,timeout=12) as res:
            raw=res.read(32769)
            if len(raw)>32768:
                raise RuntimeError("Oversized response")
            try:
                payload=json.loads(raw)
            except ValueError:
                payload=None
            return res.status,payload
    except error.HTTPError as exc:
        return exc.code,None

def check(shop,opener):
    blocked=[]
    status,_=fetch(opener,"/health")
    print("CRM health HTTP",status)
    if status!=200:
        return ["CRM health"]
    status,config=fetch(opener,"/api",{"action":"config","shop":shop})
    if status!=200:
        return ["CRM config HTTP "+str(status)]
    if isinstance(config,dict):
        print("Existing checkout:",config.get("orders") is True)
        print("Admin SMS.RU diagnostic:",config.get("pwaCallAdminTestV1") is True)
    blocked.extend(evaluate(shop,config))
    # Do NOT invoke pwa_call_start_v1 or any order-creation action, even with fake data.
    # An identity query without a session must be denied before public launch.
    if not blocked:
        status,_=fetch(opener,"/api",{"action":"pwa_identity_v1","shop":shop})
        if status not in (401,403):
            blocked.append("Unauthenticated identity HTTP "+str(status))
    return blocked

def main():
    shop=sys.argv[1]
    if shop not in ("gagarin","minina"):
        raise SystemExit("Unknown store")
    try:
        blocked=check(shop,request.build_opener(NoRedirect()))
    except Exception as exc:
        blocked=["CRM connection "+type(exc).__name__]
    if blocked:
        print("RELEASE BLOCKED for "+shop+": "+", ".join(blocked))
        return 1
    print("LIVE CAPABILITIES PASS for "+shop+"; actual iPhone call, full order, privacy and delivery acceptance still required")
    return 0
if __name__=="__main__":
    raise SystemExit(main())
