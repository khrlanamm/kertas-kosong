// Tautan pendaftaran yang dibuka orang sebelum akunnya siap. Fungsi murni, seperti `tentukan_redirect.dart`: halaman gerbang
// memakainya untuk menunjukkan langkah menuju formulir, bukan layar masuk generik.

import 'alamat_program.dart';
import 'tentukan_redirect.dart' show layak;

/// Keterangan satu tautan pendaftaran.
class TujuanDaftar {
  const TujuanDaftar({required this.judul, this.langkahAkhir = 'Isi formulir', this.masukDulu = false});

  final String judul;

  /// Nama langkah ketiga, sesudah akun dan profil.
  final String langkahAkhir;

  /// Halaman masuk terbuka di mode Masuk, bukan Daftar: yang memindai QR absen seminar biasanya sudah mendaftar, dan kodenya
  /// berganti tiap menit.
  final bool masukDulu;
}

const Set<String> _peran = {'peserta', 'tentor', 'fasilitator'};

final RegExp _alamatTetap = RegExp(r'^(seminar|bimbel)-ayo-kuliah-(\d{4})$');

/// Nama program dari alamat tetapnya, mis. "Seminar Ayo Kuliah 2027" dari `seminar-ayo-kuliah-2027`; null untuk program lain.
/// Data program baru bisa dibaca sesudah masuk, jadi sebelum itu namanya diambil dari alamat.
String? _namaProgram(String id) {
  final m = _alamatTetap.firstMatch(alamatProgramDariId(id));
  if (m == null) return null;
  return '${m[1] == 'seminar' ? 'Seminar' : 'Bimbel'} Ayo Kuliah ${m[2]}';
}

List<String> _segmen(Uri uri) => [for (final s in uri.pathSegments) if (s.isNotEmpty) s];

/// [ke] sebagai tautan pendaftaran, atau null bila bukan (atau tidak aman dipakai sebagai tujuan kembali).
///
/// Bentuknya: formulir (`/program/:id/daftar/:peran`), tombol di website (`/daftar/:peran`), halaman program yang tautannya
/// dibagikan untuk seminar (`/program/:id`), dan absen seminar (`/absen?p` tanpa `s`; `s` berarti pertemuan bimbel, yang
/// orangnya sudah punya akun).
TujuanDaftar? tujuanDaftar(String? ke) {
  if (!layak(ke)) return null;
  final uri = Uri.parse(ke!);
  return switch (_segmen(uri)) {
    ['program', final id, 'daftar', final p] when _peran.contains(p) =>
      TujuanDaftar(judul: ['Daftar sebagai $p', ?_namaProgram(id)].join(' ')),
    ['daftar', final p] when _peran.contains(p) => TujuanDaftar(judul: 'Daftar sebagai $p'),
    ['program', final id] => TujuanDaftar(judul: 'Daftar ${_namaProgram(id) ?? 'program'}'),
    ['absen'] when (uri.queryParameters['p'] ?? '').isNotEmpty && !uri.queryParameters.containsKey('s') =>
      const TujuanDaftar(judul: 'Absen seminar', langkahAkhir: 'Absen', masukDulu: true),
    _ => null,
  };
}

/// [ke] menuju halaman absen, seminar maupun kelas. Kelas bukan [tujuanDaftar], tetapi orangnya tetap perlu membaca bahwa
/// sesudah masuk ia kembali ke absennya.
bool tujuanAbsen(String? ke) => layak(ke) && _segmen(Uri.parse(ke!)).join('/') == 'absen';

/// Alamat lengkap yang dibawa email verifikasi supaya tombol "Lanjutkan" kembali ke pendaftaran. Null bila [ke] bukan tautan
/// pendaftaran atau [basis] bukan halaman web. Token QR (`k`) tidak ikut, karena alamat ini tersimpan di email.
String? urlLanjut(String? ke, Uri basis) {
  if (tujuanDaftar(ke) == null || !(basis.scheme == 'https' || basis.scheme == 'http')) return null;
  var tujuan = Uri.parse(ke!);
  if (tujuan.queryParameters.containsKey('k')) {
    tujuan = tujuan.replace(queryParameters: {...tujuan.queryParameters}..remove('k'));
  }
  return '${basis.origin}$tujuan';
}
