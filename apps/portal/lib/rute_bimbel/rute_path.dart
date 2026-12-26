import '../data/bimbel/model_program.dart' show PeranProgram;
import 'alamat_program.dart';

/// Pembangun jalur terpusat. Semua layar memakai `Rute.*`, bukan string mentah, supaya komponen jalur selalu ter-encode
/// dan setiap jalur punya satu tempat untuk diubah. Setiap pembangun di sini cocok dengan satu rute di `rute.dart`
/// (dijaga `test/bimbel/rute/rute_path_test.dart`).
abstract final class Rute {
  // Gerbang dan umum
  static const String akar = '/';
  static const String masukHalaman = '/masuk';
  static const String memuat = '/memuat';
  static const String verifikasiEmail = '/verifikasi-email';
  static const String lengkapiProfil = '/lengkapi-profil';
  static const String profil = '/profil';
  static const String dataSaya = '/data-saya';

  /// Riwayat kabar dan formulir untuk semua akun berprofil (bukan hanya anggota, jadi di luar AnggotaShell).
  static const String kabar = '/kabar';

  /// Sertifikat milik sendiri untuk semua akun berprofil (pemegang sertifikat bisa sudah bukan anggota program).
  static const String sertifikat = '/sertifikat';

  /// Halaman verifikasi sertifikat publik (tanpa login): `/v` meminta kode, `/v/XXXX-XXXX-XXXX` menampilkan hasilnya.
  static const String verifikasi = '/v';

  // Anggota (dengan AnggotaShell)
  static const String beranda = '/beranda';
  static const String jadwal = '/jadwal';
  static const String perpustakaan = '/perpustakaan';
  static const String peringkat = '/peringkat';

  /// Riwayat poin milik sendiri (anak Peringkat, jadi menu Peringkat tetap tersorot).
  static const String riwayatPoin = '/peringkat/riwayat';
  static const String soalSaya = '/soal-saya';
  static const String konsultasi = '/konsultasi';

  // Pendaftaran
  static const String daftar = '/daftar';

  // Tryout
  static const String ujian = '/ujian';

  // Admin
  static const String adminProgram = '/admin/program';
  static const String adminUjian = '/admin/ujian';
  static const String adminBankSoal = '/admin/bank-soal';
  static const String adminPengguna = '/admin/pengguna';
  static const String adminAlumni = '/admin/alumni';

  /// Kabar umum untuk semua akun portal.
  static const String adminKabar = '/admin/kabar';

  /// Encode satu komponen jalur. Titik tunggal dan ganda ikut di-encode supaya tidak dibaca sebagai `.` atau `..`.
  static String _k(String komponen) {
    final e = Uri.encodeComponent(komponen);
    return e == '.' || e == '..' ? e.replaceAll('.', '%2E') : e;
  }

  /// `/masuk` dengan tujuan kembali [ke] (hanya bila diberikan).
  static String masuk({String? ke}) => ke == null || ke.isEmpty ? masukHalaman : '$masukHalaman?ke=${Uri.encodeComponent(ke)}';

  /// `/profil` dengan tujuan kembali [ke] (mis. formulir pendaftaran beserta query-nya): halaman Profil menampilkan tombol
  /// "Kembali ke formulir" dan kembali ke sana setelah disimpan. Profil hanya memakainya bila tujuan itu aman (`layak`).
  static String profilKe(String? ke) => ke == null || ke.isEmpty ? profil : '$profil?ke=${Uri.encodeQueryComponent(ke)}';

  /// `/data-saya` yang langsung menggulir ke satu bagian ([bagian] = id bagian halaman Data saya, mis. `hapus-akun`).
  static String dataSayaBagian(String bagian) => '$dataSaya?bagian=${Uri.encodeQueryComponent(bagian)}';

  static String soalSayaDetail(String soalId) => '$soalSaya/${_k(soalId)}';

  /// Soal baru yang memakai lagi mapel, bacaan, dan kelompok soal [soalId].
  static String soalSayaSebacaan(String soalId) => '$soalSaya/baru?dari=${Uri.encodeQueryComponent(soalId)}';

  static String pertemuan(String programId, String pertemuanId) => '/pertemuan/${_k(programId)}/${_k(pertemuanId)}';

  /// Layar QR fasilitator (dan admin).
  static String qrAbsen(String programId, String pertemuanId) => '${pertemuan(programId, pertemuanId)}/qr';

  /// Kelola materi pertemuan untuk tentor slotnya (dan admin).
  static String kelolaMateri(String programId, String pertemuanId) => '${pertemuan(programId, pertemuanId)}/materi';

  /// `/absen` dengan query `p` (program), `s` (pertemuan), dan `k` (token QR). Bagian yang null atau kosong dibuang;
  /// tanpa `k` halaman meminta kode 6 digit. Bentuk ini sama dengan URL di kode QR (kontrak bagian 9).
  static String absen({String? programId, String? pertemuanId, String? token}) {
    final query = <String, String>{
      if (programId != null && programId.isNotEmpty) 'p': programId,
      if (pertemuanId != null && pertemuanId.isNotEmpty) 's': pertemuanId,
      if (token != null && token.isNotEmpty) 'k': token,
    };
    return query.isEmpty ? '/absen' : Uri(path: '/absen', queryParameters: query).toString();
  }

