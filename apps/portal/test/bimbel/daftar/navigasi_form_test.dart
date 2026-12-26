import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Pengguna;
import 'package:portal/halaman/bimbel/daftar/form/isian_form.dart';
import 'package:portal/halaman/bimbel/daftar/form/kolom.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_form_daftar.dart';

import '../bantu/bantu_telusur.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';

// Formulir pendaftaran bernomor: kartu "Bagian n dari N" menurut peran, ringkasan galat per bagian, lompatan dari ringkasan
// ke isiannya dan dari indeks bagian ke kartunya, dan indeks bagian yang hanya tampil di layar selebar 1000 dp atau lebih.

IsianForm _isian(PeranProgram peran, {bool seminar = false, Pengguna? akun}) =>
    IsianForm(peran: peran, seminar: seminar, sekarang: () => DateTime.utc(2027, 2, 1, 5), akun: akun);

/// Program contoh dengan satu pertanyaan teks wajib untuk peserta.
ProgramBimbel _programWajib() => programDaftar(
  timpa: {
    'pendaftaran': {
      'peserta': {
        'info': '',
        'pertanyaan': [
          {'id': 'asal', 'label': 'Asal', 'jenis': 'teks', 'wajib': true, 'maks': 100},
        ],
        'jenjang': ['sma', 'gapYear'],
      },
    },
  },
);

const String _galatAsal = 'Pertanyaan "Asal" wajib diisi.';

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
    pengguna: penggunaLengkap(
      tanggalLahir: tanggalLahir,
      jenjang: peran == 'peserta' ? Kontrak.jenjangSma : Kontrak.jenjangS1,
      kota: profilLengkap ? 'Kota Contoh' : '',
    ),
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
  // Selama tampil, pesan bawahnya menutupi tombol kirim.
  await tutupPesan(tester);
}

