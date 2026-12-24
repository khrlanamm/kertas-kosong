import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRoute;
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_presensi.dart' show Abstrak, StatusAbstrak;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/rute.dart' show tabelRute;
import 'package:portal/widget/bimbel/kode_qr.dart';

import '../bantu/bantu_qr_tiruan.dart';
import '../bantu/fake_repo_bimbel.dart' show KunciRepo;
import '../bantu/fixture_bimbel.dart';
import 'bantu_fasilitator.dart';

// Perbaikan layar QR fasilitator: "Coba lagi" pada galat akses, hasil buka/tutup lokal yang tidak basi, kalibrasi jam dari
// jawaban kodeAbsen, jalan pulang ke beranda, daftar hadir yang tidak bergeser saat bonus diisi, dan tinjau ulang abstrak.

const GalatBimbel _galatJaringan = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);

/// Pertemuan A_pu_1 dengan absen terbuka sampai 03.00 UTC; [jamAsli] memakai jam server asli dengan jam perangkat meleset.
LingkunganQrKhusus _terbuka({int bukaKe = 1, bool jamAsli = false, Duration selisih = Duration.zero}) {
  final env = LingkunganQrKhusus(jamAsli: jamAsli, selisihPerangkat: selisih);
  env.isiDasar(pertemuan: [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: bukaKe)]);
  env.isiPertemuanSaya('A_pu_1');
  env.programKode(absenSampai: selesaiUji, bukaKe: bukaKe);
  return env;
}

