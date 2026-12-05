import '../data/bimbel/kontrak.dart';
import '../data/bimbel/model_program.dart' show Fase;
import '../data/model.dart' show Minat;
import '../util/bimbel/validasi.dart';

/// Validasi data akun (`pengguna/{uid}`) yang dipakai bersama halaman Profil (tempat data ini diubah) dan formulir
/// pendaftaran (yang hanya menampilkannya dan menolak mengirim bila belum lengkap atau tidak sah). Pesan galat sama dengan
/// server (`functions/src/pendaftaran.ts`, `validasi.dart`). Semua fungsi murni; null berarti sah.
///
/// Fungsi di sini menilai satu nilai. Wajib atau tidaknya ditentukan pemanggil: Profil membiarkan kolom pelengkap kosong,
/// formulir pendaftaran menolak kolom yang kosong dengan pesan "... belum diisi di profil.".

/// Satu kolom data akun beserta labelnya. Label yang sama tampil di Profil dan di kartu "Data dari akun" formulir.
enum KolomAkun {
  nama('Nama lengkap'),
  noHp('Nomor HP/WhatsApp'),
  alamat('Alamat lengkap'),
  kota('Kota/kabupaten'),
  sekolah('Asal sekolah'),
  kelas('Kelas'),
  minat('Minat jurusan dan kampus'),
  tanggalLahir('Tanggal lahir'),
  eligibleSnbp('Status eligible SNBP'),
  nomorSnbp('Nomor pendaftaran SNBP'),
  namaWali('Nama orang tua atau wali'),
  hpWali('Nomor HP orang tua atau wali'),
  hubunganWali('Hubungan wali dengan kamu');

  const KolomAkun(this.label);

  final String label;

  /// Pesan formulir pendaftaran untuk kolom wajib yang kosong.
  String get belumDiisi => '$label belum diisi di profil.';
}

/// Nilai `eligibleSnbp` yang sah beserta labelnya.
const Map<String, String> labelEligibleSnbp = {'ya': 'Ya, saya eligible SNBP', 'tidak': 'Tidak eligible', 'belumTahu': 'Belum tahu'};

String? _wajib(String v, String pesan) => v.trim().isEmpty ? pesan : null;

String? cekNama(String v) => _wajib(v, 'Nama wajib diisi.');

/// Nomor HP setelah dinormalkan seperti server (`08xxxxxxxxxx`).
String? cekNoHp(String v) => pesanNoHp(v);

/// Alamat: bimbel minimal [Kontrak.batasAlamatMin] karakter; [seminar] (pendaftaran seminar) minimal
/// [Kontrak.batasAlamatSeminarMin].
String? cekAlamat(String v, {bool seminar = false}) => pesanAlamat(v, seminar: seminar);

String? cekKota(String v) => _wajib(v, 'Kota wajib diisi.');

String? cekSekolah(String v) => _wajib(v, 'Asal sekolah wajib diisi.');

String? cekKelas(String v) => _wajib(v, 'Kelas wajib diisi.');

bool _minatTerisi(Minat m) => m.kampus.trim().isNotEmpty || m.jurusan.trim().isNotEmpty;

/// Daftar minat: minimal satu pilihan, dan tiap pilihan berisi jurusan dan kampus.
String? cekMinat(List<Minat> daftar) {
  final isi = daftar.where(_minatTerisi).toList();
  if (isi.isEmpty) return 'Isi minimal satu pilihan jurusan dan kampus.';
  if (isi.any((m) => m.kampus.trim().isEmpty || m.jurusan.trim().isEmpty)) return 'Setiap pilihan harus berisi jurusan dan kampus.';
  return null;
}

/// Kampus satu baris minat. [wajib] untuk baris yang tidak boleh kosong; baris lain boleh kosong tetapi tidak boleh
/// setengah terisi.
String? cekMinatKampus(String kampus, String jurusan, {bool wajib = false}) {
  if (wajib && kampus.trim().isEmpty) return 'Kampus wajib diisi.';
  if (jurusan.trim().isNotEmpty && kampus.trim().isEmpty) return 'Isi kampusnya.';
  return null;
}

