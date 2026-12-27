import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_presensi.dart' show StatusAbstrak;
import 'package:portal/data/bimbel/model_program.dart' show PeranProgram, ProgramBimbel;
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/halaman/bimbel/fasilitator/halaman_qr_absen.dart' show HalamanQrAbsen;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart' show suntinganBelumDisimpanProvider;
import 'package:portal/util/waktu.dart' show formatTanggalSingkat;
import 'package:portal/widget/bilah_aksi.dart';
import 'package:portal/widget/bimbel/kode_qr.dart';
import 'package:portal/widget/lonceng_kabar.dart';

import '../admin/pendaftar/bantu_seleksi.dart' show buatPeserta;
import '../bantu/bantu_telusur.dart' show garisFokusTombol, namaKolomTerbaca, paragraf, periksaNamaTombol;
import '../bantu/fake_repo_bimbel.dart' show KunciRepo;
import '../bantu/fixture_bimbel.dart';
import 'bantu_fasilitator.dart';

/// Pertemuan A_pu_1 dengan absen terbuka sampai [sampai] (bawaan 03.00 UTC, tutup kelas).
LingkunganUji _terbuka({DateTime? sampai, int bukaKe = 1, DateTime? sekarang}) {
  final env = LingkunganUji(sekarang: sekarang);
  final batas = sampai ?? selesaiUji;
  env.isiDasar(pertemuan: [buatPertemuan(absenDibuka: true, absenSampai: batas, bukaKe: bukaKe)]);
  env.isiPertemuanSaya('A_pu_1');
  env.programKode(absenSampai: batas, bukaKe: bukaKe);
  return env;
}

LingkunganUji _tertutup({bool jadwal = true, int bukaKe = 0}) {
  final env = LingkunganUji();
  env.isiDasar(pertemuan: [buatPertemuan(jadwal: jadwal, bukaKe: bukaKe)]);
  env.isiPertemuanSaya('A_pu_1');
  env.programKode(absenSampai: selesaiUji);
  return env;
}

String? _dataQr(WidgetTester tester) => tester.widgetList<KodeQr>(find.byType(KodeQr)).firstOrNull?.data;

