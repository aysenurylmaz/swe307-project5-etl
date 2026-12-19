#!/usr/bin/env python3
"""
SWE 307 Project 5 - Apache NiFi 1.28.1 ETL Pipeline Builder (via NiFi REST API)

Builds the complete Figure 1 ETL flow inside Process Group 'SWE307_Big25_ETL':
  Row 1 (AWS EC2-1 MongoDB -> HDFS/Hive big25.expense):
    GetMongo_Expense -> Convert_Expense_To_NDJSON -> Set_Filename_Expense -> PutHDFS_Expense
  Row 2 (AWS EC2-2 MySQL -> HDFS/Hive big25.emp):
    ExecuteSQL_Emp   -> Convert_Emp_To_NDJSON     -> Set_Filename_Emp     -> PutHDFS_Emp
  Row 3 (AWS EC2-2 MySQL -> HDFS/Hive big25.dept):
    ExecuteSQL_Dept  -> Convert_Dept_To_NDJSON    -> Set_Filename_Dept    -> PutHDFS_Dept

Also supports:
  --run     : Enables services, runs the 3 source extractors once, waits until
              all 3 JSON files land in HDFS, then stops processors cleanly.
  --export  : Exports the Process Group flow definition to nifi/big25_etl_flow.json
              (with passwords automatically redacted for GitHub safety).
"""
import argparse
import json
import os
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


def load_dotenv(env_path: Path) -> None:
    if not env_path.exists():
        return
    for line in env_path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        os.environ.setdefault(k.strip(), v.strip())


