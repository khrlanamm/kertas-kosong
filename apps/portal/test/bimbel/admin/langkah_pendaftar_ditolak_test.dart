import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show pembacaPendaftarDitolakProvider;
import 'package:portal/halaman/bimbel/admin/langkah_pendaftar.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/panel_detail.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/bantu_siklus.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_langkah.dart' show aturLayar;
import 'pendaftar/bantu_seleksi.dart';

// Temuan 23: daftar pendaftar admin dibaca dua kueri. Pendaftar aktif (menunggu dan diterima, paling banyak 3000) membentuk
// daftar utama dan dihitung kuota; pendaftar ditolak (paling banyak 300) hanya dimuat saat saringan "Tidak diterima" dibuka.
// Hasil sebanyak batas diberi spanduk karena sisanya tidak terbaca. Sebelumnya satu kueri tanpa filter memotong 900 dokumen
// pertama menurut id (acak) dan ikut menghitung yang ditolak, sehingga pendaftar menunggu bisa hilang tanpa kabar.

const _widget = LangkahPendaftar(programId: pid);

class _Dunia {
  _Dunia(this.repo, this.ditolak, this.fungsi, this.unduh);

  final FakeRepoBimbel repo;
  final PembacaDitolakPalsu ditolak;
  final FakeFungsiBimbel fungsi;
  final PerekamUnduhan unduh;
}

/// Pasang langkah Pendaftar dengan pembaca ditolak palsu (yang selalu mengizinkan akun) di samping repo palsu. `pasang` bersama
/// tidak dipakai karena tidak bisa menambah override pembaca ditolak.
Future<_Dunia> _pasang(
  WidgetTester tester, {
  Widget isi = _widget,
  List<PendaftarProgram>? aktif,
  List<PendaftarProgram>? ditolak,
  double lebar = 1280,
  double tinggi = 1400,
  double skala = 1.0,
}) async {
  aturLayar(tester, lebar, tinggi);
  final repo = FakeRepoBimbel();
  addTearDown(repo.tutup);
  final daftarAktif = aktif ?? [buatPeserta('p1', nama: 'Siti Aminah', menit: 0), buatPeserta('p2', nama: 'Rudi Hartono', menit: 1, status: 'diterima', kelas: 'A')];
  repo.isiProgram(pid, programBimbel());
  repo.isiPendaftarProgram(pid, daftarAktif);
  // Catatan internal kosong untuk tiap pendaftar, supaya panel detail tidak menyisakan indikator memuat yang berputar terus.
  for (final d in [...daftarAktif, ...?ditolak, _ditolak('p1')]) {
    repo.isiCatatanInternal(pid, d.uid, null);
  }
  final penjaga = PenjagaPendengar()..akunMasuk = true;
  final pembaca = PembacaDitolakPalsu(penjaga);
  addTearDown(pembaca.tutup);
  if (ditolak != null) pembaca.isi(pid, ditolak);
  final fungsi = FakeFungsiBimbel();
  final unduh = PerekamUnduhan();
  final router = GoRouter(initialLocation: '/uji', routes: [GoRoute(path: '/uji', builder: (context, state) => Scaffold(body: isi))]);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [...overrideBimbel(repo: repo, fungsi: fungsi, uid: uidAdminContoh), unduh.override, pembacaPendaftarDitolakProvider.overrideWithValue(pembaca)],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _Dunia(repo, pembaca, fungsi, unduh);
}

Finder _baris(String uid) => find.byKey(ValueKey('baris-$uid'));

Future<void> _pilihStatus(WidgetTester tester, String teks) async {
  await ketukDi(tester, find.byKey(const ValueKey('saring-status')));
  await tester.tap(find.text(teks).last);
  await tester.pumpAndSettle();
}

