# Faz 3: Lokal Apache Hive 4.0.1 & `big25` JSON Tabloları

Bu klasör, WSL Ubuntu üzerinde mevcut Hadoop 3.3.6 HDFS + lokal MySQL Metastore üzerine **Apache Hive 4.0.1** kurmak ve `big25` veritabanının JSON tablolarını oluşturmak için kullanılan dosyaları içerir.

## Java Sürüm İzolasyonu
- **Hadoop 3.3.6 + Apache Hive 4.0.1:** `Java 11` (`/usr/lib/jvm/java-11-openjdk-amd64`)
- `hive-env.sh` ve `/usr/local/bin/hive-big25` kısayolu `JAVA_HOME`'u otomatik olarak Java 11'e sabitler; bu sayede sistemdeki Java 17/25 ile çakışma yaşanmaz.

## Kurulum (WSL Ubuntu içinde)
```bash
cd /mnt/c/Users/<KULLANICI>/OneDrive/Desktop/SWE307/project5/hive
chmod +x install_hive.sh
./install_hive.sh
```

## Oluşturulan HDFS Dizinleri ve Hive Tabloları (`STORED AS JSONFILE`)
| Hive Tablosu | HDFS Hedef Dizini (NiFi `PutHDFS`) | Kaynak |
| :--- | :--- | :--- |
| `big25.dept` | `/user/hive/warehouse/big25.db/dept` | AWS EC2-2 MySQL |
| `big25.emp` | `/user/hive/warehouse/big25.db/emp` | AWS EC2-2 MySQL |
| `big25.expense` | `/user/hive/warehouse/big25.db/expense` | AWS EC2-1 MongoDB |

## Beeline'a Bağlanma ve Analitik Sorgular
```bash
# Etkileşimli HiveQL kabuğu
hive-big25

# Tüm analitik JOIN sorgularını tek komutla çalıştırma
hive-big25 -f analytics_queries.hql
```
