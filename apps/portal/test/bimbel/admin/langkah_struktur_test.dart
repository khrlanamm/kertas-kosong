import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/halaman/bimbel/admin/langkah_struktur.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fixture_bimbel.dart' show idProgramContoh;
import 'bantu_langkah.dart';
import '../bantu/bantu_telusur.dart';

Finder _kolom(String label) => find.widgetWithText(TextField, label);
Finder get _simpan => find.widgetWithText(FilledButton, 'Simpan');
Finder get _tambahKelas => find.widgetWithText(OutlinedButton, 'Tambah kelas');

void main() {
  setUpAll(siapkanLokal);

  test('idMapelDari: huruf kecil dan angka saja, paling banyak 12 karakter', () {
    expect(idMapelDari('PU'), 'pu');
    expect(idMapelDari('Bahasa Inggris!'), 'bahasainggri');
    expect(idMapelDari('  '), '');
  });

  testWidgets('menampilkan kelas, mapel, fase, dan ringkasan jumlah pertemuan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    expect(find.text('Kelas A'), findsOneWidget);
    expect(find.text('Kelas B'), findsOneWidget);
    expect(find.text('Mapel 7'), findsOneWidget);
    expect(_kolom('Nama fase 3'), findsOneWidget);
    expect(_kolom('Nama fase 4'), findsNothing);
    expect(find.text('2 kelas x 7 mapel x 3 fase = 42 pertemuan'), findsOneWidget);
    expect(find.textContaining('tidak bisa dihapus'), findsOneWidget);
  });

  testWidgets('tambah kelas: id salah, ganda, dan batas empat ditolak dengan pesan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await isi(tester, _kolom('Id kelas baru'), 'A_1');
    await ketuk(tester, _tambahKelas);
    expect(find.textContaining('Id kelas 1 sampai 10 huruf atau angka'), findsOneWidget);
    await isi(tester, _kolom('Id kelas baru'), 'A');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas A sudah ada.'), findsOneWidget);
    await isi(tester, _kolom('Id kelas baru'), 'C');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas C'), findsOneWidget);
    expect(find.text('3 kelas x 7 mapel x 3 fase = 63 pertemuan'), findsOneWidget);
    await isi(tester, _kolom('Id kelas baru'), 'D');
    await ketuk(tester, _tambahKelas);
    expect(find.text('Kelas D'), findsOneWidget);
    // Sudah empat: tombol dan kolom mati.
    expect(tester.widget<OutlinedButton>(_tambahKelas).onPressed, isNull);
    expect(tester.widget<TextField>(_kolom('Id kelas baru')).enabled, isFalse);
  });

  testWidgets('hapus kelas memperbarui ringkasan dan menandai perubahan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.byTooltip('Hapus kelas B'));
    expect(find.text('Kelas B'), findsNothing);
    expect(find.text('1 kelas x 7 mapel x 3 fase = 21 pertemuan'), findsOneWidget);
    expect(find.text('Belum disimpan'), findsOneWidget);
  });

  testWidgets('preset 7 mapel UTBK: langsung bila kosong, konfirmasi bila sudah ada', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'mapel': <Object?>[]}))));
    expect(find.text('Belum ada mapel.'), findsOneWidget);
    await ketuk(tester, find.text('Pakai 7 mapel UTBK'));
    expect(find.text('Mapel 7'), findsOneWidget);
    expect(tester.widget<TextField>(_kolom('Nama mapel 1')).controller!.text, Kontrak.mapelBawaan.first.nama);
    expect(tester.widget<TextField>(_kolom('Id 4')).controller!.text, 'pk');
    // Sudah terisi: ada konfirmasi; Batal tidak mengubah apa pun.
    await ketuk(tester, find.text('Pakai 7 mapel UTBK'));
    expect(find.text('Ganti dengan 7 mapel UTBK?'), findsOneWidget);
    await ketuk(tester, find.text('Batal'));
    expect(find.text('Ganti dengan 7 mapel UTBK?'), findsNothing);
    await ketuk(tester, find.byTooltip('Hapus mapel 7'));
    expect(find.text('Mapel 7'), findsNothing);
    await ketuk(tester, find.text('Pakai 7 mapel UTBK'));
    await ketuk(tester, find.text('Ganti'));
    expect(find.text('Mapel 7'), findsOneWidget);
  });

  testWidgets('mapel baru: id mengikuti singkatan sampai diubah tangan', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'mapel': <Object?>[]}))));
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah mapel'));
    await isi(tester, _kolom('Nama mapel 1'), 'Biologi');
    expect(tester.widget<TextField>(_kolom('Id 1')).controller!.text, 'biologi');
    await isi(tester, _kolom('Singkatan 1'), 'BIO');
    expect(tester.widget<TextField>(_kolom('Id 1')).controller!.text, 'bio');
    await isi(tester, _kolom('Id 1'), 'bio2');
    await isi(tester, _kolom('Singkatan 1'), 'BIOL');
    expect(tester.widget<TextField>(_kolom('Id 1')).controller!.text, 'bio2');
  });

  testWidgets('galat mapel: id tidak sah, ganda, dan nama kosong dilaporkan dan menahan simpan', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await isi(tester, _kolom('Id 1'), 'PU!');
    await isi(tester, _kolom('Id 2'), 'pu');
    await isi(tester, _kolom('Nama mapel 3'), '');
    expect(find.textContaining('Mapel 1: id 1 sampai 12 huruf kecil atau angka'), findsOneWidget);
    await isi(tester, _kolom('Id 1'), 'pu');
    expect(find.textContaining('Mapel 2: id pu dipakai dua kali.'), findsOneWidget);
    expect(find.textContaining('Mapel 3: nama wajib diisi'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);
  });

  testWidgets('galat lebih dari lima: lima dulu, Lihat semua membuka sisanya', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    for (var i = 1; i <= 7; i++) {
      await isi(tester, _kolom('Id $i'), 'X$i!');
    }
    final galat = find.textContaining(': id 1 sampai 12 huruf kecil atau angka');
    expect(galat, findsNWidgets(5));
    expect(find.text('Lihat semua (7)'), findsOneWidget);
    await ketuk(tester, find.byKey(const Key('galat-lihat-semua')));
    expect(galat, findsNWidgets(7));
    await ketuk(tester, find.text('Tampilkan lebih sedikit'));
    expect(galat, findsNWidgets(5));
  });

  testWidgets('layar lebar: satu baris per mapel dan per fase; ponsel bertumpuk', (tester) async {
    double atas(Finder f) => tester.getTopLeft(f).dy;
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), lebar: 1280, tinggi: 900);
    expect(atas(_kolom('Singkatan 1')), atas(_kolom('Nama mapel 1')));
    expect(atas(_kolom('Id 1')), atas(_kolom('Nama mapel 1')));
    expect(tester.getTopLeft(_kolom('Singkatan 1')).dx, greaterThan(tester.getTopRight(_kolom('Nama mapel 1')).dx));
    expect(atas(_kolom('Nama mapel 2')), lessThan(atas(_kolom('Nama mapel 1')) + 130), reason: 'satu baris per mapel');
    final mulai = find.textContaining('Mulai: 1 Maret 2027');
    expect(mulai, findsOneWidget);
    expect((atas(mulai) - atas(_kolom('Nama fase 1'))).abs(), lessThan(24));

    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    expect(atas(_kolom('Singkatan 1')), greaterThan(atas(_kolom('Nama mapel 1'))));
    expect(atas(find.textContaining('Mulai: 1 Maret 2027')), greaterThan(atas(_kolom('Nama fase 1'))));
  });

  testWidgets('fase: tambah fase, tumpang tindih, dan batas pertemuan 100', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah fase'));
    expect(find.byTooltip('Hapus fase 4'), findsOneWidget);
    expect(tester.widget<TextField>(_kolom('Nama fase 4')).controller!.text, 'Fase 4');
    expect(find.text('2 kelas x 7 mapel x 4 fase = 56 pertemuan'), findsOneWidget);
    await ketuk(tester, _simpan);
    final fase = r.panggilan.single.perubahan['fase'] as List;
    expect(fase.last, {'no': 4, 'nama': 'Fase 4', 'mulai': '2027-04-12', 'selesai': '2027-04-18'});
    expect(fase.first, {'no': 1, 'nama': 'Fase 1', 'mulai': '2027-03-01', 'selesai': '2027-03-14'});
  });

  testWidgets('fase tumpang tindih dan struktur terlalu besar ditolak', (tester) async {
    final tumpang = programDraf(timpa: {
      'fase': [
        {'no': 1, 'nama': 'Fase 1', 'mulai': '2027-03-01', 'selesai': '2027-03-14'},
        {'no': 2, 'nama': 'Fase 2', 'mulai': '2027-03-10', 'selesai': '2027-03-28'},
        {'no': 3, 'nama': 'Fase 3', 'mulai': '2027-04-05', 'selesai': '2027-04-01'},
      ],
    });
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(tumpang)));
    await isi(tester, _kolom('Nama fase 1'), 'Fase satu');
    expect(find.text('• Fase 2: tidak boleh tumpang tindih dengan fase sebelumnya.'), findsOneWidget);
    expect(find.text('• Fase 3: tanggal mulai harus sebelum atau sama dengan tanggal selesai.'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(r.panggilan, isEmpty);

    final besar = programDraf(timpa: {'kelas': ['A', 'B', 'C', 'D']});
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(besar)));
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah fase'));
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah fase'));
    expect(find.text('4 kelas x 7 mapel x 5 fase = 140 pertemuan'), findsOneWidget);
    expect(find.text('• Struktur terlalu besar: kelas x mapel x fase paling banyak 100 pertemuan.'), findsOneWidget);
  });

  testWidgets('tanggal fase dipilih lewat pemilih tanggal dan dikirim', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.textContaining('Mulai: 1 Maret 2027'));
    expect(find.text('Tanggal mulai fase (WIB)'), findsOneWidget);
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mulai: 5 Maret 2027'), findsOneWidget);
    await ketuk(tester, _simpan);
    expect(((r.panggilan.single.perubahan['fase'] as List).first as Map)['mulai'], '2027-03-05');
  });

  testWidgets('pemilih tanggal fase membatasi mulai <= selesai', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    DatePickerDialog pemilih() => tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    Future<void> tutup() async {
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
    }

    await ketuk(tester, find.textContaining('Selesai: 14 Maret 2027'));
    expect(pemilih().firstDate, DateTime(2027, 3, 1));
    expect(pemilih().lastDate, DateTime(2035, 12, 31));
    await tutup();

    await ketuk(tester, find.textContaining('Mulai: 1 Maret 2027'));
    expect(pemilih().firstDate, DateTime(2024));
    expect(pemilih().lastDate, DateTime(2027, 3, 14));
    await tutup();
  });

  testWidgets('pemilih tanggal fase: pasangan kosong tidak membatasi, dan tanggal di luar 2024-2035 tidak gagal', (tester) async {
    final program = programDraf(timpa: {
      'fase': [
        {'no': 1, 'nama': 'Fase 1', 'mulai': '2040-01-10', 'selesai': ''},
      ],
    });
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(program)));
    DatePickerDialog pemilih() => tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));

    await ketuk(tester, find.textContaining('Mulai: 10 Januari 2040'));
    expect(pemilih().firstDate, DateTime(2024));
    expect(pemilih().lastDate, DateTime(2035, 12, 31));
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await ketuk(tester, find.textContaining('Selesai:'));
    expect(pemilih().firstDate, DateTime(2040, 1, 10));
    expect(pemilih().lastDate, DateTime(2040, 1, 10));
    expect(tester.takeException(), isNull);
  });

  testWidgets('simpan mengirim hanya kelas, mapel, dan fase', (tester) async {
    final r = await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())));
    await ketuk(tester, find.byTooltip('Hapus kelas B'));
    await ketuk(tester, _simpan);
    expect(r.panggilan.single.perubahan.keys.toSet(), {'kelas', 'mapel', 'fase'});
    expect(r.panggilan.single.perubahan['kelas'], ['A']);
    expect((r.panggilan.single.perubahan['mapel'] as List).first, {'id': 'pu', 'nama': 'Penalaran Umum', 'singkatan': 'PU'});
    expect(find.text('Tersimpan'), findsOneWidget);
  });

  testWidgets('Buat pertemuan: mati selama ada perubahan, lalu menampilkan hasil dan peringatan', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {'dibuat': 42, 'ada': 0, 'peringatan': ['Kelas C tidak punya pertemuan.']}, aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf(timpa: {'pertemuanDibuat': false}))), fungsi: fungsi);
    final tombol = find.widgetWithText(FilledButton, 'Buat pertemuan');
    expect(tester.widget<FilledButton>(tombol).onPressed, isNotNull);
    await ketuk(tester, find.byTooltip('Hapus kelas B'));
    expect(tester.widget<FilledButton>(tombol).onPressed, isNull);
    expect(find.text('Simpan struktur dulu sebelum membuat pertemuan.'), findsOneWidget);
    await ketuk(tester, _simpan);
    await ketuk(tester, tombol);
    final panggilan = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
    expect(panggilan, hasLength(1));
    expect(panggilan.single.data['programId'], idProgramContoh);
    expect(find.textContaining('42 pertemuan dibuat, 0 sudah ada.'), findsOneWidget);
    expect(find.textContaining('Kelas C tidak punya pertemuan.'), findsOneWidget);
  });

  testWidgets('Buat pertemuan gagal: pesan galat Indonesia tampil', (tester) async {
    final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'failed-precondition', pesan: 'Tindakan ini belum bisa dilakukan saat ini.'));
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), fungsi: fungsi);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Selaraskan pertemuan'));
    expect(find.text('Tindakan ini belum bisa dilakukan saat ini.'), findsOneWidget);
    expect(find.textContaining('pertemuan dibuat'), findsNothing);
  });

  testWidgets('hanya-baca: semua isian dan tombol nonaktif', (tester) async {
    await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programUbah(nama: 'tampilNama lengkap dan rekaman diturunkan'), bacaSaja: true)));
    expect(tester.widget<TextField>(_kolom('Nama mapel 1')).enabled, isFalse);
    expect(find.byTooltip('Hapus kelas A'), findsNothing);
    expect(_simpan, findsNothing);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Tambah fase')).onPressed, isNull);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Selaraskan pertemuan')).onPressed, isNull);
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await pasangLangkah(tester, (r) => LangkahStruktur(konteks: r.konteks(programDraf())), lebar: lebar, tinggi: tinggi, skala: skala);
        await ketuk(tester, find.widgetWithText(OutlinedButton, 'Tambah fase'));
        await isi(tester, _kolom('Id 1'), 'PU!');
        // Telusuri kelas, ketujuh mapel, keempat fase (satu baru ditambah), ringkasan galat, dan bagian Pertemuan di paling bawah.
        final h = await telusuriSemua(tester);
        expect(h.teks, containsAll([
          'Kelas A',
          'Kelas B',
          'Mata pelajaran',
          'Mapel 1',
          'Mapel 7',
          'Fase 1',
          'Fase 4',
          '2 kelas x 7 mapel x 4 fase = 56 pertemuan',
          '• Mapel 1: id 1 sampai 12 huruf kecil atau angka, tanpa spasi.',
          'Belum disimpan',
          'Selaraskan pertemuan',
          'Simpan struktur dulu sebelum membuat pertemuan.',
        ]));
      });
    }
  }
}
