import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/layanan/batas_tulis.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

void main() {
  /// Hasil yang dikirim selama satu tes.
  late List<HasilTertunda> hasil;
  setUp(() {
    hasil = [];
    expect(tulisanTertunda.value, 0, reason: 'sisa tes sebelumnya');
    final dengar = hasilTulisTertunda.listen(hasil.add);
    addTearDown(dengar.cancel);
  });

  /// Mulai menulis ke [server], lalu tunggu sampai lewat [batasTulis].
  Future<Object?> sampaiTertunda<T>(WidgetTester tester, Completer<T> server) async {
    Object? galat;
    unawaited(batasiTulis(server.future).then<void>((_) {}, onError: (Object e) => galat = e));
    await tester.pump(batasTulis);
    return galat;
  }

  testWidgets('tulisan yang menunggu koneksi berhenti ditunggu dan melarang menyimpan ulang', (tester) async {
    final server = Completer<void>();
    Object? galat;
    unawaited(batasiTulis(server.future).then<void>((_) {}, onError: (Object e) => galat = e));
    await tester.pump(batasTulis - const Duration(seconds: 1));
    expect(galat, isNull);
    expect(tulisanTertunda.value, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(galat, isA<GalatTertunda>().having((g) => g.kode, 'kode', galatTulisTertunda.kode));
    expect(GalatBimbel.dari(galat!), same(galat), reason: 'pembungkus galat tidak membuang jawaban yang ditunggu');
    expect(GalatBimbel.dari(galat!).pesan, contains('Jangan simpan ulang'));
    expect(tulisanTertunda.value, 1);
    // Jawaban yang datang belakangan tidak menimbulkan galat tak tertangani.
    server.complete();
    await tester.pump();
  });

  testWidgets('ditolak sesudah batas waktu: hasilnya dikabarkan gagal, bukan galat tak tertangani', (tester) async {
    final server = Completer<void>();
    await sampaiTertunda(tester, server);
    expect(hasil, isEmpty);
    server.completeError(StateError('ditolak'));
    await tester.pump();
    expect(hasil, [HasilTertunda.ditolak]);
    expect(tulisanTertunda.value, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('berhasil sesudah batas waktu: hasilnya dikabarkan berhasil', (tester) async {
    final server = Completer<void>();
    await sampaiTertunda(tester, server);
    server.complete();
    await tester.pump();
    expect(hasil, [HasilTertunda.tersimpan]);
    expect(tulisanTertunda.value, 0);
  });

  testWidgets('hasil dikabarkan sesudah hitungannya turun, juga bila beberapa jawaban datang bersamaan', (tester) async {
    final satu = Completer<void>();
    final dua = Completer<void>();
    unawaited(batasiTulis(satu.future).then<void>((_) {}, onError: (Object _) {}));
    await sampaiTertunda(tester, dua);
    expect(tulisanTertunda.value, 2);
    final sisa = <int>[];
    final dengar = hasilTulisTertunda.listen((_) => sisa.add(tulisanTertunda.value));
    addTearDown(dengar.cancel);
    satu.completeError(StateError('ditolak'));
    dua.complete();
    await tester.pump();
    expect(hasil, [HasilTertunda.ditolak, HasilTertunda.tersimpan]);
    expect(sisa, [1, 0]);
  });

  testWidgets('akunnya keluar: tulisan yang masih tertunda tidak dihitung lagi, juga bila akhirnya dijawab', (tester) async {
    final server = Completer<void>();
    await sampaiTertunda(tester, server);
    unawaited(batasiTulis(Completer<void>().future).then<void>((_) {}, onError: (Object _) {}));
    lupakanTertunda();
    expect(tulisanTertunda.value, 0);
    server.complete();
    await tester.pump();
    expect(tulisanTertunda.value, 0);
    await tester.pump(batasTulis);
    expect(tulisanTertunda.value, 0, reason: 'baru lewat batasnya sesudah keluar');
    expect(hasil, isEmpty);
  });

  testWidgets('tulisan yang dijawab tepat waktu tidak dihitung dan tidak dikabarkan', (tester) async {
    final berhasil = Completer<int>();
    final ditolak = Completer<int>();
    final jawaban = <Object?>[];
    unawaited(batasiTulis(berhasil.future).then<void>(jawaban.add, onError: jawaban.add));
    unawaited(batasiTulis(ditolak.future).then<void>(jawaban.add, onError: (Object _) => jawaban.add('ditolak')));
    await tester.pump(const Duration(seconds: 5));
    berhasil.complete(7);
    ditolak.completeError(StateError('ditolak'));
    await tester.pump();
    expect(jawaban, [7, 'ditolak']);
    await tester.pump(batasTulis);
    expect(tulisanTertunda.value, 0);
    expect(hasil, isEmpty);
  });

  testWidgets('GalatTertunda membawa jawaban server yang datang terlambat', (tester) async {
    final server = Completer<String>();
    final galat = await sampaiTertunda(tester, server) as GalatTertunda;
    Object? jawaban;
    unawaited(galat.selesai.then<void>((v) => jawaban = v));
    await tester.pump(const Duration(minutes: 5));
    expect(jawaban, isNull);
    server.complete('soal-1');
    await tester.pump();
    expect(jawaban, 'soal-1');
  });

  testWidgets('tungguTertunda menunggu semua tulisan dijawab, paling lama batasnya', (tester) async {
    final kejadian = <String>[];
    unawaited(tungguTertunda().then((_) => kejadian.add('kosong')));
    await tester.pump();
    expect(kejadian, ['kosong']);

    final satu = Completer<void>();
    final dua = Completer<void>();
    titipTulisan(satu.future, babak: babakTulis);
    titipTulisan(dua.future, babak: babakTulis);
    unawaited(tungguTertunda(const Duration(seconds: 5)).then((_) => kejadian.add('batas')));
    unawaited(tungguTertunda().then((_) => kejadian.add('selesai')));
    await tester.pump(const Duration(seconds: 4));
    satu.complete();
    await tester.pump();
    expect(kejadian, ['kosong'], reason: 'satu masih di jalan');
    await tester.pump(const Duration(seconds: 1));
    expect(kejadian, ['kosong', 'batas']);
    dua.completeError(StateError('ditolak'));
    await tester.pump();
    expect(kejadian, ['kosong', 'batas', 'selesai'], reason: 'ditolak juga jawaban');
  });

  group('tungguTulis', () {
    /// Jalankan [kerja] lewat [tungguTulis]; `jawaban` terisi hasil atau galatnya.
    ({List<Object?> jawaban, List<String> tertunda}) mulai(Future<Object?> Function() kerja) {
      final jawaban = <Object?>[];
      final tertunda = <String>[];
      unawaited(tungguTulis(kerja, tertunda: () => tertunda.add('tertunda')).then<void>(jawaban.add, onError: (Object e) => jawaban.add('$e')));
      return (jawaban: jawaban, tertunda: tertunda);
    }

    testWidgets('dijawab tepat waktu: hasilnya diteruskan, tertunda tidak dipanggil', (tester) async {
      final h = mulai(() => batasiTulis(Future.value('soal-1')));
      await tester.pump();
      expect(h.jawaban, ['soal-1']);
      expect(h.tertunda, isEmpty);
    });

    testWidgets('tertunda: dipanggil sekali, lalu tetap menunggu sampai server menjawab', (tester) async {
      final server = Completer<String>();
      final h = mulai(() => batasiTulis(server.future));
      await tester.pump(batasTulis);
      expect(h.tertunda, ['tertunda']);
      await tester.pump(const Duration(minutes: 5));
      expect(h.jawaban, isEmpty);
      server.complete('soal-1');
      await tester.pump();
      expect(h.jawaban, ['soal-1']);
      expect(h.tertunda, ['tertunda']);
    });

    testWidgets('tertunda lalu ditolak: galat server diteruskan', (tester) async {
      final server = Completer<String>();
      final h = mulai(() => batasiTulis(server.future));
      await tester.pump(batasTulis);
      server.completeError(const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await tester.pump();
      expect(h.jawaban, ['Kamu tidak punya izin untuk melakukan ini.']);
    });

    testWidgets('layarnya mengabarkan sendiri selama masih tampil saat server menjawab (A-227)', (tester) async {
      for (final (tampil, ditolak, harapan) in [
        (true, false, HasilTertunda.disampaikan),
        (true, true, HasilTertunda.disampaikan),
        (false, false, HasilTertunda.tersimpan),
        (false, true, HasilTertunda.ditolak),
      ]) {
        hasil.clear();
        var masihTampil = true;
        final server = Completer<String>();
        unawaited(
          tungguTulis(() => batasiTulis(server.future), tertunda: () {}, disampaikan: () => masihTampil).then<void>((_) {}, onError: (Object _) {}),
        );
        await tester.pump(batasTulis);
        masihTampil = tampil;
        ditolak ? server.completeError(StateError('ditolak')) : server.complete('soal-1');
        await tester.pump();
        expect(hasil, [harapan], reason: 'tampil $tampil, ditolak $ditolak');
        expect(tulisanTertunda.value, 0);
      }
    });

    testWidgets('galat lain diteruskan apa adanya, tertunda tidak dipanggil', (tester) async {
      final h = mulai(() => batasiTulis(Future<void>.error(const GalatBimbel(kode: 'not-found', pesan: 'Data tidak ditemukan.'))));
      await tester.pump();
      expect(h.jawaban, ['Data tidak ditemukan.']);
      expect(h.tertunda, isEmpty);
    });
  });

  test('tulisan yang berhasil dan yang ditolak diteruskan apa adanya', () async {
    expect(await batasiTulis(Future.value(7)), 7);
    await expectLater(batasiTulis(Future<void>.error(StateError('ditolak'))), throwsStateError);
  });

  test('pesanGagal menyebut sebabnya; tulisan yang hanya tertunda tidak disebut gagal', () {
    const ditolak = GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
    expect(pesanGagal('Gagal menyimpan', ditolak), 'Gagal menyimpan: Kamu tidak punya izin untuk melakukan ini.');
    expect(pesanGagal('Gagal menyimpan', StateError('x')), 'Gagal menyimpan: ${GalatBimbel.pesanUmum}');
    expect(pesanGagal('Gagal menyimpan', GalatTertunda(Future.value())), galatTulisTertunda.pesan);
  });

  test('simpanan Firestore yang tidak selesai selalu dikabarkan lewat pesanGagal', () {
    final langsung = RegExp(r"'(Gagal (menyimpan|membuat|menghapus|mengubah)[^'\$]*|Gagal: |\$gagal: )\$\{GalatBimbel\.dari");
    final pelanggar = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')))
        if (langsung.hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(pelanggar, isEmpty);
  });
}
