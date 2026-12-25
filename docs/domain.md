# Domain kertaskosong.id

Domain dibeli di Hostinger. DNS dikelola di Cloudflare (paket Free); nameserver di Hostinger sudah diarahkan ke `jason.ns.cloudflare.com` dan `keira.ns.cloudflare.com`.

## Alamat

| Alamat | Isi | Situs Firebase Hosting |
|---|---|---|
| `kertaskosong.id` | Website | `kertas-kosong` |
| `www.kertaskosong.id` | Dialihkan ke `kertaskosong.id` | `kertas-kosong` |
| `portal.kertaskosong.id` | Portal Ayo Kuliah | `kertas-kosong-portal` |

Alamat lama `kertas-kosong.web.app` dan `kertas-kosong-portal.web.app` tetap melayani isi yang sama. Tag canonical website menunjuk ke `kertaskosong.id`, dan skrip kecil di `BaseLayout.astro` memindahkan pengunjung `kertas-kosong.web.app` dan `kertas-kosong.firebaseapp.com` ke domain itu, jadi mesin pencari memakai domain baru. Kanal pratinjau (`kertas-kosong--nama-xxxx.web.app`) tidak ikut dipindahkan. URL verifikasi sertifikat (`URL_VERIFIKASI_SERTIFIKAT`) sengaja tetap di `kertas-kosong-portal.web.app/v/` karena QR yang sudah tercetak memakainya.

## Record DNS di Cloudflare

Semua record Firebase harus **DNS only** (awan abu-abu). Bila diproksikan, Firebase gagal menerbitkan sertifikat SSL.

| Tipe | Nama | Isi | Untuk |
|---|---|---|---|
| A | `@` | `199.36.158.100` | Firebase Hosting website |
| TXT | `@` | `hosting-site=kertas-kosong` | Verifikasi Firebase Hosting |
| CNAME | `www` | `kertas-kosong.web.app` | Pengalihan www |
| CNAME | `portal` | `kertas-kosong-portal.web.app` | Firebase Hosting portal |
| TXT | `@` | `google-site-verification=...` | Google Search Console (jangan dihapus) |
| MX, TXT SPF, TXT DKIM | dikelola Email Routing | | Email Routing |

## Email

Cloudflare Email Routing meneruskan `halo@kertaskosong.id` ke `komunitaskertaskosong9@gmail.com`. Alamat tujuan harus diverifikasi lewat tautan yang dikirim Cloudflare ke Gmail tersebut. Email Routing hanya menerima; untuk membalas dari `halo@`, atur "Kirim email sebagai" di Gmail dengan server SMTP pihak lain.

## Mesin pencari

- Google Search Console: properti domain `kertaskosong.id` (mencakup website dan portal), diverifikasi lewat TXT. Sitemap: `https://kertaskosong.id/sitemap-index.xml` dan `https://portal.kertaskosong.id/sitemap.xml`.
- Website membuat `robots.txt` dan sitemap sendiri dari `site` di `apps/web/astro.config.mjs`. Portal memakai `apps/portal/web/robots.txt` dan `apps/portal/web/sitemap.xml`.
- Firebase Authentication: `portal.kertaskosong.id` ada di daftar Authorized domains.

## Tautan pendek

Tautan pendek dibuat sebagai `redirects` situs `kertas-kosong` di `firebase.json`, dengan tipe 302 supaya tujuannya bisa diganti tanpa tertahan cache browser.

| Tautan | Tujuan |
|---|---|
| `kertaskosong.id/daftar/seminar` | Halaman info Seminar Ayo Kuliah 2027 di website. Tombol daftarnya langsung ke formulir portal |
| `kertaskosong.id/daftar/peserta`, `/daftar/tentor`, `/daftar/fasilitator` | Formulir Bimbel Ayo Kuliah 2027 di portal |
| `kertaskosong.id/proposal-ayo-kuliah-2027` | Proposal kerja sama Ayo Kuliah 2027 di Google Drive |
| `kertaskosong.id/donasi` | Bagian donasi di halaman Ayo Terlibat |
| `kertaskosong.id/twibbon` | Twibbon yang sedang dipakai |
| `kertaskosong.id/portal`, `/masuk`, `/pengumuman`, `/cbt` | Halaman depan portal |
| `kertaskosong.id/verifikasi` | Pemeriksaan keaslian sertifikat dan surat di portal |
| `kertaskosong.id/seminar`, `/pendaftaran`, `/Daftar`, `/Panduan-relawan`, `/program/seminar-ayo-kuliah-2027`, `/program/bimbel-ayo-kuliah-2027` | Tebakan alamat dan huruf besar otomatis dari HP, diarahkan ke halaman yang benar |

Empat alamat `/daftar/<peran>` dan `/panduan-relawan` sudah dicetak di poster dan kode QR, jadi alamatnya tidak boleh diganti. Yang boleh diganti hanya tujuannya.

`/daftar/seminar` sengaja lewat website dulu. Halaman info seminar jauh lebih ringan daripada portal, jadi pemindai QR dengan sinyal lemah tetap mendapat jam, tempat, dan cara mendaftar. Setelah semua pendaftaran selesai (1 Februari 2027), arahkan keempat alamat itu ke `/daftar`, supaya pemindai poster lama melihat keterangan bahwa pendaftaran sudah ditutup.

Untuk memperbarui proposal tanpa mengubah tautan, unggah berkas baru lewat **Kelola versi** di Google Drive. ID berkas tetap sama, jadi `kertaskosong.id/proposal-ayo-kuliah-2027` langsung menuju versi terbaru. Berkas harus tetap dibagikan sebagai "Siapa saja yang memiliki link".
