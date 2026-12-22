import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_jadwal.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_pertemuan.dart';

import '../bantu/fake_repo_bimbel.dart';
import '../peserta/bantu_peserta.dart' as peserta;
import 'bantu_bersama.dart' as bersama;

// Beranda peserta, jadwal, dan halaman pertemuan memakai SATU aturan jendela Meet (util/bimbel/jendela_meet.dart): aktif dari
// mulai - 15 menit sampai selesai. Skenario temuan R16: kelas selesai 14.00 WIB, fasilitator membuka absen lagi sampai 17.00
// WIB. Pukul 14.30 ketiga layar harus sama: tidak ada tautan Meet yang bisa dibuka ke rapat yang sudah bubar.

const String _meetUrl = 'https://meet.google.com/abc-defg-hij';

// Pertemuan kelas A: 12.30 sampai 14.00\u00a0WIB pada 15 Maret 2027, absen dibuka lagi sampai 17.00\u00a0WIB.
final DateTime _mulai = DateTime.utc(2027, 3, 15, 5, 30);
final DateTime _selesai = DateTime.utc(2027, 3, 15, 7);

Pertemuan _pertemuan() => Pertemuan(
  id: 'A_pu_2',
  kelas: 'A',
  mapel: 'pu',
  fase: 2,
  judul: 'Sesi PU A fase 2',
  mulai: _mulai,
  selesai: _selesai,
  absenDibuka: true,
  absenSampai: _selesai.add(const Duration(hours: 3)),
  bukaKe: 1,
);

const Meet _meet = Meet(id: 'A_pu_2', tautan: _meetUrl);

/// 14.29 WIB: semenit sebelum selesai. Meet masih aktif di semua layar.
final DateTime _sebelumSelesai = _selesai.subtract(const Duration(minutes: 1));

/// 14.30 WIB: setengah jam sesudah selesai, absen terbuka lagi.
final DateTime _sesudahSelesai = _selesai.add(const Duration(minutes: 30));

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

bool _bisaDitekan(WidgetTester tester, Finder f) => tester.widget<ButtonStyleButton>(f.first).onPressed != null;

Future<void> _pasangBeranda(WidgetTester tester, DateTime sekarang) async {
  final repo = FakeRepoBimbel();
  peserta.isiBeranda(repo, pertemuan: [_pertemuan()], meet: [_meet]);
  await peserta.pasangBeranda(tester, repo: repo, sekarang: sekarang);
}

Future<void> _pasangJadwal(WidgetTester tester, DateTime sekarang) => bersama.pasangHalaman(
  tester,
  const HalamanJadwalProgram(),
  anggota: bersama.anggotaUji(PeranProgram.peserta),
  pertemuan: [_pertemuan()],
  meet: [_meet],
  sekarang: sekarang,
);

Future<void> _pasangPertemuan(WidgetTester tester, DateTime sekarang) => bersama.pasangPertemuan(
  tester,
  (pid, id) => HalamanPertemuan(programId: pid, pertemuanId: id),
  pertemuanId: 'A_pu_2',
  anggota: bersama.anggotaUji(PeranProgram.peserta),
  pertemuan: [_pertemuan()],
  sekarang: sekarang,
  siapkan: bersama.isiDasarPertemuan('A_pu_2', meet: _meet),
);

void main() {
  setUpAll(bersama.siapkanLokal);

  group('semenit sebelum selesai: Meet aktif di ketiga layar', () {
    testWidgets('beranda peserta', (tester) async {
      await _pasangBeranda(tester, _sebelumSelesai);
      expect(_bisaDitekan(tester, _tombol('Buka Google Meet')), isTrue);
    });

    testWidgets('jadwal', (tester) async {
      await _pasangJadwal(tester, _sebelumSelesai);
      expect(find.text('Buka Google Meet'), findsOneWidget);
    });

    testWidgets('halaman pertemuan', (tester) async {
      await _pasangPertemuan(tester, _sebelumSelesai);
      expect(find.text('Buka Google Meet'), findsOneWidget);
    });
  });

  group('selesai + 30 menit dengan absen dibuka lagi: Meet tidak aktif di ketiga layar', () {
    testWidgets('beranda peserta: tombol nonaktif, "Kelas ini sudah selesai."', (tester) async {
      await _pasangBeranda(tester, _sesudahSelesai);
      expect(_bisaDitekan(tester, _tombol('Buka Google Meet')), isFalse);
      expect(find.text('Kelas ini sudah selesai.'), findsOneWidget);
      // Absen memang terbuka lagi: tombol Absen tetap ada untuk pertemuan itu.
      expect(_tombol('Absen'), findsWidgets);
    });

    testWidgets('jadwal: tidak ada tombol Buka Google Meet', (tester) async {
      await _pasangJadwal(tester, _sesudahSelesai);
      expect(find.text('Buka Google Meet'), findsNothing);
      expect(find.text('Absen terbuka'), findsOneWidget, reason: 'syarat tes: pertemuan ini absen terbuka sesudah selesai');
    });

    testWidgets('halaman pertemuan: tidak ada tombol Buka Google Meet', (tester) async {
      await _pasangPertemuan(tester, _sesudahSelesai);
      expect(find.text('Buka Google Meet'), findsNothing);
      expect(find.text('Absen terbuka'), findsOneWidget, reason: 'syarat tes: pertemuan ini absen terbuka sesudah selesai');
    });
  });
}
