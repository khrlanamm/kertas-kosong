import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/konfigurasi.dart';
import 'package:portal/data/bimbel/model_program.dart' show PeranProgram;
import 'package:portal/rute.dart' show tabelRute;
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/tema.dart';
import 'package:portal/util/judul_tab.dart';

import '../bimbel/rute/bantu_rute.dart' show RiwayatPeramban;

/// Penanda id di alamat contoh: tidak boleh sampai ke judul.
const String _id = 'RAHASIA1';

/// Alamat halaman portal dan nama halamannya di judul tab; null berarti hanya nama portal.
final Map<String, String?> _tabel = {
  Rute.akar: null,
  Rute.memuat: null,
  '/tidak-ada': null,
  '/admin': null,
  '/admin/tidak-ada': null,
  Rute.masuk(ke: Rute.program(_id)): 'Masuk',
  Rute.verifikasiEmail: 'Verifikasi email',
  Rute.lengkapiProfil: 'Lengkapi profil',
  Rute.beranda: 'Beranda',
  Rute.jadwal: 'Jadwal',
  Rute.perpustakaan: 'Perpustakaan',
  Rute.peringkat: 'Peringkat',
  Rute.riwayatPoin: 'Riwayat poin',
  Rute.soalSaya: 'Soal saya',
  Rute.soalSayaDetail(_id): 'Soal saya',
  Rute.konsultasi: 'Konsultasi Jurusan',
  Rute.daftar: 'Pendaftaran',
  Rute.daftarPeran(PeranProgram.tentor): 'Pendaftaran',
  Rute.program(_id): 'Program',
  Rute.programPeringkat(_id): 'Peringkat akhir',
  Rute.programPerpustakaan(_id): 'Perpustakaan',
  Rute.formDaftar(_id, PeranProgram.peserta, ke: Rute.absen(programId: _id)): 'Pendaftaran',
  Rute.absen(programId: _id, pertemuanId: _id, token: _id): 'Absen',
  Rute.pertemuan(_id, _id): 'Pertemuan',
  Rute.qrAbsen(_id, _id): 'QR absen',
  Rute.kelolaMateri(_id, _id): 'Kelola materi',
  Rute.ujian: 'Tryout',
  Rute.ujianDetail(_id): 'Tryout',
  Rute.ujianKerjakan(_id, _id): 'Mengerjakan tryout',
  Rute.ujianPembahasan(_id): 'Pembahasan tryout',
  Rute.profilKe(Rute.program(_id)): 'Profil',
  Rute.dataSayaBagian('hapus-akun'): 'Data saya',
  Rute.kabar: 'Kabar',
  Rute.sertifikat: 'Sertifikat',
  Rute.verifikasi: 'Verifikasi sertifikat',
  Rute.verifikasiKode(_id): 'Verifikasi sertifikat',
  Rute.adminProgram: 'Admin: Program',
  Rute.adminProgramEditor(_id): 'Admin: Program',
  Rute.adminProgramEditor(_id, langkah: _id): 'Admin: Program',
  Rute.adminProgramEditor(_id, langkah: 'pendaftar', bagian: 'tentor'): 'Admin: Pendaftar',
  Rute.adminProgramQr(_id): 'QR seminar',
  Rute.adminUjian: 'Admin: Tryout',
  Rute.adminUjianDetail(_id, tab: 'hasil'): 'Admin: Tryout',
  Rute.adminUjianSoal(_id, _id): 'Admin: Soal tryout',
  Rute.adminBankSoal: 'Admin: Bank soal',
  Rute.adminBankSoalMapel(_id): 'Admin: Bank soal',
  Rute.adminBankSoalDetail(_id): 'Admin: Bank soal',
  Rute.adminPengguna: 'Admin: Pengguna',
  Rute.adminAlumni: 'Admin: Alumni',
  Rute.adminKabar: 'Admin: Kabar',
};

String _judul(String nama) => '$nama | ${Konfigurasi.namaPortal}';

