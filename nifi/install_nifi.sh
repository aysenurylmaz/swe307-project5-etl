#!/bin/bash
# ==============================================================================
# SWE 307 Project 5 - Local WSL Ubuntu Apache NiFi 1.28.1 Setup Script
# - Pins NiFi to Java 17 (/usr/lib/jvm/java-17-openjdk-amd64)
# - Downloads Apache NiFi 1.28.1 to /opt/nifi
# - Configures Single-User login (admin / Big25NiFiPass2026) on https://localhost:8443/nifi
# - Places MySQL Connector/J 8.4.0 into /opt/nifi/drivers/
# - Starts NiFi and waits until HTTPS UI/API on port 8443 is ready
# ==============================================================================
set -euo pipefail

NIFI_VERSION="1.28.1"
NIFI_DIR="/opt/nifi"
JAVA17_HOME="/usr/lib/jvm/java-17-openjdk-amd64"
NIFI_USER="${1:-admin}"
NIFI_PASS="${2:-Big25NiFiPass2026}"
MYSQL_JAR_SRC="/usr/local/hive/lib/mysql-connector-j-8.4.0.jar"

echo "========================================================================"
echo "SWE 307 Project 5 - Apache NiFi ${NIFI_VERSION} Kurulumu (Java 17)"
echo "========================================================================"

if [ ! -d "$JAVA17_HOME" ]; then
  echo "HATA: Java 17 bulunamadi ($JAVA17_HOME). Kurmak icin: sudo apt install openjdk-17-jdk"
  exit 1
fi

# Ensure unzip & curl exist
if ! command -v unzip >/dev/null 2>&1; then
  sudo apt-get update -y >/dev/null
  sudo apt-get install -y unzip curl >/dev/null
fi

# 1. Download & extract Apache NiFi 1.28.1
if [ ! -x "${NIFI_DIR}/bin/nifi.sh" ]; then
  echo "[1/6] Apache NiFi ${NIFI_VERSION} indiriliyor (~1.5 GB)..."
  ZIP_FILE="/tmp/nifi-${NIFI_VERSION}-bin.zip"
  if [ ! -f "$ZIP_FILE" ]; then
    curl -fL "https://archive.apache.org/dist/nifi/${NIFI_VERSION}/nifi-${NIFI_VERSION}-bin.zip" -o "$ZIP_FILE"
  fi
  echo "      Arsiv cikariliyor -> ${NIFI_DIR} ..."
  sudo rm -rf "/opt/nifi-${NIFI_VERSION}" "$NIFI_DIR"
  sudo unzip -q "$ZIP_FILE" -d /opt/
  sudo mv "/opt/nifi-${NIFI_VERSION}" "$NIFI_DIR"
  sudo chown -R "$(whoami):$(whoami)" "$NIFI_DIR"
  rm -f "$ZIP_FILE"
else
  echo "[1/6] Apache NiFi zaten kurulu (${NIFI_DIR}), atlaniyor."
fi

# 2. Pin Java 17 & HADOOP_USER_NAME in nifi-env.sh
echo "[2/6] nifi-env.sh icinde JAVA_HOME Java 17 olarak sabitleniyor..."
if ! grep -q "JAVA_HOME=${JAVA17_HOME}" "${NIFI_DIR}/bin/nifi-env.sh"; then
  sed -i "1a export JAVA_HOME=${JAVA17_HOME}\nexport HADOOP_USER_NAME=hadoop" "${NIFI_DIR}/bin/nifi-env.sh"
fi

# Tune JVM heap for smooth WSL2 performance
sed -i 's/^java.arg.2=-Xms.*/java.arg.2=-Xms512m/' "${NIFI_DIR}/conf/bootstrap.conf"
sed -i 's/^java.arg.3=-Xmx.*/java.arg.3=-Xmx1024m/' "${NIFI_DIR}/conf/bootstrap.conf"

