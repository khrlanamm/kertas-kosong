import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Minat, Peran, Pengguna;
import 'package:portal/halaman/bimbel/daftar/form/isian_form.dart';
import 'package:portal/halaman/bimbel/daftar/form/kolom.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_form_daftar.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';

// Formulir pendaftaran bernomor: kartu "Bagian n dari N" menurut peran, ringkasan galat per bagian, lompatan dari ringkasan
// dan dari indeks bagian ke kartunya, dan indeks bagian yang hanya tampil di layar selebar 1000 dp atau lebih.

IsianForm _isian(PeranProgram peran, {bool seminar = false, Pengguna? akun}) =>
    IsianForm(peran: peran, seminar: seminar, sekarang: () => DateTime.utc(2027, 2, 1, 5), akun: akun);

Pengguna _akun({String tanggalLahir = '', bool lengkap = false}) => Pengguna(
  uid: 'u',
  nama: 'Rani',
  email: 'rani@contoh.id',
  peran: Peran.siswa,
  tanggalLahir: tanggalLahir,
  noHp: lengkap ? '081234567890' : '',
  alamat: lengkap ? 'Jalan Contoh Nomor 1' : '',
  kota: lengkap ? 'Kota' : '',
  sekolah: lengkap ? 'SMA' : '',
  kelas: lengkap ? 'Kelas XII' : '',
  minat: lengkap ? const [Minat('UNAIR', 'Kedokteran')] : const [],
);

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
    test('peserta dewasa, peserta di bawah 18, staf, dan seminar: data akun selalu satu bagian pertama', () {
      final dewasa = _isian(PeranProgram.peserta, akun: _akun(tanggalLahir: '2005-01-20'));
      expect(dewasa.bagianTampil, [BagianForm.akun, BagianForm.motivasi, BagianForm.persetujuan]);
      dewasa.pertanyaan = const [Pertanyaan(id: 'asal', label: 'Asal', wajib: false, maks: 100)];
      expect(dewasa.bagianTampil, contains(BagianForm.pertanyaan));
      expect(dewasa.bagianTampil.indexOf(BagianForm.pertanyaan), dewasa.bagianTampil.indexOf(BagianForm.persetujuan) - 1);

      // Wali tidak lagi bagian tersendiri: barisnya ada di kartu Data dari akun.
      final remaja = _isian(PeranProgram.peserta, akun: _akun(tanggalLahir: '2010-05-17'));
      expect(remaja.bagianTampil, [BagianForm.akun, BagianForm.motivasi, BagianForm.persetujuan]);
      expect(remaja.kolomAkun, containsAll([KolomAkun.namaWali, KolomAkun.hpWali, KolomAkun.hubunganWali]));
      expect(dewasa.kolomAkun, isNot(contains(KolomAkun.namaWali)));

      for (final staf in [PeranProgram.tentor, PeranProgram.fasilitator]) {
        expect(_isian(staf).bagianTampil, [BagianForm.akun, BagianForm.kuliah, BagianForm.persetujuan], reason: staf.nilai);
        expect(_isian(staf).kolomAkun, [KolomAkun.nama, KolomAkun.noHp, KolomAkun.alamat, KolomAkun.kota], reason: staf.nilai);
      }
      final seminar = _isian(PeranProgram.peserta, seminar: true);
      expect(seminar.bagianTampil, [BagianForm.akun]);
      expect(seminar.kolomAkun, [KolomAkun.nama, KolomAkun.noHp, KolomAkun.alamat, KolomAkun.kota, KolomAkun.sekolah, KolomAkun.kelas, KolomAkun.minat]);
      for (final f in [dewasa, remaja, seminar]) {
        f.dispose();
      }
    });
  });

  group('ringkasanGalatPerBagian', () {
    test('peserta dengan profil kosong: tiap pesan ditandai bagiannya, urut seperti layar, dan sama dengan ringkasanGalat', () {
      final f = _isian(PeranProgram.peserta, akun: _akun(tanggalLahir: '2010-05-17'))
        ..fotoAkunBelumAda = true
        ..pertanyaan = const [Pertanyaan(id: 'asal', label: 'Asal', wajib: true, maks: 100)];
      final g = f.ringkasanGalatPerBagian();
      expect([for (final x in g) x.pesan], f.ringkasanGalat());
      expect(g.first, (bagian: BagianForm.akun, pesan: 'Nomor HP/WhatsApp belum diisi di profil.'));
      expect(g, containsAll([
        (bagian: BagianForm.akun, pesan: 'Kota/kabupaten belum diisi di profil.'),
        (bagian: BagianForm.akun, pesan: 'Minat jurusan dan kampus belum diisi di profil.'),
        (bagian: BagianForm.akun, pesan: 'Status eligible SNBP belum diisi di profil.'),
        (bagian: BagianForm.akun, pesan: 'Hubungan wali dengan kamu belum diisi di profil.'),
        (bagian: BagianForm.akun, pesan: 'Foto formal belum ada di profil.'),
        (bagian: BagianForm.motivasi, pesan: 'Surat motivasi minimal 100 karakter.'),
        (bagian: BagianForm.pertanyaan, pesan: 'Pertanyaan "Asal" wajib dijawab.'),
        (bagian: BagianForm.persetujuan, pesan: 'Semua persetujuan wajib dicentang.'),
        (bagian: BagianForm.persetujuan, pesan: 'Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.'),
      ]));
      // Nama sah tidak muncul.
      expect(g.map((x) => x.pesan), isNot(contains('Nama lengkap belum diisi di profil.')));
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

    test('tanpa galat: kosong; seminar tidak memeriksa foto formal', () {
      final f = _isian(PeranProgram.peserta, seminar: true, akun: _akun(lengkap: true))..fotoAkunBelumAda = true;
      expect(f.ringkasanGalatPerBagian(), isEmpty);
      expect(f.ringkasanGalat(), isEmpty);
      f.dispose();
    });
  });

  group('kartu bagian bernomor', () {
    testWidgets('peserta: data akun, surat motivasi, pertanyaan, dan persetujuan (4 bagian), lengkap atau belum', (tester) async {
      for (final lengkap in [true, false]) {
        await _pasang(tester, profilLengkap: lengkap);
        expect(_kartu(tester), [for (var i = 1; i <= 4; i++) (i, 4)], reason: 'profil lengkap $lengkap');
        expect(find.descendant(of: _kartuBerjudul('Data dari akun'), matching: find.text('BAGIAN 1 DARI 4')), findsOneWidget);
        expect(find.descendant(of: _kartuBerjudul('Surat motivasi'), matching: find.text('BAGIAN 2 DARI 4')), findsOneWidget);
        expect(find.descendant(of: _kartuBerjudul('Pertanyaan dari panitia'), matching: find.text('BAGIAN 3 DARI 4')), findsOneWidget);
        expect(find.descendant(of: _kartuBerjudul('Persetujuan'), matching: find.text('BAGIAN 4 DARI 4')), findsOneWidget);
        expect(find.text('Sekolah dan minat'), findsNothing);
      }
    });

    testWidgets('peserta di bawah 18: baris wali ada di kartu Data dari akun, jumlah bagian tetap 4', (tester) async {
      await _pasang(tester, tanggalLahir: '2010-05-17');
      expect(_kartu(tester), [for (var i = 1; i <= 4; i++) (i, 4)]);
      expect(find.descendant(of: _kartuBerjudul('Data dari akun'), matching: find.text('Nama orang tua atau wali')), findsOneWidget);
    });

    testWidgets('tentor: 3 bagian tanpa motivasi', (tester) async {
      await _pasang(tester, peran: 'tentor');
      expect(_kartu(tester), [(1, 3), (2, 3), (3, 3)]);
      expect(find.descendant(of: _kartuBerjudul('Kuliah'), matching: find.text('BAGIAN 2 DARI 3')), findsOneWidget);
      // Subjudul di dalam bagian tidak bernomor.
      expect(find.descendant(of: _kartuBerjudul('Mapel yang kamu pilih'), matching: find.textContaining('BAGIAN 2')), findsOneWidget);
      expect(find.textContaining('BAGIAN 4'), findsNothing);
    });

    testWidgets('seminar: satu bagian Data dari akun, lengkap atau belum', (tester) async {
      final s = seminarDaftar();
      await _pasang(tester, program: s);
      expect(_kartu(tester), [(1, 1)]);
      await _pasang(tester, program: s, profilLengkap: false);
      expect(_kartu(tester), [(1, 1)]);
      expect(find.text('Lengkapi di profil'), findsOneWidget);
    });
  });

  group('lompat ke bagian', () {
    testWidgets('kirim gagal: formulir menggulir ke bagian pertama yang galat', (tester) async {
      await _pasang(tester);
      // Data akun dan foto formal lengkap dari profil: galat pertama ada di surat motivasi.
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
      expect(find.descendant(of: ringkasan, matching: find.widgetWithText(TextButton, 'Asal sekolah belum diisi di profil.')), findsOneWidget);
      final baris = find.descendant(of: ringkasan, matching: find.widgetWithText(TextButton, 'Surat motivasi minimal 100 karakter.'));
      expect(baris, findsOneWidget);
      expect(tester.getSize(baris).height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(baris);
      await tester.pumpAndSettle();
      final kartu = _kartuBerjudul('Surat motivasi');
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
      // Data dari akun: nomor HP, alamat, kota, sekolah, kelas, minat, dan status SNBP kosong. Pertanyaan dari panitia tidak
      // wajib: tanda centang.
      expect(find.descendant(of: find.byKey(const ValueKey('indeks-akun')), matching: find.text('7')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('indeks-pertanyaan')), matching: find.byIcon(Icons.check_circle)), findsOneWidget);
      expect(tester.getSize(find.byKey(const ValueKey('indeks-akun'))).height, greaterThanOrEqualTo(48));
    });

    testWidgets('bagian yang sedang dibaca disorot: bagian pertama, lalu ikut gulir dan ketukan', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, lebar: 1280, tinggi: 800);
      baris(String nama) => tester.getSemantics(find.byKey(ValueKey('indeks-$nama')));
      List<String> disorot() => [
        for (final b in BagianForm.values)
          if (find.byKey(ValueKey('indeks-${b.name}')).evaluate().isNotEmpty && baris(b.name).flagsCollection.isSelected == Tristate.isTrue) b.name,
      ];

      expect(disorot(), ['akun']);

      // Gulir sendiri sampai kartu Surat motivasi ada di atas layar: sorotan pindah ke sana.
      final formulir = find.byType(Scrollable).first;
      while (_atasDiViewport(tester, _kartuBerjudul('Surat motivasi')) > 100) {
        await tester.drag(formulir, const Offset(0, -150));
        await tester.pump();
      }
      expect(disorot(), ['motivasi']);

      // Ketuk baris indeks: sorotan langsung pindah dan bertahan selama gulir otomatis.
      await tester.tap(find.byKey(const ValueKey('indeks-pertanyaan')));
      await tester.pump();
      expect(disorot(), ['pertanyaan']);
      await tester.pumpAndSettle();
      expect(disorot(), ['pertanyaan']);

      // Ujung bawah formulir: bagian terakhir disorot walau kartunya pendek.
      await tester.drag(formulir, const Offset(0, -20000));
      await tester.pumpAndSettle();
      expect(disorot(), ['persetujuan']);
      semantik.dispose();
    });
  });
}
