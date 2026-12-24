import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/dialog_hapus.dart';
import 'package:portal/halaman/bimbel/privasi/dialog_ketik.dart';
import 'package:portal/widget/umum.dart';

// Konfirmasi "ketik kata untuk melanjutkan" di tiga tempat (Data saya, widget umum, dan hapus pendaftar oleh admin) harus
// memaafkan huruf besar atau kecil dan spasi di tepi, memberi petunjuk, dan menjelaskan ketikan yang salah.

typedef _Buka = Future<bool> Function(BuildContext context);

class _Kasus {
  const _Kasus(this.nama, this.buka, {required this.kata, required this.ya});

  final String nama;
  final _Buka buka;
  final String kata;
  final String ya;
}

final List<_Kasus> _kasus = [
  _Kasus(
    'konfirmasiKetikGulir (Data saya)',
    (c) => konfirmasiKetikGulir(c, judul: 'Keluar dari program?', isi: 'Isi dialog.', ya: 'Keluar dari program', kata: 'KELUAR'),
    kata: 'KELUAR',
    ya: 'Keluar dari program',
  ),
  _Kasus(
    'konfirmasiKetik (widget umum)',
    (c) => konfirmasiKetik(c, judul: 'Hapus akun?', isi: 'Isi dialog.', ya: 'Hapus akun'),
    kata: 'HAPUS',
    ya: 'Hapus akun',
  ),
  _Kasus(
    'konfirmasiHapusPendaftar (admin)',
    (c) => konfirmasiHapusPendaftar(c, judul: 'Hapus data Siti?', isi: 'Isi dialog.'),
    kata: 'HAPUS',
    ya: 'Hapus data',
  ),
];

/// Pasang aplikasi kecil dengan satu tombol "Buka" yang membuka dialog lewat [buka]; hasilnya dicatat di [hasil].
Future<void> _bukaDialog(WidgetTester tester, _Buka buka, List<bool> hasil, {double lebar = 390, double tinggi = 844, double skala = 1.0}) async {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(onPressed: () async => hasil.add(await buka(context)), child: const Text('Buka')),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka'));
  await tester.pumpAndSettle();
}

Finder _tombolYa() => find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton));

bool _aktif(WidgetTester tester) => tester.widget<FilledButton>(_tombolYa()).onPressed != null;

Future<void> _ketik(WidgetTester tester, String teks) async {
  await tester.enterText(find.byType(TextField), teks);
  await tester.pump();
}

String _huruf(String kata) => kata[0] + kata.substring(1).toLowerCase();

