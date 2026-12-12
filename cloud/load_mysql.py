#!/usr/bin/env python3
"""
Loads data/dept.csv and data/emp.csv into AWS EC2-2 MySQL (big25.dept, big25.emp).
Cleans '\\000' in mgr and empty values in comm as SQL NULL.
"""
import csv
import os
import sys
from pathlib import Path

try:
    import mysql.connector
except ImportError:
    print("Hata: 'mysql-connector-python' kurulu degil. Kurmak icin: pip install mysql-connector-python")
    sys.exit(1)


def load_dotenv(env_path: Path) -> None:
    if not env_path.exists():
        return
    for line in env_path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        os.environ.setdefault(k.strip(), v.strip())


def parse_nullable_int(val: str):
    v = (val or "").strip()
    if not v or v == "\\000" or v.upper() == "NULL":
        return None
    return int(v)


def parse_nullable_float(val: str):
    v = (val or "").strip()
    if not v or v == "\\000" or v.upper() == "NULL":
        return None
    return float(v)


def main() -> None:
    root_dir = Path(__file__).resolve().parent.parent
    load_dotenv(root_dir / ".env")

    host = os.environ.get("MYSQL_HOST")
    port = int(os.environ.get("MYSQL_PORT", "3306"))
    db_name = os.environ.get("MYSQL_DB", "big25")
    user = os.environ.get("MYSQL_USER", "big25user")
    password = os.environ.get("MYSQL_PASS", "")

    if not host or host == "EC2_2_PUBLIC_IP":
        print("Hata: project5/.env dosyasinda MYSQL_HOST degerini guncelleyin.")
        sys.exit(1)

    print(f"Baglaniliyor: {host}:{port} -> {db_name} ...")
    conn = mysql.connector.connect(
        host=host,
        port=port,
        user=user,
        password=password,
        database=db_name,
        connection_timeout=10,
    )
    cur = conn.cursor()

    # Load dept.csv
    dept_path = root_dir / "data" / "dept.csv"
    with dept_path.open("r", encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            cur.execute(
                "REPLACE INTO dept (deptno, dname, loc) VALUES (%s, %s, %s)",
                (int(row["deptno"].strip()), row["dname"].strip(), row["loc"].strip()),
            )

    # Load emp.csv
    emp_path = root_dir / "data" / "emp.csv"
    with emp_path.open("r", encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            cur.execute(
                """
                REPLACE INTO emp (empno, ename, job, mgr, hiredate, sal, comm, deptno, img)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
                """,
                (
                    int(row["empno"].strip()),
                    row["ename"].strip(),
                    row["job"].strip(),
                    parse_nullable_int(row["mgr"]),
                    row["hiredate"].strip(),
                    float(row["sal"].strip()),
                    parse_nullable_float(row["comm"]),
                    int(row["deptno"].strip()),
                    row["img"].strip(),
                ),
            )

    conn.commit()

    cur.execute("SELECT COUNT(*) FROM dept")
    dept_cnt = cur.fetchone()[0]
    cur.execute("SELECT COUNT(*) FROM emp")
    emp_cnt = cur.fetchone()[0]

    print(f"Basarili! big25.dept: {dept_cnt} satir | big25.emp: {emp_cnt} satir")
    cur.close()
    conn.close()


if __name__ == "__main__":
    main()
