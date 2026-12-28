# Panduan uji coba TuxNap

> **Need this guide in English?** [Click here](testing.md).

Butuh sekitar 10 menit. Kamu **tidak perlu punya WSL**. Yang dites: apakah game kamu dikenali, dan
apakah antivirus kamu protes. Dalam mode simulasi, TuxNap tidak mematikan apa pun.

Yang kamu perlukan: Windows 11, dan minimal satu game atau aplikasi berat.

## Bagian 1: simulasi, untuk semua orang

1. Buka [halaman rilis](https://github.com/darisees/TuxNap/releases), lalu unduh **TuxNap.zip** dari versi
   terbaru.
2. Klik kanan filenya, pilih **Extract All**, lalu buka folder barunya.
3. Klik kanan di tempat kosong di folder itu, lalu pilih **Open in Terminal**.
4. Tempel perintah ini, lalu tekan **Enter**:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

5. Kalau muncul daftar aplikasi, tekan **Enter** saja.
6. Saat ditanya "Turn it on now?", ketik **N** lalu tekan **Enter**. Ini mode simulasi.
7. Buka satu game, tunggu 1 menit, lalu tutup. Boleh diulang dengan game lain.
8. Buka terminal **baru**, lalu jalankan:

   ```powershell
   tuxnap log
   ```

**Cara membaca hasilnya.** Game kamu dikenali kalau ada baris seperti ini:

```text
2026-12-28 20:15:04 NAMA is running. ...
```

NAMA sering kali berupa nama file gamenya, bukan judul lengkapnya. Contohnya, Counter-Strike 2 muncul sebagai
`cs2`. Tulisan setelahnya tergantung komputermu, misalnya "Nothing to stop: WSL is not installed".

Tidak ada baris untuk game kamu? Itu juga hasil yang berguna, jadi tetap laporkan.

Kalau antivirus menampilkan peringatan, berhenti di situ dan ambil tangkapan layarnya. Jangan matikan
antivirus kamu.

## Bagian 2: tidur sungguhan, hanya kalau kamu memakai WSL

Lewati bagian ini kalau ada hal penting yang berjalan di WSL. Baca dulu
[Before you turn it on](../README.md#before-you-turn-it-on) (dalam bahasa Inggris), dan simpan pekerjaanmu.

1. Kalau kamu memakai Docker di WSL, catat container yang sedang berjalan:

   ```powershell
   wsl -u root docker ps
   ```

2. Tutup semua terminal WSL, lalu nyalakan TuxNap:

   ```powershell
   tuxnap enable
   ```

3. Buka game dan tunggu 1 menit. Akan muncul notifikasi "WSL is napping", artinya WSL sedang tidur. Kalau
   gamenya layar penuh, tekan **Win + N** untuk melihatnya.
4. Tutup gamenya dan tunggu 6 menit. Akan muncul notifikasi "WSL is awake", artinya WSL sudah bangun.
5. Jalankan lagi perintah dari langkah 1. Container yang sama seharusnya ada.
6. Kembali ke simulasi kalau kamu tidak mau TuxNap tetap aktif:

   ```powershell
   tuxnap simulate
   ```

Mau notifikasinya masuk ke HP juga? Kamu bisa [menghubungkan Discord](discord-id.md). Ini opsional.

Ada yang salah? `tuxnap wake` menyalakan lagi WSL dan container kamu.

## Kirim hasilnya

Pakai [formulir uji coba](https://github.com/darisees/TuxNap/issues/new?template=test-result.yml), atau
kirim email ke [dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=Uji%20coba%20TuxNap) dengan isi:

- hasil `tuxnap log`
- nama game dan dari mana dipasang (Steam, Epic Games, Riot Games, atau lainnya)
- antivirus yang dipakai, dan apakah muncul peringatan
- kalau mencoba bagian 2: distro Linux kamu, dan apakah container yang sama kembali

Log berisi nama game dan kapan kamu bermain, dan formulirnya bisa dilihat semua orang. Baca dulu sebelum
dikirim.

## Menghapusnya

```powershell
tuxnap uninstall
```

Semua file, setelan, dan tugas otomatisnya ikut terhapus. File zip dan foldernya bisa kamu hapus sendiri.