void main() {
  group('pencocokan', () {
    test('ketikanCocok tidak peka huruf dan mengabaikan spasi di tepi', () {
      expect(ketikanCocok('hapus', 'HAPUS'), isTrue);
      expect(ketikanCocok('Hapus', 'HAPUS'), isTrue);
      expect(ketikanCocok('  hApUs \n', 'HAPUS'), isTrue);
      expect(ketikanCocok('bimbel utbk 2027', 'Bimbel UTBK 2027'), isTrue);
      expect(ketikanCocok('', 'HAPUS'), isFalse);
      expect(ketikanCocok('hapuss', 'HAPUS'), isFalse);
      expect(ketikanCocok('hap us', 'HAPUS'), isFalse);
    });

    test('galatKetikan: kosong dan awalan kata belum salah, selebihnya diberi pesan', () {
      expect(galatKetikan('', 'KELUAR'), isNull);
      expect(galatKetikan('  ', 'KELUAR'), isNull);
      expect(galatKetikan('kel', 'KELUAR'), isNull);
      expect(galatKetikan('keluar', 'KELUAR'), isNull);
      expect(galatKetikan('KELUAR ', 'KELUAR'), isNull);
      expect(galatKetikan('kelar', 'KELUAR'), contains('KELUAR'));
      expect(galatKetikan('keluarr', 'KELUAR'), isNotNull);
      expect(galatKetikan('hapus', 'KELUAR'), isNotNull);
    });
  });

  for (final k in _kasus) {
    group(k.nama, () {
      testWidgets('petunjuk menyebut kata yang harus diketik', (tester) async {
        await _bukaDialog(tester, k.buka, []);
        expect(find.textContaining('Ketik ${k.kata} untuk melanjutkan', findRichText: true), findsWidgets);
        expect(find.text('Huruf besar atau kecil sama saja.'), findsOneWidget);
        expect(_aktif(tester), isFalse);
      });

      testWidgets('huruf besar, huruf kecil, dan spasi di tepi sama saja', (tester) async {
        await _bukaDialog(tester, k.buka, []);
        for (final ketikan in [k.kata, k.kata.toLowerCase(), _huruf(k.kata), '  ${k.kata.toLowerCase()}  ']) {
          await _ketik(tester, ketikan);
          expect(_aktif(tester), isTrue, reason: '"$ketikan"');
        }
      });

      testWidgets('ketikan yang salah diberi pesan dan tombol tetap nonaktif; awalan belum dianggap salah', (tester) async {
        await _bukaDialog(tester, k.buka, []);
        expect(find.textContaining('Belum sama dengan'), findsNothing);

        await _ketik(tester, k.kata.substring(0, 2).toLowerCase());
        expect(find.textContaining('Belum sama dengan'), findsNothing);
        expect(_aktif(tester), isFalse);

        await _ketik(tester, '${k.kata.toLowerCase()}x');
        expect(find.textContaining('Belum sama dengan "${k.kata}"'), findsOneWidget);
        expect(_aktif(tester), isFalse);

        await _ketik(tester, k.kata.toLowerCase());
        expect(find.textContaining('Belum sama dengan'), findsNothing);
        expect(_aktif(tester), isTrue);
      });

      testWidgets('keyboard ponsel memakai huruf besar untuk kata berhuruf besar', (tester) async {
        await _bukaDialog(tester, k.buka, []);
        expect(tester.widget<TextField>(find.byType(TextField)).textCapitalization, TextCapitalization.characters);
      });

      testWidgets('batal mengembalikan false dan tombol utama mengembalikan true', (tester) async {
        final hasil = <bool>[];
        await _bukaDialog(tester, k.buka, hasil);
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(hasil, [false]);

        await tester.tap(find.text('Buka'));
        await tester.pumpAndSettle();
        await _ketik(tester, k.kata.toLowerCase());
        await tester.tap(find.text(k.ya));
        await tester.pumpAndSettle();
        expect(hasil, [false, true]);
      });

      testWidgets('muat di layar terkecil dengan teks terbesar, juga saat pesan galat tampil', (tester) async {
        await _bukaDialog(tester, k.buka, [], lebar: 360, tinggi: 640, skala: 2.0);
        await _ketik(tester, 'salah');
        expect(find.textContaining('Belum sama dengan'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('konfirmasiKetikGulir: pembaca layar membacakan kata yang harus diketik', (tester) async {
    await _bukaDialog(tester, _kasus.first.buka, []);
    expect(find.semantics.byLabel('Ketik KELUAR untuk melanjutkan.'), findsOne);
  });

  group('konfirmasiKetik dengan judul program sebagai kata', () {
    const judul = 'Bimbel UTBK Angkatan Contoh';
    Future<bool> buka(BuildContext c) => konfirmasiKetik(c, judul: 'Hapus program?', isi: 'Isi dialog.', ya: 'Hapus program', kata: judul);

    testWidgets('judul campuran huruf: tanpa peka huruf, keyboard tidak dipaksa huruf besar', (tester) async {
      await _bukaDialog(tester, buka, []);
      expect(tester.widget<TextField>(find.byType(TextField)).textCapitalization, TextCapitalization.none);
      await _ketik(tester, 'bimbel utbk angkatan contoh');
      expect(_aktif(tester), isTrue);
      await _ketik(tester, judul);
      expect(_aktif(tester), isTrue);
    });

    testWidgets('judul yang salah diberi pesan dan tombol nonaktif', (tester) async {
      await _bukaDialog(tester, buka, []);
      await _ketik(tester, 'judul salah');
      expect(find.textContaining('Belum sama dengan'), findsOneWidget);
      expect(_aktif(tester), isFalse);
    });
  });
}
