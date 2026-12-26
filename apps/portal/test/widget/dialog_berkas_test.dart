import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import 'package:portal/halaman/bimbel/admin/kabar/hasil_kabar.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/widget/bimbel/berkas_pendaftaran.dart';

import '../bimbel/bantu/fake_fungsi_bimbel.dart';
import '../bimbel/rute/bantu_rute.dart' show aturLayar, skalaBuilder;

// Dua dialog berkas jawaban (pendaftaran dan formulir kabar): unduhan yang gagal disebut di dalam dialognya, karena pesan bawah
// tertutup tirai dialog.

void main() {
  for (final (nama, callable, aksi, susun, unduh) in <(String, String, String, Widget Function(String judul), String)>[
    ('berkas pendaftaran', Kontrak.callableAmbilFoto, Kontrak.aksiAmbilFotoJawaban, (judul) => DialogBerkasPendaftaran(programId: 'p1', qid: 'bukti', judul: judul), 'bukti.pdf'),
    (
      'berkas pendaftaran milik orang lain',
      Kontrak.callableAmbilFoto,
      Kontrak.aksiAmbilFotoJawaban,
      (judul) => DialogBerkasPendaftaran(programId: 'p1', qid: 'bukti', judul: judul, uid: 'u1', pengirim: 'Alya'),
      'Alya - bukti.pdf',
    ),
    ('berkas formulir', Kontrak.callableKelolaKabar, Kontrak.aksiKelolaKabarAmbilBerkasJawaban, (judul) => DialogBerkasJawaban(programId: 'p1', kabarId: 'f1', uid: 'u1', qid: 'bukti', judul: judul), 'bukti.pdf'),
  ]) {
    testWidgets('$nama: pertanyaan yang panjang di ponsel sempit dengan teks besar ikut bergulir, tombolnya tetap terlihat (A-227)', (tester) async {
      final pertanyaan = List.filled(25, 'follow dan bagikan').join(' ').substring(0, 200);
      final jawaban = {'nama': 'bukti.pdf', 'tipe': 'application/pdf', 'base64': base64Encode('%PDF-1.7'.codeUnits)};
      aturLayar(tester, 320, 568);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [fungsiBimbelProvider.overrideWithValue(FakeFungsiBimbel()..atur(callable, jawaban, aksi: aksi))],
          child: MaterialApp(theme: buatTema(), builder: skalaBuilder(2), home: Scaffold(body: susun(pertanyaan))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final tombol in ['Unduh', 'Tutup']) {
        expect(find.text(tombol).hitTestable(), findsOneWidget, reason: tombol);
      }
      final isi = find.text('bukti.pdf berupa PDF. Unduh untuk membukanya.');
      await tester.dragUntilVisible(isi, find.byType(SingleChildScrollView).first, const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(isi.hitTestable(at: Alignment.topCenter), findsOneWidget);
      expect(find.text(pertanyaan), findsOneWidget);
    });

    testWidgets('$nama: unduhan yang gagal disebut di dalam dialog, lalu hilang saat dicoba lagi (A-227)', (tester) async {
      final jawaban = {'nama': 'bukti.pdf', 'tipe': 'application/pdf', 'base64': base64Encode('%PDF-1.7'.codeUnits)};
      Object? galat;
      final unduhan = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            fungsiBimbelProvider.overrideWithValue(FakeFungsiBimbel()..atur(callable, jawaban, aksi: aksi)),
            pengunduhByteProvider.overrideWithValue((nama, data, {mime = ''}) async => galat == null ? unduhan.add(nama) : throw galat),
          ],
          child: MaterialApp(
            theme: buatTema(),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(onPressed: () => showDialog<void>(context: context, builder: (_) => susun('Bukti')), child: const Text('Buka')),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();
      for (final (g, pesan) in <(Object, String)>[
        (StateError('penyimpanan penuh'), 'Berkas belum bisa diunduh. Coba lagi.'),
        (UnsupportedError('bukan web'), 'Unduh berkas hanya tersedia di versi web.'),
      ]) {
        galat = g;
        await tester.tap(find.text('Unduh'));
        await tester.pumpAndSettle();
        expect(find.descendant(of: find.byType(AlertDialog), matching: find.text(pesan)), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
      }
      galat = null;
      await tester.tap(find.text('Unduh'));
      await tester.pumpAndSettle();
      expect(unduhan, [unduh]);
      expect(find.text('Unduh berkas hanya tersedia di versi web.'), findsNothing);
    });
  }
}