void main() {
  setUpAll(() async {
    await siapkanLokal();
    await muatFontPortal();
  });

  testWidgets('judul bilah utuh di ponsel 320 px, di sebelah lonceng dan menu akun', (tester) async {
    temaUji = buatTema();
    addTearDown(() => temaUji = null);
    final env = _terbuka();
    env.repo
      ..isiKabarUmum(const [])
      ..isiBacaanKabar(uidFasilitatorContoh, null);
    await env.pasang(tester, lebar: 320, tinggi: 640);
    expect(tester.getSize(find.byType(LoncengKabar)).width, greaterThan(0));
    expect(paragraf(tester, find.descendant(of: find.byType(AppBar), matching: find.textContaining('QR absen'))).didExceedMaxLines, isFalse);
  });

  group('akses', () {
    testWidgets('peserta ditolak dan tidak ada panggilan server', (tester) async {
      final env = LingkunganUji();
      env.isiDasar(keanggotaan: keanggotaanFasilitator(peran: PeranProgram.peserta));
      await env.pasang(tester);
      expect(find.textContaining('Hanya fasilitator kelas ini'), findsOneWidget);
      expect(find.byType(KodeQr), findsNothing);
      expect(find.textContaining('Buka absen'), findsNothing);
      expect(env.fungsi.panggilan, isEmpty);
      expect(env.layar.dinyalakan, 0);
    });

    testWidgets('fasilitator slot lain ditolak', (tester) async {
      final env = LingkunganUji();
      env.isiDasar(slot: [buatSlot(kelas: 'B'), buatSlot(kelas: 'A', fasilitator: ['uid-fasil-lain'])]);
      await env.pasang(tester);
      expect(find.textContaining('Hanya fasilitator kelas ini'), findsOneWidget);
      expect(find.textContaining('Buka absen'), findsNothing);
    });

    testWidgets('fasilitator yang belum diterima ditolak', (tester) async {
      final env = LingkunganUji();
      env.isiDasar(keanggotaan: keanggotaanFasilitator(status: StatusPendaftar.menunggu));
      await env.pasang(tester);
      expect(find.textContaining('Hanya fasilitator kelas ini'), findsOneWidget);
    });

    testWidgets('tentor ditolak', (tester) async {
      final env = LingkunganUji();
      env.isiDasar(keanggotaan: keanggotaanFasilitator(peran: PeranProgram.tentor));
      await env.pasang(tester);
      expect(find.textContaining('Hanya fasilitator kelas ini'), findsOneWidget);
    });

    testWidgets('admin diizinkan tanpa keanggotaan', (tester) async {
      final env = LingkunganUji();
      env.isiDasar(tanpaKeanggotaan: true, uid: uidAdminContoh);
      env.isiPertemuanSaya('A_pu_1');
      await env.pasang(tester, uid: uidAdminContoh, admin: true);
      expect(find.textContaining('Hanya fasilitator kelas ini'), findsNothing);
      expect(find.text('Buka absen'), findsOneWidget);
    });

    testWidgets('pertemuan yang tidak ada', (tester) async {
      final env = LingkunganUji();
      env.isiDasar(pertemuan: [buatPertemuan(kelas: 'B')]);
      await env.pasang(tester);
      expect(find.text('Pertemuan tidak ditemukan'), findsOneWidget);
    });
  });

  group('absen belum dibuka', () {
    testWidgets('tampil tombol buka dan tidak memanggil kodeAbsen', (tester) async {
      final env = _tertutup();
      await env.pasang(tester);
      expect(find.text('Absen belum dibuka'), findsOneWidget);
      expect(find.text('Buka absen'), findsOneWidget);
      expect(find.byType(KodeQr), findsNothing);
      expect(env.panggilanKode, 0);
      expect(env.layar.dinyalakan, 1);
    });

    testWidgets('pertemuan belum berjadwal', (tester) async {
      final env = _tertutup(jadwal: false);
      await env.pasang(tester);
      expect(find.text('Jadwal belum diatur panitia'), findsOneWidget);
      expect(find.textContaining('Buka absen'), findsNothing);
    });

    testWidgets('buka absen menampilkan QR, kode 3-3, dan hitung mundur', (tester) async {
      final env = _tertutup();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {
        'absenDibuka': true,
        'absenSampaiMs': selesaiUji.millisecondsSinceEpoch,
        'bukaKe': 1,
      }, aksi: Kontrak.aksiKelolaPresensiBuka);
      await env.pasang(tester);
      await ketuk(tester, find.text('Buka absen'));

      expect(env.presensi(Kontrak.aksiKelolaPresensiBuka), hasLength(1));
      expect(env.presensi(Kontrak.aksiKelolaPresensiBuka).single.data.containsKey('rotasi'), isFalse);
      expect(env.panggilanKode, 1);
      expect(find.text('123 456'), findsOneWidget);
      // Jam tes 01.10.10: 50 detik lagi sebelum kode berganti.
      expect(find.text('Kode berganti dalam 50 detik'), findsOneWidget);
      expect(find.text('Kode berikutnya sudah siap.'), findsOneWidget);
      final url = _dataQr(tester)!;
      expect(url, startsWith('$asalUji/absen?p=$idProgramContoh&s=A_pu_1&k='));
      expect(url, endsWith('Tkn10abcdefghijk'));
      expect(find.text('Tutup absen'), findsOneWidget);
      expect(find.text('Putar ulang kode'), findsOneWidget);
    });

    testWidgets('galat jendela waktu ditampilkan persis dan tombol aktif kembali', (tester) async {
      final env = _tertutup();
      env.fungsi.aturGalat(
        Kontrak.callableKelolaPresensi,
        const GalatBimbel(kode: 'failed-precondition', pesan: 'Absen baru bisa dibuka 60 menit sebelum kelas.'),
        aksi: Kontrak.aksiKelolaPresensiBuka,
      );
      await env.pasang(tester);
      await ketuk(tester, find.text('Buka absen'));
      expect(find.text('Absen baru bisa dibuka 60 menit sebelum kelas.'), findsWidgets);
      expect(find.byType(KodeQr), findsNothing);
      final tombol = tester.widget<FilledButton>(find.ancestor(of: find.text('Buka absen'), matching: find.byType(FilledButton)));
      expect(tombol.onPressed, isNotNull);
    });

    testWidgets('tombol dinonaktifkan selama proses buka', (tester) async {
      final env = _tertutup();
      final tahan = env.fungsi.tahan(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiBuka);
      await env.pasang(tester);
      await tester.tap(find.text('Buka absen'));
      await tester.pump();
      final tombol = tester.widget<FilledButton>(find.ancestor(of: find.text('Buka absen'), matching: find.byType(FilledButton)));
      expect(tombol.onPressed, isNull);
      tahan.complete({'absenDibuka': true, 'absenSampaiMs': selesaiUji.millisecondsSinceEpoch, 'bukaKe': 1});
      await tester.pumpAndSettle();
      expect(find.text('Tutup absen'), findsOneWidget);
    });
  });

  group('kode berputar', () {
    testWidgets('berputar lokal menurut jam server tanpa memanggil server tiap detik', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      expect(env.panggilanKode, 1);
      expect(find.text('123 456'), findsOneWidget);
      expect(find.text('Kode berganti dalam 50 detik'), findsOneWidget);

      // 30 detik berselang: hitung mundur turun, kode sama, tidak ada panggilan baru.
      for (var i = 0; i < 30; i++) {
        await env.maju(tester, const Duration(seconds: 1));
      }
      expect(find.text('123 456'), findsOneWidget);
      expect(find.text('Kode berganti dalam 20 detik'), findsOneWidget);

      // Melewati batas periode: kode berikutnya tampil dari daftar yang sudah ada.
      await env.maju(tester, const Duration(seconds: 21));
      expect(find.text('123 457'), findsOneWidget);
      expect(find.text('Kode berganti dalam 59 detik'), findsOneWidget);
      final urlBaru = _dataQr(tester)!;
      expect(urlBaru, endsWith('Tkn11abcdefghijk'));

      // Kode ketiga lagi.
      await env.maju(tester, const Duration(seconds: 60));
      expect(find.text('123 458'), findsOneWidget);
      expect(env.panggilanKode, 1, reason: 'Putaran lokal tidak boleh memanggil server');
    });

    testWidgets('daftar diambil ulang setelah usang atau hampir habis, bukan tiap detik', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      expect(env.panggilanKode, 1);
      await env.maju(tester, const Duration(minutes: 2));
      expect(env.panggilanKode, 1);
      await env.maju(tester, const Duration(minutes: 1, seconds: 10));
      await tester.pumpAndSettle();
      expect(env.panggilanKode, 2);
      // Detak berikutnya tidak memicu pengambilan lagi.
      await env.maju(tester, const Duration(seconds: 1));
      await env.maju(tester, const Duration(seconds: 1));
      expect(env.panggilanKode, 2);
    });

    testWidgets('diambil ulang saat bukaKe pertemuan berubah', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      expect(env.panggilanKode, 1);
      // Rahasia diputar di perangkat lain: bukaKe naik dan server memberi daftar baru.
      env.programKode(absenSampai: selesaiUji, bukaKe: 2, kodeDasar: 654321);
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 2)]);
      await tester.pumpAndSettle();
      expect(env.panggilanKode, 2);
      expect(find.text('654 321'), findsOneWidget);
      expect(find.text('123 456'), findsNothing);
    });

    testWidgets('diambil ulang saat kembali ke tab', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      expect(env.panggilanKode, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(env.panggilanKode, 2);
    });

    testWidgets('galat mengambil kode ditampilkan dengan tombol coba lagi', (tester) async {
      final env = _terbuka();
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await env.pasang(tester);
      expect(find.textContaining('Kode belum bisa dimuat'), findsOneWidget);
      expect(find.textContaining(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      env.programKode(absenSampai: selesaiUji);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.text('123 456'), findsOneWidget);
      expect(find.textContaining('Kode belum bisa dimuat'), findsNothing);
    });

    // Nama lama ("dilepas saat ditutup") menyiratkan pelepasan saat absen ditutup. Yang diuji dan memang dikehendaki:
    // wake lock menyala selama layar QR terbuka dan dimatikan hanya saat halamannya ditutup (dispose).
    testWidgets('wake lock dinyalakan saat layar QR dibuka dan dimatikan saat halamannya ditutup', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      expect(env.layar.dinyalakan, 1);
      expect(env.layar.dimatikan, 0);
      await tester.pumpWidget(const SizedBox());
      expect(env.layar.dimatikan, 1);
    });

    testWidgets('wake lock tetap menyala saat absen ditutup karena layarnya masih dipakai', (tester) async {
      final env = _terbuka();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'ditutup': true}, aksi: Kontrak.aksiKelolaPresensiTutup);
      await env.pasang(tester);
      await ketuk(tester, find.text('Tutup absen'));
      await tester.tap(find.widgetWithText(FilledButton, 'Tutup absen'));
      await tester.pumpAndSettle();
      expect(find.text('Buka absen lagi'), findsOneWidget);
      expect(env.layar.dinyalakan, 1);
      expect(env.layar.dimatikan, 0, reason: 'fasilitator masih bisa membuka lagi di layar yang sama');
      await tester.pumpWidget(const SizedBox());
      expect(env.layar.dimatikan, 1);
    });
  });

  group('absen ditutup', () {
    testWidgets('berhenti menampilkan QR bila absenSampai lewat', (tester) async {
      final env = _terbuka(sampai: DateTime.utc(2027, 3, 1, 1, 12));
      await env.pasang(tester);
      expect(find.byType(KodeQr), findsOneWidget);
      await env.maju(tester, const Duration(minutes: 3));
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Absen ditutup'), findsWidgets);
      expect(find.text('Buka absen lagi'), findsOneWidget);
      expect(env.panggilanKode, 1);
    });

    testWidgets('tutup absen meminta konfirmasi lalu menutup', (tester) async {
      final env = _terbuka();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'ditutup': true}, aksi: Kontrak.aksiKelolaPresensiTutup);
      await env.pasang(tester);
      await ketuk(tester, find.text('Tutup absen'));
      expect(find.text('Tutup absen?'), findsOneWidget);
      expect(env.presensi(Kontrak.aksiKelolaPresensiTutup), isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Tutup absen'));
      await tester.pumpAndSettle();
      expect(env.presensi(Kontrak.aksiKelolaPresensiTutup), hasLength(1));
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Buka absen lagi'), findsOneWidget);
    });

    testWidgets('batal pada konfirmasi tidak memanggil server', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      await ketuk(tester, find.text('Tutup absen'));
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(env.presensi(Kontrak.aksiKelolaPresensiTutup), isEmpty);
      expect(find.byType(KodeQr), findsOneWidget);
    });

    testWidgets('putar ulang kode: konfirmasi lalu buka dengan rotasi', (tester) async {
      final env = _terbuka();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {
        'absenDibuka': true,
        'absenSampaiMs': selesaiUji.millisecondsSinceEpoch,
        'bukaKe': 2,
      }, aksi: Kontrak.aksiKelolaPresensiBuka);
      await env.pasang(tester);
      await ketuk(tester, find.text('Putar ulang kode'));
      expect(find.textContaining('Kode yang sekarang tampil langsung mati'), findsOneWidget);
      env.programKode(absenSampai: selesaiUji, bukaKe: 2, kodeDasar: 777000);
      await tester.tap(find.widgetWithText(FilledButton, 'Putar ulang'));
      await tester.pumpAndSettle();
      final panggilan = env.presensi(Kontrak.aksiKelolaPresensiBuka);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data['rotasi'], true);
      expect(find.text('777 000'), findsOneWidget);
      expect(find.text('123 456'), findsNothing);
    });

    testWidgets('program yang sudah selesai: baca saja', (tester) async {
      final env = LingkunganUji(sekarang: DateTime.utc(2027, 6, 1, 5));
      env.isiDasar(pertemuan: [buatPertemuan()]);
      env.isiPertemuanSaya('A_pu_1', absen: [buatAbsen('uid-peserta-2')], skor: [buatSkor('uid-peserta-2', 'Siti A.')]);
      await env.pasang(tester);
      expect(find.textContaining('Program sudah berakhir'), findsWidgets);
      expect(find.textContaining('Buka absen'), findsNothing);
      expect(find.text('Tambah hadir manual'), findsNothing);
      expect(find.text('Siti A.'), findsOneWidget);
    });
  });

  group('mode layar bersama', () {
    testWidgets('menyembunyikan daftar hadir, tombol, dan nama peserta', (tester) async {
      final env = _terbuka();
      env.isiPertemuanSaya(
        'A_pu_1',
        absen: [buatAbsen('uid-peserta-2')],
        abstrak: [buatAbstrak('uid-peserta-1')],
        skor: [buatSkor('uid-peserta-2', 'Siti A.'), buatSkor('uid-peserta-1', 'Budi S.')],
      );
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      expect(find.text('Daftar hadir'), findsOneWidget);
      expect(find.text('Siti A.'), findsOneWidget);
      expect(find.text('Budi S.'), findsOneWidget);

      await ketuk(tester, find.text('Mode layar bersama'));
      expect(find.text('Daftar hadir'), findsNothing);
      expect(find.text('Abstrak menunggu tinjauan'), findsNothing);
      expect(find.text('Siti A.'), findsNothing);
      expect(find.text('Budi S.'), findsNothing);
      expect(find.text('Tutup absen'), findsNothing);
      expect(find.text('Putar ulang kode'), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(find.textContaining('dewi@contoh.id'), findsNothing);
      // Yang tersisa: nama kelas, QR, kode, hitung mundur.
      expect(find.text('Kelas A · Penalaran Umum'), findsOneWidget);
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('123 456'), findsOneWidget);
      expect(find.textContaining('Kode berganti dalam'), findsOneWidget);

      await tester.tap(find.byTooltip('Keluar dari mode layar bersama'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar hadir'), findsOneWidget);
      expect(find.text('Siti A.'), findsOneWidget);
    });

    testWidgets('ponsel lanskap di mode layar bersama: QR dan kode bersebelahan, terlihat tanpa menggulir', (tester) async {
      final env = _terbuka();
      await env.pasang(tester, lebar: 844, tinggi: 390);
      await ketuk(tester, find.text('Mode layar bersama'));
      final qr = tester.getRect(find.byType(KodeQr));
      final hitung = tester.getRect(find.textContaining('Kode berganti dalam'));
      expect(hitung.left, greaterThan(qr.right));
      expect(qr.bottom, lessThan(390));
      expect(hitung.bottom, lessThan(390));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tombol keluar berlatar gelap: garis fokus papan ketiknya putih', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      final env = _terbuka();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await ketuk(tester, find.text('Mode layar bersama'));
      expect(await garisFokusTombol(tester, 'Keluar dari mode layar bersama'), (Colors.white, 3.0));
    });

    testWidgets('kode tetap berputar di mode layar bersama', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      await ketuk(tester, find.text('Mode layar bersama'));
      await env.maju(tester, const Duration(seconds: 51));
      expect(find.text('123 457'), findsOneWidget);
      expect(env.panggilanKode, 1);
    });
  });

  group('daftar hadir langsung', () {
    LingkunganUji dua() {
      final env = _terbuka();
      env.isiPertemuanSaya(
        'A_pu_1',
        absen: [
          buatAbsen('uid-peserta-2', waktu: mulaiUji.add(const Duration(minutes: 12))),
          buatAbsen('uid-peserta-1', kelasAsal: 'B', lintas: true, bonus: 2, manual: true, waktu: mulaiUji.add(const Duration(minutes: 5))),
        ],
        skor: [buatSkor('uid-peserta-2', 'Siti A.'), buatSkor('uid-peserta-1', 'Budi S.', kelas: 'B')],
      );
      return env;
    }

    testWidgets('hadir manual yang dicatat di hari lain ditulis beserta tanggalnya', (tester) async {
      final env = _terbuka();
      final besok = mulaiUji.add(const Duration(days: 1, minutes: 5));
      env.isiPertemuanSaya('A_pu_1', absen: [buatAbsen('uid-peserta-1', manual: true, waktu: besok)], skor: [buatSkor('uid-peserta-1', 'Budi S.')]);
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      expect(find.text(formatTanggalSingkat(besok)), findsOneWidget);
    });

    testWidgets('baris memuat nama, kelas asal, penanda lintas dan manual, waktu, poin dasar', (tester) async {
      final env = dua();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      expect(find.text('2 hadir, 1 dari kelas lain'), findsOneWidget);
      expect(find.text('Siti A.'), findsOneWidget);
      expect(find.text('Budi S.'), findsOneWidget);
      expect(find.text('Kelas B'), findsOneWidget);
      expect(find.text('Lintas kelas'), findsOneWidget);
      expect(find.text('Dicatat manual'), findsOneWidget);
      expect(find.text('Poin dasar 10'), findsNWidgets(2));
      expect(find.text('08.12 WIB'), findsOneWidget);
      // Terbaru dulu.
      expect(tester.getTopLeft(find.text('Siti A.')).dy, lessThan(tester.getTopLeft(find.text('Budi S.')).dy));
    });

    testWidgets('cari nama menyaring baris; bonus baris yang tersembunyi tetap ikut disimpan', (tester) async {
      final env = dua();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'diperbarui': 1}, aksi: Kontrak.aksiKelolaPresensiBonus);
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await isiTeks(tester, find.widgetWithText(TextField, 'Bonus').first, '4');
      await isiTeks(tester, find.widgetWithText(TextField, 'Cari nama peserta'), 'budi');
      expect(find.text('Budi S.'), findsOneWidget);
      expect(find.text('Siti A.'), findsNothing);
      await isiTeks(tester, find.widgetWithText(TextField, 'Cari nama peserta'), 'tidak ada');
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      await ketuk(tester, find.text('Tampilkan semua'));
      expect(find.text('Siti A.'), findsOneWidget);
      await isiTeks(tester, find.widgetWithText(TextField, 'Cari nama peserta'), 'budi');
      await ketuk(tester, find.text('Simpan bonus (1)'));
      expect(env.presensi(Kontrak.aksiKelolaPresensiBonus).single.data['daftar'], [
        {'uid': 'uid-peserta-2', 'bonus': 4},
      ]);
    });

    testWidgets('kolom Bonus dibacakan dengan nama pesertanya, terpisah dari teks di kartunya', (tester) async {
      final semantik = tester.ensureSemantics();
      final env = dua();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      final bonus = find.widgetWithText(TextField, 'Bonus');
      expect([for (var i = 0; i < 2; i++) namaKolomTerbaca(tester, bonus.at(i))], ['Bonus Siti A.', 'Bonus Budi S.']);
      semantik.dispose();
    });

    testWidgets('pembaca layar: Hapus hadir menyebut pesertanya (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      await dua().pasang(tester, lebar: 1280, tinggi: 1600);
      periksaNamaTombol(['Hapus hadir Siti A.', 'Hapus hadir Budi S.']);
      semantik.dispose();
    });

    testWidgets('meninggalkan layar dengan bonus belum disimpan bertanya dulu', (tester) async {
      final env = dua();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await isiTeks(tester, find.widgetWithText(TextField, 'Bonus').first, '3');
      await ketuk(tester, find.byType(BackButton));
      expect(find.text('Buang bonus yang belum disimpan?'), findsOneWidget);
      await ketuk(tester, find.text('Batal'));
      expect(find.text('QR absen'), findsOneWidget);
      await ketuk(tester, find.byType(BackButton));
      await ketuk(tester, find.widgetWithText(FilledButton, 'Buang'));
      expect(find.text('Detail palsu A_pu_1'), findsOneWidget);
    });

    testWidgets('tanpa perubahan bonus: kembali langsung', (tester) async {
      final env = dua();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await ketuk(tester, find.byType(BackButton));
      expect(find.text('Buang bonus yang belum disimpan?'), findsNothing);
      expect(find.text('Detail palsu A_pu_1'), findsOneWidget);
    });

    testWidgets('daftar kosong', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      expect(find.text('Belum ada yang hadir'), findsOneWidget);
    });

    testWidgets('nama yang belum ada di skor tampil sebagai pengganti dan tidak memicu putaran tanpa akhir', (tester) async {
      final env = _terbuka();
      env.isiPertemuanSaya('A_pu_1', absen: [buatAbsen('uid-baru')], skor: []);
      await env.pasang(tester);
      expect(find.text('(tanpa nama)'), findsOneWidget);
    });

    group('nama peserta yang baru pertama kali hadir (A-215)', () {
      final semua = KunciRepo.peringkat(idProgramContoh);
      String satu(String uid) => KunciRepo.skorSaya(idProgramContoh, uid);

      testWidgets('dua pendatang: daftar skor dibaca sekali, dan hanya skor mereka yang dipantau sendiri', (tester) async {
        final env = dua();
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        expect(env.repo.diambil, [semua], reason: 'absen yang termuat lebih dulu tidak mengulang pembacaan skor');

        final hadir = [
          buatAbsen('uid-peserta-2', waktu: mulaiUji.add(const Duration(minutes: 12))),
          buatAbsen('uid-peserta-1', kelasAsal: 'B', lintas: true, waktu: mulaiUji.add(const Duration(minutes: 5))),
        ];
        for (final (uid, nama) in const [('uid-peserta-3', 'Rina P.'), ('uid-peserta-4', 'Tono W.')]) {
          env.repo.isiSkorSaya(idProgramContoh, uid, buatSkor(uid, nama));
          hadir.add(buatAbsen(uid, waktu: mulaiUji.add(const Duration(minutes: 20))));
          env.repo.isiAbsenPertemuan(idProgramContoh, 'A_pu_1', [...hadir]);
          await tester.pumpAndSettle();
          expect(find.text(nama), findsOneWidget);
        }
        expect(find.text('(tanpa nama)'), findsNothing);
        expect(env.repo.diambil, [semua]);
        expect(env.repo.skorDipantau, ['uid-peserta-3', 'uid-peserta-4']);
      });

      testWidgets('daftar skor yang gagal dibaca dicoba lagi sendiri, begitu juga skor satu orang', (tester) async {
        const putus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
        final env = _terbuka();
        env.isiPertemuanSaya('A_pu_1', absen: [buatAbsen('uid-peserta-1'), buatAbsen('uid-baru')]);
        env.repo.gagal(semua, putus);
        env.repo.gagal(satu('uid-baru'), putus);
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        expect(find.text('(tanpa nama)'), findsNWidgets(2));

        env.repo.isiPeringkat(idProgramContoh, [buatSkor('uid-peserta-1', 'Budi S.')]);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('Budi S.'), findsOneWidget);
        expect(find.text('(tanpa nama)'), findsOneWidget);

        env.repo.isiSkorSaya(idProgramContoh, 'uid-baru', buatSkor('uid-baru', 'Rina P.'));
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('Rina P.'), findsOneWidget);
        expect(find.text('(tanpa nama)'), findsNothing);
      });
    });

    group('yang bukan peserta lagi (A-215)', () {
      const bukanPeserta = GalatBimbel(kode: 'failed-precondition', pesan: 'Orang ini bukan peserta yang diterima di program ini.');
      const penjelasan = 'Pendaftarannya tidak lagi diterima, jadi bonusnya tidak bisa diubah.';
      final semua = KunciRepo.peringkat(idProgramContoh);
      final kolomBonus = find.widgetWithText(TextField, 'Bonus');

      /// Tiga yang hadir. [berskor] false: yang ketiga tidak punya skor; [terbaca] false: itu belum diketahui.
      LingkunganUji tiga({bool berskor = true, bool terbaca = true}) {
        final env = _terbuka();
        env.isiPertemuanSaya(
          'A_pu_1',
          absen: [for (var i = 1; i <= 3; i++) buatAbsen('uid-peserta-$i', waktu: mulaiUji.add(Duration(minutes: 20 - i)))],
          skor: [buatSkor('uid-peserta-1', 'Budi S.'), buatSkor('uid-peserta-2', 'Siti A.'), if (berskor) buatSkor('uid-peserta-3', 'Tono W.')],
        );
        if (!berskor && terbaca) env.repo.isiSkorSaya(idProgramContoh, 'uid-peserta-3', null);
        return env;
      }

      Finder kartu(String nama) => find.ancestor(of: find.text(nama), matching: find.byType(Card)).first;

      testWidgets('barisnya bertanda tanpa kolom Bonus, dan bonus yang lain tersimpan', (tester) async {
        final env = tiga(berskor: false);
        env.fungsi.atur(Kontrak.callableKelolaPresensi, {'diperbarui': 2}, aksi: Kontrak.aksiKelolaPresensiBonus);
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        for (final teks in ['Bukan peserta lagi', penjelasan, 'Hapus hadir']) {
          expect(find.descendant(of: kartu('(tanpa nama)'), matching: find.text(teks)), findsOneWidget);
        }
        expect(find.text('Bukan peserta lagi'), findsOneWidget);
        expect(find.descendant(of: kartu('(tanpa nama)'), matching: find.byType(TextField)), findsNothing);
        expect(kolomBonus, findsNWidgets(2));
        await isiTeks(tester, kolomBonus.first, '4');
        await isiTeks(tester, kolomBonus.last, '3');
        await ketuk(tester, find.text('Simpan bonus (2)'));
        expect(env.presensi(Kontrak.aksiKelolaPresensiBonus).single.data['daftar'], [
          {'uid': 'uid-peserta-1', 'bonus': 4},
          {'uid': 'uid-peserta-2', 'bonus': 3},
        ]);
        expect(find.text('Bonus disimpan untuk 2 peserta.'), findsOneWidget);
      });

      testWidgets('dikeluarkan sesudah daftarnya dibaca: Simpan yang gagal menandai barisnya, dan Simpan berikutnya berhasil', (tester) async {
        final env = tiga();
        env.fungsi.aturGalat(Kontrak.callableKelolaPresensi, bukanPeserta, aksi: Kontrak.aksiKelolaPresensiBonus);
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        expect(find.text('Bukan peserta lagi'), findsNothing);
        for (var i = 0; i < 3; i++) {
          await isiTeks(tester, kolomBonus.at(i), '4');
        }
        env.repo
          ..isiPeringkat(idProgramContoh, [buatSkor('uid-peserta-1', 'Budi S.'), buatSkor('uid-peserta-2', 'Siti A.')])
          ..isiSkorSaya(idProgramContoh, 'uid-peserta-3', null);
        await ketuk(tester, find.text('Simpan bonus (3)'));
        expect(find.text(bukanPeserta.pesan), findsOneWidget);
        expect(find.text('Bukan peserta lagi'), findsOneWidget);

        env.fungsi.atur(Kontrak.callableKelolaPresensi, {'diperbarui': 2}, aksi: Kontrak.aksiKelolaPresensiBonus);
        await ketuk(tester, find.text('Simpan bonus (2)'));
        expect(env.presensi(Kontrak.aksiKelolaPresensiBonus).last.data['daftar'], [
          {'uid': 'uid-peserta-1', 'bonus': 4},
          {'uid': 'uid-peserta-2', 'bonus': 4},
        ]);
      });

      testWidgets('selama skornya masih dimuat, barisnya tidak ditandai', (tester) async {
        final env = tiga(berskor: false, terbaca: false);
        final tahan = env.repo.tahanAmbil[semua] = Completer<void>();
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        void belumDitandai(String reason) {
          expect(find.text('Bukan peserta lagi'), findsNothing, reason: reason);
          expect(kolomBonus, findsNWidgets(3), reason: reason);
        }

        belumDitandai('daftar skor masih dimuat');
        tahan.complete();
        await tester.pumpAndSettle();
        belumDitandai('skor orang itu masih dimuat');
        env.repo.isiSkorSaya(idProgramContoh, 'uid-peserta-3', null);
        await tester.pumpAndSettle();
        expect(find.text('Bukan peserta lagi'), findsOneWidget);
        expect(kolomBonus, findsNWidgets(2));
      });

      testWidgets('diterima lagi selagi layarnya terbuka: tandanya hilang dan kolom Bonusnya kembali (A-217)', (tester) async {
        final env = tiga(berskor: false);
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        expect(find.text('Bukan peserta lagi'), findsOneWidget);
        env.repo.isiSkorSaya(idProgramContoh, 'uid-peserta-3', buatSkor('uid-peserta-3', 'Tono W.'));
        await tester.pumpAndSettle();
        expect(find.text('Bukan peserta lagi'), findsNothing);
        expect(find.descendant(of: kartu('Tono W.'), matching: kolomBonus), findsOneWidget);
      });

      group('namanya dari pendaftarannya, hanya untuk admin', () {
        /// Dua yang bukan peserta lagi, di samping satu peserta.
        LingkunganUji dua() {
          final env = _terbuka();
          env.isiDasar(tanpaKeanggotaan: true, uid: uidAdminContoh, pertemuan: [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 1)]);
          env.isiPertemuanSaya(
            'A_pu_1',
            absen: [for (var i = 1; i <= 3; i++) buatAbsen('uid-peserta-$i', waktu: mulaiUji.add(Duration(minutes: 20 - i)))],
            skor: [buatSkor('uid-peserta-1', 'Budi S.')],
          );
          for (final (uid, nama, status) in const [('uid-peserta-2', 'Siti Aminah', 'menunggu'), ('uid-peserta-3', 'Tono Wijaya', 'ditolak')]) {
            env.repo
              ..isiSkorSaya(idProgramContoh, uid, null)
              ..isiPendaftarSaya(idProgramContoh, uid, buatPeserta(uid, nama: nama, status: status, programId: idProgramContoh));
          }
          return env;
        }

        testWidgets('admin melihat, mencari, dan menghapus menurut namanya', (tester) async {
          final env = dua();
          env.fungsi.atur(Kontrak.callableKelolaPresensi, {'dihapus': true}, aksi: Kontrak.aksiKelolaPresensiHapusHadir);
          await env.pasang(tester, uid: uidAdminContoh, admin: true, lebar: 1280, tinggi: 800);
          expect(find.text('(tanpa nama)'), findsNothing);
          for (final nama in ['Siti Aminah', 'Tono Wijaya']) {
            expect(find.descendant(of: kartu(nama), matching: find.text('Bukan peserta lagi')), findsOneWidget);
          }
          expect(env.repo.pendaftarDipantau, ['uid-peserta-2', 'uid-peserta-3'], reason: 'peserta yang punya skor tidak dibaca');
          await isiTeks(tester, find.widgetWithText(TextField, 'Cari nama peserta'), 'tono');
          expect(find.text('Siti Aminah'), findsNothing);
          await ketuk(tester, find.text('Hapus hadir'));
          expect(find.textContaining('Tono Wijaya akan dicatat tidak hadir'), findsOneWidget);
          await ketuk(tester, find.widgetWithText(FilledButton, 'Hapus'));
          expect(env.presensi(Kontrak.aksiKelolaPresensiHapusHadir).single.data['uid'], 'uid-peserta-3');
          expect(find.text('Catatan hadir Tono Wijaya dihapus.'), findsOneWidget);
        });

        testWidgets('fasilitator tidak melihat namanya, dan pendaftarannya tidak dibaca', (tester) async {
          final env = dua();
          env.isiDasar(pertemuan: [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 1)]);
          await env.pasang(tester, lebar: 1280, tinggi: 800);
          expect(find.text('(tanpa nama)'), findsNWidgets(2));
          expect(find.textContaining('Siti'), findsNothing);
          expect(find.textContaining('Tono'), findsNothing);
          expect(env.repo.pendaftarDipantau, isEmpty);
        });
      });

      testWidgets('kelasnya dikosongkan sesudah hadir: tanpa kolom Bonus sampai diberi kelas lagi, dan bonus yang lain tersimpan (A-217)', (tester) async {
        const belumBerkelas = GalatBimbel(kode: 'failed-precondition', pesan: 'Peserta ini belum dibagi ke kelas.');
        const keterangan = 'Belum dibagi ke kelas, jadi bonusnya belum bisa diubah.';
        final env = tiga();
        env.fungsi.aturGalat(Kontrak.callableKelolaPresensi, belumBerkelas, aksi: Kontrak.aksiKelolaPresensiBonus);
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        for (var i = 0; i < 3; i++) {
          await isiTeks(tester, kolomBonus.at(i), '4');
        }
        final tanpaKelas = buatSkor('uid-peserta-3', 'Tono W.', kelas: null);
        env.repo
          ..isiPeringkat(idProgramContoh, [buatSkor('uid-peserta-1', 'Budi S.'), buatSkor('uid-peserta-2', 'Siti A.'), tanpaKelas])
          ..isiSkorSaya(idProgramContoh, 'uid-peserta-3', tanpaKelas);
        await ketuk(tester, find.text('Simpan bonus (3)'));
        expect(find.text(belumBerkelas.pesan), findsOneWidget);
        expect(find.descendant(of: kartu('Tono W.'), matching: find.text(keterangan)), findsOneWidget);
        expect(find.descendant(of: kartu('Tono W.'), matching: kolomBonus), findsNothing);
        expect(find.text('Bukan peserta lagi'), findsNothing);

        env.fungsi.atur(Kontrak.callableKelolaPresensi, {'diperbarui': 2}, aksi: Kontrak.aksiKelolaPresensiBonus);
        await ketuk(tester, find.text('Simpan bonus (2)'));
        expect(env.presensi(Kontrak.aksiKelolaPresensiBonus).last.data['daftar'], [
          {'uid': 'uid-peserta-1', 'bonus': 4},
          {'uid': 'uid-peserta-2', 'bonus': 4},
        ]);

        env.repo.isiSkorSaya(idProgramContoh, 'uid-peserta-3', buatSkor('uid-peserta-3', 'Tono W.', kelas: 'B'));
        await tester.pumpAndSettle();
        expect(find.text(keterangan), findsNothing);
        expect(find.descendant(of: kartu('Tono W.'), matching: kolomBonus), findsOneWidget);
      });

      testWidgets('absen percobaan admin di program uji: tanpa kolom Bonus, hadirnya bisa dihapus (A-217)', (tester) async {
        final env = _terbuka();
        env.isiPertemuanSaya(
          'A_pu_1',
          absen: [buatAbsen('uid-peserta-1'), buatAbsen(uidAdminContoh, uji: true)],
          skor: [buatSkor('uid-peserta-1', 'Budi S.'), buatSkor(uidAdminContoh, 'Adik P.')],
        );
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        for (final teks in ['Absen percobaan admin tidak bisa diberi bonus.', 'Hapus hadir']) {
          expect(find.descendant(of: kartu('Adik P.'), matching: find.text(teks)), findsOneWidget);
        }
        expect(find.descendant(of: kartu('Adik P.'), matching: kolomBonus), findsNothing);
        expect(find.descendant(of: kartu('Budi S.'), matching: kolomBonus), findsOneWidget);
        expect(find.text('Bukan peserta lagi'), findsNothing);
      });

      testWidgets('sebagian bonus sudah tersimpan: pesannya menyebut jumlahnya', (tester) async {
        final env = _terbuka();
        final uid = [for (var i = 0; i <= Kontrak.batasBonusPotonganTransaksi; i++) 'uid-peserta-${100 + i}'];
        env.isiPertemuanSaya(
          'A_pu_1',
          absen: [for (final u in uid) buatAbsen(u, waktu: mulaiUji.add(const Duration(minutes: 5)))],
          skor: [for (final u in uid) buatSkor(u, 'Peserta $u')],
        );
        env.fungsi.aturDengan(
          Kontrak.callableKelolaPresensi,
          (data) => (data['daftar']! as List<Object?>).length == Kontrak.batasBonusPotonganTransaksi ? {'diperbarui': Kontrak.batasBonusPotonganTransaksi} : throw bukanPeserta,
          aksi: Kontrak.aksiKelolaPresensiBonus,
        );
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        for (var i = 0; i < uid.length; i++) {
          await isiTeks(tester, kolomBonus.at(i), '1');
        }
        await ketuk(tester, find.text('Simpan bonus (${uid.length})'));
        expect(find.text('Bonus ${Kontrak.batasBonusPotonganTransaksi} peserta tersimpan. Sisanya belum: ${bukanPeserta.pesan}'), findsOneWidget);
        expect(find.text('Simpan bonus (1)'), findsOneWidget);
      });
    });

    group('nama tampil dan kelas yang sama (A-215)', () {
      const panjang = {
        'hasil': [
          {'uid': 'uid-peserta-1', 'nama': 'Alya Rah.', 'kelas': 'A'},
          {'uid': 'uid-peserta-2', 'nama': 'Alya Ram.', 'kelas': 'A'},
        ],
      };

      LingkunganUji kembar({String kelasKedua = 'A', List<String> hadir = const ['uid-peserta-1', 'uid-peserta-2'], List<String> pengirim = const [], ProgramBimbel? program}) {
        final env = _terbuka();
        if (program != null) env.repo.isiProgram(idProgramContoh, program);
        env.isiPertemuanSaya(
          'A_pu_1',
          absen: [for (final uid in hadir) buatAbsen(uid, waktu: mulaiUji.add(const Duration(minutes: 5)))],
          abstrak: [for (final uid in pengirim) buatAbstrak(uid)],
          skor: [buatSkor('uid-peserta-1', 'Alya R.'), buatSkor('uid-peserta-2', 'Alya R.', kelas: kelasKedua), buatSkor('uid-peserta-3', 'Budi S.')],
        );
        return env;
      }

      List<Object?> kueri(LingkunganUji env) => [for (final p in env.presensi(Kontrak.aksiKelolaPresensiCariPeserta)) p.data['kueri']];

      testWidgets('daftar hadir dan daftar abstrak menulis nama yang lebih panjang, dengan satu panggilan', (tester) async {
        final env = kembar(hadir: ['uid-peserta-1', 'uid-peserta-2', 'uid-peserta-3'], pengirim: ['uid-peserta-1', 'uid-peserta-2']);
        env.fungsi.atur(Kontrak.callableKelolaPresensi, panjang, aksi: Kontrak.aksiKelolaPresensiCariPeserta);
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        for (final nama in ['Alya Rah.', 'Alya Ram.']) {
          expect(find.text(nama), findsNWidgets(2), reason: 'satu di daftar hadir, satu di daftar abstrak');
        }
        expect(find.text('Alya R.'), findsNothing);
        expect(find.text('Budi S.'), findsOneWidget);
        expect(kueri(env), ['Alya R.']);
        await isiTeks(tester, find.widgetWithText(TextField, 'Cari nama peserta'), 'alya ram');
        expect(find.byType(TextButton), findsOneWidget, reason: 'nama yang lebih panjang juga bisa dicari');
      });

      testWidgets('kembarannya tidak ada di daftar ini: namanya tetap dibedakan', (tester) async {
        final env = kembar(hadir: ['uid-peserta-2']);
        env.fungsi.atur(Kontrak.callableKelolaPresensi, panjang, aksi: Kontrak.aksiKelolaPresensiCariPeserta);
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        expect(find.text('Alya Ram.'), findsOneWidget);
      });

      testWidgets('panggilannya gagal: nama biasa tanpa pesan galat, lalu dicoba lagi sendiri', (tester) async {
        final env = kembar();
        env.fungsi.aturGalat(Kontrak.callableKelolaPresensi, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaPresensiCariPeserta);
        await env.pasang(tester, lebar: 1280, tinggi: 800);
        expect(find.text('Alya R.'), findsNWidgets(2));
        expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
        expect(kueri(env), ['Alya R.']);

        env.fungsi.atur(Kontrak.callableKelolaPresensi, panjang, aksi: Kontrak.aksiKelolaPresensiCariPeserta);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text('Alya Rah.'), findsOneWidget);
        expect(kueri(env), ['Alya R.', 'Alya R.']);
      });

      testWidgets('tanpa kembaran di kelas yang sama, atau program sudah selesai: tidak ada panggilan', (tester) async {
        final beda = kembar(kelasKedua: 'B');
        await beda.pasang(tester, lebar: 1280, tinggi: 800);
        expect(find.text('Alya R.'), findsNWidgets(2));
        expect(kueri(beda), isEmpty);

        final selesai = kembar(program: ProgramBimbel.dariMap(idProgramContoh, {...kasusSah('program').first.data, 'status': 'selesai'}));
        await selesai.pasang(tester, lebar: 1280, tinggi: 800);
        expect(find.text('Alya R.'), findsNWidgets(2));
        expect(kueri(selesai), isEmpty);
      });
    });

    testWidgets('galat memuat daftar hadir ditampilkan dengan coba lagi', (tester) async {
      final env = _terbuka();
      env.repo.gagal(KunciRepo.absenPertemuan(idProgramContoh, 'A_pu_1'), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await env.pasang(tester);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('memuat daftar hadir', (tester) async {
      final env = LingkunganUji();
      env.isiDasar(pertemuan: [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 1)]);
      env.programKode(absenSampai: selesaiUji);
      env.repo.isiPeringkat(idProgramContoh, [buatSkor('uid-peserta-1', 'Budi S.')]);
      await env.pasang(tester, lebar: 1280, tinggi: 800, tunggu: false);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Memuat daftar hadir...'), findsOneWidget);
      env.isiPertemuanSaya('A_pu_1', absen: [buatAbsen('uid-peserta-1', waktu: mulaiUji.add(const Duration(minutes: 5)))]);
      await tester.pumpAndSettle();
      expect(find.text('Memuat daftar hadir...'), findsNothing);
      expect(find.text('Budi S.'), findsOneWidget);
    });

    testWidgets('bonus: ubah satu baris lalu simpan sebagai nilai mutlak', (tester) async {
      final env = dua();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'diperbarui': 1}, aksi: Kontrak.aksiKelolaPresensiBonus);
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      // Belum ada bonus yang diubah: bilah simpan tidak menutupi layar.
      expect(find.text('Simpan bonus'), findsNothing);
      expect(find.byType(BilahAksi), findsNothing);

      await isiTeks(tester, find.widgetWithText(TextField, 'Bonus').first, '3');
      expect(find.text('Simpan bonus (1)'), findsOneWidget);
      expect(find.ancestor(of: find.text('Simpan bonus (1)'), matching: find.byType(BilahAksi)), findsOneWidget);
      expect(find.text('Bonus 1 peserta belum disimpan.'), findsOneWidget);
      await ketuk(tester, find.text('Simpan bonus (1)'));

      final panggilan = env.presensi(Kontrak.aksiKelolaPresensiBonus);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data['pertemuanId'], 'A_pu_1');
      expect(panggilan.single.data['daftar'], [
        {'uid': 'uid-peserta-2', 'bonus': 3},
      ]);
      expect(find.text('Bonus disimpan untuk 1 peserta.'), findsOneWidget);
    });

    testWidgets('bonus di atas batas ditolak dengan pesan yang menyebut namanya dan tanpa panggilan', (tester) async {
      final env = dua();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await isiTeks(tester, find.widgetWithText(TextField, 'Bonus').first, '9');
      await ketuk(tester, find.text('Simpan bonus (1)'));
      expect(find.text('Bonus Siti A. harus bilangan bulat 0 sampai 5. Belum ada bonus yang disimpan.'), findsOneWidget);
      expect(env.presensi(Kontrak.aksiKelolaPresensiBonus), isEmpty);
    });

    testWidgets('batas bonus diturunkan: bonus lama di atas batas baru bertanda salah setelah diubah (A-216)', (tester) async {
      final env = dua();
      final data = kasusSah('program').first.data;
      env.repo
        ..isiProgram(idProgramContoh, ProgramBimbel.dariMap(idProgramContoh, {...data, 'poin': {...data['poin'] as Map, 'bonusMaks': 3}}))
        ..isiAbsenPertemuan(idProgramContoh, 'A_pu_1', [buatAbsen('uid-peserta-2', bonus: 5)]);
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      final kolom = find.widgetWithText(TextField, 'Bonus');
      final salah = find.bySemanticsLabel('Bonus tidak valid');
      final semantik = tester.ensureSemantics();
      expect(tester.widget<TextField>(kolom).controller!.text, '5');
      expect(salah, findsNothing);
      await isiTeks(tester, kolom, '4');
      expect(salah, findsOneWidget);
      await isiTeks(tester, kolom, '5');
      expect(salah, findsNothing);
      expect(find.textContaining('Simpan bonus'), findsNothing, reason: 'tidak ada yang berubah');
      semantik.dispose();
    });

    testWidgets('bonus kosong dianggap salah', (tester) async {
      final env = dua();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await isiTeks(tester, find.widgetWithText(TextField, 'Bonus').first, '');
      await ketuk(tester, find.text('Simpan bonus (1)'));
      expect(find.text('Bonus Siti A. harus bilangan bulat 0 sampai 5. Belum ada bonus yang disimpan.'), findsOneWidget);
      expect(env.presensi(Kontrak.aksiKelolaPresensiBonus), isEmpty);
    });

    testWidgets('galat server saat menyimpan bonus ditampilkan', (tester) async {
      final env = dua();
      env.fungsi.aturGalat(
        Kontrak.callableKelolaPresensi,
        const GalatBimbel(kode: 'failed-precondition', pesan: 'Kehadiran baru bisa diubah setelah kelas dimulai.'),
        aksi: Kontrak.aksiKelolaPresensiBonus,
      );
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await isiTeks(tester, find.widgetWithText(TextField, 'Bonus').first, '1');
      await ketuk(tester, find.text('Simpan bonus (1)'));
      expect(find.text('Kehadiran baru bisa diubah setelah kelas dimulai.'), findsOneWidget);
    });

    testWidgets('tambah hadir manual: cari lalu catat', (tester) async {
      final env = dua();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {
        'hasil': [
          {'uid': 'uid-peserta-3', 'nama': 'Sinta P.', 'kelas': 'A'},
          {'uid': 'uid-peserta-2', 'nama': 'Siti A.', 'kelas': 'A'},
        ],
      }, aksi: Kontrak.aksiKelolaPresensiCariPeserta);
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'status': 'berhasil', 'poin': 10}, aksi: Kontrak.aksiKelolaPresensiManual);
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await ketuk(tester, find.text('Tambah hadir manual'));
      expect(find.text('Tambah hadir manual'), findsNWidgets(2)); // tombol dan judul dialog

      // Kurang dari 2 huruf: tidak memanggil server.
      await tester.enterText(find.widgetWithText(TextField, 'Nama peserta'), 'S');
      await tester.tap(find.widgetWithText(FilledButton, 'Cari'));
      await tester.pumpAndSettle();
      expect(find.textContaining('paling sedikit 2 huruf'), findsOneWidget);
      expect(env.presensi(Kontrak.aksiKelolaPresensiCariPeserta), isEmpty);

      await tester.enterText(find.widgetWithText(TextField, 'Nama peserta'), 'Si');
      await tester.tap(find.widgetWithText(FilledButton, 'Cari'));
      await tester.pumpAndSettle();
      expect(env.presensi(Kontrak.aksiKelolaPresensiCariPeserta).single.data['kueri'], 'Si');
      expect(find.text('Sinta P.'), findsOneWidget);
      expect(find.text('Sudah hadir'), findsOneWidget); // Siti A. sudah ada di daftar

      await tester.tap(find.text('Catat hadir Sinta P.'));
      await tester.pumpAndSettle();
      final manual = env.presensi(Kontrak.aksiKelolaPresensiManual);
      expect(manual, hasLength(1));
      expect(manual.single.data['uid'], 'uid-peserta-3');
      expect(find.text('Hadir dicatat untuk Sinta P. (+10 poin).'), findsOneWidget);
    });

    // Server mencocokkan awalan nama tampil ("Siti A."), jadi nama lengkap tidak pernah ketemu dengan sendirinya.
    group('nama lengkap di Tambah hadir manual (A-214)', () {
      const kosong = 'Tidak ada peserta dengan nama itu. Periksa ejaan nama depannya. Peserta yang belum diterima atau belum berkelas tidak muncul di sini.';
      const tampilSitiA = {'uid': 'uid-peserta-3', 'nama': 'Siti A.', 'kelas': 'B'};

      /// Dialog terbuka; `cariPeserta` menjawab [hasil] menurut kuerinya, dan kosong untuk kueri lain.
      Future<LingkunganUji> dialog(WidgetTester tester, {Map<String, List<Map<String, Object?>>> hasil = const {}, ProgramBimbel? program}) async {
        final env = _terbuka();
        if (program != null) env.repo.isiProgram(idProgramContoh, program);
        env.fungsi.aturDengan(Kontrak.callableKelolaPresensi, (d) => {'hasil': hasil[d['kueri']] ?? const []}, aksi: Kontrak.aksiKelolaPresensiCariPeserta);
        await env.pasang(tester);
        await ketuk(tester, find.text('Tambah hadir manual'));
        return env;
      }

      Future<void> cari(WidgetTester tester, String nama) async {
        await tester.enterText(find.widgetWithText(TextField, 'Nama peserta'), nama);
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
      }

      List<Object?> kueri(LingkunganUji env) => [for (final p in env.presensi(Kontrak.aksiKelolaPresensiCariPeserta)) p.data['kueri']];

      testWidgets('dicari sekali lagi dengan nama singkatnya, dan orangnya bisa dicatat hadir', (tester) async {
        final env = await dialog(tester, hasil: {
          'Siti A': [tampilSitiA],
          'Budi': [
            {'uid': 'uid-peserta-4', 'nama': 'Budi S.', 'kelas': 'A'},
          ],
        });
        env.fungsi.atur(Kontrak.callableKelolaPresensi, {'status': 'berhasil', 'poin': 10}, aksi: Kontrak.aksiKelolaPresensiManual);
        expect(find.text('Ketik nama depan. Bila banyak yang sama, tambahkan huruf pertama nama kedua, misalnya Siti A.'), findsOneWidget);

        await cari(tester, 'Siti Aminah');
        expect(kueri(env), ['Siti Aminah', 'Siti A']);
        const keterangan =
            'Portal memakai nama singkat, jadi yang tampil cocok dengan "Siti A" dan bisa orang lain. Cocokkan kelasnya sebelum mencatat hadir. '
            'Peserta yang belum diterima atau belum berkelas tidak muncul di sini.';
        expect(find.text(keterangan), findsOneWidget);
        expect(tester.getTopLeft(find.text(keterangan)).dy, lessThan(tester.getTopLeft(find.text('Siti A.')).dy));
        await ketuk(tester, find.text('Catat hadir Siti A.'));
        expect(env.presensi(Kontrak.aksiKelolaPresensiManual).single.data['uid'], 'uid-peserta-3');
        expect(find.text('Hadir dicatat untuk Siti A. (+10 poin).'), findsOneWidget);

        // Nama yang langsung ketemu: satu panggilan, keterangannya hilang.
        await cari(tester, 'Budi');
        expect(kueri(env), ['Siti Aminah', 'Siti A', 'Budi']);
        expect(find.textContaining('nama singkat'), findsNothing);
        expect(find.text('Budi S.'), findsOneWidget);
      });

      testWidgets('hasil yang terpotong di 20 nama diberi tahu, beserta cara mempersempitnya (A-215)', (tester) async {
        const terpotong = 'Menampilkan 20 nama pertama. Tambahkan huruf pertama nama kedua, misalnya Siti A.';
        List<Map<String, Object?>> siti(int n) => [for (var i = 0; i < n; i++) {'uid': 'uid-siti-$i', 'nama': 'Siti ${String.fromCharCode(65 + i)}.', 'kelas': 'A'}];
        await dialog(tester, hasil: {'Siti': siti(20), 'Siti A': siti(1)});
        await cari(tester, 'Siti');
        expect(tester.getTopLeft(find.text(terpotong)).dy, greaterThan(tester.getTopLeft(find.text('Siti T.')).dy));
        await cari(tester, 'Siti A');
        expect(find.text(terpotong), findsNothing);
      });

      testWidgets('program yang menampilkan nama lengkap: tidak menyebut nama singkat', (tester) async {
        final env = await dialog(
          tester,
          program: ProgramBimbel.dariMap(idProgramContoh, {...kasusSah('program').first.data, 'tampilNama': 'lengkap'}),
          hasil: {
            'Siti A': [
              {...tampilSitiA, 'nama': 'Siti Aminah'},
            ],
          },
        );
        await cari(tester, 'Siti Aminoh');
        expect(kueri(env), ['Siti Aminoh', 'Siti A']);
        expect(find.text('Menampilkan hasil untuk "Siti A".'), findsOneWidget);
        expect(find.textContaining('nama singkat'), findsNothing);
      });

      testWidgets('tetap kosong: satu panggilan untuk nama depan atau nama singkat, dua untuk nama lengkap', (tester) async {
        final env = await dialog(tester);
        for (final (nama, dipanggil) in [
          ('Siti', ['Siti']),
          ('Siti A', ['Siti A']),
          ('Siti Aminah', ['Siti Aminah', 'Siti A']),
        ]) {
          final sebelum = kueri(env).length;
          await cari(tester, nama);
          expect(kueri(env).sublist(sebelum), dipanggil);
          expect(find.text(kosong), findsOneWidget, reason: nama);
          expect(find.textContaining('nama singkat'), findsNothing, reason: nama);
        }
      });

      testWidgets('pencarian kedua gagal: galatnya tampil seperti biasa', (tester) async {
        final env = await dialog(tester);
        env.fungsi.aturDengan(
          Kontrak.callableKelolaPresensi,
          (d) => d['kueri'] == 'Siti A' ? throw const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau) : {'hasil': const []},
          aksi: Kontrak.aksiKelolaPresensiCariPeserta,
        );
        await cari(tester, 'Siti Aminah');
        expect(kueri(env), ['Siti Aminah', 'Siti A']);
        expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
        expect(find.text(kosong), findsNothing);
        expect(find.textContaining('nama singkat'), findsNothing);
      });
    });

    testWidgets('hadir manual sebelum kelas mulai menampilkan pesan server', (tester) async {
      final env = dua();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {
        'hasil': [
          {'uid': 'uid-peserta-3', 'nama': 'Sinta P.', 'kelas': 'A'},
        ],
      }, aksi: Kontrak.aksiKelolaPresensiCariPeserta);
      env.fungsi.aturGalat(
        Kontrak.callableKelolaPresensi,
        const GalatBimbel(kode: 'failed-precondition', pesan: 'Kehadiran baru bisa diubah setelah kelas dimulai.'),
        aksi: Kontrak.aksiKelolaPresensiManual,
      );
      await env.pasang(tester);
      await ketuk(tester, find.text('Tambah hadir manual'));
      await tester.enterText(find.widgetWithText(TextField, 'Nama peserta'), 'Sin');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catat hadir Sinta P.'));
      await tester.pumpAndSettle();
      expect(find.text('Kehadiran baru bisa diubah setelah kelas dimulai.'), findsOneWidget);
    });

    testWidgets('hapus hadir meminta konfirmasi lalu menghapus', (tester) async {
      final env = dua();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'dihapus': true}, aksi: Kontrak.aksiKelolaPresensiHapusHadir);
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await ketuk(tester, find.text('Hapus hadir').first);
      expect(find.text('Hapus catatan hadir?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(env.presensi(Kontrak.aksiKelolaPresensiHapusHadir), isEmpty);

      await ketuk(tester, find.text('Hapus hadir').first);
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await tester.pumpAndSettle();
      final h = env.presensi(Kontrak.aksiKelolaPresensiHapusHadir);
      expect(h, hasLength(1));
      expect(h.single.data['uid'], 'uid-peserta-2');
      expect(find.text('Catatan hadir Siti A. dihapus.'), findsOneWidget);
    });
  });

  group('abstrak menunggu', () {
    LingkunganUji denganAbstrak() {
      final env = _terbuka();
      env.isiPertemuanSaya(
        'A_pu_1',
        abstrak: [
          buatAbstrak('uid-peserta-1', tautan: 'https://drive.google.com/file/d/1/view'),
          buatAbstrak('uid-peserta-2', status: StatusAbstrak.diterima),
        ],
        skor: [buatSkor('uid-peserta-1', 'Budi S.'), buatSkor('uid-peserta-2', 'Siti A.')],
      );
      return env;
    }

    testWidgets('hanya yang menunggu tampil, dengan teks dan host tautan', (tester) async {
      final env = denganAbstrak();
      await env.pasang(tester);
      expect(find.text('1 abstrak menunggu, 1 sudah ditinjau.'), findsOneWidget);
      expect(find.text('Budi S.'), findsOneWidget);
      expect(find.textContaining('Ringkasan materi hari ini'), findsOneWidget);
      expect(find.textContaining('drive.google.com'), findsWidgets);
      expect(find.text('Siti A.'), findsNothing);
    });

    testWidgets('kolom catatan dibacakan terpisah dari isi abstraknya', (tester) async {
      final semantik = tester.ensureSemantics();
      final env = denganAbstrak();
      await env.pasang(tester);
      final kolom = find.widgetWithText(TextField, 'Catatan untuk Budi S. (boleh kosong)');
      await tester.ensureVisible(kolom);
      await tester.pumpAndSettle();
      expect(namaKolomTerbaca(tester, kolom), startsWith('Catatan untuk Budi S. (boleh kosong)'));
      semantik.dispose();
    });

    testWidgets('pembaca layar: tombol keputusan menyebut pesertanya (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      final env = _terbuka();
      const drive = 'https://drive.google.com/file/d/1/view';
      env.isiPertemuanSaya(
        'A_pu_1',
        abstrak: [
          buatAbstrak('uid-peserta-1', tautan: drive),
          buatAbstrak('uid-peserta-2', tautan: drive),
          buatAbstrak('uid-peserta-3', status: StatusAbstrak.diterima, poin: 5),
        ],
        skor: [buatSkor('uid-peserta-1', 'Budi S.'), buatSkor('uid-peserta-2', 'Siti A.'), buatSkor('uid-peserta-3', 'Rina P.')],
      );
      await env.pasang(tester, lebar: 1280, tinggi: 2400);
      periksaNamaTombol([
        for (final nama in ['Budi S.', 'Siti A.']) ...['Buka tautan (drive.google.com) $nama', 'Terima (+5 poin) $nama', 'Tolak $nama'],
      ]);
      await ketuk(tester, find.text('Sudah ditinjau (1)'));
      periksaNamaTombol(['Ubah keputusan Rina P.']);
      semantik.dispose();
    });

    testWidgets('terima memanggil tinjau dengan poin', (tester) async {
      final env = denganAbstrak();
      env.fungsi.atur(Kontrak.callableKelolaAbstrak, {'poin': 5}, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester);
      await ketuk(tester, find.text('Terima (+5 poin)'));
      final p = env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      expect(p, hasLength(1));
      expect(p.single.data['uid'], 'uid-peserta-1');
      expect(p.single.data['pertemuanId'], 'A_pu_1');
      expect(p.single.data['status'], 'diterima');
      expect(p.single.data.containsKey('catatan'), isFalse);
      expect(find.text('Abstrak Budi S. diterima (+5 poin).'), findsOneWidget);
    });

    testWidgets('tolak dengan catatan', (tester) async {
      final env = denganAbstrak();
      env.fungsi.atur(Kontrak.callableKelolaAbstrak, {'poin': 0}, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester);
      await isiTeks(tester, find.widgetWithText(TextField, 'Catatan untuk Budi S. (boleh kosong)'), 'Ringkas lagi dengan bahasamu sendiri.');
      await ketuk(tester, find.text('Tolak'));
      final p = env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      expect(p.single.data['status'], 'ditolak');
      expect(p.single.data['catatan'], 'Ringkas lagi dengan bahasamu sendiri.');
      expect(find.text('Abstrak Budi S. ditolak.'), findsOneWidget);
    });

    testWidgets('tolak tanpa catatan bertanya dulu', (tester) async {
      final env = denganAbstrak();
      env.fungsi.atur(Kontrak.callableKelolaAbstrak, {'poin': 0}, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester);
      await ketuk(tester, find.text('Tolak'));
      expect(find.text('Tolak tanpa catatan?'), findsOneWidget);
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak), isEmpty);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Tolak tanpa catatan'));
      final p = env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      expect(p.single.data['status'], 'ditolak');
    });

    testWidgets('galat tinjau ditampilkan dan tombol aktif kembali', (tester) async {
      final env = denganAbstrak();
      env.fungsi.aturGalat(Kontrak.callableKelolaAbstrak, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester);
      await ketuk(tester, find.text('Terima (+5 poin)'));
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      final tombol = tester.widget<FilledButton>(find.ancestor(of: find.text('Terima (+5 poin)'), matching: find.byType(FilledButton)));
      expect(tombol.onPressed, isNotNull);
    });

    testWidgets('abstrak dari yang belum ada di daftar skor: skornya sendiri yang dibaca, bukan seluruh daftar lagi (A-215)', (tester) async {
      final env = denganAbstrak();
      await env.pasang(tester);
      env.repo.isiSkorSaya(idProgramContoh, 'uid-peserta-3', buatSkor('uid-peserta-3', 'Rina P.'));
      env.repo.isiAbstrakPertemuan(idProgramContoh, 'A_pu_1', [buatAbstrak('uid-peserta-1'), buatAbstrak('uid-peserta-3')]);
      await tester.pumpAndSettle();
      expect(find.text('Rina P.'), findsOneWidget);
      expect(env.repo.diambil, [KunciRepo.peringkat(idProgramContoh)]);
      expect(env.repo.skorDipantau, ['uid-peserta-3']);
    });

    group('peserta yang sudah tercatat hadir (b1-15)', () {
      const keterangan = 'Peserta ini sudah tercatat hadir, jadi abstraknya tidak perlu ditinjau.';

      testWidgets('keluar dari antrean tanpa tombol, dan kembali begitu catatan hadirnya dihapus', (tester) async {
        final env = denganAbstrak();
        await env.pasang(tester);
        final kolom = find.widgetWithText(TextField, 'Catatan untuk Budi S. (boleh kosong)');
        await isiTeks(tester, kolom, 'Kurang rinci.');

        env.repo.isiAbsenPertemuan(idProgramContoh, 'A_pu_1', [buatAbsen('uid-peserta-1', manual: true)]);
        await tester.pumpAndSettle();
        expect(find.text('0 abstrak menunggu, 1 sudah ditinjau. 1 tidak perlu ditinjau.'), findsOneWidget);
        expect(find.text('Sudah tercatat hadir'), findsOneWidget);
        expect(find.text(keterangan), findsOneWidget);
        expect(find.textContaining('Ringkasan materi hari ini'), findsOneWidget, reason: 'tulisannya tetap bisa dibaca');
        expect(find.textContaining('Terima (+'), findsNothing);
        expect(find.text('Tolak'), findsNothing);
        expect(kolom, findsNothing);

        // Catatan yang kolomnya sudah tidak ada tidak menahan layar.
        final penanda = ProviderScope.containerOf(tester.element(find.byType(HalamanQrAbsen))).read(suntinganBelumDisimpanProvider);
        expect(penanda.ada, isFalse);

        env.repo.isiAbsenPertemuan(idProgramContoh, 'A_pu_1', const []);
        await tester.pumpAndSettle();
        expect(find.text('1 abstrak menunggu, 1 sudah ditinjau.'), findsOneWidget);
        expect(find.text('Terima (+5 poin)'), findsOneWidget);
        expect(find.text(keterangan), findsNothing);
      });

      testWidgets('yang ditolak tidak bisa diubah menjadi diterima; yang diterima masih bisa ditolak', (tester) async {
        final env = _terbuka();
        env.isiPertemuanSaya(
          'A_pu_1',
          absen: [buatAbsen('uid-peserta-2'), buatAbsen('uid-peserta-3')],
          abstrak: [buatAbstrak('uid-peserta-2', status: StatusAbstrak.diterima, poin: 5), buatAbstrak('uid-peserta-3', status: StatusAbstrak.ditolak)],
          skor: [buatSkor('uid-peserta-2', 'Siti A.'), buatSkor('uid-peserta-3', 'Rina P.')],
        );
        await env.pasang(tester);
        await ketuk(tester, find.text('Sudah ditinjau (2)'));
        Finder kartu(String status) => find.ancestor(of: find.text(status), matching: find.byType(Card)).first;
        expect(find.descendant(of: kartu('Diterima'), matching: find.text('Ubah keputusan')), findsOneWidget);
        expect(find.descendant(of: kartu('Ditolak'), matching: find.text('Ubah keputusan')), findsNothing);
        expect(find.descendant(of: kartu('Ditolak'), matching: find.byType(TextField)), findsNothing);
      });
    });

    group('sesudah batas kirim abstrak (r3-12)', () {
      const lewat = 'Batas kirim abstrak pertemuan ini sudah lewat, jadi abstrak yang ditolak tidak bisa diperbaiki peserta.';

      for (final (nama, waktu, sudahLewat) in [
        ('tepat di batasnya', selesaiUji.add(const Duration(days: 14)), false),
        ('semenit sesudahnya', selesaiUji.add(const Duration(days: 14, minutes: 1)), true),
      ]) {
        testWidgets('$nama: peninjau ${sudahLewat ? 'diberi tahu' : 'tidak diganggu'}', (tester) async {
          final env = LingkunganUji(sekarang: waktu);
          env.isiDasar(program: programContoh(), pertemuan: [buatPertemuan()]);
          env.isiPertemuanSaya('A_pu_1', abstrak: [buatAbstrak('uid-peserta-1')], skor: [buatSkor('uid-peserta-1', 'Budi S.')]);
          await env.pasang(tester);
          expect(find.text(lewat), sudahLewat ? findsOneWidget : findsNothing);
          await ketuk(tester, find.text('Tolak'));
          expect(find.text('Tolak tanpa catatan?'), findsOneWidget);
          expect(find.text('Budi S. tidak akan tahu alasannya, dan batas kirimnya sudah lewat.'), sudahLewat ? findsOneWidget : findsNothing);
          expect(find.textContaining('supaya abstraknya bisa dikirim ulang'), sudahLewat ? findsNothing : findsOneWidget);
        });
      }
    });

    testWidgets('tidak ada yang menunggu', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      expect(find.text('Tidak ada abstrak menunggu'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()} skala $skala';

        testWidgets('terbuka dengan daftar hadir dan abstrak, $nama', (tester) async {
          final env = _terbuka();
          env.isiPertemuanSaya(
            'A_pu_1',
            absen: [
              for (var i = 0; i < 5; i++) buatAbsen('uid-peserta-$i', lintas: i == 1, manual: i == 2, bonus: i),
            ],
            abstrak: [buatAbstrak('uid-peserta-9', tautan: 'https://drive.google.com/file/d/1/view')],
            skor: [
              for (var i = 0; i < 5; i++) buatSkor('uid-peserta-$i', 'Muhammad Rizky Pratama $i'),
              buatSkor('uid-peserta-9', 'Siti Aminah Nur Hidayah'),
            ],
          );
          await env.pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          expect(find.byType(KodeQr), findsOneWidget);
          expect(find.text('123 456'), findsOneWidget);
          await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('belum dibuka, $nama', (tester) async {
          final env = _tertutup();
          await env.pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          expect(find.text('Buka absen'), findsOneWidget);
        });

        testWidgets('mode layar bersama, $nama', (tester) async {
          final env = _terbuka();
          await env.pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          await ketuk(tester, find.text('Mode layar bersama'));
          expect(tester.takeException(), isNull);
          expect(find.text('123 456'), findsOneWidget);
        });

        testWidgets('akses ditolak, $nama', (tester) async {
          final env = LingkunganUji();
          env.isiDasar(keanggotaan: keanggotaanFasilitator(peran: PeranProgram.peserta));
          await env.pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          expect(find.textContaining('Hanya fasilitator kelas ini'), findsOneWidget);
        });
      }
    }
  });
}
