import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/model.dart';
import 'package:portal/halaman/bimbel/privasi/bagian_data.dart';
import 'package:portal/halaman/bimbel/privasi/data_saya_provider.dart';
import 'package:portal/halaman/bimbel/privasi/ekspor_data.dart';

import '../bantu/bantu_seminar.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_privasi.dart';

// Kehadiran seminar di Data saya: tampil di rincian pendaftaran seminar dan ikut di berkas JSON (tanpa uid admin).

PendaftarProgram _seminar({({DateTime waktu, CaraHadir cara})? hadir}) => pendaftarSeminar(uid: uidSaya, nama: 'Rani Contoh', hadir: hadir);

final ({DateTime waktu, CaraHadir cara}) _hadirManual = (waktu: DateTime.utc(2027, 3, 6, 2), cara: CaraHadir.manual);

DataSaya _data({PendaftarProgram? pendaftar, List<PendaftarProgram> lain = const []}) => DataSaya(
  uid: uidSaya,
  pengguna: const AsyncData(Pengguna(uid: uidSaya, nama: 'Rani Contoh', email: 'rani@contoh.id', peran: Peran.siswa)),
  keanggotaan: const AsyncData(null),
  pendaftar: AsyncData(pendaftar),
  skor: const AsyncData(null),
  peringkat: const AsyncData([]),
  absen: const AsyncData([]),
  koreksi: const AsyncData([]),
  abstrak: const AsyncData([]),
  tryout: const AsyncData([]),
  pendaftaranLain: AsyncData(lain),
);

Map<String, dynamic> _urai(DataSaya d) => jsonDecode(bangunJsonDataSaya(d, waktu: DateTime.utc(2027, 3, 15, 5), versiPortal: 'uji-1')) as Map<String, dynamic>;

Future<void> _pasang(WidgetTester tester, PendaftarProgram p, {bool terbaca = true}) => tester.pumpWidget(
  MaterialApp(
    theme: temaUji,
    home: Scaffold(body: SingleChildScrollView(child: IsiPendaftaran(pendaftar: p, program: terbaca ? seminarContoh() : null, tampilJudul: true))),
  ),
);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('tampilan', () {
    testWidgets('seminar sudah hadir: waktu dan cara', (tester) async {
      await _pasang(tester, _seminar(hadir: _hadirManual));
      expect(find.text('Hadir di seminar'), findsOneWidget);
      expect(find.textContaining('09.00'), findsOneWidget);
      expect(find.textContaining('(Dicatat panitia)'), findsOneWidget);
    });

    testWidgets('seminar belum hadir', (tester) async {
      await _pasang(tester, _seminar());
      expect(find.text('Hadir di seminar'), findsOneWidget);
      expect(find.text('Belum tercatat'), findsOneWidget);
    });

    testWidgets('program yang tidak terbaca (mis. sedang dihapus) ditulis dengan kalimat, bukan id-nya (A-210)', (tester) async {
      await _pasang(tester, _seminar());
      expect(find.text(judulSeminar), findsOneWidget);
      await _pasang(tester, _seminar(), terbaca: false);
      expect(find.text('Nama program tidak tersedia'), findsOneWidget);
      expect(find.text(idSeminar), findsNothing);
    });

    testWidgets('pendaftaran bimbel tanpa baris hadir seminar', (tester) async {
      await _pasang(tester, pendaftarPeserta());
      expect(find.text('Hadir di seminar'), findsNothing);
    });
  });

  group('ekspor JSON', () {
    test('seminar hadir: waktu dan cara, tanpa uid admin yang mencatat', () {
      final j = _urai(_data(lain: [_seminar(hadir: _hadirManual)]));
      final seminar = (j['pendaftaranLain'] as List).single as Map<String, dynamic>;
      expect(seminar['hadirSeminar'], {'waktu': '2027-03-06T02:00:00.000Z', 'cara': 'manual'});
      expect(jsonEncode(j), isNot(contains(uidAdminContoh)));
    });

    test('seminar belum hadir: kunci ada dengan nilai null', () {
      final j = _urai(_data(pendaftar: _seminar()));
      expect((j['pendaftaran'] as Map).containsKey('hadirSeminar'), isTrue);
      expect(j['pendaftaran']['hadirSeminar'], isNull);
    });

    test('pendaftaran bimbel tanpa kunci hadirSeminar', () {
      final j = _urai(_data(pendaftar: pendaftarPeserta()));
      expect((j['pendaftaran'] as Map).containsKey('hadirSeminar'), isFalse);
    });
  });
}
