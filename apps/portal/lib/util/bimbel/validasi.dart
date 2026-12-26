import '../../data/bimbel/kontrak.dart';

/// Validasi form program bimbel. Padanan Dart dari pembantu di `skema.ts` (`normalNoHpSkema`, `hitungKarakter`,
/// `abstrakValid`, `normalKodeEnamDigit`, `bentukMasukanKodeValid`, `namaTampil`).
/// Semua fungsi murni. Fungsi `pesan...` mengembalikan null bila sah, atau pesan galat pendek untuk `validator` form.
/// Acuan perilaku: `functions/test/fixtures/bimbel/vektor-validasi.json`. Server tetap memeriksa ulang.

// Himpunan spasi JS (`\s` ECMAScript) ditulis eksplisit supaya hasilnya sama persis dengan TypeScript,
// tidak bergantung pada definisi `\s` mesin regex atau `String.trim` Dart (yang juga memangkas U+0085).
const String _spasi = r'\t\n\v\f\r    -     　﻿';

// Penanda arah tulisan, spasi tanpa lebar, dan tanda hubung lunak: tidak terlihat, tetapi ikut tersalin dari kontak dan situs web.
const String _takTampak = r'\u00AD\u200B-\u200F\u202A-\u202E\u2060-\u2069';
const String _tandaHubung = r'\u2010-\u2015\u2212\uFE58\uFE63\uFF0D';

// Yang dipangkas dari tepi teks panjang: juga karakter kendali dan huruf pengisi kosong (mis. U+3164).
const String _kosong = '$_spasi$_takTampak' r'\u0000-\u0008\u000E-\u001F\u007F-\u009F\u115F\u1160\u3164\uFFA0';

final RegExp _pembuangNoHp = RegExp('[$_spasi().$_tandaHubung$_takTampak-]');
final RegExp _tepiKosong = RegExp('^[$_kosong]+|[$_kosong]+\$');
final RegExp _tepiSpasi = RegExp('^[$_spasi]+|[$_spasi]+\$');
final RegExp _spasiRuas = RegExp('[$_spasi]+');
final RegExp _pembuangKode = RegExp('[$_spasi-]');
final RegExp _noHp = RegExp(Kontrak.polaNoHp);
final RegExp _kode = RegExp(Kontrak.polaKode);
final RegExp _token = RegExp(Kontrak.polaToken);

/// Teks pendek seperti server (`rapi`): pangkas tepi dan gabungkan spasi. Bukan teks dibaca kosong.
String rapiTeks(Object? v) => v is String ? v.replaceAll(_tepiSpasi, '').replaceAll(_spasiRuas, ' ') : '';

/// Buang spasi, titik, kurung, semua tanda hubung, dan karakter tak terlihat dari nomor telepon. Himpunannya sama dengan
/// `RE_PEMISAH_HP` di skema.ts.
String buangPemisahNoHp(String v) => v.replaceAll(_pembuangNoHp, '');

/// Normalkan nomor HP Indonesia ke `08xxxxxxxxxx`; null bila tidak sah atau bukan teks.
/// `+62`/`62` di awal menjadi `0`; pemisahnya dibuang ([buangPemisahNoHp]).
String? normalNoHp(Object? v) {
  if (v is! String) return null;
  var n = buangPemisahNoHp(v);
  if (n.startsWith('+62')) {
    n = '0${n.substring(3)}';
  } else if (n.startsWith('62')) {
    n = '0${n.substring(2)}';
  }
  return _noHp.hasMatch(n) ? n : null;
}

/// `\r\n` menjadi `\n`, tepi dipangkas termasuk karakter yang tidak terlihat. Yang di tengah tetap: spasi TIDAK digabung, dan
/// U+200D adalah bagian emoji gabungan.
String normalTeksPanjang(String v) => v.replaceAll('\r\n', '\n').replaceAll(_tepiKosong, '');

/// Jumlah karakter = panjang UTF-16 (`String.length`, sama dengan `.length` JS; emoji dihitung 2)
/// setelah [normalTeksPanjang]. Dipakai untuk jawaban teks panjang dan abstrak.
int hitungKarakterTeks(String v) => normalTeksPanjang(v).length;

/// Kode 6 digit setelah membuang spasi dan strip; null bila bentuk salah atau bukan teks.
String? normalKodeEnamDigit(Object? v) {
  if (v is! String) return null;
  final k = v.replaceAll(_pembuangKode, '');
  return _kode.hasMatch(k) ? k : null;
}

/// Bentuk masukan `absen`: tepat satu dari `token` (16 karakter aman) atau `kode` (6 digit). Nilai null dianggap tidak ada.
bool bentukMasukanKodeValid({Object? token, Object? kode}) {
  final adaToken = token != null;
  final adaKode = kode != null;
  if (adaToken == adaKode) return false;
  if (adaToken) return token is String && _token.hasMatch(token);
  return normalKodeEnamDigit(kode) != null;
}

/// Nama tampil publik. `singkat` (bawaan; mode tak dikenal juga): nama depan + inisial kata kedua
/// ("Siti Aminah" menjadi "Siti A."); `lengkap`: semua kata dengan spasi tunggal.
///
/// Beda dengan TypeScript: Dart tidak punya normalisasi Unicode NFC di pustaka inti, jadi huruf yang ditulis
/// terurai (huruf + tanda gabung) tidak digabung dulu. Dampaknya hanya pada inisial nama dengan aksen terurai.
String namaTampil(String nama, String mode) {
  final kata = nama.replaceAll(_tepiSpasi, '').split(_spasiRuas).where((k) => k.isNotEmpty).toList();
  if (kata.isEmpty) return '';
  if (mode == 'lengkap' || kata.length == 1) return kata.join(' ');
  final inisial = String.fromCharCode(kata[1].runes.first).toUpperCase();
  return '${kata.first} $inisial.';
}

// ---------------------------------------------------------------------------------------------
// Batas dan pesan form
// ---------------------------------------------------------------------------------------------

/// Abstrak: 100..1500 karakter (setelah normalisasi). Null bila sah.
String? pesanAbstrak(String? v) {
  final n = hitungKarakterTeks(v ?? '');
  if (n < Kontrak.batasAbstrakMin) return 'Abstrak minimal ${Kontrak.batasAbstrakMin} karakter.';
  if (n > Kontrak.batasAbstrakMaks) return 'Abstrak maksimal ${Kontrak.batasAbstrakMaks} karakter.';
  return null;
}

/// Kode absen 6 digit yang diketik peserta (spasi dan strip diabaikan). Null bila sah.
String? pesanKodeAbsen(String? v) {
  if ((v ?? '').trim().isEmpty) return 'Kode belum diisi.';
  return normalKodeEnamDigit(v) == null ? 'Kode harus 6 digit.' : null;
}
