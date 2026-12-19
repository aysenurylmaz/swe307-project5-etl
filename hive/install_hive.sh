#!/bin/bash
# ==============================================================================
# SWE 307 Project 5 - Local WSL Ubuntu Apache Hive 4.0.1 Setup Script
# - Pins Hive & Hadoop to Java 11 (/usr/lib/jvm/java-11-openjdk-amd64)
# - Downloads Apache Hive 4.0.1 + MySQL Connector/J 8.4.0
# - Configures MySQL Metastore (metastore_db) matching W12 lecture slides
# - Starts Hadoop HDFS and prepares /user/hive/warehouse/big25.db/{dept,emp,expense}
# - Initializes metastore schema and creates big25 JSON tables
# ==============================================================================
set -euo pipefail

HIVE_VERSION="4.0.1"
HIVE_DIR="/usr/local/hive"
HADOOP_DIR="/usr/local/hadoop"
JAVA11_HOME="/usr/lib/jvm/java-11-openjdk-amd64"
MYSQL_CONNECTOR_VER="8.4.0"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "========================================================================"
echo "SWE 307 Project 5 - Apache Hive ${HIVE_VERSION} Kurulumu"
echo "========================================================================"

if [ ! -d "$JAVA11_HOME" ]; then
  echo "HATA: Java 11 bulunamadi ($JAVA11_HOME). Kurmak icin: sudo apt install openjdk-11-jdk"
  exit 1
fi

export JAVA_HOME="$JAVA11_HOME"
export HADOOP_HOME="$HADOOP_DIR"
export HIVE_HOME="$HIVE_DIR"
export PATH="$JAVA_HOME/bin:$HIVE_HOME/bin:$HADOOP_HOME/bin:$PATH"

# 1. Download & extract Apache Hive 4.0.1
if [ ! -d "$HIVE_DIR/bin" ]; then
  echo "[1/6] Apache Hive ${HIVE_VERSION} indiriliyor..."
  TARBALL="/tmp/apache-hive-${HIVE_VERSION}-bin.tar.gz"
  if [ ! -f "$TARBALL" ]; then
    curl -fL "https://archive.apache.org/dist/hive/hive-${HIVE_VERSION}/apache-hive-${HIVE_VERSION}-bin.tar.gz" -o "$TARBALL"
  fi
  echo "      Arsiv cikariliyor -> ${HIVE_DIR} ..."
  sudo tar -xzf "$TARBALL" -C /usr/local/
  sudo mv "/usr/local/apache-hive-${HIVE_VERSION}-bin" "$HIVE_DIR"
  sudo chown -R "$(whoami):$(whoami)" "$HIVE_DIR"
else
  echo "[1/6] Apache Hive zaten kurulu (${HIVE_DIR}), atlaniyor."
fi

# 2. Download MySQL Connector/J for Hive Metastore
JAR_PATH="${HIVE_DIR}/lib/mysql-connector-j-${MYSQL_CONNECTOR_VER}.jar"
if [ ! -f "$JAR_PATH" ]; then
  echo "[2/6] MySQL Connector/J ${MYSQL_CONNECTOR_VER} indiriliyor..."
  curl -fL "https://repo1.maven.org/maven2/com/mysql/mysql-connector-j/${MYSQL_CONNECTOR_VER}/mysql-connector-j-${MYSQL_CONNECTOR_VER}.jar" -o "$JAR_PATH"
else
  echo "[2/6] MySQL Connector/J zaten mevcut."
fi

# 3. Configure hive-env.sh and hive-site.xml
echo "[3/6] hive-env.sh ve hive-site.xml yapilandiriliyor..."
cat > "${HIVE_DIR}/conf/hive-env.sh" <<EOF
export JAVA_HOME=${JAVA11_HOME}
export HADOOP_HOME=${HADOOP_DIR}
export HIVE_CONF_DIR=${HIVE_DIR}/conf
EOF