void main() {
  setUpAll(siapkanLokal);

  group('bagian yang tampil', () {
    test('profil selalu bagian pertama dan persetujuan terakhir; staf dan pertanyaan di antaranya', () {
      final peserta = _isian(PeranProgram.peserta, akun: penggunaLengkap());
      expect(peserta.bagianTampil, [BagianForm.akun, BagianForm.persetujuan]);
      peserta.pertanyaan = const [Pertanyaan(id: 'asal', label: 'Asal', wajib: false, maks: 100)];
      expect(peserta.bagianTampil, [BagianForm.akun, BagianForm.pertanyaan, BagianForm.persetujuan]);
      for (final peran in [PeranProgram.tentor, PeranProgram.fasilitator]) {
        final staf = _isian(peran);
        expect(staf.bagianTampil, [BagianForm.akun, BagianForm.staf, BagianForm.persetujuan], reason: peran.nilai);
        staf.dispose();
      }
      final seminar = _isian(PeranProgram.peserta, seminar: true);
      expect(seminar.bagianTampil, [BagianForm.akun, BagianForm.persetujuan]);
      peserta.dispose();
      seminar.dispose();
    });
  });

  group('ringkasanGalatPerBagian', () {
    test('tiap pesan ditandai bagiannya, urut seperti layar, dan sama dengan ringkasanGalat', () {
      final f = _isian(PeranProgram.peserta, akun: penggunaLengkap(tanggalLahir: '2010-05-17', kota: ''))
        ..pertanyaan = const [Pertanyaan(id: 'asal', label: 'Asal', wajib: true, maks: 100)];
      final g = f.ringkasanGalatPerBagian();
      expect([for (final x in g) x.pesan], f.ringkasanGalat());
      expect(g, [
        (bagian: BagianForm.akun, kolom: 'akun', pesan: pesanProfilBelumLengkap),
        (bagian: BagianForm.pertanyaan, kolom: 'tanya/asal', pesan: _galatAsal),
        (bagian: BagianForm.persetujuan, kolom: 'setuju-data', pesan: pesanSemuaPersetujuan),
        (bagian: BagianForm.persetujuan, kolom: 'setuju-izin-orang-tua', pesan: pesanIzinOrangTua),
      ]);
      expect(f.bagianTampil, containsAll({for (final x in g) x.bagian}));
      f.dispose();
    });

    test('staf: mapel di bagian staf, kesanggupan di bagian persetujuan', () {
      final f = _isian(PeranProgram.tentor, akun: penggunaLengkap(jenjang: Kontrak.jenjangS1));
      final g = f.ringkasanGalatPerBagian();
      expect(g, contains((bagian: BagianForm.staf, kolom: 'mapel', pesan: 'Pilih 1 sampai 3 mapel.')));
      expect(g, contains((bagian: BagianForm.persetujuan, kolom: 'setuju-kesanggupan', pesan: pesanKesanggupan)));
      final urutan = [for (final x in g) x.bagian.index];
      expect(urutan, orderedEquals([...urutan]..sort()));
      f.dispose();
    });

    test('persetujuan umum menunjuk kotak pertama yang belum dicentang', () {
      for (final (nama, peran, seminar, urutan) in [
        ('peserta', PeranProgram.peserta, false, ['setuju-data', 'setuju-rekaman', 'setuju-kontrak']),
        ('tentor', PeranProgram.tentor, false, ['setuju-data', 'setuju-rekaman']),
        ('seminar', PeranProgram.peserta, true, ['setuju-data']),
      ]) {
        final f = _isian(peran, seminar: seminar, akun: penggunaLengkap());
        final centang = {
          'setuju-data': (bool v) => f.setujuData = v,
          'setuju-rekaman': (bool v) => f.setujuRekaman = v,
          'setuju-kontrak': (bool v) => f.setujuKontrak = v,
        };
        // Kotak sebelum yang diuji dicentang, kotak sesudahnya belum.
        for (final (i, kolom) in urutan.indexed) {
          for (final (j, k) in urutan.indexed) {
            centang[k]!(j < i);
          }
          expect(f.ringkasanGalatPerBagian(), contains((bagian: BagianForm.persetujuan, kolom: kolom, pesan: pesanSemuaPersetujuan)), reason: '$nama $kolom');
        }
        for (final k in urutan) {
          centang[k]!(true);
        }
        expect(f.ringkasanGalat(), isNot(contains(pesanSemuaPersetujuan)), reason: nama);
        f.dispose();
      }
    });

    test('tanpa galat: kosong', () {
      final f = _isian(PeranProgram.peserta, seminar: true, akun: penggunaLengkap())..setujuData = true;
      expect(f.ringkasanGalatPerBagian(), isEmpty);
      expect(f.ringkasanGalat(), isEmpty);
      f.dispose();
    });
  });

  group('kartu bagian bernomor', () {
    testWidgets('peserta: profil, pertanyaan, dan persetujuan (3 bagian), lengkap atau belum', (tester) async {
      for (final lengkap in [true, false]) {
        await _pasang(tester, profilLengkap: lengkap);
        expect(_kartu(tester), [(1, 3), (2, 3), (3, 3)], reason: 'profil lengkap $lengkap');
        expect(find.descendant(of: _kartuBerjudul('Data dari profil'), matching: find.text('BAGIAN 1 DARI 3')), findsOneWidget);
        expect(find.descendant(of: _kartuBerjudul('Pertanyaan dari panitia'), matching: find.text('BAGIAN 2 DARI 3')), findsOneWidget);
        expect(find.descendant(of: _kartuBerjudul('Persetujuan'), matching: find.text('BAGIAN 3 DARI 3')), findsOneWidget);
      }
    });

    testWidgets('tentor: 3 bagian', (tester) async {
      await _pasang(tester, peran: 'tentor');
      expect(_kartu(tester), [(1, 3), (2, 3), (3, 3)]);
      expect(find.descendant(of: _kartuBerjudul('Mapel dan pengalaman'), matching: find.text('BAGIAN 2 DARI 3')), findsOneWidget);
      expect(find.textContaining('BAGIAN 4'), findsNothing);
    });

    testWidgets('seminar: profil dan persetujuan', (tester) async {
      final s = seminarDaftar();
      await _pasang(tester, program: s);
      expect(_kartu(tester), [(1, 2), (2, 2)]);
      await _pasang(tester, program: s, profilLengkap: false);
      expect(_kartu(tester), [(1, 2), (2, 2)]);
      expect(find.text('Lengkapi di profil'), findsOneWidget);
    });
  });

  group('lompat ke isian yang salah', () {
    testWidgets('kirim gagal: formulir menggulir ke isian pertama yang salah', (tester) async {
      await _pasang(tester, program: _programWajib());
      await _kirim(tester);
      final atas = _atasDiViewport(tester, find.text('Asal\u00A0*'));
      expect(atas, inInclusiveRange(0, 120), reason: 'pertanyaannya berada di dekat tepi atas, posisi $atas');
      expect(find.byKey(const ValueKey('ringkasan-galat')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ketuk baris ringkasan: isiannya digulir ke atas layar', (tester) async {
      await _pasang(tester, program: _programWajib(), profilLengkap: false);
      await _kirim(tester);
      final ringkasan = find.byKey(const ValueKey('ringkasan-galat'));
      expect(find.descendant(of: ringkasan, matching: find.widgetWithText(TextButton, pesanProfilBelumLengkap)), findsOneWidget);
      final baris = find.descendant(of: ringkasan, matching: find.widgetWithText(TextButton, _galatAsal));
      expect(baris, findsOneWidget);
      expect(tester.getSize(baris).height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(baris);
      await tester.pumpAndSettle();
      final isian = find.text('Asal\u00A0*');
      expect(_atasDiViewport(tester, isian), isNot(inInclusiveRange(0, 120)), reason: 'sebelum diketuk, isiannya jauh dari tepi atas');
      await tester.tap(baris);
      await tester.pumpAndSettle();
      final atas = _atasDiViewport(tester, isian);
      expect(atas, inInclusiveRange(0, 120), reason: 'posisi $atas');
    });

    testWidgets('tiap baris ringkasan menuju isiannya sendiri', (tester) async {
      final tentor = {
        'buka': DateTime.utc(2027, 1, 5),
        'tutup': DateTime.utc(2027, 2, 20),
        'kuota': 14,
        'info': '',
        'pertanyaan': [
          for (final id in ['satu', 'dua']) {'id': id, 'label': 'Tanya $id', 'jenis': 'teks', 'wajib': true, 'maks': 100},
        ],
        'jenjang': ['s1'],
      };
      await _pasang(tester, peran: 'tentor', profilLengkap: false, program: programDaftar(timpa: {'pendaftaran': {'tentor': tentor}}));
      await isi(tester, 'isian-pengalaman', 'x' * (Kontrak.batasPengalamanMaks + 1));
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('setuju-data')), matching: find.byType(Checkbox)));
      await _kirim(tester);
      final ringkasan = find.byKey(const ValueKey('ringkasan-galat'));
      final baris = {
        pesanProfilBelumLengkap: 'akun-belum-lengkap',
        'Pilih 1 sampai 3 mapel.': 'mapel-pu',
        'Pengalaman terlalu panjang (maksimal ${Kontrak.batasPengalamanMaks} karakter).': 'isian-pengalaman',
        'Pertanyaan "Tanya satu" wajib diisi.': 'pertanyaan-satu',
        'Pertanyaan "Tanya dua" wajib diisi.': 'pertanyaan-dua',
        pesanSemuaPersetujuan: 'setuju-rekaman',
        pesanKesanggupan: 'setuju-kesanggupan',
      };
      expect(find.descendant(of: ringkasan, matching: find.byType(TextButton)), findsNWidgets(baris.length));
      for (final MapEntry(key: pesan, value: kunci) in baris.entries) {
        await ketuk(tester, find.descendant(of: ringkasan, matching: find.widgetWithText(TextButton, pesan)));
        final atas = _atasDiViewport(tester, find.byKey(ValueKey(kunci)));
        expect(atas, inInclusiveRange(0, 200), reason: '$pesan, posisi $atas');
      }
    });

    testWidgets('gerakan dikurangi: lompatan langsung tanpa animasi', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _pasang(tester, program: _programWajib(), profilLengkap: false);
      await _kirim(tester);
      final baris = find.descendant(of: find.byKey(const ValueKey('ringkasan-galat')), matching: find.widgetWithText(TextButton, _galatAsal));
      await tester.ensureVisible(baris);
      await tester.pumpAndSettle();
      await tester.tap(baris);
      await tester.pump();
      expect(_atasDiViewport(tester, find.text('Asal\u00A0*')), inInclusiveRange(0, 120));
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
      // Profil belum lengkap: satu galat. Pertanyaan dari panitia tidak wajib: tanda centang.
      // Dua angka "1" di baris pertama: nomor bagian dan jumlah galatnya.
      expect(find.descendant(of: find.byKey(const ValueKey('indeks-akun')), matching: find.byIcon(Icons.error_outline)), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('indeks-akun')), matching: find.text('1')), findsNWidgets(2));
      expect(find.descendant(of: find.byKey(const ValueKey('indeks-pertanyaan')), matching: find.byIcon(Icons.check_circle)), findsOneWidget);
      expect(tester.getSize(find.byKey(const ValueKey('indeks-akun'))).height, greaterThanOrEqualTo(48));
    });

    testWidgets('baris indeks bisa diaktifkan pembaca layar', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, lebar: 1280, tinggi: 800);
      tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Bagian \d+: Persetujuan')));
      await tester.pumpAndSettle();
      expect(_atasDiViewport(tester, _kartuBerjudul('Persetujuan')), inInclusiveRange(0, 100));
      semantik.dispose();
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

      // Gulir sendiri sampai kartu pertanyaan ada di atas layar: sorotan pindah ke sana.
      final formulir = find.byType(Scrollable).first;
      while (_atasDiViewport(tester, _kartuBerjudul('Pertanyaan dari panitia')) > 100) {
        await tester.drag(formulir, const Offset(0, -150));
        await tester.pump();
      }
      expect(disorot(), ['pertanyaan']);

      // Ketuk baris indeks: sorotan langsung pindah dan bertahan selama gulir otomatis.
      await tester.tap(find.byKey(const ValueKey('indeks-akun')));
      await tester.pump();
      expect(disorot(), ['akun']);
      await tester.pumpAndSettle();
      expect(disorot(), ['akun']);

      // Ujung bawah formulir: bagian terakhir disorot walau kartunya pendek.
      await tester.drag(formulir, const Offset(0, -20000));
      await tester.pumpAndSettle();
      expect(disorot(), ['persetujuan']);
      semantik.dispose();
    });
  });
}