class NiFiClient:
    def __init__(self, base_url: str, username: str, password: str):
        self.base_url = base_url.rstrip("/")
        self.ctx = ssl.create_default_context()
        self.ctx.check_hostname = False
        self.ctx.verify_mode = ssl.CERT_NONE
        self.token = self._login(username, password)

    def _login(self, username: str, password: str) -> str:
        data = urllib.parse.urlencode({"username": username, "password": password}).encode("utf-8")
        req = urllib.request.Request(
            f"{self.base_url}/nifi-api/access/token",
            data=data,
            headers={"Content-Type": "application/x-www-form-urlencoded"},
            method="POST",
        )
        with urllib.request.urlopen(req, context=self.ctx, timeout=20) as resp:
            return resp.read().decode("utf-8").strip()

    def req(self, method: str, path: str, body=None):
        headers = {"Authorization": f"Bearer {self.token}"}
        data = None
        if body is not None:
            data = json.dumps(body).encode("utf-8")
            headers["Content-Type"] = "application/json"
        r = urllib.request.Request(
            f"{self.base_url}{path}",
            data=data,
            headers=headers,
            method=method,
        )
        try:
            with urllib.request.urlopen(r, context=self.ctx, timeout=30) as resp:
                raw = resp.read().decode("utf-8")
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            err_body = e.read().decode("utf-8", errors="replace")
            raise RuntimeError(f"NiFi API {method} {path} failed ({e.code}): {err_body}") from e

    def create_pg(self, parent_id: str, name: str, x: float, y: float):
        return self.req(
            "POST",
            f"/nifi-api/process-groups/{parent_id}/process-groups",
            {
                "revision": {"version": 0},
                "component": {"name": name, "position": {"x": x, "y": y}},
            },
        )

    def delete_pg_if_exists(self, root_id: str, name: str):
        flow = self.req("GET", f"/nifi-api/flow/process-groups/{root_id}")
        for pg in flow["processGroupFlow"]["flow"]["processGroups"]:
            if pg["component"]["name"] == name:
                pg_id = pg["id"]
                print(f"Mevcut '{name}' Process Group temizleniyor ({pg_id})...")
                # Stop processors
                self.req("PUT", f"/nifi-api/flow/process-groups/{pg_id}", {"id": pg_id, "state": "STOPPED"})
                # Disable controller services
                self.req("PUT", f"/nifi-api/flow/process-groups/{pg_id}/controller-services", {"id": pg_id, "state": "DISABLED"})
                time.sleep(2)
                # Empty queues
                pg_flow = self.req("GET", f"/nifi-api/flow/process-groups/{pg_id}")
                for conn in pg_flow["processGroupFlow"]["flow"]["connections"]:
                    try:
                        self.req("POST", f"/nifi-api/flowfile-queues/{conn['id']}/drop-requests")
                    except Exception:
                        pass
                time.sleep(1)
                latest = self.req("GET", f"/nifi-api/process-groups/{pg_id}")
                ver = latest["revision"]["version"]
                self.req("DELETE", f"/nifi-api/process-groups/{pg_id}?version={ver}")

    def create_controller_service(self, pg_id: str, cs_type: str, name: str, properties: dict):
        created = self.req(
            "POST",
            f"/nifi-api/process-groups/{pg_id}/controller-services",
            {"revision": {"version": 0}, "component": {"type": cs_type, "name": name}},
        )
        cs_id = created["id"]
        ver = created["revision"]["version"]
        if properties:
            updated = self.req(
                "PUT",
                f"/nifi-api/controller-services/{cs_id}",
                {
                    "revision": {"version": ver},
                    "component": {"id": cs_id, "name": name, "properties": properties},
                },
            )
            return updated
        return created

    def enable_controller_service(self, cs_id: str):
        cs = self.req("GET", f"/nifi-api/controller-services/{cs_id}")
        ver = cs["revision"]["version"]
        self.req(
            "PUT",
            f"/nifi-api/controller-services/{cs_id}/run-status",
            {"revision": {"version": ver}, "state": "ENABLED"},
        )
        for _ in range(30):
            st = self.req("GET", f"/nifi-api/controller-services/{cs_id}")
            state = st["component"]["state"]
            if state == "ENABLED":
                return st
            time.sleep(0.5)
        raise RuntimeError(f"Controller service {cs_id} failed to reach ENABLED state")

    def create_processor(
        self,
        pg_id: str,
        proc_type: str,
        name: str,
        x: float,
        y: float,
        properties: dict,
        auto_terminate=None,
        scheduling_period: str = "0 sec",
    ):
        created = self.req(
            "POST",
            f"/nifi-api/process-groups/{pg_id}/processors",
            {
                "revision": {"version": 0},
                "component": {
                    "type": proc_type,
                    "name": name,
                    "position": {"x": x, "y": y},
                },
            },
        )
        proc_id = created["id"]
        ver = created["revision"]["version"]
        config = {
            "properties": properties,
            "schedulingPeriod": scheduling_period,
            "autoTerminatedRelationships": auto_terminate or [],
        }
        updated = self.req(
            "PUT",
            f"/nifi-api/processors/{proc_id}",
            {
                "revision": {"version": ver},
                "component": {"id": proc_id, "name": name, "config": config},
            },
        )
        return updated

    def connect(self, pg_id: str, src_id: str, dst_id: str, relationships: list):
        return self.req(
            "POST",
            f"/nifi-api/process-groups/{pg_id}/connections",
            {
                "revision": {"version": 0},
                "component": {
                    "source": {"id": src_id, "groupId": pg_id, "type": "PROCESSOR"},
                    "destination": {"id": dst_id, "groupId": pg_id, "type": "PROCESSOR"},
                    "selectedRelationships": relationships,
                },
            },
        )

    def set_processor_state(self, proc_id: str, state: str):
        p = self.req("GET", f"/nifi-api/processors/{proc_id}")
        ver = p["revision"]["version"]
        return self.req(
            "PUT",
            f"/nifi-api/processors/{proc_id}/run-status",
            {"revision": {"version": ver}, "state": state},
        )


