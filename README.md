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
        subgraph NIFI["Apache NiFi (Java 17 - :8443)"]
            GM["GetMongo\n+ JSON Converter"]
            GS["ExecuteSQLRecord\n+ JSON Writer"]
            PH["PutHDFS\n(NDJSON)"]
            GM --> PH
            GS --> PH
        end

        subgraph HADOOP["Hadoop 3.3.6 & Hive 4.0.1 (Java 11)"]
            HDFS[("Hadoop HDFS :9000\n/user/hive/warehouse/big25.db/\n• dept/\n• emp/\n• expense/")]
            HIVE["Apache Hive 4.0.1\nDB: big25 (STORED AS JSONFILE)\nMetastore: Local MySQL"]
            HQL["HiveQL Analitik JOIN Sorgulari\n(beeline / hive-big25)"]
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
| **ETL Motoru** | Apache NiFi | Lokal WSL Ubuntu (Java 17) | `8443` | Buluttaki 2 DB'den veriyi çeker, JSON Lines'a çevirir, `PutHDFS` ile yazar |
| **Dağıtık Depolama** | Hadoop HDFS | Lokal WSL Ubuntu (Java 11) | `9000` | `/user/hive/warehouse/big25.db/{dept,emp,expense}` JSON dosyalarını tutar |
| **Veri Ambarı & Analiz** | Apache Hive 4.0.1 | Lokal WSL Ubuntu (Java 11) | `beeline` | `big25` JSON tabloları üzerinde `JOIN` ile analitik sorgular |

> **Java İzolasyonu Notu:** Hadoop 3.3.6 ve Hive 4.0.1 **Java 11**'e, Apache NiFi ise **Java 17**'ye kendi konfigürasyon dosyalarından (`hive-env.sh`, `nifi-env.sh`) sabitlenir; terminalde elle Java değiştirme gerekmez.

---

## Veri Seti ve Temizleme Detayları (`data/`)

| Dosya | Hedef Kaynak | Satır | Veri Temizliği |
| :--- | :--- | :---: | :--- |
| `data/expense.csv` | EC2-1 MongoDB (`big25.expense`) | 176 | Virgülden sonraki fazla boşluklar (`" type"`, `" Food"` vb.) `load_mongodb.py` ile temizlenir; `empno`/`count` `int`, `payment` `float` olarak yüklenir |
| `data/emp.csv` | EC2-2 MySQL (`big25.emp`) | 14 | `KING` satırındaki `\000` (`mgr`) ve boş `comm` değerleri SQL `NULL` olarak yüklenir |
| `data/dept.csv` | EC2-2 MySQL (`big25.dept`) | 4 | 4 departman (`ACCOUNTING`, `RESEARCH`, `SALES`, `OPERATIONS`) |

---

## Proje İlerleme Durumu

| Faz | Kapsam | Durum | İlgili Klasör |
| :--- | :--- | :---: | :--- |
| **Faz 1** | Repo iskeleti, `.gitignore` güvenliği, veri seti analizi | **Tamamlandı** | [`data/`](data/), [`.env.example`](.env.example) |
| **Faz 2** | 2 AWS EC2 (MongoDB + MySQL) kurulumu & CSV yükleme + uzak erişim testi | **Tamamlandı** | [`cloud/`](cloud/) |
| **Faz 3** | WSL'de Apache Hive 4.0.1 + MySQL Metastore kurulumu & `big25` JSON tabloları | **Tamamlandı** | [`hive/`](hive/) |
| **Faz 4** | WSL'de Apache NiFi 1.28.1 kurulumu (Java 17 + JDBC + `localhost:8443`) | **Tamamlandı** | [`nifi/`](nifi/) |
| **Faz 5** | NiFi ETL Pipeline (`GetMongo` / `ExecuteSQL` -> Converter -> `PutHDFS`) | **Sırada** | [`nifi/`](nifi/) |
| **Faz 6** | HiveQL `JOIN` analitik sorguları & doğrulama raporu | Bekliyor | `hive/` *(eklenecek)* |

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
│   └── create_big25.hql         # big25 veritabanı ve STORED AS JSONFILE tabloları
├── .env.example                 # Bağlantı şablonu (gerçek .env ve .pem git'e eklenmez)
├── .gitignore
├── requirements.txt
└── README.md
```

---

## Hedef Analitik HiveQL Sorguları (Faz 6)

1. **Food veya Appliances harcamaları:** Hangi çalışan (isimle) `Food` veya `Appliances` için toplam ne kadar harcamış? (`emp` JOIN `expense`)
2. **En çok alışveriş yapan departman:** Hangi departman en fazla alışverişi yapmış? (`dept` JOIN `emp` JOIN `expense`)
3. **En çok harcama yapan kişi:** Toplamda en çok harcamayı kim yapmış? (`emp` JOIN `expense`)

---

## Güvenlik Notu (Grup Üyeleri İçin)
- AWS `.pem` anahtarı ve gerçek sunucu IP/şifrelerini tutan `.env` dosyası `.gitignore` ile korunmaktadır; repoya gönderilmez.
- Kendi makinenizde test etmek için `.env.example` dosyasını `.env` olarak kopyalayıp grup içinde paylaşılan EC2 bilgilerini girebilirsiniz.
