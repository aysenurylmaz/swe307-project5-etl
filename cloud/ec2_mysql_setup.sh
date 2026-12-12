#!/bin/bash
# ==============================================================================
# SWE 307 Project 5 - AWS EC2-2 (Ubuntu 24.04 / 22.04) MySQL Setup Script
# Installs MySQL Server, opens bind-address to 0.0.0.0, creates database 'big25',
# tables 'dept' and 'emp', and creates remote user 'big25user'@'%'.
#
# Usage on EC2-2:
#   chmod +x ec2_mysql_setup.sh
#   sudo ./ec2_mysql_setup.sh <BIG25_PASSWORD>
# ==============================================================================
set -euo pipefail

MYSQL_USER="big25user"
MYSQL_PASS="${1:-Big25MySqlPass!2026}"
MYSQL_DB="big25"

if [ "$EUID" -ne 0 ]; then
  echo "Lutfen sudo ile calistirin: sudo $0 <SIFRE>"
  exit 1
fi

echo "[1/4] MySQL Server kuruluyor..."
apt-get update -y
DEBIAN_FRONTEND=noninteractive apt-get install -y mysql-server

systemctl enable mysql
systemctl start mysql

echo "[2/4] Uzak erisim (bind-address = 0.0.0.0) ayarlaniyor..."
CONF_FILE="/etc/mysql/mysql.conf.d/mysqld.cnf"
cp "$CONF_FILE" "${CONF_FILE}.bak"
sed -i 's/^\s*bind-address\s*=.*/bind-address = 0.0.0.0/' "$CONF_FILE"
sed -i 's/^\s*mysqlx-bind-address\s*=.*/mysqlx-bind-address = 0.0.0.0/' "$CONF_FILE"

echo "[3/4] '$MYSQL_DB' veritabani, tablolar ve uzak kullanici olusturuluyor..."
mysql <<EOF
CREATE DATABASE IF NOT EXISTS ${MYSQL_DB} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE ${MYSQL_DB};

CREATE TABLE IF NOT EXISTS dept (
    deptno INT PRIMARY KEY,
    dname  VARCHAR(50) NOT NULL,
    loc    VARCHAR(50) NOT NULL
);

CREATE TABLE IF NOT EXISTS emp (
    empno    INT PRIMARY KEY,
    ename    VARCHAR(50) NOT NULL,
    job      VARCHAR(50),
    mgr      INT NULL,
    hiredate VARCHAR(30),
    sal      DOUBLE,
    comm     DOUBLE NULL,
    deptno   INT,
    img      VARCHAR(100),
    FOREIGN KEY (deptno) REFERENCES dept(deptno)
);

CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${MYSQL_PASS}';
ALTER USER '${MYSQL_USER}'@'%' IDENTIFIED BY '${MYSQL_PASS}';
GRANT ALL PRIVILEGES ON ${MYSQL_DB}.* TO '${MYSQL_USER}'@'%';
FLUSH PRIVILEGES;
EOF

echo "[4/4] MySQL yeniden baslatiliyor..."
systemctl restart mysql
sleep 2
systemctl --no-pager status mysql | head -n 12

echo "========================================================================"
echo "TAMAMLANDI! EC2-2 MySQL hazir."
echo "Port      : 3306"
echo "Database  : ${MYSQL_DB}"
echo "Tables    : dept, emp"
echo "Username  : ${MYSQL_USER}"
echo "========================================================================"
