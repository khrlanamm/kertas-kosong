import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_kabar.dart';
import '../../../../data/model.dart' show JenisProgram;
import 'susunan_kabar.dart';

// Templat survei untuk kabar formulir program (tombol "Pakai templat survei" di editor kabar). Semua teks templat ada di
// berkas ini supaya mudah direvisi pemilik. Aturan yang harus tetap dipegang saat mengubahnya (dites di
// test/bimbel/kabar/templat_survei_test.dart):
//   - judul 3 sampai 120 karakter, isi (Markdown) paling banyak 5000 karakter;
//   - paling banyak 20 pertanyaan; id pertanyaan unik, huruf kecil dan angka, paling panjang 12 karakter;
//   - label pertanyaan paling banyak 200 karakter, keterangan 300, label opsi 100, pilihan 2 sampai 10 opsi;
//   - id pertanyaan dan id opsi jangan diubah setelah survei dipakai: hasil dan CSV membacanya.
// Pertanyaan penilaian memakai [opsiSkala5] (Skala 1-5) supaya hasilnya menampilkan rata-rata.

/// Satu templat survei: isi kabar, sasaran peran, dan pertanyaan formulir. Templat hanya ditawarkan untuk program
/// berjenis [jenisProgram].
class TemplatSurvei {
  const TemplatSurvei({
    required this.nama,
    required this.ringkas,
    required this.jenisProgram,
    required this.judul,
    required this.isi,
    required this.peran,
    required this.pertanyaan,
    this.popup = true,
    this.syaratSertifikat = true,
  });

  /// Nama di daftar pilihan templat.
  final String nama;

  /// Satu kalimat penjelasan di daftar pilihan templat.
  final String ringkas;
  final JenisProgram jenisProgram;

  /// Judul dan isi (Markdown) kabar.
  final String judul;
  final String isi;

  /// Sasaran peran (nilai [Kontrak.daftarPeran]); kosong = semua anggota. Templat tidak menyaring kelas.
  final List<String> peran;
  final List<PertanyaanKabar> pertanyaan;
  final bool popup;

  /// Formulir menjadi syarat membuka sertifikat (tombol "Wajib diisi sebelum sertifikat dibuka").
  final bool syaratSertifikat;
}

/// Templat yang berlaku untuk program berjenis [jenis].
List<TemplatSurvei> templatSurveiUntuk(JenisProgram jenis) => [
  for (final t in semuaTemplatSurvei)
    if (t.jenisProgram == jenis) t,
];

/// Semua templat, urutan tampil di daftar pilihan.
final List<TemplatSurvei> semuaTemplatSurvei = [_pesertaBimbel, _timPengajar, _seminar];

// ---------------------------------------------------------------------------------------------
// Pembantu pertanyaan

/// Penilaian Skala 1-5 (pilihan tunggal).
PertanyaanKabar _skala(String id, String label, {String keterangan = '', bool wajib = true}) =>
    PertanyaanKabar(id: id, label: label, keterangan: keterangan, jenis: JenisPertanyaan.pilihan, wajib: wajib, opsi: opsiSkala5);

/// Pilihan tunggal Ya/Mungkin/Tidak.
PertanyaanKabar _yaMungkinTidak(String id, String label, {String keterangan = '', bool wajib = true}) =>
    PertanyaanKabar(id: id, label: label, keterangan: keterangan, jenis: JenisPertanyaan.pilihan, wajib: wajib, opsi: opsiYaMungkinTidak);

/// Isian teks bebas, bawaannya tidak wajib.
PertanyaanKabar _teks(String id, String label, {String keterangan = '', int maks = 1000, bool wajib = false}) =>
    PertanyaanKabar(id: id, label: label, keterangan: keterangan, jenis: JenisPertanyaan.teks, wajib: wajib, maks: maks);

// ---------------------------------------------------------------------------------------------
// Templat

const String _penutupSertifikat = 'Sertifikat program bisa dibuka setelah survei ini diisi.';

