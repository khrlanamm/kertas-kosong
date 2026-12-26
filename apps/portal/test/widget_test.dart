import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/util/waktu.dart';
import 'package:portal/widget/jawaban.dart';

void main() {
  test('format durasi dan hitung mundur', () {
    expect(formatDurasi(1800), '30 menit');
    expect(formatDurasi(2550), '42,5 menit');
    expect(formatDurasi(5400), '1 jam 30 menit');
    expect(formatHitungMundur(const Duration(minutes: 9, seconds: 5)), '09:05');
    expect(formatHitungMundur(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
  });

  test('waktu WIB tidak bergantung zona waktu perangkat', () {
    final t = dariWib(DateTime(2027, 3, 1), const TimeOfDay(hour: 8, minute: 0));
    expect(t.toUtc(), DateTime.utc(2027, 3, 1, 1, 0));
    expect(keWib(t).hour, 8);
  });

  test('pemeriksaan kelengkapan soal', () {
    const opsi = [Opsi('a', 'Satu'), Opsi('b', 'Dua')];
    expect(const Soal(id: '', subtesId: 'pu', urutan: 1, tipe: TipeSoal.pg, teks: 'Soal', opsi: opsi).periksa(), 'Pilih kunci jawaban.');
    expect(const Soal(id: '', subtesId: 'pu', urutan: 1, tipe: TipeSoal.pg, teks: 'Soal', opsi: opsi, kunciPg: 'b').periksa(), isNull);
    expect(
      const Soal(id: '', subtesId: 'pu', urutan: 1, tipe: TipeSoal.bs, teks: 'Soal', pernyataan: [Opsi('p1', 'P')]).periksa(),
      'Tentukan kunci untuk pernyataan 1.',
    );
    expect(
      const Soal(id: '', subtesId: 'pm', urutan: 1, tipe: TipeSoal.isian, teks: 'Soal').periksa(),
      'Isi minimal satu jawaban yang diterima.',
    );
  });

  test('memperbarui soal tidak ikut menulis urutannya (A-227)', () {
    const soal = Soal(id: 's1', subtesId: 'pu', urutan: 7, tipe: TipeSoal.pg, teks: 'Soal', opsi: [Opsi('a', '1'), Opsi('b', '2')], kunciPg: 'b');
    expect(soal.keMap()['urutan'], 7);
    expect(soal.keMapUbah(), {...soal.keMap()}..remove('urutan'));
    expect(soal.keMapUbah().containsKey('urutan'), isFalse);
  });

  group('pemeriksaan soal menyebut letaknya (A-221)', () {
    String? pilihan(List<String> teks, {TipeSoal tipe = TipeSoal.pg}) => Soal(
      id: '',
      subtesId: 'pu',
      urutan: 1,
      tipe: tipe,
      teks: 'Soal',
      opsi: [for (final (i, t) in teks.indexed) Opsi('o$i', t)],
      kunciPg: 'o0',
      kunciPgk: const ['o0'],
    ).periksa();
    String? tabel(List<String> teks, {Set<int> berkunci = const {}}) => Soal(
      id: '',
      subtesId: 'pu',
      urutan: 1,
      tipe: TipeSoal.bs,
      teks: 'Soal',
      pernyataan: [for (final (i, t) in teks.indexed) Opsi('p$i', t)],
      kunciBs: {for (final i in berkunci) 'p$i': true},
    ).periksa();

    test('pilihan dan pernyataan yang kosong', () {
      expect(pilihan(['1', '2', '3', '4', '']), 'Pilihan E masih kosong. Isi, atau hapus pilihan itu.');
      expect(pilihan(['1', '', '3', ' ']), 'Pilihan B dan D masih kosong. Isi, atau hapus pilihan itu.');
      expect(pilihan(['', '2', '', ''], tipe: TipeSoal.pgk), 'Pilihan A, C, dan D masih kosong. Isi, atau hapus pilihan itu.');
      expect(tabel(['a', '', 'c']), 'Pernyataan 2 masih kosong. Isi, atau hapus pernyataan itu.');
    });

    test('pilihan dan pernyataan kembar', () {
      expect(pilihan(['x', 'y', 'x']), 'Pilihan A dan C isinya sama. Ubah salah satunya.');
      expect(pilihan(['x', 'y', 'x', 'x'], tipe: TipeSoal.pgk), 'Pilihan A, C, dan D isinya sama. Ubah salah satunya.');
      expect(pilihan(['kota  Gresik', 'kota Gresik ']), 'Pilihan A dan B isinya sama. Ubah salah satunya.', reason: 'hanya beda spasi');
      expect(pilihan(['Kota Gresik', 'kota Gresik']), isNull, reason: 'soal ejaan membandingkan huruf besar');
      expect(pilihan(['![](https://contoh.id/a.png)', '![](https://contoh.id/b.png)']), isNull);
      expect(tabel(['a', 'b', 'a'], berkunci: {0, 1, 2}), 'Pernyataan 1 dan 3 isinya sama. Ubah salah satunya.');
    });

    test('pernyataan yang belum punya kunci', () {
      expect(tabel(['a', 'b', 'c'], berkunci: {0}), 'Tentukan kunci untuk pernyataan 2 dan 3.');
      expect(tabel(['a', 'b', 'c'], berkunci: {0, 1, 2}), isNull);
    });
  });

  test('status terisi untuk navigasi soal', () {
    expect(jawabanTerisi(TipeSoal.pg, 'a'), isTrue);
    expect(jawabanTerisi(TipeSoal.pgk, <String>[]), isFalse);
    expect(jawabanTerisi(TipeSoal.bs, {'p1': true}, jumlahPernyataan: 2), isFalse);
    expect(jawabanTerisi(TipeSoal.bs, {'p1': true, 'p2': false}, jumlahPernyataan: 2), isTrue);
    expect(jawabanTerisi(TipeSoal.isian, '  '), isFalse);
  });

  testWidgets('pilihan ganda kompleks bisa memilih lebih dari satu jawaban', (tester) async {
    Object? jawaban;
    const soal = SoalPeserta(id: 's1', tipe: TipeSoal.pgk, teks: 'Pilih', opsi: [Opsi('a', 'Satu'), Opsi('b', 'Dua'), Opsi('c', 'Tiga')]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => InputJawaban(soal: soal, jawaban: jawaban, onUbah: (v) => setState(() => jawaban = v)),
          ),
        ),
      ),
    );
    await tester.tap(find.text('A'));
    await tester.pump();
    await tester.tap(find.text('C'));
    await tester.pump();
    expect(jawaban, ['a', 'c']);
  });
}
