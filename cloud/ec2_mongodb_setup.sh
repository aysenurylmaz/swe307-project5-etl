#!/bin/bash
# ==============================================================================
# SWE 307 Project 5 - AWS EC2-1 (Ubuntu 24.04 / 22.04) MongoDB Setup Script
# Installs MongoDB 8.0, enables authentication, opens bindIp to 0.0.0.0,
# and creates database 'big25' with user 'big25user'.
#
# Usage on EC2-1:
#   chmod +x ec2_mongodb_setup.sh
#   sudo ./ec2_mongodb_setup.sh <BIG25_PASSWORD>
# ==============================================================================
set -euo pipefail

MONGO_USER="big25user"
MONGO_PASS="${1:-Big25MongoPass!2026}"
MONGO_DB="big25"

if [ "$EUID" -ne 0 ]; then
  echo "Lutfen sudo ile calistirin: sudo $0 <SIFRE>"
  exit 1
fi

CODENAME="$(lsb_release -cs)"
echo "[1/5] Sistem guncelleniyor (Ubuntu $CODENAME)..."
apt-get update -y
apt-get install -y gnupg curl ca-certificates

echo "[2/5] MongoDB 8.0 resmi reposu ekleniyor..."
curl -fsSL https://www.mongodb.org/static/pgp/server-8.0.asc | \
  gpg --dearmor -o /usr/share/keyrings/mongodb-server-8.0.gpg --yes

echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-8.0.gpg ] https://repo.mongodb.org/apt/ubuntu ${CODENAME}/mongodb-org/8.0 multiverse" | \
  tee /etc/apt/sources.list.d/mongodb-org-8.0.list

apt-get update -y
apt-get install -y mongodb-org

echo "[3/5] MongoDB servisi baslatiliyor..."
systemctl enable mongod
systemctl start mongod
sleep 3

echo "[4/5] '$MONGO_DB' veritabani ve '$MONGO_USER' kullanicisi olusturuluyor..."
mongosh --quiet --eval "
  const dbRef = db.getSiblingDB('${MONGO_DB}');
  const existing = dbRef.getUser('${MONGO_USER}');
  if (!existing) {
    dbRef.createUser({
      user: '${MONGO_USER}',
      pwd: '${MONGO_PASS}',
      roles: [ { role: 'readWrite', db: '${MONGO_DB}' } ]
    });
    print('Kullanici olusturuldu: ${MONGO_USER}');
  } else {
    dbRef.changeUserPassword('${MONGO_USER}', '${MONGO_PASS}');
    print('Kullanici sifresi guncellendi: ${MONGO_USER}');
  }
"

echo "[5/5] Uzak erisim (bindIp: 0.0.0.0) ve kimlik dogrulama (authorization) aciliyor..."
cp /etc/mongod.conf /etc/mongod.conf.bak
sed -i 's/bindIp: 127.0.0.1/bindIp: 0.0.0.0/' /etc/mongod.conf

if grep -q "^#security:" /etc/mongod.conf; then
  sed -i 's/^#security:/security:\n  authorization: enabled/' /etc/mongod.conf
elif ! grep -q "authorization: enabled" /etc/mongod.conf; then
  printf "\nsecurity:\n  authorization: enabled\n" >> /etc/mongod.conf
fi

systemctl restart mongod
sleep 2
systemctl --no-pager status mongod | head -n 12

echo "========================================================================"
echo "TAMAMLANDI! EC2-1 MongoDB hazir."
echo "Port      : 27017"
echo "Database  : ${MONGO_DB}"
echo "Username  : ${MONGO_USER}"
echo "Auth DB   : ${MONGO_DB}"
echo "Test URI  : mongodb://${MONGO_USER}:<SIFRE>@<EC2_1_PUBLIC_IP>:27017/${MONGO_DB}?authSource=${MONGO_DB}"
echo "========================================================================"
