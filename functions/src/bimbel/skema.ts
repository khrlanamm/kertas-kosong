/**
 * Skema dan kontrak mesin Program Bimbel (kontrak versi 1.2, docs/program-bimbel.md).
 *
 * Modul ini MURNI: tanpa Firebase, tanpa jam global, tanpa efek samping. Semua nama koleksi, nama callable,
 * aksi, enum, batas, pola, registri, dan pembantu validasi ada di sini. `apps/portal/lib/data/bimbel/kontrak.dart`
 * DIHASILKAN dari berkas ini (`npm run kontrak:dart`); jangan menulis angka kembar di tempat lain.
 * Bila angka di sini berbeda dari dokumen kontrak, dokumen yang benar.
 */

// ---------------------------------------------------------------------------------------------
// 1. Versi dan enum
// ---------------------------------------------------------------------------------------------

export const VERSI_KONTRAK = "1.2";

/**
 * Versi teks persetujuan; `data.setuju.versi` harus SAMA PERSIS (bagian 3). Sejak A-145 berbentuk tanggal `YYYY-MM-DD` (hari
 * terbit kebijakan); versi lama `YYYY-MM` yang sudah tersimpan tetap sah sebagai data. Versi baru harus SELALU lebih besar
 * (urutan teks) daripada semua versi di `RIWAYAT_VERSI_KEBIJAKAN`; tes kontrak menjaganya.
 */
export const VERSI_KEBIJAKAN = "2026-12-08";

/** Versi persetujuan yang pernah dipakai, urut dari yang terlama; yang terakhir adalah `VERSI_KEBIJAKAN` (A-145). */
export const RIWAYAT_VERSI_KEBIJAKAN = ["2026-12", "2026-12-05", VERSI_KEBIJAKAN] as const;

export const ENUM = {
  peran: ["peserta", "tentor", "fasilitator"],
  jenisProgram: ["seminar", "bimbel"],
  statusProgram: ["draf", "terbit", "selesai", "dihapus"],
  statusPendaftar: ["menunggu", "diterima", "ditolak"],
  statusKeanggotaan: ["menunggu", "diterima"],
  statusAbstrak: ["diajukan", "diterima", "ditolak"],
  statusKampanye: ["aktif", "dibatalkan"],
  statusBank: ["draf", "diajukan", "perlu_revisi", "disetujui"],
  tampilNama: ["singkat", "lengkap"],
  seleksi: ["manual", "otomatis"],
  jenisMateri: ["tautan", "berkas", "catatan"],
  statusAbsen: ["berhasil", "sudahAbsen"],
  alasanAbsen: [
    "programTidakAktif",
    "bukanAnggota",
    "bukanPeserta",
    "belumDapatKelas",
    "absenTutup",
    "terlaluBanyak",
    "terkunci",
    "kodeTidakValid",
    "abstrakDiterima",
    // Absen seminar (tanpa pertemuanId): belum mendaftar, atau pendaftarannya masih menunggu.
    "belumDaftar",
    "belumDiterima",
  ],
  /** Cara hadir seminar (`pendaftar.hadir.cara`): token QR, kode 6 digit, atau dicatat admin. */
  caraHadir: ["qr", "kode", "manual"],
  tipeSoal: ["pg", "pgk", "bs", "isian"],
  tahapKesiapan: ["terbit", "bukaPendaftaran", "mulaiKelas"],
  jenisBentrok: ["kelas", "orang"],
  /** Peran pelaku `geserJadwal` di `pertemuan.riwayatJadwal` (peran, bukan uid: registri penghapusan tidak berubah). */
  olehPeran: ["admin", "fasilitator"],
  /** Jenjang di profil akun (A-160): SMA, Gap Year, S1 (D3 dan D4 ikut S1), S2. */
  jenjang: ["sma", "gapYear", "s1", "s2"],
  /** Kelas di profil jenjang SMA (A-160). */
  kelasSma: ["X", "XI", "XII"],
  /** Jenis kelamin di profil akun (A-176). Wajib di formulir Profil, tidak diperiksa `periksaProfil`: akun lama boleh kosong. */
  jenisKelamin: ["lakiLaki", "perempuan"],
  jenisTautan: ["meet", "rekaman", "materi"],
  /** Tahap unggah Foto Profil yang gagal, di laporan `ambilFoto.laporGagal` (A-187). */
  tahapFoto: ["pilih", "potong", "kirim"],
  // Kabar dan formulir (A-130)
  statusKabar: ["draf", "terbit", "ditarik"],
  jenisKabar: ["info", "formulir"],
  jenisPertanyaanKabar: ["pilihan", "teks", "berkas"],
  /** Jenis pertanyaan pendaftaran (A-165): `berkas` hanya PDF, `gambar` hanya JPG, PNG, atau WebP. */
  jenisPertanyaanPendaftaran: ["pilihan", "teks", "berkas", "gambar"],
  // `penerimaan` (A-183): pesan penerimaan satu peran, id `penerimaan-<peran>`, dibuat lewat `kelolaKabar.penerimaanSimpan`.
  sumberKabar: ["admin", "jadwal", "penerimaan"],
  // Sertifikat terverifikasi (A-149)
  statusSertifikat: ["aktif", "dicabut"],
  /** Jenis dokumen `verifikasi/{kode}` (A-178): tanpa kolom `jenis` = sertifikat; `surat` = surat resmi komunitas. */
  jenisVerifikasi: ["sertifikat", "surat"],
  /** `details.alasan` galat `kelolaKabar.sertifikatBuka` (`failed-precondition`). */
  alasanSertifikat: ["dicabut", "belumTerbuka", "belumAdaBerkas", "survei"],
  /** `dilewati[].alasan` keluaran `sertifikatSiapkan` dan `sertifikatTautan`. */
  alasanLewatSertifikat: ["bukanAnggota", "belumHadir", "sudahAda", "nomorDipakai", "tidakAda", "dicabut"],
} as const;

type NilaiEnum<K extends keyof typeof ENUM> = (typeof ENUM)[K][number];
export type Peran = NilaiEnum<"peran">;
export type JenisProgram = NilaiEnum<"jenisProgram">;
export type StatusProgram = NilaiEnum<"statusProgram">;
export type StatusPendaftar = NilaiEnum<"statusPendaftar">;
export type StatusKeanggotaan = NilaiEnum<"statusKeanggotaan">;
export type StatusAbstrak = NilaiEnum<"statusAbstrak">;
export type StatusKampanye = NilaiEnum<"statusKampanye">;
export type StatusBank = NilaiEnum<"statusBank">;
export type TampilNama = NilaiEnum<"tampilNama">;
export type Seleksi = NilaiEnum<"seleksi">;
export type JenisMateri = NilaiEnum<"jenisMateri">;
export type StatusAbsen = NilaiEnum<"statusAbsen">;
export type AlasanAbsen = NilaiEnum<"alasanAbsen">;
export type CaraHadir = NilaiEnum<"caraHadir">;
export type TipeSoalBank = NilaiEnum<"tipeSoal">;
export type TahapKesiapan = NilaiEnum<"tahapKesiapan">;
export type JenisTautan = NilaiEnum<"jenisTautan">;
export type OlehPeran = NilaiEnum<"olehPeran">;
export type Jenjang = NilaiEnum<"jenjang">;
export type JenisKelamin = NilaiEnum<"jenisKelamin">;
export type TahapFoto = NilaiEnum<"tahapFoto">;
export type StatusKabar = NilaiEnum<"statusKabar">;
export type JenisKabar = NilaiEnum<"jenisKabar">;
export type JenisPertanyaanKabar = NilaiEnum<"jenisPertanyaanKabar">;
export type JenisPertanyaanPendaftaran = NilaiEnum<"jenisPertanyaanPendaftaran">;
export type SumberKabar = NilaiEnum<"sumberKabar">;
export type StatusSertifikat = NilaiEnum<"statusSertifikat">;
export type AlasanSertifikat = NilaiEnum<"alasanSertifikat">;
export type AlasanLewatSertifikat = NilaiEnum<"alasanLewatSertifikat">;

// ---------------------------------------------------------------------------------------------
// 2. Nama koleksi, callable, aksi
// ---------------------------------------------------------------------------------------------

export const KOLEKSI = {
  pengguna: "pengguna",
  ujian: "ujian",
  program: "program",
  keanggotaan: "keanggotaan",
  bankSoal: "bank_soal",
  /** Direktori Konsultasi Jurusan (global, bukan anak program; A-117). */
  alumni: "alumni",
  /** Kabar umum `kabar/{id}` (akar) dan kabar program `program/{pid}/kabar/{id}` (anak program) memakai nama yang sama (A-130). */
  kabar: "kabar",
  /** Status baca kabar `bacaanKabar/{uid}` (akar, ditulis klien pemiliknya; A-130). */
  bacaanKabar: "bacaanKabar",
  /** Penunjuk seminar Konsultasi Jurusan `konsultasiSeminar/{uid}` (akar, ditulis klien pemiliknya; A-179). */
  konsultasiSeminar: "konsultasiSeminar",
  /** Sertifikat pribadi `sertifikat/{kode}` (akar; pemilik dan admin membaca, hanya server menulis; A-149). */
  sertifikat: "sertifikat",
  /** Tautan berkas sertifikat `berkasSertifikat/{kode}` (akar; tanpa rule, hanya server; A-149). */
  berkasSertifikat: "berkasSertifikat",
  /** Data verifikasi publik `verifikasi/{kode}` (akar; `get` tanpa login, tanpa list; A-149). */
  verifikasi: "verifikasi",
  /** Penanda akun yang baru dihapus `akunDihapus/{uid}` `{pada}` (akar; tanpa rule, hanya server; A-219). */
  akunDihapus: "akunDihapus",
  // anak `program/{pid}`
  pendaftar: "pendaftar",
  catatanInternal: "catatanInternal",
  slot: "slot",
  pertemuan: "pertemuan",
  meet: "meet",
  materi: "materi",
  absen: "absen",
  skor: "skor",
  koreksi: "koreksi",
  abstrak: "abstrak",
  kampanye: "kampanye",
  hadiah: "hadiah",
  /** Jawaban formulir kabar `program/{pid}/jawaban/{kabarId}_{uid}` (A-130). */
  jawaban: "jawaban",
  // anak `program/{pid}/pertemuan/{id}`
  rahasia: "rahasia",
  coba: "coba",
} as const;

/** Subkoleksi langsung `program/{pid}`. Dipakai kaskade hapus program dan hapus akun. */
export const KOLEKSI_ANAK_PROGRAM = [
  "pendaftar",
  "catatanInternal",
  "slot",
  "pertemuan",
  "meet",
  "materi",
  "absen",
  "skor",
  "koreksi",
  "abstrak",
  "kampanye",
  "hadiah",
  "kabar",
  "jawaban",
] as const;

/** Subkoleksi `program/{pid}/pertemuan/{id}` (dokumen server-only, tidak terbaca klien). */
export const KOLEKSI_ANAK_PERTEMUAN = ["rahasia", "coba"] as const;

/** Id dokumen tunggal di `rahasia`. */
export const DOKUMEN_KUNCI = "kunci";

/** Nama koleksi lama yang datanya masih ada di produksi: tidak boleh dipakai ulang (invarian 10). */
export const KOLEKSI_LAMA = ["rekaman", "kehadiran", "jadwal_tryout", "tautan_penting", "tryout"] as const;

/** Subkoleksi lama yang dipensiunkan (rule dihapus). */
export const KOLEKSI_DIPENSIUNKAN = ["jadwal"] as const;

export const CALLABLE = {
  // baru
  kelolaProgram: "kelolaProgram",
  hapusProgram: "hapusProgram",
  kelolaPendaftar: "kelolaPendaftar",
  kelolaPresensi: "kelolaPresensi",
  hitungUlangSkor: "hitungUlangSkor",
  kodeAbsen: "kodeAbsen",
  absen: "absen",
  kelolaAbstrak: "kelolaAbstrak",
  kelolaBankSoal: "kelolaBankSoal",
  ambilFoto: "ambilFoto",
  keluarProgram: "keluarProgram",
  waktuServer: "waktuServer",
  kelolaKabar: "kelolaKabar",
  // lama yang berubah
  daftarProgram: "daftarProgram",
  batalDaftarProgram: "batalDaftarProgram",
  hapusPendaftarProgram: "hapusPendaftarProgram",
  hapusAkunSaya: "hapusAkunSaya",
} as const;
export type NamaCallable = keyof typeof CALLABLE;

/** Fungsi terjadwal (bukan callable). */
export const FUNGSI_TERJADWAL = { retensi: "retensi" } as const;

/** Callable berparameter `aksi` dan daftar aksinya (bagian 8). */
export const AKSI = {
  kelolaProgram: ["simpan", "salin", "pratinjauHapus", "buatPertemuan", "aturJadwal", "kesiapan", "isiDataUji", "turunkanRekaman"],
  kelolaPendaftar: ["putuskan", "bagiKelas", "hapus", "aturSlot"],
  kelolaPresensi: [
    "buka",
    "tutup",
    "bonus",
    "manual",
    "hapusHadir",
    "cariPeserta",
    "koreksi",
    "resetCoba",
    // Absen seminar (admin saja): satu absen per program, tanpa pertemuan.
    "bukaSeminar",
    "tutupSeminar",
    "hadirSeminar",
    "hapusHadirSeminar",
    // Kampanye poin (admin saja): hadiah poin bernama untuk beberapa peserta sekaligus.
    "kampanyeSimpan",
    "hadiahAtur",
    "kampanyeBatal",
    // Geser jadwal satu pertemuan dengan alasan (fasilitator slot atau admin; A-122).
    "geserJadwal",
  ],
  kelolaAbstrak: ["kirim", "tinjau"],
  kelolaBankSoal: ["salinKeTryout"],
  // Kabar dan formulir (A-130): enam aksi admin, pesan penerimaan (A-183, admin), lalu dua aksi anggota. Sertifikat (A-151, A-152, A-157): sembilan aksi admin
  // berawalan `sertifikat` (tiga terakhir untuk sertifikat tambahan), lalu satu aksi pemegang (`sertifikatBuka`).
  kelolaKabar: [
    "simpan",
    "terbit",
    "tarik",
    "hapus",
    "hasil",
    "ambilBerkasJawaban",
    "penerimaanSimpan",
    "jawab",
    "ambilBerkas",
    "sertifikatCalon",
    "sertifikatSiapkan",
    "sertifikatUbah",
    "sertifikatTautan",
    "sertifikatCabut",
    "sertifikatDaftar",
    "sertifikatTambahan",
    "sertifikatSambung",
    "sertifikatHapus",
    "sertifikatBuka",
  ],
  // Foto profil akun (A-141): `aksi` OPSIONAL. Tanpa `aksi` = foto pendaftar di satu program (A-126).
  ambilFoto: ["akun", "akunSimpan", "jawaban", "akunAdmin", "laporGagal"],
} as const;

/**
 * Callable ber-aksi yang tetap menerima panggilan TANPA `aksi` dengan bentuk lamanya (skema `SKEMA_CALLABLE[callable]`):
 * `ambilFoto` dipakai portal lama dan tampilan admin per program (A-141).
 */
export const AKSI_OPSIONAL = ["ambilFoto"] as const;

/**
 * Konfigurasi runtime per fungsi (bagian 8.0). `minInstances: null` = parameter deploy (`MIN_ABSEN`, bawaan 0).
 * `cpu: 1` wajib untuk concurrency > 1 (firebase-functions menolak cpu pecahan dengan concurrency lebih dari 1).
 */
export const KONFIGURASI_FUNGSI = {
  kelolaProgram: { timeoutSeconds: 300, memori: "512MiB", cpu: 1, concurrency: 20, maxInstances: 10, minInstances: 0 },
  hapusProgram: { timeoutSeconds: 540, memori: "512MiB", cpu: null, concurrency: 1, maxInstances: 3, minInstances: 0 },
  kelolaPendaftar: { timeoutSeconds: 300, memori: "512MiB", cpu: 1, concurrency: 20, maxInstances: 10, minInstances: 0 },
  kelolaPresensi: { timeoutSeconds: 60, memori: "256MiB", cpu: 1, concurrency: 20, maxInstances: 20, minInstances: 0 },
  hitungUlangSkor: { timeoutSeconds: 300, memori: "512MiB", cpu: null, concurrency: 1, maxInstances: 3, minInstances: 0 },
  kodeAbsen: { timeoutSeconds: 30, memori: "256MiB", cpu: 1, concurrency: 40, maxInstances: 10, minInstances: 0 },
  absen: { timeoutSeconds: 30, memori: "512MiB", cpu: 1, concurrency: 40, maxInstances: 20, minInstances: null },
  kelolaAbstrak: { timeoutSeconds: 60, memori: "256MiB", cpu: 1, concurrency: 40, maxInstances: 10, minInstances: 0 },
  kelolaBankSoal: { timeoutSeconds: 300, memori: "512MiB", cpu: 1, concurrency: 10, maxInstances: 5, minInstances: 0 },
  ambilFoto: { timeoutSeconds: 60, memori: "512MiB", cpu: 1, concurrency: 20, maxInstances: 10, minInstances: 0 },
  keluarProgram: { timeoutSeconds: 120, memori: "512MiB", cpu: 1, concurrency: 10, maxInstances: 5, minInstances: 0 },
  waktuServer: { timeoutSeconds: 10, memori: "256MiB", cpu: 1, concurrency: 80, maxInstances: 10, minInstances: 0 },
  daftarProgram: { timeoutSeconds: 120, memori: "1GiB", cpu: 1, concurrency: 10, maxInstances: 10, minInstances: 0 },
  batalDaftarProgram: { timeoutSeconds: 60, memori: "256MiB", cpu: 1, concurrency: 40, maxInstances: 10, minInstances: 0 },
  kelolaKabar: { timeoutSeconds: 120, memori: "512MiB", cpu: 1, concurrency: 10, maxInstances: 10, minInstances: 0 },
  retensi: { timeoutSeconds: 540, memori: "512MiB", cpu: null, concurrency: null, maxInstances: 1, minInstances: null },
} as const;

// ---------------------------------------------------------------------------------------------
// 3. Batas, pola, nilai bawaan
// ---------------------------------------------------------------------------------------------

const MiB = 1024 * 1024;

export const BATAS = {
  idKelasMaks: 10,
  idMapelMaks: 12,
  mapelNamaMaks: 100,
  mapelSingkatanMaks: 12,
  faseNamaMaks: 60,
  kelasMaks: 4,
  mapelMaks: 10,
  pertemuanProgramMaks: 100,
  slotProgramMaks: 40,
  idDokumenMaks: 128,
  faseMin: 1,
  faseMaks: 12,
  judulProgramMin: 1,
  judulProgramMaks: 120,
  deskripsiMaks: 5000,
  panduanMaks: 5000,
  infoPendaftaranMaks: 5000,
  /** Username Instagram profil tanpa `@` (A-170). */
  instagramMaks: 30,
  kuotaMin: 1,
  kuotaMaks: 300,
  // Pertanyaan pendaftaran (A-165). Label, opsi, dan nama berkas memakai batas formulir kabar.
  /** Pertanyaan per peran. */
  pendaftaranPertanyaanMaks: 15,
  /** Pertanyaan unggahan (berkas dan gambar) per peran. */
  pendaftaranBerkasMaks: 5,
  pendaftaranKeteranganMaks: 2000,
  pendaftaranOpsiMaks: 20,
  pendaftaranTeksMaks: 3000,
  /** Jumlah byte semua berkas dalam satu panggilan `daftarProgram`. */
  pendaftaranBerkasTotalByte: 8 * MiB,
  berakhirMinHari: 7,
  bukaAbsenSebelumMenit: 60,
  bukaAbsenSesudahMenit: 180,
  durasiPertemuanMinMenit: 15,
  durasiPertemuanMaksMenit: 360,
  kodeGagalBeruntunKunci: 5,
  kodeKunciMenit: 5,
  kodeJumlahKunciMenetap: 3,
  kodeTebakanMaks: 15,
  kodeDigit: 6,
  tokenPanjang: 16,
  kodeBerlakuDepan: 5,
  /** Lama absen seminar terbuka per pembukaan (menit). */
  absenSeminarMenit: 240,
  /** Alamat jalan di profil; provinsi, kabupaten atau kota, dan kode pos terpisah (A-160). */
  alamatMin: 5,
  alamatMaks: 300,
  abstrakMin: 100,
  abstrakMaks: 1500,
  tautanMaks: 500,
  catatanPertemuanMaks: 1000,
  judulPertemuanMaks: 120,
  materiPerPertemuanMaks: 20,
  materiJudulMin: 1,
  materiJudulMaks: 120,
  materiTeksMaks: 5000,
  materiUrlMaks: 500,
  materiNamaMaks: 200,
  materiTipeMaks: 100,
  materiUkuranMaksByte: 20 * MiB,
  fotoMaksByte: 1.5 * MiB,
  ambilFotoMaksByte: 2 * MiB,
  catatanAdminMaks: 500,
  catatanInternalMaks: 2000,
  catatanAbstrakMaks: 1000,
  koreksiDeltaMaks: 1000,
  koreksiAlasanMin: 3,
  koreksiAlasanMaks: 200,
  kampanyeJudulMin: 3,
  kampanyeJudulMaks: 100,
  kampanyeKeteranganMaks: 500,
  hadiahPoinMaks: 1000,
  hadiahCatatanMaks: 100,
  hadiahDaftarMaks: 100,
  /** `geserJadwal` (A-122): alasan setelah dipangkas, dan panjang `pertemuan.riwayatJadwal`. */
  geserAlasanMin: 5,
  geserAlasanMaks: 200,
  riwayatJadwalMaks: 20,
  /**
   * Foto formal akun (A-142, A-143): paling banyak pendaftaran milik satu uid yang diperiksa saat menyalin foto akun ke
   * pendaftaran yang masih berjalan. Satu orang hanya punya satu
   * pendaftaran bimbel aktif (invarian 2), jadi batas ini jauh di atas kebutuhan; sisanya dilewati dan dicatat di log.
   */
  fotoAkunPendaftarMaks: 20,
  /** `ambilFoto {aksi: 'akunAdmin'}` (A-181): paling banyak uid per panggilan, dan total byte foto dalam satu jawaban. */
  fotoAkunAdminUidMaks: 10,
  /** Batas kueri collection-group semua pendaftaran di menu Pengguna admin (A-182). */
  pendaftarSemuaMaks: 5000,
  /**
   * Batas kueri pendaftar aktif satu program di layar admin (A-212). Bimbel paling banyak 900 (kuota maksimum x tiga peran); seminar
   * boleh tanpa batas kuota. Di atas batas ini sebagian orang tidak terbaca, tidak menurut urutan daftar.
   */
  pendaftarAktifMaks: 3000,
  fotoAkunAdminTotalMaksByte: 6 * MiB,
  /** `ambilFoto {aksi: 'laporGagal'}` (A-187): batas angka laporan. Ukuran longgar karena berkas yang ditolak pemilih bisa besar. */
  laporFotoUkuranMaksByte: 1024 * MiB,
  laporFotoPercobaanMaks: 10,
  laporFotoLamaMaksMs: 600_000,
  laporFotoTundaMaksMs: 7 * 86_400_000,
  limitDaftar300: 300,
  limitDaftar100: 100,
  limitPertemuan: 100,
  limitSlot: 40,
  limitMeet: 100,
  putuskanMaks: 300,
  aturJadwalMaks: 100,
  aturSlotMin: 1,
  aturSlotMaks: 40,
  bonusDaftarMaks: 100,
  bonusPotonganTransaksi: 20,
  cariPesertaKueriMin: 2,
  cariPesertaHasilMaks: 20,
  hitungUlangHalaman: 40,
  salinKeTryoutMaks: 100,
  isiDataUjiMaks: 300,
  usiaDewasa: 18,
  usiaPesertaMin: 12,
  usiaPesertaMaks: 80,
  /** Tahun masuk kuliah dan tahun lulus sekolah paling lama yang diterima. */
  angkatanMin: 1980,
  namaMaks: 100,
  sekolahMaks: 150,
  kotaMaks: 100,
  provinsiMaks: 100,
  negaraMaks: 100,
  kampusMaks: 150,
  fakultasMaks: 150,
  prodiMaks: 150,
  minatTeksMaks: 100,
  minatMin: 1,
  minatMaks: 3,
  pilihanMapelMin: 1,
  pilihanMapelMaks: 3,
  pengalamanMaks: 1000,
  bankTeksMaks: 5000,
  bankOpsiMaks: 1000,
  bankPembahasanMaks: 5000,
  bankDipakaiDiMaks: 500,
  // Konsultasi Jurusan (A-117)
  alumniTeksMaks: 150,
  alumniLabelMaks: 80,
  alumniEmailMaks: 120,
  alumniFotoUrlMaks: 1000,
  alumniFotoMaksByte: 1 * MiB,
  alumniFotoSisiMaks: 1080, // sisi foto persegi hasil potong di klien; server tidak memakainya
  limitAlumni: 300,
  // Seluruh bank soal di layar admin (A-188): nomor, jumlah per status, dan filter dihitung di klien dari satu kueri.
  limitBankSoal: 1000,
  // Kabar dan formulir (A-130)
  kabarJudulMin: 3,
  kabarJudulMaks: 120,
  kabarIsiMaks: 5000,
  kabarPertanyaanMaks: 20,
  kabarLabelMaks: 200,
  kabarKeteranganMaks: 300,
  kabarOpsiMin: 2,
  kabarOpsiMaks: 10,
  kabarOpsiLabelMaks: 100,
  kabarTeksMaks: 2000,
  /** Label tombol konfirmasi pesan penerimaan berjenis pengumuman (A-183). */
  kabarLabelKonfirmasiMaks: 40,
  kabarTeksBawaan: 300,
  kabarBerkasMaks: 2,
  jawabanBerkasMaksByte: 2 * MiB,
  jawabanBerkasNamaMaks: 200,
  bacaanDikonfirmasiMaks: 200,
  limitKabar: 100,
  limitKabarAdmin: 200,
  limitJawabanSaya: 100,
  limitJawabanKabar: 900,
  // Sertifikat terverifikasi (A-149)
  sertifikatKodePanjang: 12,
  sertifikatNomorMaks: 60,
  sertifikatTemplatMaks: 50,
  sertifikatNomorDigit: 3,
  sertifikatNamaMaks: 100,
  sertifikatPeranLabelMaks: 60,
  sertifikatKeteranganMaks: 200,
  sertifikatPeriodeMaks: 200,
  // Verifikasi surat resmi (A-178)
  suratLampiranMaks: 100,
  suratPenandaTanganMaks: 300,
  sertifikatAlasanMin: 5,
  sertifikatAlasanMaks: 200,
  sertifikatSiapkanMaks: 100,
  sertifikatTautanMaks: 300,
  limitSertifikatSaya: 50,
  limitSertifikatProgram: 1000,
} as const;

export const POIN_BAWAAN = {
  hadir: 10,
  lintasKelas: 0,
  bonusMaks: 5,
  kodeDetik: 60,
  absenMenit: 120,
  abstrak: 5,
  abstrakHari: 14,
} as const;

/**
 * Label HMAC kode absen seminar: dipakai `kodeJendela.ts` sebagai pengganti pertemuanId (seminar tidak punya pertemuan).
 * Bukan bentuk id pertemuan, jadi kode seminar tidak bisa bertabrakan dengan kode pertemuan bimbel.
 */
export const LABEL_KODE_SEMINAR = "acara";

/** Rentang sah tiap pengaturan poin: [min, maks] inklusif. */
export const POIN_RENTANG = {
  hadir: [0, 100],
  lintasKelas: [0, 100],
  bonusMaks: [0, 50],
  kodeDetik: [20, 300],
  absenMenit: [15, 480],
  abstrak: [0, 100],
  abstrakHari: [1, 60],
} as const;

/** Sumber regex sebagai teks supaya bisa disalin ke Dart apa adanya. Kunci berakhiran `AbaikanKapital` dipakai tanpa beda huruf. */
export const POLA = {
  idKelas: String.raw`^[A-Za-z0-9]{1,10}$`,
  idMapel: String.raw`^[a-z0-9]{1,12}$`,
  idPertanyaan: String.raw`^[a-z0-9]{1,12}$`,
  /** URL unduhan gambar ilustrasi pertanyaan (A-166): objek `pertanyaan/{pid}/{berkas}`. Server juga memeriksa host dan bucket. */
  urlIlustrasi: String.raw`^https?://[^/]+/v0/b/[^/]+/o/pertanyaan%2F[A-Za-z0-9_-]+%2F[A-Za-z0-9._-]+(\?.*)?$`,
  idDokumenAman: String.raw`^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$`,
  idPertemuan: String.raw`^([A-Za-z0-9]{1,10})_([a-z0-9]{1,12})_([0-9]{1,2})$`,
  /** Id kampanye tanpa garis bawah, supaya id hadiah `{idKampanye}_{uid}` tidak ambigu. */
  idKampanye: String.raw`^[A-Za-z0-9][A-Za-z0-9-]{0,59}$`,
  /** Id kabar tanpa garis bawah (sama dengan id kampanye), supaya id jawaban `{kabarId}_{uid}` tidak ambigu (A-130). */
  idKabar: String.raw`^[A-Za-z0-9][A-Za-z0-9-]{0,59}$`,
  /**
   * Butir `bacaanKabar.dikonfirmasi`: `{programId}/{kabarId}` untuk kabar program, `_/{kabarId}` untuk kabar umum, diikuti
   * `@{detik terbitPada}` supaya kabar yang diterbitkan ulang diberitahukan lagi (A-217). Kunci lama tanpa `@` tetap sah.
   */
  kunciBacaanKabar: String.raw`^(_|[A-Za-z0-9][A-Za-z0-9_-]{0,127})/[A-Za-z0-9][A-Za-z0-9-]{0,59}(@[0-9]{1,12})?$`,
  tanggalWib: String.raw`^\d{4}-\d{2}-\d{2}$`,
  noHp: String.raw`^08\d{7,12}$`,
  /** Nomor WhatsApp profil setelah dinormalkan: `08...`, atau `+<kode negara>...` untuk luar negeri (A-160). */
  noHpProfil: String.raw`^(08\d{7,12}|\+[1-9]\d{7,14})$`,
  kodePos: String.raw`^\d{5}$`,
  /** Username Instagram sesudah dinormalkan: huruf kecil, angka, titik, garis bawah; titik tidak di tepi atau ganda (A-170). */
  instagramProfil: String.raw`^(?!\.)(?!.*\.\.)(?!.*\.$)[a-z0-9._]{1,30}$`,
  /** `YYYY-MM-DD` sejak A-145; `YYYY-MM` (versi lama yang tersimpan) tetap sah sebagai data. */
  versiKebijakan: String.raw`^\d{4}-\d{2}(-\d{2})?$`,
  token: String.raw`^[A-Za-z0-9_-]{16}$`,
  kode: String.raw`^\d{6}$`,
  kunciHex: String.raw`^[0-9a-f]{64}$`,
  angkatan: String.raw`^\d{4}$`,
  /** Nama berkas foto alumni di `alumni/{id}/{berkas}` (A-117). */
  berkasFotoAlumni: String.raw`^[A-Za-z0-9_.-]{1,80}$`,
  /** Kontak alumni (A-180): semuanya opsional, jadi teks kosong sah. WhatsApp `08...`. */
  kontakWaAlumni: String.raw`^(08\d{7,12})?$`,
  /** Email alumni (A-180): bentuk sederhana `nama@domain.tld`, tanpa spasi. */
  kontakEmailAlumni: String.raw`^([^\s@]{1,64}@[^\s@]+\.[^\s@]+)?$`,
  /** Username Instagram alumni tanpa `@` (A-180): huruf kecil, angka, titik, garis bawah. */
  kontakInstagramAlumni: String.raw`^([a-z0-9._]{1,30})?$`,
  /** Username TikTok alumni tanpa `@` (A-180): huruf kecil, angka, titik, garis bawah. */
  kontakTiktokAlumni: String.raw`^([a-z0-9._]{2,24})?$`,
  /** Kode sertifikat tersimpan (id dokumen, A-149): 12 karakter Crockford base32 tanpa I, L, O, U, huruf besar, tanpa strip. */
  kodeSertifikat: String.raw`^[0-9A-HJKMNP-TV-Z]{12}$`,
  /** Nomor sertifikat (A-149): huruf, angka, spasi, dan `. / _ ( ) -`; diawali huruf atau angka, diakhiri huruf, angka, `.`, atau `)`. */
  nomorSertifikat: String.raw`^[A-Za-z0-9]([A-Za-z0-9 ./_()-]*[A-Za-z0-9.)])?$`,
  /** Templat nomor sertifikat program (A-149): karakter nomor ditambah tepat satu `{n}` (nomor urut 3 digit). */
  templatNomorSertifikat: String.raw`^[A-Za-z0-9 ./_()-]*\{n\}[A-Za-z0-9 ./_()-]*$`,
  // tautan (bagian 3 dan 13)
  hostTautan: String.raw`^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$`,
  karakterTautan: String.raw`^[\x21-\x7e]+$`,
  karakterTautanTerlarang: "[\\\\\"<>`]",
  hostSemuaAngka: String.raw`^[0-9.]+$`,
  hostPunycode: String.raw`(^|\.)xn--`,
  tautanRapatAbaikanKapital: String.raw`meet\.google\.com|zoom\.us/(j|wc|my)/`,
} as const;

