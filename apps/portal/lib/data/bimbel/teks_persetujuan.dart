import '../../konfigurasi.dart';
import '../../util/bimbel/validasi.dart' show namaTampil;
import 'kontrak.dart';
import 'model_program.dart';

/// Teks persetujuan pendaftaran program bimbel (satu sumber untuk formulir pendaftaran dan halaman Data saya).
/// Bahasa Indonesia sederhana: menyebut siapa yang melihat apa, berapa lama disimpan, dan di mana kebijakan lengkapnya.
/// Versi yang disetujui dikirim sebagai `setuju.versi` dan harus sama persis dengan [Kontrak.versiKebijakan].
abstract final class TeksPersetujuan {
  /// Versi kebijakan privasi yang sedang berlaku; dikirim sebagai `setuju.versi`.
  static const String versi = Kontrak.versiKebijakan;

  /// Alamat kebijakan privasi lengkap di website.
  static String get urlPrivasi => '${Konfigurasi.urlWebsite}/privasi';

  /// Alamat tanpa `https://` untuk ditampilkan.
  static String get urlPrivasiTampil => urlPrivasi.replaceFirst(RegExp(r'^https?://'), '');

  static const String judulBagian = 'Persetujuan';

  static String get pengantar =>
      'Baca dulu, lalu centang satu per satu. Semua yang bertanda wajib harus dicentang. Teks lengkapnya ada di kebijakan privasi (versi $versi).';

  static const String tautanPrivasi = 'Baca kebijakan privasi lengkap';

  static String get catatanVersi => 'Kebijakan privasi versi $versi';

  // ---------------------------------------------------------------------------------------------
  // Peserta

  static const String pesertaDataJudul = 'Data pendaftaranku boleh disimpan dan dipakai panitia';
  static const String pesertaData =
      'Data profilku (nama, nomor HP, username Instagram, jenis kelamin, alamat, tanggal lahir, pendidikan, serta minat kampus dan jurusan), foto profil, dan jawaban '
      'serta berkas yang kukirim di formulir ini disimpan untuk seleksi dan pengelolaan program. Yang bisa melihatnya hanya '
      'panitia. Foto dan berkas hanya bisa dibuka olehku dan panitia, dan foto tidak dipakai di luar portal (misalnya di '
      'sertifikat atau media sosial) tanpa izin yang diminta terpisah. Data pendaftar dihapus otomatis 2 tahun setelah program '
      'berakhir.';

  static const String pesertaRekamanJudul = 'Kelas boleh direkam, termasuk wajah dan suaraku';
  static const String pesertaRekaman =
      'Kelas direkam (gambar dan suara). Wajah dan suaraku bisa terlihat dan terdengar di rekaman bila aku menyalakan kamera atau '
      'mikrofon. Rekaman dapat dilihat oleh semua akun yang masuk ke portal ini, bukan hanya peserta program, dan tersedia 12 bulan '
      'setelah program berakhir.';

  static const String pesertaKontrakJudul = 'Aku menyetujui kontrak belajar';
  static const String pesertaKontrak =
      'Aku akan mengikuti kelas dengan sungguh-sungguh: hadir tepat waktu, mengisi absen sendiri lewat kode QR atau kode 6 digit '
      '(tidak mewakilkan atau mengabsenkan orang lain), menjaga sopan santun di kelas, dan tidak membagikan tautan kelas kepada orang lain.';

  // ---------------------------------------------------------------------------------------------
  // Pendaftar di bawah 18 tahun (semua peran, bimbel dan seminar)

  static const String izinOrangTuaJudul = 'Orang tua atau wali sudah mengizinkan aku ikut program ini';
  static const String izinOrangTua =
      'Karena usiaku di bawah 18 tahun, aku sudah meminta izin. Orang tua atau wali mengizinkan aku mendaftar, dataku dan foto '
      'profilku disimpan untuk panitia, serta wajah dan suaraku direkam bila program ini punya kelas. Rekaman dapat dilihat oleh '
      'semua akun yang masuk ke portal ini. Foto tidak dipakai di luar portal tanpa izin orang tua atau wali yang diminta '
      'terpisah.';

  // ---------------------------------------------------------------------------------------------
  // Seminar

