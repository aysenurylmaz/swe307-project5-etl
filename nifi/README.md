# Faz 4 & 5: Apache NiFi 1.28.1 Kurulumu ve ETL Pipeline

Bu klasör, WSL Ubuntu üzerinde **Apache NiFi 1.28.1** kurulumunu (Java 17'ye sabitlenmiş kalıcı `systemd` servisi) ve buluttaki **MongoDB (EC2-1)** + **MySQL (EC2-2)** kaynaklarından lokal **HDFS / Hive (`big25`)** dizinlerine JSON Lines (NDJSON) veri aktaran ETL akışını içerir.

## Java Sürüm İzolasyonu
- **Hadoop 3.3.6 + Hive 4.0.1:** `Java 11` (`/usr/lib/jvm/java-11-openjdk-amd64`)
- **Apache NiFi 1.28.1:** `Java 17` (`/usr/lib/jvm/java-17-openjdk-amd64` — `nifi-env.sh` ve `nifi-big25.service` içinde sabit)

## 1. Kurulum (WSL Ubuntu içinde)
```bash
cd /mnt/c/Users/<KULLANICI>/OneDrive/Desktop/SWE307/project5/nifi
chmod +x install_nifi.sh
./install_nifi.sh
```

## 2. ETL Pipeline'ını Oluşturma ve Çalıştırma
`build_pipeline.py` script'i, NiFi REST API üzerinden `SWE307_Big25_ETL` Process Group'unu, 5 Controller Service'i ve 12 Processor'ı (Figure 1 mimarisi) otomatik kurar, tek seferlik (`RUN_ONCE`) çalıştırır ve şifreleri maskelenmiş akış tanımını `big25_etl_flow.json` olarak dışa aktarır:

```bash
python3 build_pipeline.py --run --export
```

### Pipeline Akışı (`SWE307_Big25_ETL`)
1. **AWS EC2-1 MongoDB (`big25.expense`) → HDFS:**
   `1a_GetMongo_Expense` → `1b_Convert_Expense_To_NDJSON` (`ConvertRecord`) → `1c_Set_Filename_Expense` (`expense.json`) → `1d_PutHDFS_Expense` (`/user/hive/warehouse/big25.db/expense`, `replace`)
2. **AWS EC2-2 MySQL (`big25.emp`) → HDFS:**
   `2a_ExecuteSQL_Emp` → `2b_Convert_Emp_To_NDJSON` (`ConvertRecord`) → `2c_Set_Filename_Emp` (`emp.json`) → `2d_PutHDFS_Emp` (`/user/hive/warehouse/big25.db/emp`, `replace`)
3. **AWS EC2-2 MySQL (`big25.dept`) → HDFS:**
   `3a_ExecuteSQL_Dept` → `3b_Convert_Dept_To_NDJSON` (`ConvertRecord`) → `3c_Set_Filename_Dept` (`dept.json`) → `3d_PutHDFS_Dept` (`/user/hive/warehouse/big25.db/dept`, `replace`)

## 3. Web Arayüzü & Yönetim Komutları
- **Not (WSL2):** Tarayıcıdan erişmeden önce arka planda en az 1 WSL Ubuntu terminali açık olmalıdır (aksi halde Windows WSL2'yi uykuya alır).
- **URL:** `https://localhost:8443/nifi` *(mutlaka `https://` ile)*
- **Giriş:** `admin` / `Big25NiFiPass2026`
- **Servis Yönetimi:**
  ```bash
  nifi-big25 status
  nifi-big25 start
  nifi-big25 stop
  ```
- **MySQL JDBC Sürücüsü:** `/opt/nifi/drivers/mysql-connector-j-8.4.0.jar`
- **Dışa Aktarılmış Akış Yedeği:** `big25_etl_flow.json` *(şifreler ve IP'ler `<...>` ile maskelenmiştir)*
