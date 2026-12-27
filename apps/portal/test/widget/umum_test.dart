import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/layanan/batas_tulis.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/bilah_aksi.dart';
import 'package:portal/widget/pertanyaan.dart';
import 'package:portal/widget/spanduk.dart';
import 'package:portal/widget/umum.dart';

// Widget dan fungsi bersama di lib/widget/umum.dart yang dipakai hampir semua halaman.

void _aturLayar(WidgetTester tester, {double lebar = 390, double tinggi = 844}) {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pasang(WidgetTester tester, Widget isi, {double lebar = 390, double tinggi = 844, double skala = 1}) async {
  _aturLayar(tester, lebar: lebar, tinggi: tinggi);
  await tester.pumpWidget(
    MaterialApp(
      theme: buatTema(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      home: Scaffold(body: isi),
    ),
  );
}

/// Kolom isian dan tombol "Simpan" yang bertanya lewat [konfirmasi] dulu, seperti editor kabar. [matikan]: kolom dan tombolnya
/// mati begitu dijawab ya (sedang menyimpan). [tombolDiAtas]: tombolnya ada di bilah atas, jadi mati lebih dulu daripada kolomnya.
class _FormulirBertanya extends StatefulWidget {
  const _FormulirBertanya({required this.fokusKolom, required this.fokusTombol, required this.matikan, this.tombolDiAtas = false});

  final FocusNode fokusKolom;
  final FocusNode fokusTombol;
  final bool matikan;
  final bool tombolDiAtas;

  @override
  State<_FormulirBertanya> createState() => _FormulirBertanyaState();
}

class _FormulirBertanyaState extends State<_FormulirBertanya> {
  bool _sibuk = false;
  bool? jawaban;

  Future<void> _simpan() async {
    final ya = await konfirmasi(context, judul: 'Simpan perubahan?', isi: 'Kabar ini sudah terbit.', ya: 'Simpan');
    setState(() {
      jawaban = ya;
      _sibuk = ya && widget.matikan;
    });
  }

  @override
  Widget build(BuildContext context) {
    final kolom = TextField(focusNode: widget.fokusKolom, enabled: !_sibuk, decoration: const InputDecoration(labelText: 'Judul'));
    final tombol = TextButton(focusNode: widget.fokusTombol, onPressed: _sibuk ? null : _simpan, child: const Text('Simpan kabar'));
    return Column(children: widget.tombolDiAtas ? [tombol, kolom] : [kolom, tombol]);
  }
}

void main() {
  group('Lebar dan BilahAksi di dalam KolomHalaman (A-211)', () {
    const isi = Key('isi');
    const tombol = Key('tombol');
    Widget halaman(double maks) => Column(
      children: [
        Expanded(
          child: ListView(children: [Lebar(maks: maks, child: const SizedBox(key: isi, width: double.infinity, height: 40))]),
        ),
        BilahAksi(maks: maks, keterangan: const Text('Tersimpan'), aksi: [FilledButton(key: tombol, onPressed: () {}, child: const Text('Simpan'))]),
      ],
    );

    testWidgets('tanpa KolomHalaman isinya di tengah layar', (tester) async {
      for (final maks in [760.0, 1100.0]) {
        await _pasang(tester, halaman(maks), lebar: 1920, tinggi: 1080);
        final kotak = tester.getRect(find.byKey(isi));
        expect(kotak.center.dx, 960, reason: '$maks');
        expect(kotak.width, maks - 48, reason: '$maks');
        expect(tester.getTopLeft(find.text('Tersimpan')).dx, kotak.left, reason: '$maks');
        expect(tester.getTopRight(find.byKey(tombol)).dx, kotak.right, reason: '$maks');
      }
    });

    testWidgets('di dalam KolomHalaman tepi kirinya sama, berapa pun lebar isinya', (tester) async {
      for (final (layar, awal) in const [(1920.0, 434.0), (800.0, 24.0), (390.0, 16.0)]) {
        for (final maks in [760.0, 900.0, 1100.0]) {
          await _pasang(tester, KolomHalaman(lebar: 1100, child: halaman(maks)), lebar: layar, tinggi: 1080);
          final kotak = tester.getRect(find.byKey(isi));
          expect(kotak.left, awal, reason: 'layar $layar, isi $maks');
          expect(tester.getTopLeft(find.text('Tersimpan')).dx, awal, reason: 'layar $layar, isi $maks');
          expect(tester.getTopRight(find.byKey(tombol)).dx, kotak.right, reason: 'layar $layar, isi $maks');
          expect(tester.getSize(find.byType(BilahAksi)).width, layar, reason: 'garis dan latarnya selebar halaman');
        }
      }
    });

    testWidgets('BilahAksi ber-maks setinggi yang tanpa maks, juga sebagai bilah bawah Scaffold', (tester) async {
      _aturLayar(tester, lebar: 1920, tinggi: 1080);
      final tinggi = <double>[];
      for (final maks in [null, 760.0]) {
        for (final kolom in [false, true]) {
          final bilah = BilahAksi(maks: maks, aksi: [FilledButton(onPressed: () {}, child: const Text('Simpan'))]);
          await tester.pumpWidget(
            MaterialApp(theme: buatTema(), home: Scaffold(bottomNavigationBar: kolom ? KolomHalaman(lebar: 1100, child: bilah) : bilah)),
          );
          tinggi.add(tester.getSize(find.byType(BilahAksi)).height);
        }
      }
      expect(tinggi.toSet(), hasLength(1), reason: '$tinggi');
      expect(tinggi.first, lessThan(100));
    });
  });

  group('konfirmasi: fokus', () {
    late FocusNode kolom;
    late FocusNode tombol;
    setUp(() {
      kolom = FocusNode();
      tombol = FocusNode();
      addTearDown(kolom.dispose);
      addTearDown(tombol.dispose);
    });

    Future<_FormulirBertanyaState> buka(WidgetTester tester, {required bool dariKolom, bool matikan = false}) async {
      await _pasang(tester, _FormulirBertanya(fokusKolom: kolom, fokusTombol: tombol, matikan: matikan));
      if (dariKolom) {
        await tester.enterText(find.byType(TextField), 'Judul baru');
        await tester.pump();
        expect(kolom.hasPrimaryFocus, isTrue);
        // Ketukan pembaca layar datang tanpa peristiwa sentuh, jadi kolomnya tetap memegang fokus halaman.
        tester.semantics.tap(find.semantics.byLabel('Simpan kabar'));
      } else {
        tombol.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      }
      await tester.pumpAndSettle();
      expect(find.text('Simpan perubahan?'), findsOneWidget);
      return tester.state<_FormulirBertanyaState>(find.byType(_FormulirBertanya));
    }

    bool terfokus(WidgetTester tester, String teksTombol) => Focus.of(tester.element(find.text(teksTombol))).hasPrimaryFocus;

    testWidgets('fokus awal di Batal: Enter yang tidak sengaja tidak menjalankan tindakannya', (tester) async {
      final s = await buka(tester, dariKolom: false);
      expect(terfokus(tester, 'Batal'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(s.jawaban, isFalse);
      expect(tombol.hasPrimaryFocus, isTrue, reason: 'pemakai papan ketik kembali ke tombol yang tadi ditekan');
    });

    testWidgets('Tab lalu Enter menjawab ya', (tester) async {
      final s = await buka(tester, dariKolom: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(terfokus(tester, 'Simpan'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(s.jawaban, isTrue);
    });

    testWidgets('Escape menutup dialog tanpa menjalankan tindakannya', (tester) async {
      final s = await buka(tester, dariKolom: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Simpan perubahan?'), findsNothing);
      expect(s.jawaban, isFalse);
    });

    testWidgets('dijawab ya: kolom yang tadi diketik tidak mendapat fokus lagi', (tester) async {
      final s = await buka(tester, dariKolom: true);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(s.jawaban, isTrue);
      expect(kolom.hasFocus, isFalse);
    });

    testWidgets('dijawab ya lalu kolomnya dimatikan: tidak pernah sempat berfokus lagi, dan isinya tetap', (tester) async {
      final s = await buka(tester, dariKolom: true, matikan: true);
      var berfokus = false;
      kolom.addListener(() => berfokus = berfokus || kolom.hasFocus);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(s.jawaban, isTrue);
      expect(berfokus, isFalse, reason: 'mesin teks web gagal menyunting kolom yang fokusnya dipulihkan tepat saat dimatikan');
      expect(tester.takeException(), isNull);
      expect(find.text('Judul baru'), findsOneWidget);
    });

    /// Isi kolomnya, pindah ke tombolnya (Tab, atau ketukan yang memindahkan fokus saat pembaca layar menyala), lalu tekan.
    Future<_FormulirBertanyaState> bukaDariTombol(WidgetTester tester, {required bool matikan}) async {
      await _pasang(tester, _FormulirBertanya(fokusKolom: kolom, fokusTombol: tombol, matikan: matikan, tombolDiAtas: true));
      await tester.enterText(find.byType(TextField), 'Judul baru');
      tombol.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Simpan perubahan?'), findsOneWidget);
      return tester.state<_FormulirBertanyaState>(find.byType(_FormulirBertanya));
    }

    testWidgets('fokusnya sudah di tombol, lalu tombol dan kolom dimatikan bersama: kolomnya tidak pernah berfokus', (tester) async {
      final s = await bukaDariTombol(tester, matikan: true);
      var berfokus = false;
      kolom.addListener(() => berfokus = berfokus || kolom.hasFocus);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(s.jawaban, isTrue);
      expect(berfokus, isFalse, reason: 'tombol yang mati mengembalikan fokus ke kolom sebelumnya, yang ikut mati: di web kolomnya terkunci');
      expect(find.text('Judul baru'), findsOneWidget);
    });

    testWidgets('dijawab ya dan tombolnya tetap aktif: pemakai papan ketik kembali ke tombol itu', (tester) async {
      final s = await bukaDariTombol(tester, matikan: false);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(s.jawaban, isTrue);
      expect(tombol.hasPrimaryFocus, isTrue);
    });

    testWidgets('dijawab Batal: kolom yang tadi diketik mendapat fokusnya lagi', (tester) async {
      final s = await buka(tester, dariKolom: true);
      expect(kolom.hasFocus, isFalse, reason: 'keyboard ponsel tertutup selama dialog terbuka');
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(s.jawaban, isFalse);
      expect(kolom.hasPrimaryFocus, isTrue);
    });
  });

  group('pesan bawah', () {
    Future<void> tampilkan(WidgetTester tester, String pesan, {bool galat = false, Duration? lama}) async {
      await _pasang(tester, Builder(builder: (c) => TextButton(onPressed: () => tampilkanPesan(c, pesan, galat: galat, lama: lama), child: const Text('tampilkan'))));
      await tester.tap(find.text('tampilkan'));
      await tester.pumpAndSettle();
      expect(find.text(pesan), findsOneWidget);
    }

    /// Majukan jam, lalu selesaikan gerak menutup bila waktunya habis.
    Future<void> maju(WidgetTester tester, Duration lama) async {
      await tester.pump(lama);
      await tester.pumpAndSettle();
    }

    final tutup = find.descendant(of: find.byType(SnackBar), matching: find.byIcon(Icons.close));

    testWidgets('pesan galat yang panjang masih terbaca pada detik ke-10, lalu hilang sendiri', (tester) async {
      final pesan = galatTulisTertunda.pesan;
      expect(pesan.length, greaterThan(100));
      await tampilkan(tester, pesan, galat: true);
      await maju(tester, const Duration(seconds: 10));
      expect(find.text(pesan), findsOneWidget);
      await maju(tester, const Duration(seconds: 5));
      expect(find.text(pesan), findsNothing);
    });

    testWidgets('pesan galat yang pendek tampil enam detik dan bisa ditutup lewat ikonnya', (tester) async {
      await tampilkan(tester, 'Judul tidak boleh kosong.', galat: true);
      await maju(tester, const Duration(seconds: 5));
      expect(find.text('Judul tidak boleh kosong.'), findsOneWidget);
      expect(tester.widget<Icon>(tutup).color ?? IconTheme.of(tester.element(tutup)).color, Colors.white, reason: 'terbaca di latar merah');
      await tester.tap(tutup);
      await tester.pumpAndSettle();
      expect(find.text('Judul tidak boleh kosong.'), findsNothing);
    });

    testWidgets('pesan biasa tetap empat detik, tanpa ikon tutup', (tester) async {
      await tampilkan(tester, 'Perubahan disimpan.');
      expect(tutup, findsNothing);
      await maju(tester, const Duration(seconds: 4));
      expect(find.text('Perubahan disimpan.'), findsNothing);
    });

    testWidgets('lama yang diminta dihormati, juga untuk galat', (tester) async {
      await tampilkan(tester, galatTulisTertunda.pesan, galat: true, lama: const Duration(seconds: 4));
      await maju(tester, const Duration(seconds: 3));
      expect(find.text(galatTulisTertunda.pesan), findsOneWidget);
      await maju(tester, const Duration(seconds: 1));
      expect(find.text(galatTulisTertunda.pesan), findsNothing);
    });

    test('pesan galat dibuat lewat tampilkanPesan, jadi lamanya sama di semua halaman', () {
      final galatSendiri = RegExp(r'(?<![A-Za-z0-9_])SnackBar\([^;]*Warna\.salah');
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.endsWith('widget/umum.dart'))) {
        expect(galatSendiri.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
      }
    });
  });

  group('tunjukkanDiLayar', () {
    final kunci = GlobalKey();
    late FocusNode fokus;
    setUp(() {
      fokus = FocusNode();
      addTearDown(fokus.dispose);
    });

    /// Daftar setinggi 3000 dengan sasaran di 1500.
    Future<ScrollPosition> pasang(WidgetTester tester) async {
      await _pasang(
        tester,
        SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 1500),
              Focus(focusNode: fokus, child: SizedBox(key: kunci, height: 40, width: 40)),
              const SizedBox(height: 1460),
            ],
          ),
        ),
      );
      return tester.state<ScrollableState>(find.byType(Scrollable)).position;
    }

    testWidgets('pembaca layar menyala: langsung sampai tanpa gerak, tepi atasnya di 10% layar, lalu fokus pindah', (tester) async {
      final posisi = await pasang(tester);
      final selesai = tunjukkanDiLayar(kunci.currentContext, fokus: fokus);
      expect(posisi.pixels, closeTo(1500 - 0.1 * (844 - 40), 0.1));
      await selesai;
      await tester.pump();
      expect(fokus.hasPrimaryFocus, isTrue);
    });

    testWidgets('gerakan dikurangi: langsung sampai, di posisi yang diminta', semanticsEnabled: false, (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final posisi = await pasang(tester);
      await tunjukkanDiLayar(kunci.currentContext, posisi: 0);
      expect(posisi.pixels, 1500);
      expect(fokus.hasFocus, isFalse, reason: 'fokus hanya pindah bila diminta');
    });

    testWidgets('selain itu bergeser halus, dan fokus baru pindah sesudah sampai', semanticsEnabled: false, (tester) async {
      final posisi = await pasang(tester);
      unawaited(tunjukkanDiLayar(kunci.currentContext, posisi: 0, fokus: fokus));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(posisi.pixels, inExclusiveRange(0, 1500));
      expect(fokus.hasFocus, isFalse);
      await tester.pumpAndSettle();
      expect(posisi.pixels, 1500);
      expect(fokus.hasPrimaryFocus, isTrue);
    });

    testWidgets('sasaran yang tidak ada atau sudah dilepas: tidak melakukan apa pun', (tester) async {
      await tunjukkanDiLayar(null, fokus: fokus);
      await pasang(tester);
      final lama = kunci.currentContext!;
      await tester.pumpWidget(const SizedBox());
      await tunjukkanDiLayar(lama, fokus: fokus);
      expect(tester.takeException(), isNull);
    });
  });

  group('periksaUlangIsian', () {
    final form = GlobalKey<FormState>();
    String? wajib(String? v) => (v ?? '').isEmpty ? 'wajib diisi' : null;

    Widget isian({required bool kedua}) => Form(
      key: form,
      child: Column(
        children: [
          TextFormField(key: const Key('satu'), validator: wajib, decoration: const InputDecoration(labelText: 'Satu')),
          if (kedua) TextFormField(key: const Key('dua'), validator: wajib, decoration: const InputDecoration(labelText: 'Dua')),
        ],
      ),
    );

    testWidgets('memeriksa semua kolom sesudah frame, termasuk yang baru muncul; yang dilepas tidak ikut', (tester) async {
      await _pasang(tester, isian(kedua: false));
      expect(find.text('wajib diisi'), findsNothing);

      // Kolom kedua muncul di frame yang sama.
      periksaUlangIsian(form);
      await _pasang(tester, isian(kedua: true));
      await tester.pump();
      expect(find.text('wajib diisi'), findsNWidgets(2));

      await tester.enterText(find.byKey(const Key('satu')), 'isi');
      periksaUlangIsian(form);
      await tester.pump();
      await tester.pump();
      expect(find.descendant(of: find.byKey(const Key('satu')), matching: find.text('wajib diisi')), findsNothing);
      expect(find.descendant(of: find.byKey(const Key('dua')), matching: find.text('wajib diisi')), findsOneWidget);

      periksaUlangIsian(form);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('tidak mengumumkan galat ke pembaca layar, tidak seperti memvalidasi seluruh Form', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(supportsAnnounce: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _pasang(tester, isian(kedua: true));
      form.currentState!.validate();
      expect(tester.takeAnnouncements(), hasLength(1), reason: 'pembanding: kiriman pertama dibacakan satu kali');
      periksaUlangIsian(form);
      await tester.pump();
      await tester.pump();
      expect(find.text('wajib diisi'), findsNWidgets(2));
      expect(tester.takeAnnouncements(), isEmpty);
    });
  });

  group('BlokPertanyaan', () {
    Widget blok({required bool salah}) => BlokPertanyaan(label: 'Asal sekolah', wajib: true, salah: salah, child: const Text('isian'));
    Color? warna(WidgetTester tester) => tester.widget<Text>(find.text('Asal sekolah\u00A0*')).style?.color;

    testWidgets('salah: labelnya merah dengan ikon galat; ikonnya tidak dibacakan', (tester) async {
      await _pasang(tester, blok(salah: true));
      expect(warna(tester), Warna.salah);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(tester.getTopLeft(find.byIcon(Icons.error_outline)).dx, lessThan(tester.getTopLeft(find.text('Asal sekolah\u00A0*')).dx));
      expect(find.semantics.byLabel(RegExp('^Asal sekolah\u00A0\\*')), findsOne);
    });

    testWidgets('bawaan: tanpa tanda', (tester) async {
      await _pasang(tester, const BlokPertanyaan(label: 'Asal sekolah', wajib: true, child: Text('isian')));
      expect(warna(tester), isNot(Warna.salah));
      expect(find.byIcon(Icons.error_outline), findsNothing);
    });

    testWidgets('label panjang yang salah membungkus di ponsel dengan teks besar', (tester) async {
      await _pasang(tester, BlokPertanyaan(label: 'Ceritakan pengalamanmu ' * 6, wajib: true, salah: true, child: const Text('isian')), lebar: 360, skala: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('Memuat', () {
    final kalimat = find.text('Belum tersambung ke server. Periksa koneksi internetmu. Halaman ini lanjut sendiri setelah tersambung.');

    testWidgets('sesudah sepuluh detik koneksinya disebut dan dibacakan', (tester) async {
      await _pasang(tester, const Memuat(pesan: 'Memuat tryout'));
      expect(find.text('Memuat tryout'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      expect(kalimat, findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(kalimat, findsOneWidget);
      expect(find.text('Memuat tryout'), findsOneWidget);
      expect(find.semantics.byPredicate((n) => n.label.startsWith('Belum tersambung') && n.flagsCollection.isLiveRegion), findsOne);
    });

    testWidgets('halaman yang dibangun ulang tidak mengulang hitungannya', (tester) async {
      await _pasang(tester, const Memuat(pesan: 'Memuat tryout'));
      await tester.pump(const Duration(seconds: 5));
      await _pasang(tester, const Memuat(pesan: 'Memuat hasil'));
      expect(find.text('Memuat hasil'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(kalimat, findsOneWidget);
    });

    testWidgets('datanya datang lebih dulu: tidak ada yang tertinggal', (tester) async {
      await _pasang(tester, const Memuat(pesan: 'Memuat tryout'));
      await tester.pump(const Duration(seconds: 5));
      await _pasang(tester, const Text('datanya'));
      await tester.pump(const Duration(seconds: 6));
      expect(kalimat, findsNothing);
    });

    testWidgets('lambat: false untuk layar yang sudah punya kalimat koneksi sendiri', (tester) async {
      await _pasang(tester, const Memuat(pesan: 'Koneksi terganggu. Mencoba lagi (1 dari 5)', lambat: false));
      await tester.pump(const Duration(minutes: 1));
      expect(kalimat, findsNothing);
    });

    testWidgets('muat di kotak pendek dan di dialog, layar 320 dengan teks besar', (tester) async {
      await _pasang(tester, const SizedBox(height: 120, child: Memuat(pesan: 'Memuat catatan')), lebar: 320, tinggi: 568, skala: 2);
      await tester.pump(const Duration(seconds: 11));
      expect(kalimat, findsOneWidget);
      expect(tester.takeException(), isNull);

      await _pasang(tester, const AlertDialog(content: Memuat(pesan: 'Memuat berkas')), lebar: 320, tinggi: 568, skala: 2);
      await tester.pump(const Duration(seconds: 11));
      expect(kalimat, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('IsiDialogBergulir', () {
    const duaKalimat = 'Koneksi terputus, jadi jawabanmu belum terkirim. Periksa internetmu, lalu tekan Kirim jawaban lagi.';

    Future<void> buka(WidgetTester tester, {String? galat, String? judul, double lebar = 390, double tinggi = 844, double skala = 1, int baris = 60}) async {
      await _pasang(
        tester,
        Builder(
          builder: (c) => TextButton(
            onPressed: () => showDialog<void>(
              context: c,
              builder: (_) => AlertDialog(
                title: judul == null ? null : Text(judul),
                content: IsiDialogBergulir(lebar: 560, galat: galat, child: Column(children: [for (var i = 1; i <= baris; i++) Text('Baris $i')])),
                actions: [TextButton(onPressed: () {}, child: const Text('Kirim'))],
              ),
            ),
            child: const Text('buka'),
          ),
        ),
        lebar: lebar,
        tinggi: tinggi,
      );
      if (skala != 1) await _pasang(tester, tester.widget<Scaffold>(find.byType(Scaffold)).body!, lebar: lebar, tinggi: tinggi, skala: skala);
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
    }

    testWidgets('pesan galat terlihat tepat di atas tombol walau isinya panjang dan masih di atas', (tester) async {
      await buka(tester, galat: duaKalimat);
      final pesan = tester.getRect(find.byType(Spanduk));
      final tombol = tester.getRect(find.text('Kirim'));
      expect(find.text('Baris 1').hitTestable(), findsOneWidget, reason: 'belum digulir');
      expect(pesan.bottom, lessThanOrEqualTo(tombol.top));
      expect(tombol.top - pesan.bottom, lessThan(60));
      expect(find.text(duaKalimat).hitTestable(), findsOneWidget);
      expect(find.semantics.byPredicate((n) => n.label == duaKalimat && n.flagsCollection.isLiveRegion), findsOne, reason: 'dibacakan saat muncul');

      await tester.dragUntilVisible(find.text('Baris 60'), find.byType(SingleChildScrollView).first, const Offset(0, -300));
      expect(tester.getRect(find.byType(Spanduk)), pesan, reason: 'tidak ikut tergulir');
    });

    testWidgets('ponsel dengan papan ketik terbuka: pesan tiga baris terbaca utuh, dan isinya tetap punya tempat', (tester) async {
      // Huruf tes selebar tingginya, jadi kalimat pendek ini sudah tiga baris.
      await buka(tester, galat: 'Judul belum ditulis. Isi dulu kolomnya.', judul: 'Survei', lebar: 390, tinggi: 400);
      final pesan = tester.getRect(find.byType(Spanduk));
      final wadah = tester.getRect(find.ancestor(of: find.byType(Spanduk), matching: find.byType(SingleChildScrollView)).first);
      expect(pesan.height, greaterThan(70));
      expect(wadah.height, pesan.height, reason: 'tidak perlu digulir');
      expect(tester.getSize(find.byType(SingleChildScrollView).first).height, greaterThan(48), reason: 'satu isian tetap terlihat');
    });

    for (final skala in [1.0, 2.0]) {
      testWidgets('label kolom pertama yang sudah terisi tidak terpotong tepi atasnya, skala $skala', (tester) async {
        final isi = TextEditingController(text: 'Rahmat');
        addTearDown(isi.dispose);
        await _pasang(
          tester,
          IsiDialogBergulir(
            lebar: 300,
            child: TextField(
              controller: isi,
              decoration: const InputDecoration(labelText: 'Nama', border: OutlineInputBorder()),
            ),
          ),
          skala: skala,
        );
        final gulir = tester.getRect(find.descendant(of: find.byType(IsiDialogBergulir), matching: find.byType(SingleChildScrollView)));
        expect(tester.getRect(find.text('Nama')).top, greaterThanOrEqualTo(gulir.top));
      });
    }

    testWidgets('pesan pendek tidak mengambil tempat isinya', (tester) async {
      final semua = find.byType(IsiDialogBergulir);
      await buka(tester);
      final penuh = tester.getSize(semua).height;
      await tester.pumpWidget(const SizedBox.shrink());
      await buka(tester, galat: 'Isian salah.');
      expect(tester.getSize(semua).height, penuh, reason: 'tidak ada ruang yang terbuang');
    });

    testWidgets('tanpa galat: hanya isinya, selebar yang diminta', (tester) async {
      await buka(tester, lebar: 1280, tinggi: 800, baris: 3);
      expect(find.byType(Spanduk), findsNothing);
      expect(tester.getSize(find.byType(IsiDialogBergulir)).width, 560);
      expect(tester.getSize(find.byType(IsiDialogBergulir)).height, lessThan(100), reason: 'setinggi isinya');
    });

    for (final judul in [null, 'Survei']) {
      testWidgets('layar 360 x 380 dengan teks besar${judul == null ? '' : ' dan judul'}: tidak meluap', (tester) async {
        await buka(tester, galat: duaKalimat, judul: judul, lebar: 360, tinggi: 380, skala: 2);
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.text('Kirim')).bottom, lessThan(380));
      });
    }
  });

  test('Chip, ActionChip, dan InputChip tidak dipakai: di web pembaca layar menyebutnya kotak centang', () {
    // Keterangan memakai Label; tindakan memakai tombol. ChoiceChip dan FilterChip memang pilihan.
    final chip = RegExp(r'(?<![A-Za-z0-9_])(Action|Input)?Chip\(');
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsLinesSync().where((b) => !b.trimLeft().startsWith('//')).join('\n');
      expect(chip.hasMatch(isi), isFalse, reason: f.path);
    }
  });

  test('teks bantuan kolom tidak dibatasi kurang dari tiga baris bawaan tema: di ponsel sempit akhirnya terpotong', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      expect(RegExp(r'helperMaxLines: [12]\b(?!\d)').hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });

  group('lebar dialog', () {
    // 160 huruf, seperti kalimat konfirmasi menerima pendaftar.
    final panjang = List.filled(20, 'delapan').join(' ').padRight(160, 'x');
    double lebarDialog(WidgetTester tester) =>
        tester.getSize(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Material)).first).width;

    final buka = <String, void Function(BuildContext)>{
      'konfirmasi': (c) => konfirmasi(c, judul: 'Terima 12 pendaftar?', isi: panjang, ya: 'Terima'),
      'konfirmasiKetik': (c) => konfirmasiKetik(c, judul: 'Hapus program?', isi: panjang, ya: 'Hapus'),
    };

    for (final e in buka.entries) {
      Future<void> tampilkan(WidgetTester tester, {required double lebar, required double tinggi}) async {
        await _pasang(tester, Builder(builder: (c) => TextButton(onPressed: () => e.value(c), child: const Text('buka'))), lebar: lebar, tinggi: tinggi);
        await tester.tap(find.text('buka'));
        await tester.pumpAndSettle();
      }

      testWidgets('${e.key}: di layar lebar teksnya membungkus, paling lebar 560', (tester) async {
        await tampilkan(tester, lebar: 1280, tinggi: 800);
        expect(lebarDialog(tester), 560);
      });

      testWidgets('${e.key}: di ponsel tetap selebar layar dikurangi jarak tepi', (tester) async {
        await tampilkan(tester, lebar: 390, tinggi: 844);
        expect(lebarDialog(tester), 390 - 2 * 16);
        expect(tester.takeException(), isNull);
      });
    }

    /// Tiap `AlertDialog(` di lib: jalur berkasnya dan argumennya.
    List<(String, String)> semuaAlertDialog() {
      final pemakaian = RegExp(r'(?<![A-Za-z0-9_])AlertDialog\(');
      final hasil = <(String, String)>[];
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final isi = f.readAsLinesSync().where((b) => !b.trimLeft().startsWith('//')).join('\n');
        for (final m in pemakaian.allMatches(isi)) {
          var dalam = 1;
          var i = m.end;
          while (dalam > 0 && i < isi.length) {
            if (isi[i] == '(') dalam++;
            if (isi[i] == ')') dalam--;
            i++;
          }
          hasil.add((f.path, isi.substring(m.start, i)));
        }
      }
      expect(hasil.length, greaterThan(40));
      return hasil;
    }

    test('setiap AlertDialog di lib punya batas lebar', () {
      // `constraints: batasDialog`, atau isi yang lebarnya sudah ditentukan. Tanpa itu satu kalimat panjang melebar sampai tepi layar.
      final batas = RegExp(r'constraints:|\bwidth: \d{3}|IsiDialogBergulir\(|IsiDialogBerkaki\(');
      for (final (berkas, isi) in semuaAlertDialog()) {
        expect(isi, contains(batas), reason: berkas);
      }
    });

    test('isi setiap AlertDialog di lib bisa digulir', () {
      // Tanpa itu isinya meluap menimpa tombol saat papan ketik ponsel terbuka atau ponsel diputar mendatar.
      final gulir = RegExp(r'scrollable: true|IsiDialogBergulir\(|IsiDialogBerkaki\(|(SingleChildScrollView|CustomScrollView|ListView)[.(]');
      for (final (berkas, isi) in semuaAlertDialog()) {
        expect(isi, contains(gulir), reason: berkas);
      }
    });
  });
}
