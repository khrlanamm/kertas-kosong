import '../../data/bimbel/kontrak.dart';

/// Validasi form program bimbel. Padanan Dart dari pembantu di `skema.ts` (`normalNoHpSkema`, `hitungKarakter`,
/// `suratMotivasiValid`, `abstrakValid`, `normalKodeEnamDigit`, `bentukMasukanKodeValid`, `namaTampil`).
/// Semua fungsi murni. Fungsi `pesan...` mengembalikan null bila sah, atau pesan galat pendek untuk `validator` form.
/// Acuan perilaku: `functions/test/fixtures/bimbel/vektor-validasi.json`. Server tetap memeriksa ulang.

// Himpunan spasi JS (`\s` ECMAScript) ditulis eksplisit supaya hasilnya sama persis dengan TypeScript,
// tidak bergantung pada definisi `\s` mesin regex atau `String.trim` Dart (yang juga memangkas U+0085).
const String _spasi = r'\t\n\v\f\r    -     　﻿';

final RegExp _pembuangNoHp = RegExp('[$_spasi().-]');
final RegExp _tepiSpasi = RegExp('^[$_spasi]+|[$_spasi]+\$');
final RegExp _spasiRuas = RegExp('[$_spasi]+');
final RegExp _pembuangKode = RegExp('[$_spasi-]');
final RegExp _noHp = RegExp(Kontrak.polaNoHp);
final RegExp _kode = RegExp(Kontrak.polaKode);
final RegExp _token = RegExp(Kontrak.polaToken);
final RegExp _angkatan = RegExp(Kontrak.polaAngkatan);

/// Normalkan nomor HP Indonesia ke `08xxxxxxxxxx`; null bila tidak sah atau bukan teks.
/// `+62`/`62` di awal menjadi `0`; spasi, kurung, titik, dan strip dibuang.
String? normalNoHp(Object? v) {
  if (v is! String) return null;
  var n = v.replaceAll(_pembuangNoHp, '');
  if (n.startsWith('+62')) {
    n = '0${n.substring(3)}';
  } else if (n.startsWith('62')) {
    n = '0${n.substring(2)}';
  }
  return _noHp.hasMatch(n) ? n : null;
}

/// `\r\n` menjadi `\n`, tepi dipangkas, spasi di tengah TIDAK digabung.
String normalTeksPanjang(String v) => v.replaceAll('\r\n', '\n').replaceAll(_tepiSpasi, '');

/// Jumlah karakter = panjang UTF-16 (`String.length`, sama dengan `.length` JS; emoji dihitung 2)
/// setelah [normalTeksPanjang]. Dipakai untuk surat motivasi dan abstrak.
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

/// Surat motivasi: 100..3000 karakter (setelah normalisasi). Null bila sah.
String? pesanSuratMotivasi(String? v) {
  final n = hitungKarakterTeks(v ?? '');
  if (n < Kontrak.batasSuratMotivasiMin) return 'Surat motivasi minimal ${Kontrak.batasSuratMotivasiMin} karakter.';
  if (n > Kontrak.batasSuratMotivasiMaks) return 'Surat motivasi maksimal ${Kontrak.batasSuratMotivasiMaks} karakter.';
  return null;
}

/// Abstrak: 100..1500 karakter (setelah normalisasi). Null bila sah.
String? pesanAbstrak(String? v) {
  final n = hitungKarakterTeks(v ?? '');
  if (n < Kontrak.batasAbstrakMin) return 'Abstrak minimal ${Kontrak.batasAbstrakMin} karakter.';
  if (n > Kontrak.batasAbstrakMaks) return 'Abstrak maksimal ${Kontrak.batasAbstrakMaks} karakter.';
  return null;
}

/// Alamat: bimbel 10..300 karakter; [seminar] (pendaftaran seminar lama) minimal 5. Panjang dihitung setelah dipangkas.
String? pesanAlamat(String? v, {bool seminar = false}) {
  final n = normalTeksPanjang(v ?? '').length;
  final min = seminar ? Kontrak.batasAlamatSeminarMin : Kontrak.batasAlamatMin;
  if (n < min) return 'Alamat minimal $min karakter.';
  if (n > Kontrak.batasAlamatMaks) return 'Alamat maksimal ${Kontrak.batasAlamatMaks} karakter.';
  return null;
}

/// Nomor HP (setelah normalisasi `^08\d{7,12}$`). Null bila sah.
String? pesanNoHp(String? v) => normalNoHp(v) == null ? 'Nomor HP tidak valid.' : null;

/// Angkatan: tepat 4 digit (`^\d{4}$`), tanpa spasi. Null bila sah.
String? pesanAngkatan(String? v) => _angkatan.hasMatch(v ?? '') ? null : 'Angkatan harus 4 digit, misalnya 2022.';

/// Kode absen 6 digit yang diketik peserta (spasi dan strip diabaikan). Null bila sah.
String? pesanKodeAbsen(String? v) => normalKodeEnamDigit(v) == null ? 'Kode harus 6 digit.' : null;