function re(kunci: keyof typeof POLA, bendera = ""): RegExp {
  return new RegExp(POLA[kunci], bendera);
}
const RE_ID_KELAS = re("idKelas");
const RE_ID_MAPEL = re("idMapel");
const RE_ID_AMAN = re("idDokumenAman");
const RE_ID_PERTEMUAN = re("idPertemuan");
const RE_ID_KAMPANYE = re("idKampanye");
const RE_ID_KABAR = re("idKabar");
const RE_ID_PERTANYAAN = re("idPertanyaan");
const RE_TANGGAL = re("tanggalWib");
const RE_HP = re("noHp");
const RE_BERKAS_FOTO_ALUMNI = re("berkasFotoAlumni");
const RE_KODE_SERTIFIKAT = re("kodeSertifikat");
const RE_NOMOR_SERTIFIKAT = re("nomorSertifikat");
const RE_TEMPLAT_NOMOR = re("templatNomorSertifikat");
const RE_TOKEN = re("token");
const RE_KODE = re("kode");
const RE_HOST = re("hostTautan");
const RE_KARAKTER_TAUTAN = re("karakterTautan");
const RE_TERLARANG = re("karakterTautanTerlarang");
const RE_HOST_ANGKA = re("hostSemuaAngka");
const RE_PUNYCODE = re("hostPunycode");
const RE_RAPAT = re("tautanRapatAbaikanKapital", "i");

/** Mapel bawaan program bimbel: nama dan singkatan sama dengan `apps/portal/lib/util/template.dart`. */
export const MAPEL_BAWAAN: readonly Mapel[] = [
  { id: "pu", nama: "Penalaran Umum", singkatan: "PU" },
  { id: "ppu", nama: "Pengetahuan dan Pemahaman Umum", singkatan: "PPU" },
  { id: "pbm", nama: "Pemahaman Bacaan dan Menulis", singkatan: "PBM" },
  { id: "pk", nama: "Pengetahuan Kuantitatif", singkatan: "PK" },
  { id: "lbi", nama: "Literasi Ilmu Pengetahuan", singkatan: "LIP" },
  { id: "lbe", nama: "Literasi dalam Bahasa Inggris", singkatan: "LBE" },
  { id: "pm", nama: "Penalaran Matematika", singkatan: "PM" },
];

/** Host tautan Meet: tepat ini, atau subdomain `.zoom.us`. */
export const HOST_MEET = { tepat: ["meet.google.com", "zoom.us"], akhiran: [".zoom.us"] } as const;

/**
 * Host tautan rekaman. `zoom.us` dan subdomainnya (`us02web.zoom.us`, dst.) hanya sah dengan jalur berawalan `/rec/`
 * (tautan rekaman Zoom asli memakai subdomain regional). Host Meet DITOLAK.
 */
export const HOST_REKAMAN = {
  tepat: ["drive.google.com", "youtube.com", "www.youtube.com", "youtu.be"],
  zoomHost: "zoom.us",
  zoomAkhiran: ".zoom.us",
  zoomAwalanJalur: "/rec/",
} as const;

/** Tipe berkas jawaban formulir kabar yang diterima; tipe dideteksi dari tanda tangan byte, bukan dari nama berkas (A-130). */
export const TIPE_BERKAS_JAWABAN = ["application/pdf", "image/jpeg", "image/png", "image/webp"] as const;
export type TipeBerkasJawaban = (typeof TIPE_BERKAS_JAWABAN)[number];

/** Waktu retensi (bulan setelah program berakhir). */
export const RETENSI = { rekamanBulan: 12, dataPesertaBulan: 24 } as const;

/**
 * Awalan URL verifikasi publik sertifikat (A-149): URL lengkap = awalan + kode berstrip `XXXX-XXXX-XXXX`. Domain produksi
 * portal; QR yang sudah tercetak memakainya, jadi bila domain berganti, domain lama wajib tetap mengalihkan.
 */
export const URL_VERIFIKASI_SERTIFIKAT = "https://kertas-kosong-portal.web.app/v/";

/** Alfabet Crockford base32 kode sertifikat (A-149): tanpa I, L, O, U. */
export const ALFABET_KODE_SERTIFIKAT = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";

// ---------------------------------------------------------------------------------------------
// 4. Tipe dokumen (bagian 4)
// ---------------------------------------------------------------------------------------------

/** Timestamp Firestore tanpa mengimpor Firebase. Fungsi mengembalikan milidetik. */
export interface Stempel {
  toMillis(): number;
}

export interface Mapel {
  id: string;
  nama: string;
  singkatan: string;
}

export interface Fase {
  no: number;
  nama: string;
  mulai: string;
  selesai: string;
}

/**
 * Satu pertanyaan pendaftaran (A-165), bentuk tersimpan. Sama dengan pertanyaan kabar ditambah `ilustrasi`, jenis `gambar`,
 * `banyak` selalu false, dan `tampilJika` selalu null. `opsi` 2..20 hanya untuk pilihan; `maks` 1..3000 hanya untuk teks.
 */
export interface PertanyaanPendaftaran {
  id: string;
  label: string;
  /** Teks biasa banyak baris; tautan di dalamnya ditampilkan bisa diklik. */
  keterangan: string;
  jenis: JenisPertanyaanPendaftaran;
  wajib: boolean;
  banyak: false;
  opsi: OpsiPertanyaanKabar[];
  maks: number | null;
  tampilJika: null;
  /** URL unduhan gambar `pertanyaan/{pid}/{berkas}`, atau null. */
  ilustrasi: string | null;
}

/** Pertanyaan pada masukan `kelolaProgram.simpan`: kunci selain id, label, jenis, wajib boleh dilewati (server mengisi bawaan). */
export interface MasukanPertanyaanPendaftaran {
  id: string;
  label: string;
  keterangan?: string;
  jenis: JenisPertanyaanPendaftaran;
  wajib: boolean;
  banyak?: boolean;
  opsi?: OpsiPertanyaanKabar[];
  maks?: number | null;
  tampilJika?: TampilJikaKabar | null;
  ilustrasi?: string | null;
}

export interface KonfigurasiPeserta {
  info: string;
  pertanyaan: PertanyaanPendaftaran[];
  /** Jenjang yang boleh mendaftar (A-164). Kosong berarti pendaftaran peran ini tertutup. */
  jenjang: Jenjang[];
}

export interface KonfigurasiStaf {
  buka: Stempel | null;
  tutup: Stempel | null;
  kuota: number | null;
  info: string;
  pertanyaan: PertanyaanPendaftaran[];
  jenjang: Jenjang[];
}

export interface PengaturanPoin {
  hadir: number;
  lintasKelas: number;
  bonusMaks: number;
  kodeDetik: number;
  absenMenit: number;
  abstrak: number;
  abstrakHari: number;
}

/**
 * `program.sertifikat` (A-150): templat nomor sertifikat (`{n}` diganti nomor urut 3 digit oleh portal) dan sakelar
 * "sertifikat bisa dibuka" untuk pemegang. Tidak ada = belum diatur (sertifikat belum bisa dibuka).
 */
export interface PengaturanSertifikat {
  templatNomor: string;
  terbuka: boolean;
}

export interface DokProgram {
  jenis: JenisProgram;
  judul: string;
  deskripsi: string;
  status: StatusProgram;
  uji?: boolean;
  buka?: Stempel | null;
  tutup?: Stempel | null;
  kuota?: number | null;
  seleksi?: Seleksi;
  jumlahPendaftar?: number;
  waktuAcara?: string;
  tempat?: string;
  pendaftaran?: { peserta: KonfigurasiPeserta; tentor: KonfigurasiStaf; fasilitator: KonfigurasiStaf };
  jumlahTentor?: number;
  jumlahFasilitator?: number;
  kelas?: string[];
  mapel?: Mapel[];
  fase?: Fase[];
  berakhir?: Stempel | null;
  panduan?: { peserta: string; tentor: string; fasilitator: string };
  poin?: PengaturanPoin;
  tampilNama?: TampilNama;
  /** Konsultasi Jurusan dibuka untuk anggota diterima (bimbel, A-117) atau pendaftar diterima (seminar, A-179). */
  konsultasi?: boolean;
  /** Pengaturan sertifikat (A-150); boleh diubah juga saat program `selesai`. */
  sertifikat?: PengaturanSertifikat;
  pertemuanDibuat?: boolean;
  rekamanDiturunkan?: Stempel;
  dataDihapus?: Stempel;
  /**
   * Cermin tampilan absen seminar (hanya seminar, hanya ditulis server, bukan `KUNCI_PERUBAHAN_PROGRAM`). Sumber kebenaran
   * transaksi absen adalah `program/{pid}/rahasia/kunci` ([DokRahasiaSeminar]). `buka`/`tutup` tidak mengubah `diperbarui`.
   */
  absenDibuka?: boolean;
  absenSampai?: Stempel | null;
  bukaKe?: number;
  dibuatOleh?: string;
  dibuat: Stempel;
  diperbarui: Stempel;
  diperbaruiOleh?: string;
}

/** Data satu jenjang kuliah di profil (`pengguna.s1`, `pengguna.s2`). `tahunMasuk` teks empat digit. */
export interface Kuliah {
  kampus: string;
  fakultas: string;
  prodi: string;
  tahunMasuk: string;
}

/**
 * Salinan profil di `pendaftar.data` (A-163, `salinProfil` di `profil.ts`). Kolom di bawah `jenjang` bergantung jenjangnya:
 * SMA `sekolah, kelas, minat`; Gap Year `sekolah, tahunLulus, minat`; S1 `kampus, fakultas, jurusan, angkatan`; S2 sama dengan
 * S1 (diisi dari S2) ditambah `s1`. `negara` dan `kotaLuar` hanya untuk yang tinggal di luar negeri.
 */
export interface DataProfilSalin {
  nama: string;
  noHp: string;
  /** Tidak ada pada pendaftaran sebelum A-170. */
  instagram?: string;
  /** Tidak ada bila profil belum mengisinya (pendaftaran sebelum A-176 atau akun lama). */
  jenisKelamin?: JenisKelamin;
  tanggalLahir: string;
  negara?: string;
  kotaLuar?: string;
  provinsi: string;
  kota: string;
  alamat: string;
  kodePos: string;
  jenjang: Jenjang;
  sekolah?: string;
  kelas?: string;
  tahunLulus?: string;
  minat?: Minat[];
  kampus?: string;
  fakultas?: string;
  jurusan?: string;
  angkatan?: string;
  s1?: Kuliah;
}

export interface Minat {
  kampus: string;
  jurusan: string;
}

/** Persetujuan saat mendaftar (A-165). `izinOrangTua` hanya ada untuk pendaftar di bawah 18 tahun. */
export interface SetujuSeminar {
  data: boolean;
  versi: string;
  izinOrangTua?: true;
  pada: Stempel;
}

export interface SetujuPeserta extends SetujuSeminar {
  rekaman: boolean;
  kontrak: boolean;
}

export interface SetujuStaf extends SetujuSeminar {
  rekaman: boolean;
  tampilTim: boolean;
}

/** `pendaftar.data`: salinan profil ditambah jawaban pertanyaan pendaftaran. */
export interface DataPendaftar extends DataProfilSalin {
  isian?: Record<string, IsianJawaban>;
}

export interface DataSeminar extends DataPendaftar {
  setuju: SetujuSeminar;
}

export interface DataPeserta extends DataPendaftar {
  setuju: SetujuPeserta;
}

export interface DataStaf extends DataPendaftar {
  pilihanMapel: string[];
  pengalaman?: string;
  kesanggupan: true;
  setuju: SetujuStaf;
}

/** Hadir seminar di `pendaftar.hadir`. `cara == 'manual'` tepat bila `olehUid` terisi (uid admin yang mencatat). */
export interface HadirSeminar {
  waktu: Stempel;
  cara: CaraHadir;
  olehUid: string | null;
}

/** Penghitung percobaan kode absen seminar di `pendaftar.coba`: arti sama dengan [DokCoba], tanpa `uid`. */
export type CobaSeminar = Omit<DokCoba, "uid">;

export interface DokPendaftar {
  uid: string;
  email: string;
  programId: string;
  jenis: JenisProgram;
  peran?: Peran | "";
  data: DataSeminar | DataPeserta | DataStaf;
  fotoPath?: string;
  status: StatusPendaftar;
  kelas?: string | null;
  catatanAdmin?: string;
  dibuat: Stempel;
  diperbarui: Stempel;
  diputuskanOleh?: string | null;
  diputuskanPada?: Stempel | null;
  /** Hanya seminar, hanya ditulis server. Null atau tidak ada = belum hadir. */
  hadir?: HadirSeminar | null;
  /** Hanya seminar, hanya ditulis server; dihapus saat absen berhasil. */
  coba?: CobaSeminar;
}

export interface DokCatatanInternal {
  uid: string;
  teks: string;
  diperbarui: Stempel;
}

export interface DokKeanggotaan {
  uid: string;
  programId: string;
  peran: Peran;
  status: StatusKeanggotaan;
  kelas: string | null;
  mapel: string[];
  nama: string;
  dibuat: Stempel;
  diperbarui: Stempel;
}

export interface AnggotaSlot {
  uid: string;
  nama: string;
}

export interface DokSlot {
  kelas: string;
  mapel: string;
  tentor: AnggotaSlot[];
  tentorUid: string[];
  fasilitator: AnggotaSlot[];
  fasilitatorUid: string[];
  diperbarui: Stempel;
}

export interface DokPertemuan {
  kelas: string;
  mapel: string;
  fase: number;
  judul: string;
  mulai: Stempel | null;
  selesai: Stempel | null;
  linkRekaman: string;
  catatan: string;
  absenDibuka: boolean;
  absenSampai: Stempel | null;
  bukaKe: number;
  dibuat: Stempel;
  diperbarui: Stempel;
  diperbaruiOleh: string | null;
}

export interface DokMeet {
  tautan: string;
  diperbarui: Stempel;
  diperbaruiOleh: string;
}

export interface DokMateri {
  pertemuanId: string;
  jenis: JenisMateri;
  judul: string;
  url?: string;
  path?: string;
  nama?: string;
  tipe?: string;
  ukuran?: number;
  teks?: string;
  penulisUid: string | null;
  dibuat: Stempel;
  diperbarui: Stempel;
}

export interface DokAbsen {
  uid: string;
  programId: string;
  pertemuanId: string;
  mapel: string;
  fase: number;
  kelasAsal: string;
  kelasPertemuan: string;
  lintasKelas: boolean;
  waktu: Stempel;
  poinDasar: number;
  poinBonus: number;
  bonusOlehUid?: string | null;
  bonusPada?: Stempel | null;
  manual?: boolean;
  manualOlehUid?: string;
  manualPada?: Stempel;
  uji?: boolean;
}

export interface DokSkor {
  uid: string;
  nama: string;
  kelas: string | null;
  poin: number;
  hadir: number;
  lintas: number;
  bonus: number;
  abstrak: number;
  /** Jumlah poin hadiah kampanye. Dokumen lama tanpa kolom ini dibaca 0. */
  hadiah?: number;
  koreksi: number;
  uji?: boolean;
  diperbarui: Stempel;
}

export interface DokKoreksi {
  uid: string;
  delta: number;
  alasan: string;
  olehUid: string | null;
  waktu: Stempel;
}

/** Kampanye poin `program/{pid}/kampanye/{idKampanye}` (hanya admin; id dari klien sebagai kunci idempoten). */
export interface DokKampanye {
  judul: string;
  /** Catatan internal admin; tidak tampil ke peserta. */
  keterangan: string;
  status: StatusKampanye;
  /** Tryout asal pemenang, bila kampanye diisi dari hasil tryout. */
  sumber: { ujianId: string; judulUjian: string } | null;
  jumlahPenerima: number;
  totalPoin: number;
  dibuat: Stempel;
  dibuatOlehUid: string | null;
  diperbarui: Stempel;
  diperbaruiOlehUid: string | null;
}

/** Hadiah satu peserta dari satu kampanye `program/{pid}/hadiah/{idKampanye}_{uid}`. */
export interface DokHadiah {
  uid: string;
  kampanyeId: string;
  /** Salinan judul kampanye, supaya riwayat peserta cukup membaca dokumen miliknya sendiri. */
  judul: string;
  catatan: string;
  poin: number;
  olehUid: string | null;
  waktu: Stempel;
  diperbarui: Stempel;
}

export interface DokAbstrak {
  uid: string;
  pertemuanId: string;
  teks: string;
  tautan: string;
  status: StatusAbstrak;
  catatan: string;
  poin: number;
  dibuat: Stempel;
  ditinjauOlehUid: string | null;
  ditinjauPada: Stempel | null;
}

export interface DokRahasiaKunci {
  kunci: string;
  bukaKe: number;
  periodeDetik: number;
  dibuat: Stempel;
}

export interface DokCoba {
  uid: string;
  bukaKe: number;
  gagalBeruntun: number;
  totalTebakan: number;
  jumlahKunci: number;
  sampai: Stempel | null;
  terakhir: Stempel | null;
}

/**
 * Rahasia absen seminar `program/{pid}/rahasia/kunci` (server-only; tidak ada rule yang cocok, jadi klien ditolak). Sumber
 * kebenaran transaksi `absen` seminar; cerminnya di program (`absenDibuka`, `absenSampai`, `bukaKe`) hanya untuk tampilan.
 */
export interface DokRahasiaSeminar {
  kunci: string;
  bukaKe: number;
  periodeDetik: number;
  dibuka: boolean;
  absenSampai: Stempel;
  dibuat: Stempel;
}

export interface DokSoalBank {
  mapel: string;
  tipe: TipeSoalBank;
  teks: string;
  opsi: { id: string; teks: string }[];
  pernyataan: { id: string; teks: string }[];
  labelBs: string[];
  kunci: unknown;
  pembahasan: string;
  stimulus?: { judul: string; teks: string } | null;
  kelompok?: string;
  tingkat?: string;
  status: StatusBank;
  penulisUid: string | null;
  penulisNama: string;
  programId: string | null;
  catatanAdmin: string;
  ditinjauOleh: string | null;
  ditinjauPada: Stempel | null;
  dipakaiDi: { ujianId: string; soalId: string }[];
  dibuat: Stempel;
  diperbarui: Stempel;
}

/**
 * `alumni/{id}`: satu orang di direktori Konsultasi Jurusan (A-117). Ditulis admin langsung lewat rules; dibaca anggota
 * diterima program bimbel yang mencentang `konsultasi`, dan pendaftar diterima seminar yang mencentangnya (A-179). `fotoPath` dan `fotoUrl` terisi atau kosong bersamaan; `fotoUrl`
 * adalah URL unduhan bertoken dari `fotoPath` (pengecualian seperti gambar soal). `setuju`/`setujuOleh` mencatat centang
 * persetujuan admin saat dibuat dan tidak berubah sesudahnya.
 */
export interface DokAlumni {
  nama: string;
  kampus: string;
  fakultas: string;
  jurusan: string;
  prodi: string;
  /** Kontak opsional (A-180): teks kosong berarti tidak ada. Dokumen sebelum A-180 tidak punya email, instagram, tiktok. */
  noWa: string;
  email: string;
  instagram: string;
  tiktok: string;
  label: string;
  konselor: boolean;
  fotoPath: string | null;
  fotoUrl: string | null;
  setuju: Stempel;
  setujuOleh: string;
  dibuat: Stempel;
  diperbarui: Stempel;
  diperbaruiOleh: string;
}

/** Opsi pertanyaan pilihan di formulir kabar. */
export interface OpsiPertanyaanKabar {
  id: string;
  label: string;
}

/** Syarat tampil: pertanyaan tampil hanya bila jawaban pertanyaan pilihan `id` (lebih awal, tidak bersyarat) memuat opsi `nilai`. */
export interface TampilJikaKabar {
  id: string;
  nilai: string;
}

/**
 * Satu pertanyaan formulir kabar (bentuk tersimpan, semua kunci ada). `banyak` hanya untuk pilihan; `opsi` 2..10 hanya untuk
 * pilihan (selain itu larik kosong); `maks` 1..2000 hanya untuk teks (selain itu null).
 */
export interface PertanyaanKabar {
  id: string;
  label: string;
  keterangan: string;
  jenis: JenisPertanyaanKabar;
  wajib: boolean;
  banyak: boolean;
  opsi: OpsiPertanyaanKabar[];
  maks: number | null;
  tampilJika: TampilJikaKabar | null;
}

export interface FormulirKabar {
  /** Minimal satu, kecuali pesan penerimaan berjenis pengumuman (A-183): kosong, dengan `labelKonfirmasi`. */
  pertanyaan: PertanyaanKabar[];
  /** Formulir ini menjadi syarat membuka sertifikat (dipakai M4). */
  syaratSertifikat: boolean;
  /** Hanya pesan penerimaan tanpa pertanyaan (A-183): label tombol konfirmasi, mis. "Sudah bergabung grup". */
  labelKonfirmasi?: string;
}

/** Sasaran kabar program: larik kosong = semua. `kelas` hanya menyaring peserta (staf tidak punya kelas). Kabar umum: keduanya kosong. */
export interface SasaranKabar {
  peran: Peran[];
  kelas: string[];
}

/**
 * Kabar umum `kabar/{id}` dan kabar program `program/{pid}/kabar/{id}` (A-130). Ditulis hanya server (`kelolaKabar`). Kabar
 * umum hanya `info` tanpa sasaran. `jumlahJawaban` dihitung server dan tidak dikurangi kaskade (lihat bagian 4.17).
 */
export interface DokKabar {
  judul: string;
  isi: string;
  jenis: JenisKabar;
  popup: boolean;
  mulai: Stempel;
  sampai: Stempel | null;
  status: StatusKabar;
  sasaran: SasaranKabar;
  formulir: FormulirKabar | null;
  sumber: SumberKabar;
  /** Id pertemuan untuk kabar `sumber: 'jadwal'`; null untuk kabar admin. */
  rujukan: string | null;
  jumlahJawaban: number;
  dibuat: Stempel;
  diperbarui: Stempel;
  terbitPada: Stempel | null;
}

/** Berkas jawaban di Storage `jawaban/{pid}/{uid}/{kabarId}_{qid}_{acak}` (hanya server; tanpa `_{acak}` untuk berkas sebelum A-138). */
export interface BerkasJawaban {
  path: string;
  nama: string;
  tipe: TipeBerkasJawaban;
  ukuran: number;
}

export type IsianJawaban = { teks: string } | { pilihan: string[] } | { berkas: BerkasJawaban };

/** Jawaban formulir `program/{pid}/jawaban/{kabarId}_{uid}` (ditulis hanya server lewat `kelolaKabar.jawab`). */
export interface DokJawaban {
  uid: string;
  kabarId: string;
  isian: Record<string, IsianJawaban>;
  dikirim: Stempel;
  diperbarui: Stempel;
}

/** Status baca kabar `bacaanKabar/{uid}`: ditulis klien pemiliknya lewat rules (A-130). */
export interface DokBacaanKabar {
  terakhirDilihat: Stempel;
  /**
   * Kabar yang sudah dikonfirmasi: `{programId}/{kabarId}` atau `_/{kabarId}` (kabar umum), diikuti `@{detik terbitPada}`.
   * Butir lama tanpa `@` berlaku untuk semua terbitan (A-217). Paling banyak 200, klien membuang yang tertua.
   */
  dikonfirmasi: string[];
  diperbarui: Stempel;
}

/**
 * Penunjuk seminar Konsultasi Jurusan `konsultasiSeminar/{uid}` (A-179): seminar yang dipakai pendaftar untuk membuka direktori
 * `alumni`. Ditulis klien pemiliknya lewat rules; hanya petunjuk, karena rules `alumni` memeriksa ulang pendaftar `diterima` dan
 * program seminar yang mencentang `konsultasi`. Dihapus bersama akun, dan saat orang itu keluar atau dihapus dari seminar yang
 * ditunjuknya (kaskade `dokumenUid` mencocokkan `programId`).
 */
export interface DokKonsultasiSeminar {
  programId: string;
  diperbarui: Stempel;
}

/**
 * Sertifikat pribadi `sertifikat/{kode}` (A-149): id = kode 12 karakter. Ditulis hanya server (`kelolaKabar.sertifikat*`);
 * dibaca pemilik (`uid`) dan admin. Tetap sampai akun dihapus, keluar dari program, atau dihapus dari program; tidak ikut
 * retensi 2 tahun. `judulProgram`, `periode`, `peran`, dan `kelas` disalin saat dibuat.
 */
export interface DokSertifikat {
  /** Pemilik. Sertifikat tambahan (A-156): uid akun yang disambungkan admin, atau null bila tidak tersambung. */
  uid: string | null;
  programId: string;
  judulProgram: string;
  /** Peran pendaftaran; null tepat untuk sertifikat tambahan (A-156). */
  peran: Peran | null;
  kelas: string | null;
  nama: string;
  nomor: string;
  peranLabel: string;
  keterangan: string;
  periode: string;
  terbit: string;
  status: StatusSertifikat;
  alasanCabut: string | null;
  dicabutPada: Stempel | null;
  /** Cermin keberadaan `berkasSertifikat/{kode}` (tautannya sendiri tidak pernah terbaca klien). */
  adaBerkas: boolean;
  /** Gerbang survei pernah lolos (lengket): `sertifikatBuka` tidak memeriksa formulir lagi. */
  syaratTerpenuhi: Stempel | null;
  /**
   * Sertifikat tambahan (A-156): untuk orang yang tidak terdaftar di program (pemateri, MC, panitia, dan lainnya), dibuat
   * lewat `sertifikatTambahan`. Tidak ada = sertifikat anggota.
   */
  tambahan?: boolean;
  /** Saat admin menyatakan orang itu setuju namanya tampil di halaman verifikasi (A-156); terisi tepat untuk tambahan. */
  persetujuanTampil?: Stempel | null;
  dibuat: Stempel;
  diperbarui: Stempel;
}

/** Tautan berkas sertifikat `berkasSertifikat/{kode}` (A-149): tanpa rule, hanya server; diberikan lewat `sertifikatBuka`. */
export interface DokBerkasSertifikat {
  url: string;
  diperbarui: Stempel;
}

/**
 * Data verifikasi publik `verifikasi/{kode}` (A-149): dibaca siapa pun yang memegang kode (`get`, tanpa login), tanpa list.
 * Tanpa uid dan tanpa alasan pencabutan.
 */
export interface DokVerifikasi {
  nomor: string;
  nama: string;
  peranLabel: string;
  judulProgram: string;
  periode: string;
  keterangan: string;
  terbit: string;
  status: StatusSertifikat;
  dicabutPada: Stempel | null;
  /**
   * Jenis dokumen (A-178). Tanpa kolom = sertifikat. Untuk `surat`, kolom lama dipakai ulang: `nomor` nomor surat, `terbit`
   * tanggal surat, `peranLabel` jenis surat, `keterangan` hal, `nama` tujuan surat, `judulProgram` kegiatan, `periode` kosong.
   */
  jenis?: NilaiEnum<"jenisVerifikasi">;
  /** Lampiran surat, misalnya "1 (satu) berkas proposal"; hanya untuk surat. */
  lampiran?: string;
  /** Nama dan jabatan penanda tangan surat; wajib untuk surat, tidak ada untuk sertifikat. */
  penandaTangan?: string;
}

export interface DokumenSkema {
  program: DokProgram;
  pendaftar: DokPendaftar;
  catatanInternal: DokCatatanInternal;
  keanggotaan: DokKeanggotaan;
  slot: DokSlot;
  pertemuan: DokPertemuan;
  meet: DokMeet;
  materi: DokMateri;
  absen: DokAbsen;
  skor: DokSkor;
  koreksi: DokKoreksi;
  kampanye: DokKampanye;
  hadiah: DokHadiah;
  abstrak: DokAbstrak;
  rahasiaKunci: DokRahasiaKunci;
  coba: DokCoba;
  rahasiaSeminar: DokRahasiaSeminar;
  bankSoal: DokSoalBank;
  alumni: DokAlumni;
  kabar: DokKabar;
  jawaban: DokJawaban;
  bacaanKabar: DokBacaanKabar;
  konsultasiSeminar: DokKonsultasiSeminar;
  sertifikat: DokSertifikat;
  berkasSertifikat: DokBerkasSertifikat;
  verifikasi: DokVerifikasi;
}
export type NamaDokumen = keyof DokumenSkema;

// ---------------------------------------------------------------------------------------------
// 5. Tipe masukan dan keluaran callable (bagian 8). Waktu selalu milidetik.
// ---------------------------------------------------------------------------------------------

export interface MasukanDaftarProgram {
  programId: string;
  peran?: Peran;
  /** `setuju`, dan untuk staf `pilihanMapel`, `pengalaman`, `kesanggupan`. Data akun dibaca server dari profil. */
  data: Record<string, unknown>;
  /** Jawaban teks dan pilihan per id pertanyaan. */
  isian?: Record<string, IsianMasukan>;
  /** Berkas baru per pertanyaan unggahan. Tanpa entri: berkas yang tersimpan dipertahankan. */
  berkas?: Record<string, BerkasMasukan>;
  /** Id pertanyaan unggahan yang berkas tersimpannya tidak dipertahankan (A-169). */
  hapusBerkas?: string[];
}
export interface KeluaranDaftarProgram {
  status: StatusPendaftar;
}
export interface MasukanProgramSaja {
  programId: string;
}
export interface KeluaranBatalDaftarProgram {
  dibatalkan: true;
}
export interface KeluaranKeluarProgram {
  keluar: true;
}

