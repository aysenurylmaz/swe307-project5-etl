# SWE 307 - Big Data Project 5: ETL Pipeline (AWS MongoDB & MySQL -> Apache NiFi -> HDFS & Apache Hive)

Sakarya Üniversitesi **SWE 307 Büyük Veri** dersi 5. proje çalışmasıdır.  
İki farklı **AWS EC2** sunucusunda çalışan **MongoDB (NoSQL)** ve **MySQL (RDBMS)** veritabanlarındaki verileri **Apache NiFi** ile çekip **JSON (NDJSON)** formatına dönüştürerek lokal **Hadoop HDFS / Apache Hive (`big25`)** veri ambarına aktaran ve **HiveQL `JOIN`** sorguları ile analiz eden uçtan uca bir ETL sistemidir.

---

## Sistem Mimarisi

```mermaid
flowchart LR
    subgraph AWS["AWS Cloud (2 Ayri EC2 - Ubuntu 24.04)"]
        M[("EC2-1: MongoDB 8.0\nPort: 27017\nbig25.expense (176)")]
        S[("EC2-2: MySQL 8.0\nPort: 3306\nbig25.emp (14)\nbig25.dept (4)")]
    end

    subgraph LOCAL["Lokal WSL Ubuntu"]
        subgraph NIFI["Apache NiFi 1.28.1 (Java 17 - :8443)"]
            GM["1a_GetMongo_Expense\n-> 1b_ConvertRecord (NDJSON)"]
            GS["2a_ExecuteSQL_Emp / 3a_ExecuteSQL_Dept\n-> ConvertRecord (Avro -> NDJSON)"]
            PH["PutHDFS (replace)\nexpense.json / emp.json / dept.json"]
            GM --> PH
            GS --> PH
        end

        subgraph HADOOP["Hadoop 3.3.6 & Hive 4.0.1 (Java 11)"]
            HDFS[("Hadoop HDFS :9000\n/user/hive/warehouse/big25.db/\n• dept/dept.json (4)\n• emp/emp.json (14)\n• expense/expense.json (176)")]
            HIVE["Apache Hive 4.0.1\nDB: big25 (STORED AS JSONFILE)\nMetastore: Local MySQL"]
            HQL["HiveQL Analitik JOIN Sorgulari\n(hive-big25)"]
            HDFS --> HIVE --> HQL
        end
    end

    M -->|27017| GM
    S -->|3306| GS
    PH -->|JSON Lines| HDFS
```

---

## Teknoloji Yığını ve Görev Dağılımı

| Katman | Teknoloji | Konum | Port / Sürüm | Görevi |
| :--- | :--- | :--- | :---: | :--- |
| **Kaynak DB 1 (NoSQL)** | MongoDB 8.0 | AWS EC2-1 (`swe307-mongodb`) | `27017` | `big25.expense` koleksiyonu (`176` harcama kaydı) |
| **Kaynak DB 2 (RDBMS)** | MySQL 8.0 | AWS EC2-2 (`swe307-mysql`) | `3306` | `big25.dept` (`4` kayıt) ve `big25.emp` (`14` kayıt) |
| **ETL Motoru** | Apache NiFi 1.28.1 | Lokal WSL Ubuntu (Java 17) | `8443` | Buluttaki 2 DB'den veriyi çeker, NDJSON'a çevirir, `PutHDFS` ile yazar |
| **Dağıtık Depolama** | Hadoop HDFS 3.3.6 | Lokal WSL Ubuntu (Java 11) | `9000` | `/user/hive/warehouse/big25.db/{dept,emp,expense}` JSON dosyalarını tutar |
| **Veri Ambarı & Analiz** | Apache Hive 4.0.1 | Lokal WSL Ubuntu (Java 11) | `beeline` | `big25` JSON tabloları üzerinde `JOIN` ile analitik sorgular |

> **Java İzolasyonu Notu:** Hadoop 3.3.6 ve Hive 4.0.1 **Java 11**'e, Apache NiFi 1.28.1 ise **Java 17**'ye kendi servis/konfigürasyon dosyalarından (`hive-env.sh`, `nifi-env.sh`, `nifi-big25.service`) sabitlenmiştir; terminalde elle Java değiştirme gerekmez.

---

## Proje İlerleme Durumu (Tamamlandı)

| Faz | Kapsam | Durum | İlgili Klasör |
| :--- | :--- | :---: | :--- |
| **Faz 1** | Repo iskeleti, `.gitignore` güvenliği, veri seti analizi | **Tamamlandı** | [`data/`](data/), [`.env.example`](.env.example) |
| **Faz 2** | 2 AWS EC2 (MongoDB + MySQL) kurulumu & CSV yükleme + uzak erişim testi | **Tamamlandı** | [`cloud/`](cloud/) |
| **Faz 3** | WSL'de Apache Hive 4.0.1 + MySQL Metastore kurulumu & `big25` JSON tabloları | **Tamamlandı** | [`hive/`](hive/) |
| **Faz 4** | WSL'de Apache NiFi 1.28.1 kurulumu (Java 17 + `systemd` + JDBC + `localhost:8443`) | **Tamamlandı** | [`nifi/`](nifi/) |
| **Faz 5** | 12 Processor'lı NiFi ETL Pipeline (`GetMongo` / `ExecuteSQL` -> `ConvertRecord` -> `PutHDFS`) | **Tamamlandı** | [`nifi/`](nifi/) |
| **Faz 6** | HiveQL `JOIN` analitik sorguları & ham CSV ile birebir doğrulama | **Tamamlandı** | [`hive/`](hive/), [`scripts/`](scripts/) |

