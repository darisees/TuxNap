# Panduan uji coba TuxNap

Butuh sekitar 10 menit. Kamu **tidak perlu punya WSL**. Yang dites cuma dua hal: apakah game kamu
dikenali, dan apakah antivirus kamu protes. Dalam mode simulasi, TuxNap tidak mematikan apa pun.

## Langkah

1. Unduh `TuxNap.zip` dari [halaman rilis](https://github.com/darisees/TuxNap/releases), lalu ekstrak.
2. Buka foldernya, klik kanan di tempat kosong, pilih **Open in Terminal**.
3. Jalankan:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

4. Kalau muncul daftar aplikasi, tekan **Enter** saja.
5. Saat ditanya "Turn it on now?", ketik **N** lalu tekan **Enter**. Ini mode simulasi.
6. Buka satu game, tunggu 1 menit, lalu tutup.
7. Buka terminal baru, lalu jalankan:

   ```powershell
   tuxnap log
   ```

## Yang dikirim ke saya

- Hasil `tuxnap log`. Isinya nama game yang terdeteksi dan jamnya, jadi baca dulu sebelum dikirim.
- Nama game dan dari mana dipasang (Steam, Epic, Riot, atau lainnya).
- Antivirus yang dipakai, dan apakah muncul peringatan. Kalau muncul, kirim tangkapan layarnya dan
  berhenti di situ. Jangan matikan antivirus kamu.

## Menghapusnya

```powershell
tuxnap uninstall
```

Semua file, setelan, dan tugas otomatisnya ikut terhapus.