# 3. Copy MySQL Connector/J driver for DBCPConnectionPool
echo "[3/6] MySQL JDBC surucusu /opt/nifi/drivers/ altina kopyalaniyor..."
mkdir -p "${NIFI_DIR}/drivers"
if [ -f "$MYSQL_JAR_SRC" ]; then
  cp -f "$MYSQL_JAR_SRC" "${NIFI_DIR}/drivers/"
else
  curl -fL "https://repo1.maven.org/maven2/com/mysql/mysql-connector-j/8.4.0/mysql-connector-j-8.4.0.jar" \
    -o "${NIFI_DIR}/drivers/mysql-connector-j-8.4.0.jar"
fi

# 4. Configure HTTPS host/proxy and single-user credentials
echo "[4/6] nifi.properties ve giris bilgileri (localhost:8443) ayarlaniyor..."
sed -i 's/^nifi.web.https.host=.*/nifi.web.https.host=0.0.0.0/' "${NIFI_DIR}/conf/nifi.properties"
sed -i 's/^nifi.web.proxy.host=.*/nifi.web.proxy.host=localhost:8443,127.0.0.1:8443/' "${NIFI_DIR}/conf/nifi.properties"

export JAVA_HOME="$JAVA17_HOME"
"${NIFI_DIR}/bin/nifi.sh" set-single-user-credentials "$NIFI_USER" "$NIFI_PASS"

# 5. Create systemd service & convenient CLI helper '/usr/local/bin/nifi-big25'
echo "[5/6] Systemd servisi (nifi-big25.service) ve kisayol olusturuluyor..."
NIFI_OS_USER="$(whoami)"
sudo tee /etc/systemd/system/nifi-big25.service >/dev/null <<EOF
[Unit]
Description=Apache NiFi 1.28.1 (SWE307 Project 5)
After=network.target

[Service]
Type=simple
User=${NIFI_OS_USER}
Environment=JAVA_HOME=${JAVA17_HOME}
Environment=HADOOP_USER_NAME=hadoop
ExecStart=${NIFI_DIR}/bin/nifi.sh run
ExecStop=${NIFI_DIR}/bin/nifi.sh stop
Restart=on-failure
RestartSec=10
LimitNOFILE=50000

[Install]
WantedBy=multi-user.target
EOF

sudo tee /usr/local/bin/nifi-big25 >/dev/null <<EOF
#!/bin/bash
case "\${1:-status}" in
  start)   sudo systemctl start nifi-big25 ;;
  stop)    sudo systemctl stop nifi-big25 ;;
  restart) sudo systemctl restart nifi-big25 ;;
  status)  sudo systemctl --no-pager status nifi-big25 ;;
  *)       echo "Kullanim: nifi-big25 {start|stop|restart|status}" ;;
esac
EOF
sudo chmod +x /usr/local/bin/nifi-big25

# 6. Start NiFi via systemd and wait for HTTPS port 8443 to come online
echo "[6/6] Apache NiFi systemd uzerinden baslatiliyor (ilk acilis ~30-60 sn surebilir)..."
sudo systemctl daemon-reload
sudo systemctl enable nifi-big25 >/dev/null 2>&1 || true
sudo systemctl restart nifi-big25

for i in $(seq 1 45); do
  if curl -sk https://localhost:8443/nifi-api/access/config | grep -q '"config"'; then
    echo "      NiFi Web UI ve REST API hazir!"
    break
  fi
  sleep 2
done

if ! curl -sk https://localhost:8443/nifi-api/access/config | grep -q '"config"'; then
  echo "UYARI: NiFi henuz tam acilmadi. Loglari kontrol edin: tail -n 50 ${NIFI_DIR}/logs/nifi-app.log"
  exit 1
fi

echo "========================================================================"
echo "TAMAMLANDI! Apache NiFi ${NIFI_VERSION} calisiyor."
echo "Web Arayuzu : https://localhost:8443/nifi"
echo "Kullanici   : ${NIFI_USER}"
echo "Sifre       : ${NIFI_PASS}"
echo "JDBC Driver : ${NIFI_DIR}/drivers/mysql-connector-j-8.4.0.jar"
echo "Yonetim     : nifi-big25 status | start | stop"
echo "========================================================================"
