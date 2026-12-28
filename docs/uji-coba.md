# Panduan mencoba TuxNap

> **Need this guide in English?** [Click here](testing.md).

TuxNap mematikan WSL dan Docker sementara waktu kamu main game atau membuka aplikasi berat, supaya RAM-nya bisa
dipakai. Setelah selesai, WSL dan container kamu dinyalakan lagi.

Panduan ini terdiri dari tiga bagian, dan kamu cukup mengikuti yang kamu perlukan:

| Bagian | Untuk siapa | Waktu |
|---|---|---|
| [1. Mode simulasi](#bagian-1-mode-simulasi) | Semua orang, termasuk yang tidak punya WSL | 10 menit |
| [2. Mode aktif](#bagian-2-mode-aktif-khusus-pengguna-wsl) | Pengguna WSL | 10 menit |
| [3. Notifikasi Discord](#bagian-3-notifikasi-discord-opsional) | Opsional, untuk pengguna WSL | 3 menit |

Kamu butuh Windows 11 dan minimal satu game atau aplikasi berat.

## Bagian 1: mode simulasi

Di mode ini TuxNap hanya mencatat apa yang akan dilakukan. Tidak ada yang dimatikan, jadi aman dicoba.

1. Buka [halaman Releases](https://github.com/darisees/TuxNap/releases), lalu download **TuxNap.zip** dari versi
   terbaru.
2. Klik kanan file zip-nya, pilih **Extract All**, lalu buka folder hasilnya.
3. Klik kanan di area kosong di dalam folder itu, lalu pilih **Open in Terminal**.
4. Paste command ini, lalu tekan **Enter**:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

5. TuxNap menampilkan folder game yang ditemukan. Game dari Steam, Epic Games, dan Riot Games terdeteksi otomatis.
   Kalau game kamu ada di tempat lain, pilih nomor folder yang disarankan, atau paste lokasi foldernya sendiri. Tekan
   **Enter** untuk lanjut.
6. Kalau muncul daftar aplikasi berat, tekan **Enter** saja untuk melewatinya.
7. Kalau muncul pertanyaan "Turn it on now?", ketik **N** lalu tekan **Enter**.

   ![Proses install dari awal sampai selesai. Pilih folder dengan nomornya, Enter untuk melewati daftar aplikasi, dan N untuk memilih mode simulasi](images/guide-install.png)

   *Folder dan aplikasi di komputermu pasti berbeda. Kalau TuxNap tidak menemukan apa-apa, daftarnya tidak muncul.*

8. Buka satu game, tunggu 1 menit, lalu tutup. Kalau mau, ulangi dengan game lain.
9. Buka terminal **baru**, lalu jalankan:

   ```powershell
   tuxnap log
   ```

Kalau game kamu terdeteksi, akan ada baris seperti ini:

```text
2026-12-28 20:15:04 NAMA_GAME is running. ...
```

Yang muncul biasanya nama file gamenya, bukan judul lengkapnya. Contohnya, Counter-Strike 2 tercatat sebagai `cs2`.
Kalau game kamu tidak muncul, mungkin foldernya belum terdaftar. Jalankan `tuxnap add-folder`, lalu coba lagi. Tetap
laporkan ya, karena itu juga informasi yang penting.

Kalau antivirus kamu menampilkan peringatan, berhenti dulu dan ambil screenshot-nya. Jangan matikan antivirus.

## Bagian 2: mode aktif (khusus pengguna WSL)

Di mode ini TuxNap benar-benar mematikan WSL selama game terbuka. Simpan dulu pekerjaanmu, dan lewati bagian ini
kalau ada proses penting yang sedang berjalan di WSL. Daftar lengkap hal yang perlu diperhatikan ada di
[README](../README.md#before-you-turn-it-on) (bahasa Inggris).

1. Kalau kamu memakai Docker di WSL, cek dulu container apa saja yang sedang jalan:

   ```powershell
   wsl -u root docker ps
   ```

2. Tutup semua terminal WSL, lalu aktifkan TuxNap:

   ```powershell
   tuxnap enable
   ```

3. Buka game dan tunggu 1 menit. Akan muncul notifikasi **WSL is napping**, artinya WSL sudah dimatikan sementara.
   Kalau gamenya full screen, tekan **Win + N** untuk melihat notifikasinya.
4. Tutup game dan tunggu sekitar 6 menit. Akan muncul notifikasi **WSL is awake**, artinya WSL sudah nyala lagi.
5. Jalankan lagi command di langkah 1. Container yang jalan harusnya sama seperti sebelumnya.

Riwayatnya bisa kamu lihat dengan `tuxnap log`. Ini contoh asli saat main Honkai: Star Rail:

![Log yang menunjukkan kapan WSL dimatikan dan kapan nyala lagi](images/guide-log.png)

Kalau setelah tes kamu mau kembali ke mode simulasi, jalankan `tuxnap simulate`. Kalau WSL tidak nyala lagi,
jalankan `tuxnap wake`.

## Bagian 3: notifikasi Discord (opsional)

Notifikasi TuxNap selalu muncul di Windows. Kalau kamu juga ingin menerimanya di HP, hubungkan TuxNap ke Discord.
Fitur ini butuh TuxNap versi 0.2.0-beta atau lebih baru. Cek versinya dengan `tuxnap status`.

**Siapkan channel-nya**

1. Buka Discord di komputer, lalu pilih server kamu. Belum punya server? Klik tombol **+** di sebelah kiri, lalu
   pilih **Create My Own**.
2. Klik **+** di sebelah **Text Channels**, beri nama misalnya `tuxnap-alerts`, lalu klik **Create Channel**. Kalau
   sudah punya channel yang mau dipakai, lewati langkah ini.

**Hubungkan TuxNap**

3. Buka terminal, jalankan command ini, dan **biarkan terminalnya terbuka**:

   ```powershell
   tuxnap discord
   ```

4. Kembali ke Discord. Klik nama server di kiri atas, lalu buka **Server Settings** > **Integrations** >
   **Webhooks**.
5. Klik **New Webhook**, lalu klik webhook yang baru dibuat. Pilih channel tadi, simpan kalau diminta, lalu klik
   **Copy Webhook URL**.
6. Kembali ke terminal, klik kanan satu kali untuk paste, lalu tekan **Enter**. URL-nya memang sengaja tidak
   ditampilkan.

   ![Terminal menunggu URL webhook, lalu memberi tahu bahwa pesan tes sudah masuk ke channel](images/guide-discord.png)

Kalau berhasil, pesan **TuxNap is connected** langsung muncul di channel kamu. Setelah itu, pesan baru hanya dikirim
saat ada kejadian:

| Pesan | Artinya |
|---|---|
| **WSL is napping** | Game atau aplikasi berat dibuka, dan WSL dimatikan sementara |
| **WSL is awake** | Game sudah ditutup, dan WSL nyala lagi |
| **WSL stays on** | WSL tidak dimatikan karena masih dipakai atau tidak aman. Alasannya ada di pesannya |
| **WSL did not wake up completely** | Ada container yang gagal nyala, dan TuxNap akan mencoba lagi |

Beberapa hal yang perlu kamu tahu:

- Pesan hanya dikirim di mode aktif. Kalau tidak ada pesan yang masuk, cek dulu dengan `tuxnap status`.
- Anggota channel bisa melihat game apa yang kamu mainkan dan kapan. Kalau tidak mau, pakai private channel.
- Jangan bagikan URL webhook ke siapa pun, karena orang lain bisa mengirim pesan ke channel kamu lewat URL itu.
- Muncul "That is not the address of a Discord webhook"? Berarti yang ter-paste bukan URL webhook. Ulangi dari
  langkah 3.
- Untuk mematikan notifikasi Discord, jalankan `tuxnap discord off`.

## Kirim hasil tes kamu

Isi [form hasil tes](https://github.com/darisees/TuxNap/issues/new?template=test-result.yml), atau kirim email ke
[dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=Hasil%20tes%20TuxNap). Yang perlu dikirim:

- laporan dari TuxNap. Command ini menampilkan sekaligus menyalin laporannya, jadi kamu tinggal paste dengan
  **Ctrl + V**:

  ```powershell
  tuxnap report
  ```

- nama game dan sumbernya, misalnya Steam, Epic Games, atau Riot Games
- apakah antivirus kamu menampilkan peringatan
- kalau kamu mencoba bagian 2: apakah semua container nyala lagi

Laporannya berisi versi TuxNap dan Windows, info WSL, RAM, antivirus, dan log. Nama user Windows kamu tidak ikut
ditampilkan. Form di GitHub bisa dilihat semua orang, dan log berisi nama game serta jam bermain kamu, jadi cek dulu
isinya sebelum dikirim.

## Masih bingung?

Tidak apa-apa, langsung tanya saja. Kirim email ke
[dar.haidaryahya@gmail.com](mailto:dar.haidaryahya@gmail.com?subject=Pertanyaan%20TuxNap) atau
[buat pertanyaan di GitHub](https://github.com/darisees/TuxNap/issues/new). Sebutkan kamu berhenti di langkah
berapa, dan sertakan screenshot kalau ada.

## Mau uninstall TuxNap?

Jalankan command ini:

```powershell
tuxnap uninstall
```

Program, pengaturan, dan autostart-nya langsung terhapus. File zip dan foldernya bisa kamu hapus sendiri.