PendaftarProgram _ditolak(String uid, {String nama = 'Tono Ditolak', int menit = 0}) => buatPeserta(uid, nama: nama, status: 'ditolak', menit: menit);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('daftar utama hanya pendaftar aktif', () {
    testWidgets('pendaftar ditolak tidak dibaca sampai saringan "Tidak diterima" dibuka', (tester) async {
      final d = await _pasang(tester, ditolak: [_ditolak('x1')]);
      expect(d.ditolak.penjaga.dibuka, isEmpty, reason: 'kueri ditolak tidak boleh jalan di tampilan awal');
      expect(_baris('p1'), findsOneWidget);
      expect(_baris('p2'), findsOneWidget);
      expect(_baris('x1'), findsNothing);
      expect(find.textContaining('tidak diterima'), findsNothing, reason: 'jumlah yang belum dibaca tidak ditampilkan sebagai 0');
      expect(find.text('Menunggu dan diterima'), findsOneWidget, reason: 'tanpa saringan = pendaftar aktif, bukan "semua status"');
      expect(find.text('Semua status'), findsNothing);
    });

    testWidgets('saringan "Tidak diterima" memuat daftar ditolak, menampilkan jumlahnya, dan melepasnya saat ditutup', (tester) async {
      final d = await _pasang(tester, ditolak: [_ditolak('x1', nama: 'Tono Ditolak', menit: 5), _ditolak('x2', nama: 'Umi Ditolak', menit: 6)]);
      await _pilihStatus(tester, 'Tidak diterima');
      expect(d.ditolak.penjaga.dibuka, ['ditolak:$pid']);
      expect(_baris('x1'), findsOneWidget);
      expect(_baris('x2'), findsOneWidget);
      expect(_baris('p1'), findsNothing);
      expect(_baris('p2'), findsNothing);
      expect(find.text('2 tidak diterima'), findsOneWidget);
      expect(find.text('Menampilkan 2 dari 2 pendaftar.'), findsOneWidget);
      // Kuota hanya menghitung yang aktif; yang ditolak tidak mengurangi sisa kuota.
      expect(find.text('Kuota 2/200'), findsOneWidget);

      await _pilihStatus(tester, 'Menunggu dan diterima');
      expect(d.ditolak.penjaga.aktif, 0, reason: 'daftar ditolak dilepas begitu saringan ditutup');
      expect(_baris('p1'), findsOneWidget);
      expect(_baris('x1'), findsNothing);
      expect(find.textContaining('tidak diterima'), findsNothing);
    });

    testWidgets('angka di tab, ringkasan, dan kuota sama di semua filter; petunjuk menyebut di mana yang ditolak dilihat (A-212)', (tester) async {
      await _pasang(tester, ditolak: [_ditolak('x1', nama: 'Tono Ditolak', menit: 5), _ditolak('x2', nama: 'Umi Ditolak', menit: 6)]);
      final petunjuk = find.text('Pendaftar yang ditolak tidak dihitung di sini. Untuk melihatnya, pilih filter Status "Tidak diterima".');
      void angkaTetap(String saat) {
        for (final teks in ['Peserta (2)', 'Tentor (0)', '2 pendaftar', '1 menunggu', '1 diterima', 'Kuota 2/200']) {
          expect(find.text(teks), findsOneWidget, reason: '$saat: $teks');
        }
      }

      angkaTetap('awal');
      expect(petunjuk, findsOneWidget);
      await _pilihStatus(tester, 'Tidak diterima');
      angkaTetap('filter Tidak diterima');
      expect(find.text('2 tidak diterima'), findsOneWidget);
      expect(petunjuk, findsNothing);
      await _pilihStatus(tester, 'Menunggu');
      angkaTetap('filter Menunggu');
      expect(petunjuk, findsOneWidget);
    });

    testWidgets('memuat daftar ditolak: tampil indikator, bukan "tidak ada"', (tester) async {
      await _pasang(tester);
      await _pilihStatusTanpaTunggu(tester, 'Tidak diterima');
      expect(find.text('Memuat pendaftar yang tidak diterima'), findsOneWidget);
      expect(find.text('Tidak ada yang tidak diterima'), findsNothing);
    });

    testWidgets('belum ada yang ditolak: keadaan kosong yang jelas', (tester) async {
      await _pasang(tester, ditolak: const []);
      await _pilihStatus(tester, 'Tidak diterima');
      expect(find.text('Tidak ada yang tidak diterima'), findsOneWidget);
      expect(find.text('Belum ada pendaftar'), findsNothing);
      expect(find.text('0 tidak diterima'), findsOneWidget);
    });

    testWidgets('galat membaca daftar ditolak: pesan, Coba lagi membaca ulang, lalu daftar tampil', (tester) async {
      final d = await _pasang(tester);
      d.ditolak.gagal(pid, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await _pilihStatus(tester, 'Tidak diterima');
      expect(find.textContaining('Pendaftar yang tidak diterima belum bisa dimuat.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Tidak ada yang tidak diterima'), findsNothing, reason: 'galat tidak boleh tampak seperti "kosong"');
      // Daftar aktif dan saringan tetap bisa dipakai.
      expect(find.byKey(const ValueKey('saring-status')), findsOneWidget);
      final dibuka = d.ditolak.penjaga.dibuka.length;

      // Coba lagi membuka pendengar baru ke sumber (Firestore tidak memulihkan pendengar yang sudah berakhir).
      await ketukDi(tester, find.text('Coba lagi'));
      expect(d.ditolak.penjaga.dibuka.length, greaterThan(dibuka), reason: 'Coba lagi harus membuka pendengar baru ke sumber');
      expect(find.textContaining('Pendaftar yang tidak diterima belum bisa dimuat.'), findsOneWidget, reason: 'sumber masih gagal');

      d.ditolak.isi(pid, [_ditolak('x1')]);
      await tester.pumpAndSettle();
      expect(_baris('x1'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
    });
  });

  group('spanduk terpotong', () {
    List<PendaftarProgram> banyak(int n, {String status = 'menunggu'}) => [for (var i = 0; i < n; i++) buatPeserta('u$i', nama: 'Peserta $i', status: status, menit: i % 50)];

    testWidgets('3000 pendaftar aktif: spanduk menyebut bahwa yang tidak tampil bukan yang terakhir mendaftar (A-212)', (tester) async {
      await _pasang(tester, aktif: banyak(3000));
      expect(find.byKey(const ValueKey('terpotong-aktif')), findsOneWidget);
      expect(
        find.text('Program ini punya lebih dari 3000 pendaftar. Sebagian orang tidak tampil di sini (tidak menurut urutan daftar), tidak ikut dicari, dan tidak ada di CSV.'),
        findsOneWidget,
      );
    });

    testWidgets('2999 pendaftar aktif: semuanya terbaca, tanpa spanduk (A-212)', (tester) async {
      await _pasang(tester, aktif: banyak(2999));
      expect(find.byKey(const ValueKey('terpotong-aktif')), findsNothing);
      expect(find.textContaining('tidak menurut urutan daftar'), findsNothing);
      expect(find.text('2999 pendaftar'), findsOneWidget);
      expect(find.text('Unduh CSV (2999)'), findsOneWidget);
    });

    testWidgets('pendaftar ditolak sebanyak batas: spanduk dan jumlah "300+"', (tester) async {
      final ditolak = [for (var i = 0; i < Kontrak.kueriPendaftarDitolak.limit; i++) _ditolak('t$i', nama: 'Ditolak $i', menit: i % 50)];
      await _pasang(tester, ditolak: ditolak);
      await _pilihStatus(tester, 'Tidak diterima');
      expect(find.byKey(const ValueKey('terpotong-ditolak')), findsOneWidget);
      expect(find.text('Lebih dari 300 pendaftar tidak diterima. Sebagian tidak tampil di sini, tidak menurut urutan daftar.'), findsOneWidget);
      expect(find.text('300+ tidak diterima'), findsOneWidget);
      expect(find.byKey(const ValueKey('terpotong-aktif')), findsNothing);
    });

    testWidgets('pendaftar ditolak di bawah batas: tanpa spanduk dan jumlah apa adanya', (tester) async {
      final ditolak = [for (var i = 0; i < Kontrak.kueriPendaftarDitolak.limit - 1; i++) _ditolak('t$i', nama: 'Ditolak $i', menit: i % 50)];
      await _pasang(tester, ditolak: ditolak);
      await _pilihStatus(tester, 'Tidak diterima');
      expect(find.byKey(const ValueKey('terpotong-ditolak')), findsNothing);
      expect(find.text('299 tidak diterima'), findsOneWidget);
    });
  });

  group('panel detail mengikuti pendaftar yang pindah daftar', () {
    Future<void> bukaDetail(WidgetTester tester, String uid) async {
      await ketukDi(tester, _baris(uid));
      expect(find.byType(PanelDetailPendaftar), findsOneWidget);
    }

    testWidgets('pendaftar yang baru ditolak tetap tampil di panel (dibaca dari daftar ditolak)', (tester) async {
      final d = await _pasang(tester);
      await bukaDetail(tester, 'p1');
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Menunggu')), findsWidgets);
      expect(d.ditolak.penjaga.dibuka, isEmpty, reason: 'selama pendaftar masih di daftar aktif, daftar ditolak tidak dibaca');

      // Server menolak p1: p1 keluar dari daftar aktif dan masuk ke daftar ditolak.
      d.repo.isiPendaftarProgram(pid, [buatPeserta('p2', nama: 'Rudi Hartono', menit: 1, status: 'diterima', kelas: 'A')]);
      await tester.pump();
      await tester.pump();
      expect(find.text('Pendaftar tidak ditemukan. Mungkin datanya sudah dihapus.'), findsNothing, reason: 'tidak boleh tampak seperti data hilang');
      expect(find.text('Memuat pendaftar'), findsOneWidget);

      d.ditolak.isi(pid, [_ditolak('p1', nama: 'Siti Aminah')]);
      await tester.pumpAndSettle();
      expect(find.byType(PanelDetailPendaftar), findsOneWidget);
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Siti Aminah')), findsWidgets);
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Tidak diterima')), findsWidgets);
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Kembalikan ke menunggu')), findsOneWidget);
    });

    testWidgets('panel dari saringan "Tidak diterima" menemukan pendaftarnya', (tester) async {
      await _pasang(tester, ditolak: [_ditolak('x1', nama: 'Tono Ditolak')]);
      await _pilihStatus(tester, 'Tidak diterima');
      await bukaDetail(tester, 'x1');
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Tono Ditolak')), findsWidgets);
      expect(find.text('Pendaftar tidak ditemukan. Mungkin datanya sudah dihapus.'), findsNothing);
    });

    testWidgets('pendaftar yang benar-benar tidak ada di kedua daftar: "tidak ditemukan"', (tester) async {
      final d = await _pasang(tester, ditolak: const []);
      await bukaDetail(tester, 'p1');
      d.repo.isiPendaftarProgram(pid, [buatPeserta('p2', nama: 'Rudi Hartono', menit: 1, status: 'diterima', kelas: 'A')]);
      await tester.pumpAndSettle();
      expect(find.text('Pendaftar tidak ditemukan. Mungkin datanya sudah dihapus.'), findsOneWidget);
    });

    group('daftar yang terpotong batas: orangnya dibaca langsung (B7-t03)', () {
      final penuh = [for (var i = 0; i < Kontrak.kueriPendaftarDitolak.limit; i++) _ditolak('t$i', nama: 'Ditolak $i', menit: i % 50)];
      final hilang = find.text('Pendaftar tidak ditemukan. Mungkin datanya sudah dihapus.');

      /// Panel milik x1, yang tidak ada di antara 300 pendaftar ditolak yang termuat; dibuka seperti dari alamat detail akun.
      Future<_Dunia> buka(WidgetTester tester) async {
        final d = await _pasang(
          tester,
          ditolak: penuh,
          isi: Builder(
            builder: (context) => TextButton(onPressed: () => bukaPanelDetail(context, programId: pid, uid: 'x1', urutan: const []), child: const Text('Buka panel')),
          ),
        );
        d.repo.isiCatatanInternal(pid, 'x1', null);
        await tester.tap(find.text('Buka panel'));
        // Tanpa pumpAndSettle: selama orangnya dibaca, indikator memuatnya berputar terus.
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(PanelDetailPendaftar), findsOneWidget);
        return d;
      }

      testWidgets('yang ditolak di luar 300 yang termuat tetap tampil di panelnya', (tester) async {
        final d = await buka(tester);
        expect(hilang, findsNothing, reason: 'daftarnya terpotong, jadi belum tentu datanya dihapus');
        expect(find.text('Memuat pendaftar'), findsOneWidget);
        d.repo.isiPendaftarSaya(pid, 'x1', _ditolak('x1', nama: 'Xena Ditolak'));
        await tester.pumpAndSettle();
        expect(find.text('Xena Ditolak'), findsWidgets);
        expect(find.text('Kembalikan ke menunggu'), findsOneWidget);
      });

      testWidgets('datanya memang tidak ada: baru disebut tidak ditemukan', (tester) async {
        final d = await buka(tester);
        expect(hilang, findsNothing);
        d.repo.isiPendaftarSaya(pid, 'x1', null);
        await tester.pumpAndSettle();
        expect(hilang, findsOneWidget);
      });

      testWidgets('gagal dibaca: pesan dengan Coba lagi', (tester) async {
        final d = await buka(tester);
        d.repo.gagal(KunciRepo.pendaftarSaya(pid, 'x1'), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
        await tester.pumpAndSettle();
        expect(hilang, findsNothing);
        expect(find.textContaining('Pendaftar belum bisa dimuat.'), findsOneWidget);
        await ketukDi(tester, find.text('Coba lagi'));
        expect(find.textContaining('Pendaftar belum bisa dimuat.'), findsOneWidget, reason: 'sumbernya masih gagal');
        d.repo.isiPendaftarSaya(pid, 'x1', _ditolak('x1', nama: 'Xena Ditolak'));
        await tester.pumpAndSettle();
        expect(find.text('Xena Ditolak'), findsWidgets);
      });
    });

    testWidgets('galat membaca daftar ditolak di panel: pesan dengan Coba lagi, bukan "tidak ditemukan"', (tester) async {
      final d = await _pasang(tester);
      await bukaDetail(tester, 'p1');
      d.ditolak.gagal(pid, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      d.repo.isiPendaftarProgram(pid, [buatPeserta('p2', nama: 'Rudi Hartono', menit: 1, status: 'diterima', kelas: 'A')]);
      await tester.pumpAndSettle();
      expect(find.textContaining('Pendaftar yang tidak diterima belum bisa dimuat.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Pendaftar tidak ditemukan. Mungkin datanya sudah dihapus.'), findsNothing);
    });
  });
}

/// Pilih status tanpa menunggu bingkai terakhir selesai (untuk memeriksa keadaan memuat).
Future<void> _pilihStatusTanpaTunggu(WidgetTester tester, String teks) async {
  await ketukDi(tester, find.byKey(const ValueKey('saring-status')));
  await tester.tap(find.text(teks).last);
  await tester.pump();
}
