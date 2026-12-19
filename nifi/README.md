# Faz 4 & 5: Apache NiFi 1.28.1 Kurulumu ve ETL Pipeline

Bu klasör, WSL Ubuntu üzerinde **Apache NiFi 1.28.1** kurulumunu (Java 17'ye sabitlenmiş) ve buluttaki **MongoDB (EC2-1)** + **MySQL (EC2-2)** kaynaklarından lokal **HDFS / Hive (`big25`)** dizinlerine JSON Lines (NDJSON) veri aktaran ETL akışını içerir.

## Java Sürüm İzolasyonu
- **Hadoop 3.3.6 + Hive 4.0.1:** `Java 11` (`/usr/lib/jvm/java-11-openjdk-amd64`)
- **Apache NiFi 1.28.1:** `Java 17` (`/usr/lib/jvm/java-17-openjdk-amd64` — `nifi-env.sh` ve `/usr/local/bin/nifi-big25` içinde sabit)

## Kurulum (WSL Ubuntu içinde)
```bash
cd /mnt/c/Users/<KULLANICI>/OneDrive/Desktop/SWE307/project5/nifi
chmod +x install_nifi.sh
./install_nifi.sh
```

## Web Arayüzü & Yönetim Komutları
- **URL:** `https://localhost:8443/nifi` *(ilk açılışta kendi imzalı HTTPS sertifikası için tarayıcıda "Gelişmiş -> Devam Et" deyin)*
- **Varsayılan Giriş:** `admin` / `Big25NiFiPass2026`
- **Servis Yönetimi:**
  ```bash
  nifi-big25 status
  nifi-big25 start
  nifi-big25 stop
  ```
- **MySQL JDBC Sürücüsü:** `/opt/nifi/drivers/mysql-connector-j-8.4.0.jar`
