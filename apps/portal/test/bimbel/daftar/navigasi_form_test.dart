import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/daftar/form/isian_form.dart';
import 'package:portal/halaman/bimbel/daftar/form/kolom.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_form_daftar.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';

// Formulir pendaftaran bernomor: kartu "Bagian n dari N" menurut peran, ringkasan galat per bagian, lompatan dari ringkasan
// dan dari indeks bagian ke kartunya, dan indeks bagian yang hanya tampil di layar selebar 1000 dp atau lebih.

IsianForm _isian(PeranProgram peran, {bool seminar = false}) =>
    IsianForm(peran: peran, seminar: seminar, sekarang: () => DateTime.utc(2027, 2, 1, 5));

Future<Pasangan> _pasang(
  WidgetTester tester, {
  String peran = 'peserta',
  ProgramBimbel? program,
  String tanggalLahir = '2005-01-20',
  bool profilLengkap = true,
  double lebar = 390,
  double tinggi = 844,
}) {
  final p = program ?? programDaftar();
  final repo = FakeRepoBimbel()
    ..isiProgram(p.id, p)
    ..isiPendaftarSaya(p.id, uidPesertaContoh, null);
  return pasangDaftar(
    tester,
    lokasi: '/program/${p.id}/daftar/$peran',
    repo: repo,
    fungsi: FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'menunggu'}),
    pengguna: penggunaLengkap(tanggalLahir: tanggalLahir, tanpaIsi: !profilLengkap),
    tambahan: [pilihFotoPalsu(pngKecil), perkecilPalsu(jpegKecil)],
    lebar: lebar,
    tinggi: tinggi,
  );
}

/// Nomor dan jumlah semua kartu bagian di layar, menurut urutan pohon.
List<(int, int)> _kartu(WidgetTester tester) => [for (final k in tester.widgetList<KartuBagianForm>(find.byType(KartuBagianForm))) (k.nomor, k.jumlah)];

Finder _kartuBerjudul(String judul) => find.ancestor(of: find.text(judul).first, matching: find.byType(KartuBagianForm));

/// Posisi atas [f] relatif terhadap tepi atas viewport formulir (Scrollable pertama).
double _atasDiViewport(WidgetTester tester, Finder f) {
  final viewport = tester.getRect(find.byType(Scrollable).first);
  return tester.getRect(f).top - viewport.top;
}