/** Kunci tingkat atas `perubahan` yang boleh dikirim ke `kelolaProgram.simpan` (kolom server-only tidak termasuk). */
export const KUNCI_PERUBAHAN_PROGRAM = [
  "judul",
  "deskripsi",
  "status",
  "uji",
  "buka",
  "tutup",
  "kuota",
  "seleksi",
  "waktuAcara",
  "tempat",
  "pendaftaran",
  "kelas",
  "mapel",
  "fase",
  "berakhir",
  "panduan",
  "poin",
  "tampilNama",
  "konsultasi",
  "sertifikat",
] as const;

/**
 * Kolom cermin absen seminar di `program/{pid}`: hanya seminar, hanya ditulis server (`kelolaPresensi.bukaSeminar` dan
 * `tutupSeminar`), tidak pernah di `KUNCI_PERUBAHAN_PROGRAM` dan tidak dikirim portal.
 */
export const KOLOM_CERMIN_ABSEN_SEMINAR = ["absenDibuka", "absenSampai", "bukaKe"] as const;

export interface MasukanProgramSimpan {
  aksi: "simpan";
  programId?: string;
  jenis?: JenisProgram;
  perubahan: Record<string, unknown>;
  diperbaruiMs?: number;
  konfirmasi?: string;
}
export interface MasukanProgramSalin {
  aksi: "salin";
  sumberId: string;
  judul: string;
  mulaiFase1Baru: string;
  salinJadwal?: boolean;
  uji?: boolean;
}
export interface MasukanProgramPratinjauHapus {
  aksi: "pratinjauHapus";
  programId: string;
}
export interface MasukanProgramBuatPertemuan {
  aksi: "buatPertemuan";
  programId: string;
}
/** Kolom yang bisa diubah di satu pertemuan. Yang tidak dikirim tidak diubah; `mulaiMs` dan `selesaiMs` selalu berdua. */
export interface KolomItemJadwal {
  mulaiMs?: number | null;
  selesaiMs?: number | null;
  judul?: string;
}
export interface ItemJadwal extends KolomItemJadwal {
  id: string;
  /** Nilai lama kolom yang dikirim, seperti yang dilihat admin saat mulai mengubahnya (A-207). */
  dasar?: KolomItemJadwal;
}
export interface MasukanProgramAturJadwal {
  aksi: "aturJadwal";
  programId: string;
  pertemuan: ItemJadwal[];
}
export interface MasukanProgramKesiapan {
  aksi: "kesiapan";
  programId: string;
}
export interface MasukanProgramIsiDataUji {
  aksi: "isiDataUji";
  programId: string;
  jumlah?: number;
}
export interface MasukanProgramTurunkanRekaman {
  aksi: "turunkanRekaman";
  programId: string;
  pertemuanId?: string;
}
export type MasukanKelolaProgram =
  | MasukanProgramSimpan
  | MasukanProgramSalin
  | MasukanProgramPratinjauHapus
  | MasukanProgramBuatPertemuan
  | MasukanProgramAturJadwal
  | MasukanProgramKesiapan
  | MasukanProgramIsiDataUji
  | MasukanProgramTurunkanRekaman;

export interface KeluaranProgramSimpan {
  programId: string;
  peringatan: string[];
  perluHitungUlang?: boolean;
}
export interface KeluaranProgramSalin {
  programId: string;
}
export interface KeluaranProgramPratinjauHapus {
  hitungan: { pendaftar: number; keanggotaan: number; foto: number; materi: number; absen: number };
  tryout: { ujianId: string; judul: string; jumlahSoal: number }[];
  jumlahBankSoal: number;
  /** Sertifikat program ini (A-154): ikut terhapus hanya bila program `uji`; sertifikat program asli tetap. */
  sertifikat: { jumlah: number; ikutDihapus: boolean };
}
export interface KeluaranProgramBuatPertemuan {
  dibuat: number;
  ada: number;
  /** Pertemuan kosong yang dihapus karena kelas, mapel, atau fasenya sudah tidak ada di struktur (A-206). */
  dihapus: number;
  peringatan: string[];
}
export interface PeringatanBentrok {
  jenis: NilaiEnum<"jenisBentrok">;
  ids: string[];
  uid?: string;
}
export interface KeluaranProgramAturJadwal {
  diterapkan: number;
  peringatan: PeringatanBentrok[];
}
export interface ButirKesiapan {
  kode: string;
  pesan: string;
  langkah: string;
}
export interface KeluaranProgramKesiapan {
  tahap: TahapKesiapan;
  blokir: ButirKesiapan[];
  peringatan: ButirKesiapan[];
}
export interface KeluaranProgramIsiDataUji {
  dibuat: number;
}
export interface KeluaranProgramTurunkanRekaman {
  diturunkan: number;
}

export interface MasukanHapusProgram {
  programId: string;
  konfirmasi: string;
  hapusUjianIds?: string[];
}
export interface KeluaranHapusProgram {
  dihapus: true;
  dilepas: string[];
  anggota: string[];
}

export interface KeputusanPendaftar {
  uid: string;
  status: StatusPendaftar;
  kelas?: string | null;
  /** Status yang dilihat admin saat memutuskan (A-212). */
  dasar?: { status: StatusPendaftar };
}
export interface MasukanPendaftarPutuskan {
  aksi: "putuskan";
  programId: string;
  keputusan: KeputusanPendaftar[];
}
export interface MasukanPendaftarBagiKelas {
  aksi: "bagiKelas";
  programId: string;
}
export interface MasukanPendaftarHapus {
  aksi: "hapus";
  programId: string;
  uid: string;
}
/** Uid orang di satu slot menurut peran. Peran yang tidak dikirim tidak diubah. */
export interface IsiSlot {
  tentor?: string[];
  fasilitator?: string[];
}
export interface MasukanSlot extends IsiSlot {
  slotId: string;
  /** Isi lama peran yang dikirim, seperti yang dilihat admin saat mulai mengubahnya (A-208). */
  dasar?: IsiSlot;
}
export interface MasukanPendaftarAturSlot {
  aksi: "aturSlot";
  programId: string;
  slot: MasukanSlot[];
}
export type MasukanKelolaPendaftar =
  | MasukanPendaftarPutuskan
  | MasukanPendaftarBagiKelas
  | MasukanPendaftarHapus
  | MasukanPendaftarAturSlot;

export interface KeluaranPendaftarPutuskan {
  hasil: { uid: string; ok: boolean; galat?: string; peringatan?: string }[];
}
export interface KeluaranPendaftarBagiKelas {
  dibagi: number;
}
export interface KeluaranPendaftarHapus {
  dihapus: true;
}
export interface KeluaranPendaftarAturSlot {
  diperbarui: number;
  peringatan: string[];
}

export interface MasukanPresensiBuka {
  aksi: "buka";
  programId: string;
  pertemuanId: string;
  rotasi?: boolean;
}
export interface MasukanPresensiTutup {
  aksi: "tutup";
  programId: string;
  pertemuanId: string;
}
export interface MasukanPresensiBonus {
  aksi: "bonus";
  programId: string;
  pertemuanId: string;
  daftar: { uid: string; bonus: number }[];
}
export interface MasukanPresensiManual {
  aksi: "manual" | "hapusHadir";
  programId: string;
  pertemuanId: string;
  uid: string;
}
export interface MasukanPresensiCariPeserta {
  aksi: "cariPeserta";
  programId: string;
  kueri: string;
}
export interface MasukanPresensiKoreksi {
  aksi: "koreksi";
  programId: string;
  uid: string;
  delta: number;
  alasan: string;
  idKoreksi: string;
}
export interface MasukanPresensiResetCoba {
  aksi: "resetCoba";
  programId: string;
  pertemuanId: string;
  uid?: string;
}
export interface MasukanPresensiBukaSeminar {
  aksi: "bukaSeminar";
  programId: string;
  rotasi?: boolean;
}
export interface MasukanPresensiTutupSeminar {
  aksi: "tutupSeminar";
  programId: string;
}
export interface MasukanPresensiHadirSeminar {
  aksi: "hadirSeminar" | "hapusHadirSeminar";
  programId: string;
  uid: string;
}
export interface MasukanPresensiKampanyeSimpan {
  aksi: "kampanyeSimpan";
  programId: string;
  idKampanye: string;
  judul: string;
  keterangan: string;
  sumber?: { ujianId: string; judulUjian: string } | null;
}
/** Nilai MUTLAK per peserta; `poin` 0 = keluarkan peserta dari kampanye. */
export interface MasukanPresensiHadiahAtur {
  aksi: "hadiahAtur";
  programId: string;
  idKampanye: string;
  daftar: { uid: string; poin: number; catatan: string }[];
}
export interface MasukanPresensiKampanyeBatal {
  aksi: "kampanyeBatal";
  programId: string;
  idKampanye: string;
}
/** Geser jadwal satu pertemuan dengan alasan (fasilitator slot atau admin; A-122). `alasan` dipangkas server. */
export interface MasukanPresensiGeserJadwal {
  aksi: "geserJadwal";
  programId: string;
  pertemuanId: string;
  mulaiMs: number;
  selesaiMs: number;
  alasan: string;
}
export type MasukanKelolaPresensi =
  | MasukanPresensiBuka
  | MasukanPresensiTutup
  | MasukanPresensiBonus
  | MasukanPresensiManual
  | MasukanPresensiCariPeserta
  | MasukanPresensiKoreksi
  | MasukanPresensiResetCoba
  | MasukanPresensiBukaSeminar
  | MasukanPresensiTutupSeminar
  | MasukanPresensiHadirSeminar
  | MasukanPresensiKampanyeSimpan
  | MasukanPresensiHadiahAtur
  | MasukanPresensiKampanyeBatal
  | MasukanPresensiGeserJadwal;

export interface KeluaranPresensiBuka {
  absenDibuka: boolean;
  absenSampaiMs: number;
  bukaKe: number;
}
export interface KeluaranPresensiTutup {
  ditutup: true;
}
export interface KeluaranPresensiBonus {
  diperbarui: number;
}
export interface KeluaranPresensiManual {
  status: StatusAbsen;
  poin: number;
}
export interface KeluaranPresensiHapusHadir {
  dihapus: boolean;
}
export interface KeluaranPresensiCariPeserta {
  hasil: { uid: string; nama: string; kelas: string }[];
}
export interface KeluaranPresensiKoreksi {
  poin: number;
  sudah?: true;
}
export interface KeluaranPresensiResetCoba {
  direset: number;
}
export interface KeluaranPresensiBukaSeminar {
  absenDibuka: true;
  absenSampaiMs: number;
  bukaKe: number;
}
export interface KeluaranPresensiTutupSeminar {
  ditutup: true;
}
export interface KeluaranPresensiHadirSeminar {
  status: StatusAbsen;
}
export interface KeluaranPresensiHapusHadirSeminar {
  dihapus: boolean;
}
export interface KeluaranPresensiKampanyeSimpan {
  /** true bila kampanye baru dibuat, false bila yang ada diperbarui atau tidak berubah. */
  dibuat: boolean;
}
export interface KeluaranPresensiHadiahAtur {
  /** Peserta yang hadiahnya benar-benar berubah (baru, nilai/catatan berubah, atau dikeluarkan). */
  diperbarui: number;
  /** Peserta yang tidak diproses, dengan alasan singkat (mis. bukan peserta diterima). */
  dilewati: { uid: string; alasan: string }[];
}
export interface KeluaranPresensiKampanyeBatal {
  /** Hadiah yang ditarik pada panggilan ini. */
  ditarik: number;
  /** true bila tidak ada lagi hadiah kampanye ini yang tersisa. */
  selesai: boolean;
}
export interface KeluaranPresensiGeserJadwal {
  /** Jadwal yang tersimpan. */
  mulaiMs: number;
  selesaiMs: number;
  /** Bentrok yang melibatkan pertemuan ini sesudah digeser (tidak memblokir). */
  peringatan: PeringatanBentrok[];
  /** Hanya untuk admin: pertemuan ini sudah punya absen atau absennya pernah dibuka (penggeseran tetap disimpan). */
  sudahAdaAbsen: boolean;
}

/** Satu entri `pertemuan.riwayatJadwal` (A-122). Waktu Timestamp di Firestore; `pada` = jam fungsi (bukan stempel server). */
export interface EntriRiwayatJadwal<W = unknown> {
  mulaiLama: W;
  selesaiLama: W;
  mulaiBaru: W;
  selesaiBaru: W;
  alasan: string;
  olehPeran: OlehPeran;
  pada: W;
}

export interface MasukanHitungUlangSkor {
  programId: string;
  setelahUid?: string;
}
export interface KeluaranHitungUlangSkor {
  diperiksa: number;
  diperbaiki: number;
  lanjut: string | null;
}

/** Tanpa `pertemuanId`: kode absen seminar (admin saja). Bentuk keluaran sama. */
export interface MasukanKodeAbsen {
  programId: string;
  pertemuanId?: string;
}
export interface KeluaranKodeAbsen {
  sekarangMs: number;
  periodeDetik: number;
  bukaKe: number;
  absenSampaiMs: number;
  daftar: { mulaiMs: number; berlakuSampaiMs: number; token: string; kode: string }[];
}

/** Tanpa `pertemuanId`: absen seminar. */
export interface MasukanAbsen {
  programId: string;
  pertemuanId?: string;
  token?: string;
  kode?: string;
}
export interface KeluaranAbsenBimbel {
  status: StatusAbsen;
  poin: number;
  lintas: boolean;
  totalPoin: number;
  peringkat: number;
  waktuMs: number;
  sekarangMs: number;
}
/** Absen seminar: tanpa poin dan peringkat. */
export interface KeluaranAbsenSeminar {
  status: StatusAbsen;
  waktuMs: number;
  sekarangMs: number;
}
export type KeluaranAbsen = KeluaranAbsenBimbel | KeluaranAbsenSeminar;

export interface MasukanAbstrakKirim {
  aksi: "kirim";
  programId: string;
  pertemuanId: string;
  teks: string;
  tautan?: string;
}
export interface MasukanAbstrakTinjau {
  aksi: "tinjau";
  programId: string;
  pertemuanId: string;
  uid: string;
  status: StatusAbstrak;
  catatan?: string;
}
export type MasukanKelolaAbstrak = MasukanAbstrakKirim | MasukanAbstrakTinjau;
export interface KeluaranAbstrakKirim {
  status: StatusAbstrak;
}
export interface KeluaranAbstrakTinjau {
  poin: number;
}

export interface MasukanBankSalinKeTryout {
  aksi: "salinKeTryout";
  ujianId: string;
  subtesId: string;
  soalIds: string[];
}
export type MasukanKelolaBankSoal = MasukanBankSalinKeTryout;
export interface KeluaranBankSalinKeTryout {
  disalin: number;
  dilewati: { id: string; alasan: string }[];
}

/** `ambilFoto` tanpa `aksi` (A-126): foto pendaftar di satu program. */
export interface MasukanAmbilFoto {
  programId: string;
  uid?: string;
}
export interface KeluaranAmbilFoto {
  tipe: string;
  base64: string;
}

/** `ambilFoto {aksi: 'jawaban'}` (A-166): satu berkas jawaban pendaftaran, untuk pemiliknya atau admin. */
export interface MasukanAmbilFotoJawaban {
  aksi: "jawaban";
  programId: string;
  uid?: string;
  qid: string;
}
export interface KeluaranAmbilFotoJawaban {
  tipe: TipeBerkasJawaban;
  base64: string;
  nama: string;
}

// --- ambilFoto ber-aksi: foto profil akun (A-141) ---

export interface MasukanFotoAkun {
  aksi: "akun";
}
/** `ada` true: foto akun beserta isinya; false: akun belum punya foto. */
export type KeluaranFotoAkun = { ada: true; tipe: string; base64: string } | { ada: false };
export interface MasukanFotoAkunSimpan {
  aksi: "akunSimpan";
  foto: { tipe: string; base64: string };
}
/** `ambilFoto {aksi: 'akunAdmin'}` (A-181): Foto Profil terbaru beberapa akun, hanya admin. */
export interface MasukanFotoAkunAdmin {
  aksi: "akunAdmin";
  uids: string[];
}
/**
 * Satu butir per uid, urutan sama dengan masukan. `ada`: foto beserta isinya; `kosong`: akun belum punya foto; `tunda`: tidak
 * muat di batas byte jawaban ini, minta lagi di panggilan berikutnya.
 */
export type ButirFotoAkunAdmin =
  | { uid: string; status: "ada"; tipe: string; base64: string }
  | { uid: string; status: "kosong" }
  | { uid: string; status: "tunda" };
export interface KeluaranFotoAkunAdmin {
  foto: ButirFotoAkunAdmin[];
}
/**
 * `ambilFoto {aksi: 'laporGagal'}` (A-187): portal melaporkan unggah Foto Profil yang gagal di browser. Tanpa nama berkas dan
 * tanpa isi foto. `ukuran` byte (0 = tidak diketahui), `lamaMs` lama semua percobaan, `tundaMs` jeda dari kegagalan sampai
 * laporan terkirim (laporan menunggu koneksi).
 */
export interface MasukanLaporFoto {
  aksi: "laporGagal";
  tahap: TahapFoto;
  kode: string;
  ukuran: number;
  percobaan: number;
  lamaMs: number;
  tundaMs: number;
}
export interface KeluaranLaporFoto {
  dicatat: true;
}
/** Hasil `akunSimpan`: jumlah salinan foto di pendaftaran yang ikut diperbarui (A-143). */
export interface KeluaranFotoAkunSimpan {
  disinkron: number;
}

// --- kelolaKabar (A-130) ---

/** Pertanyaan pada masukan `simpan`: kunci selain id, label, jenis, wajib boleh dilewati (server mengisi bawaan). */
export interface MasukanPertanyaanKabar {
  id: string;
  label: string;
  keterangan?: string;
  jenis: JenisPertanyaanKabar;
  wajib: boolean;
  banyak?: boolean;
  opsi?: OpsiPertanyaanKabar[];
  maks?: number | null;
  tampilJika?: TampilJikaKabar | null;
}
export interface MasukanFormulirKabar {
  pertanyaan: MasukanPertanyaanKabar[];
  syaratSertifikat: boolean;
}
export interface MasukanKabarSimpan {
  aksi: "simpan";
  /** null = kabar umum (akar). */
  programId: string | null;
  id: string;
  judul: string;
  isi: string;
  jenis: JenisKabar;
  popup: boolean;
  mulaiMs: number;
  sampaiMs: number | null;
  sasaran: SasaranKabar;
  formulir: MasukanFormulirKabar | null;
}
/**
 * `penerimaanSimpan` (A-183): pesan penerimaan satu peran di satu program. `pertanyaan` kosong = pengumuman dengan tombol
 * `labelKonfirmasi`; berisi = formulir (labelKonfirmasi null). Seminar hanya peran peserta.
 */
export interface MasukanKabarPenerimaanSimpan {
  aksi: "penerimaanSimpan";
  programId: string;
  peran: Peran;
  judul: string;
  isi: string;
  pertanyaan: MasukanPertanyaanKabar[];
  labelKonfirmasi: string | null;
}
export interface KeluaranKabarPenerimaanSimpan {
  /** Id kabar: `penerimaan-<peran>`. */
  id: string;
  dibuat: boolean;
}
export interface MasukanKabarRujuk {
  aksi: "terbit" | "tarik" | "hapus";
  programId: string | null;
  id: string;
}
export interface MasukanKabarHasil {
  aksi: "hasil";
  programId: string;
  id: string;
}
export interface MasukanKabarAmbilBerkasJawaban {
  aksi: "ambilBerkasJawaban";
  programId: string;
  id: string;
  uid: string;
  qid: string;
}
export type IsianMasukan = { teks: string } | { pilihan: string[] };
export interface BerkasMasukan {
  tipe: TipeBerkasJawaban;
  base64: string;
  nama: string;
}
export interface MasukanKabarJawab {
  aksi: "jawab";
  programId: string;
  id: string;
  /** Jawaban teks dan pilihan. Pertanyaan berkas tidak diisi di sini. */
  isian: Record<string, IsianMasukan>;
  /** Berkas baru per pertanyaan berkas. Tanpa entri: berkas yang tersimpan dipertahankan. */
  berkas?: Record<string, BerkasMasukan>;
}
export interface MasukanKabarAmbilBerkas {
  aksi: "ambilBerkas";
  programId: string;
  id: string;
  qid: string;
}
// --- kelolaKabar: sertifikat (A-151, A-152) ---

export interface MasukanSertifikatProgram {
  aksi: "sertifikatCalon" | "sertifikatDaftar";
  programId: string;
}
export interface IsiSertifikat {
  nomor: string;
  nama: string;
  peranLabel: string;
  keterangan: string;
}
export interface MasukanSertifikatSiapkan {
  aksi: "sertifikatSiapkan";
  programId: string;
  /** Tanggal terbit `YYYY-MM-DD` (WIB) untuk semua sertifikat dalam panggilan ini. */
  terbit: string;
  daftar: (IsiSertifikat & { uid: string })[];
}
export interface MasukanSertifikatUbah extends IsiSertifikat {
  aksi: "sertifikatUbah";
  kode: string;
  terbit: string;
}
export interface MasukanSertifikatTautan {
  aksi: "sertifikatTautan";
  /** `url` null = hapus tautan. */
  daftar: { kode: string; url: string | null }[];
}
export interface MasukanSertifikatCabut {
  aksi: "sertifikatCabut";
  kode: string;
  alasan: string;
}
export interface MasukanSertifikatBuka {
  aksi: "sertifikatBuka";
  kode: string;
}
// --- kelolaKabar: sertifikat tambahan (A-157) ---
export interface MasukanSertifikatTambahan extends IsiSertifikat {
  aksi: "sertifikatTambahan";
  programId: string;
  terbit: string;
  /** Akun portal yang disambungkan (sertifikat muncul di `/sertifikat` miliknya), atau null. */
  uid: string | null;
  /** Admin menyatakan orang itu setuju namanya tampil di halaman verifikasi; harus true. */
  setujuTampil: true;
}
export interface MasukanSertifikatSambung {
  aksi: "sertifikatSambung";
  kode: string;
  /** null = putuskan sambungan. */
  uid: string | null;
}
export interface MasukanSertifikatHapus {
  aksi: "sertifikatHapus";
  kode: string;
}

export type MasukanKelolaKabar =
  | MasukanKabarSimpan
  | MasukanKabarRujuk
  | MasukanKabarHasil
  | MasukanKabarAmbilBerkasJawaban
  | MasukanKabarPenerimaanSimpan
  | MasukanKabarJawab
  | MasukanKabarAmbilBerkas
  | MasukanSertifikatProgram
  | MasukanSertifikatSiapkan
  | MasukanSertifikatUbah
  | MasukanSertifikatTautan
  | MasukanSertifikatCabut
  | MasukanSertifikatBuka
  | MasukanSertifikatTambahan
  | MasukanSertifikatSambung
  | MasukanSertifikatHapus;

export interface KeluaranKabarSimpan {
  /** true bila kabar baru dibuat (status draf), false bila yang ada diperbarui. */
  dibuat: boolean;
}
export interface KeluaranKabarStatus {
  status: StatusKabar;
}
export interface KeluaranKabarHapus {
  dihapus: boolean;
}
export type IsianKeluaran = { teks: string } | { pilihan: string[] } | { berkas: Omit<BerkasJawaban, "path"> };
export interface OrangHasilKabar {
  uid: string;
  /** Nama lengkap dari data pendaftaran; kosong bila pendaftarannya sudah tidak ada. */
  nama: string;
  peran: Peran | null;
  kelas: string | null;
}
export interface KeluaranKabarHasil {
  jumlahJawaban: number;
  /** true bila jawaban lebih dari `BATAS.limitJawabanKabar` (yang dikembalikan hanya sebanyak batas itu). */
  terpotong: boolean;
  jawaban: (OrangHasilKabar & { isian: Record<string, IsianKeluaran>; dikirimMs: number; diperbaruiMs: number })[];
  /** Anggota diterima yang menjadi sasaran tetapi belum menjawab. */
  belum: OrangHasilKabar[];
}
export interface KeluaranKabarBerkas {
  tipe: TipeBerkasJawaban;
  base64: string;
  nama: string;
}
export interface KeluaranKabarJawab {
  /** true bila ini kiriman pertama, false bila jawaban yang ada diperbarui. */
  dikirim: boolean;
  diperbaruiMs: number;
}

/** Satu calon penerima sertifikat (`sertifikatCalon`). */
export interface CalonSertifikat {
  uid: string;
  /** Nama lengkap dari data pendaftaran. */
  nama: string;
  peran: Peran;
  kelas: string | null;
  /** Bimbel: jumlah hadir peserta (`skor.hadir`, 0 bila belum ada), null untuk tentor dan fasilitator. Seminar: 1 atau 0. */
  hadir: number | null;
  /** Memenuhi syarat dasar: bimbel semua yang diterima; seminar yang diterima dan sudah hadir. */
  layak: boolean;
  /** Kode sertifikat aktif orang ini di program ini, bila ada. */
  sertifikatKode: string | null;
}
export interface KeluaranSertifikatCalon {
  jenis: JenisProgram;
  /** true bila pendaftar diterima lebih dari yang dibaca (3 x kuota maksimal). */
  terpotong: boolean;
  calon: CalonSertifikat[];
}
export interface KeluaranSertifikatSiapkan {
  dibuat: number;
  sertifikat: { uid: string; kode: string; nomor: string }[];
  dilewati: { uid: string; alasan: AlasanLewatSertifikat }[];
}
export interface KeluaranSertifikatUbah {
  diubah: boolean;
}
export interface KeluaranSertifikatTautan {
  disimpan: number;
  dilewati: { kode: string; alasan: AlasanLewatSertifikat }[];
}
export interface KeluaranSertifikatCabut {
  status: StatusSertifikat;
}
/** Satu sertifikat di daftar admin (`sertifikatDaftar`); `url` hanya untuk admin. */
export interface SertifikatAdmin {
  kode: string;
  /** null = sertifikat tambahan yang tidak tersambung ke akun (A-156). */
  uid: string | null;
  nama: string;
  nomor: string;
  /** null tepat untuk sertifikat tambahan (A-156). */
  peran: Peran | null;
  kelas: string | null;
  peranLabel: string;
  keterangan: string;
  periode: string;
  terbit: string;
  status: StatusSertifikat;
  alasanCabut: string | null;
  dicabutMs: number | null;
  url: string | null;
  syaratTerpenuhi: boolean;
  /** Sertifikat tambahan (A-156). */
  tambahan: boolean;
  dibuatMs: number;
}
export interface KeluaranSertifikatDaftar {
  terpotong: boolean;
  sertifikat: SertifikatAdmin[];
}
export interface KeluaranSertifikatBuka {
  url: string;
}
export interface KeluaranSertifikatTambahan {
  kode: string;
  nomor: string;
}
export interface KeluaranSertifikatSambung {
  diubah: boolean;
}
export interface KeluaranSertifikatHapus {
  dihapus: boolean;
}

export type MasukanWaktuServer = Record<string, never>;
export interface KeluaranWaktuServer {
  sekarangMs: number;
}

// ---------------------------------------------------------------------------------------------
// 6. Pembantu murni: id, tautan, nama, nomor HP, karakter, tanggal WIB
// ---------------------------------------------------------------------------------------------

export function idKelasValid(v: unknown): v is string {
  return typeof v === "string" && RE_ID_KELAS.test(v);
}

/** Kode sertifikat tersimpan: 12 karakter Crockford base32 huruf besar, tanpa strip (A-149). */
export function kodeSertifikatValid(v: unknown): v is string {
  return typeof v === "string" && RE_KODE_SERTIFIKAT.test(v);
}

/** Nomor sertifikat: 1..`BATAS.sertifikatNomorMaks` karakter menurut `POLA.nomorSertifikat` (A-149). */
export function nomorSertifikatValid(v: unknown): v is string {
  return typeof v === "string" && v.length >= 1 && v.length <= BATAS.sertifikatNomorMaks && RE_NOMOR_SERTIFIKAT.test(v);
}

/** Isi `{n}` templat nomor dengan nomor urut `n` (minimal `BATAS.sertifikatNomorDigit` digit, diisi nol di depan). */
export function isiTemplatNomor(templat: string, n: number): string {
  return templat.replace("{n}", String(n).padStart(BATAS.sertifikatNomorDigit, "0"));
}

/**
 * Templat nomor sertifikat program (A-149): 3..`BATAS.sertifikatTemplatMaks` karakter, tepat satu `{n}`, karakter lain
 * karakter nomor, dan hasil isian nomor 1 (`001`) adalah nomor yang sah.
 */
export function templatNomorValid(v: unknown): v is string {
  if (typeof v !== "string" || v.length < 3 || v.length > BATAS.sertifikatTemplatMaks) return false;
  if (!RE_TEMPLAT_NOMOR.test(v) || v.indexOf("{n}") !== v.lastIndexOf("{n}")) return false;
  return nomorSertifikatValid(isiTemplatNomor(v, 1));
}

export function idMapelValid(v: unknown): v is string {
  return typeof v === "string" && RE_ID_MAPEL.test(v);
}

/** Id dokumen aman: menolak `.`, `..`, `__x__`, garis miring, dan awalan tanda hubung. */
export function idDokumenAman(v: unknown): v is string {
  return typeof v === "string" && RE_ID_AMAN.test(v);
}

export function idSlot(kelas: string, mapel: string): string {
  return `${kelas}_${mapel}`;
}

export function idPertemuan(kelas: string, mapel: string, fase: number): string {
  return `${kelas}_${mapel}_${fase}`;
}

/** Urai `{kelas}_{mapel}_{fase}`. Null bila bentuk salah, atau fase di luar 1..12 atau tidak kanonik ("01"). */
export function uraiIdPertemuan(id: unknown): { kelas: string; mapel: string; fase: number } | null {
  if (typeof id !== "string") return null;
  const m = RE_ID_PERTEMUAN.exec(id);
  if (!m) return null;
  const fase = Number(m[3]);
  if (String(fase) !== m[3] || fase < BATAS.faseMin || fase > BATAS.faseMaks) return null;
  return { kelas: m[1], mapel: m[2], fase };
}

/** Id materi `{pertemuanId}_{n}` dengan n bilangan bulat kanonik 1..20 dan pertemuanId yang sah. */
export function idMateriValid(pertemuanId: unknown, id: unknown): boolean {
  if (typeof pertemuanId !== "string" || typeof id !== "string") return false;
  if (!uraiIdPertemuan(pertemuanId)) return false;
  const awalan = `${pertemuanId}_`;
  if (!id.startsWith(awalan)) return false;
  const sisa = id.slice(awalan.length);
  if (!/^[0-9]{1,2}$/.test(sisa)) return false;
  const n = Number(sisa);
  return String(n) === sisa && n >= 1 && n <= BATAS.materiPerPertemuanMaks;
}

/** Bagian-bagian tautan https yang lolos pemeriksaan bentuk dasar. */
export interface TautanUrai {
  host: string;
  /** Dari `/` pertama setelah host (jalur, query, fragmen); kosong bila tidak ada. */
  jalur: string;
}

/**
 * Pemeriksaan bentuk dasar SEMUA tautan: hanya ASCII tercetak (tanpa spasi, tab, newline, karakter kontrol, Unicode),
 * tanpa `\ " < > ` ``, awalan `https://` huruf kecil, host sebelum `/`, `?`, atau `#` yang berupa nama DNS huruf kecil
 * dengan minimal satu titik (tanpa `@`, port, `%`, titik di akhir, alamat angka, label `xn--`).
 */