void main() {
  setUpAll(siapkanLokal);

  group('Coba lagi pada galat akses membuka ulang sumber aslinya', () {
    testWidgets('galat slot: tetap galat sampai Coba lagi, lalu pulih', (tester) async {
      final env = _terbuka();
      env.repo.gagal(KunciRepo.slot(idProgramContoh), _galatJaringan);
      await env.pasang(tester);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.byType(KodeQr), findsNothing);

      // Sumber pulih, tetapi stream yang sudah berakhir dengan galat tidak menyala lagi (seperti Firestore).
      env.repo.isiSlot(idProgramContoh, [buatSlot(), buatSlot(kelas: 'B')]);
      await tester.pumpAndSettle();
      expect(find.text('Coba lagi'), findsOneWidget, reason: 'belum ada yang membuka ulang sumbernya');

      await ketuk(tester, find.text('Coba lagi'));
      expect(find.text('Coba lagi'), findsNothing);
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('Tutup absen'), findsOneWidget);
    });

    testWidgets('galat slot yang bertahan: Coba lagi tetap menampilkan galat dan tidak macet', (tester) async {
      final env = _terbuka();
      env.repo.gagal(KunciRepo.slot(idProgramContoh), _galatJaringan);
      await env.pasang(tester);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      env.repo.isiSlot(idProgramContoh, [buatSlot()]);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.byType(KodeQr), findsOneWidget);
    });

    testWidgets('galat keanggotaan: pulih setelah Coba lagi', (tester) async {
      final env = _terbuka();
      env.repo.gagal(KunciRepo.keanggotaan(uidFasilitatorContoh), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await env.pasang(tester);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      env.repo.isiKeanggotaan(uidFasilitatorContoh, keanggotaanFasilitator());
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.byType(KodeQr), findsOneWidget);
    });

    testWidgets('galat program: pesan dan Coba lagi, lalu pulih', (tester) async {
      final env = _terbuka();
      env.repo.gagal(KunciRepo.program(idProgramContoh), _galatJaringan);
      await env.pasang(tester);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      env.repo.isiProgram(idProgramContoh, programContoh());
      await tester.pumpAndSettle();
      expect(find.text('Coba lagi'), findsOneWidget);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.byType(KodeQr), findsOneWidget);
    });

    testWidgets('galat pertemuan: pesan dan Coba lagi, lalu pulih', (tester) async {
      final env = _terbuka();
      env.repo.gagal(KunciRepo.pertemuan(idProgramContoh), _galatJaringan);
      await env.pasang(tester);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 1)]);
      await tester.pumpAndSettle();
      expect(find.text('Coba lagi'), findsOneWidget);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.byType(KodeQr), findsOneWidget);
    });
  });

  group('gerbang memuat layar QR', () {
    testWidgets('pertemuan dan program belum terbaca: Memuat pertemuan', (tester) async {
      final env = LingkunganQrKhusus();
      await env.pasang(tester, tunggu: false);
      expect(find.text('Memuat pertemuan...'), findsOneWidget);
      await tester.pump(const Duration(seconds: 11));
      expect(find.textContaining('Belum tersambung ke server.'), findsOneWidget);
      expect(find.byType(KodeQr), findsNothing);
      expect(env.fungsi.panggilan, isEmpty);
      expect(env.layar.dinyalakan, 0, reason: 'wake lock hanya setelah akses terbukti');
    });

    testWidgets('ponsel mendatar dengan teks besar: keterangan koneksi tidak meluap', (tester) async {
      final env = LingkunganQrKhusus();
      await env.pasang(tester, tunggu: false, lebar: 640, tinggi: 360, skala: 2);
      await tester.pump(const Duration(seconds: 11));
      expect(find.textContaining('Belum tersambung ke server.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('akses belum terbukti: Memeriksa akses, lalu layar terbuka setelah sumbernya terisi', (tester) async {
      final env = LingkunganQrKhusus();
      env.repo.isiProgram(idProgramContoh, programContoh());
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan()]);
      env.isiPertemuanSaya('A_pu_1');
      await env.pasang(tester, tunggu: false);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Memeriksa akses...'), findsOneWidget);
      expect(find.text('Buka absen'), findsNothing);
      expect(env.layar.dinyalakan, 0);

      env.repo.isiKeanggotaan(uidFasilitatorContoh, keanggotaanFasilitator());
      env.repo.isiSlot(idProgramContoh, [buatSlot()]);
      await tester.pumpAndSettle();
      expect(find.text('Memeriksa akses...'), findsNothing);
      expect(find.text('Buka absen'), findsOneWidget);
      expect(env.layar.dinyalakan, 1);
    });
  });

  group('hasil buka dan tutup lokal tidak basi', () {
    testWidgets('dibuka lokal lalu ditutup dari perangkat lain: Absen ditutup tanpa QR', (tester) async {
      final env = _terbuka();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {
        'absenDibuka': true,
        'absenSampaiMs': selesaiUji.millisecondsSinceEpoch,
        'bukaKe': 2,
      }, aksi: Kontrak.aksiKelolaPresensiBuka);
      await env.pasang(tester);
      await ketuk(tester, find.text('Putar ulang kode'));
      env.programKode(absenSampai: selesaiUji, bukaKe: 2, kodeDasar: 777000);
      await tester.tap(find.widgetWithText(FilledButton, 'Putar ulang'));
      await tester.pumpAndSettle();
      expect(find.text('777 000'), findsOneWidget);

      // Dokumen menyusul hasil lokal.
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 2)]);
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsOneWidget);

      // Admin atau fasilitator lain menutup absen dari perangkat lain: bukaKe sama, absenDibuka false.
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(absenDibuka: false, absenSampai: mulaiUji, bukaKe: 2)]);
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Absen ditutup'), findsWidgets);
      expect(find.text('Buka absen lagi'), findsOneWidget);
      expect(find.text('Tutup absen'), findsNothing);
      expect(find.text('Terbuka'), findsNothing);
    });

    testWidgets('dibuka lokal lalu dokumen langsung menunjukkan tertutup (pembukaan dan penutupan menyatu)', (tester) async {
      final env = _terbuka();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {
        'absenDibuka': true,
        'absenSampaiMs': selesaiUji.millisecondsSinceEpoch,
        'bukaKe': 2,
      }, aksi: Kontrak.aksiKelolaPresensiBuka);
      await env.pasang(tester);
      await ketuk(tester, find.text('Putar ulang kode'));
      env.programKode(absenSampai: selesaiUji, bukaKe: 2, kodeDasar: 777000);
      await tester.tap(find.widgetWithText(FilledButton, 'Putar ulang'));
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsOneWidget);

      // Stream tidak pernah menampilkan keadaan "terbuka 2": langsung tertutup di bukaKe 2.
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(absenDibuka: false, absenSampai: mulaiUji, bukaKe: 2)]);
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Absen ditutup'), findsWidgets);
    });

    testWidgets('tutup lokal: tetap tertutup selama dokumen belum menyusul, lalu mengikuti dokumen (dibuka lagi dari luar)', (tester) async {
      final env = _terbuka();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'ditutup': true}, aksi: Kontrak.aksiKelolaPresensiTutup);
      await env.pasang(tester);
      await ketuk(tester, find.text('Tutup absen'));
      await tester.tap(find.widgetWithText(FilledButton, 'Tutup absen'));
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsNothing);

      // Dokumen masih terbuka (belum menyusul): hasil lokal tetap berlaku.
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 1)]);
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Buka absen lagi'), findsOneWidget);

      // Dokumen menyusul.
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(absenDibuka: false, absenSampai: mulaiUji, bukaKe: 1)]);
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsNothing);

      // Dibuka lagi dari perangkat lain: dokumen yang menentukan.
      env.programKode(absenSampai: selesaiUji, bukaKe: 2, kodeDasar: 555000);
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 2)]);
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('555 000'), findsOneWidget);
    });
  });

  group('jam perangkat meleset dikalibrasi dari jawaban kodeAbsen', () {
    // Detak per detik datang sesudah kalibrasi (di aplikasi nyata paling lama satu detik): ketuk sekali tanpa memajukan waktu.
    Future<void> sesudahKalibrasi(WidgetTester tester, LingkunganQrKhusus env) => env.maju(tester, Duration.zero);

    testWidgets('perangkat 3 menit di depan dan sinkron awal gagal: QR memakai kode jendela server', (tester) async {
      final env = _terbuka(jamAsli: true, selisih: const Duration(minutes: 3));
      env.fungsi.aturGalat(Kontrak.callableWaktuServer, _galatJaringan);
      await env.pasang(tester);
      await sesudahKalibrasi(tester, env);
      expect(env.fungsi.panggilanUntuk(Kontrak.callableWaktuServer), isNotEmpty, reason: 'sinkron awal dicoba dan gagal');
      expect(find.byType(KodeQr), findsOneWidget);
      // Jam server tes 01.10.10: jendela pertama (kode 123456). Tanpa kalibrasi perangkat (01.13.10) menampilkan jendela keempat.
      expect(find.text('123 456'), findsOneWidget);
      expect(find.text('123 459'), findsNothing);
      expect(env.panggilanKode, lessThanOrEqualTo(2));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('perangkat 10 menit di depan (di luar daftar kode): QR tampil, tidak mengambil kode tiap 3 detik', (tester) async {
      final env = _terbuka(jamAsli: true, selisih: const Duration(minutes: 10));
      env.fungsi.aturGalat(Kontrak.callableWaktuServer, _galatJaringan);
      await env.pasang(tester);
      await sesudahKalibrasi(tester, env);
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('Menyiapkan kode...'), findsNothing);
      expect(find.text('123 456'), findsOneWidget);
      for (var i = 0; i < 10; i++) {
        await env.maju(tester, const Duration(seconds: 1));
      }
      expect(env.panggilanKode, lessThanOrEqualTo(2));
      expect(find.text('Kode berganti dalam 40 detik'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('perangkat 3 menit di belakang: kode jendela server, dan kode berganti menurut jam server', (tester) async {
      final env = _terbuka(jamAsli: true, selisih: const Duration(minutes: -3));
      env.fungsi.aturGalat(Kontrak.callableWaktuServer, _galatJaringan);
      await env.pasang(tester);
      await sesudahKalibrasi(tester, env);
      expect(find.text('123 456'), findsOneWidget);
      expect(find.text('Kode berganti dalam 50 detik'), findsOneWidget);
      await env.maju(tester, const Duration(seconds: 51));
      expect(find.text('123 457'), findsOneWidget);
      expect(env.panggilanKode, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('jam sudah selaras: jawaban kodeAbsen tidak mengubah jam', (tester) async {
      final env = _terbuka(jamAsli: true);
      env.fungsi.atur(Kontrak.callableWaktuServer, {'sekarangMs': env.jam.ms});
      await env.pasang(tester);
      await sesudahKalibrasi(tester, env);
      expect(find.text('123 456'), findsOneWidget);
      expect(find.text('Kode berganti dalam 50 detik'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('jalan pulang dari layar QR', () {
    // Rute `qr` bersarang di bawah `/pertemuan/:programId/:id`, jadi layar QR yang dibuka langsung lewat tautan atau markah
    // tetap punya halaman di bawahnya (yang sendiri punya ikon ke beranda). Tes ini menjaga sifat itu: tanpa itu fasilitator
    // terjebak di layar QR.
    test('tabel rute nyata: qr adalah anak rute pertemuan', () {
      final pertemuan = tabelRute().whereType<GoRoute>().firstWhere((r) => r.path == '/pertemuan/:programId/:id');
      expect(pertemuan.routes.whereType<GoRoute>().map((r) => r.path), contains('qr'));
    });

    testWidgets('dibuka langsung lewat tautan: tombol kembali membawa ke halaman pertemuan', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      expect(find.byType(BackButton), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(env.router.state.uri.path, '/pertemuan/$idProgramContoh/A_pu_1');
      expect(find.text('Detail palsu A_pu_1'), findsOneWidget);
    });

    testWidgets('galat akses: tombol kembali tetap ada', (tester) async {
      final env = _terbuka();
      env.repo.gagal(KunciRepo.slot(idProgramContoh), _galatJaringan);
      await env.pasang(tester);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
    });
  });

  group('daftar hadir langsung tidak bergeser saat bonus diisi', () {
    LingkunganQrKhusus tigaDenganPendatang() {
      final env = _terbuka();
      env.isiPertemuanSaya(
        'A_pu_1',
        absen: [
          buatAbsen('uid-peserta-2', waktu: mulaiUji.add(const Duration(minutes: 12))),
          buatAbsen('uid-peserta-1', kelasAsal: 'B', lintas: true, waktu: mulaiUji.add(const Duration(minutes: 5))),
        ],
        skor: [buatSkor('uid-peserta-2', 'Siti A.'), buatSkor('uid-peserta-1', 'Budi S.', kelas: 'B'), buatSkor('uid-peserta-3', 'Rina P.')],
      );
      return env;
    }

    void pendatangMemindai(LingkunganQrKhusus env, {int bonusBudi = 0}) => env.repo.isiAbsenPertemuan(idProgramContoh, 'A_pu_1', [
      buatAbsen('uid-peserta-3', waktu: mulaiUji.add(const Duration(minutes: 20))),
      buatAbsen('uid-peserta-2', waktu: mulaiUji.add(const Duration(minutes: 12))),
      buatAbsen('uid-peserta-1', kelasAsal: 'B', lintas: true, bonus: bonusBudi, waktu: mulaiUji.add(const Duration(minutes: 5))),
    ]);

    testWidgets('bonus sedang diisi: baris tidak bergeser dan pendatang baru ditaruh di bawah', (tester) async {
      final env = tigaDenganPendatang();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await isiTeks(tester, find.widgetWithText(TextField, 'Bonus').last, '4');
      // Posisi dicatat sesudah daftar tergulir ke kolom yang diisi.
      final awalSiti = tester.getTopLeft(find.text('Siti A.')).dy;
      final awalBudi = tester.getTopLeft(find.text('Budi S.')).dy;

      pendatangMemindai(env);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Siti A.')).dy, awalSiti);
      expect(tester.getTopLeft(find.text('Budi S.')).dy, awalBudi);
      expect(find.text('Rina P.'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Rina P.')).dy, greaterThan(awalBudi), reason: 'yang baru hadir ditaruh di bawah');
      expect(find.text('3 hadir, 1 dari kelas lain'), findsOneWidget, reason: 'hitungan tetap langsung');
      expect(find.textContaining('1 hadir baru ada di baris paling bawah'), findsOneWidget);
    });

    testWidgets('kolom bonus hanya berfokus (belum diubah) juga menahan urutan', (tester) async {
      final env = tigaDenganPendatang();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await ketuk(tester, find.widgetWithText(TextField, 'Bonus').last);
      final awalBudi = tester.getTopLeft(find.text('Budi S.')).dy;

      pendatangMemindai(env);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Budi S.')).dy, awalBudi);
      expect(tester.getTopLeft(find.text('Rina P.')).dy, greaterThan(awalBudi));
    });

    testWidgets('tanpa bonus yang diisi: peserta baru tetap muncul paling atas', (tester) async {
      final env = tigaDenganPendatang();
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      pendatangMemindai(env);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Rina P.')).dy, lessThan(tester.getTopLeft(find.text('Siti A.')).dy));
      expect(find.textContaining('hadir baru ada di baris paling bawah'), findsNothing);
    });

    testWidgets('selesai mengisi bonus: urutan terbaru dipakai lagi', (tester) async {
      final env = tigaDenganPendatang();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'diperbarui': 1}, aksi: Kontrak.aksiKelolaPresensiBonus);
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await isiTeks(tester, find.widgetWithText(TextField, 'Bonus').last, '4');
      pendatangMemindai(env);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Rina P.')).dy, greaterThan(tester.getTopLeft(find.text('Siti A.')).dy));

      await ketuk(tester, find.text('Simpan bonus (1)'));
      expect(env.presensi(Kontrak.aksiKelolaPresensiBonus), hasLength(1));
      FocusManager.instance.primaryFocus?.unfocus();
      // Server memperbarui bonus Budi: tidak ada lagi yang belum disimpan.
      pendatangMemindai(env, bonusBudi: 4);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Rina P.')).dy, lessThan(tester.getTopLeft(find.text('Siti A.')).dy));
      expect(find.textContaining('hadir baru ada di baris paling bawah'), findsNothing);
    });
  });

  group('abstrak sudah ditinjau', () {
    LingkunganQrKhusus denganDitinjau({bool berakhir = false}) {
      final env = berakhir ? LingkunganQrKhusus(sekarang: DateTime.utc(2027, 6, 1, 5)) : _terbuka();
      if (berakhir) env.isiDasar(pertemuan: [buatPertemuan()]);
      env.isiPertemuanSaya(
        'A_pu_1',
        abstrak: [
          buatAbstrak('uid-peserta-1'),
          buatAbstrak('uid-peserta-2', status: StatusAbstrak.diterima),
          buatAbstrak('uid-peserta-3', status: StatusAbstrak.ditolak),
        ],
        skor: [buatSkor('uid-peserta-1', 'Budi S.'), buatSkor('uid-peserta-2', 'Siti A.'), buatSkor('uid-peserta-3', 'Rina P.')],
      );
      return env;
    }

    Finder bagianDitinjau() => find.text('Sudah ditinjau (2)');

    testWidgets('seksi Sudah ditinjau tertutup bawaan, dan membuka memperlihatkan keputusan beserta tombol Ubah keputusan', (tester) async {
      final env = denganDitinjau();
      await env.pasang(tester);
      expect(bagianDitinjau(), findsOneWidget);
      expect(find.text('Siti A.'), findsNothing);
      expect(find.text('Ubah keputusan'), findsNothing);

      await ketuk(tester, bagianDitinjau());
      expect(find.text('Siti A.'), findsOneWidget);
      expect(find.text('Rina P.'), findsOneWidget);
      expect(find.text('Diterima'), findsOneWidget);
      expect(find.text('Ditolak'), findsOneWidget);
      expect(find.text('Ubah keputusan'), findsNWidgets(2));
      // Yang menunggu tidak terpengaruh.
      expect(find.text('Budi S.'), findsOneWidget);
      expect(find.text('Terima (+5 poin)'), findsOneWidget);
    });

    testWidgets('mengubah abstrak diterima menjadi ditolak: konfirmasi, lalu tinjauAbstrak status ditolak', (tester) async {
      final env = denganDitinjau();
      env.fungsi.atur(Kontrak.callableKelolaAbstrak, {'poin': 0}, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester);
      await ketuk(tester, bagianDitinjau());
      // Kartu Siti A. (diterima) tampil lebih dulu dari Rina P.? Urutan menurut waktu tinjau; pilih lewat nama.
      final kartuSiti = find.ancestor(of: find.text('Siti A.'), matching: find.byType(Card)).first;
      await ketuk(tester, find.descendant(of: kartuSiti, matching: find.text('Ubah keputusan')));
      expect(find.text('Ubah keputusan?'), findsOneWidget);
      expect(find.textContaining('akan ditolak dan poin abstraknya dikembalikan'), findsOneWidget);
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak), isEmpty);

      await tester.tap(find.widgetWithText(FilledButton, 'Tolak'));
      await tester.pumpAndSettle();
      final p = env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      expect(p, hasLength(1));
      expect(p.single.data['uid'], 'uid-peserta-2');
      expect(p.single.data['pertemuanId'], 'A_pu_1');
      expect(p.single.data['status'], 'ditolak');
      expect(find.text('Abstrak Siti A. ditolak. Poinnya dikembalikan.'), findsOneWidget);
    });

    testWidgets('mengubah abstrak ditolak menjadi diterima membawa catatan lama', (tester) async {
      final env = _terbuka();
      env.isiPertemuanSaya(
        'A_pu_1',
        abstrak: [
          Abstrak(
            id: Abstrak.buatId('A_pu_1', 'uid-peserta-3'),
            uid: 'uid-peserta-3',
            pertemuanId: 'A_pu_1',
            teks: 'Ringkasan materi hari ini: peserta belajar penalaran deduktif dan induktif lewat contoh soal.',
            status: StatusAbstrak.ditolak,
            catatan: 'Ringkas lagi.',
            dibuat: mulaiUji.add(const Duration(hours: 5)),
            ditinjauPada: mulaiUji.add(const Duration(hours: 6)),
          ),
        ],
        skor: [buatSkor('uid-peserta-3', 'Rina P.')],
      );
      env.fungsi.atur(Kontrak.callableKelolaAbstrak, {'poin': 5}, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester);
      await ketuk(tester, find.text('Sudah ditinjau (1)'));
      expect(find.widgetWithText(TextField, 'Catatan untuk Rina P. (boleh kosong)'), findsOneWidget);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Catatan untuk Rina P. (boleh kosong)')).controller!.text, 'Ringkas lagi.');
      await ketuk(tester, find.text('Ubah keputusan'));
      expect(find.textContaining('akan diterima dan peserta mendapat +5 poin'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Terima'));
      await tester.pumpAndSettle();
      final p = env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      expect(p.single.data['status'], 'diterima');
      expect(p.single.data['catatan'], 'Ringkas lagi.');
      expect(find.text('Abstrak Rina P. diterima (+5 poin).'), findsOneWidget);
    });

    testWidgets('server menolak (peserta sudah hadir): pesan server tampil dan tombol aktif kembali', (tester) async {
      final env = denganDitinjau();
      const pesan = 'Peserta ini sudah hadir di pertemuan ini, jadi abstraknya tidak perlu diterima.';
      env.fungsi.aturGalat(Kontrak.callableKelolaAbstrak, const GalatBimbel(kode: 'failed-precondition', pesan: pesan), aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester);
      await ketuk(tester, bagianDitinjau());
      final kartuRina = find.ancestor(of: find.text('Rina P.'), matching: find.byType(Card)).first;
      await ketuk(tester, find.descendant(of: kartuRina, matching: find.text('Ubah keputusan')));
      await tester.tap(find.widgetWithText(FilledButton, 'Terima'));
      await tester.pumpAndSettle();
      expect(find.text(pesan), findsOneWidget);
      final tombol = find.descendant(of: kartuRina, matching: find.widgetWithText(OutlinedButton, 'Ubah keputusan'));
      expect(tester.widget<OutlinedButton>(tombol).onPressed, isNotNull);
    });

    testWidgets('batal pada konfirmasi tidak memanggil server', (tester) async {
      final env = denganDitinjau();
      await env.pasang(tester);
      await ketuk(tester, bagianDitinjau());
      await ketuk(tester, find.text('Ubah keputusan').first);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak), isEmpty);
    });

    testWidgets('program sudah berakhir: yang ditinjau tampil tanpa tombol Ubah keputusan', (tester) async {
      final env = denganDitinjau(berakhir: true);
      await env.pasang(tester);
      await ketuk(tester, bagianDitinjau());
      expect(find.text('Siti A.'), findsOneWidget);
      expect(find.text('Ubah keputusan'), findsNothing);
      expect(find.textContaining('Terima (+'), findsNothing);
    });

    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('seksi Sudah ditinjau terbuka tanpa overflow, ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          final env = denganDitinjau();
          await env.pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          await ketuk(tester, bagianDitinjau());
          expect(find.text('Ubah keputusan'), findsNWidgets(2));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