  /// Halaman verifikasi untuk [kode] apa adanya (mis. `XXXX-XXXX-XXXX` dari QR atau hasil ketikan yang sudah dinormalkan).
  static String verifikasiKode(String kode) => '$verifikasi/${_k(kode)}';

  static String daftarPeran(PeranProgram peran) => '$daftar/${_k(peran.nilai)}';

  /// Halaman program. Program yang punya alamat tetap (`alamat_program.dart`) memakai slug-nya, bukan id dokumen.
  static String program(String id) => '/program/${_k(alamatProgramDariId(id))}';

  /// Peringkat akhir program [id], untuk anggotanya yang sudah pindah ke program lain (halaman `/peringkat` mengikuti keanggotaan).
  static String programPeringkat(String id) => '${program(id)}/peringkat';

  /// Perpustakaan program [id], untuk anggotanya yang sudah pindah ke program lain.
  static String programPerpustakaan(String id) => '${program(id)}/perpustakaan';

  /// Formulir pendaftaran. [ke] (opsional) = tujuan setelah pendaftaran terkirim, mis. `/absen?p=<id>` untuk daftar di
  /// tempat saat absen seminar dibuka; formulir hanya memakainya bila tujuan itu aman (`layak`).
  static String formDaftar(String programId, PeranProgram peran, {String? ke}) {
    final dasar = '${program(programId)}/daftar/${_k(peran.nilai)}';
    return ke == null || ke.isEmpty ? dasar : '$dasar?ke=${Uri.encodeQueryComponent(ke)}';
  }

  static String ujianDetail(String id) => '$ujian/${_k(id)}';

  static String ujianKerjakan(String id, String subtesId) => '${ujianDetail(id)}/kerjakan/${_k(subtesId)}';

  static String ujianPembahasan(String id) => '${ujianDetail(id)}/pembahasan';

  /// Editor program. [langkah] jadi query `tab` (info, struktur, pendaftaran, pendaftar, absen, penempatan, jadwal, poin,
  /// pemantauan, peringkat, lanjutan); null berarti langkah pertama. [bagian] jadi query `bagian`: bagian langkah yang dibuka,
  /// mis. tab peran `tentor` di Pendaftaran, atau satu orang di Pendaftar (`{peran}/{uid}`).
  static String adminProgramEditor(String id, {String? langkah, String? bagian}) {
    final query = [
      if (langkah != null && langkah.isNotEmpty) 'tab=${Uri.encodeQueryComponent(langkah)}',
      if (bagian != null && bagian.isNotEmpty) 'bagian=${Uri.encodeQueryComponent(bagian)}',
    ];
    return query.isEmpty ? '$adminProgram/${_k(id)}' : '$adminProgram/${_k(id)}?${query.join('&')}';
  }

  /// Layar QR absen seminar layar penuh (admin), di luar kerangka admin.
  static String adminProgramQr(String id) => '$adminProgram/${_k(id)}/qr';

  /// Daftar soal satu mapel di bank soal (halaman yang sama dengan kartu modul, query `mapel`).
  static String adminBankSoalMapel(String mapel) => '$adminBankSoal?mapel=${Uri.encodeQueryComponent(mapel)}';

  /// Satu butir bank soal, atau soal baru (id `baru`) dengan [mapel] yang sudah terpilih. [status] dan [pakai] = filter nomor
  /// (`FilterBank`), supaya Sebelumnya, Berikutnya, dan "Setujui & berikutnya" mengikuti filter yang sama dengan daftar asal.
  static String adminBankSoalDetail(String id, {String? mapel, String? status, String? pakai}) {
    final query = <String, String>{
      if (mapel != null && mapel.isNotEmpty) 'mapel': mapel,
      if (status != null && status.isNotEmpty) 'status': status,
      if (pakai != null && pakai.isNotEmpty) 'pakai': pakai,
    };
    final dasar = '$adminBankSoal/${_k(id)}';
    return query.isEmpty ? dasar : Uri.parse(dasar).replace(queryParameters: query).toString();
  }

  static String adminUjianDetail(String id, {String? tab, String? subtes}) {
    final query = <String, String>{
      if (tab != null && tab.isNotEmpty) 'tab': tab,
      if (subtes != null && subtes.isNotEmpty) 'subtes': subtes,
    };
    final dasar = '$adminUjian/${_k(id)}';
    return query.isEmpty ? dasar : Uri.parse(dasar).replace(queryParameters: query).toString();
  }

  static String adminUjianSoal(String ujianId, String soalId, {String? subtes}) {
    final dasar = '${adminUjianDetail(ujianId)}/soal/${_k(soalId)}';
    return subtes == null || subtes.isEmpty ? dasar : '$dasar?subtes=${Uri.encodeQueryComponent(subtes)}';
  }
}
