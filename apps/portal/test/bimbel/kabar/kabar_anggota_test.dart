import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/kabar/formulir_kabar.dart';
import 'package:portal/halaman/kabar/halaman_kabar.dart';
import 'package:portal/halaman/kabar/penjaga_kabar.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/pilih_foto.dart';
import 'package:portal/layanan/bimbel/tulis_materi.dart' show BerkasPilihan;
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/tema.dart' show Warna;
import 'package:portal/util/bimbel/gambar.dart' show FotoSiap;
import 'package:portal/util/bimbel/kabar.dart' show opsiSkala5, pesanBerkasTidakTerbaca, pesanJenisBerkasKabar, sisiMaksGambarJawaban;
import 'package:portal/widget/bilah_atas.dart';
import 'package:portal/widget/pertanyaan.dart' show BlokPertanyaan, IsianSkala5;

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bersama/bantu_bersama.dart' show aturLayar, siapkanLokal;
import '../peserta/bantu_peserta.dart' show programTimpaUji;
import 'bantu_kabar.dart';

// Kabar untuk anggota: popup dari PenjagaKabar (rute yang dikecualikan, Nanti, Mengerti, formulir yang sudah diisi, satu
// per satu), lonceng di MenuAkun, halaman /kabar, dan formulir (wajib, bersyarat, berkas).

typedef _Pasangan = ({GoRouter router, FakeRepoBimbel repo, FakeFungsiBimbel fungsi});

/// Pesan penerimaan peserta (A-183): pengumuman dengan tombol konfirmasi.
final _penerimaan = Kabar(
  id: 'penerimaan-peserta',
  programId: idProgramContoh,
  judul: 'Selamat, kamu diterima',
  isi: 'Gabung grup WhatsApp peserta.',
  jenis: JenisKabar.formulir,
  popup: true,
  mulai: DateTime.utc(2027, 3, 1),
  status: StatusKabar.terbit,
  sasaran: const SasaranKabar(peran: ['peserta']),
  formulir: const FormulirKabar(labelKonfirmasi: 'Sudah bergabung grup'),
  sumber: Kontrak.sumberKabarPenerimaan,
);

/// [programnya] = isi daftar program terbit dan selesai (bawaan: program contoh); [programGagal]: daftarnya gagal dimuat.
Future<_Pasangan> _pasang(
  WidgetTester tester, {
  List<Kabar> umum = const [],
  List<Kabar> program = const [],
  List<JawabanKabar> jawaban = const [],
  BacaanKabar? bacaan,
  String awal = Rute.beranda,
  bool masuk = true,
  bool profil = true,
  bool penjaga = true,
  PemilihBerkasJawaban? pemilih,
  PemerkecilFotoBersisi? perkecil,
  FakeFungsiBimbel? fungsi,
  bool programGagal = false,
  ProgramBimbel? programnya,
  double lebar = 1280,
  double tinggi = 1000,
  double skala = 1,
  DateTime? sekarang,
}) async {
  aturLayar(tester, lebar, tinggi);
  tester.platformDispatcher.textScaleFactorTestValue = skala;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final repo = FakeRepoBimbel()
    ..isiProgram(idProgramContoh, programContoh())
    ..isiKabarUmum(umum)
    ..isiKabarProgram(idProgramContoh, program)
    ..isiJawabanSaya(idProgramContoh, uidPesertaContoh, jawaban)
    ..isiBacaanKabar(uidPesertaContoh, bacaan);
  if (programGagal) {
    repo.gagal(KunciRepo.programTerbit, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
  } else {
    repo.isiProgramTerbit([programnya ?? programContoh()]);
  }
  repo.jamBacaan = () => sekarangKabar;
  addTearDown(repo.tutup);
  final f = fungsi ?? FakeFungsiBimbel();
  final router = GoRouter(
    initialLocation: awal,
    routes: [
      for (final r in [Rute.beranda, Rute.jadwal, '/ujian/u1', Rute.adminProgram, '/program/p1', '/program/p1/daftar/peserta'])
        GoRoute(
          path: r,
          builder: (context, state) => Scaffold(appBar: AppBar(title: Text('halaman $r'), actions: const [MenuAkun()])),
        ),
      GoRoute(path: Rute.kabar, builder: (context, state) => const HalamanKabar()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: f, uid: masuk ? uidPesertaContoh : null, sekarang: sekarang ?? sekarangKabar, pendaftaranKabar: [pendaftarKabar()]),
        penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(profil ? penggunaKabar : null)),
        if (pemilih != null) pemilihBerkasJawabanProvider.overrideWithValue(pemilih),
        if (perkecil != null) siapkanFotoBersisiProvider.overrideWithValue(perkecil),
      ],
      child: MaterialApp.router(theme: temaUji, routerConfig: router, builder: penjaga ? (context, child) => PenjagaKabar(router: router, child: child!) : null),
    ),
  );
  await tester.pumpAndSettle();
  return (router: router, repo: repo, fungsi: f);
}

Future<void> _ke(WidgetTester tester, GoRouter router, String jalur) async {
  router.go(jalur);
  await tester.pumpAndSettle();
}

Finder get _dialog => find.byType(AlertDialog);

