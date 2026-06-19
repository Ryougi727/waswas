# Panduan Lengkap Deployment WASWAS ke VPS

**Sistem Informasi Geografis Kriminalitas — Bandar Lampung**

> Target: Ubuntu VPS (DigitalOcean/Vultr/Contabo, dll) + Domain + HTTPS  
> Stack: Docker (PostgreSQL/PostGIS) · GeoServer · Node.js API · Nginx

---

## Daftar Isi

1. [Persiapan & Akses VPS](#1-persiapan--akses-vps)
2. [Install Docker](#2-install-docker)
3. [Setup Firewall](#3-setup-firewall)
4. [Arahkan Domain ke VPS](#4-arahkan-domain-ke-vps)
5. [Migrasi Database dari Lokal ke VPS](#5-migrasi-database-dari-lokal-ke-vps)
6. [Install & Konfigurasi GeoServer](#6-install--konfigurasi-geoserver)
7. [Deploy Backend API](#7-deploy-backend-api)
8. [Setup Nginx Reverse Proxy](#8-setup-nginx-reverse-proxy)
9. [Aktifkan HTTPS](#9-aktifkan-https)
10. [Update File HTML](#10-update-file-html)
11. [Deploy File HTML ke Server](#11-deploy-file-html-ke-server)
12. [Checklist Akhir](#12-checklist-akhir)
13. [Perintah Harian / Maintenance](#13-perintah-harian--maintenance)

---

## 1. Persiapan & Akses VPS

### Login pertama via SSH

Dari Windows (PowerShell/Terminal) atau Kali:

```bash
ssh root@<IP_VPS>
```

Masukkan password dari email provider. Provider biasanya minta ganti password saat login pertama.

### Buat user baru (jangan terus pakai root)

```bash
adduser waswas
usermod -aG sudo waswas
su - waswas
```

Mulai dari sini, semua perintah dijalankan sebagai user `waswas`, bukan `root`.

---

## 2. Install Docker

```bash
sudo apt update && sudo apt upgrade -y

# Install Docker via script resmi
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh

# Supaya tidak perlu sudo tiap docker command
sudo usermod -aG docker $USER
newgrp docker

# Verifikasi
docker --version
docker compose version
```

---

## 3. Setup Firewall

> Karena nantinya GeoServer & API diakses lewat **Nginx reverse proxy**, port 8080 dan 3000 **tidak perlu dibuka ke publik** — cukup port 22, 80, dan 443.

```bash
sudo apt install -y ufw

sudo ufw allow OpenSSH     # port 22 — WAJIB, supaya tidak terkunci dari SSH
sudo ufw allow 80/tcp      # HTTP
sudo ufw allow 443/tcp     # HTTPS

sudo ufw enable
sudo ufw status
```

> **PostgreSQL (port 5432) jangan dibuka ke publik.** Kalau perlu diakses dari QGIS di rumah, batasi hanya untuk IP kamu:
> ```bash
> sudo ufw allow from <IP_RUMAH_KAMU> to any port 5432
> ```

---

## 4. Arahkan Domain ke VPS

Di dashboard provider domain (Niagahoster, Cloudflare, Namecheap, dll), tambahkan DNS record:

| Type | Name | Value | TTL |
|---|---|---|---|
| A | `@` (atau `waswas` untuk subdomain) | `<IP_VPS>` | 3600 |

Tunggu propagasi DNS (5–30 menit), lalu cek:

```bash
ping namadomainkamu.com
```

Kalau hasilnya menunjukkan IP VPS kamu, DNS sudah aktif.

> **Jika pakai Cloudflare:** matikan proxy (awan oranye → jadi abu-abu/"DNS only") saat setup awal, supaya Certbot bisa verifikasi domain langsung ke VPS. Bisa diaktifkan lagi setelah HTTPS jalan.

---

## 5. Migrasi Database dari Lokal ke VPS

### 5.1 Backup database di komputer lokal (Kali)

```bash
docker exec waswas_db pg_dump -U waswas_admin waswas > waswas_backup.sql
```

### 5.2 Upload backup ke VPS

```bash
scp waswas_backup.sql waswas@<IP_VPS>:~/
```

### 5.3 Setup Docker Compose PostgreSQL di VPS

```bash
mkdir ~/waswas && cd ~/waswas
nano docker-compose.yml
```

Isi dengan:

```yaml
version: '3.9'

services:
  postgis:
    image: postgis/postgis:15-3.4
    container_name: waswas_db
    restart: unless-stopped
    environment:
      POSTGRES_DB: waswas
      POSTGRES_USER: waswas_admin
      POSTGRES_PASSWORD: GANTI_PASSWORD_AMAN
    ports:
      - "5432:5432"
    volumes:
      - waswas_pgdata:/var/lib/postgresql/data
    networks:
      - waswas_net

  pgadmin:
    image: dpage/pgadmin4
    container_name: waswas_pgadmin
    restart: unless-stopped
    environment:
      PGADMIN_DEFAULT_EMAIL: admin@waswas.id
      PGADMIN_DEFAULT_PASSWORD: GANTI_PASSWORD_AMAN
    ports:
      - "127.0.0.1:5050:80"   # hanya bisa diakses dari VPS sendiri (lebih aman)
    networks:
      - waswas_net

volumes:
  waswas_pgdata:

networks:
  waswas_net:
    driver: bridge
```

> Ganti `GANTI_PASSWORD_AMAN` dengan password yang kuat — ini server publik, jangan pakai password default lagi.

```bash
docker compose up -d
docker compose ps   # pastikan status "running"
```

### 5.4 Restore data dari backup

```bash
# Tunggu ~10 detik setelah container baru jalan
docker exec -i waswas_db psql -U waswas_admin -d waswas < ~/waswas_backup.sql
```

### 5.5 Verifikasi data masuk

```bash
docker exec -it waswas_db psql -U waswas_admin -d waswas \
  -c "SELECT COUNT(*) FROM sig_keamanan.insiden;"

docker exec -it waswas_db psql -U waswas_admin -d waswas \
  -c "\dt sig_keamanan.*"
```

Jumlah baris harus sama dengan yang ada di Kali sebelumnya.

---

## 6. Install & Konfigurasi GeoServer

### 6.1 Install Java + Tomcat

```bash
sudo apt install -y openjdk-17-jdk tomcat10

java -version   # verifikasi
sudo service tomcat10 status
```

### 6.2 Deploy GeoServer

```bash
cd /tmp
wget https://sourceforge.net/projects/geoserver/files/GeoServer/2.25.2/geoserver-2.25.2-war.zip
sudo apt install -y unzip
unzip geoserver-2.25.2-war.zip

sudo cp geoserver.war /var/lib/tomcat10/webapps/
sudo service tomcat10 restart

# Tunggu 30-60 detik, lalu cek
curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/geoserver/web/
# Harus return: 200
```

### 6.3 Install Plugin PostGIS

```bash
cd /tmp
wget https://sourceforge.net/projects/geoserver/files/GeoServer/2.25.2/extensions/geoserver-2.25.2-postgis-plugin.zip
unzip geoserver-2.25.2-postgis-plugin.zip -d postgis-plugin/
sudo cp postgis-plugin/*.jar /var/lib/tomcat10/webapps/geoserver/WEB-INF/lib/
sudo service tomcat10 restart
```

### 6.4 Konfigurasi via Browser

Akses sementara lewat SSH tunnel (karena port 8080 belum dibuka ke publik):

```bash
# Jalankan di komputer LOKAL kamu (bukan di VPS)
ssh -L 8080:localhost:8080 waswas@<IP_VPS>
```

Lalu buka `http://localhost:8080/geoserver` di browser lokal — **segera ganti password admin default**.

Setup seperti biasa:
- **Workspace** baru: `waswas`
- **Store PostGIS**: host `localhost`, port `5432`, database `waswas`, schema `sig_keamanan`, user `geoserver_ro`
- **Publish layer**: `v_insiden_lengkap`, `zona_rawan`, `v_statistik_kecamatan`, `pos_polisi`, `v_laporan_warga`

> Jangan lupa buat role `geoserver_ro` dan grant akses kalau belum ada — sama seperti di setup lokal:
> ```sql
> CREATE ROLE geoserver_ro LOGIN PASSWORD 'GANTI_PASSWORD';
> GRANT USAGE ON SCHEMA sig_keamanan TO geoserver_ro;
> GRANT SELECT ON ALL TABLES IN SCHEMA sig_keamanan TO geoserver_ro;
> ```

### 6.5 Enable CORS

```bash
sudo nano /var/lib/tomcat10/webapps/geoserver/WEB-INF/web.xml
```

Tambahkan sebelum `</web-app>`:

```xml
<filter>
  <filter-name>CorsFilter</filter-name>
  <filter-class>org.apache.catalina.filters.CorsFilter</filter-class>
  <init-param>
    <param-name>cors.allowed.origins</param-name>
    <param-value>*</param-value>
  </init-param>
  <init-param>
    <param-name>cors.allowed.methods</param-name>
    <param-value>GET,POST,HEAD,OPTIONS</param-value>
  </init-param>
</filter>
<filter-mapping>
  <filter-name>CorsFilter</filter-name>
  <url-pattern>/wms/*</url-pattern>
  <url-pattern>/wfs/*</url-pattern>
  <url-pattern>/ows/*</url-pattern>
</filter-mapping>
```

```bash
sudo service tomcat10 restart
```

---

## 7. Deploy Backend API

### 7.1 Install Node.js

```bash
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs

node --version
npm --version
```

### 7.2 Copy file API ke VPS

Dari komputer lokal:

```bash
scp server.js package.json waswas@<IP_VPS>:~/waswas-api/
```

### 7.3 Install dependency & jalankan

```bash
cd ~/waswas-api
npm install
```

Edit `server.js`, sesuaikan password database kalau sudah diganti di langkah 5.3:

```bash
nano server.js
# cari bagian DB_CONFIG, sesuaikan password
```

### 7.4 Jalankan dengan PM2 (auto-restart, jalan di background)

```bash
sudo npm install -g pm2

pm2 start server.js --name waswas-api
pm2 save
pm2 startup    # ikuti instruksi yang ditampilkan untuk auto-start saat reboot
```

Cek status:

```bash
pm2 status
pm2 logs waswas-api
```

---

## 8. Setup Nginx Reverse Proxy

Nginx jadi pintu masuk tunggal — domain publik (port 80/443) diteruskan ke GeoServer (8080) dan API (3000) secara internal.

```bash
sudo apt install -y nginx

sudo nano /etc/nginx/sites-available/waswas
```

Isi dengan (ganti `namadomainkamu.com` dengan domain asli):

```nginx
server {
    listen 80;
    server_name namadomainkamu.com;

    # Halaman utama — peta WASWAS
    location / {
        root /var/www/html;
        index index.html;
    }

    # Reverse proxy ke GeoServer
    location /geoserver/ {
        proxy_pass http://localhost:8080/geoserver/;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }

    # Reverse proxy ke API backend
    location /api/ {
        proxy_pass http://localhost:3000/api/;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
```

Aktifkan config:

```bash
sudo ln -s /etc/nginx/sites-available/waswas /etc/nginx/sites-enabled/
sudo nginx -t              # test syntax, harus "successful"
sudo systemctl restart nginx
```

Test akses: `http://namadomainkamu.com` (HTML belum ada, lanjut ke langkah 11 dulu kalau mau cek lebih awal)

---

## 9. Aktifkan HTTPS

```bash
sudo apt install -y certbot python3-certbot-nginx

sudo certbot --nginx -d namadomainkamu.com
```

Ikuti prompt (isi email, setuju ToS). Certbot otomatis edit config Nginx untuk redirect HTTP → HTTPS.

Verifikasi auto-renewal aktif:

```bash
sudo certbot renew --dry-run
```

---

## 10. Update File HTML

Edit `sig-keamanan.html` dan `waswas-laporan-db.html` di komputer lokal — ganti URL ke domain (tanpa port, karena sudah lewat Nginx):

```javascript
// Sebelum
const GEO_URL = 'http://192.168.204.128:8080/geoserver/waswas';
const API_URL = 'http://localhost:3000/api';

// Sesudah
const GEO_URL = 'https://namadomainkamu.com/geoserver/waswas';
const API_URL = 'https://namadomainkamu.com/api';
```

---

## 11. Deploy File HTML ke Server

```bash
# Upload dari komputer lokal
scp sig-keamanan.html waswas@<IP_VPS>:~/
scp waswas-laporan-db.html waswas@<IP_VPS>:~/

# Di VPS — pindahkan ke folder Nginx
sudo cp ~/sig-keamanan.html /var/www/html/index.html
sudo cp ~/waswas-laporan-db.html /var/www/html/laporan.html

sudo systemctl restart nginx
```

Akses dari browser manapun:
- `https://namadomainkamu.com/` → peta utama
- `https://namadomainkamu.com/laporan.html` → form laporan warga

---

## 12. Checklist Akhir

### Server & Keamanan
- [ ] User non-root sudah dibuat, tidak pakai root untuk operasional harian
- [ ] Firewall UFW aktif, hanya port 22/80/443 yang terbuka ke publik
- [ ] PostgreSQL port 5432 **tidak** terbuka ke publik
- [ ] Password database & pgAdmin sudah diganti dari default

### Domain & HTTPS
- [ ] DNS A record sudah mengarah ke IP VPS
- [ ] `https://namadomainkamu.com` bisa diakses dengan ikon gembok aman
- [ ] Auto-renewal SSL terverifikasi (`certbot renew --dry-run` sukses)

### Database
- [ ] Data berhasil di-restore, jumlah baris sesuai backup
- [ ] Role `geoserver_ro` punya akses ke semua tabel/view yang dipublish

### GeoServer
- [ ] Password admin default sudah diganti
- [ ] Workspace `waswas` & semua layer ter-publish dengan benar
- [ ] CORS sudah dikonfigurasi
- [ ] Test WFS via `https://namadomainkamu.com/geoserver/waswas/wfs?...` mengembalikan JSON

### Backend API
- [ ] PM2 menjalankan API, `pm2 status` menunjukkan "online"
- [ ] `pm2 startup` sudah dikonfigurasi (auto-start saat VPS reboot)
- [ ] Test endpoint `https://namadomainkamu.com/api/health` mengembalikan `{"status":"ok"}`

### Website
- [ ] `sig-keamanan.html` terbuka, peta & marker muncul
- [ ] `waswas-laporan-db.html` terbuka, form bisa submit dan tersimpan ke database
- [ ] Reverse geocoding saat klik peta berfungsi

---

## 13. Perintah Harian / Maintenance

```bash
# ─── Cek status semua service ───────────────────────────
docker compose ps              # PostgreSQL
sudo service tomcat10 status   # GeoServer
pm2 status                     # Backend API
sudo systemctl status nginx    # Web server

# ─── Restart semua service (kalau ada masalah) ──────────
docker compose restart
sudo service tomcat10 restart
pm2 restart waswas-api
sudo systemctl restart nginx

# ─── Lihat log untuk debugging ──────────────────────────
docker logs waswas_db
sudo tail -f /var/log/tomcat10/catalina.out
pm2 logs waswas-api
sudo tail -f /var/log/nginx/error.log

# ─── Backup database rutin (sebaiknya dijadwalkan) ──────
docker exec waswas_db pg_dump -U waswas_admin waswas > backup_$(date +%Y%m%d).sql

# ─── Update sistem ───────────────────────────────────────
sudo apt update && sudo apt upgrade -y
```

### Setup Backup Otomatis (Opsional, Direkomendasikan)

```bash
crontab -e
```

Tambahkan baris ini untuk backup otomatis setiap hari jam 2 pagi:

```
0 2 * * * docker exec waswas_db pg_dump -U waswas_admin waswas > /home/waswas/backups/backup_$(date +\%Y\%m\%d).sql
```

```bash
mkdir -p ~/backups
```

---

*Dokumen ini bagian dari project WASWAS — Wawasan Spasial Wilayah Aman & Surveilans*
