import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pendengar JS (`.toJS`) harus mengembalikan void. Penutup `async` mengembalikan Future dan membuat dart2js gagal
/// ('Function converted via toJS contains invalid types'), yang tidak terlihat oleh flutter test maupun flutter analyze.
/// Tes ini memindai berkas `*_web.dart` supaya kesalahan itu tertangkap tanpa membangun web.
void main() {
  test('berkas *_web.dart tidak memberikan penutup async ke .toJS', () {
    final berkas = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('_web.dart'))
        .toList();
    expect(berkas, isNotEmpty);
    final masalah = <String>[];
    for (final f in berkas) {
      final isi = f.readAsStringSync();
      for (final m in RegExp(r'\.toJS\b').allMatches(isi)) {
        final sebelum = isi.substring(0, m.start);
        final awal = sebelum.lastIndexOf('((');
        if (awal < 0) continue;
        final penutup = sebelum.substring(awal);
        // Hanya kepala penutup (sampai kurung kurawal pembuka pertama) yang menentukan async.
        final kepala = penutup.contains('{') ? penutup.substring(0, penutup.indexOf('{')) : penutup;
        if (RegExp(r'\basync\b').hasMatch(kepala)) masalah.add('${f.path}: ${kepala.trim()}');
      }
    }
    expect(masalah, isEmpty, reason: 'Pendengar JS tidak boleh async; jalankan pekerjaan async lewat unawaited(...).');
  });

  // Safari di iPhone baru membaca berkasnya sesudah pengguna menyetujui unduhannya; alamat yang langsung dicabut tidak mengunduh apa pun (r5-26).
  test('alamat blob dicabut belakangan, tidak langsung sesudah diklik', () {
    final cabut = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('_web.dart'))) {
      if (!f.readAsStringSync().contains('..download = ')) continue;
      for (final (i, b) in f.readAsLinesSync().indexed) {
        if (b.contains('revokeObjectURL')) cabut.add('${f.path}:${i + 1}: ${b.trim()}');
      }
    }
    expect(cabut, isNotEmpty);
    expect(cabut.where((b) => !b.contains('Timer(')), isEmpty);
  });
}
