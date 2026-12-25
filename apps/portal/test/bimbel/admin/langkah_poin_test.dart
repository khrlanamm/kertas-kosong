import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/halaman/bimbel/admin/langkah_poin.dart';

import 'bantu_langkah.dart';
import '../bantu/bantu_telusur.dart';

Finder _kolom(String label) => find.widgetWithText(TextField, label);
Finder get _simpan => find.widgetWithText(FilledButton, 'Simpan');

void main() {
  setUpAll(siapkanLokal);

  testWidgets('menampilkan tujuh bidang dengan nilai program, rentang, dan keterangan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahPoin(konteks: r.konteks(programDraf())));
    for (final label in ['Poin hadir', 'Tambahan lintas kelas', 'Bonus maksimal', 'Pergantian kode QR (detik)', 'Lama absen terbuka (menit)', 'Poin abstrak', 'Masa abstrak (hari)']) {
      expect(_kolom(label), findsOneWidget, reason: label);
    }
    expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, '10');
    expect(tester.widget<TextField>(_kolom('Masa abstrak (hari)')).controller!.text, '14');
    expect(find.textContaining('Poin yang didapat peserta setiap kali absen di kelasnya sendiri. (0 sampai 100, bawaan 10)'), findsOneWidget);
    expect(find.text('Tersimpan'), findsOneWidget);
  });

  testWidgets('tombol Simpan mati sampai ada perubahan, lalu mengirim hanya kunci poin', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahPoin(konteks: r.konteks(programDraf())));
    expect(tester.widget<FilledButton>(_simpan).onPressed, isNull);
    await isi(tester, _kolom('Poin hadir'), '25');
    expect(find.text('Belum disimpan'), findsOneWidget);
    expect(r.perubahanBerganti, [true]);
    await ketuk(tester, _simpan);
    expect(r.panggilan, hasLength(1));
    expect(r.panggilan.single.perubahan.keys, ['poin']);
    expect(r.panggilan.single.perubahan['poin'], {'hadir': 25, 'lintasKelas': 0, 'bonusMaks': 5, 'kodeDetik': 60, 'absenMenit': 120, 'abstrak': 5, 'abstrakHari': 14});
    expect(find.text('Tersimpan'), findsOneWidget);
    expect(r.perubahanBerganti, [true, false]);
  });

  testWidgets('nilai di luar rentang ditolak dengan pesan dan tidak dikirim', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahPoin(konteks: r.konteks(programDraf())));
    await isi(tester, _kolom('Poin hadir'), '101');
    expect(find.text('Isi angka antara ${Kontrak.poinRentangHadirMin} dan ${Kontrak.poinRentangHadirMaks}.'), findsOneWidget);
    await isi(tester, _kolom('Pergantian kode QR (detik)'), '10');
    expect(find.text('Isi angka antara 20 dan 300.'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
    expect(find.textContaining('Periksa isian: Poin hadir, Pergantian kode QR (detik).'), findsOneWidget);
    // Kolom dikosongkan: bukan angka juga ditolak.
    await isi(tester, _kolom('Poin hadir'), '');
    expect(find.text('Isi angka antara 0 dan 100.'), findsOneWidget);
  });

  testWidgets('koma, titik, dan minus tampil seperti yang diketik lalu ditolak, tidak dibuang diam-diam (A-216)', (tester) async {
    const galat = 'Isi bilangan bulat, tanpa koma, titik, atau minus.';
    final r = await pasangLangkah(tester, (r) => LangkahPoin(konteks: r.konteks(programDraf())));
    for (final teks in ['2,5', '2.5', '-3']) {
      await isi(tester, _kolom('Poin hadir'), teks);
      expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, teks);
      expect(find.text(galat), findsOneWidget, reason: teks);
      await ketuk(tester, _simpan);
      expect(r.panggilan, isEmpty, reason: teks);
      await tutupPesan(tester);
    }
    await isi(tester, _kolom('Poin hadir'), '25');
    expect(find.text(galat), findsNothing);
    await ketuk(tester, _simpan);
    expect((r.panggilan.single.perubahan['poin'] as Map)['hadir'], 25);
  });

  testWidgets('Kembalikan bawaan memulihkan semua nilai dan menandai perubahan', (tester) async {
    final program = programDraf(timpa: {'poin': {'hadir': 40, 'lintasKelas': 7, 'bonusMaks': 9, 'kodeDetik': 100, 'absenMenit': 200, 'abstrak': 30, 'abstrakHari': 30}});
    final r = await pasangLangkah(tester, (r) => LangkahPoin(konteks: r.konteks(program)));
    expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, '40');
    await ketuk(tester, find.text('Kembalikan bawaan'));
    expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, '${Kontrak.poinBawaanHadir}');
    expect(tester.widget<TextField>(_kolom('Masa abstrak (hari)')).controller!.text, '${Kontrak.poinBawaanAbstrakHari}');
    expect(find.text('Belum disimpan'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan['poin'], {'hadir': 10, 'lintasKelas': 0, 'bonusMaks': 5, 'kodeDetik': 60, 'absenMenit': 120, 'abstrak': 5, 'abstrakHari': 14});
  });

  testWidgets('program yang sudah terbit atau selesai: dikatakan bahwa poin yang sudah tercatat tidak ikut berubah; draf tidak (A-216)', (tester) async {
    const kalimat =
        'Perubahan berlaku untuk kehadiran dan abstrak berikutnya. Poin yang sudah tercatat tidak berubah. Pergantian kode dan lama absen '
        'dipakai saat absen dibuka berikutnya, sedangkan masa abstrak langsung berlaku untuk semua pertemuan.';
    for (final (status, tampil) in [('draf', false), ('terbit', true), ('selesai', true)]) {
      await pasangLangkah(tester, (r) => LangkahPoin(konteks: r.konteks(programDraf(timpa: {'status': status}))));
      expect(find.text(kalimat), tampil ? findsOneWidget : findsNothing, reason: status);
    }
  });

  testWidgets('simpan gagal: tetap belum disimpan', (tester) async {
    final r = PerekamSimpan()..hasil = 'Terjadi kesalahan. Coba lagi.';
    await pasangLangkah(tester, (r) => LangkahPoin(konteks: r.konteks(programDraf())), perekam: r);
    await isi(tester, _kolom('Poin abstrak'), '8');
    await ketuk(tester, _simpan);
    expect(r.panggilan, hasLength(1));
    expect(find.text('Belum disimpan'), findsOneWidget);
    expect(tester.widget<FilledButton>(_simpan).onPressed, isNotNull);
  });

  testWidgets('hanya-baca: kolom nonaktif dan tanpa tombol Simpan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahPoin(konteks: r.konteks(programUbah(nama: 'tampilNama lengkap dan rekaman diturunkan'), bacaSaja: true)));
    expect(tester.widget<TextField>(_kolom('Poin hadir')).enabled, isFalse);
    expect(_simpan, findsNothing);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Kembalikan bawaan')).onPressed, isNull);
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await pasangLangkah(tester, (r) => LangkahPoin(konteks: r.konteks(programDraf())), lebar: lebar, tinggi: tinggi, skala: skala);
        await isi(tester, _kolom('Poin hadir'), '999');
        // Telusuri seluruh isian bertahap: dari isian pertama (dengan pesan galatnya) sampai tombol di paling bawah.
        final h = await telusuriSemua(tester);
        expect(h.teks, containsAll(['Poin dan absen', 'Poin hadir', 'Isi angka antara 0 dan 100.', 'Bonus maksimal', 'Lama absen terbuka (menit)', 'Masa abstrak (hari)', 'Kembalikan bawaan', 'Simpan', 'Belum disimpan']));
      });
    }
  }
}
