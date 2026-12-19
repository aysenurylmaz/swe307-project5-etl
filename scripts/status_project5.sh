#!/bin/bash
# ==============================================================================
# SWE 307 Project 5 - Demo & Health Check Script (WSL Ubuntu)
# Checks HDFS, MySQL Metastore, Apache NiFi (8443), HDFS JSON files, and Hive big25
# ==============================================================================
set -euo pipefail

export JAVA_HOME=/usr/lib/jvm/java-11-openjdk-amd64
export HADOOP_HOME=/usr/local/hadoop

echo "========================================================================"
echo "SWE 307 Project 5 - Sistem Durum Kontrolu"
echo "========================================================================"

echo "[1/4] Servis Durumlari:"
printf "  - Local MySQL (Metastore) : %s\n" "$(systemctl is-active mysql 2>/dev/null || echo inactive)"
printf "  - Apache NiFi (:8443)     : %s\n" "$(systemctl is-active nifi-big25 2>/dev/null || echo inactive)"
if jps 2>/dev/null | grep -q NameNode; then
  echo "  - Hadoop HDFS (:9000)     : active"
else
  echo "  - Hadoop HDFS (:9000)     : inactive (baslatiliyor...)"
  sudo su - hadoop -c "export JAVA_HOME=/usr/lib/jvm/java-11-openjdk-amd64; /usr/local/hadoop/sbin/start-dfs.sh >/dev/null 2>&1" || true
fi

echo ""
echo "[2/4] NiFi Web UI Kontrolu (https://localhost:8443/nifi):"
if curl -sk https://localhost:8443/nifi-api/access/config | grep -q '"config"'; then
  echo "  - NiFi HTTPS API          : READY (https://localhost:8443/nifi)"
else
  echo "  - NiFi HTTPS API          : starting... (birkaç saniye sonra tekrar deneyin)"
fi

echo ""
echo "[3/4] HDFS big25 JSON Dosyalari (/user/hive/warehouse/big25.db):"
${HADOOP_HOME}/bin/hdfs dfs -ls -R /user/hive/warehouse/big25.db 2>/dev/null | grep -E '\.json$' || echo "  (Henuz JSON dosyasi yok)"

echo ""
echo "[4/4] Hizli Demo Komutlari:"
echo "  - ETL Tekrar Calistir : python3 $(cd "$(dirname "$0")/.." && pwd)/nifi/build_pipeline.py --run"
echo "  - HiveQL Sorgulari    : hive-big25 -f $(cd "$(dirname "$0")/.." && pwd)/hive/analytics_queries.hql"
echo "  - Beeline Etkilesimli : hive-big25"
echo "========================================================================"
