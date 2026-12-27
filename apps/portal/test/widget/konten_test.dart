import 'dart:async';
import 'dart:ui' as ui show Image;

import 'package:flutter/rendering.dart' show RenderObject, RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart' show buatTema, keluargaFont;
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart' show suntinganBelumDisimpanProvider;
import 'package:portal/widget/konten.dart';
import 'package:portal/widget/tabel_muat.dart' show MuatTabel;
import 'package:val_latex_flutter/val_latex_flutter.dart' show Math;

import '../bimbel/bantu/bantu_telusur.dart';
import '../bimbel/bantu/fixture_bimbel.dart' show muatFontPortal;
import 'bantu_konten.dart';
import 'gambar_palsu.dart';

// Pengerasan Konten (Markdown tak tepercaya): kebijakan murni dan perilaku widget.

const String _bucket = 'proyek-uji.appspot.com';

Widget _bungkus(Widget anak, {double skala = 1.0, ThemeData? tema}) => MaterialApp(
  theme: tema,
  builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
  home: Scaffold(body: SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(16), child: anak))),
);

void main() {
  group('KebijakanKonten.tautanAman', () {
    test('menerima https biasa', () {
      expect(KebijakanKonten.tautanAman('https://contoh.id/materi?a=1#b'), isNotNull);
      expect(KebijakanKonten.tautanAman('https://sub.contoh.id/x')!.host, 'sub.contoh.id');
      expect(KebijakanKonten.tautanAman('HTTPS://Contoh.ID/x')!.host, 'contoh.id');
    });

    test('menolak skema selain https', () {
      for (final u in [
        'javascript:alert(1)',
        'JaVaScRiPt:alert(1)',
        'data:text/html;base64,PHNjcmlwdD4=',
        'data:image/png;base64,AAAA',
        'http://contoh.id/x',
        'mailto:a@contoh.id',
        'ftp://contoh.id/x',
        'file:///etc/passwd',
        '//contoh.id/x',
        '/relatif/saja',
        'contoh.id/x',
        'https:/contoh.id',
        'https:contoh.id',
        '',
      ]) {
        expect(KebijakanKonten.tautanAman(u), isNull, reason: u);
      }
      expect(KebijakanKonten.tautanAman(null), isNull);
    });

    test('menolak skema ganda dan penyamaran', () {
      for (final u in [
        'https://https://evil.com',
        'https://http://evil.com',
        'javascript:void(0)//https://contoh.id',
        'https://contoh.id@evil.com/x',
        'https://user:pw@contoh.id/x',
        'https://contoh.id:8443/x',
        ' https://contoh.id/x',
        'https://contoh.id/x y',
        'https://contoh.id/x\ny',
        'https://contoh.id/${String.fromCharCode(0x202E)}evil',
        'https://ex${String.fromCharCode(0xE4)}mple.com/x',
        'https://contoh.id\\@evil.com',
        'https://contoh.id/x"onmouseover="a',
        'https://localhost/x',
        'https://127.0.0.1/x',
        'https://[::1]/x',
        'https://contoh.id./x',
        'https://.contoh.id/x',
      ]) {
        expect(KebijakanKonten.tautanAman(u), isNull, reason: u);
      }
    });

    test('menolak alamat yang terlalu panjang', () {
      expect(KebijakanKonten.tautanAman('https://contoh.id/${'a' * 2000}'), isNull);
    });

    // Peramban (aturan WHATWG) membaca host yang label terakhirnya angka atau berawalan 0x sebagai alamat IPv4:
    // 0x7f.0.0.1 menjadi 127.0.0.1. Tanpa pemeriksaan ini tautan "materi" bisa membuka layanan lokal pembaca.
    test('menolak alamat IP dalam bentuk heksadesimal, oktal, dan angka pendek', () {
      for (final u in [
        'https://0x7f.0.0.1/admin',
        'https://0xc0.0xa8.0.1/',
        'https://0X7F.0.0.1/',
        'https://0177.0.0.1/',
        'https://127.1/',
        'https://192.168.0.0x1/',
        'https://contoh.0x7f/',
        'https://a.b.123/',
      ]) {
        expect(KebijakanKonten.tautanAman(u), isNull, reason: u);
      }
    });

    test('menolak host punycode (xn--) seperti uraiTautanHttps', () {
      for (final u in ['https://xn--pple-43d.com/', 'https://XN--pple-43d.com/', 'https://sub.xn--e1afmkfd.xn--p1ai/', 'https://www.xn--pple-43d.com/x']) {
        expect(KebijakanKonten.tautanAman(u), isNull, reason: u);
      }
    });

    test('host biasa yang memuat angka atau awalan 0x di label lain tetap diterima', () {
      for (final u in ['https://0x7f.contoh.id/x', 'https://127.contoh.id/', 'https://s3.contoh.id/a', 'https://contoh2.id/', 'https://a1.b2.c3d.id/', 'https://contoh.id/0x7f.0.0.1']) {
        expect(KebijakanKonten.tautanAman(u), isNotNull, reason: u);
      }
    });
  });

  test('alamat polos "http://" dan "www." dinaikkan ke https, yang lain apa adanya (A-226)', () {
    for (final (alamat, hasil) in const [
      ('http://contoh.id/a', 'https://contoh.id/a'),
      ('HTTP://Contoh.ID/A', 'https://Contoh.ID/A'),
      ('www.contoh.id/a', 'https://www.contoh.id/a'),
      ('WWW.CONTOH.ID', 'https://WWW.CONTOH.ID'),
      ('https://contoh.id/a', 'https://contoh.id/a'),
      ('mailto:a@contoh.id', 'mailto:a@contoh.id'),
      ('javascript:alert(1)', 'javascript:alert(1)'),
      ('wwwcontoh.id', 'wwwcontoh.id'),
      ('', ''),
    ]) {
      expect(KebijakanKonten.keHttps(alamat), hasil, reason: alamat);
    }
  });

  test('alamat yang tetap ditulis di samping label tautan yang tidak bisa dibuka (A-226)', () {
    for (final (url, hasil) in const [
      ('mailto:panitia@contoh.id?subject=x', 'panitia@contoh.id'),
      ('MAILTO:panitia@contoh.id', 'panitia@contoh.id'),
      ('tel:081234567890', '081234567890'),
      ('http://contoh.id/a?b=1', 'http://contoh.id/a?b=1'),
      ('www.contoh.id/a', 'www.contoh.id/a'),
      ('https://https://evil.com', null),
      ('javascript:alert(1)', null),
      ('data:text/html,x', null),
      ('mailto:', null),
      ('tel:0812 3456', null),
      ('http://contoh.id/\u202Ex', null),
    ]) {
      expect(KebijakanKonten.alamatTertulis(url), hasil, reason: url);
    }
    expect(KebijakanKonten.alamatTertulis('http://${'a' * 93}'), hasLength(100));
    expect(KebijakanKonten.alamatTertulis('http://${'a' * 94}'), isNull);
  });

  group('KebijakanKonten.gambarTepercaya', () {
    bool ok(String u, {String bucket = _bucket}) => KebijakanKonten.gambarTepercaya(u, bucket: bucket);

    test('menerima bucket Storage proyek sendiri', () {
      expect(ok('https://firebasestorage.googleapis.com/v0/b/$_bucket/o/soal%2Fa.png?alt=media&token=abc'), isTrue);
      expect(ok('https://storage.googleapis.com/$_bucket/soal/a.png'), isTrue);
    });

    test('menerima situs portal sendiri', () {
      expect(ok('https://kertaskosong.id/gambar/a.png'), isTrue);
      expect(ok('https://kertas-kosong.web.app/gambar/a.png'), isTrue);
    });

    test('menolak gambar pelacak dan host lain', () {
      expect(ok('https://tracker.evil.com/pixel.gif?uid=123'), isFalse);
      expect(ok('https://i.imgur.com/a.png'), isFalse);
      expect(ok('https://evil.com/https://storage.googleapis.com/$_bucket/a.png'), isFalse);
    });

    test('menolak host dan bucket yang menyerupai', () {
      expect(ok('https://$_bucket.evil.com/a.png'), isFalse);
      expect(ok('https://bucket.evil.com/a.png', bucket: 'bucket'), isFalse);
      expect(ok('https://storage.googleapis.com.evil.com/$_bucket/a.png'), isFalse);
      expect(ok('https://firebasestorage.googleapis.com.evil.com/v0/b/$_bucket/o/a.png'), isFalse);
      expect(ok('https://storage.googleapis.com/$_bucket.evil.com/a.png'), isFalse);
      expect(ok('https://storage.googleapis.com/${_bucket}x/a.png'), isFalse);
      expect(ok('https://firebasestorage.googleapis.com/v0/b/$_bucket.evil.com/o/a.png'), isFalse);
      expect(ok('https://firebasestorage.googleapis.com/v0/b/bucket-lain/o/a.png'), isFalse);
      expect(ok('https://firebasestorage.googleapis.com/v0/b/$_bucket'), isFalse);
      expect(ok('https://storage.googleapis.com/$_bucket'), isFalse);
      expect(ok('https://storage.googleapis.com@evil.com/$_bucket/a.png'), isFalse);
      expect(ok('https://kertas-kosong.web.app.evil.com/a.png'), isFalse);
    });

    test('menolak gambar dari host berbentuk alamat IP atau punycode', () {
      expect(ok('https://0x7f.0.0.1/a.png'), isFalse);
      expect(ok('https://xn--pple-43d.com/a.png'), isFalse);
    });

    test('menolak lompat folder dan skema lain', () {
      expect(ok('https://storage.googleapis.com/$_bucket/../evil/a.png'), isFalse);
      expect(ok('https://storage.googleapis.com/$_bucket/%2e%2e/evil/a.png'), isFalse);
      expect(ok('http://storage.googleapis.com/$_bucket/a.png'), isFalse);
      expect(ok('data:image/png;base64,AAAA'), isFalse);
      expect(ok('javascript:alert(1)'), isFalse);
      expect(ok('https://https://storage.googleapis.com/$_bucket/a.png'), isFalse);
    });

    test('tanpa bucket tidak ada host Storage yang dipercaya', () {
      expect(ok('https://storage.googleapis.com/$_bucket/a.png', bucket: ''), isFalse);
      expect(ok('https://firebasestorage.googleapis.com/v0/b/$_bucket/o/a.png', bucket: ''), isFalse);
    });
  });

  group('KebijakanKonten.asetSendiri', () {
    test('hanya jalur assets yang rapi', () {
      expect(KebijakanKonten.asetSendiri('assets/gambar/a.png'), 'assets/gambar/a.png');
      expect(KebijakanKonten.asetSendiri('assets/../rahasia.png'), isNull);
      expect(KebijakanKonten.asetSendiri('assets//a.png'), isNull);
      expect(KebijakanKonten.asetSendiri('/assets/a.png'), isNull);
      expect(KebijakanKonten.asetSendiri('http://assets/a.png'), isNull);
      expect(KebijakanKonten.asetSendiri('lain/a.png'), isNull);
    });
  });

  group('Konten (widget)', () {
    final dibuka = <Uri>[];
    final asli = Konten.pembuka;
    late ui.Image gambar;

    setUpAll(() async => gambar = await createTestImage(width: 40, height: 20));
    setUp(() {
      dibuka.clear();
      Konten.pembuka = (u) async {
        dibuka.add(u);
        return true;
      };
    });
    tearDown(() => Konten.pembuka = asli);

    const pesanLuar = 'Gambar dari situs luar tidak ditampilkan';

    testWidgets('gambar pelacak tidak dimuat dan diganti pemberitahuan dengan tautan manual', (tester) async {
      await tester.pumpWidget(_bungkus(const Konten('Teks ![x](https://tracker.evil.com/pixel.gif?uid=1) selesai', bucket: _bucket)));
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.text(pesanLuar), findsOneWidget);
      expect(find.text('Buka gambar di tracker.evil.com'), findsOneWidget);
      await tester.tap(find.text('Buka gambar di tracker.evil.com'));
      expect(dibuka.single.toString(), 'https://tracker.evil.com/pixel.gif?uid=1');
      expect(tester.takeException(), isNull);
    });

    testWidgets('gambar bucket sendiri dimuat', (tester) async {
      await tester.pumpWidget(_bungkus(const Konten('![a](https://storage.googleapis.com/$_bucket/soal/a.png)', bucket: _bucket)));
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(find.text(pesanLuar), findsNothing);
    });

    testWidgets('gambar bersarang di dalam tautan: gambar luar diganti, tautan tetap diperiksa', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          const Konten(
            '[![p](https://tracker.evil.com/p.gif)](https://contoh.id/x)\n\n[![q](https://storage.googleapis.com/$_bucket/a.png)](javascript:alert(1))',
            bucket: _bucket,
          ),
        ),
      );
      await tester.pump();
      expect(find.text(pesanLuar), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('gambar data: dan javascript: tidak pernah dimuat dan tidak diberi tombol buka', (tester) async {
      await tester.pumpWidget(_bungkus(const Konten('![a](data:image/png;base64,AAAA)\n\n![b](javascript:alert(1))', bucket: _bucket)));
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.text(pesanLuar), findsNWidgets(2));
      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('HTML mentah tidak ditafsirkan', (tester) async {
      await tester.pumpWidget(_bungkus(const Konten('<img src="https://tracker.evil.com/p.gif"> dan <script>alert(1)</script>', bucket: _bucket)));
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.textContaining('<img', findRichText: true), findsOneWidget);
      expect(find.textContaining('<script>', findRichText: true), findsOneWidget);
    });

    // Sentuh awal paragraf: tautan ditaruh di awal teks supaya titik sentuh pasti mengenainya.
    Future<void> sentuhAwal(WidgetTester tester, String markdown) async {
      await tester.pumpWidget(_bungkus(Konten(markdown, bucket: _bucket)));
      await tester.pump();
      final paragraf = find.textContaining('lalu', findRichText: true).evaluate().isNotEmpty
          ? find.textContaining('klik', findRichText: true).first
          : find.textContaining('materi lengkap', findRichText: true).first;
      await tester.tapAt(tester.getTopLeft(paragraf) + const Offset(6, 8));
      await tester.pump();
    }

    testWidgets('tautan https menampilkan host dan dibuka di tab baru', (tester) async {
      await sentuhAwal(tester, '[materi lengkap](https://contoh.id/materi) sekarang.');
      expect(find.textContaining('(contoh.id)', findRichText: true), findsOneWidget);
      expect(dibuka.map((u) => u.toString()), ['https://contoh.id/materi']);
    });

    for (final url in [
      'javascript:alert(1)',
      'data:text/html,x',
      'http://contoh.id',
      'https://https://evil.com',
      'mailto:a@contoh.id',
      'https://0x7f.0.0.1/admin',
      'https://xn--pple-43d.com/',
    ]) {
      testWidgets('tautan $url tidak dibuka dan tanpa host', (tester) async {
        await sentuhAwal(tester, '[klik saya]($url) lalu.');
        expect(dibuka, isEmpty);
        expect(find.textContaining('klik saya', findRichText: true), findsOneWidget);
        expect(find.textContaining('(evil.com)', findRichText: true), findsNothing);
        expect(find.textContaining('(contoh.id)', findRichText: true), findsNothing);
        expect(find.textContaining('(0x7f.0.0.1)', findRichText: true), findsNothing);
        expect(find.textContaining('(xn--pple-43d.com)', findRichText: true), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    /// Ketuk awal paragraf yang memuat [bagian].
    Future<void> ketukAwal(WidgetTester tester, Konten konten, String bagian) async {
      await tester.pumpWidget(_bungkus(konten));
      await tester.pump();
      await tester.tapAt(tester.getTopLeft(find.textContaining(bagian, findRichText: true).first) + const Offset(6, 8));
      await tester.pump();
    }

    testWidgets('alamat polos "www." dan "http://" bergaris bawah dan dibuka sebagai https (A-226)', (tester) async {
      for (final alamat in ['www.contoh.id/a', 'http://www.contoh.id/a']) {
        dibuka.clear();
        await ketukAwal(tester, Konten('$alamat lalu klik'), alamat);
        expect(dibuka.map((u) => '$u'), ['https://www.contoh.id/a'], reason: alamat);
        expect(gayaTeks(tester, alamat).decoration, TextDecoration.underline, reason: alamat);
      }
    });

    testWidgets('alamat email, alamat IP, dan punycode tetap teks biasa, juga dengan awalan "www." atau "http://" (A-226)', (tester) async {
      for (final alamat in ['mailto:a@contoh.id', 'http://127.0.0.1/admin', 'http://0x7f.0.0.1/admin', 'www.xn--pple-43d.com']) {
        await ketukAwal(tester, Konten('$alamat lalu klik'), 'lalu klik');
        expect(dibuka, isEmpty, reason: alamat);
        expect(gayaTeks(tester, alamat.split(':').last).decoration, isNot(TextDecoration.underline), reason: alamat);
      }
    });

    testWidgets('tautan yang tidak bisa dibuka tetap menulis alamat email, nomor telepon, dan alamat http-nya (A-226)', (tester) async {
      for (final (tulisan, tampil) in const [
        ('[email](mailto:panitia@contoh.id?subject=x) lalu', 'email (panitia@contoh.id) lalu'),
        ('[situs](http://contoh.id/a) lalu', 'situs (http://contoh.id/a) lalu'),
        ('[WhatsApp](tel:081234567890) lalu', 'WhatsApp (081234567890) lalu'),
        ('[a@b.id](mailto:a@b.id) lalu', 'a@b.id lalu'),
        ('[tulis ke a@b.id](mailto:a@b.id) lalu', 'tulis ke a@b.id lalu'),
        ('[klik](javascript:alert(1)) lalu', 'klik lalu'),
        ('[data](data:text/html,x) lalu', 'data lalu'),
      ]) {
        await ketukAwal(tester, Konten(tulisan), 'lalu');
        expect(teksDibangun(tester), contains(tampil), reason: tulisan);
        expect(dibuka, isEmpty, reason: tulisan);
      }
      await ketukAwal(tester, Konten('[situs](http://contoh.id/${'a' * 100}) lalu'), 'lalu');
      expect(teksDibangun(tester), contains('situs lalu'), reason: 'alamat yang terlalu panjang tidak ditulis');
    });

    testWidgets('label bergambar: gambarnya tetap diperiksa sendiri, dan alamatnya ditulis di belakangnya (A-226)', (tester) async {
      await tester.pumpWidget(_bungkus(const Konten('[![p](https://tracker.evil.com/p.gif)](http://contoh.id/x) lalu', bucket: _bucket)));
      await tester.pump();
      expect(find.text(pesanLuar), findsOneWidget);
      expect(find.textContaining('(http://contoh.id/x)', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('gambar di dalam label tautan mengikuti aturan tautannya saat diketuk (A-226)', (tester) async {
      UnduhanGambarPalsu.pasang(gambar);
      for (final (alamat, aktif, terbuka) in const [
        ('https://contoh.id/x', true, true),
        ('https://contoh.id/x', false, false),
        ('http://contoh.id/x', true, false),
        ('javascript:alert(1)', true, false),
      ]) {
        dibuka.clear();
        await tester.pumpWidget(_bungkus(Konten('[![grafik](https://kertaskosong.id/a.png)]($alamat) lalu', tautanAktif: aktif)));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(RawImage));
        expect(dibuka, hasLength(terbuka ? 1 : 0), reason: '$alamat, tautanAktif: $aktif');
      }
    });

    testWidgets('pembaca layar: hanya tautan yang bisa dibuka yang disebut tautan (A-226)', (tester) async {
      final semantik = tester.ensureSemantics();
      final tautan = find.semantics.byPredicate((n) => n.getSemanticsData().flagsCollection.isLink, describeMatch: (_) => 'tautan');
      final bisaDiketuk = find.semantics.byPredicate((n) => n.getSemanticsData().hasAction(SemanticsAction.tap), describeMatch: (_) => 'bisa diketuk');
      for (final konten in const [
        Konten('[klik](javascript:alert(1)) lalu'),
        Konten('[data](data:text/html,x) lalu'),
        Konten('[email](mailto:a@contoh.id) lalu'),
        // Tanpa tombol "Buka gambar di ...", satu-satunya yang boleh bisa diketuk di sini.
        Konten('[![p](https://tracker.evil.com/p.gif)](data:text/html,x) lalu', bucket: _bucket, tautanAktif: false),
        Konten('[situs](https://contoh.id) lalu', tautanAktif: false),
      ]) {
        await tester.pumpWidget(_bungkus(konten));
        await tester.pump();
        expect(tautan, findsNothing, reason: konten.teks);
        expect(bisaDiketuk, findsNothing, reason: konten.teks);
        expect(tester.takeException(), isNull, reason: konten.teks);
      }
      await tester.pumpWidget(_bungkus(const Konten('[situs](https://contoh.id) lalu')));
      await tester.pump();
      expect(tautan, findsOne);
      tester.semantics.tap(tautan);
      expect(dibuka.map((u) => '$u'), ['https://contoh.id']);
      semantik.dispose();
    });

    testWidgets('selama mengerjakan tryout, tautan, alamat, dan gambar luar hanya teks (A-226)', (tester) async {
      for (final (tulisan, tampil) in const [
        ('https://contoh.id/artikel lalu', 'https://contoh.id/artikel lalu'),
        ('www.contoh.id/artikel lalu', 'www.contoh.id/artikel lalu'),
        ('[sumber](https://contoh.id/artikel) lalu', 'sumber (contoh.id) lalu'),
      ]) {
        await ketukAwal(tester, Konten(tulisan, tautanAktif: false), 'lalu');
        expect(teksDibangun(tester), contains(tampil), reason: tulisan);
        expect(dibuka, isEmpty, reason: tulisan);
        await ketukAwal(tester, Konten(tulisan), 'lalu');
        expect(dibuka, hasLength(1), reason: 'di luar pengerjaan tetap terbuka: $tulisan');
        dibuka.clear();
      }
      await tester.pumpWidget(_bungkus(const Konten('![x](https://contoh.id/a.png)', bucket: _bucket, tautanAktif: false)));
      await tester.pump();
      expect(find.text(pesanLuar), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('blok kode menampilkan isinya, tanpa kepala berbahasa Inggris (A-226)', (tester) async {
      final semantik = tester.ensureSemantics();
      for (final bahasa in ['', 'python']) {
        await tester.pumpWidget(_bungkus(Konten('```$bahasa\nJumlah = 2*3*4\n```')));
        await tester.pump();
        expect(find.textContaining('Jumlah = 2*3*4', findRichText: true), findsOneWidget, reason: 'bahasa "$bahasa"');
        for (final kepala in ['Code', 'python', 'Python']) {
          expect(find.textContaining(kepala, findRichText: true), findsNothing, reason: 'bahasa "$bahasa"');
        }
        expect(find.semantics.byLabel(RegExp('[Cc]opy')), findsNothing);
      }
      semantik.dispose();
    });

    testWidgets('tautan referensi dengan skema berbahaya tetap ditolak', (tester) async {
      await sentuhAwal(tester, '[klik][1] lalu\n\n[1]: javascript:alert(1)');
      expect(dibuka, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Markdown bertingkat (daftar, kutipan, tebal) tetap tampil', (tester) async {
      await tester.pumpWidget(_bungkus(const Konten('- satu\n  - dua **tebal**\n    > kutipan [tautan](https://contoh.id/a)\n\n| a | b |\n|---|---|\n| 1 | 2 |', bucket: _bucket)));
      await tester.pump();
      expect(find.textContaining('tebal', findRichText: true), findsWidgets);
      expect(find.textContaining('(contoh.id)', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('teks terlalu panjang dipotong dengan keterangan', (tester) async {
      final panjang = 'a' * (KebijakanKonten.batasPanjang + 500);
      await tester.pumpWidget(_bungkus(Konten(panjang, bucket: _bucket)));
      await tester.pump();
      expect(find.text('Teks terlalu panjang, sebagian tidak ditampilkan.'), findsOneWidget);
    });

    testWidgets('rumus LaTeX tetap tampil', (tester) async {
      await tester.pumpWidget(_bungkus(const Konten(r'Nilai $\frac{a}{b}$ dan $$x^2$$', bucket: _bucket)));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    // Alasan di kabar geser jadwal diamankan server (`amankanMarkdown`, functions/src/bimbel/presensi/geserJadwalMurni.ts). Tanda
    // "(" dan "[" sengaja tidak diberi garis miring terbalik di sana, karena bentuk itu berarti rumus di sini.
    testWidgets('kurung di alasan geser jadwal tampil sebagai teks, bukan rumus', (tester) async {
      final rumus = find.byWidgetPredicate((w) => '${w.runtimeType}' == 'Math');
      await tester.pumpWidget(
        _bungkus(const Konten(r'Alasan: Tentor sakit (demam tinggi), bentrok [ujian\] dan biaya US\$ 5 atau US\$ 10', bucket: _bucket)),
      );
      await tester.pump();
      expect(rumus, findsNothing);
      expect(
        find.textContaining(r'Alasan: Tentor sakit (demam tinggi), bentrok [ujian] dan biaya US$ 5 atau US$ 10', findRichText: true),
        findsOneWidget,
      );
      await tester.pumpWidget(_bungkus(const Konten(r'Alasan: Tentor sakit \(demam tinggi\)', bucket: _bucket)));
      await tester.pump();
      expect(rumus, findsWidgets, reason: 'bentuk yang tidak boleh dikirim server');
    });

    for (final (lebar, tinggi) in const [(360.0, 640.0), (390.0, 844.0), (768.0, 1024.0), (1280.0, 800.0)]) {
      for (final skala in const [1.0, 2.0]) {
        testWidgets('tanpa overflow pada ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          tester.view.physicalSize = Size(lebar, tinggi);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            _bungkus(
              const Konten(
                '# Judul\n\nParagraf dengan [tautan panjang sekali](https://sub.domain-yang-panjang.contoh.id/jalur/yang/panjang/sekali?x=1) '
                'dan ![luar](https://tracker.evil.com/a-very-long-path/for/a/pixel/that/is/blocked.gif) selesai.\n\n'
                '| kolom 1 | kolom 2 | kolom 3 |\n|---|---|---|\n| isi yang agak panjang | b | c |\n',
                bucket: _bucket,
              ),
              skala: skala,
            ),
          );
          await tester.pump();
          // Isinya harus benar-benar tergambar (judul, paragraf bertautan, dan tabel), ditelusuri sampai ujung.
          final h = await telusuriSemua(tester);
          for (final bagian in ['Judul', 'tautan panjang sekali', 'kolom 3', 'isi yang agak panjang']) {
            expect(h.memuat(bagian), isTrue, reason: '$bagian tidak ada di ${h.teks}');
          }
        });
      }
    }
  });

  group('isi soal (A-226)', () {
    testWidgets('tanda hitung, garis isian, dan harga tampil persis seperti diketik', (tester) async {
      for (final teks in const [
        '2*3*4 = 24',
        'panjang*lebar*tinggi',
        '> 5',
        '- 5',
        '+ 5',
        '5.',
        '# 5',
        '( ) Benar',
        '(1)____, (2)____, dan (3)____',
        r'US$ 5 juta dan US$ 10 juta',
      ]) {
        await tester.pumpWidget(_bungkus(Konten(teks, soal: true)));
        await tester.pump();
        expect(teksDibangun(tester), {teks}, reason: teks);
        expect(potonganTeks(tester).where((p) => p.$2.fontStyle == FontStyle.italic || (p.$2.fontWeight?.value ?? 400) > 400), isEmpty, reason: teks);
      }
    });

    testWidgets('format di dialog Format teks soal tetap berlaku', (tester) async {
      await tester.pumpWidget(_bungkus(const Konten('**Luas** dan *keliling*\n\n- satu\n- dua', soal: true)));
      await tester.pump();
      expect(gayaTeks(tester, 'Luas').fontWeight, FontWeight.bold);
      expect(gayaTeks(tester, 'keliling').fontStyle, FontStyle.italic);
      expect(teksDibangun(tester), containsAll(['satu', 'dua']));
      expect(teksDibangun(tester).any((t) => t.contains('- satu') || t.contains('*')), isFalse);
    });

    testWidgets('tabel tepat di bawah kalimat tampil sebagai tabel, juga di kabar dan materi', (tester) async {
      for (final soal in [true, false]) {
        await tester.pumpWidget(_bungkus(Konten('Perhatikan tabel.\n| a | b |\n|---|---|\n| 1 | 2 |', soal: soal)));
        await tester.pump();
        expect(find.byType(Table), findsOneWidget, reason: 'soal: $soal');
        expect(teksDibangun(tester), containsAll(['Perhatikan tabel.', 'a', 'b', '1', '2']), reason: 'soal: $soal');
        expect(teksDibangun(tester).any((t) => t.contains('|')), isFalse, reason: 'soal: $soal');
      }
    });

    testWidgets('persen di dalam rumus tidak membuang tulisan sesudahnya', (tester) async {
      await tester.pumpWidget(_bungkus(const Konten(r'Diskon $25%$ dari $80.000$', soal: true)));
      await tester.pump();
      final rumus = tester.widgetList<Math>(find.byType(Math)).toList();
      expect(rumus, hasLength(2));
      expect(rumus.first.tex, contains(r'25\%'));
      expect(teksDibangun(tester).any((t) => t.contains('%')), isFalse, reason: 'rumusnya digambar, bukan ditulis sebagai teks');
    });

    testWidgets('rumus yang salah ketik tampil seperti diketik, tanpa kode sisipan portal', (tester) async {
      for (final (tulisan, tampil) in const [
        (r'Nilai $\bad{x}$ itu', r'\bad{x}'),
        (r'$$\bad{x}$$', r'\bad{x}'),
        (r'Hitung $$\int', r'\int'),
        (r'Nilai $\text{A & B}$', r'\text{A & B}'),
        (r'Nilai $\frac{1}$', 'Nilai'),
      ]) {
        await tester.pumpWidget(_bungkus(Konten(tulisan, soal: true)));
        await tester.pump();
        expect(find.textContaining(tampil, findRichText: true), findsWidgets, reason: tulisan);
        expect(teksDibangun(tester).where((t) => t.contains('rule') || t.contains('0em')), isEmpty, reason: tulisan);
        expect(tester.takeException(), isNull, reason: tulisan);
      }
    });
  });

  group('tabel melipat kalimat di dalam selnya (A-226)', () {
    setUpAll(muatFontPortal);

    const kalimat =
        'Penulis berpendapat bahwa ruang terbuka hijau di kota perlu ditambah supaya warganya lebih sehat dan tidak mudah lelah.';

    Future<void> pasang(WidgetTester tester, Konten konten, {required double lebar, double skala = 1}) async {
      tester.view.physicalSize = Size(lebar, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Dengan font portal: lebar kata di font bawaan tes tidak seperti yang sebenarnya.
      await tester.pumpWidget(_bungkus(konten, skala: skala, tema: buatTema()));
      await tester.pump();
    }

    for (final lebar in const [390.0, 320.0]) {
      for (final skala in const [1.0, 2.0]) {
        testWidgets('ketiga kolomnya terlihat di layar ${lebar.toInt()}, skala $skala', (tester) async {
          await pasang(
            tester,
            const Konten('| Aspek | Teks A | Teks B |\n|---|---|---|\n| Sikap | $kalimat | $kalimat |\n| Akhir | sel | terakhir |', soal: true),
            lebar: lebar,
            skala: skala,
          );
          expect(tester.takeException(), isNull);
          expect(geserMendatar, findsNothing);
          final konten = tester.getRect(find.byType(Konten));
          expect(tester.getRect(find.byType(Table)).right, lessThanOrEqualTo(konten.right + 0.5));
          for (final sel in ['Teks B', 'terakhir']) {
            final kotak = tester.getRect(find.textContaining(sel, findRichText: true));
            expect(kotak.left, greaterThanOrEqualTo(konten.left), reason: sel);
            expect(kotak.right, lessThanOrEqualTo(konten.right + 0.5), reason: sel);
          }
        });
      }
    }

    const lima = '| Usia | Setuju | Tidak | Ragu | Jumlah |\n|---|---|---|---|---|\n| 17-25 | 1.250 | 310 | 95 | 1.655 |\n| 26-40 | 2.480 | 505 | 120 | 3.105 |';
    const enam =
        '| Tahun | Padi | Jagung | Kedelai | Tebu | Jumlah |\n|---|---|---|---|---|---|\n'
        '| 2023 | 45.900 | 12.300 | 8.750 | 30.120 | 97.070 |\n| 2024 | 47.100 | 13.200 | 8.900 | 31.050 | 100.250 |';

    /// Isi sel yang satu katanya lebih lebar daripada tempatnya, jadi terbelah.
    List<String> terbelah(WidgetTester tester) {
      final hasil = <String>[];
      void telusuri(RenderObject o) {
        if (o is RenderParagraph && o.getMinIntrinsicWidth(double.infinity) > o.size.width + 0.5) hasil.add(o.text.toPlainText());
        o.visitChildren(telusuri);
      }

      tester.renderObjectList(find.byType(Table)).forEach(telusuri);
      return hasil;
    }

    /// Perbandingan ukuran tabel di layar dengan ukuran aslinya; tabelnya tidak melewati [Konten].
    double skalaTabel(WidgetTester tester) {
      final kotak = tester.getRect(find.byType(Table));
      final konten = tester.getRect(find.byType(Konten));
      expect(kotak.left, closeTo(konten.left, 0.5));
      expect(kotak.right, lessThanOrEqualTo(konten.right + 0.5));
      expect(konten.height, closeTo(kotak.height, 1), reason: 'tidak ada ruang kosong di bawah tabel yang mengecil');
      return kotak.width / tester.renderObject<RenderBox>(find.byType(Table)).size.width;
    }

    // [paling] ukuran terkecil yang boleh, supaya tabel yang muat tidak ikut mengecil.
    for (final (nama, tabel, lebar, skala, paling) in const [
      ('lima kolom', lima, 390.0, 1.0, 1.0),
      ('lima kolom', lima, 360.0, 1.0, 1.0),
      ('lima kolom', lima, 320.0, 1.0, 1.0),
      ('lima kolom', lima, 360.0, 1.3, 0.9),
      ('lima kolom', lima, 390.0, 2.0, 0.65),
      ('lima kolom', lima, 320.0, 2.0, 0.4),
      ('enam kolom', enam, 390.0, 1.0, 0.85),
      ('enam kolom', enam, 360.0, 1.0, 0.8),
      ('enam kolom', enam, 360.0, 2.0, 0.4),
      ('enam kolom', enam, 320.0, 1.5, 0.4),
      ('enam kolom', enam, 320.0, 1.0, 0.7),
    ]) {
      testWidgets('$nama berangka ribuan di layar ${lebar.toInt()}, skala $skala: tidak ada kata atau angka yang terbelah', (tester) async {
        await pasang(tester, Konten(tabel, soal: true), lebar: lebar, skala: skala);
        expect(tester.takeException(), isNull);
        expect(terbelah(tester), isEmpty);
        expect(skalaTabel(tester), inInclusiveRange(paling - 0.001, 1.001));
      });
    }

    testWidgets('kolom yang katanya panjang memakai tempat yang tersisa di kolom lain', (tester) async {
      await pasang(tester, const Konten('| Keterangannya | A | B | C |\n|---|---|---|---|\n| bertambah banyak | 1 | 2 | 3 |'), lebar: 320);
      expect(terbelah(tester), isEmpty);
      expect(skalaTabel(tester), closeTo(1, 0.001));
    });

    testWidgets('alamat web di dalam sel tidak membuat tabelnya terlalu kecil', (tester) async {
      await pasang(
        tester,
        const Konten('| Sumber | Alamat |\n|---|---|\n| Data | https://contoh.id/laporanTahunanHasilPanenSeluruhProvinsiBesertaLampiranDanRingkasannyaTahun2027 |'),
        lebar: 320,
      );
      expect(tester.takeException(), isNull);
      expect(skalaTabel(tester), greaterThanOrEqualTo(MuatTabel.palingKecil - 0.001));
      expect(terbelah(tester), hasLength(1));
    });

    testWidgets('tautan di tabel yang mengecil dibuka dari tempat yang terlihat', (tester) async {
      final dibuka = <Uri>[];
      final semula = Konten.pembuka;
      addTearDown(() => Konten.pembuka = semula);
      Konten.pembuka = (u) async {
        dibuka.add(u);
        return true;
      };
      await pasang(tester, const Konten('$enam\n| 2025 | 1 | 2 | 3 | 4 | [BPS](https://bps.go.id) |'), lebar: 320);
      expect(skalaTabel(tester), lessThan(0.9));
      final sel = tester.getRect(find.textContaining('BPS', findRichText: true).last);
      await tester.tapAt(sel.topLeft + const Offset(8, 8));
      await tester.pump(const Duration(seconds: 1));
      expect(dibuka, [Uri.parse('https://bps.go.id')]);
    });

    testWidgets('jarak tabel ke kalimat di atas dan di bawahnya sama dengan antarparagraf', (tester) async {
      Rect kotak(String teks) => tester.getRect(find.textContaining(teks, findRichText: true).first);
      await pasang(tester, const Konten('Atas.\n\nTengah.\n\nBawah.'), lebar: 360);
      final jarak = kotak('Tengah.').top - kotak('Atas.').bottom;
      expect(jarak, greaterThan(5));
      await pasang(tester, const Konten('Atas.\n\n$enam\nBawah.'), lebar: 360);
      final tabel = tester.getRect(find.byType(Table));
      expect(tabel.top - kotak('Atas.').bottom, closeTo(jarak, 2));
      expect(kotak('Bawah.').top - tabel.bottom, closeTo(jarak, 2));
      expect(terbelah(tester), isEmpty);
    });

    testWidgets('di dalam dialog, yang menanyakan lebar isinya lebih dulu', (tester) async {
      await pasang(tester, const Konten(enam), lebar: 360);
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(Konten)),
          builder: (_) => const AlertDialog(scrollable: true, content: IntrinsicHeight(child: Konten('Isi.\n\n$enam'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Table), findsNWidgets(2));
      expect(terbelah(tester), isEmpty);
    });

    testWidgets('di layar lebar tabel pendek tetap selebar isinya', (tester) async {
      await pasang(tester, const Konten('| a | b |\n|---|---|\n| 1 | 2 |'), lebar: 1280);
      expect(tester.getSize(find.byType(Table)).width, lessThan(300));
    });

    testWidgets('sel berisi rumus lebar dan gambar', (tester) async {
      await pasang(
        tester,
        const Konten(
          r'| Rumus | Gambar |'
          '\n|---|---|\n'
          r'| $(x+1)^2 = x^2+2x+1$ | ![g](https://contoh.id/a.png) |'
          '\n'
          r'| $\frac{2x^3-5x^2+7x-11}{x^2+3x+2}$ | teks |',
          soal: true,
        ),
        lebar: 320,
      );
      expect(tester.takeException(), isNull);
      periksaRumusMuat(tester);
      expect(geserMendatar, findsNothing);
    });
  });

  // Tes lain memakai tampilan yang sudah tersedia (flutter_test_config.dart).
  group('tampilannya diunduh belakangan (A-229)', () {
    const pesan = 'Bagian ini belum bisa dimuat. Periksa koneksi, lalu coba lagi. Kalau tetap gagal, muat ulang halaman ini.';
    final teks = find.textContaining('isi', findRichText: true);

    tearDown(() async {
      Konten.aturPemuat(() async {});
      await Konten.siapkan();
    });

    testWidgets('garis abu-abu selama diunduh, sekali untuk semua, lalu isinya', (tester) async {
      final unduhan = Completer<void>();
      var diminta = 0;
      Konten.aturPemuat(() {
        diminta++;
        return unduhan.future;
      });
      await tester.pumpWidget(_bungkus(const Column(children: [Konten('isi **satu**'), Konten('isi dua')])));
      final semantik = tester.ensureSemantics();
      await tester.pump();
      expect(find.semantics.byLabel('Memuat isi'), findsExactly(2));
      expect(teks, findsNothing);
      unawaited(Konten.siapkan());
      unduhan.complete();
      await tester.pumpAndSettle();
      expect(teks, findsNWidgets(2));
      expect(gayaTeks(tester, 'satu').fontWeight, FontWeight.w700);
      expect(find.semantics.byLabel('Memuat isi'), findsNothing);
      expect(diminta, 1);
      semantik.dispose();

      // Halaman berikutnya langsung berisi, tanpa kedipan.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_bungkus(const Konten('isi tiga')));
      expect(teks, findsOneWidget);
      expect(diminta, 1);
    });

    testWidgets('gagal: pesannya dan Coba lagi, yang memulihkan semua isi di halaman itu', (tester) async {
      var gagal = true;
      var diminta = 0;
      Konten.aturPemuat(() async {
        diminta++;
        if (gagal) throw StateError('DeferredLoadException');
      });
      await expectLater(Konten.siapkan(), throwsA(isA<GalatBimbel>().having((g) => (g.kode, g.pesan), 'isi', ('unknown', pesan))));
      await tester.pumpWidget(
        ProviderScope(child: _bungkus(const Column(children: [Konten('isi satu'), Konten('isi dua')]))),
      );
      await tester.pumpAndSettle();
      expect(find.text(pesan), findsNWidgets(2));
      expect(teks, findsNothing);
      expect(diminta, 2);

      await tester.tap(find.text('Coba lagi').first);
      await tester.pumpAndSettle();
      expect(find.text(pesan), findsNWidgets(2));
      expect(diminta, 3);

      gagal = false;
      await tester.tap(find.text('Coba lagi').last);
      await tester.pumpAndSettle();
      expect(find.text(pesan), findsNothing);
      expect(teks, findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('font rumus yang gagal diminta lagi bersama bagiannya, yang sudah ada tidak; berkasnya memang ada', (tester) async {
      var putus = true;
      final diminta = <String>[];
      Konten.aturPemuat(
        () async {
          if (putus) throw StateError('DeferredLoadException');
        },
        font: (berkas) async {
          diminta.add(berkas);
          if (putus && !berkas.endsWith('-regular.otf')) throw StateError('Unable to load asset');
        },
      );
      await expectLater(Konten.siapkan(), throwsA(isA<GalatBimbel>()));
      final semua = [...diminta];
      expect(semua, hasLength(4));
      diminta.clear();

      putus = false;
      await Konten.siapkan();
      expect(diminta, semua.where((b) => !b.endsWith('-regular.otf')));
      await Konten.siapkan();
      expect(diminta, hasLength(3));

      for (final berkas in semua) {
        expect((await rootBundle.load(berkas)).lengthInBytes, greaterThan(10000), reason: berkas);
      }
    });

    testWidgets('font rumus yang gagal tidak menahan isinya', (tester) async {
      Konten.aturPemuat(() async {}, font: (_) async => throw StateError('Unable to load asset'));
      await tester.pumpWidget(_bungkus(const Konten('isi')));
      await tester.pumpAndSettle();
      expect(teks, findsOneWidget);
    });

    testWidgets('gagal: Muat ulang bertanya dulu bila ada isian yang belum disimpan', (tester) async {
      var dimuatUlang = 0;
      final semula = Konten.pemuatUlang;
      Konten.pemuatUlang = () => dimuatUlang++;
      addTearDown(() => Konten.pemuatUlang = semula);
      Konten.aturPemuat(() async => throw StateError('DeferredLoadException'));
      await tester.pumpWidget(ProviderScope(child: _bungkus(const Konten('isi'))));
      await tester.pumpAndSettle();
      final penanda = ProviderScope.containerOf(tester.element(find.byType(Konten))).read(suntinganBelumDisimpanProvider)..atur(tester, true);

      await tester.tap(find.text('Muat ulang'));
      await tester.pumpAndSettle();
      expect(find.text('Perubahan yang belum disimpan akan hilang.'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(dimuatUlang, 0);

      penanda.lepas(tester);
      await tester.tap(find.text('Muat ulang'));
      await tester.pumpAndSettle();
      expect(dimuatUlang, 1);
    });

    testWidgets('pesan gagalnya muat di layar 320 dengan teks besar', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Konten.aturPemuat(() async => throw StateError('DeferredLoadException'));
      await tester.pumpWidget(ProviderScope(child: _bungkus(const Konten('isi'), skala: 2)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Muat ulang'), findsOneWidget);
    });
  });

  testWidgets('kode memakai font portal, karena font kode milik paketnya tidak diunduh (A-229)', (tester) async {
    await tester.pumpWidget(_bungkus(const Konten('Ketik `a = b` di\n\n```\nc = d\n```')));
    await tester.pump();
    for (final kode in ['a = b', 'c = d']) {
      expect(gayaTeks(tester, kode).fontFamily, keluargaFont, reason: kode);
    }
  });
}
