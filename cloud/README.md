# Faz 2: AWS EC2 MongoDB & MySQL Kurulumu

Bu klasör, iki ayrı AWS EC2 (Ubuntu 24.04 LTS) sunucusunda kaynak veritabanlarını kurmak ve CSV verilerini temiz şekilde yüklemek için kullanılan betikleri içerir.

## 1. EC2 Sunucu Rolleri ve Portlar

| Sunucu | Veritabanı | Port | Veritabanı Adı | Tablo / Koleksiyon |
| :--- | :--- | :---: | :---: | :--- |
| **EC2-1 (`swe307-mongodb`)** | MongoDB 8.0 | `27017` | `big25` | `expense` (`data/expense.csv`, 176 kayıt) |
| **EC2-2 (`swe307-mysql`)** | MySQL 8.0 | `3306` | `big25` | `dept` (4 kayıt), `emp` (14 kayıt) |

## 2. Sunucu Kurulumu (EC2 Üzerinde)

### EC2-1 (MongoDB)
```bash
scp -i swe307-key.pem cloud/ec2_mongodb_setup.sh ubuntu@<EC2_1_IP>:~/
ssh -i swe307-key.pem ubuntu@<EC2_1_IP> 'chmod +x ~/ec2_mongodb_setup.sh && sudo ~/ec2_mongodb_setup.sh <SIFRE>'
```
- `bindIp: 0.0.0.0` ve `security.authorization: enabled` ayarlarını açar.
- `big25` veritabanı altında `big25user` (`readWrite`) kullanıcısını oluşturur.

### EC2-2 (MySQL)
```bash
scp -i swe307-key.pem cloud/ec2_mysql_setup.sh ubuntu@<EC2_2_IP>:~/
ssh -i swe307-key.pem ubuntu@<EC2_2_IP> 'chmod +x ~/ec2_mysql_setup.sh && sudo ~/ec2_mysql_setup.sh <SIFRE>'
```
- `bind-address = 0.0.0.0` ayarını açar.
- `big25` veritabanını, `dept` ve `emp` tablolarını ve `'big25user'@'%'` uzak kullanıcısını oluşturur.

## 3. CSV Verilerini Lokalden Bulut DB'lere Yükleme

1. Proje kökünde `.env.example` dosyasını `.env` olarak kopyalayıp kendi EC2 IP ve şifrelerinizi girin.
2. Gerekli Python sürücülerini kurun:
   ```bash
   pip install pymongo mysql-connector-python
   ```
3. Yükleme script'lerini çalıştırın:
   ```bash
   python cloud/load_mongodb.py
   python cloud/load_mysql.py
   ```

> **Not:** `load_mongodb.py` betiği `expense.csv` içindeki virgülden sonraki fazla boşlukları (`" Food"`, `" type"` vb.) otomatik temizler; `load_mysql.py` ise `emp.csv` içindeki `\000` ve boş `comm` değerlerini SQL `NULL` olarak yükler.
