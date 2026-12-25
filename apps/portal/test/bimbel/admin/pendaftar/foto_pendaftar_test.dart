import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import 'package:portal/halaman/bimbel/admin/kabar/hasil_kabar.dart' show pengunduhByteProvider;
import 'package:portal/halaman/bimbel/admin/pendaftar/foto_pendaftar.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart' show GalatBimbel;

import '../../bantu/fake_fungsi_bimbel.dart';
import 'bantu_seleksi.dart' show pngKecilBase64;

// Tombol "Unduh foto" di panel pendaftar: muncul setelah foto tampil, mengunduh byte asli dengan nama dari nama pendaftar,
// dan pesan ramah bila unduhan gagal.

typedef _Unduhan = ({String nama, Uint8List data, String mime});

Future<List<_Unduhan>> _pasang(WidgetTester tester, {Object? galatUnduh, String tipe = 'image/png', FakeFungsiBimbel? fungsiFoto}) async {
  final fungsi = fungsiFoto ?? (FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, {'tipe': tipe, 'base64': pngKecilBase64}));
  final unduhan = <_Unduhan>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        fungsiBimbelProvider.overrideWithValue(fungsi),
        pengunduhByteProvider.overrideWithValue((nama, data, {mime = 'application/octet-stream'}) async {
          final g = galatUnduh;
          if (g != null) throw g;
          unduhan.add((nama: nama, data: data, mime: mime));
        }),
      ],
      child: const MaterialApp(
        home: Scaffold(body: FotoPendaftar(programId: 'prog1', uid: 'p1', nama: 'Siti Aminah Putri', adaFoto: true)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return unduhan;
}

Finder get _unduh => find.byKey(const ValueKey('unduh-foto-p1'));

void main() {
  testWidgets('Unduh foto baru muncul setelah foto tampil, lalu mengunduh byte asli dengan nama pendaftar', (tester) async {
    final unduhan = await _pasang(tester);
    expect(_unduh, findsNothing);
    await tester.tap(find.text('Tampilkan foto'));
    await tester.pumpAndSettle();
    expect(_unduh, findsOneWidget);
    await tester.tap(_unduh);
    await tester.pumpAndSettle();
    expect(unduhan.single.nama, 'foto-Siti-Aminah-Putri.png');
    expect(unduhan.single.mime, 'image/png');
    expect(unduhan.single.data, base64Decode(pngKecilBase64));
  });

  testWidgets('di luar web: pesan ramah, bukan galat', (tester) async {
    await _pasang(tester, galatUnduh: UnsupportedError('bukan web'));
    await tester.tap(find.text('Tampilkan foto'));
    await tester.pumpAndSettle();
    await tester.tap(_unduh);
    await tester.pumpAndSettle();
    expect(find.text('Unduh berkas hanya tersedia di versi web.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unduhan gagal: pesan coba lagi', (tester) async {
    await _pasang(tester, galatUnduh: StateError('gagal'));
    await tester.tap(find.text('Tampilkan foto'));
    await tester.pumpAndSettle();
    await tester.tap(_unduh);
    await tester.pumpAndSettle();
    expect(find.text('Foto belum bisa diunduh. Coba lagi.'), findsOneWidget);
  });

  testWidgets('beralih ke foto saat mendaftar: tombol mati selama memuat, dan kegagalannya tampil di bawah foto yang masih terlihat', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableAmbilFoto, {
        'foto': [
          {'uid': 'p1', 'status': 'ada', 'tipe': 'image/png', 'base64': pngKecilBase64},
        ],
      }, aksi: Kontrak.aksiAmbilFotoAkunAdmin);
    await _pasang(tester, fungsiFoto: fungsi);
    await tester.tap(find.text('Tampilkan foto'));
    await tester.pumpAndSettle();
    expect(find.text('Foto profil terbaru'), findsOneWidget);

    final jawaban = fungsi.tahan(Kontrak.callableAmbilFoto);
    final ganti = find.byKey(const ValueKey('ganti-sumber-foto-p1'));
    bool aktif(Finder tombol) => tester.widget<ButtonStyleButton>(tombol).onPressed != null;
    await tester.tap(ganti);
    await tester.pump();
    expect(find.text('Memuat foto...'), findsOneWidget);
    expect((aktif(ganti), aktif(_unduh)), (false, false));

    jawaban.completeError(const GalatBimbel(kode: 'not-found', pesan: 'Foto tidak ditemukan.'));
    await tester.pumpAndSettle();
    expect(find.text('Foto itu tidak bisa ditampilkan. Foto tidak ditemukan.'), findsOneWidget);
    expect(find.bySemanticsLabel('Foto Siti Aminah Putri'), findsOneWidget);
    expect(find.text('Foto profil terbaru'), findsOneWidget, reason: 'yang tampil masih foto yang tadi');
    expect((aktif(ganti), aktif(_unduh)), (true, true));

    // Dicoba lagi dan berhasil: galatnya hilang.
    fungsi.atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': pngKecilBase64});
    await tester.tap(ganti);
    await tester.pumpAndSettle();
    expect(find.textContaining('tidak bisa ditampilkan'), findsNothing);
    expect(find.text('Foto saat mendaftar'), findsOneWidget);
  });

  group('namaBerkasFotoPendaftar', () {
    test('nama jadi huruf dan angka bertanda hubung; ekstensi mengikuti tipe', () {
      expect(namaBerkasFotoPendaftar('Siti Aminah', 'image/jpeg'), 'foto-Siti-Aminah.jpg');
      expect(namaBerkasFotoPendaftar("  Ni Luh Putu' Ayu / 12 ", 'image/webp'), 'foto-Ni-Luh-Putu-Ayu-12.webp');
      expect(namaBerkasFotoPendaftar('Budi', 'image/png'), 'foto-Budi.png');
      expect(namaBerkasFotoPendaftar('Budi', ''), 'foto-Budi.jpg', reason: 'tipe tak dikenal: JPEG');
    });

    test('nama kosong atau tanpa huruf Latin: pendaftar; nama panjang dipotong 60 karakter', () {
      expect(namaBerkasFotoPendaftar('', 'image/jpeg'), 'foto-pendaftar.jpg');
      expect(namaBerkasFotoPendaftar('محمد', 'image/jpeg'), 'foto-pendaftar.jpg');
      final panjang = namaBerkasFotoPendaftar('A' * 100, 'image/jpeg');
      expect(panjang, 'foto-${'A' * 60}.jpg');
    });
  });
}