final _pesertaBimbel = TemplatSurvei(
  nama: 'Survei peserta bimbel',
  ringkas: 'Penilaian peserta tentang materi, tentor, fasilitator, jadwal, tryout, dan portal.',
  jenisProgram: JenisProgram.bimbel,
  judul: 'Survei kepuasan peserta bimbel',
  isi:
      'Terima kasih sudah belajar bersama Kertas Kosong sampai sejauh ini. Ceritakan pengalamanmu supaya bimbel '
      'angkatan berikutnya bisa lebih baik.\n'
      '\n'
      '- Isinya singkat, sekitar **3 menit**.\n'
      '- Untuk penilaian, pilih **1** (sangat kurang) sampai **5** (sangat baik).\n'
      '- Jawab sejujurnya. Jawabanmu hanya dibaca panitia.\n'
      '\n'
      '$_penutupSertifikat',
  peran: [Kontrak.peranPeserta],
  pertanyaan: [
    _skala('puas', 'Secara keseluruhan, bagaimana pengalamanmu ikut bimbel ini?'),
    _skala('materi', 'Bagaimana kejelasan materi yang diajarkan?', keterangan: 'Apakah materinya mudah dipahami.'),
    _skala('tentor', 'Bagaimana cara tentor menjelaskan materi?'),
    _skala('fasil', 'Bagaimana bantuan fasilitator dalam menjaga kelas tetap lancar?', keterangan: 'Misalnya absen, pengingat, dan tautan Meet.'),
    _skala('jadwal', 'Bagaimana kecocokan jadwal dan durasi kelas?'),
    _skala('tryout', 'Bagaimana manfaat tryout untuk persiapan UTBK-mu?'),
    _skala('portal', 'Bagaimana kemudahan memakai portal Kertas Kosong?', keterangan: 'Absen, jadwal, rekaman, tryout, dan kabar.'),
    _yaMungkinTidak('rekomen', 'Apakah kamu akan merekomendasikan bimbel ini ke teman?'),
    _teks('bantu', 'Apa yang paling membantumu selama bimbel?'),
    _teks('saran', 'Apa saran perbaikanmu untuk bimbel berikutnya?'),
  ],
);

final _timPengajar = TemplatSurvei(
  nama: 'Survei tim pengajar bimbel',
  ringkas: 'Masukan tentor dan fasilitator tentang koordinasi, jadwal, dukungan, dan beban kerja.',
  jenisProgram: JenisProgram.bimbel,
  judul: 'Survei tim pengajar bimbel',
  isi:
      'Terima kasih sudah mengajar dan mendampingi peserta bersama Kertas Kosong. Masukanmu membantu panitia memperbaiki '
      'cara kerja untuk angkatan berikutnya.\n'
      '\n'
      '- Isinya singkat, sekitar **3 menit**.\n'
      '- Untuk penilaian, pilih **1** (sangat kurang) sampai **5** (sangat baik).\n'
      '- Tulis saja apa adanya, termasuk hal yang kurang berjalan baik.\n'
      '\n'
      '$_penutupSertifikat',
  peran: [Kontrak.peranTentor, Kontrak.peranFasilitator],
  pertanyaan: [
    _skala('puas', 'Secara keseluruhan, bagaimana pengalamanmu bergabung di tim pengajar?'),
    _skala('koord', 'Bagaimana koordinasi dan komunikasi dengan panitia?'),
    _skala('jadwal', 'Bagaimana kejelasan jadwal dan pembagian tugas?'),
    _skala(
      'dukungan',
      'Bagaimana dukungan materi dan fasilitas mengajar dari panitia?',
      keterangan: 'Misalnya bahan ajar, bank soal, tautan Meet, dan portal.',
    ),
    _skala('beban', 'Bagaimana kewajaran beban kerjamu selama program?'),
    _yaMungkinTidak('lagi', 'Apakah kamu ingin bergabung lagi di program berikutnya?'),
    _teks('saran', 'Apa saran perbaikanmu untuk panitia?'),
  ],
);

final _seminar = TemplatSurvei(
  nama: 'Survei seminar',
  ringkas: 'Penilaian peserta tentang materi, pembicara, waktu, dan teknis acara.',
  jenisProgram: JenisProgram.seminar,
  judul: 'Survei kepuasan peserta seminar',
  isi:
      'Terima kasih sudah hadir di seminar Kertas Kosong. Bantu kami menyiapkan seminar berikutnya dengan mengisi survei '
      'singkat ini.\n'
      '\n'
      '- Isinya singkat, sekitar **2 menit**.\n'
      '- Untuk penilaian, pilih **1** (sangat kurang) sampai **5** (sangat baik).\n'
      '- Jawab sejujurnya. Jawabanmu hanya dibaca panitia.\n'
      '\n'
      '$_penutupSertifikat',
  peran: [Kontrak.peranPeserta],
  pertanyaan: [
    _skala('puas', 'Secara keseluruhan, bagaimana seminar ini menurutmu?'),
    _skala('materi', 'Bagaimana relevansi materi dengan kebutuhanmu?'),
    _skala('pembicara', 'Bagaimana cara pembicara menyampaikan materi?', keterangan: 'Apakah menarik, jelas, dan mudah diikuti.'),
    _skala('waktu', 'Bagaimana kecocokan durasi dan waktu acara?'),
    _skala('teknis', 'Bagaimana kelancaran teknis acara?', keterangan: 'Misalnya pendaftaran, absen, suara, dan tampilan.'),
    _yaMungkinTidak('rekomen', 'Apakah kamu akan merekomendasikan seminar Kertas Kosong ke teman?'),
    _teks('saran', 'Apa saran atau topik yang kamu harapkan untuk seminar berikutnya?'),
  ],
);
