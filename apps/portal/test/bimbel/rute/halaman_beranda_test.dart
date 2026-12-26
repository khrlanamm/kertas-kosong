import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Pendaftar, Pengguna, Peran, StatusPendaftar;
import 'package:portal/halaman/bimbel/beranda/halaman_beranda.dart';
import 'package:portal/halaman/bimbel/fasilitator/beranda_fasilitator.dart';
import 'package:portal/halaman/bimbel/konsultasi/kartu_konsultasi.dart';
import 'package:portal/halaman/bimbel/peserta/beranda_peserta.dart';
import 'package:portal/halaman/bimbel/tentor/beranda_tentor.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../daftar/bantu_daftar.dart' show pendaftarStatus, programDaftar, seminarDaftar, siapkanLokal, waktuBuka;
import 'bantu_rute.dart';
import '../bantu/bantu_telusur.dart';

GoRouter _router() => GoRouter(
  initialLocation: '/beranda',
  routes: [
    GoRoute(path: '/beranda', builder: (context, state) => const Scaffold(body: HalamanBeranda())),
    for (final p in ['/daftar', '/peringkat', '/perpustakaan', '/konsultasi', '/admin/program', '/program/:id', '/program/:id/daftar/:peran'])
      GoRoute(path: p, builder: (context, state) => Scaffold(appBar: AppBar(leading: const BackButton()), body: Center(child: Text('tujuan ${state.uri.path}')))),
  ],
);

class _Hasil {
  _Hasil(this.router, this.repo, this.fungsi);

  final GoRouter router;
  final FakeRepoBimbel repo;
  final FakeFungsiBimbel fungsi;
}

/// Pasang beranda. [isiKeanggotaan] false membiarkan keanggotaan belum terisi (keadaan memuat). Beranda peran sungguhan
/// memuat banyak sumber (pertemuan, skor, absen, dan seterusnya): yang belum diatur tes diisi kosong lewat [isiKosongAnggota],
/// kecuali slot staf, yang sengaja dibiarkan memuat bila [slot] null (tes keadaan memuat penempatan). [isiRepo] mengisi sumber lain
/// lebih dulu, mis. dokumen pendaftar sendiri.
Future<_Hasil> _pasang(
  WidgetTester tester, {
  Keanggotaan? anggota,
  ProgramBimbel? program,
  bool programKosong = false,
  List<Slot>? slot,
  bool admin = false,
  bool isiKeanggotaan = true,
  DateTime? waktu,
  FakeFungsiBimbel? fungsi,
  FakeRepoBimbel? repoLain,
  List<ProgramBimbel>? terbit,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  List<Pendaftar> pendaftaranKabar = const [],
  void Function(FakeRepoBimbel repo)? isiRepo,
}) async {
  final uid = anggota?.uid ?? (admin ? uidAdminContoh : uidPesertaContoh);
  final repo = repoLain ?? FakeRepoBimbel();
  addTearDown(repo.tutup);
  isiRepo?.call(repo);
  if (isiKeanggotaan && repoLain == null) repo.isiKeanggotaan(uid, anggota);
  if (anggota != null && repoLain == null) {
    if (program != null || programKosong) repo.isiProgram(anggota.programId, programKosong ? null : program);
    if (slot != null) repo.isiSlot(anggota.programId, slot);
  }
  if (anggota != null) isiKosongAnggota(repo, anggota, slot: anggota.peran == PeranProgram.peserta);
  if (terbit != null) repo.isiProgramTerbit(terbit);
  final f = fungsi ?? FakeFungsiBimbel();
  final router = _router();
  await pasangRouter(
    tester,
    router,
    [
      ...overrideBimbel(repo: repo, fungsi: f, uid: uid, sekarang: waktu ?? waktuAktif, pendaftaranKabar: pendaftaranKabar),
      penggunaPalsu(penggunaContoh(admin: admin, uid: uid)),
    ],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
  );
  return _Hasil(router, repo, f);
}

Keanggotaan _pesertaTanpaKelas() => anggotaDiterima(PeranProgram.peserta, tanpaKelas: true);

/// Dokumen pendaftar milik akun uji di program contoh, dengan [catatan] panitia.
void Function(FakeRepoBimbel repo) _catatan(String catatan, {String uid = uidPesertaContoh, String status = 'menunggu', String peran = 'peserta'}) =>
    (repo) => repo.isiPendaftarSaya(idProgramContoh, uid, pendaftarStatus(status, peran: peran, catatan: catatan));

const String _catatanPanjang =
    'Halo Rani, rapor semester 5 yang kamu unggah belum terbaca karena fotonya buram dan sebagian halamannya terpotong. '
    'Unggah ulang lewat Ubah data sebelum pendaftaran ditutup, lalu kabari panitia lewat WhatsApp supaya segera kami periksa.';

/// Tombol (apa pun jenisnya) yang bertuliskan [teks]. `find.widgetWithText` mencocokkan tipe persis, jadi dipakai predikat.
Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