cat > "${HIVE_DIR}/conf/hive-site.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8" standalone="no"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>javax.jdo.option.ConnectionURL</name>
    <value>jdbc:mysql://localhost:3306/metastore_db?createDatabaseIfNotExist=true&amp;useSSL=false&amp;allowPublicKeyRetrieval=true</value>
  </property>
  <property>
    <name>javax.jdo.option.ConnectionDriverName</name>
    <value>com.mysql.cj.jdbc.Driver</value>
  </property>
  <property>
    <name>javax.jdo.option.ConnectionUserName</name>
    <value>root</value>
  </property>
  <property>
    <name>javax.jdo.option.ConnectionPassword</name>
    <value>mysql</value>
  </property>
  <property>
    <name>hive.metastore.warehouse.dir</name>
    <value>/user/hive/warehouse</value>
  </property>
  <property>
    <name>hive.execution.engine</name>
    <value>mr</value>
  </property>
  <property>
    <name>mapreduce.framework.name</name>
    <value>local</value>
  </property>
  <property>
    <name>hive.auto.convert.join</name>
    <value>false</value>
  </property>
  <property>
    <name>hive.metastore.schema.verification</name>
    <value>false</value>
  </property>
</configuration>
EOF

# 4. Ensure local MySQL is running & initialize Hive Metastore schema
echo "[4/6] Lokal MySQL Metastore baslatiliyor ve sema hazirlaniyor..."
sudo service mysql start >/dev/null 2>&1 || sudo systemctl start mysql >/dev/null 2>&1 || true

# Ensure root@localhost accepts password 'mysql'
sudo mysql -e "CREATE DATABASE IF NOT EXISTS metastore_db; ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY 'mysql'; FLUSH PRIVILEGES;" 2>/dev/null || \
  mysql -u root -pmysql -e "CREATE DATABASE IF NOT EXISTS metastore_db;"

if ! "${HIVE_DIR}/bin/schematool" -dbType mysql -info >/dev/null 2>&1; then
  echo "      Metastore semasi ilk kez olusturuluyor..."
  "${HIVE_DIR}/bin/schematool" -dbType mysql -initSchema
else
  echo "      Metastore semasi zaten hazir."
fi

# 5. Start Hadoop HDFS and create Hive warehouse + big25 directories
echo "[5/6] Hadoop HDFS baslatiliyor ve /user/hive/warehouse/big25.db klasorleri aciliyor..."
if ! jps | grep -q NameNode; then
  sudo su - hadoop -c "export JAVA_HOME=${JAVA11_HOME}; ${HADOOP_DIR}/sbin/start-dfs.sh" || true
  sleep 5
fi
sudo su - hadoop -c "export JAVA_HOME=${JAVA11_HOME}; ${HADOOP_DIR}/bin/hdfs dfsadmin -safemode leave" || true
sudo su - hadoop -c "export JAVA_HOME=${JAVA11_HOME};
  ${HADOOP_DIR}/bin/hdfs dfs -mkdir -p /tmp /user/hive/warehouse/big25.db/dept /user/hive/warehouse/big25.db/emp /user/hive/warehouse/big25.db/expense &&
  ${HADOOP_DIR}/bin/hdfs dfs -chmod -R 777 /tmp /user/hive
"

# 6. Create big25 database and JSON tables in Hive
echo "[6/6] Hive 'big25' veritabani ve JSON tablolari olusturuluyor..."
"${HIVE_DIR}/bin/beeline" -u "jdbc:hive2://" -n root -p mysql -f "${SCRIPT_DIR}/create_big25.hql"

# Create convenient wrapper command 'hive-big25' (always pins Java 11!)
sudo tee /usr/local/bin/hive-big25 >/dev/null <<EOF
#!/bin/bash
export JAVA_HOME=${JAVA11_HOME}
export HADOOP_HOME=${HADOOP_DIR}
export HIVE_HOME=${HIVE_DIR}
exec ${HIVE_DIR}/bin/beeline -u "jdbc:hive2://" -n root -p mysql "\$@"
EOF
sudo chmod +x /usr/local/bin/hive-big25

echo "========================================================================"
echo "TAMAMLANDI! Apache Hive ${HIVE_VERSION} hazir."
echo "HDFS Klasorleri : /user/hive/warehouse/big25.db/{dept,emp,expense}"
echo "Hive Baglantisi : hive-big25   (otomatik Java 11 ile beeline acar)"
echo "========================================================================"
