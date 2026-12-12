#!/usr/bin/env python3
"""
Loads data/expense.csv into AWS EC2-1 MongoDB (big25.expense).
Automatically trims leading/trailing whitespace from headers & values
and casts empno/count to int and payment to float.
"""
import csv
import os
import sys
from pathlib import Path
from urllib.parse import quote_plus

try:
    from pymongo import MongoClient
except ImportError:
    print("Hata: 'pymongo' kurulu degil. Kurmak icin: pip install pymongo")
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


def main() -> None:
    root_dir = Path(__file__).resolve().parent.parent
    load_dotenv(root_dir / ".env")

    host = os.environ.get("MONGO_HOST")
    port = int(os.environ.get("MONGO_PORT", "27017"))
    db_name = os.environ.get("MONGO_DB", "big25")
    coll_name = os.environ.get("MONGO_COLLECTION", "expense")
    user = os.environ.get("MONGO_USER", "big25user")
    password = os.environ.get("MONGO_PASS", "")

    if not host or host == "EC2_1_PUBLIC_IP":
        print("Hata: project5/.env dosyasinda MONGO_HOST degerini guncelleyin.")
        sys.exit(1)

    csv_path = root_dir / "data" / "expense.csv"
    docs = []
    with csv_path.open("r", encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            cleaned = {k.strip(): v.strip() for k, v in row.items() if k is not None}
            docs.append(
                {
                    "empno": int(cleaned["empno"]),
                    "date_time": cleaned["date_time"],
                    "description": cleaned["description"],
                    "type": cleaned["type"],
                    "count": int(cleaned["count"]),
                    "payment": float(cleaned["payment"]),
                }
            )

    if user and password:
        uri = f"mongodb://{quote_plus(user)}:{quote_plus(password)}@{host}:{port}/{db_name}?authSource={db_name}"
    else:
        uri = f"mongodb://{host}:{port}/{db_name}"

    print(f"Baglaniliyor: {host}:{port} -> {db_name}.{coll_name} ...")
    client = MongoClient(uri, serverSelectionTimeoutMS=10000)
    db = client[db_name]
    coll = db[coll_name]

    coll.delete_many({})
    result = coll.insert_many(docs)
    total = coll.count_documents({})
    sample = coll.find_one({}, {"_id": 0})

    print(f"Basarili! Eklenen kayit: {len(result.inserted_ids)} | Koleksiyon toplami: {total}")
    print(f"Ornek dokuman: {sample}")
    client.close()


if __name__ == "__main__":
    main()