export function uraiTautanHttps(v: unknown, maks: number = BATAS.tautanMaks): TautanUrai | null {
  if (typeof v !== "string" || v.length === 0 || v.length > maks) return null;
  if (!RE_KARAKTER_TAUTAN.test(v) || RE_TERLARANG.test(v)) return null;
  const awalan = "https://";
  if (!v.startsWith(awalan)) return null;
  const sisa = v.slice(awalan.length);
  const batas = sisa.search(/[/?#]/);
  const host = batas < 0 ? sisa : sisa.slice(0, batas);
  const jalur = batas >= 0 && sisa[batas] === "/" ? sisa.slice(batas) : "";
  if (!RE_HOST.test(host) || RE_HOST_ANGKA.test(host) || RE_PUNYCODE.test(host)) return null;
  return { host, jalur };
}

/** `https://` apa saja, tanpa kredensial, panjang <= maks. */
export function tautanHttps(v: unknown, maks: number = BATAS.tautanMaks): boolean {
  return uraiTautanHttps(v, maks) !== null;
}

/** Tautan materi: `tautanHttps` yang bukan tautan rapat, sebab materi tetap terbuka sesudah kelas selesai. Tidak boleh kosong. */
export function tautanMateriValid(v: unknown): boolean {
  return tautanHttps(v, BATAS.materiUrlMaks) && bukanTautanRapat(v);
}

/** Tautan Meet: `meet.google.com`, `zoom.us`, atau `*.zoom.us`. Tidak boleh kosong. */
export function tautanMeetValid(v: unknown): boolean {
  const u = uraiTautanHttps(v, BATAS.tautanMaks);
  if (!u) return false;
  return HOST_MEET.tepat.some((h) => h === u.host) || HOST_MEET.akhiran.some((a) => u.host.endsWith(a));
}

/** Tautan rekaman: kosong boleh; host Meet ditolak; `zoom.us` dan `*.zoom.us` hanya dengan jalur `/rec/...`. */
export function tautanRekamanValid(v: unknown): boolean {
  if (v === "") return true;
  const u = uraiTautanHttps(v, BATAS.tautanMaks);
  if (!u) return false;
  if (HOST_REKAMAN.tepat.some((h) => h === u.host)) return true;
  return (
    (u.host === HOST_REKAMAN.zoomHost || u.host.endsWith(HOST_REKAMAN.zoomAkhiran)) &&
    u.jalur.startsWith(HOST_REKAMAN.zoomAwalanJalur) &&
    u.jalur.length > HOST_REKAMAN.zoomAwalanJalur.length
  );
}

/** Tautan abstrak opsional: kosong atau `tautanHttps`. */
export function tautanAbstrakValid(v: unknown): boolean {
  return v === "" || tautanHttps(v, BATAS.tautanMaks);
}

/** Catatan pertemuan serta judul, tautan, dan teks materi ditolak bila memuat tautan rapat (pengurangan risiko, bukan jaminan). */
export function bukanTautanRapat(v: unknown): boolean {
  return typeof v === "string" && !RE_RAPAT.test(v);
}

/** Nama tampil publik. `singkat`: nama depan + inisial kata kedua ("Siti Aminah" menjadi "Siti A."). Mode tak dikenal dianggap `singkat`. */
export function namaTampil(nama: string, mode: TampilNama): string {
  const kata = nama.normalize("NFC").trim().split(/\s+/).filter((k) => k.length > 0);
  if (kata.length === 0) return "";
  if (mode === "lengkap" || kata.length === 1) return kata.join(" ");
  const inisial = (Array.from(kata[1])[0] ?? "").toLocaleUpperCase("id-ID");
  return `${kata[0]} ${inisial}.`;
}

/**
 * Yang dibuang dari nomor telepon: spasi, titik, kurung, semua tanda hubung, dan karakter tak terlihat (penanda arah tulisan,
 * spasi tanpa lebar) yang ikut tersalin dari kartu kontak. Himpunannya sama dengan `buangPemisahNoHp` di validasi.dart.
 */
export const RE_PEMISAH_HP = /[\s().\-\u00AD\u200B-\u200F\u2010-\u2015\u202A-\u202E\u2060-\u2069\u2212\uFE58\uFE63\uFF0D\uFEFF]/g;

/** Normalkan nomor HP Indonesia ke 08xxxxxxxxxx; null bila tidak valid. Sama dengan `normalNoHp` di pendaftaran.ts. */
export function normalNoHpSkema(v: unknown): string | null {
  if (typeof v !== "string") return null;
  let n = v.replace(RE_PEMISAH_HP, "");
  if (n.startsWith("+62")) n = "0" + n.slice(3);
  else if (n.startsWith("62")) n = "0" + n.slice(2);
  return RE_HP.test(n) ? n : null;
}

/** Spasi, karakter kendali, dan karakter tak terlihat, termasuk huruf pengisi kosong (mis. U+3164). Sama dengan `_tepiKosong` di validasi.dart. */
const RE_KOSONG = /[\s\u0000-\u0008\u000E-\u001F\u007F-\u009F\u00AD\u115F\u1160\u200B-\u200F\u202A-\u202E\u2060-\u2069\u3164\uFEFF\uFFA0]/;

/**
 * Normalisasi teks panjang (jawaban, abstrak): `\r\n` jadi `\n`, tepi dipangkas termasuk karakter yang tidak terlihat. Yang di tengah
 * tetap: spasi TIDAK digabung, dan U+200D adalah bagian emoji gabungan.
 */
export function normalTeksPanjang(v: string): string {
  const t = v.replace(/\r\n/g, "\n");
  // Bukan regex `[...]+$`: waktunya kuadratik untuk deretan panjang di tengah teks.
  let awal = 0;
  let akhir = t.length;
  while (awal < akhir && RE_KOSONG.test(t.charAt(awal))) awal++;
  while (akhir > awal && RE_KOSONG.test(t.charAt(akhir - 1))) akhir--;
  return t.slice(awal, akhir);
}

/** Jumlah karakter = panjang UTF-16 (`.length`, sama dengan Dart `String.length`) setelah `normalTeksPanjang`. */
export function hitungKarakter(v: string): number {
  return normalTeksPanjang(v).length;
}

export function abstrakValid(v: unknown): boolean {
  if (typeof v !== "string") return false;
  const n = hitungKarakter(v);
  return n >= BATAS.abstrakMin && n <= BATAS.abstrakMaks;
}

/** Kode 6 digit setelah membuang spasi dan strip; null bila bentuk salah. */
export function normalKodeEnamDigit(v: unknown): string | null {
  if (typeof v !== "string") return null;
  const k = v.replace(/[\s-]/g, "");
  return RE_KODE.test(k) ? k : null;
}

/** Bentuk masukan `absen`: tepat satu dari `token` (16 karakter) atau `kode` (6 digit). */
export function bentukMasukanKodeValid(m: { token?: unknown; kode?: unknown }): boolean {
  const adaToken = m.token !== undefined && m.token !== null;
  const adaKode = m.kode !== undefined && m.kode !== null;
  if (adaToken === adaKode) return false;
  if (adaToken) return typeof m.token === "string" && RE_TOKEN.test(m.token);
  return normalKodeEnamDigit(m.kode) !== null;
}

/** Tanggal `YYYY-MM-DD` yang benar-benar ada. */
export function tanggalWibValid(v: unknown): v is string {
  if (typeof v !== "string" || !RE_TANGGAL.test(v)) return false;
  const [y, m, d] = v.split("-").map(Number);
  const t = new Date(Date.UTC(y, m - 1, d));
  return t.getUTCFullYear() === y && t.getUTCMonth() === m - 1 && t.getUTCDate() === d;
}

const MS_JAM = 3600_000;
const MS_HARI = 24 * MS_JAM;
const OFFSET_WIB_JAM = 7;

/** Milidetik awal hari (00:00 WIB) untuk tanggal WIB. */
export function awalHariWibMs(tanggal: string): number {
  const [y, m, d] = tanggal.split("-").map(Number);
  return Date.UTC(y, m - 1, d) - OFFSET_WIB_JAM * MS_JAM;
}

/** Geser tanggal `YYYY-MM-DD` sebanyak `hari` hari kalender. */
export function geserTanggal(tanggal: string, hari: number): string {
  const [y, m, d] = tanggal.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d + hari)).toISOString().slice(0, 10);
}

/** Akhir fase = 23:59 WIB pada tanggal `selesai` (bagian 3, 5). */
export function akhirFaseMs(selesai: string): number {
  return awalHariWibMs(selesai) + MS_HARI - 60_000;
}

/** Batas `berakhir` terkecil: akhir fase terakhir + max(7, abstrakHari) hari. Juga nilai bawaan `berakhir`. */
export function batasBerakhirMinimalMs(selesaiFaseTerakhir: string, abstrakHari: number): number {
  return akhirFaseMs(selesaiFaseTerakhir) + Math.max(BATAS.berakhirMinHari, abstrakHari) * MS_HARI;
}

/** Pertemuan sah bila `mulaiMs >= WIB(fase.mulai 00:00)` dan `selesaiMs <= WIB(fase.selesai + 1 hari 00:00)`. */
export function pertemuanDalamFase(fase: Pick<Fase, "mulai" | "selesai">, mulaiMs: number, selesaiMs: number): boolean {
  return mulaiMs >= awalHariWibMs(fase.mulai) && selesaiMs <= awalHariWibMs(geserTanggal(fase.selesai, 1));
}

/** Durasi pertemuan 15 menit..6 jam dan selesai setelah mulai. */
export function durasiPertemuanValid(mulaiMs: number, selesaiMs: number): boolean {
  const menit = (selesaiMs - mulaiMs) / 60_000;
  return menit >= BATAS.durasiPertemuanMinMenit && menit <= BATAS.durasiPertemuanMaksMenit;
}

// ---------------------------------------------------------------------------------------------
// 7. Pemeriksa deklaratif (bentuk dokumen dan masukan/keluaran callable)
// ---------------------------------------------------------------------------------------------

type Pemeriksa = ((v: unknown, jalur: string, galat: string[]) => void) & { opsional?: boolean };

const adalahObjek = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

function opsi(p: Pemeriksa): Pemeriksa {
  return Object.assign((v: unknown, j: string, g: string[]) => p(v, j, g), { opsional: true });
}
function atauNull(p: Pemeriksa): Pemeriksa {
  const f: Pemeriksa = (v, j, g) => {
    if (v !== null) p(v, j, g);
  };
  if (p.opsional) f.opsional = true;
  return f;
}
const teks = (min: number, maks: number, pola?: RegExp): Pemeriksa => (v, j, g) => {
  if (typeof v !== "string") return void g.push(`${j}: harus teks`);
  if (v.length < min || v.length > maks) g.push(`${j}: panjang harus ${min}..${maks}`);
  else if (pola && !pola.test(v)) g.push(`${j}: bentuk tidak sah`);
};
const bulat = (min: number, maks: number): Pemeriksa => (v, j, g) => {
  if (typeof v !== "number" || !Number.isInteger(v)) return void g.push(`${j}: harus bilangan bulat`);
  if (v < min || v > maks) g.push(`${j}: harus ${min}..${maks}`);
};
const pilihan = (daftar: readonly string[]): Pemeriksa => (v, j, g) => {
  if (typeof v !== "string" || !daftar.includes(v)) g.push(`${j}: nilai tidak dikenal`);
};
const bool: Pemeriksa = (v, j, g) => {
  if (typeof v !== "boolean") g.push(`${j}: harus true atau false`);
};
const benar: Pemeriksa = (v, j, g) => {
  if (v !== true) g.push(`${j}: harus true`);
};
const waktu: Pemeriksa = (v, j, g) => {
  const ok =
    (typeof v === "number" && Number.isFinite(v) && v >= 0) ||
    (adalahObjek(v) && typeof (v as { toMillis?: unknown }).toMillis === "function");
  if (!ok) g.push(`${j}: harus waktu`);
};
const ms: Pemeriksa = (v, j, g) => {
  if (typeof v !== "number" || !Number.isInteger(v) || v < 0) g.push(`${j}: harus milidetik bilangan bulat`);
};
const tanggal: Pemeriksa = (v, j, g) => {
  if (!tanggalWibValid(v)) g.push(`${j}: tanggal WIB tidak sah`);
};
const kustom = (f: (v: unknown) => boolean, pesan: string): Pemeriksa => (v, j, g) => {
  if (!f(v)) g.push(`${j}: ${pesan}`);
};
const apa: Pemeriksa = () => undefined;

function larik(item: Pemeriksa, min: number, maks: number, kunciUnik?: string | true): Pemeriksa {
  return (v, j, g) => {
    if (!Array.isArray(v)) return void g.push(`${j}: harus larik`);
    // Jumlah yang salah langsung ditolak: isi larik yang terlalu panjang tidak diperiksa butir demi butir.
    if (v.length < min || v.length > maks) return void g.push(`${j}: jumlah harus ${min}..${maks}`);
    v.forEach((x, i) => item(x, `${j}[${i}]`, g));
    if (kunciUnik !== undefined) {
      const kunci = v.map((x) => (kunciUnik === true ? x : adalahObjek(x) ? x[kunciUnik] : undefined));
      const unik = new Set(kunci.map((k) => JSON.stringify(k)));
      if (unik.size !== kunci.length) g.push(`${j}: Daftar memuat duplikat.`);
    }
  };
}
function objek(kolom: Record<string, Pemeriksa>): Pemeriksa {
  return (v, j, g) => {
    if (!adalahObjek(v)) return void g.push(`${j}: harus objek`);
    for (const [k, p] of Object.entries(kolom)) {
      if (v[k] === undefined) {
        if (!p.opsional) g.push(`${j}.${k}: wajib`);
      } else p(v[k], `${j}.${k}`, g);
    }
    // Object.hasOwn, bukan `in`: kunci seperti constructor, toString, dan __proto__ tidak boleh lolos sebagai kunci dikenal.
    // Cukup kunci asing pertama yang disebut, supaya jumlah galat tidak mengikuti ukuran masukan.
    const asing = Object.keys(v).find((k) => !Object.hasOwn(kolom, k));
    if (asing !== undefined) g.push(`${j}.${asing}: kunci tidak dikenal`);
  };
}
const tId = teks(1, BATAS.idDokumenMaks, RE_ID_AMAN);
const tKelas = teks(1, BATAS.idKelasMaks, RE_ID_KELAS);
const tMapel = teks(1, BATAS.idMapelMaks, RE_ID_MAPEL);
const nol = bulat(0, Number.MAX_SAFE_INTEGER);
const bulatApa = bulat(-Number.MAX_SAFE_INTEGER, Number.MAX_SAFE_INTEGER);

const poinSpek: Record<string, Pemeriksa> = Object.fromEntries(
  Object.entries(POIN_RENTANG).map(([k, [a, b]]) => [k, bulat(a, b)]),
);

// --- Pertanyaan pendaftaran (A-165). Didefinisikan di sini karena dipakai spek program. ---

const tPertanyaanKabar = teks(1, BATAS.idMapelMaks, RE_ID_PERTANYAAN);
const spekTampilJika = objek({ id: tPertanyaanKabar, nilai: tPertanyaanKabar });
const tIlustrasi = teks(1, 1000, re("urlIlustrasi"));
const spekOpsiDaftar = larik(
  objek({ id: tPertanyaanKabar, label: teks(1, BATAS.kabarOpsiLabelMaks) }),
  0,
  BATAS.pendaftaranOpsiMaks,
  "id",
);

const kolomPertanyaanDaftar: Record<string, Pemeriksa> = {
  id: tPertanyaanKabar,
  label: teks(1, BATAS.kabarLabelMaks),
  jenis: pilihan(ENUM.jenisPertanyaanPendaftaran),
  wajib: bool,
};
/** Pertanyaan tersimpan: semua kunci wajib. */
const spekPertanyaanDaftar = objek({
  ...kolomPertanyaanDaftar,
  keterangan: teks(0, BATAS.pendaftaranKeteranganMaks),
  banyak: bool,
  opsi: spekOpsiDaftar,
  maks: atauNull(bulat(1, BATAS.pendaftaranTeksMaks)),
  tampilJika: atauNull(spekTampilJika),
  ilustrasi: atauNull(tIlustrasi),
});
/** Pertanyaan masukan: selain id, label, jenis, wajib boleh dilewati. */
const spekMasukanPertanyaanDaftar = objek({
  ...kolomPertanyaanDaftar,
  keterangan: opsi(teks(0, BATAS.pendaftaranKeteranganMaks)),
  banyak: opsi(bool),
  opsi: opsi(spekOpsiDaftar),
  maks: opsi(atauNull(bulat(1, BATAS.pendaftaranTeksMaks))),
  tampilJika: opsi(atauNull(spekTampilJika)),
  ilustrasi: opsi(atauNull(tIlustrasi)),
});

/** Daftar pertanyaan satu peran: bentuk masukan, lalu bentuk tersimpan setelah dinormalkan, lalu silang. */
const pertanyaanSpek = laluSilang(
  larik(spekMasukanPertanyaanDaftar, 0, BATAS.pendaftaranPertanyaanMaks, "id"),
  (v, j) => periksaPertanyaanPendaftaran((v as MasukanPertanyaanPendaftaran[]).map(normalPertanyaanPendaftaran), j),
);
const jenjangDiterima = opsi(larik(pilihan(ENUM.jenjang), 0, ENUM.jenjang.length, true));

const kuotaSpek = atauNull(bulat(0, Number.MAX_SAFE_INTEGER));
const stafSpek = objek({
  buka: atauNull(waktu),
  tutup: atauNull(waktu),
  kuota: atauNull(bulat(BATAS.kuotaMin, BATAS.kuotaMaks)),
  info: teks(0, BATAS.infoPendaftaranMaks),
  pertanyaan: pertanyaanSpek,
  jenjang: jenjangDiterima,
});

/** Spesifikasi kolom `program`; dipakai juga untuk memeriksa nilai `perubahan` di `kelolaProgram.simpan`. */
const KOLOM_PROGRAM: Record<string, Pemeriksa> = {
  jenis: pilihan(ENUM.jenisProgram),
  judul: teks(BATAS.judulProgramMin, BATAS.judulProgramMaks),
  deskripsi: teks(0, BATAS.deskripsiMaks),
  status: pilihan(ENUM.statusProgram),
  uji: opsi(bool),
  buka: opsi(atauNull(waktu)),
  tutup: opsi(atauNull(waktu)),
  kuota: opsi(kuotaSpek),
  seleksi: opsi(pilihan(ENUM.seleksi)),
  jumlahPendaftar: opsi(nol),
  waktuAcara: opsi(teks(0, 500)),
  tempat: opsi(teks(0, 500)),
  pendaftaran: opsi(
    objek({
      peserta: objek({ info: teks(0, BATAS.infoPendaftaranMaks), pertanyaan: pertanyaanSpek, jenjang: jenjangDiterima }),
      tentor: stafSpek,
      fasilitator: stafSpek,
    }),
  ),
  jumlahTentor: opsi(nol),
  jumlahFasilitator: opsi(nol),
  kelas: opsi(larik(tKelas, 0, BATAS.kelasMaks, true)),
  mapel: opsi(
    larik(objek({ id: tMapel, nama: teks(1, BATAS.mapelNamaMaks), singkatan: teks(1, BATAS.mapelSingkatanMaks) }), 0, BATAS.mapelMaks, "id"),
  ),
  fase: opsi(
    larik(
      objek({ no: bulat(BATAS.faseMin, BATAS.faseMaks), nama: teks(1, BATAS.faseNamaMaks), mulai: tanggal, selesai: tanggal }),
      0,
      BATAS.faseMaks,
      "no",
    ),
  ),
  berakhir: opsi(atauNull(waktu)),
  panduan: opsi(
    objek({
      peserta: teks(0, BATAS.panduanMaks),
      tentor: teks(0, BATAS.panduanMaks),
      fasilitator: teks(0, BATAS.panduanMaks),
    }),
  ),
  poin: opsi(objek(poinSpek)),
  tampilNama: opsi(pilihan(ENUM.tampilNama)),
  konsultasi: opsi(bool),
  sertifikat: opsi(
    objek({
      templatNomor: kustom(templatNomorValid, "templat harus memuat tepat satu {n}, huruf, angka, spasi, atau . / _ ( ) -"),
      terbuka: bool,
    }),
  ),
  pertemuanDibuat: opsi(bool),
  rekamanDiturunkan: opsi(waktu),
  dataDihapus: opsi(waktu),
  // Cermin absen seminar (hanya seminar, lihat `silang`); bukan `KUNCI_PERUBAHAN_PROGRAM`, jadi `simpan` menolaknya.
  absenDibuka: opsi(bool),
  absenSampai: opsi(atauNull(waktu)),
  bukaKe: opsi(nol),
  dibuatOleh: opsi(tId),
  dibuat: waktu,
  diperbarui: waktu,
  diperbaruiOleh: opsi(tId),
};

/** Kolom penghitung percobaan kode: dokumen `coba` pertemuan bimbel (ditambah `uid`) dan `pendaftar.coba` seminar. */
const kolomCoba: Record<string, Pemeriksa> = {
  bukaKe: nol,
  gagalBeruntun: bulat(0, BATAS.kodeGagalBeruntunKunci),
  totalTebakan: bulat(0, BATAS.kodeTebakanMaks),
  jumlahKunci: nol,
  sampai: atauNull(waktu),
  terakhir: atauNull(waktu),
};

/** Kolom rahasia kode absen: `rahasia/kunci` pertemuan bimbel dan `rahasia/kunci` program seminar. */
const kolomRahasia: Record<string, Pemeriksa> = {
  kunci: teks(64, 64, re("kunciHex")),
  bukaKe: bulat(1, Number.MAX_SAFE_INTEGER),
  periodeDetik: bulat(POIN_RENTANG.kodeDetik[0], POIN_RENTANG.kodeDetik[1]),
};

const spekAnggotaSlot = larik(objek({ uid: tId, nama: teks(1, BATAS.namaMaks) }), 0, 50, "uid");

// --- Sertifikat (A-149) ---

/** Pesan bila centang persetujuan nama tampil tidak dikirim (A-157); dikutip kontrak bagian 8.13. */
export const GALAT_SETUJU_TAMPIL = "Centang persetujuan bahwa orang ini setuju namanya tampil di halaman verifikasi.";

const tKodeSertifikat = teks(BATAS.sertifikatKodePanjang, BATAS.sertifikatKodePanjang, RE_KODE_SERTIFIKAT);
/** Isian sertifikat yang diisi admin (sama di dokumen `sertifikat`, `verifikasi`, dan masukan siapkan/ubah). */
const kolomIsiSertifikat: Record<string, Pemeriksa> = {
  nomor: kustom(nomorSertifikatValid, `nomor harus 1..${BATAS.sertifikatNomorMaks} karakter: huruf, angka, spasi, atau . / _ ( ) -`),
  // Tidak boleh hanya spasi: halaman verifikasi akan menampilkan baris kosong (A-203).
  nama: teks(1, BATAS.sertifikatNamaMaks, /\S/),
  peranLabel: teks(1, BATAS.sertifikatPeranLabelMaks, /\S/),
  keterangan: teks(0, BATAS.sertifikatKeteranganMaks),
};

// --- Kabar dan formulir (A-130) ---

const tKabar = teks(1, 60, RE_ID_KABAR);
/** Peta berkunci pola dengan paling banyak `maks` butir; tiap nilai diperiksa `nilai`. */
function peta(kunci: RegExp, nilai: Pemeriksa, maks: number): Pemeriksa {
  return (v, j, g) => {
    if (!adalahObjek(v)) return void g.push(`${j}: harus objek`);
    const isi = Object.entries(v);
    if (isi.length > maks) return void g.push(`${j}: paling banyak ${maks} butir`);
    for (const [k, x] of isi) {
      if (!kunci.test(k)) g.push(`${j}.${k}: kunci tidak sah`);
      else nilai(x, `${j}.${k}`, g);
    }
  };
}

/** Jalankan `p`; bila tidak menambah galat, jalankan pemeriksaan silang `f` (galatnya ditambahkan apa adanya). */
function laluSilang(p: Pemeriksa, f: (v: unknown, j: string) => string[]): Pemeriksa {
  return (v, j, g) => {
    const awal = g.length;
    p(v, j, g);
    if (g.length === awal) g.push(...f(v, j));
  };
}

const spekOpsiKabar = larik(objek({ id: tPertanyaanKabar, label: teks(1, BATAS.kabarOpsiLabelMaks) }), 0, BATAS.kabarOpsiMaks, "id");

/** Pertanyaan tersimpan: semua kunci wajib. */
const spekPertanyaanKabar = objek({
  id: tPertanyaanKabar,
  label: teks(1, BATAS.kabarLabelMaks),
  keterangan: teks(0, BATAS.kabarKeteranganMaks),
  jenis: pilihan(ENUM.jenisPertanyaanKabar),
  wajib: bool,
  banyak: bool,
  opsi: spekOpsiKabar,
  maks: atauNull(bulat(1, BATAS.kabarTeksMaks)),
  tampilJika: atauNull(spekTampilJika),
});
// Bentuk tersimpan: pertanyaan boleh kosong hanya untuk pesan penerimaan berjenis pengumuman (A-183); masukan `simpan` tetap
// minimal satu (`spekMasukanFormulirKabar`), dan `penerimaanSimpan` mewajibkan `labelKonfirmasi` bila kosong.
const spekFormulirKabar = objek({
  pertanyaan: larik(spekPertanyaanKabar, 0, BATAS.kabarPertanyaanMaks, "id"),
  syaratSertifikat: bool,
  labelKonfirmasi: opsi(teks(1, BATAS.kabarLabelKonfirmasiMaks)),
});
const spekSasaranKabar = objek({
  peran: larik(pilihan(ENUM.peran), 0, ENUM.peran.length, true),
  kelas: larik(tKelas, 0, BATAS.kelasMaks, true),
});

/** Pertanyaan masukan `simpan`: keterangan, banyak, opsi, maks, dan tampilJika boleh dilewati. */
const spekMasukanPertanyaanKabar = objek({
  id: tPertanyaanKabar,
  label: teks(1, BATAS.kabarLabelMaks),
  keterangan: opsi(teks(0, BATAS.kabarKeteranganMaks)),
  jenis: pilihan(ENUM.jenisPertanyaanKabar),
  wajib: bool,
  banyak: opsi(bool),
  opsi: opsi(spekOpsiKabar),
  maks: opsi(atauNull(bulat(1, BATAS.kabarTeksMaks))),
  tampilJika: opsi(atauNull(spekTampilJika)),
});

/**
 * Bentuk tersimpan dari pertanyaan masukan (sudah lolos `spekMasukanPertanyaanKabar`): label, keterangan, dan label opsi
 * dipangkas; `keterangan` bawaan kosong, `banyak` bawaan false, `opsi` bawaan kosong, `maks` bawaan
 * `BATAS.kabarTeksBawaan` untuk teks dan null untuk lainnya, `tampilJika` bawaan null. Tidak memvalidasi.
 */
export function normalPertanyaanKabar(m: MasukanPertanyaanKabar): PertanyaanKabar {
  return {
    id: m.id,
    label: m.label.trim(),
    keterangan: (m.keterangan ?? "").trim(),
    jenis: m.jenis,
    wajib: m.wajib,
    banyak: m.banyak ?? false,
    opsi: (m.opsi ?? []).map((o) => ({ id: o.id, label: o.label.trim() })),
    maks: m.maks !== undefined && m.maks !== null ? m.maks : m.jenis === "teks" ? BATAS.kabarTeksBawaan : null,
    tampilJika: m.tampilJika ? { id: m.tampilJika.id, nilai: m.tampilJika.nilai } : null,
  };
}

export function normalFormulirKabar(m: MasukanFormulirKabar): FormulirKabar {
  return { pertanyaan: m.pertanyaan.map(normalPertanyaanKabar), syaratSertifikat: m.syaratSertifikat };
}

/** Batas yang berbeda antara formulir kabar dan pertanyaan pendaftaran. */
interface AturanFormulir {
  opsiMaks: number;
  /** Jenis yang mengunggah berkas. */
  unggah: readonly string[];
  unggahMaks: number;
  galatUnggah: string;
}

type PertanyaanSilang = Pick<PertanyaanKabar, "id" | "opsi" | "maks" | "banyak" | "tampilJika"> & { jenis: string };

/**
 * Silang daftar pertanyaan tersimpan (bentuk dasar sudah sah): kunci per jenis, batas pertanyaan unggahan, dan `tampilJika`
 * SATU TINGKAT: merujuk pertanyaan pilihan yang LEBIH AWAL dan tidak bersyarat, dengan `nilai` salah satu opsinya. Aturan ini
 * mencegah rujukan maju dan siklus. `jalur` menunjuk larik pertanyaannya.
 */
function galatPertanyaan(pertanyaan: readonly PertanyaanSilang[], jalur: string, a: AturanFormulir): string[] {
  const g: string[] = [];
  const sebelumnya = new Map<string, PertanyaanSilang>();
  let unggahan = 0;
  pertanyaan.forEach((p, i) => {
    const j = `${jalur}[${i}]`;
    if (p.jenis === "pilihan") {
      if (p.opsi.length < BATAS.kabarOpsiMin) g.push(`${j}.opsi: Pertanyaan pilihan butuh ${BATAS.kabarOpsiMin} sampai ${a.opsiMaks} opsi.`);
      if (p.maks !== null) g.push(`${j}.maks: hanya untuk pertanyaan teks`);
    } else {
      if (p.opsi.length > 0) g.push(`${j}.opsi: hanya untuk pertanyaan pilihan`);
      if (p.banyak) g.push(`${j}.banyak: hanya untuk pertanyaan pilihan`);
      if (p.jenis === "teks" && p.maks === null) g.push(`${j}.maks: wajib untuk pertanyaan teks`);
      if (a.unggah.includes(p.jenis) && p.maks !== null) g.push(`${j}.maks: hanya untuk pertanyaan teks`);
    }
    if (a.unggah.includes(p.jenis)) unggahan += 1;
    if (p.tampilJika !== null) {
      const rujukan = sebelumnya.get(p.tampilJika.id);
      if (rujukan === undefined || rujukan.jenis !== "pilihan" || rujukan.tampilJika !== null) {
        g.push(`${j}.tampilJika: Pertanyaan bersyarat hanya boleh merujuk pertanyaan pilihan sebelumnya yang tidak bersyarat.`);
      } else if (!rujukan.opsi.some((o) => o.id === p.tampilJika?.nilai)) {
        g.push(`${j}.tampilJika.nilai: bukan opsi pertanyaan yang dirujuk`);
      }
    }
    sebelumnya.set(p.id, p);
  });
  if (unggahan > a.unggahMaks) g.push(`${jalur}: ${a.galatUnggah}`);
  return g;
}

/** Pemeriksaan silang formulir kabar tersimpan. Mengembalikan daftar galat (kosong = sah). */
export function galatFormulirKabar(f: FormulirKabar, jalur = "formulir"): string[] {
  return galatPertanyaan(f.pertanyaan, `${jalur}.pertanyaan`, {
    opsiMaks: BATAS.kabarOpsiMaks,
    unggah: ["berkas"],
    unggahMaks: BATAS.kabarBerkasMaks,
    galatUnggah: `Paling banyak ${BATAS.kabarBerkasMaks} pertanyaan unggah berkas per formulir.`,
  });
}

