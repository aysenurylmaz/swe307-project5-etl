# SWE 307 - Big Data Project 5: ETL with Apache NiFi, Hadoop HDFS & Apache Hive

Sakarya Üniversitesi **SWE 307 Büyük Veri** dersi 5. proje çalışmasıdır.  
İki farklı AWS EC2 sunucusunda çalışan **MongoDB** ve **MySQL** veritabanlarından verileri **Apache NiFi** ile çekip **JSON** formatına dönüştürerek lokal **Hadoop HDFS / Apache Hive (`big25`)** veri ambarına aktaran ve **HiveQL** ile analitik `JOIN` sorguları çalıştıran uçtan uca ETL sistemidir.

---

## Mimari Akış

```text
[AWS EC2-1: MongoDB :27017] ──► (Converter: NDJSON) ──┐
      big25.expense                                   │
                                                      ├──► [Lokal: Apache NiFi] ──► [HDFS] ──► [Hive: big25] ──► HiveQL Analiz
[AWS EC2-2: MySQL :3306]    ──► (Converter: NDJSON) ──┘        (JSON Lines)
      big25.emp, big25.dept
```

---

## Veri Seti (`data/`)

| Dosya | Kaynak Sunucu | Veritabanı / Tablo-Koleksiyon | Satır Sayısı | Notlar |
| :--- | :--- | :--- | :---: | :--- |
| `data/expense.csv` | AWS EC2-1 (MongoDB) | `big25.expense` | 176 | Virgül sonrası boşluklar temizlenerek yüklenir |
| `data/emp.csv` | AWS EC2-2 (MySQL) | `big25.emp` | 14 | `KING` satırındaki `\000` ve boş `comm` alanları temizlenir |
| `data/dept.csv` | AWS EC2-2 (MySQL) | `big25.dept` | 4 | 4 departman (`ACCOUNTING`, `RESEARCH`, `SALES`, `OPERATIONS`) |

---

## Klasör Yapısı (Geliştirildikçe Güncellenecek)

```text
project5/
├── data/               # Ham CSV veri setleri (dept.csv, emp.csv, expense.csv)
├── cloud/              # AWS EC2 kurulum ve veri yükleme betikleri (Faz 2)
├── hive/               # Hive kurulum, big25 JSON DDL ve analitik HiveQL sorguları (Faz 3 & 6)
├── nifi/               # NiFi kurulum betiği ve dışa aktarılmış pipeline JSON (Faz 4 & 5)
├── .env.example        # EC2 bağlantı şablonu (gerçek .env git'e eklenmez)
├── .gitignore
└── README.md
```

---

## Analitik Hedef Sorgular (HiveQL)

1. **Food veya Appliances harcamaları:** Hangi çalışan (isimle) `Food` veya `Appliances` için toplam ne kadar harcamış?
2. **En çok alışveriş yapan departman:** Hangi departman en fazla alışverişi yapmış?
3. **En çok harcama yapan kişi:** Toplamda en çok harcamayı kim yapmış?

---

## İlerleme Durumu

- [x] **Faz 1:** Repo iskeleti, `.gitignore` güvenliği ve veri setlerinin analizi
- [x] **Faz 2:** AWS EC2 (MongoDB + MySQL) kurulumu ve CSV verilerinin yüklenmesi
- [x] **Faz 3:** Lokal Apache Hive kurulumu ve `big25` JSON tablolarının oluşturulması
- [ ] **Faz 4:** Lokal Apache NiFi kurulumu
- [ ] **Faz 5:** NiFi ETL pipeline tasarımı (Extract → Convert to JSON → Load to HDFS/Hive)
- [ ] **Faz 6:** HiveQL `JOIN` analizleri ve doğrulama
