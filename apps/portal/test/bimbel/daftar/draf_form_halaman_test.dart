import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/util/bimbel/draf_form.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';

// Draf di halaman formulir: draf yang terlalu tua tidak dipulihkan, draf baru diberi stempel jam server, dan catatan
// "disimpan di browser ini" dengan tombol Hapus draf selalu terlihat selama ada draf (bukan hanya saat draf dipulihkan).

final String _kunci = kunciDrafForm(uid: uidPesertaContoh, programId: idProgramContoh, peran: 'peserta');

/// Penyimpan yang menolak semua tulisan, seperti `localStorage` yang diblokir.
class _MemoriTolakTulis extends PenyimpanDrafMemori {
  @override
  void tulis(String kunci, String nilai) {}
}

Future<Pasangan> _pasang(WidgetTester tester, {PenyimpanDrafMemori? draf}) {
  final p = programDaftar();
  final repo = FakeRepoBimbel()
    ..isiProgram(p.id, p)
    ..isiPendaftarSaya(p.id, uidPesertaContoh, null);
  final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'menunggu'});
  return pasangDaftar(
    tester,
    lokasi: '/program/${p.id}/daftar/peserta',
    repo: repo,
    fungsi: fungsi,
    pengguna: penggunaLengkap(),
    draf: draf,
  );
}

String _draf({required DateTime ditulis}) => jsonEncode({
  'v': 2,
  't': ditulis.millisecondsSinceEpoch,
  'teks': {'asal': 'Draf jawaban'},
});

Finder get _kolom => find.descendant(of: find.byKey(const ValueKey('pertanyaan-asal')), matching: find.byType(TextField));

String _isiKolom(WidgetTester tester) => tester.widget<TextField>(_kolom).controller!.text;

Future<void> _ketik(WidgetTester tester, String teks) async {
  await tester.ensureVisible(_kolom);
  await tester.enterText(_kolom, teks);
  await tester.pump();
}

void main() {
  setUpAll(siapkanLokal);

  final banner = find.byKey(const ValueKey('banner-draf'));

  group('umur draf saat formulir dibuka', () {
    testWidgets('draf berumur 6 hari masih dipulihkan', (tester) async {
      final draf = PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka.subtract(const Duration(days: 6)))});
      await _pasang(tester, draf: draf);
      expect(_isiKolom(tester), 'Draf jawaban');
      // Nama selalu dari profil, bukan dari draf lama.
      expect(find.text('Nama Dari Draf'), findsNothing);
      expect(banner, findsOneWidget);
    });

    testWidgets('draf berumur 8 hari diabaikan dan dihapus dari browser', (tester) async {
      final draf = PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka.subtract(const Duration(days: 8)))});
      await _pasang(tester, draf: draf);
      expect(_isiKolom(tester), isEmpty);
      expect(find.descendant(of: find.byKey(const ValueKey('ringkasan-akun')), matching: find.text('Rani Contoh')), findsOneWidget);
      expect(banner, findsNothing);
      expect(draf.isi, isEmpty);
    });
  });

  group('menyimpan draf', () {
    testWidgets('draf yang ditulis diberi stempel waktu jam server', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, draf: draf);
      await _ketik(tester, 'Draf yang sedang kuketik');
      final tersimpan = jsonDecode(draf.isi[_kunci]!) as Map;
      expect(tersimpan['t'], waktuBuka.millisecondsSinceEpoch);
    });
  });

  group('catatan draf dan tombol Hapus draf', () {
    testWidgets('belum ada draf: tidak ada catatan; sesudah mengetik: catatan dan tombol muncul', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, draf: draf);
      expect(banner, findsNothing);
      expect(find.text('Hapus draf'), findsNothing);

      await _ketik(tester, 'Draf yang sedang kuketik');
      expect(banner, findsOneWidget);
      expect(find.text('Draf disimpan di browser ini.'), findsOneWidget);
      expect(find.textContaining('komputer bersama'), findsOneWidget);
      expect(find.textContaining('7 hari'), findsOneWidget);
      expect(find.text('Hapus draf'), findsOneWidget);
    });

    testWidgets('draf yang dipulihkan tetap ditandai sebagai dipulihkan', (tester) async {
      final draf = PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka)});
      await _pasang(tester, draf: draf);
      expect(find.text('Isian terakhirmu dipulihkan dari draf di browser ini.'), findsOneWidget);
      expect(find.text('Hapus draf'), findsOneWidget);
    });

    testWidgets('Hapus draf pada draf yang baru diketik menghapusnya dari browser dan menyembunyikan catatan', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, draf: draf);
      await _ketik(tester, 'Draf yang sedang kuketik');
      expect(draf.isi.containsKey(_kunci), isTrue);

      await ketuk(tester, find.text('Hapus draf'));
      expect(draf.isi, isEmpty);
      expect(banner, findsNothing);
      expect(find.text('Draf dihapus dari browser ini.'), findsOneWidget);

      // Mengetik lagi membuat draf baru, dan catatannya muncul lagi.
      await _ketik(tester, 'Draf yang sedang kuketik lagi');
      expect(banner, findsOneWidget);
      expect(draf.isi.containsKey(_kunci), isTrue);
    });

    testWidgets('penyimpanan yang diblokir: tidak ada catatan yang berbohong soal draf tersimpan', (tester) async {
      await _pasang(tester, draf: _MemoriTolakTulis());
      await _ketik(tester, 'Draf yang sedang kuketik');
      expect(banner, findsNothing);
      expect(find.text('Hapus draf'), findsNothing);
    });
  });
}