/**
 * Bentuk tersimpan dari pertanyaan pendaftaran (A-165): seperti `normalPertanyaanKabar`, dengan `keterangan` banyak baris dan
 * `ilustrasi` bawaan null. Tidak memvalidasi.
 */
export function normalPertanyaanPendaftaran(m: MasukanPertanyaanPendaftaran): PertanyaanPendaftaran {
  const dasar = normalPertanyaanKabar(m as unknown as MasukanPertanyaanKabar);
  return {
    ...dasar,
    jenis: m.jenis,
    keterangan: normalTeksPanjang(m.keterangan ?? ""),
    ilustrasi: m.ilustrasi ? m.ilustrasi : null,
  } as PertanyaanPendaftaran;
}

/**
 * Pertanyaan yang sudah TERSIMPAN dari sebelum ada jenis (`{id, label, wajib, maks?}`) dibaca sebagai pertanyaan teks.
 * Hanya untuk dokumen yang sudah ada: kiriman klien tetap wajib menyebut `jenis`. Nilai lain dikembalikan apa adanya.
 */
export function pertanyaanTersimpan(q: unknown): unknown {
  if (q === null || typeof q !== "object" || Array.isArray(q)) return q;
  const r = q as Record<string, unknown>;
  if (r.jenis !== undefined || typeof r.id !== "string" || typeof r.label !== "string") return q;
  return normalPertanyaanPendaftaran({ ...r, jenis: "teks", wajib: r.wajib === true } as unknown as MasukanPertanyaanPendaftaran);
}

/** `pendaftaran` tersimpan dengan pertanyaan semua peran lewat `pertanyaanTersimpan`. */
export function pendaftaranTersimpan(pendaftaran: unknown): unknown {
  if (pendaftaran === null || typeof pendaftaran !== "object" || Array.isArray(pendaftaran)) return pendaftaran;
  return Object.fromEntries(
    Object.entries(pendaftaran as Record<string, unknown>).map(([peran, nilai]) => {
      const daftar = (nilai as { pertanyaan?: unknown } | null)?.pertanyaan;
      return [peran, Array.isArray(daftar) ? { ...(nilai as object), pertanyaan: daftar.map(pertanyaanTersimpan) } : nilai];
    }),
  );
}

/** Bentuk dan silang daftar pertanyaan pendaftaran tersimpan: satu pilihan saja, tanpa syarat tampil. */
export function periksaPertanyaanPendaftaran(pertanyaan: readonly unknown[], jalur = "pertanyaan"): string[] {
  const g: string[] = [];
  pertanyaan.forEach((p, i) => spekPertanyaanDaftar(p, `${jalur}[${i}]`, g));
  if (g.length > 0) return g;
  const daftar = pertanyaan as readonly PertanyaanPendaftaran[];
  daftar.forEach((p, i) => {
    if (p.banyak) g.push(`${jalur}[${i}].banyak: pertanyaan pendaftaran hanya menerima satu pilihan`);
    if (p.tampilJika !== null) g.push(`${jalur}[${i}].tampilJika: pertanyaan pendaftaran tidak bersyarat`);
  });
  if (g.length > 0) return g;
  return galatPertanyaan(daftar, jalur, {
    opsiMaks: BATAS.pendaftaranOpsiMaks,
    unggah: ["berkas", "gambar"],
    unggahMaks: BATAS.pendaftaranBerkasMaks,
    galatUnggah: `Paling banyak ${BATAS.pendaftaranBerkasMaks} pertanyaan unggahan per peran.`,
  });
}

/** Bentuk dan silang formulir tersimpan sekaligus. */
export function periksaFormulirKabar(f: unknown, jalur = "formulir"): string[] {
  const g: string[] = [];
  spekFormulirKabar(f, jalur, g);
  if (g.length === 0) g.push(...galatFormulirKabar(f as FormulirKabar, jalur));
  return g;
}

/** Filter kelas hanya berlaku untuk peserta: sasaran berkelas dengan saringan peran wajib memuat peserta. */
function galatSasaranKabar(s: SasaranKabar, jalur: string): string[] {
  if (s.kelas.length > 0 && s.peran.length > 0 && !s.peran.includes("peserta")) {
    return [`${jalur}.kelas: Filter kelas hanya berlaku untuk peserta.`];
  }
  return [];
}
const spekSasaranKabarSilang = laluSilang(spekSasaranKabar, (v, j) => galatSasaranKabar(v as SasaranKabar, j));

/** Formulir masukan: bentuk masukan, lalu bentuk tersimpan setelah dinormalkan (label kosong setelah dipangkas ditolak), lalu silang. */
const spekMasukanFormulirKabar = laluSilang(
  objek({ pertanyaan: larik(spekMasukanPertanyaanKabar, 1, BATAS.kabarPertanyaanMaks, "id"), syaratSertifikat: bool }),
  (v, j) => periksaFormulirKabar(normalFormulirKabar(v as MasukanFormulirKabar), j),
);

const spekBerkasJawaban = objek({
  path: teks(1, 400),
  nama: teks(1, BATAS.jawabanBerkasNamaMaks),
  tipe: pilihan(TIPE_BERKAS_JAWABAN),
  ukuran: bulat(1, BATAS.jawabanBerkasMaksByte),
});
const tIsianTeks = teks(1, BATAS.kabarTeksMaks);
const tIsianPilihan = larik(tPertanyaanKabar, 1, BATAS.kabarOpsiMaks, true);
/** Satu isian tersimpan: tepat satu dari teks (tidak kosong), pilihan (minimal satu), atau berkas. */
const spekIsianJawaban = menurutKunci({
  teks: objek({ teks: tIsianTeks }),
  pilihan: objek({ pilihan: tIsianPilihan }),
  berkas: objek({ berkas: spekBerkasJawaban }),
});

// --- Data pendaftar (A-163, A-165) ---

const spekIsianDaftar = menurutKunci({
  teks: objek({ teks: teks(1, BATAS.pendaftaranTeksMaks) }),
  pilihan: objek({ pilihan: larik(tPertanyaanKabar, 1, BATAS.pendaftaranOpsiMaks, true) }),
  berkas: objek({ berkas: spekBerkasJawaban }),
});

const tTahun = teks(4, 4, re("angkatan"));
const kolomProfilSalin: Record<string, Pemeriksa> = {
  nama: teks(1, BATAS.namaMaks),
  noHp: teks(9, 16, re("noHpProfil")),
  instagram: opsi(teks(1, BATAS.instagramMaks, re("instagramProfil"))),
  jenisKelamin: opsi(pilihan(ENUM.jenisKelamin)),
  tanggalLahir: tanggal,
  negara: opsi(teks(1, BATAS.negaraMaks)),
  kotaLuar: opsi(teks(1, BATAS.kotaMaks)),
  provinsi: teks(1, BATAS.provinsiMaks),
  kota: teks(1, BATAS.kotaMaks),
  alamat: teks(BATAS.alamatMin, BATAS.alamatMaks),
  kodePos: teks(5, 5, re("kodePos")),
  jenjang: pilihan(ENUM.jenjang),
  sekolah: opsi(teks(1, BATAS.sekolahMaks)),
  kelas: opsi(pilihan(ENUM.kelasSma)),
  tahunLulus: opsi(tTahun),
  minat: opsi(
    larik(
      objek({ kampus: teks(1, BATAS.minatTeksMaks), jurusan: teks(1, BATAS.minatTeksMaks) }),
      BATAS.minatMin,
      BATAS.minatMaks,
    ),
  ),
  kampus: opsi(teks(1, BATAS.kampusMaks)),
  fakultas: opsi(teks(1, BATAS.fakultasMaks)),
  jurusan: opsi(teks(1, BATAS.prodiMaks)),
  angkatan: opsi(tTahun),
  s1: opsi(
    objek({
      kampus: teks(1, BATAS.kampusMaks),
      fakultas: teks(1, BATAS.fakultasMaks),
      prodi: teks(1, BATAS.prodiMaks),
      tahunMasuk: tTahun,
    }),
  ),
  isian: opsi(peta(RE_ID_PERTANYAAN, spekIsianDaftar, BATAS.pendaftaranPertanyaanMaks)),
};

/** Kolom salinan profil yang ada tepat untuk jenjang itu. */
const KOLOM_PER_JENJANG: Record<Jenjang, readonly string[]> = {
  sma: ["sekolah", "kelas", "minat"],
  gapYear: ["sekolah", "tahunLulus", "minat"],
  s1: ["kampus", "fakultas", "jurusan", "angkatan"],
  s2: ["kampus", "fakultas", "jurusan", "angkatan", "s1"],
};

function spekDataDaftar(tambahan: Record<string, Pemeriksa>): Pemeriksa {
  return laluSilang(objek({ ...kolomProfilSalin, ...tambahan }), (v, j) => {
    const d = v as Record<string, unknown>;
    const wajib = KOLOM_PER_JENJANG[d.jenjang as Jenjang];
    const semua = [...new Set(Object.values(KOLOM_PER_JENJANG).flat())];
    return semua
      .filter((k) => wajib.includes(k) !== (d[k] !== undefined))
      .map((k) => `${j}.${k}: ${wajib.includes(k) ? "wajib" : "tidak dipakai"} untuk jenjang ${String(d.jenjang)}`);
  });
}

const setujuDasar = { data: benar, versi: teks(7, 10, re("versiKebijakan")), pada: waktu, izinOrangTua: opsi(benar) };
const spekDataSeminar = spekDataDaftar({ setuju: objek(setujuDasar) });
const spekDataPeserta = spekDataDaftar({ setuju: objek({ ...setujuDasar, rekaman: benar, kontrak: benar }) });
const spekDataStaf = spekDataDaftar({
  pilihanMapel: larik(tMapel, BATAS.pilihanMapelMin, BATAS.pilihanMapelMaks, true),
  pengalaman: opsi(teks(0, BATAS.pengalamanMaks)),
  kesanggupan: benar,
  setuju: objek({ ...setujuDasar, rekaman: benar, tampilTim: bool }),
});

/** Pilih pemeriksa menurut kunci pertama objek yang dikenal (`teks` bila tidak ada yang cocok). */
function menurutKunci(peta: Record<string, Pemeriksa>): Pemeriksa {
  const urutan = Object.keys(peta);
  return (v, j, g) => {
    const k = adalahObjek(v) ? urutan.find((x) => Object.hasOwn(v, x)) : undefined;
    (peta[k ?? urutan[0] ?? ""] ?? objek({}))(v, j, g);
  };
}
const spekSoalOpsi = larik(objek({ id: teks(1, 20), teks: teks(0, BATAS.bankOpsiMaks) }), 0, 20, "id");

const SPEK_DOKUMEN: Record<NamaDokumen, Pemeriksa> = {
  program: objek(KOLOM_PROGRAM),
  pendaftar: objek({
    uid: tId,
    email: teks(3, 320),
    programId: tId,
    jenis: pilihan(ENUM.jenisProgram),
    peran: opsi(pilihan(["", ...ENUM.peran])),
    data: apa,
    fotoPath: opsi(teks(1, 400)),
    status: pilihan(ENUM.statusPendaftar),
    kelas: opsi(atauNull(tKelas)),
    catatanAdmin: opsi(teks(0, BATAS.catatanAdminMaks)),
    dibuat: waktu,
    diperbarui: waktu,
    diputuskanOleh: opsi(atauNull(tId)),
    diputuskanPada: opsi(atauNull(waktu)),
    // Hanya seminar, hanya ditulis server (lihat `silang`).
    hadir: opsi(atauNull(objek({ waktu, cara: pilihan(ENUM.caraHadir), olehUid: atauNull(tId) }))),
    coba: opsi(objek(kolomCoba)),
  }),
  catatanInternal: objek({ uid: tId, teks: teks(0, BATAS.catatanInternalMaks), diperbarui: waktu }),
  keanggotaan: objek({
    uid: tId,
    programId: tId,
    peran: pilihan(ENUM.peran),
    status: pilihan(ENUM.statusKeanggotaan),
    kelas: atauNull(tKelas),
    mapel: larik(tMapel, 0, 20, true),
    nama: teks(1, BATAS.namaMaks),
    dibuat: waktu,
    diperbarui: waktu,
  }),
  slot: objek({
    kelas: tKelas,
    mapel: tMapel,
    tentor: spekAnggotaSlot,
    tentorUid: larik(tId, 0, 50, true),
    fasilitator: spekAnggotaSlot,
    fasilitatorUid: larik(tId, 0, 50, true),
    diperbarui: waktu,
  }),
  pertemuan: objek({
    kelas: tKelas,
    mapel: tMapel,
    fase: bulat(BATAS.faseMin, BATAS.faseMaks),
    judul: teks(0, BATAS.judulPertemuanMaks),
    mulai: atauNull(waktu),
    selesai: atauNull(waktu),
    linkRekaman: kustom(tautanRekamanValid, "tautan rekaman tidak sah"),
    catatan: kustom(
      (v) => typeof v === "string" && v.length <= BATAS.catatanPertemuanMaks && bukanTautanRapat(v),
      "harus teks <= 1000 tanpa tautan rapat",
    ),
    absenDibuka: bool,
    absenSampai: atauNull(waktu),
    bukaKe: nol,
    dibuat: waktu,
    diperbarui: waktu,
    diperbaruiOleh: atauNull(tId),
    // Hanya ditulis `kelolaPresensi.geserJadwal` (A-122). Pertemuan yang belum pernah digeser tidak punya kolom ini.
    riwayatJadwal: opsi(
      larik(
        objek({
          mulaiLama: waktu,
          selesaiLama: waktu,
          mulaiBaru: waktu,
          selesaiBaru: waktu,
          alasan: teks(BATAS.geserAlasanMin, BATAS.geserAlasanMaks),
          olehPeran: pilihan(ENUM.olehPeran),
          pada: waktu,
        }),
        0,
        BATAS.riwayatJadwalMaks,
      ),
    ),
  }),
  meet: objek({
    tautan: kustom(tautanMeetValid, "tautan Meet tidak sah"),
    diperbarui: waktu,
    diperbaruiOleh: tId,
  }),
  materi: objek({
    pertemuanId: teks(1, 40, RE_ID_PERTEMUAN),
    jenis: pilihan(ENUM.jenisMateri),
    judul: teks(BATAS.materiJudulMin, BATAS.materiJudulMaks),
    url: opsi(teks(0, BATAS.materiUrlMaks)),
    path: opsi(teks(0, 400)),
    nama: opsi(teks(0, BATAS.materiNamaMaks)),
    tipe: opsi(teks(0, BATAS.materiTipeMaks)),
    ukuran: opsi(bulat(0, BATAS.materiUkuranMaksByte)),
    teks: opsi(teks(0, BATAS.materiTeksMaks)),
    penulisUid: atauNull(tId),
    dibuat: waktu,
    diperbarui: waktu,
  }),
  absen: objek({
    uid: tId,
    programId: tId,
    pertemuanId: teks(1, 40, RE_ID_PERTEMUAN),
    mapel: tMapel,
    fase: bulat(BATAS.faseMin, BATAS.faseMaks),
    kelasAsal: tKelas,
    kelasPertemuan: tKelas,
    lintasKelas: bool,
    waktu,
    poinDasar: bulat(0, POIN_RENTANG.hadir[1] + POIN_RENTANG.lintasKelas[1]),
    poinBonus: bulat(0, POIN_RENTANG.bonusMaks[1]),
    bonusOlehUid: opsi(atauNull(tId)),
    bonusPada: opsi(atauNull(waktu)),
    manual: opsi(bool),
    manualOlehUid: opsi(tId),
    manualPada: opsi(waktu),
    uji: opsi(bool),
  }),
  skor: objek({
    uid: tId,
    nama: teks(0, BATAS.namaMaks),
    kelas: atauNull(tKelas),
    poin: bulatApa,
    hadir: nol,
    lintas: nol,
    bonus: nol,
    abstrak: nol,
    hadiah: opsi(nol),
    koreksi: bulatApa,
    uji: opsi(bool),
    diperbarui: waktu,
  }),
  kampanye: objek({
    judul: teks(BATAS.kampanyeJudulMin, BATAS.kampanyeJudulMaks),
    keterangan: teks(0, BATAS.kampanyeKeteranganMaks),
    status: pilihan(ENUM.statusKampanye),
    sumber: atauNull(objek({ ujianId: tId, judulUjian: teks(0, BATAS.judulProgramMaks) })),
    jumlahPenerima: nol,
    totalPoin: nol,
    dibuat: waktu,
    dibuatOlehUid: atauNull(tId),
    diperbarui: waktu,
    diperbaruiOlehUid: atauNull(tId),
  }),
  hadiah: objek({
    uid: tId,
    kampanyeId: teks(1, 60, RE_ID_KAMPANYE),
    judul: teks(BATAS.kampanyeJudulMin, BATAS.kampanyeJudulMaks),
    catatan: teks(0, BATAS.hadiahCatatanMaks),
    poin: bulat(1, BATAS.hadiahPoinMaks),
    olehUid: atauNull(tId),
    waktu,
    diperbarui: waktu,
  }),
  koreksi: objek({
    uid: tId,
    delta: kustom(
      (v) => Number.isInteger(v) && v !== 0 && Math.abs(v as number) <= BATAS.koreksiDeltaMaks,
      `harus bilangan bulat tak nol, maksimal ${BATAS.koreksiDeltaMaks}`,
    ),
    alasan: teks(BATAS.koreksiAlasanMin, BATAS.koreksiAlasanMaks),
    olehUid: atauNull(tId),
    waktu,
  }),
  abstrak: objek({
    uid: tId,
    pertemuanId: teks(1, 40, RE_ID_PERTEMUAN),
    teks: kustom(abstrakValid, `harus ${BATAS.abstrakMin}..${BATAS.abstrakMaks} karakter`),
    tautan: kustom(tautanAbstrakValid, "tautan tidak sah"),
    status: pilihan(ENUM.statusAbstrak),
    catatan: teks(0, BATAS.catatanAbstrakMaks),
    poin: bulat(0, POIN_RENTANG.abstrak[1]),
    dibuat: waktu,
    ditinjauOlehUid: atauNull(tId),
    ditinjauPada: atauNull(waktu),
  }),
  rahasiaKunci: objek({ ...kolomRahasia, dibuat: waktu }),
  coba: objek({ uid: tId, ...kolomCoba }),
  rahasiaSeminar: objek({ ...kolomRahasia, dibuka: bool, absenSampai: waktu, dibuat: waktu }),
  bankSoal: objek({
    mapel: tMapel,
    tipe: pilihan(ENUM.tipeSoal),
    teks: teks(1, BATAS.bankTeksMaks),
    opsi: spekSoalOpsi,
    pernyataan: spekSoalOpsi,
    labelBs: larik(teks(1, 50), 0, 2),
    kunci: apa,
    pembahasan: teks(0, BATAS.bankPembahasanMaks),
    stimulus: opsi(atauNull(objek({ judul: teks(0, 200), teks: teks(0, BATAS.bankTeksMaks) }))),
    kelompok: opsi(teks(0, 100)),
    tingkat: opsi(teks(0, 50)),
    status: pilihan(ENUM.statusBank),
    penulisUid: atauNull(tId),
    penulisNama: teks(0, BATAS.namaMaks),
    programId: atauNull(tId),
    catatanAdmin: teks(0, BATAS.catatanAdminMaks),
    ditinjauOleh: atauNull(tId),
    ditinjauPada: atauNull(waktu),
    dipakaiDi: larik(objek({ ujianId: tId, soalId: tId }), 0, BATAS.bankDipakaiDiMaks),
    dibuat: waktu,
    diperbarui: waktu,
  }),
  alumni: objek({
    nama: teks(1, BATAS.namaMaks),
    kampus: teks(1, BATAS.alumniTeksMaks),
    fakultas: teks(0, BATAS.alumniTeksMaks),
    jurusan: teks(1, BATAS.alumniTeksMaks),
    prodi: teks(0, BATAS.alumniTeksMaks),
    noWa: teks(0, 20, re("kontakWaAlumni")),
    email: teks(0, BATAS.alumniEmailMaks, re("kontakEmailAlumni")),
    instagram: teks(0, 30, re("kontakInstagramAlumni")),
    tiktok: teks(0, 24, re("kontakTiktokAlumni")),
    label: teks(0, BATAS.alumniLabelMaks),
    konselor: bool,
    fotoPath: atauNull(teks(1, 400)),
    fotoUrl: atauNull(kustom((v) => tautanHttps(v, BATAS.alumniFotoUrlMaks), "harus tautan https")),
    setuju: waktu,
    setujuOleh: tId,
    dibuat: waktu,
    diperbarui: waktu,
    diperbaruiOleh: tId,
  }),
  kabar: objek({
    judul: teks(BATAS.kabarJudulMin, BATAS.kabarJudulMaks),
    isi: teks(0, BATAS.kabarIsiMaks),
    jenis: pilihan(ENUM.jenisKabar),
    popup: bool,
    mulai: waktu,
    sampai: atauNull(waktu),
    status: pilihan(ENUM.statusKabar),
    sasaran: spekSasaranKabar,
    formulir: atauNull(spekFormulirKabar),
    sumber: pilihan(ENUM.sumberKabar),
    rujukan: atauNull(teks(1, 40, RE_ID_PERTEMUAN)),
    jumlahJawaban: nol,
    dibuat: waktu,
    diperbarui: waktu,
    terbitPada: atauNull(waktu),
  }),
  jawaban: objek({
    uid: tId,
    kabarId: tKabar,
    isian: peta(RE_ID_PERTANYAAN, spekIsianJawaban, BATAS.kabarPertanyaanMaks),
    dikirim: waktu,
    diperbarui: waktu,
  }),
  bacaanKabar: objek({
    terakhirDilihat: waktu,
    dikonfirmasi: larik(teks(3, 203, re("kunciBacaanKabar")), 0, BATAS.bacaanDikonfirmasiMaks, true),
    diperbarui: waktu,
  }),
  konsultasiSeminar: objek({
    programId: tId,
    diperbarui: waktu,
  }),
  sertifikat: objek({
    uid: atauNull(tId),
    programId: tId,
    judulProgram: teks(BATAS.judulProgramMin, BATAS.judulProgramMaks),
    peran: atauNull(pilihan(ENUM.peran)),
    kelas: atauNull(tKelas),
    ...kolomIsiSertifikat,
    periode: teks(0, BATAS.sertifikatPeriodeMaks),
    terbit: tanggal,
    status: pilihan(ENUM.statusSertifikat),
    alasanCabut: atauNull(teks(BATAS.sertifikatAlasanMin, BATAS.sertifikatAlasanMaks)),
    dicabutPada: atauNull(waktu),
    adaBerkas: bool,
    syaratTerpenuhi: atauNull(waktu),
    tambahan: opsi(bool),
    persetujuanTampil: opsi(atauNull(waktu)),
    dibuat: waktu,
    diperbarui: waktu,
  }),
  berkasSertifikat: objek({
    url: kustom((v) => tautanHttps(v, BATAS.tautanMaks), "harus tautan https"),
    diperbarui: waktu,
  }),
  verifikasi: objek({
    ...kolomIsiSertifikat,
    judulProgram: teks(BATAS.judulProgramMin, BATAS.judulProgramMaks),
    periode: teks(0, BATAS.sertifikatPeriodeMaks),
    terbit: tanggal,
    status: pilihan(ENUM.statusSertifikat),
    dicabutPada: atauNull(waktu),
    jenis: opsi(pilihan(ENUM.jenisVerifikasi)),
    lampiran: opsi(teks(0, BATAS.suratLampiranMaks)),
    penandaTangan: opsi(teks(1, BATAS.suratPenandaTanganMaks)),
  }),
};

function ms_(v: unknown): number | null {
  if (typeof v === "number") return v;
  if (adalahObjek(v) && typeof (v as { toMillis?: unknown }).toMillis === "function") return (v as unknown as Stempel).toMillis();
  return null;
}

function periksaFase(fase: unknown, galat: string[], jalur: string) {
  if (!Array.isArray(fase)) return;
  let sebelumnya: string | null = null;
  fase.forEach((f, i) => {
    if (!adalahObjek(f)) return;
    if (f.no !== i + 1) galat.push(`${jalur}[${i}].no: nomor fase harus berurutan dari 1`);
    if (typeof f.mulai !== "string" || typeof f.selesai !== "string") return;
    if (f.mulai > f.selesai) galat.push(`${jalur}[${i}]: mulai harus <= selesai`);
    if (sebelumnya !== null && f.mulai <= sebelumnya) galat.push(`${jalur}[${i}]: fase tidak boleh tumpang tindih`);
    sebelumnya = f.selesai;
  });
}

