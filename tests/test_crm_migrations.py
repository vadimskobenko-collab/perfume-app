import hashlib
import importlib.util
import pathlib
import unittest
root=pathlib.Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("runner",root/"crm-deploy"/"migration-runner.py")
r=importlib.util.module_from_spec(spec);spec.loader.exec_module(r)
def item(name,sql="CREATE TABLE crm.example(id int);"):
    return dict(name=name,sql=sql,sha256=hashlib.sha256(sql.encode()).hexdigest())
class RunnerTests(unittest.TestCase):
    def test_real_manifest(self):
        import json
        folder=root/"crm-deploy"/"migrations"
        names=r.validate_manifest(json.loads((folder/"manifest.json").read_text()))
        entries=[item(n,(folder/n).read_text()) for n in names]
        self.assertEqual(len(r.validate_payload(entries)),len(entries))
        self.assertEqual(r.pending(entries,[]),entries)
        self.assertEqual(r.pending(entries,[(entries[0]["name"],entries[0]["sha256"])]),entries[1:])
        self.assertEqual(r.pending(entries,[(e["name"],e["sha256"]) for e in entries]),[])
    def test_path_escape_and_order(self):
        for names in (["../x.sql"],["0002_a.sql"],["0001_a.sql","0001_a.sql"],["0002_a.sql","0001_b.sql"]):
            with self.assertRaises(ValueError):
                r.validate_manifest(dict(version=1,migrations=names))
    def test_changed_migration_is_refused(self):
        a=item("0001_pwa.sql");b=item(a["name"],"SELECT 1;")
        with self.assertRaises(RuntimeError):
            r.pending([b],[(a["name"],a["sha256"])])
        with self.assertRaises(RuntimeError):
            r.pending([],[(a["name"],a["sha256"])])
    def test_hash_and_transaction_lint(self):
        a=item("0001_pwa.sql");a["sql"]="changed"
        with self.assertRaises(ValueError):
            r.validate_payload([a])
        with self.assertRaises(ValueError):
            r.validate_payload([item("0001_pwa.sql","BEGIN;\nSELECT 1;\nCOMMIT;")])