void main() {
  group('judulTab', () {
    test('tiap halaman menyebut namanya, tanpa id program, tryout, orang, atau kode sertifikat', () {
      for (final MapEntry(key: alamat, value: nama) in _tabel.entries) {
        final judul = judulTab(Uri.parse(alamat));
        expect(judul, nama == null ? Konfigurasi.namaPortal : _judul(nama), reason: alamat);
        expect(judul, isNot(contains(_id)), reason: alamat);
      }
    });

    test('tiap rute punya nama, kecuali yang hanya mengalihkan', () {
      Iterable<String> alamat(List<RouteBase> daftar, String induk) sync* {
        for (final rute in daftar) {
          final jalur = rute is! GoRoute
              ? induk
              : rute.path.startsWith('/')
              ? rute.path
              : '$induk/${rute.path}';
          if (rute is GoRoute) yield jalur.replaceAll(RegExp(r':\w+'), _id);
          yield* alamat(rute.routes, jalur);
        }
      }

      final semua = alamat(tabelRute(), '').toSet();
      expect(semua, contains('/pertemuan/$_id/$_id/qr'));
      expect(semua.where((a) => judulTab(Uri.parse(a)) == Konfigurasi.namaPortal), unorderedEquals([Rute.akar, Rute.memuat, '/admin']));
    });

    test('tiap langkah editor program menyebut labelnya', () {
      final kode = File('lib/halaman/bimbel/admin/editor_program.dart').readAsStringSync();
      final langkah = {for (final m in RegExp(r"_DefLangkah\(\s*'(\w+)',\s*'([^']+)'").allMatches(kode)) m[1]!: m[2]!};
      expect(langkah, hasLength(14));
      for (final MapEntry(key: id, value: label) in langkah.entries) {
        expect(judulTab(Uri.parse(Rute.adminProgramEditor(_id, langkah: id))), _judul('Admin: $label'), reason: id);
      }
    });
  });

  group('ikutiJudulTab', () {
    /// Alamat dan judul yang dikirim ke browser, berurutan.
    late List<String> kiriman;
    late RiwayatPeramban riwayat;
    late VoidCallback lepas;

    /// Panggilan Flutter yang ikut mengganti warna bilah browser.
    late int warnaDikirim;

    Future<GoRouter> pasang(WidgetTester tester) async {
      kiriman = [];
      riwayat = RiwayatPeramban(tester, padaAlamat: (a) => kiriman.add('alamat $a'));
      final asli = pasangJudulPeramban;
      pasangJudulPeramban = (judul) => kiriman.add('judul $judul');
      addTearDown(() => pasangJudulPeramban = asli);
      warnaDikirim = 0;
      final pesan = tester.binding.defaultBinaryMessenger;
      pesan.setMockMethodCallHandler(SystemChannels.platform, (panggilan) async {
        if (panggilan.method == 'SystemChrome.setApplicationSwitcherDescription') warnaDikirim++;
        return null;
      });
      addTearDown(() => pesan.setMockMethodCallHandler(SystemChannels.platform, null));
      final router = GoRouter(
        initialLocation: Rute.beranda,
        routes: [
          for (final p in [Rute.beranda, Rute.jadwal, Rute.profil]) GoRoute(path: p, builder: (context, state) => Scaffold(body: Text('halaman $p'))),
        ],
      );
      addTearDown(router.dispose);
      lepas = ikutiJudulTab(router);
      addTearDown(() => lepas());
      await tester.pumpWidget(MaterialApp.router(title: Konfigurasi.namaPortal, theme: buatTema(), routerConfig: router));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('go, push, dan Kembali: satu judul, sesudah alamatnya, tanpa mengganti warna bilah browser', (tester) async {
      final router = await pasang(tester);
      expect(kiriman, ['alamat ${Rute.beranda}', 'judul ${_judul('Beranda')}']);
      expect(warnaDikirim, 1, reason: 'hanya judul awal MaterialApp');

      kiriman.clear();
      router.go(Rute.jadwal);
      await tester.pumpAndSettle();
      expect(kiriman, ['alamat ${Rute.jadwal}', 'judul ${_judul('Jadwal')}']);

      kiriman.clear();
      unawaited(router.push(Rute.profil));
      await tester.pumpAndSettle();
      expect(kiriman, ['alamat ${Rute.profil}', 'judul ${_judul('Profil')}']);

      kiriman.clear();
      await riwayat.kembali(router);
      await tester.pumpAndSettle();
      expect(find.text('halaman ${Rute.jadwal}'), findsOneWidget);
      expect(kiriman, ['judul ${_judul('Jadwal')}']);
      expect(warnaDikirim, 1);
    });

    testWidgets('alamat berganti tanpa berganti halaman: judul tidak dikirim lagi', (tester) async {
      final router = await pasang(tester);
      kiriman.clear();
      router.go('${Rute.beranda}?lihat=semua');
      await tester.pumpAndSettle();
      expect(kiriman, ['alamat ${Rute.beranda}?lihat=semua']);
    });

    testWidgets('sesudah dilepas tidak ada judul lagi, juga dari pindah halaman yang belum selesai', (tester) async {
      final router = await pasang(tester);
      kiriman.clear();
      router.go(Rute.jadwal);
      await tester.idle();
      lepas();
      await tester.pumpAndSettle();
      router.go(Rute.profil);
      await tester.pumpAndSettle();
      expect(kiriman, ['alamat ${Rute.jadwal}', 'alamat ${Rute.profil}']);
    });
  });
}