function silang(nama: NamaDokumen, d: Record<string, unknown>, id: string | undefined, g: string[]) {
  const cek = (ok: boolean, pesan: string) => {
    if (!ok) g.push(pesan);
  };
  switch (nama) {
    case "program": {
      periksaFase(d.fase, g, "fase");
      if (Array.isArray(d.kelas) && Array.isArray(d.mapel) && Array.isArray(d.fase)) {
        cek(
          d.kelas.length * d.mapel.length * d.fase.length <= BATAS.pertemuanProgramMaks,
          `struktur: kelas x mapel x fase maksimal ${BATAS.pertemuanProgramMaks} pertemuan`,
        );
      }
      if (d.jenis === "bimbel" && typeof d.kuota === "number") {
        cek(d.kuota >= BATAS.kuotaMin && d.kuota <= BATAS.kuotaMaks, "kuota: harus 1..300 untuk bimbel");
      }
      const buka = ms_(d.buka);
      const tutup = ms_(d.tutup);
      if (buka !== null && tutup !== null) cek(tutup > buka, "tutup: Tutup harus setelah buka.");
      if (d.jenis !== "seminar") {
        for (const k of KOLOM_CERMIN_ABSEN_SEMINAR) cek(d[k] === undefined, `${k}: kolom absen hanya untuk program seminar`);
      }
      if (d.absenDibuka === true) cek(ms_(d.absenSampai) !== null, "absenSampai: wajib saat absen dibuka");
      if (Array.isArray(d.fase) && d.fase.length > 0 && adalahObjek(d.fase[d.fase.length - 1])) {
        const akhir = (d.fase[d.fase.length - 1] as Record<string, unknown>).selesai;
        const berakhir = ms_(d.berakhir);
        const abstrakHari = adalahObjek(d.poin) && typeof d.poin.abstrakHari === "number" ? d.poin.abstrakHari : POIN_BAWAAN.abstrakHari;
        if (berakhir !== null && tanggalWibValid(akhir)) {
          cek(berakhir >= batasBerakhirMinimalMs(akhir, abstrakHari), "berakhir: lebih awal dari akhir fase terakhir + masa abstrak");
        }
      }
      break;
    }
    case "pendaftar": {
      const peran = d.peran === undefined || d.peran === "" ? "peserta" : d.peran;
      const spek = d.jenis === "seminar" ? spekDataSeminar : peran === "peserta" ? spekDataPeserta : spekDataStaf;
      spek(d.data, "data", g);
      if (typeof d.uid === "string" && id !== undefined) cek(id === d.uid, "id: harus sama dengan uid");
      if (d.jenis === "seminar") cek(d.fotoPath === undefined, "fotoPath: seminar tanpa foto");
      if (d.jenis === "bimbel" && typeof d.programId === "string" && typeof d.uid === "string") {
        cek(d.fotoPath === `foto/${d.programId}/${d.uid}/formal`, "fotoPath: harus foto/{programId}/{uid}/formal");
      }
      if (d.status === "ditolak") cek(d.kelas === undefined || d.kelas === null, "kelas: pendaftar ditolak tanpa kelas");
      if (d.jenis !== "seminar") {
        cek(d.hadir === undefined, "hadir: hanya untuk pendaftar seminar");
        cek(d.coba === undefined, "coba: hanya untuk pendaftar seminar");
      }
      if (adalahObjek(d.hadir)) {
        cek((d.hadir.cara === "manual") === (d.hadir.olehUid !== null), "hadir.olehUid: terisi tepat bila cara manual");
      }
      break;
    }
    case "catatanInternal":
    case "keanggotaan":
      if (typeof d.uid === "string" && id !== undefined) cek(id === d.uid, "id: harus sama dengan uid");
      if (nama === "keanggotaan" && d.peran !== "peserta" && d.kelas !== null) g.push("kelas: hanya peserta yang punya kelas");
      break;
    case "slot": {
      if (typeof d.kelas === "string" && typeof d.mapel === "string" && id !== undefined) {
        cek(id === idSlot(d.kelas, d.mapel), "id: harus {kelas}_{mapel}");
      }
      for (const [daftar, uids] of [["tentor", "tentorUid"], ["fasilitator", "fasilitatorUid"]] as const) {
        if (Array.isArray(d[daftar]) && Array.isArray(d[uids])) {
          const a = (d[daftar] as unknown[]).map((x) => (adalahObjek(x) ? x.uid : undefined));
          cek(JSON.stringify(a) === JSON.stringify(d[uids]), `${uids}: harus sama dengan uid di ${daftar}`);
        }
      }
      break;
    }
    case "pertemuan": {
      if (id !== undefined && typeof d.kelas === "string" && typeof d.mapel === "string" && typeof d.fase === "number") {
        cek(id === idPertemuan(d.kelas, d.mapel, d.fase), "id: harus {kelas}_{mapel}_{fase}");
      }
      const mulai = ms_(d.mulai);
      const selesai = ms_(d.selesai);
      cek((mulai === null) === (selesai === null), "mulai/selesai: keduanya terisi atau keduanya null");
      if (mulai !== null && selesai !== null) cek(durasiPertemuanValid(mulai, selesai), "selesai: durasi harus 15 menit sampai 6 jam");
      if (d.absenDibuka === true) cek(ms_(d.absenSampai) !== null, "absenSampai: wajib saat absen dibuka");
      break;
    }
    case "materi": {
      const j = d.jenis;
      cek(typeof d.judul !== "string" || bukanTautanRapat(d.judul), "judul: memuat tautan rapat");
      if (j === "tautan") cek(tautanMateriValid(d.url), "url: tautan materi tidak sah");
      if (j === "catatan") {
        cek(typeof d.teks === "string" && d.teks.length > 0, "teks: wajib untuk catatan");
        cek(bukanTautanRapat(d.teks ?? ""), "teks: memuat tautan rapat");
      }
      if (j === "berkas") {
        cek(typeof d.path === "string" && d.path.length > 0, "path: wajib untuk berkas");
        cek(typeof d.nama === "string" && d.nama.length > 0, "nama: wajib untuk berkas");
        cek(typeof d.ukuran === "number", "ukuran: wajib untuk berkas");
        if (typeof d.path === "string" && typeof d.pertemuanId === "string" && id !== undefined) {
          cek(
            new RegExp(`^materi/${POLA.idDokumenAman.slice(1, -1)}/${d.pertemuanId}/${id}\\.[a-z0-9]{1,8}$`).test(d.path),
            "path: harus materi/{programId}/{pertemuanId}/{id}.{ekstensi}",
          );
        }
      }
      if (typeof d.pertemuanId === "string" && id !== undefined) cek(idMateriValid(d.pertemuanId, id), "id: harus {pertemuanId}_{n}, n 1..20");
      break;
    }
    case "absen": {
      const u = uraiIdPertemuan(d.pertemuanId);
      if (typeof d.pertemuanId === "string" && typeof d.uid === "string" && id !== undefined) {
        cek(id === `${d.pertemuanId}_${d.uid}`, "id: harus {pertemuanId}_{uid}");
      }
      if (u) {
        cek(u.kelas === d.kelasPertemuan, "kelasPertemuan: tidak cocok dengan pertemuanId");
        cek(u.mapel === d.mapel, "mapel: tidak cocok dengan pertemuanId");
        cek(u.fase === d.fase, "fase: tidak cocok dengan pertemuanId");
      } else if (typeof d.pertemuanId === "string") g.push("pertemuanId: bentuk tidak sah");
      cek(d.lintasKelas === (d.kelasAsal !== d.kelasPertemuan), "lintasKelas: harus kelasAsal != kelasPertemuan");
      if (d.manual !== true) cek(d.manualOlehUid === undefined && d.manualPada === undefined, "manual: jejak manual tanpa manual=true");
      break;
    }
    case "skor":
      if (typeof d.uid === "string" && id !== undefined) cek(id === d.uid, "id: harus sama dengan uid");
      break;
    case "kampanye":
      if (id !== undefined) cek(RE_ID_KAMPANYE.test(id), "id: bentuk id kampanye tidak sah");
      break;
    case "hadiah":
      if (typeof d.kampanyeId === "string" && typeof d.uid === "string" && id !== undefined) {
        cek(id === `${d.kampanyeId}_${d.uid}`, "id: harus {kampanyeId}_{uid}");
      }
      break;
    case "rahasiaSeminar":
      if (id !== undefined) cek(id === DOKUMEN_KUNCI, `id: harus ${DOKUMEN_KUNCI}`);
      break;
    case "abstrak":
      if (typeof d.pertemuanId === "string" && typeof d.uid === "string" && id !== undefined) {
        cek(id === `${d.pertemuanId}_${d.uid}`, "id: harus {pertemuanId}_{uid}");
      }
      if (typeof d.pertemuanId === "string") cek(uraiIdPertemuan(d.pertemuanId) !== null, "pertemuanId: bentuk tidak sah");
      if (d.status === "diajukan") cek(d.poin === 0, "poin: abstrak diajukan belum berpoin");
      break;
    case "bankSoal": {
      const k = d.kunci;
      const salah = (p: string) => g.push(`kunci: ${p}`);
      if (d.tipe === "pg" && typeof k !== "string") salah("pg harus teks");
      if (d.tipe === "pgk" && !(Array.isArray(k) && k.every((x) => typeof x === "string"))) salah("pgk harus larik teks");
      if (d.tipe === "bs" && !(adalahObjek(k) && Object.values(k).every((x) => typeof x === "boolean"))) salah("bs harus peta true/false");
      if (d.tipe === "isian") {
        const ok = adalahObjek(k) && Array.isArray(k.jawaban) && k.jawaban.every((x) => typeof x === "string") && typeof k.numerik === "boolean";
        if (!ok) salah("isian harus {jawaban[], numerik}");
      }
      if (d.status === "disetujui" && d.ditinjauOleh === null) g.push("ditinjauOleh: soal disetujui harus punya peninjau");
      break;
    }
    case "alumni": {
      if (id !== undefined) cek(RE_ID_AMAN.test(id), "id: bentuk tidak sah");
      cek((d.fotoPath === null) === (d.fotoUrl === null), "fotoPath: fotoPath dan fotoUrl terisi atau kosong bersamaan");
      if (typeof d.fotoPath === "string") {
        const awalan = id !== undefined ? `${KOLEKSI.alumni}/${id}/` : `${KOLEKSI.alumni}/`;
        const berkas = d.fotoPath.startsWith(awalan) ? d.fotoPath.slice(awalan.length) : "";
        const pola = id !== undefined ? RE_BERKAS_FOTO_ALUMNI.test(berkas) : /^[A-Za-z0-9_-]{1,128}\/[A-Za-z0-9_.-]{1,80}$/.test(berkas);
        cek(pola, "fotoPath: harus alumni/{id}/{berkas}");
      }
      break;
    }
    case "kabar": {
      if (id !== undefined) cek(RE_ID_KABAR.test(id), "id: bentuk id kabar tidak sah");
      cek((d.jenis === "formulir") === (d.formulir !== null), "formulir: wajib tepat untuk kabar berjenis formulir");
      if (adalahObjek(d.formulir)) g.push(...galatFormulirKabar(d.formulir as unknown as FormulirKabar));
      if (adalahObjek(d.sasaran)) g.push(...galatSasaranKabar(d.sasaran as unknown as SasaranKabar, "sasaran"));
      const mulai = ms_(d.mulai);
      const sampai = ms_(d.sampai);
      if (mulai !== null && sampai !== null) cek(sampai > mulai, "sampai: Waktu selesai harus setelah waktu mulai.");
      cek((d.status === "draf") === (d.terbitPada === null), "terbitPada: kosong tepat untuk kabar draf");
      cek((d.sumber === "jadwal") === (d.rujukan !== null), "rujukan: terisi tepat untuk kabar dari jadwal");
      if (d.jenis === "info") cek(d.jumlahJawaban === 0, "jumlahJawaban: kabar info tidak punya jawaban");
      break;
    }
    case "jawaban": {
      if (typeof d.kabarId === "string" && typeof d.uid === "string" && id !== undefined) {
        cek(id === `${d.kabarId}_${d.uid}`, "id: harus {kabarId}_{uid}");
      }
      if (adalahObjek(d.isian) && typeof d.uid === "string" && typeof d.kabarId === "string") {
        for (const [qid, x] of Object.entries(d.isian)) {
          if (!adalahObjek(x) || !adalahObjek(x.berkas) || typeof x.berkas.path !== "string") continue;
          const pola = new RegExp(`^jawaban/${POLA.idDokumenAman.slice(1, -1)}/`);
          const akhir = `/${d.uid}/${d.kabarId}_${qid}`;
          // Nama unik `{kabarId}_{qid}_{acak}` (A-138) atau nama tetap lama `{kabarId}_{qid}`.
          const tanpaAcak = x.berkas.path.replace(/_[0-9a-f]{20}$/, "");
          cek(pola.test(x.berkas.path) && tanpaAcak.endsWith(akhir) && x.berkas.path.split("/").length === 4, `isian.${qid}.berkas.path: harus jawaban/{programId}/{uid}/{kabarId}_{qid}_{acak}`);
        }
      }
      break;
    }
    case "sertifikat":
    case "verifikasi": {
      if (id !== undefined) cek(RE_KODE_SERTIFIKAT.test(id), "id: kode sertifikat tidak sah");
      cek((d.status === "dicabut") === (d.dicabutPada !== null), "dicabutPada: terisi tepat untuk sertifikat yang dicabut");
      if (nama === "sertifikat") {
        cek((d.status === "dicabut") === (d.alasanCabut !== null), "alasanCabut: terisi tepat untuk sertifikat yang dicabut");
        if (d.peran !== "peserta") cek(d.kelas === null, "kelas: hanya peserta yang punya kelas");
        // Sertifikat tambahan (A-156): tanpa peran pendaftaran, dengan persetujuan nama tampil; uid boleh null (tidak tersambung).
        if (d.tambahan === true) {
          cek(d.peran === null, "peran: sertifikat tambahan tidak punya peran pendaftaran");
          cek(d.persetujuanTampil !== null && d.persetujuanTampil !== undefined, "persetujuanTampil: wajib untuk sertifikat tambahan");
        } else {
          cek(d.uid !== null, "uid: wajib untuk sertifikat anggota");
          cek(d.peran !== null, "peran: wajib untuk sertifikat anggota");
          cek(d.persetujuanTampil === null || d.persetujuanTampil === undefined, "persetujuanTampil: hanya untuk sertifikat tambahan");
        }
      } else if (d.jenis === "surat") {
        // Surat resmi (A-178): penanda tangan wajib.
        cek(typeof d.penandaTangan === "string", "penandaTangan: wajib untuk surat");
      } else {
        cek(d.lampiran === undefined && d.penandaTangan === undefined, "lampiran, penandaTangan: hanya untuk surat");
      }
      break;
    }
    case "berkasSertifikat": {
      if (id !== undefined) cek(RE_KODE_SERTIFIKAT.test(id), "id: kode sertifikat tidak sah");
      break;
    }
    default:
      break;
  }
}

/**
 * Periksa bentuk satu dokumen terhadap kontrak. Mengembalikan daftar galat (kosong = sah). `id` (id dokumen) opsional;
 * bila diberikan, ikut diperiksa silang. Timestamp boleh berupa angka (ms) atau objek ber-`toMillis`.
 */
export function periksaBentukDokumen(nama: NamaDokumen, data: unknown, id?: string): string[] {
  const galat: string[] = [];
  SPEK_DOKUMEN[nama](data, nama, galat);
  if (galat.length === 0 && adalahObjek(data)) silang(nama, data, id, galat);
  return galat;
}

// --- masukan dan keluaran callable ---

const tPid = tId;
const kolomItemJadwal = {
  mulaiMs: opsi(atauNull(ms)),
  selesaiMs: opsi(atauNull(ms)),
  judul: opsi(teks(0, BATAS.judulPertemuanMaks)),
};
const spekItemJadwal = objek({ id: tId, ...kolomItemJadwal, dasar: opsi(objek(kolomItemJadwal)) });
const isiSlot = { tentor: opsi(larik(tId, 0, 50, true)), fasilitator: opsi(larik(tId, 0, 50, true)) };
const spekMasukanSlot = objek({ slotId: tId, ...isiSlot, dasar: opsi(objek(isiSlot)) });
const spekPeringatanTeks = larik(teks(0, 500), 0, 200);
/** Peringatan bentrok jadwal (`aturJadwal`, `geserJadwal`): tidak pernah memblokir. */
const spekPeringatanBentrok = larik(objek({ jenis: pilihan(ENUM.jenisBentrok), ids: larik(tId, 2, 2), uid: opsi(tId) }), 0, 1000);
const spekButirKesiapan = larik(objek({ kode: teks(1, 60), pesan: teks(1, 300), langkah: teks(0, 60) }), 0, 100);

interface PasanganSpek {
  masukan: Pemeriksa;
  keluaran: Pemeriksa;
}

const aksiLiteral = (a: string): Pemeriksa => pilihan([a]);

/** Bentuk gabungan: `pilih` memilih pemeriksa menurut nilainya (mis. menurut kunci yang ada). */
function menurut(pilih: (v: unknown) => Pemeriksa): Pemeriksa {
  return (v, j, g) => pilih(v)(v, j, g);
}

const tPertemuan = teks(1, 40, RE_ID_PERTEMUAN);

/** Panjang teks base64 terbesar untuk `maksByte` byte (dengan padding). */
export function panjangBase64Maks(maksByte: number): number {
  return Math.ceil(maksByte / 3) * 4;
}

/**
 * Silang masukan `kelolaKabar.simpan`: jenis dan formulir sepadan, `sampaiMs` setelah `mulaiMs`, dan kabar umum
 * (`programId` null) hanya info tanpa sasaran.
 */
function galatSimpanKabar(m: MasukanKabarSimpan, j: string): string[] {
  const g: string[] = [];
  if (m.jenis === "formulir" && m.formulir === null) g.push(`${j}.formulir: Kabar formulir butuh minimal satu pertanyaan.`);
  if (m.jenis === "info" && m.formulir !== null) g.push(`${j}.formulir: Kabar info tidak punya formulir.`);
  if (m.sampaiMs !== null && m.sampaiMs <= m.mulaiMs) g.push(`${j}.sampaiMs: Waktu selesai harus setelah waktu mulai.`);
  if (m.programId === null && (m.jenis !== "info" || m.sasaran.peran.length > 0 || m.sasaran.kelas.length > 0)) {
    g.push(`${j}.programId: Kabar umum hanya berupa info, tanpa formulir dan tanpa sasaran.`);
  }
  return g;
}

/**
 * Silang masukan `penerimaanSimpan` (A-183): pengumuman (tanpa pertanyaan) wajib `labelKonfirmasi` yang tidak kosong setelah
 * dipangkas, formulir tidak memakainya; pertanyaan formulir diperiksa seperti formulir `simpan`.
 */
function galatPenerimaanKabar(m: MasukanKabarPenerimaanSimpan, j: string): string[] {
  if (m.pertanyaan.length === 0) {
    if (m.labelKonfirmasi === null || m.labelKonfirmasi.trim() === "") return [`${j}.labelKonfirmasi: Pengumuman butuh label tombol konfirmasi.`];
    return [];
  }
  if (m.labelKonfirmasi !== null) return [`${j}.labelKonfirmasi: Formulir tidak memakai label tombol konfirmasi.`];
  return periksaFormulirKabar(normalFormulirKabar({ pertanyaan: m.pertanyaan, syaratSertifikat: false }), j);
}

const kolomOrangHasil: Record<string, Pemeriksa> = {
  uid: tId,
  nama: teks(0, BATAS.namaMaks),
  peran: atauNull(pilihan(ENUM.peran)),
  kelas: atauNull(tKelas),
};
/** Isian di keluaran `hasil`: berkas tanpa `path` (admin mengambilnya lewat `ambilBerkasJawaban`). */
const spekIsianKeluaran = menurutKunci({
  teks: objek({ teks: tIsianTeks }),
  pilihan: objek({ pilihan: tIsianPilihan }),
  berkas: objek({
    berkas: objek({ nama: teks(1, BATAS.jawabanBerkasNamaMaks), tipe: pilihan(TIPE_BERKAS_JAWABAN), ukuran: bulat(1, BATAS.jawabanBerkasMaksByte) }),
  }),
});
/** Isian masukan `jawab`: teks (boleh kosong = tidak dijawab) atau pilihan (boleh kosong). Berkas lewat `berkas`. */
const spekIsianMasukan = menurutKunci({
  teks: objek({ teks: teks(0, BATAS.kabarTeksMaks) }),
  pilihan: objek({ pilihan: larik(tPertanyaanKabar, 0, BATAS.kabarOpsiMaks, true) }),
});
const spekKeluaranBerkasJawaban = objek({
  tipe: pilihan(TIPE_BERKAS_JAWABAN),
  base64: teks(1, panjangBase64Maks(BATAS.jawabanBerkasMaksByte)),
  nama: teks(1, BATAS.jawabanBerkasNamaMaks),
});
const tKampanye = teks(1, 60, RE_ID_KAMPANYE);

const spekKeluaranAbsenBimbel = objek({
  status: pilihan(ENUM.statusAbsen),
  poin: nol,
  lintas: bool,
  totalPoin: bulatApa,
  peringkat: bulat(1, Number.MAX_SAFE_INTEGER),
  waktuMs: ms,
  sekarangMs: ms,
});
const spekKeluaranAbsenSeminar = objek({ status: pilihan(ENUM.statusAbsen), waktuMs: ms, sekarangMs: ms });
/** Kunci yang hanya ada di keluaran `absen` bimbel. Satu saja muncul berarti keluaran diperiksa sebagai bentuk bimbel. */
const KUNCI_KHAS_ABSEN_BIMBEL = ["poin", "lintas", "totalPoin", "peringkat"];

function perubahanProgram(v: unknown, j: string, g: string[]) {
  if (!adalahObjek(v)) return void g.push(`${j}: harus objek`);
  const asing = Object.keys(v).find((k) => !(KUNCI_PERUBAHAN_PROGRAM as readonly string[]).includes(k));
  if (asing !== undefined) return void g.push(`${j}.${asing}: kunci tidak dikenal`);
  for (const [k, x] of Object.entries(v)) KOLOM_PROGRAM[k](x, `${j}.${k}`, g);
}

/** Foto profil dari klien: isi diperiksa server (`dekodeFotoBase64`, tanda tangan berkas). */
const spekBerkasFoto = objek({ tipe: pilihan(["image/jpeg", "image/png", "image/webp"]), base64: teks(1, 4 * MiB) });

export const SKEMA_CALLABLE: Record<string, PasanganSpek> = {
  daftarProgram: {
    masukan: objek({
      programId: tPid,
      peran: opsi(pilihan(ENUM.peran)),
      data: kustom(adalahObjek, "harus objek"),
      isian: opsi(
        peta(
          RE_ID_PERTANYAAN,
          menurutKunci({
            teks: objek({ teks: teks(0, BATAS.pendaftaranTeksMaks) }),
            pilihan: objek({ pilihan: larik(tPertanyaanKabar, 0, BATAS.pendaftaranOpsiMaks, true) }),
          }),
          BATAS.pendaftaranPertanyaanMaks,
        ),
      ),
      // Panjang base64 dibatasi total saja: ukuran per berkas diperiksa pengendali supaya pesannya bisa dibaca orang.
      berkas: opsi(
        peta(
          RE_ID_PERTANYAAN,
          objek({
            tipe: pilihan(TIPE_BERKAS_JAWABAN),
            base64: teks(1, panjangBase64Maks(BATAS.pendaftaranBerkasTotalByte)),
            nama: teks(1, BATAS.jawabanBerkasNamaMaks),
          }),
          BATAS.pendaftaranBerkasMaks,
        ),
      ),
      hapusBerkas: opsi(larik(tPertanyaanKabar, 0, BATAS.pendaftaranBerkasMaks, true)),
    }),
    keluaran: objek({ status: pilihan(ENUM.statusPendaftar) }),
  },
  batalDaftarProgram: { masukan: objek({ programId: tPid }), keluaran: objek({ dibatalkan: benar }) },
  hapusPendaftarProgram: { masukan: objek({ programId: tPid }), keluaran: objek({ dihapus: nol }) },
  hapusAkunSaya: { masukan: objek({}), keluaran: objek({ dihapus: benar }) },
  keluarProgram: { masukan: objek({ programId: tPid }), keluaran: objek({ keluar: benar }) },
  hapusProgram: {
    masukan: objek({
      programId: tPid,
      konfirmasi: teks(1, BATAS.judulProgramMaks),
      hapusUjianIds: opsi(larik(tId, 0, 100, true)),
    }),
    keluaran: objek({ dihapus: benar, dilepas: larik(tId, 0, 1000), anggota: larik(tId, 0, 5000) }),
  },
  "kelolaProgram.simpan": {
    masukan: objek({
      aksi: aksiLiteral("simpan"),
      programId: opsi(tPid),
      jenis: opsi(pilihan(ENUM.jenisProgram)),
      perubahan: perubahanProgram,
      diperbaruiMs: opsi(ms),
      konfirmasi: opsi(teks(0, BATAS.judulProgramMaks)),
    }),
    keluaran: objek({ programId: tPid, peringatan: spekPeringatanTeks, perluHitungUlang: opsi(bool) }),
  },
  "kelolaProgram.salin": {
    masukan: objek({
      aksi: aksiLiteral("salin"),
      sumberId: tPid,
      judul: teks(BATAS.judulProgramMin, BATAS.judulProgramMaks),
      mulaiFase1Baru: tanggal,
      salinJadwal: opsi(bool),
      uji: opsi(bool),
    }),
    keluaran: objek({ programId: tPid }),
  },
  "kelolaProgram.pratinjauHapus": {
    masukan: objek({ aksi: aksiLiteral("pratinjauHapus"), programId: tPid }),
    keluaran: objek({
      hitungan: objek({ pendaftar: nol, keanggotaan: nol, foto: nol, materi: nol, absen: nol }),
      tryout: larik(objek({ ujianId: tId, judul: teks(0, 200), jumlahSoal: nol }), 0, 1000),
      jumlahBankSoal: nol,
      sertifikat: objek({ jumlah: nol, ikutDihapus: bool }),
    }),
  },
  "kelolaProgram.buatPertemuan": {
    masukan: objek({ aksi: aksiLiteral("buatPertemuan"), programId: tPid }),
    keluaran: objek({ dibuat: nol, ada: nol, dihapus: nol, peringatan: spekPeringatanTeks }),
  },
  "kelolaProgram.aturJadwal": {
    masukan: objek({
      aksi: aksiLiteral("aturJadwal"),
      programId: tPid,
      pertemuan: larik(spekItemJadwal, 1, BATAS.aturJadwalMaks, "id"),
    }),
    keluaran: objek({ diterapkan: nol, peringatan: spekPeringatanBentrok }),
  },
  "kelolaProgram.kesiapan": {
    masukan: objek({ aksi: aksiLiteral("kesiapan"), programId: tPid }),
    keluaran: objek({ tahap: pilihan(ENUM.tahapKesiapan), blokir: spekButirKesiapan, peringatan: spekButirKesiapan }),
  },
  "kelolaProgram.isiDataUji": {
    masukan: objek({ aksi: aksiLiteral("isiDataUji"), programId: tPid, jumlah: opsi(bulat(1, BATAS.isiDataUjiMaks)) }),
    keluaran: objek({ dibuat: nol }),
  },
  "kelolaProgram.turunkanRekaman": {
    masukan: objek({ aksi: aksiLiteral("turunkanRekaman"), programId: tPid, pertemuanId: opsi(teks(1, 40, RE_ID_PERTEMUAN)) }),
    keluaran: objek({ diturunkan: nol }),
  },
  "kelolaPendaftar.putuskan": {
    masukan: objek({
      aksi: aksiLiteral("putuskan"),
      programId: tPid,
      keputusan: larik(
        objek({
          uid: tId,
          status: pilihan(ENUM.statusPendaftar),
          kelas: opsi(atauNull(tKelas)),
          dasar: opsi(objek({ status: pilihan(ENUM.statusPendaftar) })),
        }),
        1,
        BATAS.putuskanMaks,
        "uid",
      ),
    }),
    keluaran: objek({
      hasil: larik(
        objek({ uid: tId, ok: bool, galat: opsi(teks(0, 500)), peringatan: opsi(teks(0, 500)) }),
        0,
        BATAS.putuskanMaks,
      ),
    }),
  },
  "kelolaPendaftar.bagiKelas": {
    masukan: objek({ aksi: aksiLiteral("bagiKelas"), programId: tPid }),
    keluaran: objek({ dibagi: nol }),
  },
  "kelolaPendaftar.hapus": {
    masukan: objek({ aksi: aksiLiteral("hapus"), programId: tPid, uid: tId }),
    keluaran: objek({ dihapus: benar }),
  },
  "kelolaPendaftar.aturSlot": {
    masukan: objek({
      aksi: aksiLiteral("aturSlot"),
      programId: tPid,
      slot: larik(spekMasukanSlot, BATAS.aturSlotMin, BATAS.aturSlotMaks, "slotId"),
    }),
    keluaran: objek({ diperbarui: nol, peringatan: spekPeringatanTeks }),
  },
  "kelolaPresensi.buka": {
    masukan: objek({
      aksi: aksiLiteral("buka"),
      programId: tPid,
      pertemuanId: teks(1, 40, RE_ID_PERTEMUAN),
      rotasi: opsi(bool),
    }),
    keluaran: objek({ absenDibuka: bool, absenSampaiMs: ms, bukaKe: nol }),
  },
  "kelolaPresensi.tutup": {
    masukan: objek({ aksi: aksiLiteral("tutup"), programId: tPid, pertemuanId: teks(1, 40, RE_ID_PERTEMUAN) }),
    keluaran: objek({ ditutup: benar }),
  },
  "kelolaPresensi.bonus": {
    masukan: objek({
      aksi: aksiLiteral("bonus"),
      programId: tPid,
      pertemuanId: teks(1, 40, RE_ID_PERTEMUAN),
      daftar: larik(
        objek({ uid: tId, bonus: bulat(0, POIN_RENTANG.bonusMaks[1]) }),
        1,
        BATAS.bonusDaftarMaks,
        "uid",
      ),
    }),
    keluaran: objek({ diperbarui: nol }),
  },
  "kelolaPresensi.manual": {
    masukan: objek({ aksi: aksiLiteral("manual"), programId: tPid, pertemuanId: teks(1, 40, RE_ID_PERTEMUAN), uid: tId }),
    keluaran: objek({ status: pilihan(ENUM.statusAbsen), poin: nol }),
  },
  "kelolaPresensi.hapusHadir": {
    masukan: objek({ aksi: aksiLiteral("hapusHadir"), programId: tPid, pertemuanId: teks(1, 40, RE_ID_PERTEMUAN), uid: tId }),
    keluaran: objek({ dihapus: bool }),
  },
  "kelolaPresensi.cariPeserta": {
    masukan: objek({
      aksi: aksiLiteral("cariPeserta"),
      programId: tPid,
      kueri: teks(BATAS.cariPesertaKueriMin, BATAS.namaMaks),
    }),
    keluaran: objek({
      hasil: larik(objek({ uid: tId, nama: teks(0, BATAS.namaMaks), kelas: tKelas }), 0, BATAS.cariPesertaHasilMaks),
    }),
  },
  "kelolaPresensi.koreksi": {
    masukan: objek({
      aksi: aksiLiteral("koreksi"),
      programId: tPid,
      uid: tId,
      delta: kustom(
        (v) => Number.isInteger(v) && v !== 0 && Math.abs(v as number) <= BATAS.koreksiDeltaMaks,
        `harus bilangan bulat tak nol, maksimal ${BATAS.koreksiDeltaMaks}`,
      ),
      alasan: teks(BATAS.koreksiAlasanMin, BATAS.koreksiAlasanMaks),
      idKoreksi: tId,
    }),
    keluaran: objek({ poin: bulatApa, sudah: opsi(benar) }),
  },
  "kelolaPresensi.resetCoba": {
    masukan: objek({
      aksi: aksiLiteral("resetCoba"),
      programId: tPid,
      pertemuanId: teks(1, 40, RE_ID_PERTEMUAN),
      uid: opsi(tId),
    }),
    keluaran: objek({ direset: nol }),
  },
  "kelolaPresensi.bukaSeminar": {
    masukan: objek({ aksi: aksiLiteral("bukaSeminar"), programId: tPid, rotasi: opsi(bool) }),
    keluaran: objek({ absenDibuka: benar, absenSampaiMs: ms, bukaKe: bulat(1, Number.MAX_SAFE_INTEGER) }),
  },
  "kelolaPresensi.tutupSeminar": {
    masukan: objek({ aksi: aksiLiteral("tutupSeminar"), programId: tPid }),
    keluaran: objek({ ditutup: benar }),
  },
  "kelolaPresensi.hadirSeminar": {
    masukan: objek({ aksi: aksiLiteral("hadirSeminar"), programId: tPid, uid: tId }),
    keluaran: objek({ status: pilihan(ENUM.statusAbsen) }),
  },
  "kelolaPresensi.hapusHadirSeminar": {
    masukan: objek({ aksi: aksiLiteral("hapusHadirSeminar"), programId: tPid, uid: tId }),
    keluaran: objek({ dihapus: bool }),
  },
  "kelolaPresensi.kampanyeSimpan": {
    masukan: objek({
      aksi: aksiLiteral("kampanyeSimpan"),
      programId: tPid,
      idKampanye: tKampanye,
      judul: teks(BATAS.kampanyeJudulMin, BATAS.kampanyeJudulMaks),
      keterangan: teks(0, BATAS.kampanyeKeteranganMaks),
      sumber: opsi(atauNull(objek({ ujianId: tId, judulUjian: teks(0, BATAS.judulProgramMaks) }))),
    }),
    keluaran: objek({ dibuat: bool }),
  },
  "kelolaPresensi.hadiahAtur": {
    masukan: objek({
      aksi: aksiLiteral("hadiahAtur"),
      programId: tPid,
      idKampanye: tKampanye,
      daftar: larik(
        objek({ uid: tId, poin: bulat(0, BATAS.hadiahPoinMaks), catatan: teks(0, BATAS.hadiahCatatanMaks) }),
        1,
        BATAS.hadiahDaftarMaks,
        "uid",
      ),
    }),
    keluaran: objek({
      diperbarui: nol,
      dilewati: larik(objek({ uid: tId, alasan: teks(1, 200) }), 0, BATAS.hadiahDaftarMaks),
    }),
  },
  "kelolaPresensi.kampanyeBatal": {
    masukan: objek({ aksi: aksiLiteral("kampanyeBatal"), programId: tPid, idKampanye: tKampanye }),
    keluaran: objek({ ditarik: nol, selesai: bool }),
  },
  "kelolaPresensi.geserJadwal": {
    masukan: objek({
      aksi: aksiLiteral("geserJadwal"),
      programId: tPid,
      pertemuanId: tPertemuan,
      mulaiMs: ms,
      selesaiMs: ms,
      alasan: teks(BATAS.geserAlasanMin, BATAS.geserAlasanMaks),
    }),
    keluaran: objek({
      mulaiMs: ms,
      selesaiMs: ms,
      peringatan: spekPeringatanBentrok,
      sudahAdaAbsen: bool,
    }),
  },
  hitungUlangSkor: {
    masukan: objek({ programId: tPid, setelahUid: opsi(tId) }),
    keluaran: objek({ diperiksa: nol, diperbaiki: nol, lanjut: atauNull(tId) }),
  },
  // Tanpa `pertemuanId`: jalur seminar (kontrak absen seminar). `null` ditolak: kirim kuncinya atau jangan sama sekali.
  kodeAbsen: {
    masukan: objek({ programId: tPid, pertemuanId: opsi(tPertemuan) }),
    keluaran: objek({
      sekarangMs: ms,
      periodeDetik: bulat(POIN_RENTANG.kodeDetik[0], POIN_RENTANG.kodeDetik[1]),
      bukaKe: bulat(1, Number.MAX_SAFE_INTEGER),
      absenSampaiMs: ms,
      daftar: larik(
        objek({ mulaiMs: ms, berlakuSampaiMs: ms, token: teks(16, 16, RE_TOKEN), kode: teks(6, 6, RE_KODE) }),
        BATAS.kodeBerlakuDepan + 1,
        BATAS.kodeBerlakuDepan + 1,
      ),
    }),
  },
  // Tanpa `pertemuanId`: absen seminar. Keluaran gabungan: bimbel (poin, lintas, total, peringkat) atau seminar (tanpa itu).
  absen: {
    masukan: (v, j, g) => {
      objek({
        programId: tPid,
        pertemuanId: opsi(tPertemuan),
        token: opsi(apa),
        kode: opsi(apa),
      })(v, j, g);
      if (adalahObjek(v) && !bentukMasukanKodeValid(v)) g.push(`${j}: harus tepat satu token (16 karakter) atau kode (6 digit)`);
    },
    keluaran: menurut((v) =>
      adalahObjek(v) && KUNCI_KHAS_ABSEN_BIMBEL.some((k) => Object.hasOwn(v, k)) ? spekKeluaranAbsenBimbel : spekKeluaranAbsenSeminar,
    ),
  },
  "kelolaAbstrak.kirim": {
    masukan: objek({
      aksi: aksiLiteral("kirim"),
      programId: tPid,
      pertemuanId: teks(1, 40, RE_ID_PERTEMUAN),
      teks: kustom(abstrakValid, `harus ${BATAS.abstrakMin}..${BATAS.abstrakMaks} karakter`),
      tautan: opsi(kustom(tautanAbstrakValid, "tautan tidak sah")),
    }),
    keluaran: objek({ status: pilihan(ENUM.statusAbstrak) }),
  },
  "kelolaAbstrak.tinjau": {
    masukan: objek({
      aksi: aksiLiteral("tinjau"),
      programId: tPid,
      pertemuanId: teks(1, 40, RE_ID_PERTEMUAN),
      uid: tId,
      status: pilihan(["diterima", "ditolak"]),
      catatan: opsi(teks(0, BATAS.catatanAbstrakMaks)),
    }),
    keluaran: objek({ poin: nol }),
  },
  "kelolaBankSoal.salinKeTryout": {
    masukan: objek({
      aksi: aksiLiteral("salinKeTryout"),
      ujianId: tId,
      subtesId: tMapel,
      soalIds: larik(tId, 1, BATAS.salinKeTryoutMaks, true),
    }),
    keluaran: objek({ disalin: nol, dilewati: larik(objek({ id: tId, alasan: teks(0, 300) }), 0, BATAS.salinKeTryoutMaks) }),
  },
  ambilFoto: {
    masukan: objek({ programId: tPid, uid: opsi(tId) }),
    keluaran: objek({ tipe: pilihan(["image/jpeg", "image/png", "image/webp"]), base64: teks(1, 4 * MiB) }),
  },
  "ambilFoto.jawaban": {
    masukan: objek({ aksi: aksiLiteral("jawaban"), programId: tPid, uid: opsi(tId), qid: tPertanyaanKabar }),
    keluaran: spekKeluaranBerkasJawaban,
  },
  // Foto profil akun (A-141): pemilik saja, tanpa uid dan tanpa programId.
  "ambilFoto.akun": {
    masukan: objek({ aksi: aksiLiteral("akun") }),
    keluaran: laluSilang(
      objek({ ada: bool, tipe: opsi(pilihan(["image/jpeg", "image/png", "image/webp"])), base64: opsi(teks(1, 4 * MiB)) }),
      (v, j) => {
        const o = v as { ada: boolean; tipe?: unknown; base64?: unknown };
        if (o.ada) return o.tipe === undefined || o.base64 === undefined ? [`${j}: foto ada butuh tipe dan base64`] : [];
        return o.tipe !== undefined || o.base64 !== undefined ? [`${j}: foto tidak ada tanpa isi`] : [];
      },
    ),
  },
  // Foto Profil terbaru untuk admin (A-181): beberapa uid sekaligus.
  "ambilFoto.akunAdmin": {
    masukan: objek({ aksi: aksiLiteral("akunAdmin"), uids: larik(tId, 1, BATAS.fotoAkunAdminUidMaks, true) }),
    keluaran: objek({
      foto: larik(
        laluSilang(
          objek({
            uid: tId,
            status: pilihan(["ada", "kosong", "tunda"]),
            tipe: opsi(pilihan(["image/jpeg", "image/png", "image/webp"])),
            base64: opsi(teks(1, 4 * MiB)),
          }),
          (v, j) => {
            const o = v as { status: string; tipe?: unknown; base64?: unknown };
            const berisi = o.tipe !== undefined && o.base64 !== undefined;
            const kosong = o.tipe === undefined && o.base64 === undefined;
            return (o.status === "ada" ? berisi : kosong) ? [] : [`${j}: isi foto tidak cocok dengan status`];
          },
        ),
        0,
        BATAS.fotoAkunAdminUidMaks,
      ),
    }),
  },
  "ambilFoto.akunSimpan": {
    masukan: objek({ aksi: aksiLiteral("akunSimpan"), foto: spekBerkasFoto }),
    keluaran: objek({ disinkron: nol }),
  },
  // Laporan unggah foto yang gagal (A-187): hanya angka dan kode pendek, tidak ada teks bebas.
  "ambilFoto.laporGagal": {
    masukan: objek({
      aksi: aksiLiteral("laporGagal"),
      tahap: pilihan(ENUM.tahapFoto),
      kode: teks(1, 40, /^[a-z][a-z0-9-]*$/),
      ukuran: bulat(0, BATAS.laporFotoUkuranMaksByte),
      percobaan: bulat(1, BATAS.laporFotoPercobaanMaks),
      lamaMs: bulat(0, BATAS.laporFotoLamaMaksMs),
      tundaMs: bulat(0, BATAS.laporFotoTundaMaksMs),
    }),
    keluaran: objek({ dicatat: benar }),
  },
  waktuServer: { masukan: objek({}), keluaran: objek({ sekarangMs: ms }) },
  // --- kelolaKabar (A-130) ---
  "kelolaKabar.simpan": {
    masukan: laluSilang(
      objek({
        aksi: aksiLiteral("simpan"),
        programId: atauNull(tPid),
        id: tKabar,
        judul: teks(BATAS.kabarJudulMin, BATAS.kabarJudulMaks),
        isi: teks(0, BATAS.kabarIsiMaks),
        jenis: pilihan(ENUM.jenisKabar),
        popup: bool,
        mulaiMs: ms,
        sampaiMs: atauNull(ms),
        sasaran: spekSasaranKabarSilang,
        formulir: atauNull(spekMasukanFormulirKabar),
      }),
      (v, j) => galatSimpanKabar(v as MasukanKabarSimpan, j),
    ),
    keluaran: objek({ dibuat: bool }),
  },
  "kelolaKabar.terbit": {
    masukan: objek({ aksi: aksiLiteral("terbit"), programId: atauNull(tPid), id: tKabar }),
    keluaran: objek({ status: pilihan(ENUM.statusKabar) }),
  },
  "kelolaKabar.tarik": {
    masukan: objek({ aksi: aksiLiteral("tarik"), programId: atauNull(tPid), id: tKabar }),
    keluaran: objek({ status: pilihan(ENUM.statusKabar) }),
  },
  "kelolaKabar.hapus": {
    masukan: objek({ aksi: aksiLiteral("hapus"), programId: atauNull(tPid), id: tKabar }),
    keluaran: objek({ dihapus: bool }),
  },
  "kelolaKabar.hasil": {
    masukan: objek({ aksi: aksiLiteral("hasil"), programId: tPid, id: tKabar }),
    keluaran: objek({
      jumlahJawaban: nol,
      terpotong: bool,
      jawaban: larik(
        objek({ ...kolomOrangHasil, isian: peta(RE_ID_PERTANYAAN, spekIsianKeluaran, BATAS.kabarPertanyaanMaks), dikirimMs: ms, diperbaruiMs: ms }),
        0,
        BATAS.limitJawabanKabar,
        "uid",
      ),
      belum: larik(objek(kolomOrangHasil), 0, 3 * BATAS.kuotaMaks, "uid"),
    }),
  },
  "kelolaKabar.ambilBerkasJawaban": {
    masukan: objek({ aksi: aksiLiteral("ambilBerkasJawaban"), programId: tPid, id: tKabar, uid: tId, qid: tPertanyaanKabar }),
    keluaran: spekKeluaranBerkasJawaban,
  },
  "kelolaKabar.penerimaanSimpan": {
    masukan: laluSilang(
      objek({
        aksi: aksiLiteral("penerimaanSimpan"),
        programId: tPid,
        peran: pilihan(ENUM.peran),
        judul: teks(BATAS.kabarJudulMin, BATAS.kabarJudulMaks),
        isi: teks(0, BATAS.kabarIsiMaks),
        pertanyaan: larik(spekMasukanPertanyaanKabar, 0, BATAS.kabarPertanyaanMaks, "id"),
        labelKonfirmasi: atauNull(teks(1, BATAS.kabarLabelKonfirmasiMaks)),
      }),
      (v, j) => galatPenerimaanKabar(v as MasukanKabarPenerimaanSimpan, j),
    ),
    keluaran: objek({ id: tKabar, dibuat: bool }),
  },
  "kelolaKabar.jawab": {
    masukan: objek({
      aksi: aksiLiteral("jawab"),
      programId: tPid,
      id: tKabar,
      isian: peta(RE_ID_PERTANYAAN, spekIsianMasukan, BATAS.kabarPertanyaanMaks),
      berkas: opsi(
        peta(
          RE_ID_PERTANYAAN,
          objek({
            tipe: pilihan(TIPE_BERKAS_JAWABAN),
            base64: teks(1, panjangBase64Maks(BATAS.jawabanBerkasMaksByte)),
            nama: teks(1, BATAS.jawabanBerkasNamaMaks),
          }),
          BATAS.kabarBerkasMaks,
        ),
      ),
    }),
    keluaran: objek({ dikirim: bool, diperbaruiMs: ms }),
  },
  "kelolaKabar.ambilBerkas": {
    masukan: objek({ aksi: aksiLiteral("ambilBerkas"), programId: tPid, id: tKabar, qid: tPertanyaanKabar }),
    keluaran: spekKeluaranBerkasJawaban,
  },
  // --- kelolaKabar: sertifikat (A-151, A-152) ---
  "kelolaKabar.sertifikatCalon": {
    masukan: objek({ aksi: aksiLiteral("sertifikatCalon"), programId: tPid }),
    keluaran: objek({
      jenis: pilihan(ENUM.jenisProgram),
      terpotong: bool,
      calon: larik(
        objek({
          uid: tId,
          nama: teks(0, BATAS.namaMaks),
          peran: pilihan(ENUM.peran),
          kelas: atauNull(tKelas),
          hadir: atauNull(nol),
          layak: bool,
          sertifikatKode: atauNull(tKodeSertifikat),
        }),
        0,
        3 * BATAS.kuotaMaks,
        "uid",
      ),
    }),
  },
  "kelolaKabar.sertifikatSiapkan": {
    masukan: laluSilang(
      objek({
        aksi: aksiLiteral("sertifikatSiapkan"),
        programId: tPid,
        terbit: tanggal,
        daftar: larik(objek({ uid: tId, ...kolomIsiSertifikat }), 1, BATAS.sertifikatSiapkanMaks, "uid"),
      }),
      (v, j) => {
        const nomor = ((v as MasukanSertifikatSiapkan).daftar ?? []).map((x) => x.nomor);
        return new Set(nomor).size === nomor.length ? [] : [`${j}.daftar: Nomor sertifikat dalam daftar tidak boleh sama.`];
      },
    ),
    keluaran: objek({
      dibuat: nol,
      sertifikat: larik(objek({ uid: tId, kode: tKodeSertifikat, nomor: kolomIsiSertifikat.nomor as Pemeriksa }), 0, BATAS.sertifikatSiapkanMaks, "uid"),
      dilewati: larik(objek({ uid: tId, alasan: pilihan(ENUM.alasanLewatSertifikat) }), 0, BATAS.sertifikatSiapkanMaks, "uid"),
    }),
  },
  "kelolaKabar.sertifikatUbah": {
    masukan: objek({ aksi: aksiLiteral("sertifikatUbah"), kode: tKodeSertifikat, ...kolomIsiSertifikat, terbit: tanggal }),
    keluaran: objek({ diubah: bool }),
  },
  "kelolaKabar.sertifikatTautan": {
    masukan: objek({
      aksi: aksiLiteral("sertifikatTautan"),
      daftar: larik(
        objek({ kode: tKodeSertifikat, url: atauNull(kustom((v) => tautanHttps(v, BATAS.tautanMaks), "harus tautan https")) }),
        1,
        BATAS.sertifikatTautanMaks,
        "kode",
      ),
    }),
    keluaran: objek({
      disimpan: nol,
      dilewati: larik(objek({ kode: tKodeSertifikat, alasan: pilihan(ENUM.alasanLewatSertifikat) }), 0, BATAS.sertifikatTautanMaks, "kode"),
    }),
  },
  "kelolaKabar.sertifikatCabut": {
    masukan: objek({ aksi: aksiLiteral("sertifikatCabut"), kode: tKodeSertifikat, alasan: teks(BATAS.sertifikatAlasanMin, BATAS.sertifikatAlasanMaks) }),
    keluaran: objek({ status: pilihan(ENUM.statusSertifikat) }),
  },
  "kelolaKabar.sertifikatDaftar": {
    masukan: objek({ aksi: aksiLiteral("sertifikatDaftar"), programId: tPid }),
    keluaran: objek({
      terpotong: bool,
      sertifikat: larik(
        objek({
          kode: tKodeSertifikat,
          uid: atauNull(tId),
          ...kolomIsiSertifikat,
          peran: atauNull(pilihan(ENUM.peran)),
          kelas: atauNull(tKelas),
          periode: teks(0, BATAS.sertifikatPeriodeMaks),
          terbit: tanggal,
          status: pilihan(ENUM.statusSertifikat),
          alasanCabut: atauNull(teks(BATAS.sertifikatAlasanMin, BATAS.sertifikatAlasanMaks)),
          dicabutMs: atauNull(ms),
          url: atauNull(kustom((v) => tautanHttps(v, BATAS.tautanMaks), "harus tautan https")),
          syaratTerpenuhi: bool,
          tambahan: bool,
          dibuatMs: ms,
        }),
        0,
        BATAS.limitSertifikatProgram,
        "kode",
      ),
    }),
  },
  "kelolaKabar.sertifikatBuka": {
    masukan: objek({ aksi: aksiLiteral("sertifikatBuka"), kode: tKodeSertifikat }),
    keluaran: objek({ url: kustom((v) => tautanHttps(v, BATAS.tautanMaks), "harus tautan https") }),
  },
  // Sertifikat tambahan (A-157): untuk orang yang tidak terdaftar di program.
  "kelolaKabar.sertifikatTambahan": {
    masukan: objek({
      aksi: aksiLiteral("sertifikatTambahan"),
      programId: tPid,
      terbit: tanggal,
      ...kolomIsiSertifikat,
      uid: atauNull(tId),
      setujuTampil: kustom((v) => v === true, GALAT_SETUJU_TAMPIL),
    }),
    keluaran: objek({ kode: tKodeSertifikat, nomor: kolomIsiSertifikat.nomor as Pemeriksa }),
  },
  "kelolaKabar.sertifikatSambung": {
    masukan: objek({ aksi: aksiLiteral("sertifikatSambung"), kode: tKodeSertifikat, uid: atauNull(tId) }),
    keluaran: objek({ diubah: bool }),
  },
  "kelolaKabar.sertifikatHapus": {
    masukan: objek({ aksi: aksiLiteral("sertifikatHapus"), kode: tKodeSertifikat }),
    keluaran: objek({ dihapus: bool }),
  },
};

