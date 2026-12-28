# Panduan uji coba TuxNap

[English](testing.md)

Butuh sekitar 10 menit. Kamu **tidak perlu punya WSL**. Yang dites: apakah game kamu dikenali, dan
apakah antivirus kamu protes. Dalam mode simulasi, TuxNap tidak mematikan apa pun.

## Bagian 1: simulasi, untuk semua orang

1. Unduh **TuxNap.zip** dari [halaman rilis](https://github.com/darisees/TuxNap/releases), klik kanan
   filenya, lalu pilih **Extract All**.
2. Buka folder barunya, klik kanan di tempat kosong, lalu pilih **Open in Terminal**.
3. Jalankan:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

4. Kalau muncul daftar aplikasi, tekan **Enter** saja.
5. Saat ditanya "Turn it on now?", ketik **N** lalu tekan **Enter**. Ini mode simulasi.
6. Buka satu game, tunggu 1 menit, lalu tutup. Boleh diulang dengan game lain.
7. Buka terminal baru, lalu jalankan:

   ```powershell
   tuxnap log
   ```

   Baris seperti `cs2 is running` berarti game itu dikenali.

Kalau antivirus menampilkan peringatan, berhenti di situ dan ambil tangkapan layarnya. Jangan matikan
antivirus kamu.

## Bagian 2: tidur sungguhan, hanya kalau kamu memakai WSL

Lewati bagian ini kalau ada hal penting yang berjalan di WSL. Baca dulu
[Before you turn it on](../README.md#before-you-turn-it-on), dan simpan pekerjaanmu.

1. Catat container yang sedang berjalan: `wsl docker ps`
2. Tutup semua terminal WSL, lalu jalankan `tuxnap enable`.
3. Buka game. Akan muncul notifikasi bahwa WSL tidur.
4. Tutup gamenya dan tunggu 6 menit. Akan muncul notifikasi bahwa WSL bangun.
5. Jalankan `wsl docker ps` lagi. Container yang sama seharusnya ada.
6. Kalau mau kembali ke simulasi: `tuxnap simulate`

## Kirim hasilnya

Pakai [formulir uji coba](https://github.com/darisees/TuxNap/issues/new?template=test-result.yml), atau
kirim email ke [dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=Uji%20coba%20TuxNap) dengan isi yang sama:

- hasil `tuxnap log`
- nama game dan dari mana dipasang (Steam, Epic, Riot, atau lainnya)
- antivirus yang dipakai, dan apakah muncul peringatan

Log berisi nama game dan jamnya, dan issue di GitHub bisa dilihat semua orang. Baca dulu sebelum dikirim.

## Menghapusnya

```powershell
tuxnap uninstall
```

Semua file, setelan, dan tugas otomatisnya ikut terhapus.
