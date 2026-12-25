import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_sertifikat.dart';

import '../bantu/fake_repo_sertifikat.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_privasi.dart';

// Data saya memuat sertifikat atas nama akun (isi tercetak, status, kode; tanpa tautan berkas) di layar dan di berkas
// unduhan, dan dialog Keluar dari program menyebut sertifikat ikut terhapus (A-154).

final List<Sertifikat> _sertifikat = [
  Sertifikat(
    kode: '7K3M9QX2HC5V',
    uid: uidSaya,
    programId: idProgramContoh,
    judulProgram: 'Bimbel Ayo Kuliah 2027',
    peran: 'peserta',
    kelas: 'A',
    nama: 'Rani Contoh',
    nomor: '001/KK/2027',
    peranLabel: 'Peserta',
    keterangan: 'Kehadiran 12 pertemuan',
    periode: '1 Februari 2027 sampai 30 April 2027',
    terbit: '2027-05-03',
    adaBerkas: true,
    syaratTerpenuhi: DateTime.utc(2027, 5, 5, 3),
    dibuat: DateTime.utc(2027, 5, 3, 3),
  ),
  Sertifikat(
    kode: 'Z9Y8X7W6V5T4',
    uid: uidSaya,
    programId: 'seminar-1',
    judulProgram: 'Seminar Kampus Impian',
    peran: 'peserta',
    nama: 'Rani Contoh',
    nomor: 'SEM-01/2027',
    peranLabel: 'Peserta',
    terbit: '2027-03-14',
    status: StatusSertifikat.dicabut,
    alasanCabut: 'Nama tertulis salah.',
    dicabutPada: DateTime.utc(2027, 3, 20, 2),
    dibuat: DateTime.utc(2027, 3, 14, 3),
  ),
];

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Future<void> _tekan(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('bagian Sertifikat menampilkan isi tercetak, status, dan kode; tanpa sertifikat tampil pesan kosong', (tester) async {
    await pasangDataSaya(tester, isi: isiLengkap, sertifikat: FakeRepoSertifikat(saya: _sertifikat));
    await tester.ensureVisible(find.text('Bimbel Ayo Kuliah 2027'));
    expect(find.text('Sertifikat'), findsOneWidget);
    expect(find.text('Nomor 001/KK/2027, Peserta'), findsOneWidget);
    expect(find.text('Terbit 3 Mei 2027, kode 7K3M-9QX2-HC5V'), findsOneWidget);
    expect(find.text('Status: Dicabut (20 Maret 2027)'), findsOneWidget);
    expect(find.text('Alasan dicabut: Nama tertulis salah.'), findsOneWidget);
    // Terbaru dulu.
    expect(tester.getTopLeft(find.text('Bimbel Ayo Kuliah 2027')).dy, lessThan(tester.getTopLeft(find.text('Seminar Kampus Impian')).dy));

    await pasangDataSaya(tester, isi: isiLengkap);
    expect(find.text('Belum ada sertifikat atas namamu.'), findsOneWidget);
  });

  testWidgets('unduhan JSON memuat sertifikat tanpa tautan berkas', (tester) async {
    final h = await pasangDataSaya(tester, isi: isiLengkap, sertifikat: FakeRepoSertifikat(saya: _sertifikat));
    await _tekan(tester, _tombol('Unduh data saya'));
    final j = jsonDecode(h.unduhan.daftar.single.isi) as Map<String, dynamic>;
    final daftar = (j['sertifikat'] as List).cast<Map<String, dynamic>>();
    expect(daftar, hasLength(2));
    expect(daftar.first, {
      'kode': '7K3M-9QX2-HC5V',
      'urlVerifikasi': 'https://kertas-kosong-portal.web.app/v/7K3M-9QX2-HC5V',
      'programId': idProgramContoh,
      'judulProgram': 'Bimbel Ayo Kuliah 2027',
      'peran': 'peserta',
      'kelas': 'A',
      'nama': 'Rani Contoh',
      'nomor': '001/KK/2027',
      'peranLabel': 'Peserta',
      'keterangan': 'Kehadiran 12 pertemuan',
      'periode': '1 Februari 2027 sampai 30 April 2027',
      'terbit': '2027-05-03',
      'status': 'aktif',
      'alasanCabut': null,
      'dicabutPada': null,
      'adaBerkas': true,
      'surveiTerpenuhi': '2027-05-05T03:00:00.000Z',
      'tambahan': false,
      'dibuat': '2027-05-03T03:00:00.000Z',
    });
    expect(daftar.last['status'], 'dicabut');
    expect(h.unduhan.daftar.single.isi, isNot(contains('drive.google.com')));
    expect(j['bagianGagalDimuat'], isEmpty);
  });

  testWidgets('sertifikat gagal dimuat dicatat di bagianGagalDimuat', (tester) async {
    final repo = FakeRepoSertifikat()..gagalSaya(StateError('putus'));
    final h = await pasangDataSaya(tester, isi: isiLengkap, sertifikat: repo);
    expect(find.text('Bagian ini belum bisa dimuat. Periksa koneksi lalu coba lagi.'), findsOneWidget);
    await _tekan(tester, _tombol('Unduh data saya'));
    final j = jsonDecode(h.unduhan.daftar.single.isi) as Map<String, dynamic>;
    expect(j.containsKey('sertifikat'), isFalse);
    expect(j['bagianGagalDimuat'], ['sertifikat']);
  });

  testWidgets('Keluar dari program memperingatkan bahwa sertifikat program ikut terhapus', (tester) async {
    await pasangDataSaya(tester, isi: isiLengkap, sertifikat: FakeRepoSertifikat(saya: _sertifikat));
    await _tekan(tester, _tombol('Keluar dari program'));
    expect(find.textContaining('jawaban formulir kabar beserta berkasnya, dan sertifikatmu di'), findsOneWidget);
    expect(find.textContaining('tidak bisa dibuka atau diverifikasi lagi'), findsOneWidget);
  });
}