function kunciCallable(callable: string, aksi?: string): string {
  return aksi === undefined ? callable : `${callable}.${aksi}`;
}

function periksaSpekCallable(arah: "masukan" | "keluaran", callable: string, data: unknown, aksi?: string): string[] {
  const daftarAksi = (AKSI as Record<string, readonly string[]>)[callable];
  let a = aksi;
  if (a === undefined && daftarAksi && arah === "masukan" && adalahObjek(data) && data.aksi !== undefined) a = typeof data.aksi === "string" ? data.aksi : "";
  // Callable dengan aksi opsional (A-141): tanpa aksi memakai skema bentuk lamanya.
  const tanpaAksi = a === undefined && (AKSI_OPSIONAL as readonly string[]).includes(callable);
  if (daftarAksi && !tanpaAksi && (a === undefined || !daftarAksi.includes(a))) return [`${callable}: aksi tidak dikenal`];
  const spek = SKEMA_CALLABLE[kunciCallable(callable, daftarAksi && !tanpaAksi ? a : undefined)];
  if (!spek) return [`${callable}: callable tidak dikenal`];
  const galat: string[] = [];
  spek[arah](data, arah, galat);
  return galat;
}

/** Periksa masukan callable. Untuk callable berparameter `aksi`, aksi dibaca dari `data.aksi`. */
export function periksaMasukan(callable: string, data: unknown): string[] {
  return periksaSpekCallable("masukan", callable, data);
}

/** Periksa keluaran callable (`aksi` wajib untuk callable berparameter `aksi`). */
export function periksaKeluaran(callable: string, data: unknown, aksi?: string): string[] {
  return periksaSpekCallable("keluaran", callable, data, aksi);
}

// ---------------------------------------------------------------------------------------------
// 8. Registri: kaskade data pribadi, matriks akses, inventaris, query klien, indeks
// ---------------------------------------------------------------------------------------------

export type CaraJangkau =
  | "dokumenUid" // dokumen berid uid di jalur tetap
  | "kueriUid" // query `where kolom == uid` (collection-group untuk lintas program)
  | "larikSlot" // hapus uid dari larik `slot`
  | "kolomPelaku" // kolom berisi uid pelaku, diisi null
  | "bankSoal" // `bank_soal where penulisUid == uid`
  | "prefixStorage" // hapus berkas berawalan jalur
  | "sertifikat"; // `sertifikat where uid == uid` (satu program: yang `programId`-nya cocok) beserta `verifikasi` dan `berkasSertifikat`

export type Tindakan = "hapus" | "isiNull" | "keluarkan" | "hapusDrafAnonimkan";

export interface EntriDataPerUid {
  nama: string;
  jangkau: CaraJangkau;
  jalur: string;
  /** Kolom yang dicocokkan (untuk `kueriUid`, `kolomPelaku`, `bankSoal`). */
  kolom?: string;
  tindakan: Tindakan;
}

/**
 * Registri tunggal data pribadi per uid (bagian 8.10). Dipakai semua jalur penghapusan. Profil `pengguna/{uid}` sengaja
 * TIDAK di sini (A-148): datanya diisi dan diubah di Profil, tetap sampai akun dihapus, dan `hapusAkunSaya` menghapus
 * dokumennya utuh.
 */
export const KOLEKSI_DATA_PER_UID: readonly EntriDataPerUid[] = [
  { nama: "pendaftar", jangkau: "dokumenUid", jalur: "program/{pid}/pendaftar/{uid}", tindakan: "hapus" },
  { nama: "catatanInternal", jangkau: "dokumenUid", jalur: "program/{pid}/catatanInternal/{uid}", tindakan: "hapus" },
  { nama: "keanggotaan", jangkau: "dokumenUid", jalur: "keanggotaan/{uid}", tindakan: "hapus" },
  { nama: "skor", jangkau: "dokumenUid", jalur: "program/{pid}/skor/{uid}", tindakan: "hapus" },
  { nama: "absen", jangkau: "kueriUid", jalur: "program/{pid}/absen", kolom: "uid", tindakan: "hapus" },
  { nama: "abstrak", jangkau: "kueriUid", jalur: "program/{pid}/abstrak", kolom: "uid", tindakan: "hapus" },
  { nama: "koreksi", jangkau: "kueriUid", jalur: "program/{pid}/koreksi", kolom: "uid", tindakan: "hapus" },
  { nama: "hadiah", jangkau: "kueriUid", jalur: "program/{pid}/hadiah", kolom: "uid", tindakan: "hapus" },
  // Jawaban formulir kabar dan berkasnya (A-130). Berkas di Storage hanya ditulis dan dibaca server.
  { nama: "jawaban", jangkau: "kueriUid", jalur: "program/{pid}/jawaban", kolom: "uid", tindakan: "hapus" },
  { nama: "jawabanBerkas", jangkau: "prefixStorage", jalur: "jawaban/{pid}/{uid}/", tindakan: "hapus" },
  { nama: "coba", jangkau: "dokumenUid", jalur: "program/{pid}/pertemuan/{pertemuanId}/coba/{uid}", tindakan: "hapus" },
  { nama: "slot", jangkau: "larikSlot", jalur: "program/{pid}/slot", kolom: "tentorUid|fasilitatorUid", tindakan: "keluarkan" },
  { nama: "materi.penulisUid", jangkau: "kolomPelaku", jalur: "program/{pid}/materi", kolom: "penulisUid", tindakan: "isiNull" },
  { nama: "pertemuan.diperbaruiOleh", jangkau: "kolomPelaku", jalur: "program/{pid}/pertemuan", kolom: "diperbaruiOleh", tindakan: "isiNull" },
  { nama: "meet.diperbaruiOleh", jangkau: "kolomPelaku", jalur: "program/{pid}/meet", kolom: "diperbaruiOleh", tindakan: "isiNull" },
  { nama: "koreksi.olehUid", jangkau: "kolomPelaku", jalur: "program/{pid}/koreksi", kolom: "olehUid", tindakan: "isiNull" },
  { nama: "hadiah.olehUid", jangkau: "kolomPelaku", jalur: "program/{pid}/hadiah", kolom: "olehUid", tindakan: "isiNull" },
  { nama: "kampanye.dibuatOlehUid", jangkau: "kolomPelaku", jalur: "program/{pid}/kampanye", kolom: "dibuatOlehUid", tindakan: "isiNull" },
  {
    nama: "kampanye.diperbaruiOlehUid",
    jangkau: "kolomPelaku",
    jalur: "program/{pid}/kampanye",
    kolom: "diperbaruiOlehUid",
    tindakan: "isiNull",
  },
  // Gambar soal bank milik akun (bukan program): hanya dijalankan saat hapus akun (`programId` null), tidak oleh `keluarProgram`.
  // Berkas yang masih dirujuk butir yang tetap ada (milik siapa pun, A-173) dipertahankan; urutannya SEBELUM `bank_soal`
  // supaya rujukan dibaca sebelum butirnya dianonimkan.
  { nama: "bank", jangkau: "prefixStorage", jalur: "bank/{uid}/", tindakan: "hapus" },
  { nama: "bank_soal", jangkau: "bankSoal", jalur: "bank_soal", kolom: "penulisUid", tindakan: "hapusDrafAnonimkan" },
  // Seluruh berkas pendaftar di program itu: foto formal dan berkas jawaban pendaftaran (A-128). Garis miring penutup: u1 bukan u10.
  { nama: "foto", jangkau: "prefixStorage", jalur: "foto/{pid}/{uid}/", tindakan: "hapus" },
  // Foto formal AKUN (A-141, A-144): milik akun, tanpa `{pid}`, jadi hanya hapus akun yang menghapusnya (bukan keluar program,
  // batal, atau retensi program). Salinannya per pendaftaran tetap di `foto/{pid}/{uid}/formal` (entri `foto`).
  { nama: "fotoAkun", jangkau: "prefixStorage", jalur: "fotoAkun/{uid}/", tindakan: "hapus" },
  // Status baca kabar milik AKUN (tanpa `programId`): `keluarProgram` tidak menyentuhnya; hanya hapus akun yang menghapusnya.
  { nama: "bacaanKabar", jangkau: "dokumenUid", jalur: "bacaanKabar/{uid}", tindakan: "hapus" },
  // Penunjuk seminar Konsultasi Jurusan (A-179): satu dokumen per akun berisi `programId`, jadi seperti `keanggotaan` ia ikut
  // terhapus saat orang itu batal, keluar, atau dihapus dari seminar yang ditunjuknya (A-219), dan selalu saat akun dihapus.
  { nama: "konsultasiSeminar", jangkau: "dokumenUid", jalur: "konsultasiSeminar/{uid}", tindakan: "hapus" },
  // Sertifikat (A-154): `sertifikat/{kode}` milik uid beserta `verifikasi/{kode}` dan `berkasSertifikat/{kode}` (urutan hapus:
  // verifikasi, berkas, lalu sertifikat). Satu program: hanya sertifikat program itu (keluar program, hapus dari program).
  // Tidak termasuk data peserta yang dihapus retensi 2 tahun atau `hapusPendaftarProgram`: tetap sampai akun dihapus.
  { nama: "sertifikat", jangkau: "sertifikat", jalur: "sertifikat", kolom: "uid", tindakan: "hapus" },
];

export const AKTOR_MATRIKS = [
  "tamu",
  "sandiBelumVerifikasi",
  "sahBukanAnggota",
  "peserta",
  "menunggu",
  "tentor",
  "fasilitator",
  "admin",
] as const;
export type AktorMatriks = (typeof AKTOR_MATRIKS)[number];

/**
 * `tidak` ditolak; `semua` baca get dan list; `get` hanya get; `sendiri` dokumen miliknya; `slotSendiri` hanya slot/pertemuan
 * miliknya; `lewatFungsi` hanya lewat callable (klien tidak menulis langsung).
 */
export type AksesBaca = "tidak" | "semua" | "get" | "sendiri" | "slotSendiri";
export type AksesTulis = "tidak" | "langsung" | "sendiri" | "slotSendiri" | "lewatFungsi";

export interface SelMatriks {
  baca: AksesBaca;
  tulis: AksesTulis;
  /** Batas `limit()` pada list (bila ada). */
  limit?: number;
  /** Syarat atau kolom yang boleh ditulis, mengikuti teks kontrak. */
  catatan?: string;
}

const X: SelMatriks = { baca: "tidak", tulis: "tidak" };
const sel = (baca: AksesBaca, tulis: AksesTulis = "tidak", catatan?: string, limit?: number): SelMatriks => ({
  baca,
  tulis,
  ...(catatan !== undefined ? { catatan } : {}),
  ...(limit !== undefined ? { limit } : {}),
});
const baris = (...sel8: SelMatriks[]): Record<AktorMatriks, SelMatriks> =>
  Object.fromEntries(AKTOR_MATRIKS.map((a, i) => [a, sel8[i]])) as Record<AktorMatriks, SelMatriks>;

/** Matriks akses bagian 6. Urutan sel: tamu, sandi belum verifikasi, sah bukan anggota, peserta, menunggu, tentor, fasilitator, admin. */
export const MATRIKS_AKSES = {
  "keanggotaan/{uid}": baris(X, sel("sendiri"), sel("sendiri"), sel("sendiri"), sel("sendiri"), sel("sendiri"), sel("sendiri"), sel("semua")),
  program: baris(
    X, X,
    sel("semua", "tidak", "hanya status terbit atau selesai"),
    sel("semua", "tidak", "hanya status terbit atau selesai"),
    sel("semua", "tidak", "hanya status terbit atau selesai"),
    sel("semua", "tidak", "hanya status terbit atau selesai"),
    sel("semua", "tidak", "hanya status terbit atau selesai"),
    sel("semua", "lewatFungsi", "semua status"),
  ),
  "program/{pid}/pendaftar/{uid}": baris(
    X, X, sel("sendiri"), sel("sendiri"), sel("sendiri"), sel("sendiri"), sel("sendiri"),
    sel("semua", "langsung", "hanya catatanAdmin dan diperbarui"),
  ),
  "program/{pid}/catatanInternal/{uid}": baris(X, X, X, X, X, X, X, sel("semua", "langsung")),
  "program/{pid}/slot/{id}": baris(X, X, sel("semua"), sel("semua"), sel("semua"), sel("semua"), sel("semua"), sel("semua")),
  "program/{pid}/pertemuan/{id}": baris(
    X, X, sel("semua"), sel("semua"), sel("semua"), sel("semua"),
    sel("semua", "slotSendiri", "linkRekaman dan catatan"),
    sel("semua", "langsung", "judul, catatan, linkRekaman"),
  ),
  "program/{pid}/meet/{pertemuanId}": baris(
    X, X, X,
    sel("semua", "tidak", "anggota diterima, selama program berjalan; list limit <= 100", 100),
    X,
    sel("semua", "tidak", "anggota diterima, selama program berjalan; list limit <= 100", 100),
    sel("semua", "slotSendiri", "tautan; selama program berjalan; list limit <= 100", 100),
    sel("semua", "langsung"),
  ),
  "program/{pid}/materi/{id}": baris(
    X, X,
    sel("semua", "tidak", "list limit <= 100 dan where pertemuanId", 100),
    sel("semua", "tidak", "list limit <= 100 dan where pertemuanId", 100),
    sel("semua", "tidak", "list limit <= 100 dan where pertemuanId", 100),
    sel("semua", "slotSendiri", "list limit <= 100 dan where pertemuanId", 100),
    sel("semua", "tidak", "list limit <= 100 dan where pertemuanId", 100),
    sel("semua", "langsung"),
  ),
  "program/{pid}/absen/{id}": baris(
    X, X,
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "lewatFungsi"),
  ),
  "program/{pid}/skor/{uid}": baris(
    X, X,
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "tidak", "list wajib limit <= 300", 300),
    sel("semua", "lewatFungsi"),
  ),
  "program/{pid}/koreksi/{id}": baris(
    X, X,
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("semua"),
  ),
  // Kampanye poin: catatan kerja admin (keterangan internal), tidak terbaca akun lain.
  "program/{pid}/kampanye/{id}": baris(X, X, X, X, X, X, X, sel("semua")),
  "program/{pid}/hadiah/{id}": baris(
    X, X,
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("semua"),
  ),
  "program/{pid}/abstrak/{id}": baris(
    X, X, X,
    sel("sendiri"),
    X,
    sel("slotSendiri"),
    sel("slotSendiri"),
    sel("semua"),
  ),
  "program/{pid}/pertemuan/{id}/rahasia|coba": baris(X, X, X, X, X, X, X, X),
  // Rahasia absen seminar (`rahasia/kunci`): tanpa rule yang cocok, jatuh ke tolak-semua; admin pun lewat fungsi saja.
  "program/{pid}/rahasia": baris(X, X, X, X, X, X, X, X),
  bank_soal: baris(X, X, X, X, X, sel("sendiri", "sendiri", "buat dan ubah milik sendiri"), X, sel("semua", "langsung")),
  "ujian/{id}/soal|stimulus": baris(X, X, X, X, X, X, X, sel("semua", "langsung", "tidak berubah dari rules lama")),
  // Pratinjau skor tryout (A-189): skor yang belum terbit, ditulis hanya oleh hitungSkor.
  "ujian/{id}/olahan": baris(X, X, X, X, X, X, X, sel("semua")),
  "storage:foto/**": baris(X, X, X, X, X, X, X, X),
  // Foto formal akun (A-141): hanya server (Admin SDK); pemilik membaca dan menggantinya lewat ambilFoto ber-aksi; admin
  // membacanya lewat `akunAdmin` (A-181).
  "storage:fotoAkun/**": baris(X, X, X, X, X, X, X, X),
  // Konsultasi Jurusan (A-117): anggota diterima membaca hanya bila program keanggotaannya mencentang `konsultasi`. Akun sah
  // mana pun juga membaca bila penunjuk `konsultasiSeminar/{uid}` menunjuk seminar tempat pendaftarannya `diterima` dan seminar
  // itu mencentang `konsultasi` (A-179); aktor matriks tidak punya penunjuk, jadi selnya tetap.
  "alumni/{id}": baris(
    X, X, X,
    sel("semua", "tidak", "program keanggotaan mencentang konsultasi; list limit <= 300", 300),
    X,
    sel("semua", "tidak", "program keanggotaan mencentang konsultasi; list limit <= 300", 300),
    sel("semua", "tidak", "program keanggotaan mencentang konsultasi; list limit <= 300", 300),
    sel("semua", "langsung"),
  ),
  // Foto alumni dibaca lewat URL bertoken di dokumen; SDK Storage hanya untuk admin.
  "storage:alumni/**": baris(X, X, X, X, X, X, X, sel("semua", "langsung", "gambar jpeg/png/webp < 1 MiB")),
  // Kabar (A-130): kabar program dibaca anggota diterima (pendaftar status diterima, termasuk seminar) saat terbit; sasaran
  // peran dan kelas hanya disaring tampilan. Kabar umum dibaca semua akun sah saat terbit. Ditulis hanya lewat kelolaKabar.
  "program/{pid}/kabar/{id}": baris(
    X, X, X,
    sel("semua", "tidak", "pendaftar diterima; hanya status terbit; list limit <= 100", 100),
    X,
    sel("semua", "tidak", "pendaftar diterima; hanya status terbit; list limit <= 100", 100),
    sel("semua", "tidak", "pendaftar diterima; hanya status terbit; list limit <= 100", 100),
    sel("semua", "lewatFungsi"),
  ),
  "kabar/{id}": baris(
    X, X,
    sel("semua", "tidak", "hanya status terbit; list limit <= 100", 100),
    sel("semua", "tidak", "hanya status terbit; list limit <= 100", 100),
    sel("semua", "tidak", "hanya status terbit; list limit <= 100", 100),
    sel("semua", "tidak", "hanya status terbit; list limit <= 100", 100),
    sel("semua", "tidak", "hanya status terbit; list limit <= 100", 100),
    sel("semua", "lewatFungsi"),
  ),
  "program/{pid}/jawaban/{id}": baris(
    X, X,
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "lewatFungsi", "jawaban sendiri lewat kelolaKabar.jawab; list limit <= 300", 300),
    sel("sendiri", "tidak", "list limit <= 300", 300),
    sel("sendiri", "lewatFungsi", "jawaban sendiri lewat kelolaKabar.jawab; list limit <= 300", 300),
    sel("sendiri", "lewatFungsi", "jawaban sendiri lewat kelolaKabar.jawab; list limit <= 300", 300),
    sel("semua"),
  ),
  "bacaanKabar/{uid}": baris(
    X, X,
    sel("sendiri", "sendiri", "get saja; terakhirDilihat, dikonfirmasi (<= 200), diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; terakhirDilihat, dikonfirmasi (<= 200), diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; terakhirDilihat, dikonfirmasi (<= 200), diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; terakhirDilihat, dikonfirmasi (<= 200), diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; terakhirDilihat, dikonfirmasi (<= 200), diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; terakhirDilihat, dikonfirmasi (<= 200), diperbarui == request.time"),
  ),
  // Penunjuk seminar Konsultasi Jurusan (A-179): pemilik akun berprofil saja; tanpa list dan delete.
  "konsultasiSeminar/{uid}": baris(
    X, X,
    sel("sendiri", "sendiri", "get saja; programId id aman, diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; programId id aman, diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; programId id aman, diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; programId id aman, diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; programId id aman, diperbarui == request.time"),
    sel("sendiri", "sendiri", "get saja; programId id aman, diperbarui == request.time"),
  ),
  // Berkas jawaban formulir: hanya server (Admin SDK); dibaca lewat kelolaKabar.ambilBerkas dan ambilBerkasJawaban.
  "storage:jawaban/**": baris(X, X, X, X, X, X, X, X),
  // Sertifikat (A-153): pemilik membaca miliknya (list `where uid == saya`, limit <= 50); admin semua. Tulis hanya server.
  "sertifikat/{kode}": baris(
    X, X,
    sel("sendiri", "tidak", "milik sendiri; list where uid == saya, limit <= 50", 50),
    sel("sendiri", "tidak", "milik sendiri; list where uid == saya, limit <= 50", 50),
    sel("sendiri", "tidak", "milik sendiri; list where uid == saya, limit <= 50", 50),
    sel("sendiri", "tidak", "milik sendiri; list where uid == saya, limit <= 50", 50),
    sel("sendiri", "tidak", "milik sendiri; list where uid == saya, limit <= 50", 50),
    sel("semua", "lewatFungsi"),
  ),
  // Verifikasi publik (A-153): `get` untuk siapa pun yang memegang kode, termasuk tamu tanpa login; list ditolak semua.
  "verifikasi/{kode}": baris(
    sel("get", "tidak", "tanpa login; hanya get, tanpa list"),
    sel("get", "tidak", "hanya get, tanpa list"),
    sel("get", "tidak", "hanya get, tanpa list"),
    sel("get", "tidak", "hanya get, tanpa list"),
    sel("get", "tidak", "hanya get, tanpa list"),
    sel("get", "tidak", "hanya get, tanpa list"),
    sel("get", "tidak", "hanya get, tanpa list"),
    sel("get", "lewatFungsi", "hanya get, tanpa list"),
  ),
  // Tautan berkas sertifikat (A-153): tanpa rule; hanya server, diberikan ke pemilik lewat kelolaKabar.sertifikatBuka.
  "berkasSertifikat/{kode}": baris(X, X, X, X, X, X, X, X),
  // Penanda akun yang baru dihapus (A-219): tanpa rule; hanya dibaca rules `pengguna` create lewat exists().
  "akunDihapus/{uid}": baris(X, X, X, X, X, X, X, X),
} as const satisfies Record<string, Record<AktorMatriks, SelMatriks>>;
export type JalurMatriks = keyof typeof MATRIKS_AKSES;

