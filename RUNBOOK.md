## Bab 5: Security, Resilience & Stress Demo Playbook

### 5.1 Pengujian Beban (`tests/load_test.sh`)
- Perintah standar:
  `sudo ./tests/load_test.sh http://127.0.0.1:8080/ 5000 100`
- Metrik yang dicatat: `Requests per second`, `Time per request`, `Failed requests`, dan distribusi latensi (`50%`, `95%`, `99%`).
- Ambang batas evaluasi: pastikan `Failed requests` minimal/0 dan latensi tetap stabil di bawah concurrency `100`.

### 5.2 Skenario Chaos & Pemulihan < 2 Detik (`tests/demo_chaos.sh`)
- Perintah standar:
  `sudo ./tests/demo_chaos.sh <nama-service.service> http://127.0.0.1:8080/health 127.0.0.1`
- Langkah verifikasi:
  1. Menjalankan request berkelanjutan ke endpoint `/health`.
  2. Menghentikan proses utama (`MainPID`) dengan `kill -9`.
  3. Mengukur waktu hingga `systemctl is-active` bernilai aktif dan `curl /health` kembali merespons sukses (`< 2` detik, pastikan `Restart=always` dan `RestartSec=1` pada unit systemd).

### 5.3 Audit Keamanan Layanan & Port (`systemd-analyze` & `nmap`)
- `systemd-analyze security <nama-service.service>`: meninjau *exposure level* dan opsi sandboxing/hardening unit systemd.
- `nmap -sV -T4 127.0.0.1`: memverifikasi port yang terbuka dan versi layanan yang berjalan pada host.

### 5.4 Playbook Diagnosa Cepat Saat Demo Bermasalah
- Jika endpoint tidak merespons atau layanan gagal start:
  1. Jalankan skrip health check / `curl -i http://127.0.0.1:8080/health`.
  2. Cek status unit dengan `systemctl status <nama-service.service> --no-pager`.
  3. Tinjau log error terbaru dengan `journalctl -xe -u <nama-service.service> --no-pager`.
  4. Cek port yang mendengarkan dengan `ss -tulpn`.
- Sampaikan diagnosa secara ringkas: sebutkan gejala yang terlihat, bukti log/port, lalu tindakan perbaikan yang diambil.