  static const String seminarDataJudul = 'Data pendaftaranku boleh disimpan dan dipakai panitia';
  static const String seminarData =
      'Data profilku (nama, nomor HP, username Instagram, jenis kelamin, alamat, tanggal lahir, dan pendidikan), foto profil, serta jawaban dan berkas yang '
      'kukirim di formulir ini disimpan untuk mengelola seminar. Yang bisa melihatnya hanya panitia. Foto dan berkas hanya bisa dibuka '
      'olehku dan panitia. Data pendaftaran ini ikut terhapus bila aku membatalkan pendaftaran atau menghapus akun, dan dihapus '
      'otomatis 2 tahun setelah program berakhir. Foto profilku tetap tersimpan di akunku sampai akunku dihapus.';

  // ---------------------------------------------------------------------------------------------
  // Tentor dan fasilitator

  static const String stafDataJudul = 'Data pendaftaranku boleh disimpan dan dipakai panitia';
  static const String stafData =
      'Data profilku (nama, nomor HP, username Instagram, jenis kelamin, alamat, tanggal lahir, dan pendidikan), foto profil, pilihan mapel, pengalaman, dan jawaban '
      'serta berkas yang kukirim di formulir ini disimpan untuk seleksi dan pengelolaan program. Yang bisa melihatnya hanya '
      'panitia. Foto dan berkas hanya bisa dibuka olehku dan panitia, dan foto tidak dipakai di luar portal (misalnya di '
      'sertifikat atau media sosial) tanpa izin yang diminta terpisah. Data pendaftar dihapus otomatis 2 tahun setelah program '
      'berakhir.';

  static const String stafRekamanJudul = 'Kelas boleh direkam, termasuk wajah dan suaraku';
  static const String stafRekaman =
      'Kelas yang kuajar atau kudampingi direkam (gambar dan suara). Wajah dan suaraku bisa terlihat dan terdengar di rekaman. '
      'Rekaman dapat dilihat oleh semua akun yang masuk ke portal ini, bukan hanya peserta program, dan tersedia 12 bulan setelah '
      'program berakhir.';

  static const String stafTampilTimJudul = 'Namaku boleh tampil di tim pengajar (tidak wajib)';
  static const String stafTampilTim =
      'Nama lengkapku tampil di daftar tim pengajar kelas yang kupegang dan bisa dilihat semua akun yang masuk ke portal ini, bukan '
      'hanya peserta program. Boleh dikosongkan; pendaftaranmu tetap diproses, dan yang tampil hanya nama depan dan inisialmu.';

  /// Di bawah pilihan itu saat memperbarui pendaftaran yang izinnya sudah diberikan: kotaknya tetap mulai kosong. Kalimat ini dan
  /// yang berikutnya tentang izinnya, bukan nama yang sedang tampil: yang belum diterima atau belum ditempatkan tidak tampil di mana pun.
  static const String stafTampilTimSekarang = 'Sebelumnya kamu mengizinkan nama lengkapmu tampil. Centang lagi bila ingin tetap begitu.';

  /// Di layar sesudah menyimpan, bila izinnya berubah.
  static String stafTampilTimBerubah({required bool lengkap}) =>
      'Yang boleh tampil di tim pengajar sekarang ${lengkap ? 'nama lengkapmu' : 'hanya nama depan dan inisialmu'}.';

  static const String stafKesanggupanJudul = 'Aku sanggup mengikuti seluruh rangkaian program';
  static const String stafKesanggupan =
      'Aku bersedia hadir dan menjalankan tugas di semua fase program sesuai jadwal yang ditetapkan panitia.';

  // ---------------------------------------------------------------------------------------------
  // Nama tampil

  /// Penjelasan nama yang terlihat peserta lain di peringkat dan daftar hadir, sesuai `program.tampilNama`.
  /// [nama] dipakai untuk contoh; kosong memakai contoh umum.
  static String namaTampilPeserta(TampilNama mode, String nama) {
    final contoh = nama.trim().isEmpty ? 'Siti Aminah' : nama.trim();
    final tampil = namaTampil(contoh, mode.nilai);
    final bentuk = mode == TampilNama.lengkap ? 'nama lengkapku' : 'nama depan dan inisial nama kedua';
    return 'Di peringkat dan daftar hadir, namaku tampil sebagai "$tampil" ($bentuk). Panitia bisa mengubah cara menampilkan nama; '
        'bila diubah, tampilan namaku di peringkat ikut berubah.';
  }
}
