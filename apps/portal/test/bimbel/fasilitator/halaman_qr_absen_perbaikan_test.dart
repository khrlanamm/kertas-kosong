import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRoute;
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_presensi.dart' show Absen, Abstrak, Skor, StatusAbstrak;
import 'package:portal/data/bimbel/model_program.dart' show ProgramBimbel;
import 'package:portal/halaman/bimbel/fasilitator/halaman_qr_absen.dart' show HalamanQrAbsen;
import 'package:portal/halaman/bimbel/fasilitator/panel_kode.dart' show KartuKode;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/rute.dart' show tabelRute;
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/widget/bilah_aksi.dart';
import 'package:portal/widget/bimbel/kode_qr.dart';
import 'package:portal/widget/spanduk.dart';

import '../bantu/bantu_qr_tiruan.dart';
import '../bantu/bantu_telusur.dart' show paragraf;
import '../bantu/fake_repo_bimbel.dart' show KunciRepo;
import '../bantu/fixture_bimbel.dart';
import 'bantu_fasilitator.dart';

// Perbaikan layar QR fasilitator: "Coba lagi" pada galat akses, hasil buka/tutup lokal yang tidak basi, kalibrasi jam dari
// jawaban kodeAbsen, jalan pulang ke beranda, daftar hadir yang tidak bergeser saat bonus diisi, tinjau ulang abstrak, tombol dan
// keterangan yang mengikuti jam server, tanda saat kode baru tidak bisa diambil, QR layar bersama yang memenuhi layar, serta bonus
// yang salah di luar layar.

const GalatBimbel _galatJaringan = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);

/// Pertemuan A_pu_1 dengan absen terbuka sampai 03.00 UTC; [jamAsli] memakai jam server asli dengan jam perangkat meleset.
LingkunganQrKhusus _terbuka({int bukaKe = 1, bool jamAsli = false, Duration selisih = Duration.zero}) {
  final env = LingkunganQrKhusus(jamAsli: jamAsli, selisihPerangkat: selisih);
  env.isiDasar(pertemuan: [buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: bukaKe)]);
  env.isiPertemuanSaya('A_pu_1');
  env.programKode(absenSampai: selesaiUji, bukaKe: bukaKe);
  return env;
}

/// Pertemuan A_pu_1 yang absennya belum pernah dibuka, pada jam server [sekarang].
LingkunganQrKhusus _belumDibuka(DateTime sekarang, {ProgramBimbel? program, List<Absen> absen = const [], List<Abstrak> abstrak = const [], List<Skor>? skor}) {
  final env = LingkunganQrKhusus(sekarang: sekarang);
  env.isiDasar(program: program);
  env.isiPertemuanSaya('A_pu_1', absen: absen, abstrak: abstrak, skor: skor);
  return env;
}

/// Program contoh yang berakhir pada [berakhir].
ProgramBimbel _programBerakhir(DateTime berakhir) =>
    ProgramBimbel.dariMap(idProgramContoh, {...kasusSah('program').first.data, 'berakhir': Timestamp.fromDate(berakhir)});

/// Tombol berteks [teks] bisa ditekan.
bool _aktif(WidgetTester tester, String teks) =>
    tester.widget<ButtonStyleButton>(find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first).enabled;