/// Jurusan satu baris minat; aturannya sama dengan [cekMinatKampus].
String? cekMinatJurusan(String kampus, String jurusan, {bool wajib = false}) {
  if (wajib && jurusan.trim().isEmpty) return 'Jurusan wajib diisi.';
  if (kampus.trim().isNotEmpty && jurusan.trim().isEmpty) return 'Isi jurusannya.';
  return null;
}

/// Usia pada [sekarang] menurut tanggal UTC, sama dengan server (A-66: tanggal UTC selalu sama atau lebih ketat daripada
/// WIB). Null bila [tanggalLahir] kosong atau bukan tanggal kalender sah (`YYYY-MM-DD`).
int? usiaPada(String tanggalLahir, DateTime sekarang) {
  final t = Fase.tanggal(tanggalLahir);
  if (t == null) return null;
  final s = sekarang.toUtc();
  final belum = s.month < t.month || (s.month == t.month && s.day < t.day);
  return s.year - t.year - (belum ? 1 : 0);
}

/// Tanggal lahir `YYYY-MM-DD` yang sah, dengan selisih tahun terhadap [sekarang] (UTC) antara
/// [Kontrak.batasUsiaPesertaMin] dan [Kontrak.batasUsiaPesertaMaks], sama dengan `tanggalLahirValid` di server.
String? cekTanggalLahir(String v, DateTime sekarang) {
  if (v.isEmpty) return 'Tanggal lahir wajib diisi.';
  if (Fase.tanggal(v) == null) return 'Tanggal lahir tidak valid.';
  final selisihTahun = sekarang.toUtc().year - int.parse(v.substring(0, 4));
  if (selisihTahun < Kontrak.batasUsiaPesertaMin || selisihTahun > Kontrak.batasUsiaPesertaMaks) return 'Tanggal lahir tidak valid.';
  return null;
}

String? cekEligible(String v) => labelEligibleSnbp.containsKey(v) ? null : 'Pilih status eligible SNBP sekolahmu.';

/// Nomor pendaftaran SNBP, hanya diperiksa bila [eligible] `ya`. Spasi diabaikan.
String? cekNomorSnbp(String eligible, String nomor) {
  if (eligible != 'ya') return null;
  return RegExp(r'^[0-9A-Za-z-]{5,30}$').hasMatch(normalNomorSnbp(nomor)) ? null : 'Isi nomor pendaftaran SNBP (5-30 karakter angka/huruf).';
}

/// Nomor SNBP tanpa spasi, bentuk yang dikirim dan disimpan.
String normalNomorSnbp(String nomor) => nomor.replaceAll(RegExp(r'\s'), '');

/// Nama orang tua atau wali. [wajib] untuk peserta bimbel di bawah 18 tahun; di Profil tidak wajib.
String? cekNamaWali(String v, {bool wajib = true}) => wajib ? _wajib(v, 'Nama orang tua atau wali wajib diisi untuk peserta di bawah 18 tahun.') : null;

/// Nomor HP orang tua atau wali. Bila tidak [wajib], kosong boleh tetapi yang terisi harus sah.
String? cekHpWali(String v, {bool wajib = true}) {
  if (!wajib && v.trim().isEmpty) return null;
  return normalNoHp(v) == null ? 'Nomor HP orang tua atau wali tidak valid. Gunakan format 08xxxxxxxxxx.' : null;
}

/// Hubungan wali dengan peserta, paling panjang [Kontrak.batasWaliHubunganMaks] karakter.
String? cekHubunganWali(String v, {bool wajib = true}) {
  final h = v.trim();
  if (h.isEmpty) return wajib ? 'Hubungan dengan peserta wajib diisi.' : null;
  if (h.length > Kontrak.batasWaliHubunganMaks) return 'Hubungan wali terlalu panjang (maksimal ${Kontrak.batasWaliHubunganMaks} karakter).';
  return null;
}

/// Nomor HP dalam bentuk yang dikirim dan disimpan: dinormalkan bila sah, selain itu apa adanya (dipangkas).
String bentukNoHp(String v) => normalNoHp(v) ?? v.trim();