void main() {
  group('seminar di beranda anggota', () {
    setUpAll(siapkanLokal);

    for (final peran in PeranProgram.values) {
      for (final (lebar, skala) in [(360.0, 2.0), (1280.0, 1.0)]) {
        testWidgets('${peran.name} ${lebar.toInt()} skala $skala: seminar yang pendaftarannya dibuka tampil', (tester) async {
          await _pasang(
            tester,
            anggota: anggotaDiterima(peran),
            program: programContoh(),
            slot: const [],
            terbit: [seminarDaftar()],
            waktu: waktuBuka,
            lebar: lebar,
            tinggi: 2400,
            skala: skala,
          );
          await tester.scrollUntilVisible(find.text('Seminar Contoh'), 300, scrollable: find.byType(Scrollable).first);
          expect(find.text('Seminar Contoh'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('Konsultasi Jurusan peserta seminar (A-179)', () {
    setUpAll(siapkanLokal);

    Pendaftar daftar(String pid, StatusPendaftar status) => Pendaftar(
      uid: uidPesertaContoh,
      programId: pid,
      email: 'rani@contoh.id',
      status: status,
      data: const Pengguna(uid: uidPesertaContoh, nama: 'Rani Contoh', email: 'rani@contoh.id', peran: Peran.siswa),
    );

    testWidgets('diterima di seminar yang membukanya: tombol Konsultasi Jurusan di kartu Seminar membuka /konsultasi', (tester) async {
      final seminar = seminarDaftar(timpa: {'konsultasi': true});
      final h = await _pasang(tester, terbit: [seminar], waktu: waktuBuka, tinggi: 2400, pendaftaranKabar: [daftar(seminar.id, StatusPendaftar.diterima)]);
      expect(find.text('Belum terdaftar'), findsOneWidget);
      final tombol = find.byKey(ValueKey('konsultasi-${seminar.id}'));
      expect(tombol, findsOneWidget);
      await tester.ensureVisible(tombol);
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, '/konsultasi');
    });

    for (final (nama, konsultasi, status) in [
      ('masih menunggu', true, StatusPendaftar.menunggu),
      ('ditolak', true, StatusPendaftar.ditolak),
      ('seminar belum membukanya', false, StatusPendaftar.diterima),
    ]) {
      testWidgets('$nama: tanpa tombol Konsultasi Jurusan', (tester) async {
        final seminar = seminarDaftar(timpa: {'konsultasi': konsultasi});
        await _pasang(tester, terbit: [seminar], waktu: waktuBuka, tinggi: 2400, pendaftaranKabar: [daftar(seminar.id, status)]);
        expect(find.text('Seminar Contoh'), findsOneWidget);
        expect(find.byKey(ValueKey('konsultasi-${seminar.id}')), findsNothing);
        expect(find.text('Konsultasi Jurusan'), findsNothing);
      });
    }
  });

  group('keadaan data', () {
    testWidgets('memuat: pesan memuat', (tester) async {
      await _pasang(tester, isiKeanggotaan: false, tunggu: false);
      expect(find.text('Memuat berandamu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keanggotaan sudah ada tetapi program masih memuat: tetap memuat', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.peserta), tunggu: false);
      expect(find.text('Memuat berandamu'), findsOneWidget);
    });

    testWidgets('galat: pesan Indonesia dan Coba lagi memuat ulang', (tester) async {
      final repo = FakeRepoBimbel()..gagal(KunciRepo.keanggotaan(uidPesertaContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      final h = await _pasang(tester, repoLain: repo);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      // Setelah koneksi pulih, "Coba lagi" memuat ulang dari awal.
      h.repo
        ..isiKeanggotaan(uidPesertaContoh, null)
        ..isiProgramTerbit([]);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
      expect(find.text('Belum terdaftar'), findsOneWidget);
    });

    testWidgets('galat membaca program: pesan dan Coba lagi', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPesertaContoh, anggotaDiterima(PeranProgram.peserta))
        ..gagal(KunciRepo.program(idProgramContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      final h = await _pasang(tester, repoLain: repo, anggota: anggotaDiterima(PeranProgram.peserta));
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      h.repo.isiProgram(idProgramContoh, programContoh());
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
      expect(find.byType(BerandaPeserta), findsOneWidget);
    });
  });

  group('tanpa konteks', () {
    testWidgets('bukan anggota: kartu Belum terdaftar dengan tombol ke /daftar', (tester) async {
      final h = await _pasang(tester);
      expect(find.text('Belum terdaftar'), findsOneWidget);
      await tester.tap(_tombol('Lihat program'));
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, '/daftar');
    });
  });

  group('menunggu', () {
    testWidgets('kartu memuat nama program, peran, dan dua tombol', (tester) async {
      await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.tentor), program: programContoh());
      expect(find.text('Pendaftaranmu sedang ditinjau panitia'), findsOneWidget);
      expect(find.textContaining('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
      expect(find.textContaining('Peran: Tentor'), findsOneWidget);
      expect(_tombol('Lihat program'), findsOneWidget);
      expect(_tombol('Batalkan pendaftaran'), findsOneWidget);
    });

    testWidgets('Lihat program membuka halaman program', (tester) async {
      final h = await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programContoh());
      await tester.tap(_tombol('Lihat program'));
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, '/program/$idProgramContoh');
    });

    testWidgets('program tidak terbaca: dijelaskan belum bisa dibuka, bukan sedang ditinjau', (tester) async {
      final h = await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), programKosong: true);
      expect(find.text('Program belum bisa dibuka'), findsOneWidget);
      expect(find.text('Pendaftaranmu sedang ditinjau panitia'), findsNothing);
      expect(find.text('Batalkan pendaftaran'), findsNothing);
      await tester.tap(_tombol('Daftar program baru'));
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, '/daftar');
    });

    // Server menolak batal di program yang tidak aktif, dan panitia tidak bisa lagi memutuskannya.
    for (final (nama, program, waktu) in [
      ('lewat batas berakhir', programContoh(), waktuSesudahBerakhir),
      ('status selesai', programContoh(nama: 'tampilNama lengkap dan rekaman diturunkan'), waktuAktif),
    ]) {
      testWidgets('program selesai sebelum diputuskan ($nama): dijelaskan, dengan satu tombol ke pendaftaran program baru', (tester) async {
        final h = await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: program, waktu: waktu);
        expect(find.text('Program sudah selesai'), findsOneWidget);
        expect(
          find.text(
            'Pendaftaranmu di Bimbel UTBK Angkatan Contoh belum sempat diputuskan panitia sampai program berakhir. '
            'Kamu bisa mendaftar di program berikutnya.',
          ),
          findsOneWidget,
        );
        expect(find.text('Pendaftaranmu sedang ditinjau panitia'), findsNothing);
        for (final teks in ['Batalkan pendaftaran', 'Lihat peringkat', 'Buka perpustakaan', 'Konsultasi jurusan', 'Lihat program']) {
          expect(find.text(teks), findsNothing, reason: teks);
        }
        await tester.tap(_tombol('Daftar program baru'));
        await tester.pumpAndSettle();
        expect(h.router.state.uri.path, '/daftar');
      });
    }

    testWidgets('Batalkan pendaftaran: konfirmasi lalu memanggil batalDaftarProgram', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableBatalDaftarProgram, {'dibatalkan': true});
      await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programContoh(), fungsi: fungsi);
      await tester.tap(_tombol('Batalkan pendaftaran'));
      await tester.pumpAndSettle();
      expect(find.text('Batalkan pendaftaran?'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableBatalDaftarProgram), isEmpty);
      await tester.tap(find.text('Ya, batalkan'));
      await tester.pumpAndSettle();
      final panggilan = fungsi.panggilanUntuk(Kontrak.callableBatalDaftarProgram);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data['programId'], idProgramContoh);
      expect(fungsi.kunciPanggilan, [Kontrak.callableBatalDaftarProgram], reason: 'hanya batal daftar; keluarProgram tidak ikut terpanggil');
      expect(find.text('Pendaftaran dibatalkan.'), findsOneWidget);
    });

    testWidgets('membatalkan konfirmasi: tidak memanggil fungsi', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programContoh(), fungsi: fungsi);
      await tester.tap(_tombol('Batalkan pendaftaran'));
      await tester.pumpAndSettle();
      // Bukan "Batal", yang bersebelahan dengan "batalkan" terbaca sama.
      expect(find.text('Batal'), findsNothing);
      await tester.tap(find.text('Tidak'));
      await tester.pumpAndSettle();
      expect(fungsi.kunciPanggilan, isEmpty);
      expect(find.text('Pendaftaranmu sedang ditinjau panitia'), findsOneWidget);
    });

    for (final (nama, waktu, akhir) in [
      ('selama dibuka: sampai kapan bisa mendaftar lagi', waktuBuka, 'Kamu bisa mendaftar lagi sampai 20 Feb 2027, 23.59 WIB.'),
      ('sesudah ditutup: tidak bisa mendaftar lagi', waktuAktif, 'Pendaftaran sudah ditutup, jadi kamu tidak bisa mendaftar lagi di program ini.'),
    ]) {
      testWidgets('isi dialog $nama', (tester) async {
        await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programDaftar(), waktu: waktu);
        await tester.tap(_tombol('Batalkan pendaftaran'));
        await tester.pumpAndSettle();
        expect(find.text('Pendaftaranmu beserta jawaban dan berkas yang sudah kamu kirim akan dihapus. $akhir'), findsOneWidget);
      });
    }

    testWidgets('selama diproses: tombol dinonaktifkan dan tidak bisa dipanggil dua kali', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableBatalDaftarProgram);
      await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programContoh(), fungsi: fungsi);
      await tester.tap(_tombol('Batalkan pendaftaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, batalkan'));
      await tester.pump();
      expect(tester.widget<ButtonStyleButton>(_tombol('Membatalkan...')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(_tombol('Lihat program')).onPressed, isNull);
      tahan.complete({'dibatalkan': true});
      await tester.pumpAndSettle();
      expect(fungsi.panggilanUntuk(Kontrak.callableBatalDaftarProgram), hasLength(1));
      expect(tester.widget<ButtonStyleButton>(_tombol('Batalkan pendaftaran')).onPressed, isNotNull);
    });

    testWidgets('galat server: pesan Indonesia tampil dan tombol aktif lagi', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableBatalDaftarProgram, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programContoh(), fungsi: fungsi);
      await tester.tap(_tombol('Batalkan pendaftaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, batalkan'));
      await tester.pumpAndSettle();
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_tombol('Batalkan pendaftaran')).onPressed, isNotNull);
    });

    testWidgets('server tidak membatalkan (sudah diproses): pesan galat', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableBatalDaftarProgram, {'dibatalkan': false});
      await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programContoh(), fungsi: fungsi);
      await tester.tap(_tombol('Batalkan pendaftaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, batalkan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('tidak bisa dibatalkan lagi'), findsOneWidget);
    });

    testWidgets('setelah berhasil, keanggotaan hilang dan beranda berubah ke Belum terdaftar', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableBatalDaftarProgram, {'dibatalkan': true});
      final h = await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programContoh(), fungsi: fungsi);
      await tester.tap(_tombol('Batalkan pendaftaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, batalkan'));
      h.repo.isiKeanggotaan(uidPesertaContoh, null);
      await tester.pumpAndSettle();
      expect(find.text('Belum terdaftar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // Server menghapus keanggotaan lebih dulu, baru membersihkan berkas dan menjawab: kartunya selalu sudah berganti saat itu.
    for (final (nama, jawab, pesan) in <(String, void Function(Completer<Map<String, Object?>>), String)>[
      ('berhasil', (c) => c.complete({'dibatalkan': true}), 'Pendaftaran dibatalkan.'),
      ('sudah diproses', (c) => c.complete({'dibatalkan': false}), 'Pendaftaranmu sudah diproses panitia, jadi tidak bisa dibatalkan lagi.'),
      ('galat', (c) => c.completeError(const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau)), GalatBimbel.pesanTakTerjangkau),
    ]) {
      testWidgets('keanggotaan hilang sebelum server menjawab ($nama): pesannya tetap tampil', (tester) async {
        final fungsi = FakeFungsiBimbel();
        final tahan = fungsi.tahan(Kontrak.callableBatalDaftarProgram);
        final h = await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programContoh(), fungsi: fungsi);
        await tester.tap(_tombol('Batalkan pendaftaran'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ya, batalkan'));
        await tester.pump();
        h.repo.isiKeanggotaan(uidPesertaContoh, null);
        await tester.pumpAndSettle();
        expect(find.text('Belum terdaftar'), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        jawab(tahan);
        await tester.pumpAndSettle();
        expect(find.text('Belum terdaftar'), findsOneWidget);
        expect(find.text(pesan), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('catatan panitia', () {
    setUpAll(siapkanLokal);

    testWidgets('menunggu selama pendaftaran dibuka: catatan tampil, tombol utamanya Ubah data ke formulir perannya', (tester) async {
      final h = await _pasang(
        tester,
        anggota: anggotaMenunggu(PeranProgram.tentor),
        program: programDaftar(),
        waktu: waktuBuka,
        isiRepo: _catatan('Lengkapi rapor ya.', peran: 'tentor'),
      );
      expect(find.text('Catatan panitia'), findsOneWidget);
      expect(find.text('Lengkapi rapor ya.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Ubah data'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Lihat program'), findsOneWidget);
      expect(_tombol('Batalkan pendaftaran'), findsOneWidget);
      await tester.ensureVisible(_tombol('Ubah data'));
      await tester.tap(_tombol('Ubah data'));
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, '/program/$idProgramContoh/daftar/tentor');
    });

    testWidgets('kuota penuh: yang sudah mendaftar tetap bisa mengubah datanya', (tester) async {
      final penuh = programDaftar(timpa: {'jumlahPendaftar': 200});
      await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: penuh, waktu: waktuBuka, isiRepo: _catatan('Lengkapi rapor ya.'));
      expect(find.text('Lengkapi rapor ya.'), findsOneWidget);
      expect(_tombol('Ubah data'), findsOneWidget);
    });

    testWidgets('sesudah pendaftaran ditutup: catatan tetap tampil, tanpa Ubah data', (tester) async {
      await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programDaftar(), isiRepo: _catatan('Lengkapi rapor ya.'));
      expect(find.text('Lengkapi rapor ya.'), findsOneWidget);
      expect(find.text('Ubah data'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Lihat program'), findsOneWidget);
    });

    for (final (nama, isiRepo) in <(String, void Function(FakeRepoBimbel)?)>[
      ('tanpa catatan', _catatan('')),
      ('catatan hanya spasi', _catatan('  ')),
      ('pendaftaran belum terbaca', null),
      ('galat membaca pendaftaran', (repo) => repo.gagal(KunciRepo.pendaftarSaya(idProgramContoh, uidPesertaContoh), const GalatBimbel(kode: 'unavailable', pesan: 'x'))),
    ]) {
      testWidgets('$nama: kartunya sama seperti biasa', (tester) async {
        await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.peserta), program: programDaftar(), waktu: waktuBuka, isiRepo: isiRepo);
        expect(find.text('Pendaftaranmu sedang ditinjau panitia'), findsOneWidget);
        expect(find.text('Catatan panitia'), findsNothing);
        expect(find.text('Ubah data'), findsNothing);
        expect(find.widgetWithText(FilledButton, 'Lihat program'), findsOneWidget);
      });
    }

    testWidgets('diterima tanpa kelas: catatan tampil', (tester) async {
      await _pasang(tester, anggota: _pesertaTanpaKelas(), program: programContoh(), isiRepo: _catatan('Selamat bergabung.', status: 'diterima'));
      expect(find.text('Kamu diterima!'), findsOneWidget);
      expect(find.text('Catatan panitia'), findsOneWidget);
      expect(find.text('Selamat bergabung.'), findsOneWidget);
    });

    testWidgets('diterima tanpa penempatan: catatan tampil', (tester) async {
      await _pasang(
        tester,
        anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh),
        program: programContoh(),
        slot: const [],
        isiRepo: _catatan('Hubungi koordinator.', uid: uidTentorContoh, status: 'diterima', peran: 'tentor'),
      );
      expect(find.text('Kamu diterima sebagai tentor'), findsOneWidget);
      expect(find.text('Hubungi koordinator.'), findsOneWidget);
    });
  });

  group('program selesai', () {
    testWidgets('lewat batas berakhir menurut jam server', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.peserta), program: programContoh(), waktu: waktuSesudahBerakhir);
      expect(find.text('Program sudah selesai'), findsOneWidget);
      expect(find.textContaining('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
    });

    testWidgets('status selesai walau belum lewat batas', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.peserta), program: programContoh(nama: 'tampilNama lengkap dan rekaman diturunkan'));
      expect(find.text('Program sudah selesai'), findsOneWidget);
    });

    testWidgets('masih berjalan menurut jam server: bukan kartu selesai', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.peserta), program: programContoh());
      expect(find.text('Program sudah selesai'), findsNothing);
      expect(find.byType(BerandaPeserta), findsOneWidget);
    });

    testWidgets('tautan: peringkat, perpustakaan, daftar program baru', (tester) async {
      final h = await _pasang(tester, anggota: anggotaDiterima(PeranProgram.peserta), program: programContoh(), waktu: waktuSesudahBerakhir);
      for (final (tombol, jalur) in [('Lihat peringkat', '/peringkat'), ('Buka perpustakaan', '/perpustakaan'), ('Daftar program baru', '/daftar')]) {
        await tester.tap(_tombol(tombol));
        await tester.pumpAndSettle();
        expect(h.router.state.uri.path, jalur, reason: tombol);
        h.router.go('/beranda');
        await tester.pumpAndSettle();
      }
    });

    testWidgets('berlaku juga untuk staf', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh), program: programContoh(), waktu: waktuSesudahBerakhir);
      expect(find.text('Program sudah selesai'), findsOneWidget);
    });

    testWidgets('Konsultasi Jurusan dibuka: tombol Konsultasi jurusan membuka /konsultasi', (tester) async {
      final h = await _pasang(tester, anggota: anggotaDiterima(PeranProgram.peserta), program: programContohKonsultasi(), waktu: waktuSesudahBerakhir);
      expect(find.text('Program sudah selesai'), findsOneWidget);
      await tester.tap(_tombol('Konsultasi jurusan'));
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, '/konsultasi');
    });

    testWidgets('Konsultasi Jurusan belum dibuka: tanpa tombol Konsultasi jurusan', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.fasilitator, uid: uidFasilitatorContoh), program: programContoh(), waktu: waktuSesudahBerakhir);
      expect(find.text('Program sudah selesai'), findsOneWidget);
      expect(find.text('Konsultasi jurusan'), findsNothing);
    });
  });

  group('diterima tetapi belum ditempatkan', () {
    // Kabar baiknya lebih dulu, dengan nama program, peran, dan jalan ke panduan di halaman program.
    for (final (nama, anggota, judul, pesan, peran) in [
      (
        'peserta tanpa kelas',
        _pesertaTanpaKelas(),
        'Kamu diterima!',
        'Panitia sedang membagi kelas. Kelasmu muncul di sini.',
        'Peserta',
      ),
      (
        'tentor tanpa slot',
        anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh),
        'Kamu diterima sebagai tentor',
        'Panitia sedang mengatur penempatan kelas dan mapel. Jadwalmu muncul di sini setelah ditempatkan.',
        'Tentor',
      ),
      (
        'fasilitator tanpa slot',
        anggotaDiterima(PeranProgram.fasilitator, uid: uidFasilitatorContoh),
        'Kamu diterima sebagai fasilitator',
        'Panitia sedang mengatur penempatan kelas dan mapel. Jadwalmu muncul di sini setelah ditempatkan.',
        'Fasilitator',
      ),
    ]) {
      testWidgets(nama, (tester) async {
        final h = await _pasang(tester, anggota: anggota, program: programContoh(), slot: const []);
        expect(find.text(judul), findsOneWidget);
        expect(find.text(pesan), findsOneWidget);
        expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
        expect(find.text('Peran: $peran'), findsOneWidget);
        await tester.tap(_tombol('Lihat program dan panduan'));
        await tester.pumpAndSettle();
        expect(h.router.state.uri.path, '/program/$idProgramContoh');
        // Dibuka di atas beranda, jadi tombol kembali membawa ke sini lagi.
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text(judul), findsOneWidget);
      });
    }

    testWidgets('peran tanpa panduan: tombolnya tidak menjanjikan panduan', (tester) async {
      final k = kasusSah('program').first;
      final program = ProgramBimbel.dariMap(k.id, {
        ...k.data,
        'panduan': {...k.data['panduan']! as Map, 'peserta': ''},
      });
      await _pasang(tester, anggota: _pesertaTanpaKelas(), program: program);
      expect(_tombol('Lihat program'), findsOneWidget);
      expect(find.text('Lihat program dan panduan'), findsNothing);
    });

    for (final aktif in [true, false]) {
      testWidgets('tombol pesan penerimaan ${aktif ? 'tampil bila pesannya aktif' : 'tidak tampil tanpa pesan aktif'}', (tester) async {
        await _pasang(
          tester,
          anggota: _pesertaTanpaKelas(),
          program: programContoh(),
          pendaftaranKabar: [
            Pendaftar(
              uid: uidPesertaContoh,
              programId: idProgramContoh,
              email: 'rani@contoh.id',
              status: StatusPendaftar.diterima,
              data: const Pengguna(uid: uidPesertaContoh, nama: 'Rani Contoh', email: 'rani@contoh.id', peran: Peran.siswa),
            ),
          ],
          isiRepo: (repo) => repo
            ..isiProgramTerbit([programContoh()])
            ..isiKabarUmum(const [])
            ..isiBacaanKabar(uidPesertaContoh, null)
            ..isiJawabanSaya(idProgramContoh, uidPesertaContoh, const [])
            ..isiKabarProgram(idProgramContoh, [
              if (aktif)
                Kabar(
                  id: 'penerimaan-peserta',
                  programId: idProgramContoh,
                  judul: 'Selamat, kamu diterima',
                  jenis: JenisKabar.formulir,
                  status: StatusKabar.terbit,
                  popup: true,
                  mulai: DateTime.utc(2027, 3, 1),
                  sumber: Kontrak.sumberKabarPenerimaan,
                  sasaran: const SasaranKabar(peran: ['peserta']),
                  formulir: const FormulirKabar(labelKonfirmasi: 'Sudah bergabung'),
                ),
            ]),
        );
        expect(find.byKey(const ValueKey('pesan-penerimaan-$idProgramContoh')), aktif ? findsOneWidget : findsNothing);
        expect(find.text('Tanggapi pesan penerimaan'), aktif ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('slot milik orang lain tidak dihitung', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.tentor, uid: 'uid-tentor-lain'), program: programContoh(), slot: [slotContoh(nama: 'slot lengkap')]);
      expect(find.text('Kamu diterima sebagai tentor'), findsOneWidget);
    });

    testWidgets('slot masih memuat: pesan memuat', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh), program: programContoh(), tunggu: false);
      expect(find.text('Memuat penempatanmu'), findsOneWidget);
    });

    testWidgets('galat membaca slot: pesan dan Coba lagi', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidTentorContoh, anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh))
        ..isiProgram(idProgramContoh, programContoh())
        ..gagal(KunciRepo.slot(idProgramContoh), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      final h = await _pasang(tester, repoLain: repo, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh));
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      h.repo.isiSlot(idProgramContoh, [slotContoh(nama: 'slot lengkap')]);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsNothing);
      expect(find.byType(BerandaTentor), findsOneWidget);
    });

    testWidgets('program tidak terbaca bagi anggota diterima', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.peserta), programKosong: true);
      expect(find.text('Program belum bisa dibuka'), findsOneWidget);
    });
  });

  group('beranda sesuai peran', () {
    testWidgets('peserta berkelas', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.peserta), program: programContoh());
      expect(find.byType(BerandaPeserta), findsOneWidget);
      expect(find.byType(BerandaTentor), findsNothing);
      expect(find.byType(BerandaFasilitator), findsNothing);
    });

    testWidgets('tentor dengan slot', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh), program: programContoh(), slot: [slotContoh(nama: 'slot lengkap')]);
      expect(find.byType(BerandaTentor), findsOneWidget);
      expect(find.byType(BerandaPeserta), findsNothing);
      expect(find.byType(BerandaFasilitator), findsNothing);
    });

    testWidgets('fasilitator dengan slot', (tester) async {
      await _pasang(tester, anggota: anggotaDiterima(PeranProgram.fasilitator, uid: uidFasilitatorContoh), program: programContoh(), slot: [slotContoh(nama: 'slot lengkap')]);
      expect(find.byType(BerandaFasilitator), findsOneWidget);
      expect(find.byType(BerandaPeserta), findsNothing);
      expect(find.byType(BerandaTentor), findsNothing);
    });

    // Kartu Konsultasi Jurusan hanya bila program membukanya, untuk ketiga peran.
    for (final (nama, anggota) in [
      ('peserta', anggotaDiterima(PeranProgram.peserta)),
      ('tentor', anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh)),
      ('fasilitator', anggotaDiterima(PeranProgram.fasilitator, uid: uidFasilitatorContoh)),
    ]) {
      for (final buka in [true, false]) {
        testWidgets('$nama: kartu Konsultasi Jurusan ${buka ? 'tampil' : 'tidak tampil'} bila fitur ${buka ? 'dibuka' : 'belum dibuka'}', (tester) async {
          await _pasang(tester, anggota: anggota, program: programContohKonsultasi(konsultasi: buka), slot: [slotContoh(nama: 'slot lengkap')], lebar: 1280, tinggi: 4000);
          expect(find.byType(KartuKonsultasi), buka ? findsOneWidget : findsNothing);
          expect(find.text('Konsultasi Jurusan'), buka ? findsOneWidget : findsNothing);
        });
      }
    }
  });

  group('tanpa overflow', () {
    final varian = <String, Future<void> Function(WidgetTester, double, double, double)>{
      'memuat': (t, w, h, s) => _pasang(t, isiKeanggotaan: false, tunggu: false, lebar: w, tinggi: h, skala: s),
      'belum terdaftar': (t, w, h, s) => _pasang(t, lebar: w, tinggi: h, skala: s),
      'menunggu': (t, w, h, s) => _pasang(t, anggota: anggotaMenunggu(PeranProgram.fasilitator), program: programContoh(), lebar: w, tinggi: h, skala: s),
      'menunggu dengan catatan panjang': (t, w, h, s) =>
          _pasang(t, anggota: anggotaMenunggu(PeranProgram.peserta), program: programDaftar(), waktu: waktuBuka, isiRepo: _catatan(_catatanPanjang), lebar: w, tinggi: h, skala: s),
      'menunggu sampai program selesai': (t, w, h, s) =>
          _pasang(t, anggota: anggotaMenunggu(PeranProgram.peserta), program: programContoh(), waktu: waktuSesudahBerakhir, lebar: w, tinggi: h, skala: s),
      'selesai': (t, w, h, s) => _pasang(t, anggota: anggotaDiterima(PeranProgram.peserta), program: programContoh(), waktu: waktuSesudahBerakhir, lebar: w, tinggi: h, skala: s),
      'selesai dengan konsultasi': (t, w, h, s) =>
          _pasang(t, anggota: anggotaDiterima(PeranProgram.peserta), program: programContohKonsultasi(), waktu: waktuSesudahBerakhir, lebar: w, tinggi: h, skala: s),
      'tanpa kelas': (t, w, h, s) => _pasang(t, anggota: _pesertaTanpaKelas(), program: programContoh(), lebar: w, tinggi: h, skala: s),
      'tanpa slot': (t, w, h, s) => _pasang(t, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh), program: programContoh(), slot: const [], lebar: w, tinggi: h, skala: s),
      'program tidak terbaca': (t, w, h, s) => _pasang(t, anggota: anggotaDiterima(PeranProgram.peserta), programKosong: true, lebar: w, tinggi: h, skala: s),
      'peserta': (t, w, h, s) => _pasang(t, anggota: anggotaDiterima(PeranProgram.peserta), program: programContoh(), lebar: w, tinggi: h, skala: s),
      'tentor': (t, w, h, s) => _pasang(t, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh), program: programContoh(), slot: [slotContoh(nama: 'slot lengkap')], lebar: w, tinggi: h, skala: s),
      'fasilitator': (t, w, h, s) => _pasang(t, anggota: anggotaDiterima(PeranProgram.fasilitator, uid: uidFasilitatorContoh), program: programContoh(), slot: [slotContoh(nama: 'slot lengkap')], lebar: w, tinggi: h, skala: s),
      'peserta dengan konsultasi': (t, w, h, s) => _pasang(t, anggota: anggotaDiterima(PeranProgram.peserta), program: programContohKonsultasi(), lebar: w, tinggi: h, skala: s),
      'tentor dengan konsultasi': (t, w, h, s) =>
          _pasang(t, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh), program: programContohKonsultasi(), slot: [slotContoh(nama: 'slot lengkap')], lebar: w, tinggi: h, skala: s),
      'fasilitator dengan konsultasi': (t, w, h, s) => _pasang(
        t,
        anggota: anggotaDiterima(PeranProgram.fasilitator, uid: uidFasilitatorContoh),
        program: programContohKonsultasi(),
        slot: [slotContoh(nama: 'slot lengkap')],
        lebar: w,
        tinggi: h,
        skala: s,
      ),
    };

    // Varian peran harus benar-benar menampilkan beranda sungguhannya, bukan keadaan memuat atau galat yang lolos tanpa luapan.
    final tampil = <String, Finder>{
      'peserta': find.byType(BerandaPeserta),
      'tentor': find.byType(BerandaTentor),
      'fasilitator': find.byType(BerandaFasilitator),
      'peserta dengan konsultasi': find.byType(BerandaPeserta),
      'tentor dengan konsultasi': find.byType(BerandaTentor),
      'fasilitator dengan konsultasi': find.byType(BerandaFasilitator),
    };

    // Teks yang pasti ada di tiap varian (awal dan akhir isinya).
    const isi = <String, List<String>>{
      'memuat': ['Memuat berandamu'],
      'belum terdaftar': ['Belum terdaftar', 'Lihat program'],
      'menunggu': ['Pendaftaranmu sedang ditinjau panitia', 'Bimbel UTBK Angkatan Contoh', 'Batalkan pendaftaran'],
      'menunggu dengan catatan panjang': ['Pendaftaranmu sedang ditinjau panitia', 'Catatan panitia', _catatanPanjang, 'Ubah data', 'Batalkan pendaftaran'],
      'menunggu sampai program selesai': ['Program sudah selesai', 'belum sempat diputuskan panitia', 'Daftar program baru'],
      'selesai': ['Program sudah selesai', 'Lihat peringkat', 'Buka perpustakaan', 'Daftar program baru'],
      'selesai dengan konsultasi': ['Program sudah selesai', 'Buka perpustakaan', 'Konsultasi jurusan', 'Daftar program baru'],
      'tanpa kelas': ['Kamu diterima!', 'Bimbel UTBK Angkatan Contoh', 'Lihat program dan panduan'],
      'tanpa slot': ['Kamu diterima sebagai tentor', 'Jadwalmu muncul di sini setelah ditempatkan.', 'Lihat program dan panduan'],
      'program tidak terbaca': ['Program belum bisa dibuka', 'Daftar program baru'],
      'peserta': ['Halo, Rani!', 'Pertemuan berikutnya', 'Poin dan peringkat', 'Lencana', 'Jadwal terdekat', 'Tim pengajar kelas A', 'Panduan program'],
      'tentor': ['Beranda tentor', 'Slot mengajarmu', 'Kelas A · Pengetahuan Kuantitatif', 'Buka Soal saya', 'Yang bisa kamu lakukan sebagai tentor'],
      'fasilitator': ['Beranda fasilitator', 'Kamu memegang Pengetahuan Kuantitatif di kelas A.', 'Belum ada pertemuan'],
      'peserta dengan konsultasi': ['Halo, Rani!', 'Rekaman terbaru', 'Konsultasi Jurusan', 'Panduan program'],
      'tentor dengan konsultasi': ['Beranda tentor', 'Buka Soal saya', 'Konsultasi Jurusan', 'Yang bisa kamu lakukan sebagai tentor'],
      'fasilitator dengan konsultasi': ['Beranda fasilitator', 'Belum ada pertemuan', 'Konsultasi Jurusan'],
    };

    for (final (lebar, tinggi) in [...ukuranLayar, ...ukuranMendatar]) {
      for (final skala in skalaTeks) {
        testWidgets('$lebar x $tinggi, skala teks $skala (semua varian)', (tester) async {
          expect(isi.keys, varian.keys, reason: 'setiap varian punya isi yang ditegaskan');
          for (final e in varian.entries) {
            await e.value(tester, lebar, tinggi, skala);
            // Tiap varian ditelusuri bertahap dan harus menampilkan isinya sendiri, bukan layar kosong.
            final h = await telusuriSemua(tester);
            for (final bagian in isi[e.key]!) {
              expect(h.memuat(bagian), isTrue, reason: '${e.key}: "$bagian" tidak ada di ${h.teks}');
            }
            final finder = tampil[e.key];
            if (finder != null) expect(finder, findsOneWidget, reason: e.key);
          }
        });
      }
    }
  });
}