void main() {
  setUpAll(() async {
    await siapkanLokal();
    await muatFontPortal();
  });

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

    testWidgets('jam perangkat dimundurkan selagi QR tampil: QR kembali sendiri dalam beberapa detik (A-200)', (tester) async {
      final env = _terbuka(jamAsli: true, selisih: const Duration(minutes: 10));
      env.fungsi.aturGalat(Kontrak.callableWaktuServer, _galatJaringan);
      await env.pasang(tester);
      await sesudahKalibrasi(tester, env);
      for (var i = 0; i < 20; i++) {
        await env.maju(tester, const Duration(seconds: 1));
      }
      expect(find.byType(KodeQr), findsOneWidget);
      final sebelum = env.panggilanKode;

      // Sistem operasi menyelaraskan jamnya: mundur 10 menit.
      env.selisihPerangkat = Duration.zero;
      for (var i = 0; i < 3; i++) {
        await env.maju(tester, const Duration(seconds: 1));
      }
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('Menyiapkan kode...'), findsNothing);
      expect(find.text('123 456'), findsOneWidget);
      expect(env.panggilanKode, lessThanOrEqualTo(sebelum + 2), reason: 'jamnya sudah dikalibrasi lagi, jadi tidak berulang');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('jam perangkat dimundurkan sesudah kode gagal diambil: tetap dicoba lagi sendiri (A-200)', (tester) async {
      final env = _terbuka(jamAsli: true, selisih: const Duration(minutes: 10));
      env.fungsi
        ..aturGalat(Kontrak.callableWaktuServer, _galatJaringan)
        ..aturGalat(Kontrak.callableKodeAbsen, _galatJaringan);
      await env.pasang(tester);
      await env.maju(tester, const Duration(seconds: 1));
      expect(find.byType(KodeQr), findsNothing);

      env.selisihPerangkat = Duration.zero;
      env.programKode(absenSampai: selesaiUji);
      for (var i = 0; i < 9; i++) {
        await env.maju(tester, const Duration(seconds: 1));
      }
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.textContaining('belum bisa'), findsNothing);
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

    testWidgets('catatan pendatang menghitung semua yang ditaruh di bawah, juga sesudah kolom bonus diketik lagi (A-215)', (tester) async {
      final env = tigaDenganPendatang();
      env.repo.isiSkorSaya(idProgramContoh, 'uid-peserta-4', buatSkor('uid-peserta-4', 'Tono W.'));
      final hadir = [for (final (i, uid) in ['uid-peserta-2', 'uid-peserta-1', 'uid-peserta-3', 'uid-peserta-4'].indexed) buatAbsen(uid, waktu: mulaiUji.add(Duration(minutes: i)))];
      void isi(List<Absen> daftar) => env.repo.isiAbsenPertemuan(idProgramContoh, 'A_pu_1', daftar);
      String catatan(int n) => '$n hadir baru ada di baris paling bawah. Urutan ditahan sampai bonus selesai diisi.';
      final kolom = find.widgetWithText(TextField, 'Bonus').first;

      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await isiTeks(tester, kolom, '4');
      for (var n = 1; n <= 2; n++) {
        isi(hadir.sublist(0, 2 + n));
        await tester.pumpAndSettle();
        expect(find.text(catatan(n)), findsOneWidget);
      }
      await isiTeks(tester, kolom, '5');
      expect(find.text(catatan(2)), findsOneWidget);

      // Hadirnya dihapus lagi: tidak ikut dihitung.
      isi([hadir[0], hadir[1], hadir[3]]);
      await tester.pumpAndSettle();
      expect(find.text(catatan(1)), findsOneWidget);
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
    LingkunganQrKhusus denganDitinjau({bool berakhir = false, int poin = 5, String catatan = 'Sudah baik.'}) {
      final env = berakhir ? LingkunganQrKhusus(sekarang: DateTime.utc(2027, 6, 1, 5)) : _terbuka();
      if (berakhir) env.isiDasar(pertemuan: [buatPertemuan()]);
      env.isiPertemuanSaya(
        'A_pu_1',
        abstrak: [
          buatAbstrak('uid-peserta-1'),
          buatAbstrak('uid-peserta-2', status: StatusAbstrak.diterima, poin: poin, catatan: catatan),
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
      expect(find.text('Abstrak Siti A. akan ditolak dan 5 poinnya dikurangkan.'), findsOneWidget);
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak), isEmpty);

      await tester.tap(find.widgetWithText(FilledButton, 'Tolak'));
      await tester.pumpAndSettle();
      final p = env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      expect(p, hasLength(1));
      expect(p.single.data['uid'], 'uid-peserta-2');
      expect(p.single.data['pertemuanId'], 'A_pu_1');
      expect(p.single.data['status'], 'ditolak');
      expect(find.text('Abstrak Siti A. ditolak. 5 poinnya dikurangkan.'), findsOneWidget);
    });

    testWidgets('membalik menjadi ditolak tanpa catatan bertanya dulu, seperti Tolak pertama (b1-16)', (tester) async {
      final env = denganDitinjau(catatan: '');
      env.fungsi.atur(Kontrak.callableKelolaAbstrak, {'poin': 0}, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester);
      await ketuk(tester, bagianDitinjau());
      Finder ubah() => find.descendant(of: find.ancestor(of: find.text('Siti A.'), matching: find.byType(Card)).first, matching: find.text('Ubah keputusan'));
      await ketuk(tester, ubah());
      expect(find.text('Tolak tanpa catatan?'), findsOneWidget);
      expect(find.text('Ubah keputusan?'), findsNothing);
      await ketuk(tester, find.text('Tulis catatan'));
      expect(find.text('Ubah keputusan?'), findsNothing);
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak), isEmpty);

      await ketuk(tester, ubah());
      await ketuk(tester, find.widgetWithText(FilledButton, 'Tolak tanpa catatan'));
      expect(find.text('Abstrak Siti A. akan ditolak dan 5 poinnya dikurangkan.'), findsOneWidget);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Tolak'));
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak).single.data['status'], 'ditolak');
    });

    testWidgets('abstrak yang diterima tanpa poin: dialog dan pesannya tidak menyebut poin (b1-16)', (tester) async {
      final env = denganDitinjau(poin: 0);
      env.fungsi.atur(Kontrak.callableKelolaAbstrak, {'poin': 0}, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester);
      await ketuk(tester, bagianDitinjau());
      await ketuk(tester, find.descendant(of: find.ancestor(of: find.text('Siti A.'), matching: find.byType(Card)).first, matching: find.text('Ubah keputusan')));
      expect(find.text('Abstrak Siti A. akan ditolak.'), findsOneWidget);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Tolak'));
      expect(find.text('Abstrak Siti A. ditolak.'), findsOneWidget);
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

  group('tombol dan keterangan mengikuti jam server tanpa data baru (A-214)', () {
    const manualSampai = 'Batas waktu membuka absen sudah lewat. Peserta yang belum tercatat masih bisa kamu tambahkan lewat "Tambah hadir manual" sampai';
    const manualHabis = 'Batas waktu membuka absen dan mencatat hadir pertemuan ini sudah lewat. Hubungi panitia bila ada yang perlu dibetulkan.';
    const kehadiranHabis = 'Batas waktu mengubah kehadiran pertemuan ini sudah lewat. Hubungi panitia bila masih ada yang perlu diperbaiki.';

    testWidgets('layar dibuka 65 menit sebelum kelas: Buka absen menyala sendiri begitu jamnya tiba', (tester) async {
      final env = _belumDibuka(mulaiUji.subtract(const Duration(minutes: 65)));
      await env.pasang(tester);
      expect(_aktif(tester, 'Buka absen'), isFalse);
      expect(find.text('Absen bisa dibuka mulai 1 Mar 2027, 07.00 WIB.'), findsOneWidget);
      await env.maju(tester, const Duration(minutes: 6));
      expect(_aktif(tester, 'Buka absen'), isTrue);
      expect(find.textContaining('Absen bisa dibuka mulai'), findsNothing);
      expect(find.text('Tekan "Buka absen" untuk menampilkan QR dan kode.'), findsOneWidget);
    });

    testWidgets('batas membuka absen lewat: menunjuk Tambah hadir manual dan batasnya, lalu panitia', (tester) async {
      final env = _belumDibuka(selesaiUji.add(const Duration(minutes: 179)));
      await env.pasang(tester);
      expect(_aktif(tester, 'Buka absen'), isTrue);
      await env.maju(tester, const Duration(minutes: 2));
      expect(_aktif(tester, 'Buka absen'), isFalse);
      expect(find.text('$manualSampai 15 Mar 2027, 10.00 WIB.'), findsOneWidget);
      expect(_aktif(tester, 'Tambah hadir manual'), isTrue);
      await env.maju(tester, const Duration(days: 14));
      expect(_aktif(tester, 'Buka absen'), isFalse);
      expect(find.text(manualHabis), findsOneWidget);
      expect(find.textContaining('masih bisa kamu tambahkan'), findsNothing);
    });

    testWidgets('program berakhir lebih dulu daripada batas hadir manual: tanggalnya mengikuti akhir program', (tester) async {
      final env = _belumDibuka(selesaiUji.add(const Duration(minutes: 181)), program: _programBerakhir(DateTime.utc(2027, 3, 7, 16, 59)));
      await env.pasang(tester);
      expect(find.text('$manualSampai 7 Mar 2027, 23.59 WIB.'), findsOneWidget);
    });

    testWidgets('admin tidak dibatasi jam: membuka absen dan mencatat hadir kapan saja', (tester) async {
      final env = _belumDibuka(mulaiUji.subtract(const Duration(minutes: 65)));
      await env.pasang(tester, admin: true);
      for (final (i, jarak) in [Duration.zero, const Duration(hours: 7), const Duration(days: 16)].indexed) {
        await env.maju(tester, jarak);
        expect(_aktif(tester, 'Buka absen'), isTrue, reason: 'langkah $i');
        expect(_aktif(tester, 'Tambah hadir manual'), isTrue, reason: 'langkah $i');
        expect(find.textContaining('Batas waktu'), findsNothing, reason: 'langkah $i');
        expect(find.textContaining('bisa dibuka mulai'), findsNothing, reason: 'langkah $i');
        expect(find.textContaining('bisa dipakai mulai'), findsNothing, reason: 'langkah $i');
      }
    });

    testWidgets('program berakhir selagi layarnya terbuka: menjadi hanya untuk dilihat', (tester) async {
      final env = _belumDibuka(
        mulaiUji.add(const Duration(minutes: 10)),
        program: _programBerakhir(mulaiUji.add(const Duration(minutes: 11))),
        absen: [buatAbsen('uid-peserta-2')],
        skor: [buatSkor('uid-peserta-2', 'Siti A.')],
      );
      await env.pasang(tester);
      expect(_aktif(tester, 'Buka absen'), isTrue);
      expect(find.text('Hapus hadir'), findsOneWidget);
      await env.maju(tester, const Duration(minutes: 2));
      expect(find.text('Program sudah berakhir. Layar ini hanya untuk dilihat.'), findsOneWidget);
      expect(find.text('Buka absen'), findsNothing);
      expect(find.text('Tambah hadir manual'), findsNothing);
      expect(find.text('Hapus hadir'), findsNothing);
      expect(find.text('Siti A.'), findsOneWidget);
    });

    testWidgets('program berakhir selagi absennya masih terbuka: QR dan kodenya hilang', (tester) async {
      final env = _terbuka();
      env.repo.isiProgram(idProgramContoh, _programBerakhir(mulaiUji.add(const Duration(minutes: 11))));
      await env.pasang(tester);
      expect(find.byType(KodeQr), findsOneWidget);
      await env.maju(tester, const Duration(minutes: 1));
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Absen ditutup'), findsOneWidget);
      expect(find.text('Tertutup'), findsOneWidget);
    });

    testWidgets('sebelum kelas mulai: hadir manual, bonus, dan hapus hadir mati dengan sebabnya, lalu menyala sendiri', (tester) async {
      final env = _belumDibuka(
        mulaiUji.subtract(const Duration(minutes: 30)),
        absen: [buatAbsen('uid-peserta-2', waktu: mulaiUji.subtract(const Duration(minutes: 40)))],
        skor: [buatSkor('uid-peserta-2', 'Siti A.')],
      );
      await env.pasang(tester);
      const sebab = 'Hadir manual, bonus, dan hapus hadir bisa dipakai mulai 1 Mar 2027, 08.00 WIB.';
      expect(find.text(sebab), findsOneWidget);
      expect(_aktif(tester, 'Tambah hadir manual'), isFalse);
      expect(_aktif(tester, 'Hapus hadir'), isFalse);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Bonus')).enabled, isFalse);
      expect(_aktif(tester, 'Buka absen'), isTrue, reason: 'membuka absen sudah boleh 60 menit sebelumnya');
      expect(find.text('Siti A.'), findsOneWidget, reason: 'daftarnya tetap tampil');

      await env.maju(tester, const Duration(minutes: 30));
      expect(find.text(sebab), findsNothing);
      expect(_aktif(tester, 'Tambah hadir manual'), isTrue);
      expect(_aktif(tester, 'Hapus hadir'), isTrue);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Bonus')).enabled, isTrue);
    });

    testWidgets('15 hari sesudah kelas: mencatat dan mengubah kehadiran mati dengan sebabnya', (tester) async {
      final env = _belumDibuka(
        selesaiUji.add(const Duration(days: 15)),
        absen: [buatAbsen('uid-peserta-2')],
        skor: [buatSkor('uid-peserta-2', 'Siti A.')],
      );
      await env.pasang(tester);
      expect(find.text(kehadiranHabis), findsOneWidget);
      expect(_aktif(tester, 'Tambah hadir manual'), isFalse);
      expect(_aktif(tester, 'Hapus hadir'), isFalse);
    });

    testWidgets('batas waktu lewat selagi bonus belum disimpan: tombol simpannya mati dan bonusnya masih tercatat belum disimpan', (tester) async {
      final env = _belumDibuka(
        selesaiUji.add(const Duration(days: 14, minutes: -1)),
        absen: [buatAbsen('uid-peserta-2')],
        skor: [buatSkor('uid-peserta-2', 'Siti A.')],
      );
      await env.pasang(tester, lebar: 1280, tinggi: 800);
      await isiTeks(tester, find.widgetWithText(TextField, 'Bonus'), '3');
      expect(_aktif(tester, 'Simpan bonus (1)'), isTrue);
      await env.maju(tester, const Duration(minutes: 2));
      await tester.pumpAndSettle();
      expect(find.text(kehadiranHabis), findsOneWidget);
      expect(_aktif(tester, 'Simpan bonus (1)'), isFalse);
      expect(find.text('Bonus 1 peserta belum disimpan.'), findsOneWidget);
      expect(env.presensi(Kontrak.aksiKelolaPresensiBonus), isEmpty);
    });

    testWidgets('detak jam yang tidak mengubah apa pun tidak membangun ulang layar', (tester) async {
      final env = _belumDibuka(mulaiUji.add(const Duration(minutes: 10)));
      await env.pasang(tester);
      var dibangun = 0;
      debugOnRebuildDirtyWidget = (elemen, _) {
        if (elemen.widget is HalamanQrAbsen) dibangun++;
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      for (var i = 0; i < 5; i++) {
        await env.maju(tester, const Duration(seconds: 1));
      }
      debugOnRebuildDirtyWidget = null;
      expect(dibangun, 0);
    });
  });

  group('sesudah program berakhir (A-214)', () {
    final sesudah = DateTime.utc(2027, 6, 1, 5);

    testWidgets('absen yang tidak pernah dibuka tidak lagi disebut belum dibuka', (tester) async {
      final env = _belumDibuka(sesudah);
      await env.pasang(tester);
      expect(find.text('Absen ditutup'), findsOneWidget);
      expect(find.text('Program sudah berakhir.'), findsOneWidget);
      expect(find.text('Absen belum dibuka'), findsNothing);
    });

    LingkunganQrKhusus denganAbstrakMenunggu() => _belumDibuka(
      sesudah,
      abstrak: [buatAbstrak('uid-peserta-1'), buatAbstrak('uid-peserta-2', status: StatusAbstrak.diterima)],
      skor: [buatSkor('uid-peserta-1', 'Budi S.'), buatSkor('uid-peserta-2', 'Siti A.')],
    );
    const hanyaPanitia = 'Program sudah selesai, jadi hanya panitia yang bisa meninjaunya.';

    testWidgets('fasilitator: abstrak yang tertinggal hanya untuk dilihat, dengan sebabnya', (tester) async {
      final env = denganAbstrakMenunggu();
      await env.pasang(tester);
      expect(find.text('Program sudah berakhir. Layar ini hanya untuk dilihat.'), findsOneWidget);
      expect(find.text('1 abstrak menunggu, 1 sudah ditinjau.'), findsOneWidget);
      expect(find.text(hanyaPanitia), findsOneWidget);
      expect(find.textContaining('Terima (+'), findsNothing);
      expect(find.text('Tolak'), findsNothing);
    });

    testWidgets('fasilitator, tidak ada yang menunggu: tanpa kalimat itu', (tester) async {
      final env = _belumDibuka(sesudah);
      await env.pasang(tester);
      expect(find.text('Tidak ada abstrak menunggu'), findsOneWidget);
      expect(find.text(hanyaPanitia), findsNothing);
    });

    testWidgets('admin: abstrak yang tertinggal masih bisa ditinjau, kehadiran tetap hanya untuk dilihat', (tester) async {
      final env = denganAbstrakMenunggu();
      env.fungsi.atur(Kontrak.callableKelolaAbstrak, {'poin': 5}, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await env.pasang(tester, admin: true);
      expect(find.text('Program sudah berakhir. Yang masih bisa hanya meninjau abstrak.'), findsOneWidget);
      expect(find.text(hanyaPanitia), findsNothing);
      expect(find.text('Tolak'), findsOneWidget);
      expect(find.text('Tambah hadir manual'), findsNothing);
      expect(find.text('Buka absen'), findsNothing);
      await ketuk(tester, find.text('Terima (+5 poin)'));
      final p = env.fungsi.panggilanUntuk(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      expect(p.single.data['uid'], 'uid-peserta-1');
      expect(p.single.data['status'], 'diterima');
      expect(find.text('Abstrak Budi S. diterima (+5 poin).'), findsOneWidget);
    });
  });

  group('kode baru tidak bisa diambil selagi QR tampil (A-214)', () {
    // Jam server tes 01.10.10: daftar pertama memuat jendela 01.10 sampai 01.15, dan yang terakhir diterima sampai 01.17 (08.17 WIB).
    const putus =
        'Kode baru belum bisa diambil. ${GalatBimbel.pesanTakTerjangkau} QR dan kode di layar ini tetap berganti dan masih bisa dipakai sampai pukul 08.17 WIB. '
        'Daftar hadir mungkin belum terbaru.';

    testWidgets('sambungan putus: QR tetap tampil dengan batas berlakunya, lalu kartu galat, lalu pulih lewat Coba lagi', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, _galatJaringan);
      await env.maju(tester, const Duration(minutes: 3));
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('123 459'), findsOneWidget);
      expect(find.text(putus), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Kode berganti dalam 50 detik'), findsOneWidget);

      // 01.16.15: menit kode terakhir sudah lewat, tetapi server masih menerimanya.
      await env.maju(tester, const Duration(minutes: 3, seconds: 5));
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('123 461'), findsOneWidget);
      expect(find.text('Kode berikutnya belum tersedia.'), findsOneWidget);
      expect(find.textContaining('Kode berganti dalam'), findsNothing);
      expect(find.text(putus), findsOneWidget);

      // 01.17.15: tidak ada lagi kode yang berlaku. Berpindah tanpa sentuhan dan tanpa data baru.
      await env.maju(tester, const Duration(minutes: 1));
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Menyiapkan kode...'), findsNothing);
      expect(find.textContaining('Kode yang tampil'), findsNothing);
      expect(find.text('Kode belum bisa dimuat. ${GalatBimbel.pesanTakTerjangkau}'), findsOneWidget);

      env.programKode(absenSampai: selesaiUji);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.textContaining('belum bisa'), findsNothing);
      expect(find.text('Coba lagi'), findsNothing);
    });

    testWidgets('sambungan kembali: peringatannya hilang sendiri paling lama 8 detik kemudian', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, _galatJaringan);
      await env.maju(tester, const Duration(minutes: 3));
      expect(find.text(putus), findsOneWidget);
      env.programKode(absenSampai: selesaiUji);
      await env.maju(tester, const Duration(seconds: 8));
      await tester.pumpAndSettle();
      expect(find.textContaining('belum bisa'), findsNothing);
      expect(find.byType(KodeQr), findsOneWidget);
    });

    testWidgets('kembali ke tab tanpa sambungan: tetap dicoba lagi tiap 8 detik walau daftar kodenya masih baru', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, _galatJaringan);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(putus), findsOneWidget);
      expect(env.panggilanKode, 2);

      env.programKode(absenSampai: selesaiUji);
      await env.maju(tester, const Duration(seconds: 7));
      expect(env.panggilanKode, 2);
      await env.maju(tester, const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(env.panggilanKode, 3);
      expect(find.text(putus), findsNothing);
      // Daftarnya baru lagi: detak berikutnya tidak memanggil server.
      await env.maju(tester, const Duration(seconds: 10));
      expect(env.panggilanKode, 3);
    });

    testWidgets('absen berakhir lebih dulu daripada kode terakhir: yang disebut batas absennya', (tester) async {
      final env = LingkunganQrKhusus();
      final batas = DateTime.utc(2027, 3, 1, 1, 15, 30);
      env.isiDasar(pertemuan: [buatPertemuan(absenDibuka: true, absenSampai: batas, bukaKe: 1)]);
      env.isiPertemuanSaya('A_pu_1');
      env.programKode(absenSampai: batas);
      await env.pasang(tester);
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, _galatJaringan);
      await env.maju(tester, const Duration(minutes: 3));
      expect(find.textContaining('masih bisa dipakai sampai pukul 08.15 WIB.'), findsOneWidget);
    });

    testWidgets('ditolak server: alasannya tampil tanpa menjanjikan kode yang tampil masih berlaku', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, const GalatBimbel(kode: 'failed-precondition', pesan: 'Absen belum dibuka atau sudah ditutup.'));
      await env.maju(tester, const Duration(minutes: 3));
      expect(find.text('Kode baru belum bisa diambil. Absen belum dibuka atau sudah ditutup.'), findsOneWidget);
    });

    testWidgets('server sedang bermasalah: kode yang tampil masih berlaku, daftar hadir tidak diragukan', (tester) async {
      final env = _terbuka();
      await env.pasang(tester);
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, const GalatBimbel(kode: 'internal', pesan: 'Terjadi kesalahan di server. Coba lagi.'));
      await env.maju(tester, const Duration(minutes: 3));
      expect(
        find.text(
          'Kode baru belum bisa diambil. Terjadi kesalahan di server. Coba lagi. QR dan kode di layar ini tetap berganti dan masih bisa dipakai sampai pukul 08.17 WIB.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('tampilan biasa di laptop: peringatan terlihat tanpa menggulir dan QR tidak bergeser', (tester) async {
      final env = _terbuka();
      await env.pasang(tester, lebar: 1366, tinggi: 650);
      final qr = tester.getRect(find.byType(KodeQr));
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, _galatJaringan);
      await env.maju(tester, const Duration(minutes: 3));
      expect(tester.getRect(find.byType(KodeQr)), qr);
      expect(tester.getRect(find.ancestor(of: find.text(putus), matching: find.byType(Spanduk))).bottom, lessThan(650));
    });

    for (final (lebar, tinggi) in const [(390.0, 844.0), (360.0, 640.0)]) {
      testWidgets('ponsel ${lebar.toInt()}x${tinggi.toInt()}: tandanya ada di atas QR, karena kartu kendalinya di bawah layar', (tester) async {
        const tanda = 'Kode baru belum bisa diambil';
        final env = _terbuka();
        await env.pasang(tester, lebar: lebar, tinggi: tinggi);
        expect(find.text(tanda), findsNothing);
        env.fungsi.aturGalat(Kontrak.callableKodeAbsen, _galatJaringan);
        await env.maju(tester, const Duration(minutes: 3));
        expect(tester.getRect(find.text(tanda)).bottom, lessThan(tester.getRect(find.byType(KodeQr)).top));
        expect(find.text(putus), findsOneWidget, reason: 'penjelasan dan Coba lagi tetap di kartu kendali');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('mode layar bersama ikut memberi tahu, di dalam kartu kode', (tester) async {
      final env = _terbuka();
      await env.pasang(tester, lebar: 844, tinggi: 390);
      await ketuk(tester, find.text('Mode layar bersama'));
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, _galatJaringan);
      await env.maju(tester, const Duration(minutes: 3));
      expect(find.text(putus), findsOneWidget);
      expect(tester.getRect(find.byType(KodeQr)).bottom, lessThan(390), reason: 'QR tetap utuh di layar');
      expect(tester.getRect(find.text('123 459')).bottom, lessThan(390), reason: 'kode 6 digit tetap di layar');
      expect(tester.takeException(), isNull);
    });
  });

  group('QR memenuhi layar di mode layar bersama (A-214)', () {
    const kepala = 'Kelas A · Penalaran Umum';

    Future<LingkunganUji> bersama(WidgetTester tester, double lebar, double tinggi) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      final env = _terbuka();
      await env.pasang(tester, lebar: lebar, tinggi: tinggi);
      await ketuk(tester, find.text('Mode layar bersama'));
      return env;
    }

    // Laptop kecil dengan bilah browser, proyektor, laptop layar penuh, proyektor lama, dan layar besar.
    for (final (lebar, tinggi, terkecil) in const [(1366.0, 650.0, 520.0), (1280.0, 720.0, 520.0), (1366.0, 768.0, 600.0), (1024.0, 768.0, 600.0), (1920.0, 1080.0, 850.0)]) {
      testWidgets('${lebar.toInt()}x${tinggi.toInt()}: kode di samping QR, semuanya terlihat tanpa menggulir', (tester) async {
        await bersama(tester, lebar, tinggi);
        final qr = tester.getRect(find.byType(KodeQr));
        expect(qr.width, greaterThanOrEqualTo(terkecil));
        for (final f in [find.text(kepala), find.byType(KodeQr), find.text('123 456'), find.text('Kode berganti dalam 50 detik'), find.text('Kode berikutnya sudah siap.')]) {
          final r = tester.getRect(f);
          expect((Offset.zero & Size(lebar, tinggi)).expandToInclude(r), Offset.zero & Size(lebar, tinggi), reason: '$f di $r');
          if (f.evaluate().single.widget is Text && tester.widget<Text>(f).data != kepala) expect(r.left, greaterThan(qr.right), reason: '$f');
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('ponsel lanskap tidak berubah, ponsel dan tablet tegak memakai lebar layarnya', (tester) async {
      for (final (lebar, tinggi, sisi) in const [(844.0, 390.0, 260.0), (390.0, 844.0, 324.0), (360.0, 640.0, 294.0), (768.0, 1024.0, 480.0)]) {
        await bersama(tester, lebar, tinggi);
        expect(tester.getSize(find.byType(KodeQr)).width, sisi, reason: '${lebar}x$tinggi');
      }
    });

    testWidgets('jendela yang hampir persegi: kode dan hitung mundurnya tidak terdorong keluar layar', (tester) async {
      await bersama(tester, 800, 800);
      expect(tester.getSize(find.byType(KodeQr)).width, greaterThan(300));
      expect(tester.getRect(find.text('Kode berikutnya sudah siap.')).bottom, lessThan(800));
      expect(tester.getRect(find.text(kepala)).top, greaterThan(0));
    });

    testWidgets('tampilan biasa: ukuran QR tetap', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      for (final (lebar, tinggi, sisi) in const [(1366.0, 650.0, 294.0), (1280.0, 720.0, 364.0), (390.0, 844.0, 300.0)]) {
        final env = _terbuka();
        await env.pasang(tester, lebar: lebar, tinggi: tinggi);
        expect(tester.getSize(find.byType(KodeQr)).width, sisi, reason: '${lebar}x$tinggi');
      }
    });

    testWidgets('kode baru tidak bisa diambil: QR tidak bergeser, kode dan peringatannya terlihat tanpa menggulir', (tester) async {
      final env = await bersama(tester, 1366, 650);
      final qr = tester.getRect(find.byType(KodeQr));
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, _galatJaringan);
      await env.maju(tester, const Duration(minutes: 3));
      expect(tester.getRect(find.byType(KodeQr)), qr);
      final peringatan = find.ancestor(of: find.textContaining('masih bisa dipakai sampai pukul'), matching: find.byType(Spanduk));
      expect(tester.getRect(peringatan).left, greaterThan(qr.right));
      expect(tester.getRect(peringatan).bottom, lessThanOrEqualTo(qr.bottom));
      expect(tester.getRect(find.text('123 459')).top, greaterThanOrEqualTo(qr.top));
    });

    testWidgets('daftar kode sedang diambil lagi: kartunya tidak menyempit lalu melebar', (tester) async {
      final env = await bersama(tester, 1366, 650);
      final kartu = tester.getRect(find.byType(KartuKode));
      final jawab = env.fungsi.tahan(Kontrak.callableKodeAbsen);
      await env.maju(tester, const Duration(minutes: 8));
      expect(find.text('Menyiapkan kode...'), findsOneWidget);
      expect(tester.getRect(find.byType(KartuKode)), kartu);
      jawab.complete(jawabanKode(sekarangMs: env.jam.ms, absenSampaiMs: selesaiUji.millisecondsSinceEpoch));
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsOneWidget);
      expect(tester.getRect(find.byType(KartuKode)), kartu);
    });
  });

  group('Simpan bonus dengan isian yang salah di luar layar (A-214)', () {
    const salah = 'Isi 0 sampai 5';

    /// 30 orang hadir; "Peserta 29" yang terbaru, jadi paling atas.
    LingkunganQrKhusus tigaPuluh() {
      final env = _terbuka();
      env.isiPertemuanSaya(
        'A_pu_1',
        absen: [for (var i = 0; i < 30; i++) buatAbsen('uid-peserta-$i', waktu: mulaiUji.add(Duration(seconds: 10 * i)))],
        skor: [for (var i = 0; i < 30; i++) buatSkor('uid-peserta-$i', 'Peserta $i')],
      );
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'diperbarui': 2}, aksi: Kontrak.aksiKelolaPresensiBonus);
      return env;
    }

    Finder baris(int i) => find.ancestor(of: find.text('Peserta $i'), matching: find.byType(Card)).first;
    Finder kolom(int i) => find.descendant(of: baris(i), matching: find.byType(TextField));

    /// Kolom bonus Peserta [i] terlihat utuh di antara bilah atas dan bilah Simpan bonus.
    void terlihat(WidgetTester tester, int i) {
      final r = tester.getRect(kolom(i));
      expect(r.top, greaterThan(tester.getRect(find.byType(AppBar)).bottom), reason: '$r');
      expect(r.bottom, lessThan(tester.getRect(find.byType(BilahAksi)).top), reason: '$r');
    }

    testWidgets('halaman bergulir ke barisnya, kolomnya berfokus, dan pesannya menyebut namanya', (tester) async {
      final env = tigaPuluh();
      await env.pasang(tester);
      await isiTeks(tester, kolom(29), '-1');
      expect(find.text(salah), findsNothing, reason: 'baris tidak bergeser selagi mengetik');
      await isiTeks(tester, kolom(0), '3');
      expect(tester.getRect(baris(29)).bottom, lessThan(0), reason: 'baris yang salah di luar layar');

      await ketuk(tester, find.text('Simpan bonus (2)'));
      terlihat(tester, 29);
      expect(tester.widget<TextField>(kolom(29)).focusNode!.hasFocus, isTrue);
      expect(find.descendant(of: baris(29), matching: find.text(salah)), findsOneWidget);
      expect(find.text(salah), findsOneWidget, reason: 'hanya di kolom yang salah');
      expect(find.text('Bonus Peserta 29 harus bilangan bulat 0 sampai 5. Belum ada bonus yang disimpan.'), findsOneWidget);
      expect(env.presensi(Kontrak.aksiKelolaPresensiBonus), isEmpty);

      await isiTeks(tester, kolom(29), '4');
      expect(find.text(salah), findsNothing);
      expect(find.textContaining('Belum ada bonus yang disimpan.'), findsNothing);
      await ketuk(tester, find.text('Simpan bonus (2)'));
      expect(env.presensi(Kontrak.aksiKelolaPresensiBonus).single.data['daftar'], [
        {'uid': 'uid-peserta-29', 'bonus': 4},
        {'uid': 'uid-peserta-0', 'bonus': 3},
      ]);
    });

    testWidgets('baris yang salah tersembunyi oleh pencarian: pencariannya dikosongkan dan barisnya terlihat', (tester) async {
      final env = tigaPuluh();
      await env.pasang(tester);
      await isiTeks(tester, kolom(12), '');
      await isiTeks(tester, find.widgetWithText(TextField, 'Cari nama peserta'), 'peserta 29');
      expect(find.text('Peserta 12'), findsNothing);

      await ketuk(tester, find.text('Simpan bonus (1)'));
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Cari nama peserta')).controller!.text, isEmpty);
      terlihat(tester, 12);
      expect(tester.widget<TextField>(kolom(12)).focusNode!.hasFocus, isTrue);
      expect(env.presensi(Kontrak.aksiKelolaPresensiBonus), isEmpty);
    });

    testWidgets('layar kecil dengan teks besar: tulisan di kolomnya tidak terpotong', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      final env = tigaPuluh();
      await env.pasang(tester, lebar: 360, tinggi: 640, skala: 2);
      await isiTeks(tester, kolom(29), '9');
      await ketuk(tester, find.text('Simpan bonus (1)'));
      expect(paragraf(tester, find.text(salah)).didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    });
  });

  group('program yang tidak bisa dibaca (A-214)', () {
    const izin = GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
    const tidakAda = GalatBimbel(kode: 'not-found', pesan: 'Data tidak ditemukan.');

    for (final (nama, kunci, galat) in [
      ('program ditolak', KunciRepo.program(idProgramContoh), izin),
      ('program tidak ada', KunciRepo.program(idProgramContoh), tidakAda),
      ('pertemuan ditolak', KunciRepo.pertemuan(idProgramContoh), izin),
    ]) {
      testWidgets('$nama: keterangan yang sama dengan halaman pertemuan, tanpa Coba lagi', (tester) async {
        final env = _terbuka();
        env.repo.gagal(kunci, galat);
        await env.pasang(tester);
        expect(find.text('Program belum bisa dibuka'), findsOneWidget);
        expect(find.text('Program ini sedang disiapkan atau sudah dihapus panitia. Coba lagi nanti.'), findsOneWidget);
        expect(find.text('Coba lagi'), findsNothing);
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.byType(KodeQr), findsNothing);
      });
    }
  });
}
