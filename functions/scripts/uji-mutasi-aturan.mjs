// Uji mutasi rules program bimbel.
//
// Menyalin firestore.rules dan storage.rules ke folder sementara, menerapkan pelonggaran terencana
// satu per satu (mutan), lalu menjalankan tes matriks terhadap tiap mutan lewat variabel lingkungan
// RULES_FIRESTORE dan RULES_STORAGE (dibaca test/bantu-bimbel.mjs). Skrip GAGAL (keluar 1) bila:
//   - kontrol (rules asli) tidak lulus,
//   - jangkar mutan tidak ditemukan tepat sekali (rules berubah; perbarui daftar di bawah),
//   - mutan tidak lolos kompilasi rules (mutan tidak sah),
//   - ada mutan yang bertahan (semua tes tetap lulus) -> tes kurang ketat.
//
// Skrip membutuhkan emulator Firestore dan Storage yang sudah hidup (FIRESTORE_EMULATOR_HOST). Pakai:
//   cd functions && npm run uji:mutasi
// Opsi: --lewati-kontrol, --hanya=<id,id,...>, --daftar
import { spawn } from "node:child_process";
import { cp, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { initializeTestEnvironment } from "@firebase/rules-unit-testing";

const akar = resolve(fileURLToPath(new URL("..", import.meta.url)));
const asliFirestore = resolve(akar, "../firestore.rules");
const asliStorage = resolve(akar, "../storage.rules");
const TES_FIRESTORE = ["test/rules-bimbel-matriks.test.mjs", "test/rules-bimbel-id.test.mjs"];
const TES_STORAGE = ["test/rules-storage.test.mjs"];
const BATAS_DETIK_PER_MUTAN = 900;

const baris = (...b) => b.join("\n");

/**
 * Daftar mutan. `cari` harus muncul tepat sekali (atau `semua: true` = semua kemunculan, minimal satu).
 * `tes` bawaan: matriks Firestore untuk target firestore, tes Storage untuk target storage.
 */
const MUTAN = [
  // --- Firestore: akun dan keanggotaan
  {
    id: "F01-portalSah-tanpa-verifikasi-email",
    target: "firestore",
    deskripsi: "portalSah() selalu benar untuk akun masuk: akun sandi belum verifikasi lolos",
    cari: "return request.auth != null && request.auth.token.email_verified == true;",
    ganti: "return request.auth != null;",
  },
  {
    id: "F02-anggotaDiterima-lintas-program",
    target: "firestore",
    deskripsi: "anggotaDiterima(pid) tidak memeriksa program: anggota program lain membaca meet",
    cari: "return k.programId == pid && k.status == 'diterima';",
    ganti: "return k.status == 'diterima';",
  },
  {
    id: "F03-anggotaDiterima-tanpa-status",
    target: "firestore",
    deskripsi: "anggotaDiterima(pid) tidak memeriksa status: pendaftar menunggu membaca meet",
    cari: "return k.programId == pid && k.status == 'diterima';",
    ganti: "return k.programId == pid;",
  },
  {
    id: "F04-meet-baca-masuk",
    target: "firestore",
    deskripsi: "meet get: anggotaDiterima diganti masuk() (akun sah mana pun membaca tautan rapat)",
    cari: "allow get: if (portalSah() && anggotaDiterima(pid) && programBerjalan(pid)) || admin();",
    ganti: "allow get: if (portalSah() && programBerjalan(pid)) || admin();",
  },
  {
    id: "F05-keanggotaan-tulis-admin",
    target: "firestore",
    deskripsi: "keanggotaan bisa ditulis klien admin (eskalasi peran lewat klien)",
    cari: baris(
      "      allow read: if masuk() && (request.auth.uid == uid || admin());",
      "      allow write: if false;",
    ),
    ganti: baris(
      "      allow read: if masuk() && (request.auth.uid == uid || admin());",
      "      allow write: if masuk();",
    ),
  },
  // --- Firestore: program dan pendaftar
  {
    id: "F06-program-baca-admin-jadi-masuk",
    target: "firestore",
    deskripsi: "program read: admin() diganti masuk() (draf dan program dihapus terbaca semua orang masuk)",
    cari: "allow read: if (portalSah() && resource.data.status in ['terbit', 'selesai']) || admin();",
    ganti: "allow read: if (portalSah() && resource.data.status in ['terbit', 'selesai']) || masuk();",
  },
  {
    id: "F07-program-tulis-klien",
    target: "firestore",
    deskripsi: "program bisa ditulis admin lewat klien (seharusnya hanya Cloud Function)",
    cari: baris(
      "      allow write: if false;",
      "",
      "      // Pendaftar: dibaca pemilik",
    ),
    ganti: baris(
      "      allow write: if admin();",
      "",
      "      // Pendaftar: dibaca pemilik",
    ),
  },
  {
    id: "F08-pendaftar-admin-semua-kolom",
    target: "firestore",
    deskripsi: "admin boleh mengubah kolom pendaftar selain catatanAdmin (status, kelas)",
    cari: "request.resource.data.diff(resource.data).affectedKeys().hasOnly(['catatanAdmin', 'diperbarui'])",
    ganti: "true",
  },
  {
    id: "F09-pendaftar-collection-group-semua",
    target: "firestore",
    deskripsi: "collection group pendaftar tanpa filter pemilik: akun sah membaca pendaftar orang lain",
    cari: baris(
      "    match /{jalur=**}/pendaftar/{uid} {",
      "      allow read: if (portalSah() && resource.data.uid == request.auth.uid) || admin();",
    ),
    ganti: baris(
      "    match /{jalur=**}/pendaftar/{uid} {",
      "      allow read: if portalSah() || admin();",
    ),
  },
  // --- Firestore: pertemuan, meet, materi
  {
    id: "F10-pertemuan-tanpa-fasilitator",
    target: "firestore",
    deskripsi: "pertemuan: pemeriksaan fasilitatorSlot dilepas (akun sah mengubah catatan pertemuan mana pun)",
    cari: "&& portalSah() && fasilitatorSlot(pid, pertemuanId) && programBerjalan(pid))",
    ganti: "&& portalSah() && programBerjalan(pid))",
  },
  {
    id: "F11-pertemuan-kolom-bebas",
    target: "firestore",
    deskripsi: "pertemuan: daftar kolom yang boleh diubah fasilitator dilepas (mulai, selesai, absen bisa diubah)",
    cari: "(request.resource.data.diff(resource.data).affectedKeys().hasOnly(['catatan', 'linkRekaman', 'diperbarui', 'diperbaruiOleh'])",
    ganti: "(true",
  },
  {
    id: "F12-pertemuan-tautan-rapat-di-catatan",
    target: "firestore",
    deskripsi: "pertemuan: bukanTautanRapat dilepas dari catatan",
    cari: "&& teks(d.get('catatan', ''), 1000) && bukanTautanRapat(d.get('catatan', ''))",
    ganti: "&& teks(d.get('catatan', ''), 1000)",
  },
  {
    id: "F13-meet-host-bebas",
    target: "firestore",
    deskripsi: "hostMeet menerima host mana pun (pembatas host tautan Meet dilepas)",
    cari: String.raw`v.matches('https://(meet\\.google\\.com|zoom\\.us|(' + labelDns() + '\\.)+zoom\\.us)' + akhiranTautan())`,
    ganti: "v.matches('https://.*')",
  },
  {
    id: "F14-rekaman-zoom-jalur-bebas",
    target: "firestore",
    deskripsi: "hostRekaman menerima zoom.us dan subdomainnya dengan jalur apa pun (tautan rapat /j/ lolos sebagai rekaman)",
    cari: String.raw`|| (v.matches('https://(zoom\\.us|(' + labelDns() + '\\.)+zoom\\.us)/rec/' + karakterTautan() + '+')`,
    ganti: String.raw`|| (v.matches('https://(zoom\\.us|(' + labelDns() + '\\.)+zoom\\.us)/.*')`,
  },
  {
    id: "F15-meet-tulis-tanpa-pertemuan",
    target: "firestore",
    deskripsi: "meet create/update: exists(pertemuan) dilepas (meet yatim)",
    cari: "&& exists(dokPertemuan(pid, pertemuanId))",
    ganti: "&& true",
  },
  {
    id: "F16-materi-list-tanpa-limit",
    target: "firestore",
    deskripsi: "materi list: batas limit <= 100 dilepas",
    cari: "allow list: if portalSah() && request.query.limit <= 100\n          && resource.data.pertemuanId",
    ganti: "allow list: if portalSah()\n          && resource.data.pertemuanId",
  },
  {
    id: "F17-materi-create-tanpa-penulisUid",
    target: "firestore",
    deskripsi: "materi create: penulisUid == uid dilepas (memalsukan penulis)",
    cari: baris(
      "allow create: if materiValid(request.resource.data, pid, materiId)",
      "          && request.resource.data.penulisUid == request.auth.uid",
    ),
    ganti: "allow create: if materiValid(request.resource.data, pid, materiId)",
  },
  {
    id: "F18-materi-create-tanpa-tentor-slot",
    target: "firestore",
    deskripsi: "materi create: tentorSlot dilepas (siapa pun yang sah menulis materi)",
    cari: "tentorSlot(pid, request.resource.data.pertemuanId) && programBerjalan(pid)) || admin());",
    ganti: "programBerjalan(pid)) || admin());",
  },
  {
    id: "F19-materi-hapus-bukan-penulis",
    target: "firestore",
    deskripsi: "materi delete: pemeriksaan penulis dilepas (tentor slot menghapus materi tentor lain)",
    cari: baris(
      "      allow delete: if (resource.data.penulisUid == request.auth.uid",
      "            && portalSah() && tentorSlot(pid, resource.data.pertemuanId) && programBerjalan(pid))",
    ),
    ganti: baris(
      "      allow delete: if (true",
      "            && portalSah() && tentorSlot(pid, resource.data.pertemuanId) && programBerjalan(pid))",
    ),
  },
  {
    id: "F20-materi-path-bebas",
    target: "firestore",
    deskripsi: "materi: bentuk path berkas dilepas (path ke folder program atau pengguna lain)",
    cari: String.raw`|| d.path.matches('materi/' + pid + '/' + d.pertemuanId + '/' + materiId + '\\.[a-z0-9]{1,8}'))`,
    ganti: "|| true)",
  },
  // --- Firestore: waktu program
  {
    id: "F21-programBerjalan-tanpa-berakhir",
    target: "firestore",
    deskripsi: "programBerjalan: tenggat berakhir diabaikan (tulis setelah program berakhir)",
    cari: "&& (p.get('berakhir', null) == null || request.time < p.berakhir)",
    ganti: "",
  },
  // --- Firestore: absen, skor, koreksi, abstrak, rahasia
  {
    id: "F22-absen-tulis-klien",
    target: "firestore",
    deskripsi: "absen bisa ditulis klien akun sah (absen palsu)",
    cari: baris(
      "        allow list: if (portalSah() && request.query.limit <= 300) || admin();",
      "        allow write: if false;",
      "      }",
      "",
      "      match /skor/{uid} {",
    ),
    ganti: baris(
      "        allow list: if (portalSah() && request.query.limit <= 300) || admin();",
      "        allow write: if portalSah();",
      "      }",
      "",
      "      match /skor/{uid} {",
    ),
  },
  {
    id: "F23-absen-list-tanpa-limit",
    target: "firestore",
    deskripsi: "absen list: batas limit <= 300 dilepas",
    cari: baris(
      "      match /absen/{absenId} {",
      "        allow get: if portalSah();",
      "        allow list: if (portalSah() && request.query.limit <= 300) || admin();",
    ),
    ganti: baris(
      "      match /absen/{absenId} {",
      "        allow get: if portalSah();",
      "        allow list: if portalSah() || admin();",
    ),
  },
  {
    id: "F24-skor-list-tanpa-limit",
    target: "firestore",
    deskripsi: "skor list: batas limit <= 300 dilepas",
    cari: baris(
      "      match /skor/{uid} {",
      "        allow get: if portalSah();",
      "        allow list: if (portalSah() && request.query.limit <= 300) || admin();",
    ),
    ganti: baris(
      "      match /skor/{uid} {",
      "        allow get: if portalSah();",
      "        allow list: if portalSah() || admin();",
    ),
  },
  {
    id: "F25-koreksi-baca-semua",
    target: "firestore",
    deskripsi: "koreksi get: pemeriksaan pemilik dilepas (koreksi poin orang lain terbaca)",
    cari: "match /koreksi/{koreksiId} {\n        allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();",
    ganti: "match /koreksi/{koreksiId} {\n        allow get: if portalSah() || admin();",
  },
  {
    id: "F26-abstrak-baca-semua",
    target: "firestore",
    deskripsi: "abstrak get/list: pemilik atau staf slot diganti siapa pun (abstrak orang lain terbaca)",
    cari: "(resource.data.uid == request.auth.uid || stafSlot(pid, resource.data.pertemuanId))",
    ganti: "true",
    semua: true,
  },
  {
    id: "F27-rahasia-terbuka",
    target: "firestore",
    deskripsi: "subkoleksi rahasia (kode absen) terbaca akun sah",
    cari: "      // Slot (kelas x mapel) dengan tim pengajar",
    ganti: baris(
      "      match /pertemuan/{pertemuanId}/rahasia/{rid} {",
      "        allow read: if portalSah();",
      "      }",
      "",
      "      // Slot (kelas x mapel) dengan tim pengajar",
    ),
  },
  {
    id: "F28-coba-tulis-terbuka",
    target: "firestore",
    deskripsi: "subkoleksi coba (percobaan kode absen) bisa ditulis akun sah",
    cari: "      // Slot (kelas x mapel) dengan tim pengajar",
    ganti: baris(
      "      match /pertemuan/{pertemuanId}/coba/{cid} {",
      "        allow read, write: if portalSah();",
      "      }",
      "",
      "      // Slot (kelas x mapel) dengan tim pengajar",
    ),
  },
  // --- Firestore: bank soal
  {
    id: "F29-bank-tanpa-pemeriksaan-mapel",
    target: "firestore",
    deskripsi: "bank_soal create: pemeriksaan mapel tentor dilepas",
    cari: "        && d.mapel in k.mapel\n",
    ganti: "",
  },
  {
    id: "F30-bank-status-bebas",
    target: "firestore",
    deskripsi: "bank_soal create: tentor boleh langsung membuat soal berstatus disetujui",
    cari: "&& request.resource.data.status in ['draf', 'diajukan']\n          && request.resource.data.dibuat",
    ganti: "&& request.resource.data.dibuat",
  },
  {
    id: "F31-bank-baca-semua",
    target: "firestore",
    deskripsi: "bank_soal read: pemeriksaan penulis dilepas (kunci jawaban soal orang lain terbaca)",
    cari: "allow read: if (portalSah() && resource.data.penulisUid == request.auth.uid) || admin();",
    ganti: "allow read: if portalSah() || admin();",
  },
  {
    id: "F32-rekaman-zoom-punycode",
    target: "firestore",
    deskripsi: "hostRekaman: pemeriksaan label xn-- dilepas pada subdomain zoom.us",
    cari: "&& tanpaPunycode(v)));",
    ganti: "&& true));",
  },
  {
    id: "F33-rekaman-zoom-akhiran-longgar",
    target: "firestore",
    deskripsi: "hostRekaman: host zoom.us dicocokkan sebagai akhiran bebas (evilzoom.us/rec/ lolos)",
    cari: String.raw`(zoom\\.us|(' + labelDns() + '\\.)+zoom\\.us)/rec/`,
    ganti: String.raw`.*zoom\\.us/rec/`,
  },
  {
    id: "F34-id-pertemuan-fase-longgar",
    target: "firestore",
    deskripsi: "polaPertemuan: fase boleh 0, 00..99 (id tidak kanonik lolos)",
    cari: "_([1-9]|1[0-2])';",
    ganti: "_[0-9]{1,2}';",
  },
  // --- Firestore: alumni (Konsultasi Jurusan, A-117)
  {
    id: "F35-alumni-baca-tanpa-konsultasi",
    target: "firestore",
    deskripsi: "alumni get: konsultasiTerbuka dilepas (akun sah mana pun membaca nomor WhatsApp alumni)",
    cari: "allow get: if (portalSah() && (konsultasiTerbuka() || konsultasiSeminarTerbuka())) || admin();",
    ganti: "allow get: if portalSah() || admin();",
  },
  {
    id: "F36-alumni-list-tanpa-limit",
    target: "firestore",
    deskripsi: "alumni list: batas limit <= 300 dilepas untuk anggota",
    cari: "allow list: if (portalSah() && request.query.limit <= 300 && (konsultasiTerbuka() || konsultasiSeminarTerbuka())) || admin();",
    ganti: "allow list: if (portalSah() && (konsultasiTerbuka() || konsultasiSeminarTerbuka())) || admin();",
  },
  {
    id: "F37-konsultasi-tanpa-status",
    target: "firestore",
    deskripsi: "konsultasiTerbuka: status diterima tidak diperiksa (pendaftar menunggu membaca direktori)",
    cari: "return anggota != null && anggota.data.status == 'diterima'",
    ganti: "return anggota != null",
  },
  {
    id: "F38-konsultasi-tanpa-bendera-program",
    target: "firestore",
    deskripsi: "konsultasiTerbuka: kolom konsultasi program tidak diperiksa (anggota program yang menutupnya membaca)",
    cari: "\n        && get(dokProgram(anggota.data.programId)).data.get('konsultasi', false) == true;",
    ganti: ";",
  },
  {
    id: "F39-konsultasi-bawaan-terbuka",
    target: "firestore",
    deskripsi: "konsultasiTerbuka: program tanpa kolom konsultasi dianggap membuka Konsultasi Jurusan",
    cari: ".data.get('konsultasi', false) == true;",
    ganti: ".data.get('konsultasi', true) == true;",
  },
  {
    id: "F40-alumni-buat-tanpa-admin",
    target: "firestore",
    deskripsi: "alumni create: admin() dilepas (akun mana pun menambah orang ke direktori)",
    cari: "alumniStempelBuat(request.resource.data)\n        && admin();",
    ganti: "alumniStempelBuat(request.resource.data);",
  },
  {
    id: "F41-alumni-ubah-tanpa-admin",
    target: "firestore",
    deskripsi: "alumni update: admin() dilepas (akun mana pun mengganti nomor WhatsApp alumni)",
    cari: "alumniStempelUbah(request.resource.data, resource.data)\n        && admin();",
    ganti: "alumniStempelUbah(request.resource.data, resource.data);",
  },
  {
    id: "F42-alumni-hapus-akun-sah",
    target: "firestore",
    deskripsi: "alumni delete: admin() diganti portalSah()",
    cari: "allow delete: if admin();",
    ganti: "allow delete: if portalSah();",
  },
  {
    id: "F43-alumni-setuju-boleh-diubah",
    target: "firestore",
    deskripsi: "alumni update: setuju boleh berubah (catatan persetujuan bisa dipalsukan)",
    cari: "&& d.setuju == lama.setuju && d.setujuOleh == lama.setujuOleh",
    ganti: "&& d.setujuOleh == lama.setujuOleh",
  },
  {
    id: "F44-alumni-diperbarui-waktu-klien",
    target: "firestore",
    deskripsi: "alumni update: diperbarui tidak harus request.time",
    cari: "return d.diperbarui == request.time && d.diperbaruiOleh == request.auth.uid",
    ganti: "return d.diperbaruiOleh == request.auth.uid",
  },
  {
    id: "F45-alumni-kolom-bebas",
    target: "firestore",
    deskripsi: "alumni: daftar kolom tertutup dilepas (kolom tak dikenal lolos)",
    cari: "return d.keys().hasOnly(kolomAlumni()) && d.keys().hasAll(kolomAlumni())",
    ganti: "return d.keys().hasAll(kolomAlumni())",
  },
  {
    id: "F46-alumni-noWa-bebas",
    target: "firestore",
    deskripsi: "alumni: bentuk noWa 08... tidak diperiksa",
    cari: "&& d.noWa is string && d.noWa.matches('(08[0-9]{7,12})?')",
    ganti: "&& d.noWa is string",
  },
  {
    id: "F100-alumni-email-bebas",
    target: "firestore",
    deskripsi: "alumni: bentuk email tidak diperiksa (A-180)",
    cari: "&& d.email is string && d.email.size() <= 120 && d.email.matches('([^ @]{1,64}@[^ @]+[.][^ @]+)?')",
    ganti: "&& d.email is string",
  },
  {
    id: "F101-alumni-tiktok-bebas",
    target: "firestore",
    deskripsi: "alumni: bentuk username TikTok tidak diperiksa (A-180)",
    cari: "&& d.tiktok is string && d.tiktok.matches('([a-z0-9._]{2,24})?')",
    ganti: "&& d.tiktok is string",
  },
  {
    id: "F47-alumni-fotoPath-id-lain",
    target: "firestore",
    deskripsi: "alumni: fotoPath boleh menunjuk folder alumni lain",
    cari: "d.fotoPath.matches('alumni/' + id + '/[A-Za-z0-9_.-]{1,80}')",
    ganti: "d.fotoPath.matches('alumni/[A-Za-z0-9_-]+/[A-Za-z0-9_.-]{1,80}')",
  },
  {
    id: "F48-alumni-foto-tak-berpasangan",
    target: "firestore",
    deskripsi: "alumni: fotoUrl boleh terisi tanpa fotoPath",
    cari: "((d.fotoPath == null && d.fotoUrl == null)",
    ganti: "((d.fotoPath == null)",
  },
  {
    id: "F49-alumni-buat-setujuOleh-palsu",
    target: "firestore",
    deskripsi: "alumni create: setujuOleh tidak harus pemanggil (persetujuan atas nama admin lain)",
    cari: "&& d.setujuOleh == request.auth.uid && d.diperbaruiOleh == request.auth.uid;",
    ganti: "&& d.diperbaruiOleh == request.auth.uid;",
  },
  // --- Firestore: hadiah dan kampanye (kampanye poin, A-121)
  {
    id: "F50-hadiah-baca-semua",
    target: "firestore",
    deskripsi: "hadiah get: pemeriksaan pemilik dilepas (hadiah poin orang lain terbaca)",
    cari: "match /hadiah/{hadiahId} {\n        allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();",
    ganti: "match /hadiah/{hadiahId} {\n        allow get: if portalSah() || admin();",
  },
  {
    id: "F51-hadiah-list-semua",
    target: "firestore",
    deskripsi: "hadiah list: syarat uid pemilik dilepas (hadiah semua peserta terdaftar)",
    cari: "match /hadiah/{hadiahId} {\n        allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();\n        allow list: if (portalSah() && request.query.limit <= 300 && resource.data.uid == request.auth.uid) || admin();",
    ganti: "match /hadiah/{hadiahId} {\n        allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();\n        allow list: if (portalSah() && request.query.limit <= 300) || admin();",
  },
  {
    id: "F52-kampanye-baca-anggota",
    target: "firestore",
    deskripsi: "kampanye: baca dibuka untuk semua akun portal (keterangan internal admin terbaca)",
    cari: "match /kampanye/{kampanyeId} {\n        allow read: if admin();",
    ganti: "match /kampanye/{kampanyeId} {\n        allow read: if portalSah() || admin();",
  },
  // --- Firestore: kabar, jawaban, dan status baca kabar (A-130)
  {
    id: "F53-kabar-program-get-tanpa-status",
    target: "firestore",
    deskripsi: "kabar program get: status terbit dilepas (anggota membaca draf dan kabar ditarik)",
    cari: "allow get: if (portalSah() && resource.data.status == 'terbit' && pendaftarDiterima(pid)) || admin();",
    ganti: "allow get: if (portalSah() && pendaftarDiterima(pid)) || admin();",
  },
  {
    id: "F54-kabar-program-get-tanpa-pendaftar",
    target: "firestore",
    deskripsi: "kabar program get: pendaftarDiterima dilepas (akun sah bukan anggota membaca kabar program)",
    cari: "allow get: if (portalSah() && resource.data.status == 'terbit' && pendaftarDiterima(pid)) || admin();",
    ganti: "allow get: if (portalSah() && resource.data.status == 'terbit') || admin();",
  },
  {
    id: "F55-pendaftarDiterima-tanpa-status",
    target: "firestore",
    deskripsi: "pendaftarDiterima: status diterima dilepas (pendaftar menunggu atau ditolak membaca kabar program)",
    cari: "return get(/databases/$(database)/documents/program/$(pid)/pendaftar/$(request.auth.uid)).data.status == 'diterima';",
    ganti: "return exists(/databases/$(database)/documents/program/$(pid)/pendaftar/$(request.auth.uid));",
  },
  {
    id: "F56-kabar-program-list-tanpa-limit",
    target: "firestore",
    deskripsi: "kabar program list: batas limit <= 100 dilepas",
    cari: "allow list: if (portalSah() && request.query.limit <= 100 && resource.data.status == 'terbit' && pendaftarDiterima(pid))",
    ganti: "allow list: if (portalSah() && resource.data.status == 'terbit' && pendaftarDiterima(pid))",
  },
  {
    id: "F57-kabar-program-list-tanpa-status",
    target: "firestore",
    deskripsi: "kabar program list: saringan status terbit dilepas (anggota mendaftar draf)",
    cari: "allow list: if (portalSah() && request.query.limit <= 100 && resource.data.status == 'terbit' && pendaftarDiterima(pid))",
    ganti: "allow list: if (portalSah() && request.query.limit <= 100 && pendaftarDiterima(pid))",
  },
  {
    id: "F58-kabar-program-tulis-admin",
    target: "firestore",
    deskripsi: "kabar program: admin menulis langsung (melewati kelolaKabar dan kunci formulir)",
    cari: "allow list: if (portalSah() && request.query.limit <= 100 && resource.data.status == 'terbit' && pendaftarDiterima(pid))\n          || admin();\n        allow write: if false;",
    ganti: "allow list: if (portalSah() && request.query.limit <= 100 && resource.data.status == 'terbit' && pendaftarDiterima(pid))\n          || admin();\n        allow write: if admin();",
  },
  {
    id: "F59-kabar-umum-get-tanpa-status",
    target: "firestore",
    deskripsi: "kabar umum get: status terbit dilepas (akun sah membaca draf)",
    cari: "allow get: if (portalSah() && resource.data.status == 'terbit') || admin();",
    ganti: "allow get: if portalSah() || admin();",
  },
  {
    id: "F60-kabar-umum-list-tanpa-limit",
    target: "firestore",
    deskripsi: "kabar umum list: batas limit <= 100 dilepas",
    cari: "allow list: if (portalSah() && request.query.limit <= 100 && resource.data.status == 'terbit') || admin();",
    ganti: "allow list: if (portalSah() && resource.data.status == 'terbit') || admin();",
  },
  {
    id: "F61-kabar-umum-baca-masuk",
    target: "firestore",
    deskripsi: "kabar umum get: portalSah() diganti akun masuk (akun sandi belum verifikasi membaca)",
    cari: "allow get: if (portalSah() && resource.data.status == 'terbit') || admin();",
    ganti: "allow get: if (request.auth != null && resource.data.status == 'terbit') || admin();",
  },
  {
    id: "F62-kabar-umum-tulis-anggota",
    target: "firestore",
    deskripsi: "kabar umum: akun sah menulis langsung",
    cari: "allow list: if (portalSah() && request.query.limit <= 100 && resource.data.status == 'terbit') || admin();\n      allow write: if false;",
    ganti: "allow list: if (portalSah() && request.query.limit <= 100 && resource.data.status == 'terbit') || admin();\n      allow write: if portalSah();",
  },
  {
    id: "F63-jawaban-baca-semua",
    target: "firestore",
    deskripsi: "jawaban get: pemeriksaan pemilik dilepas (anggota membaca jawaban orang lain)",
    cari: "match /jawaban/{jawabanId} {\n        allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();\n        allow list: if (portalSah() && request.query.limit <= 300 && resource.data.uid == request.auth.uid) || admin();\n        allow write: if false;",
    ganti: "match /jawaban/{jawabanId} {\n        allow get: if portalSah() || admin();\n        allow list: if (portalSah() && request.query.limit <= 300 && resource.data.uid == request.auth.uid) || admin();\n        allow write: if false;",
  },
  {
    id: "F64-jawaban-list-tanpa-limit",
    target: "firestore",
    deskripsi: "jawaban list: batas limit <= 300 dilepas",
    cari: "match /jawaban/{jawabanId} {\n        allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();\n        allow list: if (portalSah() && request.query.limit <= 300 && resource.data.uid == request.auth.uid) || admin();\n        allow write: if false;",
    ganti: "match /jawaban/{jawabanId} {\n        allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();\n        allow list: if (portalSah() && resource.data.uid == request.auth.uid) || admin();\n        allow write: if false;",
  },
  {
    id: "F65-jawaban-tulis-pemilik",
    target: "firestore",
    deskripsi: "jawaban: pemilik menulis langsung (melewati kelolaKabar.jawab)",
    cari: "match /jawaban/{jawabanId} {\n        allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();\n        allow list: if (portalSah() && request.query.limit <= 300 && resource.data.uid == request.auth.uid) || admin();\n        allow write: if false;",
    ganti: "match /jawaban/{jawabanId} {\n        allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();\n        allow list: if (portalSah() && request.query.limit <= 300 && resource.data.uid == request.auth.uid) || admin();\n        allow write: if portalSah() && request.resource.data.uid == request.auth.uid;",
  },
  {
    id: "F66-bacaanKabar-baca-semua",
    target: "firestore",
    deskripsi: "bacaanKabar get: pemeriksaan pemilik dilepas",
    cari: "match /bacaanKabar/{uid} {\n      allow get: if portalSah() && request.auth.uid == uid;",
    ganti: "match /bacaanKabar/{uid} {\n      allow get: if portalSah();",
  },
  {
    id: "F67-bacaanKabar-tulis-akun-lain",
    target: "firestore",
    deskripsi: "bacaanKabar create/update: pemeriksaan pemilik dilepas",
    cari: "allow create, update: if portalSah() && request.auth.uid == uid\n        && bacaanKabarValid",
    ganti: "allow create, update: if portalSah()\n        && bacaanKabarValid",
  },
  {
    id: "F68-bacaanKabar-kunci-bebas",
    target: "firestore",
    deskripsi: "bacaanKabarValid: hasOnly dilepas (kunci tambahan diterima)",
    cari: "return d.keys().hasOnly(['terakhirDilihat', 'dikonfirmasi', 'diperbarui'])\n        && d.keys().hasAll",
    ganti: "return true\n        && d.keys().hasAll",
  },
  {
    id: "F69-bacaanKabar-larik-tanpa-batas",
    target: "firestore",
    deskripsi: "bacaanKabarValid: batas 200 butir dikonfirmasi dilepas",
    cari: "&& d.dikonfirmasi is list && d.dikonfirmasi.size() <= 200",
    ganti: "&& d.dikonfirmasi is list",
  },
  {
    id: "F70-bacaanKabar-waktu-masa-depan",
    target: "firestore",
    deskripsi: "bacaanKabarValid: terakhirDilihat boleh di masa depan",
    cari: "&& d.terakhirDilihat is timestamp && d.terakhirDilihat <= request.time",
    ganti: "&& d.terakhirDilihat is timestamp",
  },
  {
    id: "F71-bacaanKabar-diperbarui-bebas",
    target: "firestore",
    deskripsi: "bacaanKabarValid: diperbarui tidak harus request.time",
    cari: "&& d.dikonfirmasi.size() <= 200\n        && d.diperbarui == request.time;",
    ganti: "&& d.dikonfirmasi.size() <= 200\n        && d.diperbarui is timestamp;",
  },
  {
    id: "F72-bacaanKabar-tanpa-profil",
    target: "firestore",
    deskripsi: "bacaanKabar create/update: profil tidak harus ada (akun yang sedang dihapus menulis lagi)",
    cari: "&& bacaanKabarValid(request.resource.data)\n        && exists(dokPengguna());",
    ganti: "&& bacaanKabarValid(request.resource.data);",
  },
  {
    id: "F73-bacaanKabar-hapus-pemilik",
    target: "firestore",
    deskripsi: "bacaanKabar: pemilik boleh menghapus",
    cari: "&& bacaanKabarValid(request.resource.data)\n        && exists(dokPengguna());\n    }",
    ganti: "&& bacaanKabarValid(request.resource.data)\n        && exists(dokPengguna());\n      allow delete: if portalSah() && request.auth.uid == uid;\n    }",
  },
  // --- Firestore: sertifikat (A-149, A-153)
  {
    id: "F74-sertifikat-get-tanpa-pemilik",
    target: "firestore",
    deskripsi: "sertifikat get: pemeriksaan pemilik dilepas (akun sah mana pun membaca sertifikat lewat kodenya)",
    cari: "match /sertifikat/{kode} {\n      allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();",
    ganti: "match /sertifikat/{kode} {\n      allow get: if portalSah() || admin();",
  },
  {
    id: "F75-sertifikat-get-tanpa-verifikasi-email",
    target: "firestore",
    deskripsi: "sertifikat get: akun sandi belum verifikasi membaca miliknya",
    cari: "match /sertifikat/{kode} {\n      allow get: if (portalSah() && resource.data.uid == request.auth.uid) || admin();",
    ganti: "match /sertifikat/{kode} {\n      allow get: if (request.auth != null && resource.data.uid == request.auth.uid) || admin();",
  },
  {
    id: "F76-sertifikat-list-tanpa-limit",
    target: "firestore",
    deskripsi: "sertifikat list: batas limit dilepas",
    cari: "allow list: if (portalSah() && request.query.limit <= 50 && resource.data.uid == request.auth.uid) || admin();",
    ganti: "allow list: if (portalSah() && resource.data.uid == request.auth.uid) || admin();",
  },
  {
    id: "F77-sertifikat-list-limit-longgar",
    target: "firestore",
    deskripsi: "sertifikat list: limit 300, bukan 50",
    cari: "allow list: if (portalSah() && request.query.limit <= 50 && resource.data.uid == request.auth.uid) || admin();",
    ganti: "allow list: if (portalSah() && request.query.limit <= 300 && resource.data.uid == request.auth.uid) || admin();",
  },
  {
    id: "F78-sertifikat-list-tanpa-pemilik",
    target: "firestore",
    deskripsi: "sertifikat list: saringan uid == saya tidak diwajibkan (kode semua orang bisa dihimpun)",
    cari: "allow list: if (portalSah() && request.query.limit <= 50 && resource.data.uid == request.auth.uid) || admin();",
    ganti: "allow list: if (portalSah() && request.query.limit <= 50) || admin();",
  },
  {
    id: "F79-sertifikat-pemilik-menulis",
    target: "firestore",
    deskripsi: "sertifikat: pemilik boleh mengubah dokumennya (mis. menghidupkan lagi yang dicabut atau mengisi syaratTerpenuhi)",
    cari: "|| admin();\n      allow write: if false;\n    }\n\n    // Verifikasi publik",
    ganti: "|| admin();\n      allow update, delete: if portalSah() && resource.data.uid == request.auth.uid;\n    }\n\n    // Verifikasi publik",
  },
  {
    id: "F80-sertifikat-admin-menulis",
    target: "firestore",
    deskripsi: "sertifikat: admin menulis langsung (melewati verifikasi yang harus ikut ditulis server)",
    cari: "|| admin();\n      allow write: if false;\n    }\n\n    // Verifikasi publik",
    ganti: "|| admin();\n      allow write: if admin();\n    }\n\n    // Verifikasi publik",
  },
  {
    id: "F81-verifikasi-list-terbuka",
    target: "firestore",
    deskripsi: "verifikasi: list dibuka (semua kode bisa dihimpun)",
    cari: "allow get: if true;\n      allow list, write: if false;",
    ganti: "allow read: if true;\n      allow write: if false;",
  },
  {
    id: "F82-verifikasi-tulis-admin",
    target: "firestore",
    deskripsi: "verifikasi: admin menulis langsung (status sah palsu tanpa sertifikat)",
    cari: "allow get: if true;\n      allow list, write: if false;",
    ganti: "allow get: if true;\n      allow list: if false;\n      allow write: if admin();",
  },
  {
    id: "F83-verifikasi-wajib-login",
    target: "firestore",
    deskripsi: "verifikasi get: hanya akun sah (halaman publik tanpa login rusak)",
    cari: "allow get: if true;\n      allow list, write: if false;",
    ganti: "allow get: if portalSah();\n      allow list, write: if false;",
  },
  {
    id: "F84-berkasSertifikat-terbuka",
    target: "firestore",
    deskripsi: "berkasSertifikat: rule baru membuka get untuk akun sah (tautan berkas melewati gerbang survei)",
    cari: "allow get: if true;\n      allow list, write: if false;\n    }",
    ganti: "allow get: if true;\n      allow list, write: if false;\n    }\n    match /berkasSertifikat/{kode} {\n      allow get: if portalSah();\n    }",
  },
  // --- Firestore: penanda foto profil milik server (A-162)
  {
    id: "F85-profil-create-adaFoto",
    target: "firestore",
    deskripsi: "profil create: klien boleh membawa adaFoto (mendaftar tanpa foto)",
    cari: "&& !('adaFoto' in request.resource.data)",
    ganti: "",
  },
  {
    id: "F86-profil-update-adaFoto",
    target: "firestore",
    deskripsi: "profil update: adaFoto keluar dari kunci terlarang",
    cari: "hasAny(['peran', 'email', 'dibuat', 'adaFoto'])",
    ganti: "hasAny(['peran', 'email', 'dibuat'])",
  },
  // --- Firestore: jenis kelamin di profil (A-176)
  {
    id: "F87-profil-jenisKelamin-bebas",
    target: "firestore",
    deskripsi: "profil: jenisKelamin boleh berisi apa saja",
    cari: "&& (!('jenisKelamin' in d) || d.jenisKelamin in ['lakiLaki', 'perempuan'])",
    ganti: "",
  },
  // --- Firestore: Konsultasi Jurusan peserta seminar (A-179)
  {
    id: "F88-konsultasi-seminar-tanpa-pendaftar",
    target: "firestore",
    deskripsi: "konsultasiSeminarTerbuka: pendaftaran pemanggil di seminar itu tidak diperiksa (penunjuk saja membuka direktori)",
    cari: "&& program.data.get('konsultasi', false) == true\n        && pendaftarDiterima(pid);",
    ganti: "&& program.data.get('konsultasi', false) == true;",
  },
  {
    id: "F89-konsultasi-seminar-tanpa-status",
    target: "firestore",
    deskripsi: "konsultasiSeminarTerbuka: pendaftar menunggu atau ditolak juga membuka direktori",
    cari: "\n        && pendaftarDiterima(pid);",
    ganti: "\n        && exists(/databases/$(database)/documents/program/$(pid)/pendaftar/$(request.auth.uid));",
  },
  {
    id: "F90-konsultasi-seminar-tanpa-bendera",
    target: "firestore",
    deskripsi: "konsultasiSeminarTerbuka: kolom konsultasi seminar tidak diperiksa (seminar yang menutupnya membuka direktori)",
    cari: "return program != null && program.data.jenis == 'seminar'\n        && program.data.get('konsultasi', false) == true\n",
    ganti: "return program != null && program.data.jenis == 'seminar'\n",
  },
  {
    id: "F91-konsultasi-seminar-bawaan-terbuka",
    target: "firestore",
    deskripsi: "konsultasiSeminarTerbuka: seminar tanpa kolom konsultasi dianggap membuka Konsultasi Jurusan",
    cari: "&& program.data.get('konsultasi', false) == true\n",
    ganti: "&& program.data.get('konsultasi', true) == true\n",
  },
  {
    id: "F92-konsultasi-seminar-tanpa-jenis",
    target: "firestore",
    deskripsi: "konsultasiSeminarTerbuka: penunjuk ke program bimbel juga membuka (pendaftar bimbel tanpa keanggotaan)",
    cari: "return program != null && program.data.jenis == 'seminar'",
    ganti: "return program != null",
  },
  {
    id: "F93-penunjuk-baca-semua",
    target: "firestore",
    deskripsi: "konsultasiSeminar get: pemeriksaan pemilik dilepas",
    cari: "match /konsultasiSeminar/{uid} {\n      allow get: if portalSah() && request.auth.uid == uid;",
    ganti: "match /konsultasiSeminar/{uid} {\n      allow get: if portalSah();",
  },
  {
    id: "F94-penunjuk-tulis-akun-lain",
    target: "firestore",
    deskripsi: "konsultasiSeminar create/update: pemeriksaan pemilik dilepas (penunjuk akun lain diganti)",
    cari: "allow create, update: if portalSah() && request.auth.uid == uid\n        && konsultasiSeminarValid",
    ganti: "allow create, update: if portalSah()\n        && konsultasiSeminarValid",
  },
  {
    id: "F95-penunjuk-kunci-bebas",
    target: "firestore",
    deskripsi: "konsultasiSeminarValid: hasOnly dilepas (kunci tambahan diterima)",
    cari: "return d.keys().hasOnly(['programId', 'diperbarui']) && d.keys().hasAll",
    ganti: "return d.keys().hasAll",
  },
  {
    id: "F96-penunjuk-programId-bebas",
    target: "firestore",
    deskripsi: "konsultasiSeminarValid: bentuk id aman programId dilepas",
    cari: "&& d.programId is string && d.programId.matches('[A-Za-z0-9][A-Za-z0-9_-]{0,127}')",
    ganti: "&& d.programId is string",
  },
  {
    id: "F97-penunjuk-diperbarui-bebas",
    target: "firestore",
    deskripsi: "konsultasiSeminarValid: diperbarui tidak harus request.time",
    cari: "{0,127}')\n        && d.diperbarui == request.time;",
    ganti: "{0,127}')\n        && d.diperbarui is timestamp;",
  },
  {
    id: "F98-penunjuk-tanpa-profil",
    target: "firestore",
    deskripsi: "konsultasiSeminar create/update: profil tidak harus ada",
    cari: "&& konsultasiSeminarValid(request.resource.data)\n        && exists(dokPengguna());",
    ganti: "&& konsultasiSeminarValid(request.resource.data);",
  },
  {
    id: "F99-penunjuk-hapus-pemilik",
    target: "firestore",
    deskripsi: "konsultasiSeminar: pemilik boleh menghapus",
    cari: "&& konsultasiSeminarValid(request.resource.data)\n        && exists(dokPengguna());\n    }",
    ganti: "&& konsultasiSeminarValid(request.resource.data)\n        && exists(dokPengguna());\n      allow delete: if portalSah() && request.auth.uid == uid;\n    }",
  },
  // --- Firestore: akun yang baru dihapus (A-219)
  {
    id: "F102-profil-akun-terhapus",
    target: "firestore",
    deskripsi: "pengguna create: penanda akunDihapus tidak diperiksa (token lama membuat lagi profil akun yang sudah dihapus)",
    cari: "\n        && !exists(/databases/$(database)/documents/akunDihapus/$(uid));",
    ganti: ";",
  },
  // --- Firestore: hak admin, tautan rapat, pengerjaan, dan isi dokumen (A-222)
  {
    id: "F103-admin-tanpa-verifikasi-email",
    target: "firestore",
    deskripsi: "admin(): email terverifikasi tidak diperiksa",
    cari: "return portalSah() && exists(dokPengguna()) && get(dokPengguna()).data.peran == 'admin';",
    ganti: "return masuk() && exists(dokPengguna()) && get(dokPengguna()).data.peran == 'admin';",
  },
  {
    id: "F104-meet-get-program-selesai",
    target: "firestore",
    deskripsi: "meet get: programBerjalan dilepas (anggota program yang sudah selesai membaca tautan rapat)",
    cari: "allow get: if (portalSah() && anggotaDiterima(pid) && programBerjalan(pid)) || admin();",
    ganti: "allow get: if (portalSah() && anggotaDiterima(pid)) || admin();",
  },
  {
    id: "F105-meet-list-program-selesai",
    target: "firestore",
    deskripsi: "meet list: programBerjalan dilepas",
    cari: "allow list: if (portalSah() && request.query.limit <= 100 && anggotaDiterima(pid) && programBerjalan(pid)) || admin();",
    ganti: "allow list: if (portalSah() && request.query.limit <= 100 && anggotaDiterima(pid)) || admin();",
  },
  {
    id: "F106-pengerjaan-kosong-semua-akun",
    target: "firestore",
    deskripsi: "pengerjaan read: dokumen yang belum ada dijawab untuk semua akun masuk",
    cari: "(resource == null && sesiId.matches('.+_' + request.auth.uid))",
    ganti: "resource == null",
  },
  {
    id: "F107-materi-tautan-rapat",
    target: "firestore",
    deskripsi: "materi: tautan Meet atau Zoom rapat diterima di url",
    cari: "(tautanHttps(d.url, 500) && bukanTautanRapat(d.url))",
    ganti: "tautanHttps(d.url, 500)",
  },
  {
    id: "F108-materi-judul-rapat",
    target: "firestore",
    deskripsi: "materi: tautan Meet atau Zoom rapat diterima di judul",
    cari: " && bukanTautanRapat(d.judul)",
    ganti: "",
  },
  {
    id: "F109-profil-minat-bebas",
    target: "firestore",
    deskripsi: "profil: isi butir minat tidak diperiksa",
    cari: "(!('minat' in d) || minatSah(d.minat))",
    ganti: "(!('minat' in d) || (d.minat is list && d.minat.size() <= 3))",
  },
  {
    id: "F110-profil-minat-panjang",
    target: "firestore",
    deskripsi: "profil: panjang seluruh isi minat tidak dibatasi",
    cari: "(b[0].kampus + b[0].jurusan + b[1].kampus + b[1].jurusan + b[2].kampus + b[2].jurusan).size() <= 600;",
    ganti: "(b[0].kampus + b[0].jurusan + b[1].kampus + b[1].jurusan + b[2].kampus + b[2].jurusan) is string;",
  },
  {
    id: "F111-profil-create-dibuat-bebas",
    target: "firestore",
    deskripsi: "profil create: dibuat tidak harus request.time",
    cari: "\n        && request.resource.data.dibuat == request.time\n        && request.resource.data.diperbarui == request.time\n        && profilValid(request.resource.data)\n",
    ganti: "\n        && request.resource.data.diperbarui == request.time\n        && profilValid(request.resource.data)\n",
  },
  {
    id: "F112-profil-create-diperbarui-bebas",
    target: "firestore",
    deskripsi: "profil create: diperbarui tidak harus request.time",
    cari: "\n        && request.resource.data.dibuat == request.time\n        && request.resource.data.diperbarui == request.time\n        && profilValid(request.resource.data)\n",
    ganti: "\n        && request.resource.data.dibuat == request.time\n        && profilValid(request.resource.data)\n",
  },
  {
    id: "F113-profil-update-diperbarui-bebas",
    target: "firestore",
    deskripsi: "profil update oleh pemilik: diperbarui tidak harus request.time",
    cari: "\n          && request.resource.data.diperbarui == request.time\n          && profilValid(request.resource.data))",
    ganti: "\n          && profilValid(request.resource.data))",
  },
  {
    id: "F114-bank-jumlah-butir",
    target: "firestore",
    deskripsi: "bank_soal: jumlah pilihan dan pernyataan tidak dibatasi",
    cari: "return daftar.size() <= 20\n        && ",
    ganti: "return ",
  },
  {
    id: "F115-bank-kunci-butir-bebas",
    target: "firestore",
    deskripsi: "bank_soal: pilihan boleh membawa kunci selain id dan teks",
    cari: ".hasOnly(['id', 'teks'])",
    ganti: ".size() >= 0",
  },
  {
    id: "F116-bank-panjang-butir",
    target: "firestore",
    deskripsi: "bank_soal: panjang seluruh pilihan dan pernyataan tidak dibatasi",
    cari: ".join('').size() <= 20400;",
    ganti: ".size() >= 0;",
  },
  {
    id: "F117-bank-kunci-pg-panjang",
    target: "firestore",
    deskripsi: "bank_soal: kunci pilihan ganda sepanjang apa pun diterima",
    cari: "(tipe == 'pg' && teks(k, 20))",
    ganti: "(tipe == 'pg' && k is string)",
  },
  {
    id: "F118-bank-kunci-pgk-bebas",
    target: "firestore",
    deskripsi: "bank_soal: jumlah dan panjang kunci majemuk tidak dibatasi",
    cari: "k is list && k.size() <= 20 && k.join('').size() <= 400)",
    ganti: "k is list)",
  },
  {
    id: "F119-bank-kunci-bs-nilai",
    target: "firestore",
    deskripsi: "bank_soal: nilai kunci benar salah tidak harus true atau false",
    cari: " && k.values().hasOnly([true, false]))",
    ganti: ")",
  },
  {
    id: "F120-bank-kunci-bs-panjang",
    target: "firestore",
    deskripsi: "bank_soal: jumlah dan panjang id di kunci benar salah tidak dibatasi",
    cari: "k is map && k.size() <= 20 && k.keys().join('').size() <= 400",
    ganti: "k is map",
  },
  {
    id: "F121-bank-kunci-isian-asing",
    target: "firestore",
    deskripsi: "bank_soal: kunci isian boleh membawa kunci tambahan",
    cari: "k is map && k.keys().hasOnly(['jawaban', 'numerik', 'toleransi'])",
    ganti: "k is map",
  },
  {
    id: "F122-bank-jawaban-isian-bebas",
    target: "firestore",
    deskripsi: "bank_soal: jumlah dan panjang jawaban isian tidak dibatasi",
    cari: "k.jawaban is list && k.jawaban.size() <= 20 && k.jawaban.join('').size() <= 2000",
    ganti: "k.jawaban is list",
  },
  {
    id: "F123-bank-tipe-isian-bebas",
    target: "firestore",
    deskripsi: "bank_soal: numerik dan toleransi isian boleh bertipe apa saja",
    cari: "\n          && k.numerik is bool && k.get('toleransi', 0) is number);",
    ganti: ");",
  },
  {
    id: "F124-bank-labelBs-bebas",
    target: "firestore",
    deskripsi: "bank_soal: isi label tabel benar salah tidak diperiksa",
    cari: "(d.labelBs.size() <= 2 && teks(d.labelBs[0], 50) && (d.labelBs.size() == 1 || teks(d.labelBs[1], 50)))",
    ganti: "d.labelBs.size() <= 2",
  },
  // --- Storage
  {
    id: "S01-storage-portalSah-tanpa-verifikasi",
    target: "storage",
    deskripsi: "Storage portalSah() tanpa verifikasi email",
    cari: "return request.auth != null && request.auth.token.email_verified == true;",
    ganti: "return request.auth != null;",
  },
  {
    id: "S02-storage-admin-semua-akun",
    target: "storage",
    deskripsi: "Storage admin() benar untuk semua akun portal sah",
    cari: baris(
      "      return portalSah()",
      "        && firestore.get(/databases/(default)/documents/pengguna/$(request.auth.uid)).data.peran == 'admin';",
    ),
    ganti: "      return portalSah();",
  },
  {
    id: "S03-foto-terbuka",
    target: "storage",
    deskripsi: "foto formal peserta bisa dibaca akun masuk",
    cari: "    match /{allPaths=**} {",
    ganti: baris(
      "    match /foto/{semuaFoto=**} {",
      "      allow read: if request.auth != null;",
      "    }",
      "",
      "    match /{allPaths=**} {",
    ),
  },
  {
    id: "S04-materi-tanpa-pemilik",
    target: "storage",
    deskripsi: "materi: metadata pemilik == uid dilepas",
    cari: "\n          && request.resource.metadata.pemilik == request.auth.uid;",
    ganti: ";",
  },
  {
    id: "S05-materi-html-diizinkan",
    target: "storage",
    deskripsi: "materi: text/html (XSS tersimpan) diizinkan",
    cari: "matches('(application/pdf|",
    ganti: "matches('(text/html|application/pdf|",
  },
  {
    id: "S06-materi-ukuran-besar",
    target: "storage",
    deskripsi: "materi: batas ukuran 20 MiB dinaikkan menjadi 200 MiB",
    cari: "request.resource.size <= 20 * 1024 * 1024",
    ganti: "request.resource.size <= 200 * 1024 * 1024",
  },
  {
    id: "S07-materi-tanpa-tentor-slot",
    target: "storage",
    deskripsi: "materi create: tentorSlotIni dilepas (akun sah mengunggah ke slot mana pun)",
    cari: "(resource == null || resource.metadata.pemilik == request.auth.uid) && tentorSlotIni()) || admin());",
    ganti: "(resource == null || resource.metadata.pemilik == request.auth.uid)) || admin());",
  },
  {
    id: "S08-materi-hapus-semua",
    target: "storage",
    deskripsi: "materi delete: pemeriksaan pemilik berkas dilepas",
    cari: "allow delete: if (portalSah() && resource.metadata.pemilik == request.auth.uid && tentorSlotIni()) || admin();",
    ganti: "allow delete: if (portalSah() && tentorSlotIni()) || admin();",
  },
  {
    id: "S09-bank-hapus-pemilik",
    target: "storage",
    deskripsi: "bank delete: penulis boleh menghapus gambar di foldernya (gambar soal yang sudah diajukan atau disalin hilang)",
    cari: "allow update, delete: if false;",
    ganti: "allow update, delete: if request.auth != null && request.auth.uid == uid;",
  },
  {
    id: "S10-bank-tanpa-tentor",
    target: "storage",
    deskripsi: "bank create: keanggotaan tentor diterima dilepas",
    cari: "&& portalSah() && (admin() || tentorDiterima());",
    ganti: "&& portalSah();",
  },
  {
    id: "S11-gambar-svg-diizinkan",
    target: "storage",
    deskripsi: "gambarSoal: SVG (skrip) diizinkan",
    cari: "contentType.matches('image/(jpeg|png|webp)')",
    ganti: "contentType.matches('image/(jpeg|png|webp|svg.*)')",
  },
  {
    id: "S12-soal-list-semua",
    target: "storage",
    deskripsi: "soal list: admin diganti masuk()",
    cari: "match /soal/{ujianId}/{namaBerkas} {\n      allow get: if request.auth != null;\n      allow list: if admin();",
    ganti: "match /soal/{ujianId}/{namaBerkas} {\n      allow get: if request.auth != null;\n      allow list: if request.auth != null;",
  },
  // --- Storage: alumni (Konsultasi Jurusan, A-117)
  {
    id: "S13-alumni-tanpa-gambarAlumni",
    target: "storage",
    deskripsi: "alumni create/update: gambarAlumni() dilepas (admin mengunggah HTML atau berkas besar)",
    cari: "allow create, update: if gambarAlumni() && admin();",
    ganti: "allow create, update: if admin();",
  },
  {
    id: "S14-alumni-baca-akun-masuk",
    target: "storage",
    deskripsi: "alumni get/list: admin() diganti akun masuk (foto alumni terbaca lewat SDK)",
    cari: "allow get, list: if admin();",
    ganti: "allow get, list: if request.auth != null;",
  },
  {
    id: "S15-alumni-ukuran-besar",
    target: "storage",
    deskripsi: "gambarAlumni: batas ukuran 1 MiB dinaikkan menjadi 10 MiB",
    cari: "return request.resource.size < 1024 * 1024",
    ganti: "return request.resource.size < 10 * 1024 * 1024",
  },
  {
    id: "S16-alumni-hapus-akun-masuk",
    target: "storage",
    deskripsi: "alumni delete: admin() diganti akun masuk",
    cari: "allow create, update: if gambarAlumni() && admin();\n      allow delete: if admin();",
    ganti: "allow create, update: if gambarAlumni() && admin();\n      allow delete: if request.auth != null;",
  },
  // --- Storage: gambar ilustrasi pertanyaan pendaftaran (A-166)
  {
    id: "S17-pertanyaan-tulis-akun-masuk",
    target: "storage",
    deskripsi: "pertanyaan create/update: admin() diganti akun masuk",
    cari: "match /pertanyaan/{pid}/{namaBerkas} {\n      allow get: if request.auth != null;\n      allow list: if admin();\n      allow create, update: if gambarSoal() && admin();",
    ganti: "match /pertanyaan/{pid}/{namaBerkas} {\n      allow get: if request.auth != null;\n      allow list: if admin();\n      allow create, update: if gambarSoal() && request.auth != null;",
  },
  {
    id: "S18-pertanyaan-tanpa-gambarSoal",
    target: "storage",
    deskripsi: "pertanyaan create/update: pemeriksaan jenis dan ukuran gambar dilepas",
    cari: "match /pertanyaan/{pid}/{namaBerkas} {\n      allow get: if request.auth != null;\n      allow list: if admin();\n      allow create, update: if gambarSoal() && admin();",
    ganti: "match /pertanyaan/{pid}/{namaBerkas} {\n      allow get: if request.auth != null;\n      allow list: if admin();\n      allow create, update: if admin();",
  },
  // --- Storage: hak admin, materi, dan gambar bank (A-222)
  {
    id: "S19-storage-admin-tanpa-verifikasi",
    target: "storage",
    deskripsi: "Storage admin(): email terverifikasi tidak diperiksa",
    cari: baris(
      "      return portalSah()",
      "        && firestore.get(/databases/(default)/documents/pengguna/$(request.auth.uid)).data.peran == 'admin';",
    ),
    ganti: baris(
      "      return request.auth != null",
      "        && firestore.get(/databases/(default)/documents/pengguna/$(request.auth.uid)).data.peran == 'admin';",
    ),
  },
  {
    id: "S20-materi-hapus-bukan-tentor-slot",
    target: "storage",
    deskripsi: "materi delete: pemilik berkas yang bukan lagi tentor slot itu masih boleh menghapus",
    cari: "allow delete: if (portalSah() && resource.metadata.pemilik == request.auth.uid && tentorSlotIni()) || admin();",
    ganti: "allow delete: if (portalSah() && resource.metadata.pemilik == request.auth.uid) || admin();",
  },
  {
    id: "S21-materi-timpa-milik-lain",
    target: "storage",
    deskripsi: "materi create: berkas yang sudah ada milik tentor lain bisa ditimpa",
    cari: "(resource == null || resource.metadata.pemilik == request.auth.uid) && tentorSlotIni()) || admin());",
    ganti: "tentorSlotIni()) || admin());",
  },
  {
    id: "S22-bank-timpa",
    target: "storage",
    deskripsi: "bank create: gambar yang sudah terunggah bisa ditimpa pemilik foldernya",
    cari: "allow create: if resource == null && request.auth != null && request.auth.uid == uid && gambarSoal()",
    ganti: "allow create: if request.auth != null && request.auth.uid == uid && gambarSoal()",
  },
];

// ---------------------------------------------------------------------------------------------

function hitung(teks, cari) {
  let n = 0;
  for (let i = teks.indexOf(cari); i !== -1; i = teks.indexOf(cari, i + cari.length)) n += 1;
  return n;
}

function terapkan(teks, mutan) {
  const n = hitung(teks, mutan.cari);
  if (n === 0) throw new Error(`jangkar tidak ditemukan di ${mutan.target}.rules`);
  if (n > 1 && !mutan.semua) throw new Error(`jangkar muncul ${n} kali di ${mutan.target}.rules (harus tepat sekali)`);
  return teks.split(mutan.cari).join(mutan.ganti);
}

/** Muat rules ke emulator; gagal bila rules tidak terkompilasi. */
async function periksaKompilasi(berkasFirestore, berkasStorage) {
  const [hostFs, portFs] = process.env.FIRESTORE_EMULATOR_HOST.split(":");
  const [hostSt, portSt] = (process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? "127.0.0.1:9199").split(":");
  const env = await initializeTestEnvironment({
    projectId: "demo-kertas-kosong",
    firestore: { rules: await readFile(berkasFirestore, "utf8"), host: hostFs, port: Number(portFs) },
    storage: { rules: await readFile(berkasStorage, "utf8"), host: hostSt, port: Number(portSt) },
  });
  await env.cleanup();
}

/**
 * Jalankan `node --test` pada berkas tes sampai selesai (tidak dihentikan paksa: proses yang dimatikan
 * di tengah jalan meninggalkan sisa data di emulator dan membuat mutan berikutnya gagal semu).
 * `pembunuh` = tes bernama matriks:/redteam: pertama yang gagal karena asersi; `jumlahGagal` = jumlahnya.
 */
function jalankanTes(berkasTes, lingkungan) {
  return new Promise((selesai) => {
    const anak = spawn(process.execPath, ["--test", "--test-concurrency=1", "--test-reporter=tap", ...berkasTes], {
      cwd: akar,
      env: { ...process.env, ...lingkungan },
      stdio: ["ignore", "pipe", "pipe"],
    });
    let sisa = "";
    let keluaran = "";
    let pengumpul = null; // { nama, baris: [] } untuk blok YAML sebuah "not ok"
    let pembunuh = null;
    let jumlahGagal = 0;
    let berhenti = false;
    const batas = setTimeout(() => {
      berhenti = true;
      anak.kill("SIGKILL");
    }, BATAS_DETIK_PER_MUTAN * 1000);

    const proses = (baris) => {
      const gagal = baris.match(/^\s*not ok \d+ - (.*)$/);
      if (gagal && /^(matriks|redteam):/.test(gagal[1])) pengumpul = { nama: gagal[1], baris: [] };
      else if (pengumpul) {
        if (/^\s*\.\.\.\s*$/.test(baris)) {
          const asersi = pengumpul.baris.some((b) => /failureType: 'testCodeFailure'/.test(b));
          if (asersi) {
            jumlahGagal += 1;
            pembunuh ??= pengumpul.nama;
          }
          pengumpul = null;
        } else pengumpul.baris.push(baris);
      }
    };
    const terima = (potongan) => {
      keluaran += potongan;
      sisa += potongan;
      const bagian = sisa.split("\n");
      sisa = bagian.pop();
      bagian.forEach(proses);
    };
    anak.stdout.on("data", (d) => terima(d.toString()));
    anak.stderr.on("data", (d) => {
      keluaran += d.toString();
    });
    anak.on("close", (kode) => {
      clearTimeout(batas);
      if (sisa) proses(sisa);
      selesai({ kode, pembunuh, jumlahGagal, keluaran, dihentikan: berhenti });
    });
  });
}

const ringkasGagal = (keluaran) =>
  keluaran
    .split("\n")
    .filter((b) => /^\s*not ok /.test(b))
    .slice(0, 5)
    .join("\n");

async function utama() {
  const argumen = process.argv.slice(2);
  if (argumen.includes("--daftar")) {
    for (const m of MUTAN) console.log(`${m.id}\t${m.deskripsi}`);
    return 0;
  }
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    console.error("FIRESTORE_EMULATOR_HOST tidak diset. Jalankan lewat: npm run uji:mutasi");
    return 2;
  }
  const hanya = argumen.find((a) => a.startsWith("--hanya="))?.slice(8).split(",");
  const terpilih = hanya ? MUTAN.filter((m) => hanya.some((h) => m.id.startsWith(h))) : MUTAN;
  if (terpilih.length === 0) {
    console.error("tidak ada mutan terpilih");
    return 2;
  }

  const dir = await mkdtemp(join(tmpdir(), "mutasi-rules-"));
  const salinanFirestore = join(dir, "firestore.rules");
  const salinanStorage = join(dir, "storage.rules");
  await cp(asliFirestore, salinanFirestore);
  await cp(asliStorage, salinanStorage);
  const asli = {
    firestore: await readFile(salinanFirestore, "utf8"),
    storage: await readFile(salinanStorage, "utf8"),
  };

  const hasil = [];
  let tidakSah = 0;
  try {
    if (!argumen.includes("--lewati-kontrol")) {
      console.log("Kontrol: rules asli harus lulus seluruh tes ...");
      const k = await jalankanTes([...TES_FIRESTORE, ...TES_STORAGE], { RULES_FIRESTORE: salinanFirestore, RULES_STORAGE: salinanStorage });
      if (k.kode !== 0) {
        console.error("KONTROL GAGAL: rules asli tidak lulus tes, uji mutasi tidak bermakna.");
        console.error(ringkasGagal(k.keluaran) || k.keluaran.slice(-2000));
        return 1;
      }
      console.log("Kontrol lulus.");
    }

    for (const m of terpilih) {
      const dok = { firestore: asli.firestore, storage: asli.storage };
      try {
        dok[m.target] = terapkan(asli[m.target], m);
      } catch (galat) {
        console.error(`TIDAK SAH  ${m.id}: ${galat.message}`);
        hasil.push({ m, status: "tidak-sah" });
        tidakSah += 1;
        continue;
      }
      await writeFile(salinanFirestore, dok.firestore);
      await writeFile(salinanStorage, dok.storage);
      try {
        await periksaKompilasi(salinanFirestore, salinanStorage);
      } catch (galat) {
        console.error(`TIDAK SAH  ${m.id}: rules mutan tidak terkompilasi (${String(galat.message).slice(0, 300)})`);
        hasil.push({ m, status: "tidak-sah" });
        tidakSah += 1;
        continue;
      }
      const tes = m.tes ?? (m.target === "firestore" ? TES_FIRESTORE : TES_STORAGE);
      const mulai = Date.now();
      const r = await jalankanTes(tes, { RULES_FIRESTORE: salinanFirestore, RULES_STORAGE: salinanStorage });
      const detik = ((Date.now() - mulai) / 1000).toFixed(0);
      if (r.pembunuh) {
        console.log(`TERBUNUH   ${m.id} (${detik} dtk, ${r.jumlahGagal} tes gagal) mis. ${r.pembunuh}`);
        hasil.push({ m, status: "terbunuh", oleh: r.pembunuh });
      } else {
        console.error(`BERTAHAN   ${m.id} (${detik} dtk): ${m.deskripsi}`);
        if (r.kode !== 0) console.error(`           tes keluar ${r.kode} tanpa kegagalan asersi:\n${ringkasGagal(r.keluaran)}`);
        hasil.push({ m, status: "bertahan" });
      }
    }
  } finally {
    await rm(dir, { recursive: true, force: true });
  }

  const bertahan = hasil.filter((h) => h.status === "bertahan");
  const terbunuh = hasil.filter((h) => h.status === "terbunuh").length;
  console.log(`\nRingkasan: ${hasil.length} mutan, ${terbunuh} terbunuh, ${bertahan.length} bertahan, ${tidakSah} tidak sah.`);
  if (bertahan.length > 0) {
    console.error("Mutan bertahan (tes kurang ketat):");
    for (const b of bertahan) console.error(`  - ${b.m.id}: ${b.m.deskripsi}`);
  }
  return bertahan.length > 0 || tidakSah > 0 ? 1 : 0;
}

utama().then(
  (kode) => process.exit(kode),
  (galat) => {
    console.error(galat);
    process.exit(2);
  },
);
