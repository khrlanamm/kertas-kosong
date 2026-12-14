# Domain kertaskosong.id

Domain dibeli di Hostinger. DNS dikelola di Cloudflare (paket Free); nameserver di Hostinger sudah diarahkan ke `jason.ns.cloudflare.com` dan `keira.ns.cloudflare.com`.

## Alamat

| Alamat | Isi | Situs Firebase Hosting |
|---|---|---|
| `kertaskosong.id` | Website | `kertas-kosong` |
| `www.kertaskosong.id` | Dialihkan ke `kertaskosong.id` | `kertas-kosong` |
| `portal.kertaskosong.id` | Portal Bimbel Ayo Kuliah | `kertas-kosong-portal` |

Alamat lama `kertas-kosong.web.app` dan `kertas-kosong-portal.web.app` tetap melayani isi yang sama. Tag canonical website menunjuk ke `kertaskosong.id`, jadi mesin pencari memakai domain baru. URL verifikasi sertifikat (`URL_VERIFIKASI_SERTIFIKAT`) sengaja tetap di `kertas-kosong-portal.web.app/v/` karena QR yang sudah tercetak memakainya.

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
| `kertaskosong.id/proposal-ayo-kuliah-2027` | Proposal kerja sama Ayo Kuliah 2027 di Google Drive |

Untuk memperbarui proposal tanpa mengubah tautan, unggah berkas baru lewat **Kelola versi** di Google Drive. ID berkas tetap sama, jadi `kertaskosong.id/proposal-ayo-kuliah-2027` langsung menuju versi terbaru. Berkas harus tetap dibagikan sebagai "Siapa saja yang memiliki link".
