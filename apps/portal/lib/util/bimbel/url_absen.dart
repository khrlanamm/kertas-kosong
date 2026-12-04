import 'dart:convert';

import '../../data/bimbel/kontrak.dart';

/// URL kode QR absen (kontrak bagian 9): `{origin}/absen?p={programId}&s={pertemuanId}&k={token}`. Absen seminar tanpa
/// `s`: `{origin}/absen?p={programId}&k={token}`. Tanpa `k`, halaman absen meminta kode 6 digit. Semua fungsi murni.

final RegExp _idProgram = RegExp(Kontrak.polaIdDokumenAman);
final RegExp _idPertemuan = RegExp(Kontrak.polaIdPertemuan);
final RegExp _token = RegExp(Kontrak.polaToken);

/// Panjang URL (byte UTF-8) terbesar yang muat di QR versi 6 level koreksi M (mode byte: 106 byte).
/// Di atas ini kode QR membesar dan sulit dipindai dari layar proyektor; layar QR sebaiknya menolak atau
/// memperingatkan (lihat [urlAbsenMuatQr]). URL tipikal (origin pendek, id program 20 karakter) sekitar 90 byte.
const int batasUrlQrByte = 106;

/// Jalur halaman absen.
const String jalurAbsen = '/absen';

/// Hasil penguraian: bidang yang hilang atau berbentuk salah bernilai null (tidak pernah diperbaiki diam-diam).
typedef UrlAbsenUrai = ({String? programId, String? pertemuanId, String? token});

/// Origin yang sah: `https://host[:port]` atau `http://localhost`/`127.0.0.1` untuk pengembangan; tanpa jalur,
/// query, fragmen, atau kredensial. Garis miring penutup dibuang. Mengembalikan null bila tidak sah.
String? normalOrigin(String origin) {
  var o = origin.trim();
  while (o.endsWith('/')) {
    o = o.substring(0, o.length - 1);
  }
  final u = Uri.tryParse(o);
  if (u == null || !u.hasAuthority || u.host.isEmpty || u.userInfo.isNotEmpty) return null;
  if (u.hasQuery || u.hasFragment || u.path.isNotEmpty) return null;
  final lokal = u.host == 'localhost' || u.host == '127.0.0.1';
  if (u.scheme != 'https' && !(u.scheme == 'http' && lokal)) return null;
  return o;
}

/// Bangun URL absen. [pertemuanId] null: URL absen seminar (tanpa `s`). Melempar [ArgumentError] bila origin, id, atau
/// token berbentuk salah (id dan token sudah hanya berisi karakter aman URL, jadi tidak perlu di-encode).
String buatUrlAbsen({required String origin, required String programId, String? pertemuanId, required String token}) {
  final o = normalOrigin(origin);
  if (o == null) throw ArgumentError.value(origin, 'origin', 'Origin tidak sah.');
  if (!_idProgram.hasMatch(programId)) throw ArgumentError.value(programId, 'programId', 'Id program tidak sah.');
  if (pertemuanId != null && !_idPertemuan.hasMatch(pertemuanId)) {
    throw ArgumentError.value(pertemuanId, 'pertemuanId', 'Id pertemuan tidak sah.');
  }
  if (!_token.hasMatch(token)) throw ArgumentError.value('(disembunyikan)', 'token', 'Token tidak sah.');
  final s = pertemuanId == null ? '' : '&s=$pertemuanId';
  return '$o$jalurAbsen?p=$programId$s&k=$token';
}

/// Apakah [url] cukup pendek untuk kode QR yang nyaman dipindai ([batasUrlQrByte]).
bool urlAbsenMuatQr(String url) => utf8.encode(url).length <= batasUrlQrByte;

String? _satu(Map<String, List<String>> q, String kunci, RegExp pola, int maks) {
  final nilai = q[kunci];
  // Parameter ganda (`?p=a&p=b`) ambigu: tolak, jangan pilih salah satu.
  if (nilai == null || nilai.length != 1) return null;
  final v = nilai.first;
  if (v.length > maks || !pola.hasMatch(v)) return null;
  return v;
}

/// Uraikan URL absen. Menolak (null per bidang) id atau token berbentuk salah, huruf aneh, atau terlalu panjang,
/// serta parameter ganda. `pertemuanId` null juga berarti URL seminar (tanpa `s`): penguraian ini tidak membedakan `s`
/// yang hilang dari `s` yang berbentuk salah. Query dibaca dari query URL; bila kosong dan fragmen berbentuk `/absen?...`
/// (strategi URL berbasis hash), dari fragmen. Jalur tidak diperiksa di sini (router yang memilih halaman).
UrlAbsenUrai uraiUrlAbsen(Uri uri) {
  Map<String, List<String>> q;
  try {
    q = uri.queryParametersAll;
    if (q.isEmpty && uri.fragment.contains('?')) {
      q = Uri.parse(uri.fragment.substring(uri.fragment.indexOf('?'))).queryParametersAll;
    }
  } on FormatException {
    q = const {};
  } on ArgumentError {
    q = const {};
  }
  return (
    programId: _satu(q, 'p', _idProgram, Kontrak.batasIdDokumenMaks),
    pertemuanId: _satu(q, 's', _idPertemuan, Kontrak.batasIdKelasMaks + Kontrak.batasIdMapelMaks + 5),
    token: _satu(q, 'k', _token, Kontrak.batasTokenPanjang),
  );
}
