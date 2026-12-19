# AUVYK — Chat App

Created by **azriinotdev**
TikTok: **realajriinii** · Telegram: **nobledevelopment**

UI simpel (hitam-putih + 1 warna aksen), fokus ke fitur. Terdiri dari:

- `app/` — aplikasi Android (Flutter)
- `server/` — backend Node.js (Express + WebSocket + SQLite)
- `.github/workflows/build-apk.yml` — build APK otomatis tiap `git push`

## Fitur v1

Akun: daftar & login (Gmail/email + password) dengan meter kekuatan password (minimal Sedang), setup nama + @username unik permanen setelah daftar, edit nama/bio, logout, sesi tersimpan.
Chat pribadi realtime: kirim/terima, balas, edit, hapus untuk semua, salin, reaksi emoji, indikator mengetik, online, centang terkirim/terbaca, pemisah tanggal, jumlah belum dibaca, blokir/buka blokir.
Grup: buat grup, anggota, nama pengirim, keluar grup.
Kontak: cari pengguna lewat nama, @username, atau email lengkap.
Pengaturan: mode gelap/terang, info server, kredit.
Keamanan dasar: password di-hash (bcrypt), JWT, rate limit login, validasi anggota chat.

Belum ada (roadmap di master feature list): verifikasi email (OTP), kirim media, status, komunitas, channel, telepon/video, E2EE, linked devices, backup, push notification, admin dashboard.

## Cara build APK lewat GitHub (tanpa PC)

1. Buat repo kosong di GitHub, misal `auvyk`.
2. Di folder project ini jalankan:

```bash
git init
git add .
git commit -m "AUVYK v1"
git branch -M main
git remote add origin https://github.com/USERNAME/auvyk.git
git push -u origin main
```

3. Buka tab **Actions** di repo → workflow **Build AUVYK APK** jalan otomatis (±5–8 menit).
4. Setelah hijau, ambil APK di **Releases** (`AUVYK.apk`) atau di **Artifacts** pada run tersebut.
5. Install APK di HP (izinkan "install dari sumber tidak dikenal").

Build ulang: cukup `git push` lagi, atau Actions → Run workflow.

## Jalankan server (wajib, supaya chat bisa jalan)

Lokal:

```bash
cd server
npm install
JWT_SECRET=isi-rahasia-panjang node server.js
```

Deploy (contoh Render / Railway / VPS): pakai folder `server/` dengan `Dockerfile`, atau Build `npm install`, Start `node server.js`.
Environment variable:

| Nama | Fungsi |
|---|---|
| `JWT_SECRET` | WAJIB diganti, string acak panjang |
| `DB_PATH` | lokasi file database (arahkan ke volume/disk persisten) |

Catatan: disk gratis Render itu sementara (data hilang saat restart). Untuk data awet pakai Railway Volume atau VPS.

Di app, isi kolom **Alamat server** dengan URL server (contoh `auvyk.onrender.com`). Pakai HTTPS untuk server publik.

## Server gratis tanpa kartu: jalankan di HP (Termux)

```bash
pkg update -y
pkg install -y nodejs cloudflared unzip
cd ~
unzip -o ~/storage/downloads/auvyk.zip
cd auvyk/server
bash start.sh
```

Salin link `https://xxxx.trycloudflare.com` yang muncul ke kolom *Alamat server* di app.
HP harus menyala, online, dan Termux dibiarkan terbuka. Link berubah tiap start ulang. Data tersimpan di file `auvyk.db` di HP.