void main() {
  setUpAll(siapkanLokal);

  group('PenjagaKabar', () {
    testWidgets('info popup tampil di beranda sampai Mengerti, lalu konfirmasinya ditulis ke bacaanKabar', (tester) async {
      final h = await _pasang(tester, umum: [infoKabar('i1')]);
      expect(find.descendant(of: _dialog, matching: find.text('Info i1')), findsOneWidget);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      final tulis = h.repo.bacaanDitulis.single;
      expect(tulis.dikonfirmasi, [infoKabar('i1').kunciTerbit]);
      // Tanpa dokumen bacaan, terakhirDilihat diisi awal epoch supaya kabar lain tetap terhitung baru.
      expect(tulis.terakhirDilihat, DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));
      await _ke(tester, h.router, Rute.jadwal);
      expect(_dialog, findsNothing);
    });

    testWidgets('tidak tampil di tryout dan admin; tampil begitu pindah ke halaman anggota', (tester) async {
      final h = await _pasang(tester, umum: [infoKabar('i1')], awal: '/ujian/u1');
      expect(_dialog, findsNothing);
      await _ke(tester, h.router, Rute.adminProgram);
      expect(_dialog, findsNothing);
      await _ke(tester, h.router, Rute.beranda);
      expect(find.descendant(of: _dialog, matching: find.text('Info i1')), findsOneWidget);
    });

    testWidgets('tidak memotong formulir pendaftaran yang sedang diisi; tampil begitu formulirnya ditinggalkan (A-194)', (tester) async {
      final h = await _pasang(tester, awal: '/program/p1/daftar/peserta');
      h.repo.isiKabarUmum([infoKabar('i1')]);
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      await _ke(tester, h.router, '/program/p1');
      expect(find.descendant(of: _dialog, matching: find.text('Info i1')), findsOneWidget);
    });

    testWidgets('tidak tampil tanpa akun atau tanpa profil', (tester) async {
      await _pasang(tester, umum: [infoKabar('i1')], masuk: false);
      expect(_dialog, findsNothing);
      await _pasang(tester, umum: [infoKabar('i1')], profil: false);
      expect(_dialog, findsNothing);
    });

    testWidgets('formulir popup: Nanti menundanya selama sesi ini tanpa menulis apa pun', (tester) async {
      final h = await _pasang(tester, program: [formulirKabar('f1')]);
      expect(find.descendant(of: _dialog, matching: find.text('Formulir f1')), findsOneWidget);
      expect(find.descendant(of: _dialog, matching: find.text('Kirim jawaban')), findsOneWidget);
      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      await _ke(tester, h.router, Rute.jadwal);
      await _ke(tester, h.router, Rute.beranda);
      expect(_dialog, findsNothing);
      expect(h.repo.bacaanDitulis, isEmpty);
      expect(h.fungsi.panggilan, isEmpty);
    });

    testWidgets('pesan penerimaan pengumuman (A-183): popup dengan tombol berlabel admin, konfirmasi mengirim isian kosong', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dikirim': true, 'diperbaruiMs': 1}, aksi: Kontrak.aksiKelolaKabarJawab);
      await _pasang(tester, program: [_penerimaan], fungsi: fungsi);
      expect(find.descendant(of: _dialog, matching: find.text('Selamat, kamu diterima')), findsOneWidget);
      expect(find.descendant(of: _dialog, matching: find.text('Kirim jawaban')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('konfirmasi-kabar')));
      await tester.pumpAndSettle();
      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarJawab).single;
      expect(p.data['id'], 'penerimaan-peserta');
      expect(p.data['isian'], isEmpty);
      expect(find.text('Terima kasih, sudah dikonfirmasi.'), findsOneWidget);
    });

    testWidgets('pesan penerimaan berhenti muncul dan dihitung sesudah programnya selesai, tetapi tetap ada di halaman Kabar (A-199)', (tester) async {
      final selesai = programTimpaUji({'status': 'selesai'});
      final h = await _pasang(tester, program: [_penerimaan], programnya: selesai);
      expect(_dialog, findsNothing);
      expect(find.byTooltip('Kabar'), findsOneWidget, reason: 'lonceng nol');
      await _ke(tester, h.router, Rute.kabar);
      expect(find.text('Selamat, kamu diterima'), findsOneWidget);
      // Survei program yang selesai tetap muncul: dulu ia antre di belakang pesan penerimaan.
      await _pasang(tester, program: [_penerimaan, formulirKabar('survei')], programnya: selesai);
      expect(find.descendant(of: _dialog, matching: find.text('Formulir survei')), findsOneWidget);
    });

    testWidgets('daftar program gagal dimuat: pesan penerimaan tetap muncul', (tester) async {
      await _pasang(tester, program: [_penerimaan], programGagal: true);
      expect(find.descendant(of: _dialog, matching: find.text('Selamat, kamu diterima')), findsOneWidget);
    });

    testWidgets('formulir yang sudah diisi tidak muncul sebagai popup', (tester) async {
      await _pasang(tester, program: [formulirKabar('f1')], jawaban: [jawabanKabar('f1')]);
      expect(_dialog, findsNothing);
    });

    testWidgets('satu popup sekaligus, yang mulai paling awal dulu', (tester) async {
      final h = await _pasang(tester, umum: [infoKabar('b', mulai: DateTime.utc(2027, 3, 24)), infoKabar('a', mulai: DateTime.utc(2027, 3, 22))]);
      expect(_dialog, findsOneWidget);
      expect(find.text('Info a'), findsOneWidget);
      expect(find.text('Info b'), findsNothing);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(_dialog, findsOneWidget);
      expect(find.text('Info b'), findsOneWidget);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      expect(h.repo.bacaanDitulis.last.dikonfirmasi, [
        infoKabar('a', mulai: DateTime.utc(2027, 3, 22)).kunciTerbit,
        infoKabar('b', mulai: DateTime.utc(2027, 3, 24)).kunciTerbit,
      ]);
    });

    testWidgets('koreksi: info yang ditarik lalu diterbitkan lagi tampil lagi ke yang sudah menekan Mengerti, dan dihitung lonceng (A-217)', (tester) async {
      final h = await _pasang(tester, umum: [infoKabar('i1')]);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Kabar'), findsOneWidget);
      h.repo.isiKabarUmum(const []);
      await tester.pumpAndSettle();
      final ulang = infoKabar('i1', terbitPada: DateTime.utc(2027, 3, 26, 2));
      h.repo.isiKabarUmum([ulang]);
      await tester.pumpAndSettle();
      expect(find.descendant(of: _dialog, matching: find.text('Info i1')), findsOneWidget);
      expect(find.byTooltip('Kabar, 1 baru'), findsOneWidget);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      expect(h.repo.bacaanDitulis.last.dikonfirmasi, [ulang.kunciTerbit], reason: 'satu butir per kabar');
    });

    testWidgets('formulir yang ditutup dengan Nanti lalu diterbitkan lagi tampil lagi dalam sesi yang sama (A-217)', (tester) async {
      final h = await _pasang(tester, program: [formulirKabar('f1', terbitPada: DateTime.utc(2027, 3, 25))]);
      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      h.repo.isiKabarProgram(idProgramContoh, [formulirKabar('f1', terbitPada: DateTime.utc(2027, 3, 26, 2))]);
      await tester.pumpAndSettle();
      expect(find.descendant(of: _dialog, matching: find.text('Formulir f1')), findsOneWidget);
    });
  });

  group('Lewati semua dan isian yang belum dikirim', () {
    testWidgets('beberapa popup: Lewati semua menahan sisanya selama sesi ini tanpa menulis apa pun', (tester) async {
      final h = await _pasang(tester, umum: [infoKabar('b', mulai: DateTime.utc(2027, 3, 24)), infoKabar('a', mulai: DateTime.utc(2027, 3, 22))]);
      expect(find.text('Info a'), findsOneWidget);
      await tester.tap(find.text('Lewati semua'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      expect(find.text(pesanLewatiSemuaKabar), findsOneWidget);
      await _ke(tester, h.router, Rute.jadwal);
      await _ke(tester, h.router, Rute.beranda);
      expect(_dialog, findsNothing);
      expect(h.repo.bacaanDitulis, isEmpty);
    });

    testWidgets('kabar yang mulai saat diterbitkan tampil saat itu juga; yang dijadwalkan menunggu menitnya', (tester) async {
      final sekarang = sekarangKabar.add(const Duration(seconds: 14));
      final h = await _pasang(tester, umum: [infoKabar('nanti', mulai: sekarangKabar.add(const Duration(minutes: 1)))], sekarang: sekarang);
      expect(_dialog, findsNothing);
      h.repo.isiKabarUmum([infoKabar('kini', mulai: sekarangKabar.add(const Duration(seconds: 13)))]);
      await tester.pumpAndSettle();
      expect(find.descendant(of: _dialog, matching: find.text('Info kini')), findsOneWidget);
    });

    testWidgets('popup yang terbit sesudah Lewati semua tetap muncul; yang tadi antre tidak (A-199)', (tester) async {
      final antre = [infoKabar('b', mulai: DateTime.utc(2027, 3, 24)), infoKabar('a', mulai: DateTime.utc(2027, 3, 22))];
      final h = await _pasang(tester, umum: antre);
      await tester.tap(find.text('Lewati semua'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      h.repo.isiKabarProgram(idProgramContoh, [_penerimaan]);
      await tester.pumpAndSettle();
      expect(find.descendant(of: _dialog, matching: find.text('Selamat, kamu diterima')), findsOneWidget);
      expect(find.text('Lewati semua'), findsNothing, reason: 'tidak ada lagi yang antre di belakangnya');
      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
    });

    testWidgets('yang ditahan Lewati semua lalu diterbitkan lagi muncul lagi dalam sesi yang sama (A-217)', (tester) async {
      final a = infoKabar('a', mulai: DateTime.utc(2027, 3, 22));
      final b = infoKabar('b', mulai: DateTime.utc(2027, 3, 24));
      final h = await _pasang(tester, umum: [b, a]);
      await tester.tap(find.text('Lewati semua'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      h.repo.isiKabarUmum([infoKabar('b', mulai: DateTime.utc(2027, 3, 24), terbitPada: DateTime.utc(2027, 3, 26, 2)), a]);
      await tester.pumpAndSettle();
      expect(find.descendant(of: _dialog, matching: find.text('Info b')), findsOneWidget);
      expect(find.text('Lewati semua'), findsNothing, reason: 'Info a tetap ditahan');
    });

    testWidgets('Lewati semua dari formulir juga menahan yang antre di belakangnya', (tester) async {
      final h = await _pasang(tester, program: [formulirKabar('f1', mulai: DateTime.utc(2027, 3, 20))], umum: [infoKabar('i1')]);
      expect(find.text('Formulir f1'), findsOneWidget);
      await tester.tap(find.text('Lewati semua'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      await _ke(tester, h.router, Rute.jadwal);
      expect(_dialog, findsNothing);
    });

    testWidgets('satu popup saja: tanpa Lewati semua', (tester) async {
      await _pasang(tester, umum: [infoKabar('i1')]);
      expect(_dialog, findsOneWidget);
      expect(find.text('Lewati semua'), findsNothing);
    });

    testWidgets('formulir popup yang sudah diubah: Nanti meminta konfirmasi dulu', (tester) async {
      final h = await _pasang(tester, program: [formulirKabar('f1')]);
      await tester.tap(find.descendant(of: _dialog, matching: find.text('Ya')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();
      expect(find.text('Tutup formulir?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('Formulir f1'), findsOneWidget);
      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Tutup'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      expect(h.fungsi.panggilan, isEmpty);
    });

    testWidgets('halaman Kabar: ketuk di luar menutup formulir yang belum diubah; yang sudah diubah bertanya dulu', (tester) async {
      await _pasang(tester, penjaga: false, awal: Rute.kabar, program: [formulirKabar('f1', popup: false)]);
      await tester.tap(find.text('Isi formulir'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);

      await tester.tap(find.text('Isi formulir'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: _dialog, matching: find.text('Ya')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Tutup formulir?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('Formulir f1'), findsWidgets);
      expect(find.text('Kirim jawaban'), findsOneWidget);
    });
  });

  group('lonceng dan halaman Kabar', () {
    testWidgets('lonceng menghitung kabar baru dan membuka /kabar, yang menandai semuanya sudah dilihat', (tester) async {
      final h = await _pasang(
        tester,
        penjaga: false,
        umum: [infoKabar('u1', popup: false), infoKabar('u2', popup: false, mulai: DateTime.utc(2027, 3, 26))],
        bacaan: BacaanKabar(terakhirDilihat: DateTime.utc(2027, 3, 1)),
      );
      expect(find.byTooltip('Kabar, 2 baru'), findsOneWidget);
      await tester.tap(find.byTooltip('Kabar, 2 baru'));
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, Rute.kabar);
      final tulis = h.repo.bacaanDitulis.single;
      expect(tulis.terakhirDilihat, isNull, reason: 'waktu server');
      expect(find.byTooltip('Kabar'), findsOneWidget, reason: 'lonceng kembali nol');
      // Penanda Baru tetap tampil selama halaman terbuka; urutan terbaru dulu.
      expect(find.text('Baru'), findsNWidgets(2));
      expect(tester.getTopLeft(find.text('Info u2')).dy, lessThan(tester.getTopLeft(find.text('Info u1')).dy));
    });

    group('kabar yang datang selagi halaman Kabar terbuka (A-218)', () {
      final lama = infoKabar('u1', popup: false, mulai: DateTime.utc(2027, 3, 20));
      final kemudian = sekarangKabar.subtract(const Duration(minutes: 1));
      final datang = infoKabar('u2', popup: false, mulai: DateTime.utc(2027, 3, 20), terbitPada: kemudian);

      /// Halaman Kabar yang sudah menandai [lama] satu jam lalu.
      Future<_Pasangan> buka(WidgetTester tester, {List<Kabar> program = const [], Object? galatTulis}) async {
        final h = await _pasang(tester, penjaga: false, umum: [lama], program: program);
        h.repo
          ..jamBacaan = (() => sekarangKabar.subtract(const Duration(hours: 1)))
          ..galatTulis = galatTulis;
        await _ke(tester, h.router, Rute.kabar);
        return h;
      }

      testWidgets('ikut ditandai dilihat, dan label Baru-nya tetap tampil', (tester) async {
        final h = await buka(tester);
        expect(h.repo.bacaanDitulis, hasLength(1));
        h.repo
          ..jamBacaan = (() => sekarangKabar)
          ..isiKabarUmum([lama, datang]);
        await tester.pumpAndSettle();
        expect(h.repo.bacaanDitulis, hasLength(2));
        expect(find.byTooltip('Kabar'), findsOneWidget, reason: 'lonceng kembali nol');
        expect(find.descendant(of: find.byKey(ValueKey('kabar-${datang.kunciBacaan}')), matching: find.text('Baru')), findsOneWidget);
        expect(find.descendant(of: find.byKey(ValueKey('kabar-${lama.kunciBacaan}')), matching: find.text('Baru')), findsOneWidget);
      });

      testWidgets('tulisan yang gagal tidak diulang terus untuk kabar yang sama', (tester) async {
        final h = await buka(tester, galatTulis: StateError('putus'));
        h.repo.galatTulis = null;
        h.repo.isiKabarUmum([lama]);
        await tester.pumpAndSettle();
        expect(h.repo.bacaanDitulis, isEmpty);
        h.repo.isiKabarUmum([lama, datang]);
        await tester.pumpAndSettle();
        expect(h.repo.bacaanDitulis, hasLength(1), reason: 'kabar berikutnya dicoba lagi');
      });

      testWidgets('pesan penerimaan yang belum dijawab tidak memicu tulisan berikutnya', (tester) async {
        final h = await buka(tester, program: [_penerimaan]);
        expect(h.repo.bacaanDitulis, hasLength(1));
        h.repo.isiKabarProgram(idProgramContoh, [_penerimaan]);
        await tester.pumpAndSettle();
        expect(h.repo.bacaanDitulis, hasLength(1));
      });
    });

    testWidgets('lonceng tidak tampil tanpa profil', (tester) async {
      await _pasang(tester, penjaga: false, umum: [infoKabar('u1', popup: false)], profil: false);
      expect(find.byKey(const ValueKey('lonceng-kabar')), findsNothing);
    });

    testWidgets('halaman Kabar: kabar program berlabel program; formulir diisi dan belum diisi', (tester) async {
      await _pasang(
        tester,
        penjaga: false,
        awal: Rute.kabar,
        program: [formulirKabar('f1', popup: false), formulirKabar('f2', popup: false, mulai: DateTime.utc(2027, 3, 20))],
        jawaban: [jawabanKabar('f2', isian: const {'status': IsianKabar.pilihan(['tidak'])})],
      );
      expect(find.text(programContoh().judul), findsNWidgets(2));
      expect(find.text('Isi formulir'), findsOneWidget);
      expect(find.text('Sudah diisi'), findsOneWidget);
      expect(find.text('Ubah jawaban'), findsOneWidget);
    });

    testWidgets('halaman Kabar kosong: tidak menandai apa pun, jadi kabar yang terlihat sesudah diterima tetap terhitung baru (A-217)', (tester) async {
      final h = await _pasang(tester, penjaga: false, awal: Rute.kabar);
      expect(find.text('Belum ada kabar'), findsOneWidget);
      expect(h.repo.bacaanDitulis, isEmpty);
    });
  });

  group('formulir', () {
    testWidgets('wajib ditandai, pertanyaan bersyarat muncul, dan berkas dikirim sebagai base64', (tester) async {
      final pdf = Uint8List.fromList('%PDF-1.4 contoh'.codeUnits);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dikirim': true, 'diperbaruiMs': 1}, aksi: Kontrak.aksiKelolaKabarJawab);
      await _pasang(
        tester,
        penjaga: false,
        awal: Rute.kabar,
        program: [formulirKabar('f1', popup: false)],
        fungsi: fungsi,
        pemilih: () async => BerkasPilihan(nama: 'bukti.pdf', ukuran: pdf.length, data: pdf),
      );
      await tester.tap(find.text('Isi formulir'));
      await tester.pumpAndSettle();
      expect(find.text('Kampus\u00A0*'), findsNothing);
      await tester.tap(find.text('Kirim jawaban'));
      await tester.pumpAndSettle();
      Finder wajibDi(String id) => find.descendant(of: find.byKey(ValueKey('pertanyaan-$id')), matching: find.text('Wajib diisi.'));
      expect(wajibDi('status'), findsOneWidget);
      expect(fungsi.panggilan, isEmpty);

      await tester.tap(find.text('Ya'));
      await tester.pumpAndSettle();
      expect(find.text('Kampus\u00A0*'), findsOneWidget);
      expect(wajibDi('kampus'), findsOneWidget);
      await tester.enterText(find.descendant(of: _dialog, matching: find.byType(TextField)).first, '  UI  ');
      await tester.pumpAndSettle();
      expect(wajibDi('kampus'), findsNothing);
      await tester.ensureVisible(find.text('Pilih berkas'));
      await tester.tap(find.text('Pilih berkas'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Akan diunggah: bukti.pdf'), findsOneWidget);

      await tester.tap(find.text('Kirim jawaban'));
      await tester.pumpAndSettle();
      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarJawab).single;
      expect(p.data['programId'], idProgramContoh);
      expect(p.data['id'], 'f1');
      expect(p.data['isian'], {
        'status': {'pilihan': ['ya']},
        'kampus': {'teks': 'UI'},
        'saran': {'teks': ''},
      });
      expect((p.data['berkas'] as Map)['bukti'], {'tipe': 'application/pdf', 'base64': base64Encode(pdf), 'nama': 'bukti.pdf'});
      expect(_dialog, findsNothing);
    });

    testWidgets('berkas yang bukan PDF atau gambar ditolak sebelum dikirim', (tester) async {
      final teks = Uint8List.fromList('bukan berkas'.codeUnits);
      await _pasang(
        tester,
        penjaga: false,
        awal: Rute.kabar,
        program: [formulirKabar('f1', popup: false)],
        pemilih: () async => BerkasPilihan(nama: 'catatan.txt', ukuran: teks.length, data: teks),
      );
      await tester.tap(find.text('Isi formulir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Pilih berkas'));
      await tester.tap(find.text('Pilih berkas'));
      await tester.pumpAndSettle();
      expect(find.text(pesanJenisBerkasKabar), findsOneWidget);
    });

    testWidgets('ubah jawaban: isian lama terisi, berkas tersimpan dipertahankan tanpa dikirim ulang', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dikirim': false, 'diperbaruiMs': 2}, aksi: Kontrak.aksiKelolaKabarJawab);
      await _pasang(
        tester,
        penjaga: false,
        awal: Rute.kabar,
        fungsi: fungsi,
        program: [formulirKabar('f1', popup: false, jumlahJawaban: 1)],
        jawaban: [
          jawabanKabar(
            'f1',
            isian: const {
              'status': IsianKabar.pilihan(['ya']),
              'kampus': IsianKabar.teks('UI'),
              'bukti': IsianKabar.berkas(BerkasJawaban(nama: 'lama.pdf', tipe: 'application/pdf', ukuran: 2048)),
            },
          ),
        ],
      );
      await tester.tap(find.text('Ubah jawaban'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Berkas sudah diunggah: lama.pdf'), findsOneWidget);
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();
      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarJawab).single;
      expect(p.data['isian'], {
        'status': {'pilihan': ['ya']},
        'kampus': {'teks': 'UI'},
        'saran': {'teks': ''},
      });
      expect(p.data.containsKey('berkas'), isFalse);
    });
  });

  group('berkas jawaban (A-218)', () {
    const mb = 1024 * 1024;
    final wajibBukti = Kabar(
      id: 'f1',
      programId: idProgramContoh,
      judul: 'Formulir f1',
      jenis: JenisKabar.formulir,
      mulai: DateTime.utc(2027, 3, 25),
      status: StatusKabar.terbit,
      formulir: const FormulirKabar(
        pertanyaan: [
          PertanyaanKabar(id: 'bukti', label: 'Bukti', jenis: JenisPertanyaan.berkas, wajib: true),
          PertanyaanKabar(id: 'saran', label: 'Saran', jenis: JenisPertanyaan.teks, maks: 300),
        ],
      ),
    );
    Uint8List isiBerkas(List<int> tanda, int ukuran) => Uint8List(ukuran)..setRange(0, tanda.length, tanda);
    BerkasPilihan pdf(String nama, int ukuran) => BerkasPilihan(nama: nama, ukuran: ukuran, data: isiBerkas('%PDF-'.codeUnits, ukuran));
    BerkasPilihan jpeg(String nama, int ukuran) => BerkasPilihan(nama: nama, ukuran: ukuran, data: isiBerkas([0xff, 0xd8, 0xff, 0xe0], ukuran));
    final teks = BerkasPilihan(nama: 'catatan.txt', ukuran: 12, data: Uint8List.fromList('bukan berkas'.codeUnits));
    final kirim = find.widgetWithText(FilledButton, 'Kirim jawaban');

    /// Formulir berpertanyaan unggah wajib yang sudah terbuka. [pilihan]: jawaban pemilih berkas, satu per ketukan; galat dilempar.
    Future<FakeFungsiBimbel> buka(
      WidgetTester tester,
      List<Object> pilihan, {
      PemerkecilFotoBersisi? perkecil,
      List<JawabanKabar> jawaban = const [],
    }) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dikirim': true, 'diperbaruiMs': 1}, aksi: Kontrak.aksiKelolaKabarJawab);
      final antrean = [...pilihan];
      await _pasang(
        tester,
        penjaga: false,
        awal: Rute.kabar,
        program: [wajibBukti],
        jawaban: jawaban,
        fungsi: fungsi,
        pemilih: () async {
          final p = antrean.removeAt(0);
          return p is BerkasPilihan ? p : throw p;
        },
        perkecil: perkecil,
      );
      await tester.tap(find.text(jawaban.isEmpty ? 'Isi formulir' : 'Ubah jawaban'));
      await tester.pumpAndSettle();
      return fungsi;
    }

    Future<void> pilih(WidgetTester tester, [String tombol = 'Pilih berkas']) async {
      await tester.tap(find.text(tombol));
      await tester.pumpAndSettle();
    }

    Map<Object?, Object?> terkirim(FakeFungsiBimbel f) =>
        (f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarJawab).single.data['berkas'] as Map?) ?? const {};

    testWidgets('foto ponsel 3 MB diperkecil dulu lalu dikirim; Kirim jawaban menunggu sampai selesai', (tester) async {
      final selesai = Completer<FotoSiap>();
      final sisi = <int>[];
      final kecil = isiBerkas([0xff, 0xd8, 0xff], 400 * 1024);
      final fungsi = await buka(
        tester,
        [jpeg('IMG_2033.png', 3 * mb)],
        perkecil: (bytes, {required sisiMaks}) {
          sisi.add(sisiMaks);
          return selesai.future;
        },
      );
      expect(find.text('PDF paling besar 2 MB, atau foto JPG, PNG, atau WebP. Foto diperkecil otomatis sebelum dikirim.'), findsOneWidget);
      // Tanpa pumpAndSettle selama pemrosesan: penanda berputarnya tidak pernah diam.
      await tester.tap(find.text('Pilih berkas'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(sisi, [sisiMaksGambarJawaban]);
      expect(find.text('Memproses'), findsOneWidget);
      expect(tester.widget<FilledButton>(kirim).onPressed, isNull);

      selesai.complete((bytes: kecil, lebar: 1600, tinggi: 1200, tipe: 'image/jpeg'));
      await tester.pumpAndSettle();
      expect(find.text('Akan diunggah: IMG_2033.jpg (400 KB)'), findsOneWidget);
      await tester.tap(kirim);
      await tester.pumpAndSettle();
      expect(terkirim(fungsi)['bukti'], {'tipe': 'image/jpeg', 'base64': base64Encode(kecil), 'nama': 'IMG_2033.jpg'});
    });

    testWidgets('foto yang tidak bisa diperkecil: sebabnya tampil dan jawaban lain tetap ada', (tester) async {
      await buka(tester, [jpeg('a.jpg', 9000)], perkecil: (bytes, {required sisiMaks}) async => throw const FormatException('Gambar rusak.'));
      await tester.enterText(find.descendant(of: _dialog, matching: find.byType(TextField)), 'Lanjutkan');
      await pilih(tester);
      expect(find.text('Gambar rusak.'), findsOneWidget);
      expect(find.text('Lanjutkan'), findsOneWidget);
      expect(find.text('Pilih berkas'), findsOneWidget, reason: 'bisa memilih lagi');
    });

    testWidgets('berkas yang gagal dibaca perangkat memberi tahu dan bisa dipilih ulang', (tester) async {
      await buka(tester, [StateError('isi tidak terbaca'), pdf('bukti.pdf', 600)]);
      await pilih(tester);
      expect(tester.takeException(), isNull);
      expect(find.text(pesanBerkasTidakTerbaca), findsOneWidget);
      await pilih(tester);
      expect(find.text(pesanBerkasTidakTerbaca), findsNothing);
      expect(find.textContaining('Akan diunggah: bukti.pdf'), findsOneWidget);
    });

    test('berkas yang tidak dibaca karena terlalu besar: PDF dan foto punya batasnya sendiri', () async {
      Future<String> sebab(String nama, int ukuran) => siapkanBerkasJawaban(
        BerkasPilihan(nama: nama, ukuran: ukuran),
        (bytes, {required sisiMaks}) async => fail('tidak boleh diperkecil'),
      ).then((_) => 'diterima', onError: (Object e) => (e as FormatException).message);
      expect(await sebab('Rapor.PDF', 3 * mb), contains('3,0 MB'));
      expect(await sebab('IMG_1.jpg', 25 * mb), 'Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.');
    });

    testWidgets('sesudah Kirim ditolak, berkas yang tidak bisa dipakai menulis sebabnya, bukan "Wajib diisi."', (tester) async {
      final fungsi = await buka(tester, [pdf('besar.pdf', 3 * mb), teks, pdf('bukti.pdf', 600)]);
      await tester.tap(kirim);
      await tester.pumpAndSettle();
      expect(find.text('Wajib diisi.'), findsOneWidget);
      await pilih(tester);
      expect(find.textContaining('Ukuran berkas ini 3,0 MB'), findsOneWidget);
      expect(find.text('Wajib diisi.'), findsNothing);
      await pilih(tester);
      expect(find.text(pesanJenisBerkasKabar), findsOneWidget);
      expect(find.text('Wajib diisi.'), findsNothing);
      await tester.tap(kirim);
      await tester.pumpAndSettle();
      expect(fungsi.panggilan, isEmpty, reason: 'tanpa berkas sebelumnya, penolakan menahan kiriman');
      await pilih(tester);
      expect(find.text(pesanJenisBerkasKabar), findsNothing);
      expect(find.text('Wajib diisi.'), findsNothing);
      expect(find.text('Periksa lagi jawaban yang ditandai.'), findsNothing);
    });

    testWidgets('pengganti yang ditolak hanya menjadi catatan: berkas sebelumnya tetap terkirim', (tester) async {
      final fungsi = await buka(tester, [pdf('benar.pdf', 600), pdf('besar.pdf', 3 * mb)]);
      await pilih(tester);
      await pilih(tester, 'Ganti berkas');
      final catatan = find.textContaining('Berkas sebelumnya tetap dipakai.');
      expect(catatan, findsOneWidget);
      expect(tester.widget<Text>(catatan).data, startsWith('besar.pdf tidak dipakai. Ukuran berkas ini 3,0 MB'));
      expect(tester.widget<Text>(catatan).style?.color, isNot(Warna.salah));
      expect(find.textContaining('Akan diunggah: benar.pdf'), findsOneWidget);
      await tester.tap(kirim);
      await tester.pumpAndSettle();
      expect((terkirim(fungsi)['bukti']! as Map)['nama'], 'benar.pdf');
    });

    testWidgets('Batal pilih menghapus catatannya dulu, baru berkasnya', (tester) async {
      await buka(tester, [pdf('benar.pdf', 600), teks]);
      await pilih(tester);
      await pilih(tester, 'Ganti berkas');
      await tester.tap(find.text('Batal pilih'));
      await tester.pumpAndSettle();
      expect(find.textContaining('tetap dipakai'), findsNothing);
      expect(find.textContaining('Akan diunggah: benar.pdf'), findsOneWidget);
      await tester.tap(find.text('Batal pilih'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Akan diunggah'), findsNothing);
      expect(find.text('Batal pilih'), findsNothing);
    });

    testWidgets('berkas tersimpan dengan pengganti yang ditolak: Simpan perubahan tetap terkirim tanpa berkas baru', (tester) async {
      final fungsi = await buka(
        tester,
        [StateError('isi tidak terbaca')],
        jawaban: [
          jawabanKabar('f1', isian: const {'bukti': IsianKabar.berkas(BerkasJawaban(nama: 'lama.pdf', tipe: 'application/pdf', ukuran: 2048))}),
        ],
      );
      await pilih(tester, 'Ganti berkas');
      expect(find.text('$pesanBerkasTidakTerbaca Berkas sebelumnya tetap dipakai.'), findsOneWidget);
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();
      expect(terkirim(fungsi), isEmpty);
      expect(_dialog, findsNothing);
    });
  });

  group('yang salah dan yang gagal selalu terlihat (A-218)', () {
    /// Delapan pertanyaan: lebih panjang daripada layar ponsel. Yang pertama wajib.
    final panjang = Kabar(
      id: 'f1',
      programId: idProgramContoh,
      judul: 'Survei pertengahan program',
      isi: 'Kira-kira tiga menit.',
      jenis: JenisKabar.formulir,
      popup: true,
      mulai: DateTime.utc(2027, 3, 25),
      status: StatusKabar.terbit,
      formulir: FormulirKabar(
        pertanyaan: [
          for (var i = 1; i <= 8; i++) PertanyaanKabar(id: 'q$i', label: 'Tanya $i', jenis: JenisPertanyaan.teks, wajib: i == 1, maks: 100),
        ],
      ),
    );
    final kirim = find.text('Kirim jawaban');
    final gulir = find.descendant(of: _dialog, matching: find.byType(SingleChildScrollView)).first;
    Finder kolom(int i) => find.descendant(of: find.byKey(ValueKey('pertanyaan-q$i')), matching: find.byType(TextField));

    Future<void> buka(WidgetTester tester, {FakeFungsiBimbel? fungsi}) async {
      await _pasang(tester, penjaga: false, awal: Rute.kabar, program: [panjang], fungsi: fungsi, lebar: 390, tinggi: 844);
      await tester.tap(find.text('Isi formulir'));
      await tester.pumpAndSettle();
    }

    testWidgets('kiriman gagal selagi isinya digulir ke atas: pesannya terlihat tepat di atas tombol', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(
          Kontrak.callableKelolaKabar,
          const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau),
          aksi: Kontrak.aksiKelolaKabarJawab,
        );
      await buka(tester, fungsi: fungsi);
      await tester.enterText(kolom(1), 'Isi');
      await tester.pumpAndSettle();
      expect(kolom(1).hitTestable(), findsOneWidget);
      await tester.tap(kirim);
      await tester.pumpAndSettle();
      final pesan = find.text(GalatBimbel.pesanTakTerjangkau);
      expect(pesan.hitTestable(), findsOneWidget);
      expect(tester.getRect(pesan).bottom, lessThan(tester.getRect(kirim).top));
      expect(kolom(1).hitTestable(), findsOneWidget, reason: 'galat server tidak memindahkan layar');
    });

    testWidgets('isian wajib di atas terlewat selagi layarnya di bawah: digulir ke sana, ditandai, dan pesannya hilang begitu diisi', (tester) async {
      await buka(tester);
      await tester.drag(gulir, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('Tanya 1\u00A0*').hitTestable(), findsNothing);
      await tester.tap(kirim);
      await tester.pumpAndSettle();
      final pesan = find.text('Periksa lagi jawaban yang ditandai.');
      expect(find.text('Tanya 1\u00A0*').hitTestable(), findsOneWidget);
      expect(pesan.hitTestable(), findsOneWidget);
      final blok = tester.widgetList<BlokPertanyaan>(find.byType(BlokPertanyaan)).toList();
      expect([for (final b in blok) if (b.salah) b.label], ['Tanya 1']);
      await tester.enterText(kolom(1), 'Isi');
      await tester.pumpAndSettle();
      expect(pesan, findsNothing);
      expect(find.byWidgetPredicate((w) => w is BlokPertanyaan && w.salah), findsNothing);
    });

    testWidgets('judul kabar ikut bergulir, tetap menjadi nama dialog dan judul bagi pembaca layar', (tester) async {
      final pegangan = tester.ensureSemantics();
      await buka(tester);
      expect(find.semantics.byPredicate((n) => n.label == panjang.judul && n.flagsCollection.namesRoute), findsOne);
      expect(find.semantics.byPredicate((n) => n.label == panjang.judul && n.flagsCollection.isHeader), findsOne);
      final judul = find.descendant(of: _dialog, matching: find.text(panjang.judul));
      expect(judul.hitTestable(), findsOneWidget);
      await tester.drag(gulir, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(judul.hitTestable(), findsNothing);
      pegangan.dispose();
    });

    testWidgets('Escape menutup formulir yang belum disentuh, dan bertanya dulu bila sudah ada isian', (tester) async {
      await buka(tester);
      expect(Focus.of(tester.element(find.text('Tutup'))).hasPrimaryFocus, isTrue, reason: 'tanpa fokus di dalam dialog, browser tidak meneruskan Escape');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      await tester.tap(find.text('Isi formulir'));
      await tester.pumpAndSettle();
      await tester.enterText(kolom(1), 'Isi');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Tutup formulir?'), findsOneWidget);
    });

    for (final (lebar, tinggi, skala) in [(360.0, 640.0, 1.0), (390.0, 844.0, 1.0), (360.0, 640.0, 2.0)]) {
      testWidgets('popup beruntun di $lebar x $tinggi, teks ${skala * 100}%: Lewati semua di dekat judul, bukan di antara tombol kirim', (tester) async {
        await _pasang(
          tester,
          program: [panjang, infoKabar('i1', popup: true)],
          lebar: lebar,
          tinggi: tinggi,
          skala: skala,
        );
        expect(tester.takeException(), isNull);
        final lewati = find.byKey(const ValueKey('lewati-semua-kabar'));
        expect(lewati.hitTestable(), findsOneWidget);
        expect(find.ancestor(of: lewati, matching: find.byType(OverflowBar)), findsNothing);
        final info = find.text('Mengerti').evaluate().isNotEmpty;
        if (!info && skala == 1) expect(tester.getCenter(find.text('Nanti')).dy, moreOrLessEquals(tester.getCenter(kirim).dy, epsilon: 1));
        await tester.tap(lewati);
        await tester.pumpAndSettle();
        expect(_dialog, findsNothing);
        expect(find.text(pesanLewatiSemuaKabar), findsOneWidget);
      });
    }
  });

  group('pertanyaan Skala 1-5 (A-218)', () {
    /// [puas] wajib dengan opsi siap pakai; [tentor] tidak wajib, dan label opsi keempatnya sudah diubah admin.
    final survei = Kabar(
      id: 'f1',
      programId: idProgramContoh,
      judul: 'Survei',
      jenis: JenisKabar.formulir,
      mulai: DateTime.utc(2027, 3, 25),
      status: StatusKabar.terbit,
      formulir: FormulirKabar(
        pertanyaan: [
          const PertanyaanKabar(id: 'puas', label: 'Pengalaman keseluruhan', jenis: JenisPertanyaan.pilihan, wajib: true, opsi: opsiSkala5),
          PertanyaanKabar(
            id: 'tentor',
            label: 'Tentor',
            jenis: JenisPertanyaan.pilihan,
            opsi: [for (final o in opsiSkala5) o.id == 'skala4' ? const OpsiKabar(id: 'skala4', label: 'Memuaskan') : o],
          ),
        ],
      ),
    );
    Finder di(String id, Finder f) => find.descendant(of: find.byKey(ValueKey('pertanyaan-$id')), matching: f);

    Future<FakeFungsiBimbel> buka(WidgetTester tester, {double lebar = 1280, double tinggi = 1000, double skala = 1}) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dikirim': true, 'diperbaruiMs': 1}, aksi: Kontrak.aksiKelolaKabarJawab);
      await _pasang(tester, penjaga: false, awal: Rute.kabar, program: [survei], fungsi: fungsi, lebar: lebar, tinggi: tinggi, skala: skala);
      await tester.ensureVisible(find.text('Isi formulir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Isi formulir'));
      await tester.pumpAndSettle();
      return fungsi;
    }

    Future<void> ketuk(WidgetTester tester, Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('satu baris angka; yang terkirim tetap id opsinya', (tester) async {
      final fungsi = await buka(tester);
      expect(find.byType(RadioListTile<String>), findsNothing);
      expect(di('puas', find.byType(SegmentedButton<String>)), findsOneWidget);
      expect(di('puas', find.text('Sangat kurang')), findsOneWidget);
      expect(di('puas', find.text('Sangat baik')), findsOneWidget);
      await ketuk(tester, di('puas', find.text('4')));
      expect(di('puas', find.text('Pilihanmu: 4 - Baik')), findsOneWidget);
      await ketuk(tester, di('puas', find.text('5')));
      expect(di('puas', find.text('Pilihanmu: 5 - Sangat baik')), findsOneWidget);
      await ketuk(tester, di('puas', find.text('4')));
      await ketuk(tester, find.text('Kirim jawaban'));
      final d = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarJawab).single.data;
      expect((d['isian'] as Map)['puas'], {
        'pilihan': ['skala4'],
      });
    });

    testWidgets('yang wajib tidak bisa dikosongkan; yang tidak wajib bisa', (tester) async {
      await buka(tester);
      await ketuk(tester, di('puas', find.text('3')));
      await ketuk(tester, di('puas', find.text('3')));
      expect(di('puas', find.text('Pilihanmu: 3 - Cukup')), findsOneWidget);
      expect(di('puas', find.text('Kosongkan pilihan')), findsNothing);
      await ketuk(tester, di('tentor', find.text('3')));
      await ketuk(tester, di('tentor', find.text('Kosongkan pilihan')));
      expect(di('tentor', find.textContaining('Pilihanmu')), findsNothing);
    });

    testWidgets('pembaca layar mendengar label opsinya, juga yang sudah diubah admin; angka yang kosong ditandai saat wajib', (tester) async {
      final pegangan = tester.ensureSemantics();
      await buka(tester);
      expect(find.semantics.byLabel('2 - Kurang'), findsNWidgets(2));
      expect(find.semantics.byLabel('4 - Baik'), findsOne);
      expect(find.semantics.byLabel('Memuaskan'), findsOne);
      expect(find.semantics.byLabel('Sangat kurang'), findsNothing, reason: 'sudah terbaca bersama angkanya');
      await ketuk(tester, find.text('Kirim jawaban'));
      expect(di('puas', find.text('Wajib diisi.')), findsOneWidget);
      pegangan.dispose();
    });

    testWidgets('label ujungnya hanya kehilangan nomor opsinya sendiri: rentang dan pecahan tetap utuh (A-203)', (tester) async {
      Future<void> ujung(String pertama, String terakhir, String tampilPertama, String tampilTerakhir) async {
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: Material(
              child: IsianSkala5(
                opsi: [
                  for (final (i, o) in opsiSkala5.indexed) OpsiKabar(id: o.id, label: i == 0 ? pertama : (i == 4 ? terakhir : o.label)),
                ],
                dipilih: null,
                wajib: false,
                onPilih: (_) {},
              ),
            ),
          ),
        );
        expect(find.text(tampilPertama), findsOneWidget, reason: pertama);
        expect(find.text(tampilTerakhir), findsOneWidget, reason: terakhir);
      }

      await ujung('1-2 jam', '9-10 jam', '1-2 jam', '9-10 jam');
      await ujung('1.5 jam', '5 - 6 jam', '1.5 jam', '5 - 6 jam');
      await ujung('2) kurang', '4: lebih', '2) kurang', '4: lebih');
      await ujung(' 1 - Sangat kurang', '5. Sangat baik', 'Sangat kurang', 'Sangat baik');
    });

    testWidgets('ponsel 320 x 640 dengan teks 200%: tetap sebaris, bisa diketuk, tanpa luapan', (tester) async {
      await buka(tester, lebar: 320, tinggi: 640, skala: 2);
      await tester.ensureVisible(di('puas', find.text('5')));
      await tester.pumpAndSettle();
      expect(tester.getCenter(di('puas', find.text('1'))).dy, tester.getCenter(di('puas', find.text('5'))).dy);
      final tombol = di('puas', find.byWidgetPredicate((w) => w is TextButton));
      expect(tester.getSize(tombol.first).height, greaterThanOrEqualTo(48));
      await ketuk(tester, di('puas', find.text('5')));
      expect(di('puas', find.text('Pilihanmu: 5 - Sangat baik')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('formulir diubah panitia selagi diisi (A-218)', () {
    const saran = PertanyaanKabar(id: 'saran', label: 'Saran', jenis: JenisPertanyaan.teks, maks: 300);
    const datang = PertanyaanKabar(
      id: 'datang',
      label: 'Datang',
      jenis: JenisPertanyaan.pilihan,
      opsi: [OpsiKabar(id: 'ya', label: 'Ya'), OpsiKabar(id: 'tidak', label: 'Tidak')],
    );
    final datangBaru = datang.salin(
      opsi: const [OpsiKabar(id: 'pagi', label: 'Pagi'), OpsiKabar(id: 'tidak', label: 'Tidak')],
    );
    const ukuran = PertanyaanKabar(id: 'ukuran', label: 'Ukuran kaos', jenis: JenisPertanyaan.teks, wajib: true, maks: 20);
    Kabar kabar(List<PertanyaanKabar> pertanyaan, {String judul = 'Formulir kaos'}) => Kabar(
      id: 'f1',
      programId: idProgramContoh,
      judul: judul,
      jenis: JenisKabar.formulir,
      mulai: DateTime.utc(2027, 3, 25),
      status: StatusKabar.terbit,
      formulir: FormulirKabar(pertanyaan: pertanyaan),
    );
    const spanduk = 'Panitia baru saja mengubah formulir ini. Periksa lagi jawabanmu.';
    Finder kolom(String id) => find.descendant(of: find.byKey(ValueKey('pertanyaan-$id')), matching: find.byType(TextField));
    FilledButton kirim(WidgetTester tester) => tester.widget(find.widgetWithText(FilledButton, 'Kirim jawaban'));

    /// Formulir berisi [saran] dan [datang], sudah terisi "Bagus" dan "Ya".
    Future<_Pasangan> buka(WidgetTester tester, {FakeFungsiBimbel? fungsi}) async {
      final h = await _pasang(tester, penjaga: false, awal: Rute.kabar, program: [kabar(const [saran, datang])], fungsi: fungsi);
      await tester.tap(find.text('Isi formulir'));
      await tester.pumpAndSettle();
      await tester.enterText(kolom('saran'), 'Bagus');
      await tester.tap(find.descendant(of: _dialog, matching: find.text('Ya')));
      await tester.pumpAndSettle();
      return h;
    }

    Future<void> ubah(WidgetTester tester, _Pasangan h, List<Kabar> program) async {
      h.repo.isiKabarProgram(idProgramContoh, program);
      await tester.pumpAndSettle();
    }

    testWidgets('pertanyaan baru tampil, isian yang masih cocok tetap, opsi yang hilang tidak terpilih, dan kirimannya diterima', (tester) async {
      final h = await buka(tester);
      h.fungsi.atur(Kontrak.callableKelolaKabar, {'dikirim': true, 'diperbaruiMs': 1}, aksi: Kontrak.aksiKelolaKabarJawab);
      await ubah(tester, h, [
        kabar([ukuran, saran, datangBaru]),
      ]);
      expect(find.text(spanduk), findsOneWidget);
      expect(kolom('ukuran'), findsOneWidget);
      expect(tester.widget<TextField>(kolom('saran')).controller!.text, 'Bagus');
      expect(tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>)).groupValue, isNull);
      await tester.tap(find.text('Kirim jawaban'));
      await tester.pumpAndSettle();
      expect(h.fungsi.panggilan, isEmpty, reason: 'yang wajib belum diisi');
      await tester.enterText(kolom('ukuran'), 'L');
      await tester.tap(find.text('Pagi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim jawaban'));
      await tester.pumpAndSettle();
      expect(h.fungsi.panggilan.single.data['isian'], {
        'ukuran': {'teks': 'L'},
        'saran': {'teks': 'Bagus'},
        'datang': {
          'pilihan': ['pagi'],
        },
      });
    });

    testWidgets('diubah saat jawaban sedang dikirim: diterapkan sesudah server menolak, dan sebab penolakannya tetap terbaca', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final jawab = fungsi.tahan(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarJawab);
      final h = await buka(tester, fungsi: fungsi);
      await tester.tap(find.text('Kirim jawaban'));
      await tester.pump();
      h.repo.isiKabarProgram(idProgramContoh, [
        kabar(const [saran, datang, ukuran]),
      ]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(kolom('ukuran'), findsNothing, reason: 'jangan berganti di tengah pengiriman');
      const tolak = 'Pertanyaan "Ukuran kaos" wajib diisi.';
      jawab.completeError(const GalatBimbel(kode: 'invalid-argument', pesan: tolak));
      await tester.pumpAndSettle();
      expect(kolom('ukuran'), findsOneWidget);
      expect(find.text(tolak), findsOneWidget);
      expect(find.text(spanduk), findsOneWidget);
      expect(tester.widget<TextField>(kolom('saran')).controller!.text, 'Bagus');
    });

    testWidgets('hanya judulnya berubah: judul baru tampil tanpa pemberitahuan, isian tetap', (tester) async {
      final h = await buka(tester);
      await ubah(tester, h, [
        kabar(const [saran, datang], judul: 'Formulir kaos panitia'),
      ]);
      expect(find.descendant(of: _dialog, matching: find.text('Formulir kaos panitia')), findsOneWidget);
      expect(find.text(spanduk), findsNothing);
      expect(tester.widget<TextField>(kolom('saran')).controller!.text, 'Bagus');
    });

    testWidgets('yang berubah bukan pertanyaannya: tidak disuruh memeriksa jawaban (A-203)', (tester) async {
      final h = await buka(tester);
      final semula = kabar(const [saran, datang]);
      await ubah(tester, h, [
        Kabar(
          id: semula.id,
          programId: semula.programId,
          judul: semula.judul,
          jenis: semula.jenis,
          mulai: semula.mulai,
          status: semula.status,
          formulir: const FormulirKabar(pertanyaan: [saran, datang], syaratSertifikat: true),
        ),
      ]);
      expect(find.text(spanduk), findsNothing);
      expect(tester.widget<TextField>(kolom('saran')).controller!.text, 'Bagus');
    });

    testWidgets('label tombol konfirmasi diganti selagi terbuka: tombolnya ikut, tanpa menyebut formulir (A-203)', (tester) async {
      Kabar pengumuman(String label) => Kabar(
        id: 'terima',
        programId: idProgramContoh,
        judul: 'Selamat',
        jenis: JenisKabar.formulir,
        popup: true,
        mulai: DateTime.utc(2027, 3, 25),
        status: StatusKabar.terbit,
        formulir: FormulirKabar(labelKonfirmasi: label),
      );
      final h = await _pasang(tester, program: [pengumuman('Sudah bergabung')]);
      expect(find.widgetWithText(FilledButton, 'Sudah bergabung'), findsOneWidget);
      await ubah(tester, h, [pengumuman('Sudah masuk grup')]);
      expect(find.widgetWithText(FilledButton, 'Sudah masuk grup'), findsOneWidget);
      expect(find.text(spanduk), findsNothing);
    });

    testWidgets('ditarik selagi terbuka: Kirim jawaban mati, isiannya masih terbaca, dan hidup lagi bila diterbitkan lagi', (tester) async {
      final h = await buka(tester);
      await ubah(tester, h, const []);
      expect(find.text('Formulir ini sudah ditutup.'), findsOneWidget);
      expect(kirim(tester).onPressed, isNull);
      expect(tester.widget<TextField>(kolom('saran')).controller!.text, 'Bagus');
      await ubah(tester, h, [
        kabar(const [saran, datang]),
      ]);
      expect(find.text('Formulir ini sudah ditutup.'), findsNothing);
      expect(kirim(tester).onPressed, isNotNull);
    });
  });

  group('dijawab dari perangkat lain selagi formulirnya terbuka (A-203)', () {
    final kabar = Kabar(
      id: 'f1',
      programId: idProgramContoh,
      judul: 'Formulir kaos',
      jenis: JenisKabar.formulir,
      mulai: DateTime.utc(2027, 3, 25),
      status: StatusKabar.terbit,
      formulir: const FormulirKabar(
        pertanyaan: [
          PertanyaanKabar(id: 'saran', label: 'Saran', jenis: JenisPertanyaan.teks, maks: 300),
          PertanyaanKabar(
            id: 'datang',
            label: 'Datang',
            jenis: JenisPertanyaan.pilihan,
            opsi: [OpsiKabar(id: 'ya', label: 'Ya'), OpsiKabar(id: 'tidak', label: 'Tidak')],
          ),
        ],
      ),
    );
    const sudah = 'Kamu sudah mengisi formulir ini. Jawabanmu bisa diubah selama formulir masih dibuka.';
    const lain = 'Jawaban lain untuk formulir ini sudah tersimpan, mungkin dari perangkat atau tab lain. Isian di bawah belum terkirim, dan akan menggantikannya.';
    const jawabanLain = {'saran': IsianKabar.teks('Dari ponsel'), 'datang': IsianKabar.pilihan(['tidak'])};
    final kolom = find.descendant(of: find.byKey(const ValueKey('pertanyaan-saran')), matching: find.byType(TextField));
    String teks(WidgetTester tester) => tester.widget<TextField>(kolom).controller!.text;
    String? pilihan(WidgetTester tester) => tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>)).groupValue;

    Future<_Pasangan> buka(WidgetTester tester, {FakeFungsiBimbel? fungsi, Map<String, IsianKabar>? awal}) async {
      final h = await _pasang(
        tester,
        penjaga: false,
        awal: Rute.kabar,
        program: [kabar],
        jawaban: [if (awal != null) jawabanKabar(kabar.id, isian: awal)],
        fungsi: fungsi,
      );
      await tester.tap(find.text(awal == null ? 'Isi formulir' : 'Ubah jawaban'));
      await tester.pumpAndSettle();
      return h;
    }

    Future<void> jawabLain(WidgetTester tester, _Pasangan h, Map<String, IsianKabar> isian) async {
      h.repo.isiJawabanSaya(idProgramContoh, uidPesertaContoh, [jawabanKabar(kabar.id, isian: isian)]);
      await tester.pumpAndSettle();
    }

    testWidgets('isiannya belum disentuh: diisi dari jawaban itu, juga bila jawabannya diubah lagi', (tester) async {
      final h = await buka(tester);
      await jawabLain(tester, h, jawabanLain);
      expect(teks(tester), 'Dari ponsel');
      expect(pilihan(tester), 'tidak');
      expect(find.text(sudah), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsOneWidget);
      await jawabLain(tester, h, const {'datang': IsianKabar.pilihan(['ya'])});
      expect(teks(tester), '');
      expect(pilihan(tester), 'ya');
    });

    testWidgets('sudah ditulisi: tulisannya tetap, dan diberi tahu bahwa kirimannya mengganti jawaban itu', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dikirim': false, 'diperbaruiMs': 1}, aksi: Kontrak.aksiKelolaKabarJawab);
      final h = await buka(tester, fungsi: fungsi);
      await tester.enterText(kolom, 'Dari laptop');
      await tester.pumpAndSettle();
      await jawabLain(tester, h, jawabanLain);
      expect(teks(tester), 'Dari laptop');
      expect(pilihan(tester), isNull);
      expect(find.text(lain), findsOneWidget);
      expect(find.text(sudah), findsNothing);
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();
      expect((h.fungsi.panggilan.single.data['isian'] as Map)['saran'], {'teks': 'Dari laptop'});
    });

    testWidgets('kiriman sendiri yang jawabannya hilang ternyata tersimpan: galatnya hilang, dan menutupnya tidak bertanya lagi', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableKelolaKabar, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaKabarJawab);
      final h = await buka(tester, fungsi: fungsi);
      await tester.enterText(kolom, 'Dari laptop');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim jawaban'));
      await tester.pumpAndSettle();
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      await jawabLain(tester, h, const {'saran': IsianKabar.teks('Dari laptop')});
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
      expect(find.text(lain), findsNothing);
      expect(teks(tester), 'Dari laptop');
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
    });

    testWidgets('kabarnya berganti tanpa jawaban baru: isian yang belum dikirim tidak tersentuh', (tester) async {
      final h = await buka(tester, awal: jawabanLain);
      await tester.enterText(kolom, 'Dari laptop');
      await tester.pumpAndSettle();
      await jawabLain(tester, h, jawabanLain);
      expect(teks(tester), 'Dari laptop');
      expect(find.text(lain), findsNothing);
    });
  });

  group('sudah menanggapi sebelum pertanyaannya ada (A-218)', () {
    final jadiFormulir = Kabar(
      id: 'penerimaan-peserta',
      programId: idProgramContoh,
      judul: 'Selamat, kamu diterima',
      jenis: JenisKabar.formulir,
      popup: true,
      mulai: DateTime.utc(2027, 3, 1),
      status: StatusKabar.terbit,
      sasaran: const SasaranKabar(peran: ['peserta']),
      formulir: const FormulirKabar(
        pertanyaan: [
          PertanyaanKabar(id: 'ukuran', label: 'Ukuran kaos', jenis: JenisPertanyaan.teks, maks: 20),
          PertanyaanKabar(id: 'alergi', label: 'Alergi makanan', jenis: JenisPertanyaan.teks, maks: 100),
        ],
      ),
      sumber: Kontrak.sumberKabarPenerimaan,
    );
    const lama = 'Kamu sudah mengisi formulir ini. Jawabanmu bisa diubah selama formulir masih dibuka.';
    String belum(int n) => 'Kamu sudah menanggapi, tetapi $n pertanyaan belum kamu jawab. Kamu masih bisa mengisinya selama formulir dibuka.';

    Future<_Pasangan> pasang(WidgetTester tester, Map<String, IsianKabar> isian) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaKabar, {'dikirim': false, 'diperbaruiMs': 1}, aksi: Kontrak.aksiKelolaKabarJawab);
      final h = await _pasang(
        tester,
        penjaga: false,
        awal: Rute.kabar,
        program: [jadiFormulir],
        jawaban: [jawabanKabar(jadiFormulir.id, isian: isian)],
        fungsi: fungsi,
      );
      return h;
    }

    testWidgets('jawaban kosong: halaman Kabar dan formulirnya tidak menulis sudah diisi', (tester) async {
      await pasang(tester, const {});
      expect(find.text('Sudah ditanggapi'), findsOneWidget);
      expect(find.text('Sudah diisi'), findsNothing);
      expect(find.text('Ubah jawaban'), findsNothing);
      await tester.tap(find.text('Isi formulir'));
      await tester.pumpAndSettle();
      expect(find.text(belum(2)), findsOneWidget);
      expect(find.text(lama), findsNothing);
      await tester.enterText(find.descendant(of: _dialog, matching: find.byType(TextField)).first, 'L');
      await tester.tap(find.text('Kirim jawaban'));
      await tester.pumpAndSettle();
      expect(find.text('Jawabanmu sudah terkirim.'), findsOneWidget);
    });

    testWidgets('baru sebagian terjawab: sisanya disebut, dan tombolnya tetap Simpan perubahan', (tester) async {
      await pasang(tester, const {'ukuran': IsianKabar.teks('L')});
      expect(find.text('Sudah diisi'), findsOneWidget);
      await tester.tap(find.text('Ubah jawaban'));
      await tester.pumpAndSettle();
      expect(find.text(belum(1)), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsOneWidget);
    });

    testWidgets('semua terjawab: kalimat yang lama', (tester) async {
      await pasang(tester, const {'ukuran': IsianKabar.teks('L'), 'alergi': IsianKabar.teks('Tidak ada')});
      await tester.tap(find.text('Ubah jawaban'));
      await tester.pumpAndSettle();
      expect(find.text(lama), findsOneWidget);
    });
  });
}