def build_etl_flow(client: NiFiClient, cfg: dict):
    root = client.req("GET", "/nifi-api/flow/process-groups/root")
    root_id = root["processGroupFlow"]["id"]

    pg_name = "SWE307_Big25_ETL"
    client.delete_pg_if_exists(root_id, pg_name)
    pg = client.create_pg(root_id, pg_name, 300, 150)
    pg_id = pg["id"]
    print(f"Process Group olusturuldu: {pg_name} ({pg_id})")

    # 1. Controller Services
    mongo_uri = (
        f"mongodb://{urllib.parse.quote_plus(cfg['mongo_user'])}:"
        f"{urllib.parse.quote_plus(cfg['mongo_pass'])}@"
        f"{cfg['mongo_host']}:{cfg['mongo_port']}/{cfg['mongo_db']}?authSource={cfg['mongo_db']}"
    )
    mysql_url = (
        f"jdbc:mysql://{cfg['mysql_host']}:{cfg['mysql_port']}/{cfg['mysql_db']}"
        "?useSSL=false&allowPublicKeyRetrieval=true"
    )

    cs_mongo = client.create_controller_service(
        pg_id,
        "org.apache.nifi.mongodb.MongoDBControllerService",
        "Mongo_EC2_Client",
        {"mongo-uri": mongo_uri},
    )
    cs_mysql = client.create_controller_service(
        pg_id,
        "org.apache.nifi.dbcp.DBCPConnectionPool",
        "MySQL_EC2_Pool",
        {
            "Database Connection URL": mysql_url,
            "Database Driver Class Name": "com.mysql.cj.jdbc.Driver",
            "database-driver-locations": "/opt/nifi/drivers/mysql-connector-j-8.4.0.jar",
            "Database User": cfg["mysql_user"],
            "Password": cfg["mysql_pass"],
        },
    )
    cs_avro_reader = client.create_controller_service(
        pg_id,
        "org.apache.nifi.avro.AvroReader",
        "Avro_Reader",
        {},
    )
    cs_json_reader = client.create_controller_service(
        pg_id,
        "org.apache.nifi.json.JsonTreeReader",
        "Json_Tree_Reader",
        {},
    )
    cs_json_writer = client.create_controller_service(
        pg_id,
        "org.apache.nifi.json.JsonRecordSetWriter",
        "JSON_Lines_Writer",
        {
            "output-grouping": "output-oneline",
            "Pretty Print JSON": "false",
            "Schema Write Strategy": "no-schema",
        },
    )

    for cs in (cs_mongo, cs_mysql, cs_avro_reader, cs_json_reader, cs_json_writer):
        client.enable_controller_service(cs["id"])
        print(f"  Controller Service ENABLED: {cs['component']['name']}")

    hadoop_conf = "/usr/local/hadoop/etc/hadoop/core-site.xml,/usr/local/hadoop/etc/hadoop/hdfs-site.xml"

    # 2. Row 1: AWS EC2-1 MongoDB (big25.expense) -> Converter -> PutHDFS
    y1 = 80
    p_get_mongo = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.mongodb.GetMongo",
        "1a_GetMongo_Expense",
        50,
        y1,
        {
            "mongo-client-service": cs_mongo["id"],
            "Mongo Database Name": cfg["mongo_db"],
            "Mongo Collection Name": cfg["mongo_coll"],
            "Projection": '{"_id": 0}',
            "results-per-flowfile": "1000",
            "use-pretty-printing": "false",
            "json-type": "Standard",
        },
        auto_terminate=["original", "failure"],
        scheduling_period="3600 sec",
    )
    p_conv_exp = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.standard.ConvertRecord",
        "1b_Convert_Expense_To_NDJSON",
        500,
        y1,
        {
            "record-reader": cs_json_reader["id"],
            "record-writer": cs_json_writer["id"],
        },
        auto_terminate=["failure"],
    )
    p_attr_exp = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.attributes.UpdateAttribute",
        "1c_Set_Filename_Expense",
        950,
        y1,
        {"filename": "expense.json"},
    )
    p_hdfs_exp = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.hadoop.PutHDFS",
        "1d_PutHDFS_Expense",
        1400,
        y1,
        {
            "Hadoop Configuration Resources": hadoop_conf,
            "Directory": "/user/hive/warehouse/big25.db/expense",
            "Conflict Resolution Strategy": "replace",
        },
        auto_terminate=["success", "failure"],
    )
    client.connect(pg_id, p_get_mongo["id"], p_conv_exp["id"], ["success"])
    client.connect(pg_id, p_conv_exp["id"], p_attr_exp["id"], ["success"])
    client.connect(pg_id, p_attr_exp["id"], p_hdfs_exp["id"], ["success"])

    # 3. Row 2: AWS EC2-2 MySQL (big25.emp) -> Converter -> PutHDFS
    y2 = 340
    p_sql_emp = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.standard.ExecuteSQL",
        "2a_ExecuteSQL_Emp",
        50,
        y2,
        {
            "Database Connection Pooling Service": cs_mysql["id"],
            "SQL select query": "SELECT empno, ename, job, mgr, hiredate, sal, comm, deptno, img FROM emp",
        },
        auto_terminate=["failure"],
        scheduling_period="3600 sec",
    )
    p_conv_emp = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.standard.ConvertRecord",
        "2b_Convert_Emp_To_NDJSON",
        500,
        y2,
        {
            "record-reader": cs_avro_reader["id"],
            "record-writer": cs_json_writer["id"],
        },
        auto_terminate=["failure"],
    )
    p_attr_emp = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.attributes.UpdateAttribute",
        "2c_Set_Filename_Emp",
        950,
        y2,
        {"filename": "emp.json"},
    )
    p_hdfs_emp = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.hadoop.PutHDFS",
        "2d_PutHDFS_Emp",
        1400,
        y2,
        {
            "Hadoop Configuration Resources": hadoop_conf,
            "Directory": "/user/hive/warehouse/big25.db/emp",
            "Conflict Resolution Strategy": "replace",
        },
        auto_terminate=["success", "failure"],
    )
    client.connect(pg_id, p_sql_emp["id"], p_conv_emp["id"], ["success"])
    client.connect(pg_id, p_conv_emp["id"], p_attr_emp["id"], ["success"])
    client.connect(pg_id, p_attr_emp["id"], p_hdfs_emp["id"], ["success"])

    # 4. Row 3: AWS EC2-2 MySQL (big25.dept) -> Converter -> PutHDFS
    y3 = 600
    p_sql_dept = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.standard.ExecuteSQL",
        "3a_ExecuteSQL_Dept",
        50,
        y3,
        {
            "Database Connection Pooling Service": cs_mysql["id"],
            "SQL select query": "SELECT deptno, dname, loc FROM dept",
        },
        auto_terminate=["failure"],
        scheduling_period="3600 sec",
    )
    p_conv_dept = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.standard.ConvertRecord",
        "3b_Convert_Dept_To_NDJSON",
        500,
        y3,
        {
            "record-reader": cs_avro_reader["id"],
            "record-writer": cs_json_writer["id"],
        },
        auto_terminate=["failure"],
    )
    p_attr_dept = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.attributes.UpdateAttribute",
        "3c_Set_Filename_Dept",
        950,
        y3,
        {"filename": "dept.json"},
    )
    p_hdfs_dept = client.create_processor(
        pg_id,
        "org.apache.nifi.processors.hadoop.PutHDFS",
        "3d_PutHDFS_Dept",
        1400,
        y3,
        {
            "Hadoop Configuration Resources": hadoop_conf,
            "Directory": "/user/hive/warehouse/big25.db/dept",
            "Conflict Resolution Strategy": "replace",
        },
        auto_terminate=["success", "failure"],
    )
    client.connect(pg_id, p_sql_dept["id"], p_conv_dept["id"], ["success"])
    client.connect(pg_id, p_conv_dept["id"], p_attr_dept["id"], ["success"])
    client.connect(pg_id, p_attr_dept["id"], p_hdfs_dept["id"], ["success"])

    sources = [p_get_mongo, p_sql_emp, p_sql_dept]
    downstream = [
        p_conv_exp, p_attr_exp, p_hdfs_exp,
        p_conv_emp, p_attr_emp, p_hdfs_emp,
        p_conv_dept, p_attr_dept, p_hdfs_dept,
    ]

    # Wait briefly and validate all processors
    time.sleep(2)
    invalid = []
    for p in sources + downstream:
        info = client.req("GET", f"/nifi-api/processors/{p['id']}")
        status = info["component"]["validationStatus"]
        if status != "VALID":
            invalid.append((info["component"]["name"], info["component"].get("validationErrors", [])))
    if invalid:
        print("UYARI - Gecersiz (INVALID) processor'lar var:")
        for name, errs in invalid:
            print(f"  - {name}: {errs}")
    else:
        print("Tum 12 processor VALID durumda!")

    return pg_id, sources, downstream