---

## Doğrulanmış HiveQL Analitik Sonuçları (`hive/analytics_queries.hql`)

### Tablo Satır Sayıları (`big25` — HDFS JSON)
- `big25.dept`: **4** satır
- `big25.emp`: **14** satır
- `big25.expense`: **176** satır

### 1) Food veya Appliances İçin Kim Ne Kadar Harcamış? (`emp` JOIN `expense`)
| empno | ename | Food | Appliances | Toplam (Food + Appliances) |
| :---: | :--- | ---: | ---: | ---: |
| 7839 | **KING** | 891.05 | 30721.35 | **31612.40** |
| 7844 | **TURNER** | 1367.95 | 19200.45 | **20568.40** |
| 7369 | **SMITH** | 692.35 | 13440.00 | **14132.35** |
| 7788 | **SCOTT** | 35.45 | 11520.90 | **11556.35** |
| 7521 | **WARD** | 665.45 | 10240.45 | **10905.90** |
| 7654 | **MARTIN** | 957.25 | 8960.00 | **9917.25** |
| 7934 | **MILLER** | 643.25 | 8321.35 | **8964.60** |
| 7900 | **JAMES** | 1071.80 | 7040.90 | **8112.70** |
| 7876 | **ADAMS** | 984.15 | 7040.90 | **8025.05** |
| 7566 | **JONES** | 1567.40 | 5760.45 | **7327.85** |
| 7782 | **CLARK** | 863.40 | 5760.45 | **6623.85** |
| 7698 | **BLAKE** | 746.50 | 4480.00 | **5226.50** |
| 7499 | **ALLEN** | 1273.60 | 0.00 | **1273.60** |
| 7902 | **FORD** | 994.70 | 0.00 | **994.70** |

### 2) En Çok Alışverişi Hangi Departman Yapmış? (`dept` JOIN `emp` JOIN `expense`)
| deptno | dname | Alışveriş Adedi | Toplam Harcama |
| :---: | :--- | :---: | ---: |
| **30** | **SALES** | **72** | **59629.35** |

### 3) Toplamda En Çok Harcamayı Kim Yapmış? (`emp` JOIN `dept` JOIN `expense`)
| empno | ename | dname | Alışveriş Adedi | Toplam Harcama |
| :---: | :--- | :--- | :---: | ---: |
| **7839** | **KING** | **ACCOUNTING** | **18** | **31942.40** |

---

## Sunum / Demo Günü Hızlı Çalıştırma Rehberi (WSL Ubuntu)

1. **WSL Ubuntu terminalini aç** *(tarayıcıdan NiFi'ya erişirken bu terminal açık kalsın ki WSL2 uykuya geçmesin)*:
   ```bash
   cd /mnt/c/Users/<KULLANICI>/OneDrive/Desktop/SWE307/project5
   bash scripts/status_project5.sh
   ```
2. **Tarayıcıda Apache NiFi arayüzünü aç:**
   - Adres: `https://localhost:8443/nifi` *(mutlaka `https://`)*
   - Giriş: `admin` / `Big25NiFiPass2026`
   - `SWE307_Big25_ETL` kutusuna çift tıklayıp 3 paralel ETL hattını (`MongoDB`, `MySQL emp`, `MySQL dept` -> `ConvertRecord` -> `PutHDFS`) canlı göster.
3. **ETL'i canlı tekrar tetiklemek istersen:**
   ```bash
   python3 nifi/build_pipeline.py --run
   ```
4. **HiveQL Analitik Sorgularını çalıştır:**
   ```bash
   hive-big25 -f hive/analytics_queries.hql
   ```

---

## Klasör Yapısı

```text
project5/
├── data/
│   ├── dept.csv                 # Departman verisi (4 kayıt)
│   ├── emp.csv                  # Çalışan verisi (14 kayıt)
│   └── expense.csv              # Harcama verisi (176 kayıt)
├── cloud/
│   ├── README.md                # AWS EC2 kurulum ve yükleme rehberi
│   ├── ec2_mongodb_setup.sh     # EC2-1 Ubuntu 24.04 MongoDB 8.0 + auth kurulumu
│   ├── ec2_mysql_setup.sh       # EC2-2 Ubuntu 24.04 MySQL 8.0 + big25 kurulumu
│   ├── load_mongodb.py          # expense.csv temizleyip EC2-1 MongoDB'ye yükler
│   └── load_mysql.py            # dept.csv & emp.csv temizleyip EC2-2 MySQL'e yükler
├── hive/
│   ├── README.md                # Hive kurulum ve beeline rehberi
│   ├── install_hive.sh          # WSL Hive 4.0.1 + MySQL Metastore + HDFS kurulumu
│   ├── create_big25.hql         # big25 veritabanı ve STORED AS JSONFILE tabloları
│   └── analytics_queries.hql    # 3 analitik JOIN sorgusu + satır sayısı doğrulaması
├── nifi/
│   ├── README.md                # NiFi kurulum ve ETL pipeline rehberi
│   ├── install_nifi.sh          # WSL NiFi 1.28.1 (Java 17 + systemd + JDBC)
│   ├── build_pipeline.py        # NiFi REST API ile ETL akışı kurucu & çalıştırıcı
│   └── big25_etl_flow.json      # Dışa aktarılmış NiFi akışı (şifreler maskeli)
├── scripts/
│   └── status_project5.sh       # Demo günü tek komutluk sistem kontrol betiği
├── .env.example                 # Bağlantı şablonu (gerçek .env ve .pem git'e eklenmez)
├── .gitignore
├── requirements.txt
└── README.md
```
