#!/usr/bin/env python3
"""Fixed VPS migration runner. GitHub supplies SQL data, never privileged executable code."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
from urllib import request

REPO="vadimskobenko-collab/perfume-app"
ROLE="crm_migrator"
DB="perfume_crm"
STATE=Path("/var/lib/perfume-crm-migrations")
BACKUPS=Path("/var/backups/perfume-crm")
SERVICE="perfume-crm-orders.service"
SELF="/usr/local/lib/perfume-crm-migrations/runner.py"
FILENAME=re.compile(r"^[0-9]{4}_[a-z0-9_]{1,60}\.sql$")
SHA=re.compile(r"^[0-9a-f]{40}$")
MAX_SQL=256*1024

class NoRedirect(request.HTTPRedirectHandler):
    def redirect_request(self,req,fp,code,msg,headers,newurl):
        raise RuntimeError("Unexpected redirect")

def fetch(url,limit):
    opener=request.build_opener(NoRedirect())
    req=request.Request(url,headers={"User-Agent":"perfume-crm-migrations/1","Accept":"application/json, text/plain"})
    with opener.open(req,timeout=20) as res:
        data=res.read(limit+1)
    if len(data)>limit:
        raise RuntimeError("Remote file exceeds size limit")
    return data

def validate_manifest(body):
    if not isinstance(body,dict) or set(body)!={"version","migrations"} or body["version"]!=1:
        raise ValueError("Invalid migration manifest")
    names=body["migrations"]
    if not isinstance(names,list) or not names or len(names)>200:
        raise ValueError("Invalid migration list")
    if any(not isinstance(n,str) or not FILENAME.fullmatch(n) for n in names):
        raise ValueError("Invalid migration filename")
    if len(set(names))!=len(names) or names!=sorted(names):
        raise ValueError("Migration list must be ordered and unique")
    if [int(n[:4]) for n in names]!=list(range(1,len(names)+1)):
        raise ValueError("Migration numbers must be contiguous")
    return names

def validate_payload(items):
    if not isinstance(items,list):
        raise ValueError("Invalid migration payload")
    names=validate_manifest({"version":1,"migrations":[i["name"] for i in items]})
    for i,name in zip(items,names):
        if set(i)!={"name","sha256","sql"} or not isinstance(i["sql"],str):
            raise ValueError("Invalid migration entry")
        data=i["sql"].encode("utf-8")
        if not data or len(data)>MAX_SQL or hashlib.sha256(data).hexdigest()!=i["sha256"]:
            raise ValueError("Migration checksum mismatch")
        if "\0" in i["sql"]:
            raise ValueError("Invalid SQL")
        # No psql meta-commands are interpreted by psycopg2. Transactions are
        # managed by the runner. This lint is not a security boundary.
        if re.search(r"(?im)^\s*(?:BEGIN|COMMIT|ROLLBACK|END|ABORT|SAVEPOINT|RELEASE|START\s+TRANSACTION|PREPARE\s+TRANSACTION)\s*(?:;|$)",i["sql"]):
            raise ValueError("Migration must not manage its own transaction")
    return items

def pending(items,applied):
    expected=[(i["name"],i["sha256"]) for i in items]
    if len(applied)>len(expected) or list(applied)!=expected[:len(applied)]:
        raise RuntimeError("Previously applied migration removed, changed or reordered")
    return items[len(applied):]

def worker(mode):
    # This process runs as crm_migrator, not root or postgres.
    import psycopg2
    from psycopg2 import extensions
    if os.geteuid()==0:
        raise RuntimeError("Refusing to execute migration as root")
    items=validate_payload(json.load(sys.stdin))
    with psycopg2.connect(dbname=DB,user=ROLE,connect_timeout=5,
                         options="-c lock_timeout=5s -c statement_timeout=60s -c idle_in_transaction_session_timeout=120s") as conn:
        with conn.cursor() as c:
            c.execute("""SELECT current_user,session_user,rolsuper,rolcreaterole,rolcreatedb,
                rolreplication,rolbypassrls FROM pg_roles WHERE rolname=current_user""")
            row=c.fetchone()
            if row!=(ROLE,ROLE,False,False,False,False,False):
                raise RuntimeError("Unsafe migration database role")
            c.execute("SELECT pg_advisory_xact_lock(81372120261226)")
            c.execute("SELECT name,sha256 FROM crm_migration_meta.applied ORDER BY name")
            todo=pending(items,c.fetchall())
            if mode=="plan":
                print(len(todo))
                return
            for i in todo:
                c.execute(i["sql"])
                if conn.get_transaction_status()!=extensions.TRANSACTION_STATUS_INTRANS:
                    raise RuntimeError("Migration broke transaction boundary")
                c.execute("INSERT INTO crm_migration_meta.applied(name,sha256) VALUES(%s,%s)",(i["name"],i["sha256"]))
            # SQL and ledger commit together. No query results or customer data
            # are returned to GitHub or printed by the worker.
    print("MIGRATIONS APPLIED")

def run_worker(mode,items):
    result=subprocess.run(["/usr/sbin/runuser","-u",ROLE,"--","/usr/bin/python3","-I",SELF,mode],
        input=json.dumps(items,ensure_ascii=False),text=True,capture_output=True,timeout=240)
    if result.returncode:
        # Database exceptions can include values; do not emit raw error text.
        raise RuntimeError("Restricted migration worker failed ("+str(result.returncode)+")")
    return result.stdout.strip()

def health():
    for _ in range(15):
        try:
            with request.urlopen("http://127.0.0.1:8768/health",timeout=3) as res:
                if res.status==200:
                    break
        except Exception:
            pass
        time.sleep(2)
    else:
        raise RuntimeError("CRM health check failed after migration")
    for shop in ("gagarin","minina"):
        req=request.Request("http://127.0.0.1:8768/api",
            data=json.dumps({"action":"config","shop":shop}).encode(),
            headers={"Content-Type":"application/json","Origin":"https://vadimskobenko-collab.github.io"})
        with request.urlopen(req,timeout=20) as res:
            data=json.loads(res.read(32768))
        if data.get("orders") is not True or data.get("samplesV1") is not True:
            raise RuntimeError("Existing checkout unavailable: "+shop)
        print(shop+" legacy checkout OK; PWA storage ready: "+str(data.get("pwaStorageV1") is True),flush=True)

def backup(sha):
    # Fixed local command with no SQL supplied to the privileged backup process.
    BACKUPS.mkdir(mode=0o700,parents=True,exist_ok=True)
    fd,path=tempfile.mkstemp(prefix="pre-migration-"+sha[:12]+"-",suffix=".dump",dir=BACKUPS)
    try:
        with os.fdopen(fd,"wb") as out:
            subprocess.run(["/usr/sbin/runuser","-u","postgres","--","/usr/bin/pg_dump","-Fc",DB],
                           stdout=out,stderr=subprocess.DEVNULL,check=True,timeout=300)
            out.flush()
            os.fsync(out.fileno())
        if Path(path).stat().st_size==0:
            raise RuntimeError("Empty backup")
    except BaseException:
        Path(path).unlink(missing_ok=True)
        raise
    print("CRM BACKUP OK",flush=True)

def supervisor():
    import fcntl
    if os.geteuid()!=0:
        raise RuntimeError("Supervisor requires root")
    os.umask(0o077)
    STATE.mkdir(mode=0o700,parents=True,exist_ok=True)
    with open(STATE/"lock","a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        sha=json.loads(fetch("https://api.github.com/repos/"+REPO+"/git/ref/heads/main",65536))["object"]["sha"]
        if not isinstance(sha,str) or not SHA.fullmatch(sha):
            raise RuntimeError("Invalid Git revision")
        failed=STATE/"failed-revision"
        marker=STATE/"reload-needed"
        if failed.exists() and failed.read_text().strip()==sha:
            print("Migration blocked for unchanged failed revision "+sha[:12],flush=True)
            return
        try:
            base="https://raw.githubusercontent.com/"+REPO+"/"+sha+"/crm-deploy/migrations/"
            names=validate_manifest(json.loads(fetch(base+"manifest.json",65536)))
            items=[]
            for name in names:
                data=fetch(base+name,MAX_SQL)
                items.append({"name":name,"sha256":hashlib.sha256(data).hexdigest(),"sql":data.decode("utf-8")})
            validate_payload(items)
            n=int(run_worker("plan",items))
            if n<0 or n>len(items):
                raise RuntimeError("Invalid migration plan")
            if n:
                print("Pending migrations: "+str(n)+" at "+sha[:12],flush=True)
                backup(sha)
                marker.touch()
                if run_worker("apply",items)!="MIGRATIONS APPLIED":
                    raise RuntimeError("Unexpected worker result")
            if marker.exists():
                subprocess.run(["/usr/bin/systemctl","restart",SERVICE],check=True,timeout=90)
                health()
                marker.unlink()
            if failed.exists():
                failed.unlink()
            print("CRM MIGRATIONS CURRENT — "+sha[:12],flush=True)
        except Exception:
            # Stop retrying an unchanged broken revision; new commits may fix it.
            failed.write_text(sha+"\n")
            raise

if __name__=="__main__":
    try:
        if len(sys.argv)==2 and sys.argv[1] in ("plan","apply"):
            worker(sys.argv[1])
        elif len(sys.argv)==1:
            supervisor()
        else:
            raise RuntimeError("Invalid runner mode")
    except Exception as exc:
        # Only safe local exception classes; no remote SQL values or credentials.
        print("CRM migration stopped: "+type(exc).__name__,file=sys.stderr)
        raise SystemExit(1)