def run_once_pipeline(client: NiFiClient, pg_id: str, sources: list, downstream: list):
    print("Downstream processor'lar (Converter + UpdateAttribute + PutHDFS) baslatiliyor...")
    for p in downstream:
        client.set_processor_state(p["id"], "RUNNING")

    print("3 kaynak processor (GetMongo_Expense, ExecuteSQL_Emp, ExecuteSQL_Dept) RUN_ONCE ile tetikleniyor...")
    for p in sources:
        client.set_processor_state(p["id"], "RUN_ONCE")

    # Wait until queues drain and PutHDFS processes flowfiles
    for sec in range(20):
        time.sleep(1.5)
        flow = client.req("GET", f"/nifi-api/flow/process-groups/{pg_id}")
        queued = sum(c["status"]["aggregateSnapshot"]["flowFilesQueued"] for c in flow["processGroupFlow"]["flow"]["connections"])
        put_counts = {
            p["component"]["name"]: p["status"]["aggregateSnapshot"]["flowFilesIn"]
            for p in flow["processGroupFlow"]["flow"]["processors"]
            if "PutHDFS" in p["component"]["name"]
        }
        if queued == 0 and all(v >= 1 for v in put_counts.values()):
            print(f"ETL aktarimi tamamlandi! PutHDFS giris sayilari: {put_counts}")
            break
    else:
        print(f"Bekleme suresi doldu. Son durum: queued={queued}, put_counts={put_counts}")

    print("Downstream processor'lar temizce durduruluyor (STOPPED)...")
    for p in downstream:
        client.set_processor_state(p["id"], "STOPPED")