Future<void> _kirim(WidgetTester tester) async {
  final tombol = find.byKey(const ValueKey('tombol-kirim'));
  await tester.ensureVisible(tombol);
  await tester.pumpAndSettle();
  await tester.tap(tombol);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(siapkanLokal);

  group('bagian yang tampil', () {
    test('peserta dewasa, peserta di bawah 18, staf, dan seminar', () {
      final dewasa = _isian(PeranProgram.peserta)..tanggalLahir = '2005-01-20';
      expect(dewasa.bagianTampil, [
        BagianForm.foto,
        BagianForm.dataDiri,
        BagianForm.sekolahMinat,
        BagianForm.pelengkap,
        BagianForm.motivasi,
        BagianForm.persetujuan,
      ]);
      dewasa.pertanyaan = const [Pertanyaan(id: 'asal', label: 'Asal', wajib: false, maks: 100)];
      expect(dewasa.bagianTampil, contains(BagianForm.pertanyaan));
      expect(dewasa.bagianTampil.indexOf(BagianForm.pertanyaan), dewasa.bagianTampil.indexOf(BagianForm.persetujuan) - 1);

      final remaja = _isian(PeranProgram.peserta)..tanggalLahir = '2010-05-17';
      expect(remaja.bagianTampil, [
        BagianForm.foto,
        BagianForm.dataDiri,
        BagianForm.sekolahMinat,
        BagianForm.pelengkap,
        BagianForm.wali,
        BagianForm.motivasi,
        BagianForm.persetujuan,
      ]);

      for (final staf in [PeranProgram.tentor, PeranProgram.fasilitator]) {
        expect(_isian(staf).bagianTampil, [BagianForm.foto, BagianForm.dataDiri, BagianForm.kuliah, BagianForm.persetujuan], reason: staf.nilai);
      }
      expect(_isian(PeranProgram.peserta, seminar: true).bagianTampil, [BagianForm.dataDiri, BagianForm.sekolahMinat]);
      for (final f in [dewasa, remaja]) {
        f.dispose();
      }
    });
  });

  group('ringkasanGalatPerBagian', () {
    test('peserta kosong: tiap pesan ditandai bagiannya, urut seperti layar, dan sama dengan ringkasanGalat', () {
      final f = _isian(PeranProgram.peserta)
        ..fotoWajib = true
        ..tanggalLahir = '2010-05-17'
        ..pertanyaan = const [Pertanyaan(id: 'asal', label: 'Asal', wajib: true, maks: 100)];
      final g = f.ringkasanGalatPerBagian();
      expect([for (final x in g) x.pesan], f.ringkasanGalat());
      expect(g.first, (bagian: BagianForm.foto, pesan: 'Foto formal belum diunggah.'));
      expect(g, containsAll([
        (bagian: BagianForm.dataDiri, pesan: 'Nama wajib diisi.'),
        (bagian: BagianForm.dataDiri, pesan: 'Kota wajib diisi.'),
        (bagian: BagianForm.sekolahMinat, pesan: 'Isi minimal satu pilihan jurusan dan kampus.'),
        (bagian: BagianForm.pelengkap, pesan: 'Pilih status eligible SNBP sekolahmu.'),
        (bagian: BagianForm.wali, pesan: 'Hubungan dengan peserta wajib diisi.'),
        (bagian: BagianForm.motivasi, pesan: 'Surat motivasi minimal 100 karakter.'),
        (bagian: BagianForm.pertanyaan, pesan: 'Pertanyaan "Asal" wajib dijawab.'),
        (bagian: BagianForm.persetujuan, pesan: 'Semua persetujuan wajib dicentang.'),
        (bagian: BagianForm.persetujuan, pesan: 'Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.'),
      ]));
      // Urutan bagian tidak pernah mundur: ringkasan dibaca dari atas ke bawah seperti formulirnya.
      final urutan = [for (final x in g) x.bagian.index];
      expect(urutan, orderedEquals([...urutan]..sort()));
      // Semua bagian yang disebut memang tampil.
      expect(f.bagianTampil, containsAll({for (final x in g) x.bagian}));
      f.dispose();
    });

    test('staf: mapel di bagian kuliah, kesanggupan di bagian persetujuan', () {
      final f = _isian(PeranProgram.tentor);
      final g = f.ringkasanGalatPerBagian();
      expect(g, contains((bagian: BagianForm.kuliah, pesan: 'Pilih 1 sampai 3 mapel.')));
      expect(g, contains((bagian: BagianForm.persetujuan, pesan: 'Kesanggupan mengikuti program wajib dicentang.')));
      expect(g.map((x) => x.bagian), isNot(contains(BagianForm.motivasi)));
      final urutan = [for (final x in g) x.bagian.index];
      expect(urutan, orderedEquals([...urutan]..sort()));
      f.dispose();
    });

    test('tanpa galat: kosong', () {
      final f = _isian(PeranProgram.peserta, seminar: true)
        ..nama.text = 'Rani'
        ..noHp.text = '081234567890'
        ..alamat.text = 'Jalan Contoh Nomor 1'
        ..kota.text = 'Kota'
        ..sekolah.text = 'SMA'
        ..kelasSekolah = 'Kelas XII';
      f.minat.first.kampus.text = 'UNAIR';
      f.minat.first.jurusan.text = 'Kedokteran';
      expect(f.ringkasanGalatPerBagian(), isEmpty);
      expect(f.ringkasanGalat(), isEmpty);
      f.dispose();
    });
  });

  group('kartu bagian bernomor', () {
    testWidgets('profil lengkap: sekolah dan data pelengkap diringkas di kartu Data dari akun, jadi tinggal 5 bagian', (tester) async {
      await _pasang(tester);
      expect(_kartu(tester), [for (var i = 1; i <= 5; i++) (i, 5)]);
      expect(find.descendant(of: _kartuBerjudul('Data diri'), matching: find.text('Data dari akun')), findsOneWidget);
      expect(find.text('Sekolah dan minat'), findsNothing);
      expect(find.text('Data pelengkap bimbel'), findsNothing);
      expect(find.descendant(of: _kartuBerjudul('Surat motivasi'), matching: find.text('BAGIAN 3 DARI 5')), findsOneWidget);
    });

    testWidgets('peserta dewasa: 7 bagian, nomor berurutan, eyebrow di kartunya', (tester) async {
      // Profil hampir kosong: sekolah dan data pelengkap belum sah, jadi bagiannya tampil.
      await _pasang(tester, profilLengkap: false);
      expect(_kartu(tester), [for (var i = 1; i <= 7; i++) (i, 7)]);
      expect(find.text('BAGIAN 1 DARI 7'), findsOneWidget);
      expect(find.descendant(of: _kartuBerjudul('Foto formal'), matching: find.text('BAGIAN 1 DARI 7')), findsOneWidget);
      expect(find.descendant(of: _kartuBerjudul('Pertanyaan dari panitia'), matching: find.text('BAGIAN 6 DARI 7')), findsOneWidget);
      expect(find.descendant(of: _kartuBerjudul('Persetujuan'), matching: find.text('BAGIAN 7 DARI 7')), findsOneWidget);
      expect(find.textContaining('DARI 8'), findsNothing);
    });

    testWidgets('peserta di bawah 18: bagian wali ikut dihitung (8)', (tester) async {
      await _pasang(tester, tanggalLahir: '2010-05-17', profilLengkap: false);
      expect(_kartu(tester), [for (var i = 1; i <= 8; i++) (i, 8)]);
      expect(find.descendant(of: _kartuBerjudul('Orang tua atau wali'), matching: find.text('BAGIAN 5 DARI 8')), findsOneWidget);
      expect(find.descendant(of: _kartuBerjudul('Surat motivasi'), matching: find.text('BAGIAN 6 DARI 8')), findsOneWidget);
    });

    testWidgets('tentor: 4 bagian tanpa sekolah, motivasi, dan wali', (tester) async {
      await _pasang(tester, peran: 'tentor');
      expect(_kartu(tester), [(1, 4), (2, 4), (3, 4), (4, 4)]);
      expect(find.descendant(of: _kartuBerjudul('Kuliah'), matching: find.text('BAGIAN 3 DARI 4')), findsOneWidget);
      // Subjudul di dalam bagian tidak bernomor.
      expect(find.descendant(of: _kartuBerjudul('Mapel yang kamu pilih'), matching: find.textContaining('BAGIAN 3')), findsOneWidget);
      expect(find.textContaining('BAGIAN 5'), findsNothing);
    });

    testWidgets('seminar: 2 bagian; dengan profil lengkap tinggal Data diri', (tester) async {
      final s = seminarDaftar();
      await _pasang(tester, program: s);
      expect(_kartu(tester), [(1, 1)]);
      await _pasang(tester, program: s, profilLengkap: false);
      expect(_kartu(tester), [(1, 2), (2, 2)]);
      expect(find.descendant(of: _kartuBerjudul('Sekolah dan minat'), matching: find.text('BAGIAN 2 DARI 2')), findsOneWidget);
    });
  });

  group('lompat ke bagian', () {
    testWidgets('kirim gagal: formulir menggulir ke bagian pertama yang galat', (tester) async {
      await _pasang(tester);
      // Foto dipilih dan data diri lengkap dari profil: galat pertama ada di surat motivasi.
      final pilih = find.byKey(const ValueKey('tombol-pilih-foto'));
      await tester.ensureVisible(pilih);
      await tester.pumpAndSettle();
      await tester.tap(pilih);
      await tester.pumpAndSettle();
      await _kirim(tester);
      final kartu = _kartuBerjudul('Surat motivasi');
      final atas = _atasDiViewport(tester, kartu);
      expect(atas, inInclusiveRange(0, 100), reason: 'kartu surat motivasi berada di dekat tepi atas, posisi $atas');
      expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ketuk baris ringkasan: kartu bagiannya digulir ke atas layar', (tester) async {
      await _pasang(tester, profilLengkap: false);
      await _kirim(tester);
      final ringkasan = find.byKey(const ValueKey('ringkasan-galat'));
      final baris = find.descendant(of: ringkasan, matching: find.widgetWithText(TextButton, 'Asal sekolah wajib diisi.'));
      expect(baris, findsOneWidget);
      expect(tester.getSize(baris).height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(baris);
      await tester.pumpAndSettle();
      final kartu = _kartuBerjudul('Sekolah dan minat');
      expect(_atasDiViewport(tester, kartu), isNot(inInclusiveRange(0, 100)), reason: 'sebelum diketuk, kartunya jauh dari tepi atas');
      await tester.tap(baris);
      await tester.pumpAndSettle();
      final atas = _atasDiViewport(tester, kartu);
      expect(atas, inInclusiveRange(0, 100), reason: 'posisi $atas');
    });

    testWidgets('gerakan dikurangi: lompatan langsung tanpa animasi', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _pasang(tester, profilLengkap: false);
      await _kirim(tester);
      final baris = find.descendant(of: find.byKey(const ValueKey('ringkasan-galat')), matching: find.widgetWithText(TextButton, 'Surat motivasi minimal 100 karakter.'));
      await tester.ensureVisible(baris);
      await tester.pumpAndSettle();
      await tester.tap(baris);
      await tester.pump();
      expect(_atasDiViewport(tester, _kartuBerjudul('Surat motivasi')), inInclusiveRange(0, 100));
    });
  });

  group('indeks bagian', () {
    final indeks = find.byKey(const ValueKey('indeks-bagian'));

    testWidgets('tidak ada di bawah 1000 dp, ada mulai 1000 dp; formulir tetap Scrollable pertama', (tester) async {
      for (final lebar in [390.0, 768.0, 999.0]) {
        await _pasang(tester, lebar: lebar);
        expect(indeks, findsNothing, reason: 'lebar $lebar');
      }
      for (final lebar in [lebarIndeksBagian, 1280.0]) {
        await _pasang(tester, lebar: lebar, tinggi: 800);
        expect(indeks, findsOneWidget, reason: 'lebar $lebar');
        expect(find.descendant(of: find.byType(Scrollable).first, matching: find.byKey(const ValueKey('tombol-kirim'))), findsOneWidget);
        expect(find.descendant(of: find.byType(Scrollable).first, matching: indeks), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('ketuk baris indeks menggulir ke bagiannya; setelah kirim tampil jumlah galat atau tanda centang', (tester) async {
      await _pasang(tester, lebar: 1280, tinggi: 800, profilLengkap: false);
      expect(find.descendant(of: indeks, matching: find.byIcon(Icons.check_circle)), findsNothing);
      await tester.tap(find.byKey(const ValueKey('indeks-persetujuan')));
      await tester.pumpAndSettle();
      expect(_atasDiViewport(tester, _kartuBerjudul('Persetujuan')), inInclusiveRange(0, 100));

      await _kirim(tester);
      // Data diri: nomor HP, alamat, dan kota kosong. Pertanyaan dari panitia tidak wajib: tanda centang.
      expect(find.descendant(of: find.byKey(const ValueKey('indeks-dataDiri')), matching: find.text('3')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('indeks-pertanyaan')), matching: find.byIcon(Icons.check_circle)), findsOneWidget);
      expect(tester.getSize(find.byKey(const ValueKey('indeks-dataDiri'))).height, greaterThanOrEqualTo(48));
    });

    testWidgets('bagian yang sedang dibaca disorot: bagian pertama, lalu ikut gulir dan ketukan', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, lebar: 1280, tinggi: 800);
      baris(String nama) => tester.getSemantics(find.byKey(ValueKey('indeks-$nama')));
      List<String> disorot() => [
        for (final b in BagianForm.values)
          if (find.byKey(ValueKey('indeks-${b.name}')).evaluate().isNotEmpty && baris(b.name).flagsCollection.isSelected == Tristate.isTrue) b.name,
      ];

      expect(disorot(), ['foto']);

      // Gulir sendiri sampai kartu Surat motivasi ada di atas layar: sorotan pindah ke sana.
      final formulir = find.byType(Scrollable).first;
      while (_atasDiViewport(tester, _kartuBerjudul('Surat motivasi')) > 100) {
        await tester.drag(formulir, const Offset(0, -150));
        await tester.pump();
      }
      expect(disorot(), ['motivasi']);

      // Ketuk baris indeks: sorotan langsung pindah dan bertahan selama gulir otomatis.
      await tester.tap(find.byKey(const ValueKey('indeks-dataDiri')));
      await tester.pump();
      expect(disorot(), ['dataDiri']);
      await tester.pumpAndSettle();
      expect(disorot(), ['dataDiri']);

      // Ujung bawah formulir: bagian terakhir disorot walau kartunya pendek.
      await tester.drag(formulir, const Offset(0, -20000));
      await tester.pumpAndSettle();
      expect(disorot(), ['persetujuan']);
      semantik.dispose();
    });
  });
}
