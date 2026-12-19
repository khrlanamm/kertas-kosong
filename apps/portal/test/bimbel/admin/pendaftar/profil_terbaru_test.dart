import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/bagian_detail.dart';

import 'bantu_seleksi.dart';

// Profil terbaru di panel pendaftar (A-181): hanya kolom yang berubah sejak mendaftar, dengan nilai terbaru.

void main() {
  setUpAll(() => initializeDateFormatting('id'));
  final d = buatPeserta('p1');
  final sama = Map<String, Object?>.of(d.data.isiProfil);

  test('tanpa perubahan: satu baris keterangan', () {
    final b = bagianProfilTerbaru(d, sama, emailTerbaru: d.email)!;
    expect(b.judul, 'Profil terbaru');
    expect(b.baris.single.isi, 'Sama dengan profil saat mendaftar.');
  });

  test('nomor WhatsApp, sekolah, dan email yang berubah ditandai dan berisi nilai terbaru', () {
    final b = bagianProfilTerbaru(d, {...sama, 'noHp': '089900001111', 'sekolah': 'SMA Baru'}, emailTerbaru: 'baru@contoh.id')!;
    final peta = {for (final r in b.baris) r.label: r.isi};
    expect(peta, {'Email (diubah)': 'baru@contoh.id', 'Nomor WhatsApp (diubah)': '089900001111', 'Sekolah (diubah)': 'SMA Baru'});
  });

  test('akun sudah tidak ada: tidak ada bagian', () {
    expect(bagianProfilTerbaru(d, null), isNull);
  });
}
