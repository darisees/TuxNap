# Menerima notifikasi di Discord (opsional)

> **Need this guide in English?** [Click here](discord.md).

TuxNap selalu menampilkan notifikasinya di Windows. Kalau mau, notifikasi yang sama bisa dikirim ke channel
Discord, jadi bisa kamu lihat dari HP. Fitur ini mati sampai kamu mengikuti langkah di bawah, dan butuh sekitar
3 menit.

Yang kamu perlukan: TuxNap 0.2.0-beta atau lebih baru (cek dengan `tuxnap status`), dan server Discord tempat
kamu boleh mengatur webhook. Di server milikmu sendiri pasti boleh. Belum punya server? Tekan tombol **+** di
sisi kiri Discord, lalu pilih **Create My Own**.

Webhook adalah alamat yang membuat sebuah program bisa mengirim pesan ke satu channel. Webhook tidak bisa
membaca apa pun.

## Menghubungkannya

**1. Mulai dari terminal, dan biarkan terbuka.** Buka terminal, lalu jalankan:

```powershell
tuxnap discord
```

Sekarang terminal menunggu sebuah alamat. Jangan ditutup, dan jangan mengetik apa pun dulu.

**2. Buat webhook di Discord**, lewat aplikasi di komputer atau lewat browser. Nama menunya di sini memakai
Discord berbahasa Inggris:

1. Klik nama server kamu di kiri atas, lalu pilih **Server Settings**.
2. Pilih **Integrations**, lalu **Webhooks**.
3. Klik **New Webhook** (atau **Create Webhook**), lalu klik webhook yang baru muncul untuk membukanya.
4. Beri nama, misalnya `TuxNap`, dan pilih channel untuk pesannya.
5. Simpan kalau diminta Discord, lalu klik **Copy Webhook URL**.

**3. Kembali ke terminal tadi**, klik **kanan** satu kali untuk menempel, lalu tekan **Enter**. Alamatnya memang
tidak terlihat di layar. Itu disengaja.

Kalau berhasil, pesan "TuxNap is connected" muncul di channel kamu.

> [!TIP]
> Jalankan perintahnya dulu, baru salin alamatnya. Kalau kamu menyalin perintah setelah menyalin alamat,
> alamatnya tertimpa.

## Pesan yang akan kamu terima

| Pesan | Artinya |
|---|---|
| **WSL is napping** | Game atau aplikasi pilihanmu terbuka, dan WSL sekarang mati |
| **WSL is awake** | Kamu sudah menutupnya, dan container sedang menyala lagi |
| **... is running, WSL stays on** | WSL tidak bisa dimatikan dengan aman. Alasannya ada di pesan itu |
| **WSL did not wake up completely** | Ada container yang tidak menyala. TuxNap akan mencoba lagi |

Pesan hanya datang kalau salah satu hal itu terjadi. Dalam mode simulasi, dan kalau WSL memang sudah mati, tidak
ada yang dikirim ke Discord.

Mau melihatnya bekerja? Nyalakan TuxNap dengan `tuxnap enable`, tutup semua terminal WSL, buka game selama 1
menit, lalu tutup. Pesan pertama datang dalam 1 menit, dan pesan kedua sekitar 5 menit setelah game ditutup. WSL
benar-benar dimatikan, jadi simpan pekerjaanmu dulu.

## Yang perlu kamu tahu

- Semua orang di channel itu bisa melihat nama game kamu dan kapan kamu bermain. Pakai channel pribadi kalau kamu
  tidak mau itu terlihat.
- Jangan bagikan alamatnya, karena siapa pun yang memilikinya bisa mengirim pesan ke channel kamu. TuxNap
  menyimpannya dalam bentuk terenkripsi di komputermu. Kalau bocor, hapus webhook-nya di Discord dan buat yang baru.
- Untuk pindah channel, jalankan `tuxnap discord` lagi. Untuk berhenti, jalankan `tuxnap discord off`.

## Kalau tidak berhasil

| Yang muncul | Yang perlu dilakukan |
|---|---|
| "That is not the address of a Discord webhook" | Isi clipboard-nya bukan alamat webhook. Klik **Copy Webhook URL** lagi, lalu ulangi langkah 1 dan 3 |
| "Discord did not accept the test message" dengan 404 | Webhook-nya sudah dihapus. Buat yang baru |
| "Discord did not accept the test message" dengan pesan lain | Cek koneksi internet, lalu coba lagi |
| Sudah terhubung, tetapi tidak ada pesan | Jalankan `tuxnap status`. Harus tertulis `Mode: active`. Lalu lihat `tuxnap log` |