def export_sanitized_flow(client: NiFiClient, pg_id: str, out_path: Path):
    data = client.req("GET", f"/nifi-api/process-groups/{pg_id}/download")
    # Redact any credentials / host IPs before saving for GitHub
    text = json.dumps(data, indent=2)
    for key in ("MONGO_PASS", "MYSQL_PASS", "MONGO_HOST", "MYSQL_HOST"):
        val = os.environ.get(key)
        if val:
            text = text.replace(val, f"<{key}>")
    out_path.write_text(text, encoding="utf-8")
    print(f"Flow tanimi (sifreler maskelenmis) kaydedildi: {out_path}")


def main():
    parser = argparse.ArgumentParser(description="Build & run SWE307 Project 5 NiFi ETL pipeline")
    parser.add_argument("--run", action="store_true", help="Trigger RUN_ONCE ETL extraction into HDFS")
    parser.add_argument("--export", action="store_true", help="Export sanitized flow JSON to nifi/big25_etl_flow.json")
    args = parser.parse_args()

    root_dir = Path(__file__).resolve().parent.parent
    load_dotenv(root_dir / ".env")

    cfg = {
        "mongo_host": os.environ["MONGO_HOST"],
        "mongo_port": os.environ.get("MONGO_PORT", "27017"),
        "mongo_db": os.environ.get("MONGO_DB", "big25"),
        "mongo_coll": os.environ.get("MONGO_COLLECTION", "expense"),
        "mongo_user": os.environ.get("MONGO_USER", "big25user"),
        "mongo_pass": os.environ["MONGO_PASS"],
        "mysql_host": os.environ["MYSQL_HOST"],
        "mysql_port": os.environ.get("MYSQL_PORT", "3306"),
        "mysql_db": os.environ.get("MYSQL_DB", "big25"),
        "mysql_user": os.environ.get("MYSQL_USER", "big25user"),
        "mysql_pass": os.environ["MYSQL_PASS"],
    }

    nifi_url = os.environ.get("NIFI_URL", "https://localhost:8443")
    nifi_user = os.environ.get("NIFI_USER", "admin")
    nifi_pass = os.environ.get("NIFI_PASS", "Big25NiFiPass2026")

    client = NiFiClient(nifi_url, nifi_user, nifi_pass)
    pg_id, sources, downstream = build_etl_flow(client, cfg)

    if args.run:
        run_once_pipeline(client, pg_id, sources, downstream)
    if args.export:
        export_sanitized_flow(client, pg_id, root_dir / "nifi" / "big25_etl_flow.json")


if __name__ == "__main__":
    main()