export interface BarisInventaris {
  data: string;
  pemroses: string;
  siapaMelihat: string;
  /** Kata kunci pencocokan ke registri: nama entri `KOLEKSI_DATA_PER_UID` dan jalur Storage. */
  kataKunci: string[];
  /** Frasa yang HARUS tampil di `privasi.astro` untuk baris ini (tes `privasi-konsisten` memeriksa semuanya). */
  istilahTeks: string[];
  retensi: string;
  dihapusSaatAkunDihapus: "ya" | "tidak" | "sebagian" | "tidakBerlaku";
}

/** Untuk seminar, "program berakhir" berarti saat pendaftaran atau absennya ditutup, mana yang lebih akhir (8.9, A-219). */
const DUA_TAHUN = "2 tahun setelah program berakhir";

/** Inventaris data dan retensi (bagian 12); sumber kebijakan privasi. */
export const INVENTARIS_DATA: readonly BarisInventaris[] = [
  {
    data: "Salinan foto profil di pendaftaran program",
    pemroses: "Firebase Storage (server)",
    siapaMelihat: "pemilik, admin",
    kataKunci: ["foto", "foto profil di pendaftaran"],
    istilahTeks: ["foto profil"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  // A-144: satu foto profil per akun (`fotoAkun/{uid}/formal`), diganti hanya dari halaman Profil dan disalin ke pendaftaran.
  {
    data: "Foto profil (satu pas foto untuk semua pendaftaran)",
    pemroses: "Firebase Storage (server)",
    // A-181: admin membaca foto terbaru lewat `ambilFoto.akunAdmin` (panel pendaftar, menu Pengguna, ekspor).
    siapaMelihat: "pemilik, admin",
    kataKunci: ["fotoAkun", "foto profil"],
    istilahTeks: ["foto profil"],
    retensi: "sampai akun dihapus",
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Salinan profil di pendaftaran (alamat, nomor HP, username Instagram, jenis kelamin, tanggal lahir, pendidikan), persetujuan, data staf",
    pemroses: "Firestore",
    siapaMelihat: "pemilik, admin",
    kataKunci: ["pendaftar", "alamat", "nomor HP", "username Instagram", "jenis kelamin", "tanggal lahir", "jenjang pendidikan", "data staf"],
    istilahTeks: ["alamat", "nomor HP", "username Instagram", "jenis kelamin", "tanggal lahir", "jenjang pendidikan"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Jawaban pendaftaran (pertanyaan dari panitia, mis. surat motivasi) dan berkas atau gambar yang diunggah",
    pemroses: "Firestore dan Firebase Storage (server)",
    siapaMelihat: "pemilik, admin",
    kataKunci: ["jawaban pendaftaran"],
    istilahTeks: ["jawaban pendaftaran", "surat motivasi"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Catatan internal seleksi",
    pemroses: "Firestore",
    siapaMelihat: "admin",
    kataKunci: ["catatanInternal", "catatan internal"],
    istilahTeks: ["catatan internal"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Nama tampil, kelas, poin, dan rincian jumlahnya (hadir, bonus, abstrak, hadiah, koreksi) untuk papan peringkat",
    pemroses: "Firestore",
    siapaMelihat: "semua akun portal sah",
    kataKunci: ["skor", "nama tampil", "leaderboard", "peringkat"],
    istilahTeks: ["nama tampil", "papan peringkat", "Rincian jumlah poinmu"],
    retensi: "selama program; dihapus 2 tahun setelah berakhir",
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Waktu hadir, hadir manual, bonus",
    pemroses: "Firestore",
    siapaMelihat: "semua akun portal sah (tanpa nama; nama dari skor)",
    kataKunci: ["absen", "daftar hadir", "waktu hadir"],
    istilahTeks: ["daftar hadir", "waktu hadir"],
    retensi: "selama program; dihapus 2 tahun setelah berakhir",
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Koreksi poin (alasan)",
    pemroses: "Firestore",
    siapaMelihat: "pemilik, admin; jumlahnya ikut di skor, jadi terbaca semua akun portal sah",
    kataKunci: ["koreksi", "koreksi.olehUid", "koreksi poin"],
    istilahTeks: ["koreksi poin"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Hadiah poin (judul kampanye, catatan, nilai)",
    pemroses: "Firestore",
    siapaMelihat: "pemilik, admin; jumlahnya ikut di skor, jadi terbaca semua akun portal sah",
    kataKunci: ["hadiah", "hadiah.olehUid", "kampanye.dibuatOlehUid", "kampanye.diperbaruiOlehUid", "hadiah poin"],
    istilahTeks: ["hadiah poin"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Nama tim pengajar (tentor, fasilitator)",
    pemroses: "Firestore (slot)",
    siapaMelihat: "semua akun portal sah",
    kataKunci: ["slot", "tim pengajar"],
    istilahTeks: ["tim pengajar"],
    retensi: "selama program dan di arsipnya; dihapus bersama data peserta, 2 tahun setelah program berakhir",
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Rekaman (tautan; berisi wajah dan suara)",
    pemroses: "Google Drive / YouTube",
    siapaMelihat: "semua akun portal sah",
    kataKunci: ["rekaman", "linkRekaman"],
    istilahTeks: ["rekaman"],
    retensi: "diturunkan 12 bulan setelah program berakhir",
    dihapusSaatAkunDihapus: "tidak",
  },
  {
    data: "Tautan Meet",
    pemroses: "Firestore",
    siapaMelihat: "admin dan anggota program",
    kataKunci: ["meet", "meet.diperbaruiOleh", "tautan Meet", "pertemuan.diperbaruiOleh"],
    istilahTeks: ["Google Meet"],
    retensi: "selama program; dihapus otomatis setelah program berakhir",
    dihapusSaatAkunDihapus: "tidakBerlaku",
  },
  {
    data: "Materi, catatan tentor",
    pemroses: "Firestore, Storage",
    siapaMelihat: "semua akun portal sah",
    kataKunci: ["materi", "materi.penulisUid", "catatan tentor"],
    istilahTeks: ["catatan tentor", "materi"],
    retensi: "selama arsip program dibuka; bila akun penulisnya dihapus, isinya tetap tanpa nama penulis",
    dihapusSaatAkunDihapus: "sebagian",
  },
  {
    data: "Abstrak",
    pemroses: "Firestore",
    siapaMelihat: "pemilik, admin, staf slot",
    kataKunci: ["abstrak"],
    istilahTeks: ["abstrak"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Soal bank (teks dan gambar)",
    pemroses: "Firestore, Storage",
    siapaMelihat: "penulis, admin",
    kataKunci: ["bank_soal", "soal bank", "bank"],
    istilahTeks: ["bank soal"],
    retensi: "sampai dihapus",
    dihapusSaatAkunDihapus: "sebagian",
  },
  // Baris tambahan agar setiap entri `KOLEKSI_DATA_PER_UID` punya baris (lihat contractQuestions K1).
  {
    data: "Keanggotaan program (nama lengkap, peran, kelas, mapel)",
    pemroses: "Firestore",
    siapaMelihat: "pemilik, admin",
    kataKunci: ["keanggotaan", "peran", "nama lengkap"],
    istilahTeks: ["keanggotaan program", "nama lengkap"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Kehadiran seminar (waktu hadir, cara hadir: QR, kode, atau dicatat admin; penghitung percobaan kode yang salah)",
    pemroses: "Firestore",
    siapaMelihat: "pemilik, admin",
    kataKunci: ["hadir seminar", "pendaftar.hadir", "pendaftar.coba", "kehadiran seminar"],
    istilahTeks: ["kehadiran seminar", "pendaftaran seminar", "percobaan kode"],
    retensi: `${DUA_TAHUN}; ikut terhapus bersama pendaftaran`,
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Penghitung percobaan kode absen",
    pemroses: "Firestore",
    siapaMelihat: "tidak ada (hanya server)",
    kataKunci: ["coba", "percobaan kode"],
    istilahTeks: ["percobaan kode"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Data pendaftaran di profil (nomor HP, username Instagram, jenis kelamin, alamat, tanggal lahir, pendidikan, minat, persetujuan orang tua), diisi dan diubah di Profil",
    pemroses: "Firestore (pengguna)",
    siapaMelihat: "pemilik, admin",
    kataKunci: ["profil", "pengguna"],
    istilahTeks: ["data pendaftaran di profil"],
    retensi: "sampai akun dihapus (A-148)",
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Jejak pelaku tindakan (uid pengurus di absen.bonusOlehUid, absen.manualOlehUid, abstrak.ditinjauOlehUid, pendaftar.diputuskanOleh, pendaftar.hadir.olehUid, sesi.riwayatAdmin.olehUid, program.dibuatOleh, program.diperbaruiOleh, alumni.setujuOleh, alumni.diperbaruiOleh)",
    pemroses: "Firestore",
    siapaMelihat: "sesuai dokumen induknya",
    kataKunci: ["jejak tindakan"],
    istilahTeks: ["jejak tindakan pengurus"],
    retensi: "selama dokumen induk ada",
    dihapusSaatAkunDihapus: "tidak",
  },
  // Konsultasi Jurusan (A-117): orang yang datanya dicatat bukan pengguna portal; admin mencatat persetujuannya.
  {
    data: "Direktori Konsultasi Jurusan: foto, nama, kampus, fakultas, jurusan, program studi, kontak opsional (nomor WhatsApp, email, username Instagram, username TikTok), dan label alumni atau konselor jurusan",
    pemroses: "Firestore (alumni) dan Firebase Storage (foto)",
    siapaMelihat: "anggota diterima program bimbel dan peserta diterima seminar yang membuka Konsultasi Jurusan (A-179), admin",
    kataKunci: ["alumni", "konselor jurusan"],
    istilahTeks: ["Konsultasi Jurusan", "konselor jurusan", "kontak alumni"],
    retensi: "sampai dihapus admin atau orang itu meminta datanya dihapus",
    dihapusSaatAkunDihapus: "tidakBerlaku",
  },
  // Kabar dan formulir (A-130)
  {
    data: "Jawaban formulir kabar (isian teks, pilihan, dan berkas unggahan PDF atau gambar)",
    pemroses: "Firestore (jawaban) dan Firebase Storage (berkas, hanya server)",
    siapaMelihat: "pemilik, admin",
    kataKunci: ["jawaban", "jawabanBerkas", "jawaban formulir"],
    istilahTeks: ["jawaban formulir", "berkas yang kamu unggah"],
    retensi: DUA_TAHUN,
    dihapusSaatAkunDihapus: "ya",
  },
  // Sertifikat terverifikasi (A-155): tidak ikut retensi 2 tahun.
  {
    data: "Sertifikat (nomor, nama, peran, keterangan, tanggal terbit, status, tautan berkas sertifikat, catatan survei terpenuhi)",
    pemroses: "Firestore (sertifikat dan berkasSertifikat)",
    siapaMelihat: "pemilik, admin; tautan berkas hanya lewat server untuk pemilik",
    kataKunci: ["sertifikat", "berkasSertifikat"],
    istilahTeks: ["sertifikat", "tautan berkas sertifikat"],
    retensi: "sampai akun dihapus, keluar dari program, atau dihapus panitia dari program",
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Data verifikasi sertifikat (nomor, nama, peran, judul program, periode, keterangan, tanggal terbit, status sah atau dicabut)",
    pemroses: "Firestore (verifikasi)",
    siapaMelihat: "siapa pun yang memegang kode atau memindai QR sertifikat, tanpa login",
    kataKunci: ["verifikasi", "halaman verifikasi"],
    istilahTeks: ["halaman verifikasi", "tanpa login", "kode QR"],
    retensi: "sampai akun dihapus, keluar dari program, atau dihapus panitia dari program",
    dihapusSaatAkunDihapus: "ya",
  },
  // Sertifikat tambahan (A-159): orang yang tidak mendaftar; disimpan sampai dihapus panitia, atau bersama akun yang disambungkan.
  {
    data: "Sertifikat tambahan untuk orang yang tidak mendaftar (nama, peran, keterangan, nomor, tanggal terbit, persetujuan nama tampil, akun yang disambungkan bila ada) beserta data verifikasinya",
    pemroses: "Firestore (sertifikat, verifikasi, dan berkasSertifikat)",
    siapaMelihat: "admin; pemilik akun yang disambungkan; data verifikasi: siapa pun yang memegang kode",
    kataKunci: ["sertifikat tambahan"],
    istilahTeks: ["sertifikat tambahan", "setuju namanya tampil di halaman verifikasi", "sampai panitia menghapusnya"],
    retensi: "sampai dihapus panitia; bila disambungkan ke akun, juga ikut terhapus saat akun itu dihapus",
    dihapusSaatAkunDihapus: "sebagian",
  },
  {
    data: "Status baca kabar (kapan terakhir membuka kotak kabar, kabar yang sudah dikonfirmasi)",
    pemroses: "Firestore (bacaanKabar)",
    siapaMelihat: "pemilik",
    kataKunci: ["bacaanKabar", "status baca kabar"],
    istilahTeks: ["status baca kabar"],
    retensi: "sampai akun dihapus",
    dihapusSaatAkunDihapus: "ya",
  },
  {
    data: "Seminar yang membuka Konsultasi Jurusan bagi peserta seminar (id program saja)",
    pemroses: "Firestore (konsultasiSeminar)",
    siapaMelihat: "pemilik",
    kataKunci: ["konsultasiSeminar", "seminar Konsultasi Jurusan"],
    istilahTeks: ["seminar yang membuka Konsultasi Jurusan", "catatan seminar Konsultasi Jurusan"],
    retensi: `sampai akun dihapus, batal atau keluar dari seminar itu, dihapus panitia dari seminar itu, atau ${DUA_TAHUN}`,
    dihapusSaatAkunDihapus: "ya",
  },
  // Data tryout: `sesi/{ujianId_uid}` dengan anaknya `pengerjaan` (jawaban, tanda ragu, pelanggaran). Bukan data per program, jadi
  // `keluarProgram` dan retensi tidak menyentuhnya; hanya `hapusAkunSaya`. Salinan nama dan skornya di pratinjau `ujian/{id}/olahan/skor`
  // juga terhapus bersama data pendaftar programnya (`hapusOlahanProgram`: retensi atau `hapusPendaftarProgram`).
  {
    data: "Hasil tryout, jawaban, skor, dan catatan pengawasan",
    pemroses: "Firestore (sesi, pengerjaan, dan pratinjau skor)",
    siapaMelihat: "pemilik, admin; pratinjau skor yang belum diterbitkan hanya admin",
    kataKunci: ["sesi", "pengerjaan", "pratinjau skor", "hasil tryout"],
    istilahTeks: ["catatan pengawasan tryout", "data tryout"],
    retensi: "sampai akun dihapus; pratinjau skor juga terhapus bersama data pendaftar program",
    dihapusSaatAkunDihapus: "ya",
  },
  // Tabel yang disisipkan admin ke isi kabar dengan **Sisipkan peringkat tryout**: teks biasa, jadi tidak terjangkau penghapusan akun.
  {
    data: "Peringkat teratas tryout di kabar program (nama singkat dan skor)",
    pemroses: "Firestore (kabar)",
    siapaMelihat: "anggota diterima program itu, admin",
    kataKunci: ["kabar peringkat tryout"],
    istilahTeks: ["peringkat teratas tryout", "kabar peringkat tryout"],
    retensi: "sampai kabarnya dihapus admin",
    dihapusSaatAkunDihapus: "tidak",
  },
  // Kegagalan unggah Foto Profil di browser (`ambilFoto.laporGagal`, A-187): hanya catatan log server, tanpa isi foto.
  {
    data: "Catatan gagal unggah foto (kode akun, waktu, penyebab, ukuran)",
    pemroses: "Cloud Logging",
    siapaMelihat: "pengelola proyek Google Cloud",
    kataKunci: ["laporGagal", "gagal unggah foto"],
    istilahTeks: ["Isi foto tidak ikut dicatat", "sekitar 30 hari"],
    retensi: "sekitar 30 hari, terhapus otomatis",
    dihapusSaatAkunDihapus: "tidak",
  },
  {
    data: "Penanda akun yang baru dihapus (kode akun dan waktu)",
    pemroses: "Firestore (akunDihapus)",
    siapaMelihat: "tidak ada (hanya server)",
    kataKunci: ["akunDihapus"],
    istilahTeks: ["kode akunmu dan waktu penghapusannya", "2 hari"],
    retensi: "1 hari, lalu dihapus sapuan harian (paling lama 2 hari)",
    dihapusSaatAkunDihapus: "tidakBerlaku",
  },
  // Bukan data di server: draf isian formulir pendaftaran di peramban perangkat (localStorage), dihapus oleh klien. Umur 7 hari =
  // `umurDrafMaks` di apps/portal/lib/util/bimbel/draf_form.dart (dijaga tes privasi-konsisten).
  {
    data: "Draf formulir pendaftaran yang belum dikirim (jawaban, pilihan mapel, pengalaman; di peramban perangkat)",
    pemroses: "Peramban perangkat (localStorage)",
    siapaMelihat: "siapa pun yang memakai peramban itu (kunci draf memuat uid akun)",
    kataKunci: ["draf formulir"],
    istilahTeks: ["draf formulir pendaftaran", "peramban perangkat"],
    retensi: "sampai keluar akun, hapus akun, atau keluar program; paling lama 7 hari",
    dihapusSaatAkunDihapus: "ya",
  },
  // Juga bukan data di server (A-196): sessionStorage, jadi hanya terbaca di tab itu.
  {
    data: "Isian profil yang belum disimpan (tanpa foto dan persetujuan; di peramban perangkat)",
    pemroses: "Peramban perangkat (sessionStorage)",
    siapaMelihat: "siapa pun yang memakai tab itu (kunci draf memuat uid akun)",
    kataKunci: ["draf profil"],
    istilahTeks: ["isian profil yang belum disimpan"],
    retensi: "sampai profil tersimpan, perubahan dibuang, tab ditutup, atau keluar akun",
    dihapusSaatAkunDihapus: "ya",
  },
];

/** Jalur Storage dan baris inventaris terkait (`kataKunci`), atau null bila bukan data pribadi. */
export const JALUR_STORAGE = [
  { pola: "foto/{pid}/{uid}/formal", tulis: "server", baca: "server", inventaris: "foto" },
  { pola: "fotoAkun/{uid}/formal", tulis: "server", baca: "server", inventaris: "fotoAkun" },
  { pola: "foto/{pid}/{uid}/tanya_{qid}_{acak}", tulis: "server", baca: "server", inventaris: "jawaban pendaftaran" },
  { pola: "pertanyaan/{pid}/{berkas}", tulis: "admin", baca: "akun login", inventaris: null },
  { pola: "materi/{pid}/{pertemuanId}/{berkas}", tulis: "tentor slot atau admin", baca: "akun portal sah", inventaris: "materi" },
  { pola: "bank/{uid}/{berkas}", tulis: "penulis (tentor atau admin)", baca: "pemilik, admin", inventaris: "bank" },
  { pola: "soal/{ujianId}/{berkas}", tulis: "admin", baca: "akun login", inventaris: null },
  { pola: "alumni/{id}/{berkas}", tulis: "admin", baca: "admin (anggota lewat URL bertoken)", inventaris: "alumni" },
  { pola: "jawaban/{pid}/{uid}/{kabarId}_{qid}_{acak}", tulis: "server", baca: "server", inventaris: "jawabanBerkas" },
] as const;

/** Pernyataan satu query klien (bagian 11). `filter` berbentuk `kolom op`; `urutan` berbentuk `kolom asc|desc`. */
export interface KueriKlien {
  id: string;
  jalur: string;
  filter: string[];
  urutan: string[];
  limit: number;
  /** Komposit yang dibutuhkan: `kolom:ASC|DESC` dipisah koma. Kosong = cukup indeks bawaan satu bidang. */
  indeks: string;
}

/** Registri query klien. Tidak ada `.where(`/`.orderBy(` di kode Dart bimbel di luar entri ini. */
export const KUERI_KLIEN: readonly KueriKlien[] = [
  { id: "pertemuanProgram", jalur: "program/{pid}/pertemuan", filter: [], urutan: [], limit: BATAS.limitPertemuan, indeks: "" },
  { id: "slotProgram", jalur: "program/{pid}/slot", filter: [], urutan: [], limit: BATAS.limitSlot, indeks: "" },
  { id: "meetProgram", jalur: "program/{pid}/meet", filter: [], urutan: [], limit: BATAS.limitMeet, indeks: "" },
  { id: "materiPertemuan", jalur: "program/{pid}/materi", filter: ["pertemuanId =="], urutan: [], limit: BATAS.limitDaftar100, indeks: "" },
  { id: "absenSaya", jalur: "program/{pid}/absen", filter: ["uid =="], urutan: [], limit: 100, indeks: "" },
  { id: "absenPertemuan", jalur: "program/{pid}/absen", filter: ["pertemuanId =="], urutan: [], limit: BATAS.limitDaftar300, indeks: "" },
  { id: "peringkatSemua", jalur: "program/{pid}/skor", filter: [], urutan: ["poin desc"], limit: BATAS.limitDaftar300, indeks: "" },
  {
    id: "peringkatKelas",
    jalur: "program/{pid}/skor",
    filter: ["kelas =="],
    urutan: ["poin desc"],
    limit: BATAS.limitDaftar300,
    indeks: "kelas:ASC,poin:DESC",
  },
  { id: "koreksiSaya", jalur: "program/{pid}/koreksi", filter: ["uid =="], urutan: [], limit: BATAS.limitDaftar300, indeks: "" },
  { id: "abstrakSaya", jalur: "program/{pid}/abstrak", filter: ["uid =="], urutan: [], limit: BATAS.limitDaftar300, indeks: "" },
  { id: "abstrakPertemuan", jalur: "program/{pid}/abstrak", filter: ["pertemuanId =="], urutan: [], limit: BATAS.limitDaftar300, indeks: "" },
  { id: "kampanyeProgram", jalur: "program/{pid}/kampanye", filter: [], urutan: [], limit: BATAS.limitDaftar100, indeks: "" },
  { id: "hadiahKampanye", jalur: "program/{pid}/hadiah", filter: ["kampanyeId =="], urutan: [], limit: BATAS.limitDaftar300, indeks: "" },
  { id: "hadiahSaya", jalur: "program/{pid}/hadiah", filter: ["uid =="], urutan: [], limit: BATAS.limitDaftar300, indeks: "" },
  { id: "programTerbit", jalur: "program", filter: ["status in"], urutan: [], limit: 100, indeks: "" },
  { id: "programAdmin", jalur: "program", filter: [], urutan: [], limit: 200, indeks: "" },
  { id: "alumniSemua", jalur: "alumni", filter: [], urutan: [], limit: BATAS.limitAlumni, indeks: "" },
  // Pendaftar untuk admin dibaca dua kueri. Aktif (`menunggu` + `diterima`) dihitung kuota, dan bimbel paling banyak 900 (kuota
  // maksimum x tiga peran); seminar boleh tanpa batas kuota, jadi batasnya sendiri (A-212). `ditolak` tidak dihitung kuota dan
  // menetap sampai retensi, jadi jumlahnya tak terbatas dan dibaca terpisah, hanya saat filter "Tidak diterima" dibuka. `in` dan
  // `==` pada satu bidang memakai indeks otomatis (tanpa komposit).
  // Menu Pengguna admin (A-182): semua pendaftaran semua program. KUERI COLLECTION GROUP: `jalur` adalah id koleksi
  // (`collectionGroup("pendaftar")`, `PelaksanaKueri.ambilGrup`), bukan jalur koleksi. Tanpa saringan (indeks bawaan).
  { id: "pendaftarSemuaAdmin", jalur: "pendaftar", filter: [], urutan: [], limit: BATAS.pendaftarSemuaMaks, indeks: "" },
  { id: "pendaftarAktif", jalur: "program/{pid}/pendaftar", filter: ["status in"], urutan: [], limit: BATAS.pendaftarAktifMaks, indeks: "" },
  { id: "pendaftarDitolak", jalur: "program/{pid}/pendaftar", filter: ["status =="], urutan: [], limit: BATAS.limitDaftar300, indeks: "" },
  {
    id: "bankSoalSaya",
    jalur: "bank_soal",
    filter: ["penulisUid =="],
    urutan: ["diperbarui desc"],
    limit: BATAS.limitDaftar300,
    indeks: "penulisUid:ASC,diperbarui:DESC",
  },
  { id: "bankSoalSemua", jalur: "bank_soal", filter: [], urutan: ["diperbarui desc"], limit: BATAS.limitBankSoal, indeks: "" },
  {
    id: "bankSoalStatus",
    jalur: "bank_soal",
    filter: ["status =="],
    urutan: ["diperbarui desc"],
    limit: BATAS.limitDaftar300,
    indeks: "status:ASC,diperbarui:DESC",
  },
  {
    id: "bankSoalMapelStatus",
    jalur: "bank_soal",
    filter: ["mapel ==", "status =="],
    urutan: ["diperbarui desc"],
    limit: BATAS.limitDaftar300,
    indeks: "mapel:ASC,status:ASC,diperbarui:DESC",
  },
  // Kabar dan formulir (A-130). Rules kabar anggota mewajibkan `status == terbit` dan limit <= 100; admin tanpa saringan.
  {
    id: "kabarProgram",
    jalur: "program/{pid}/kabar",
    filter: ["status =="],
    urutan: ["mulai desc"],
    limit: BATAS.limitKabar,
    indeks: "status:ASC,mulai:DESC",
  },
  { id: "kabarUmum", jalur: "kabar", filter: ["status =="], urutan: ["mulai desc"], limit: BATAS.limitKabar, indeks: "status:ASC,mulai:DESC" },
  { id: "kabarProgramAdmin", jalur: "program/{pid}/kabar", filter: [], urutan: ["mulai desc"], limit: BATAS.limitKabar, indeks: "" },
  { id: "kabarAdmin", jalur: "kabar", filter: [], urutan: ["mulai desc"], limit: BATAS.limitKabarAdmin, indeks: "" },
  { id: "jawabanSaya", jalur: "program/{pid}/jawaban", filter: ["uid =="], urutan: [], limit: BATAS.limitJawabanSaya, indeks: "" },
  { id: "jawabanKabar", jalur: "program/{pid}/jawaban", filter: ["kabarId =="], urutan: [], limit: BATAS.limitJawabanKabar, indeks: "" },
  // Sertifikat milik sendiri (A-153): rules mewajibkan `uid == saya` dan limit <= 50. Halaman verifikasi memakai get, bukan query.
  { id: "sertifikatSaya", jalur: "sertifikat", filter: ["uid =="], urutan: [], limit: BATAS.limitSertifikatSaya, indeks: "" },
];

/** Indeks Firestore yang wajib ada (bagian 11): override collection-group (dua lingkup) dan komposit. */
export const INDEKS_FIRESTORE = {
  overrideCollectionGroup: [
    { koleksi: "pendaftar", bidang: "uid" },
    { koleksi: "absen", bidang: "uid" },
    { koleksi: "skor", bidang: "uid" },
    { koleksi: "abstrak", bidang: "uid" },
    { koleksi: "koreksi", bidang: "uid" },
    { koleksi: "hadiah", bidang: "uid" },
    { koleksi: "jawaban", bidang: "uid" },
    { koleksi: "materi", bidang: "penulisUid" },
  ],
  komposit: [
    { koleksi: "skor", bidang: "kelas:ASC,poin:DESC" },
    { koleksi: "bank_soal", bidang: "penulisUid:ASC,diperbarui:DESC" },
    { koleksi: "bank_soal", bidang: "status:ASC,diperbarui:DESC" },
    { koleksi: "bank_soal", bidang: "mapel:ASC,status:ASC,diperbarui:DESC" },
    { koleksi: "kabar", bidang: "status:ASC,mulai:DESC" },
  ],
} as const;
