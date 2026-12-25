import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart' show PeranProgram;
import 'package:portal/data/bimbel/providers_bimbel.dart' show KonteksSaya;
import 'package:portal/data/model.dart';
import 'package:portal/halaman/siswa/daftar_tryout.dart';

import '../bimbel/bantu/fixture_bimbel.dart' show muatFontPortal;
import 'bantu_tryout_siswa.dart';

// Halaman detail dan daftar tryout menurut keadaan peserta (A-224): waktu dan aturan yang sebenarnya sebelum Mulai, subtes yang sedang
// berjalan, dan siapa yang boleh mengerjakannya.

/// Jam server di halaman yang dipasang [pasangTryout].
final _sekarang = JamUji().server;

const _pu = Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1800);
const _pk = Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200);

/// Tryout yang dibuka sebulan lalu dan ditutup [tutup] dari sekarang (negatif = sudah ditutup).
Ujian _tryout({
  String id = 'u1',
  String judul = 'Tryout Contoh',
  Duration buka = const Duration(days: -30),
  Duration tutup = const Duration(days: 1),
  List<Subtes> subtes = const [_pu, _pk],
  PengaturanUjian pengaturan = const PengaturanUjian(pengawasan: false),
  String? programId,
}) => Ujian(
  id: id,
  judul: judul,
  terbit: true,
  buka: _sekarang.add(buka),
  tutup: _sekarang.add(tutup),
  subtes: subtes,
  jumlahSoal: {for (final s in subtes) s.id: 20},
  pengaturan: pengaturan,
  programId: programId,
);

Sesi _sesi({List<String> selesai = const [], String? aktif, Map<String, HasilSubtes> hasil = const {}, Map<String, int> pelanggaran = const {}}) => Sesi(
  id: 'u1_x',
  uid: 'x',
  ujianId: 'u1',
  selesai: selesai.length == 2,
  subtesSelesai: selesai,
  subtesAktif: aktif,
  hasil: hasil,
  pelanggaranSubtes: pelanggaran,
);

KonteksSaya _anggota(PeranProgram peran, {String programId = 'p1', StatusPendaftar status = StatusPendaftar.diterima}) => KonteksSaya(
  keanggotaan: Keanggotaan(uid: 'x', programId: programId, peran: peran, status: status),
);

const _admin = Pengguna(uid: 'x', nama: 'Bu Sari', email: 'sari@contoh.id', peran: Peran.admin);

final _tombolMulai = find.widgetWithText(FilledButton, 'Mulai');
final _tombolLanjutkan = find.widgetWithText(FilledButton, 'Lanjutkan');

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await muatFontPortal();
  });

  /// Halaman detail [ujian] dengan [sesi] peserta.
  Future<RepoTryoutPalsu> detail(
    WidgetTester tester,
    Ujian ujian, {
    Sesi? sesi,
    RepoTryoutPalsu? repo,
    JamUji? jam,
    Pengguna? pengguna,
    KonteksSaya? konteks,
    double lebar = 390,
    double tinggi = 844,
    double skala = 1,
  }) async {
    final r = repo ?? RepoTryoutPalsu();
    await tester.pumpWidget(const SizedBox());
    await pasangTryout(
      tester,
      lokasi: alamatDetail,
      ujian: Stream.value(ujian),
      sesi: Stream.value([?sesi]),
      repo: r,
      jam: jam,
      pengguna: pengguna,
      uid: 'x',
      konteks: konteks,
      lebar: lebar,
      tinggi: tinggi,
      skala: skala,
    );
    return r;
  }

  Future<void> tekan(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  bool menyala(WidgetTester tester, Finder f) => tester.widget<FilledButton>(f).onPressed != null;

  group('dialog Mulai menyebut waktu yang benar-benar didapat', () {
    Finder isi(String teks) => find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(teks));

    testWidgets('sisa waktu tryout lebih pendek daripada subtesnya: sisanya dan sebabnya disebut', (tester) async {
      for (final (tutup, waktu) in const [
        (Duration(minutes: 5), 'hanya 5 menit'),
        (Duration(minutes: 5, seconds: 59), 'hanya 5 menit'),
        (Duration(seconds: 40), 'kurang dari 1 menit'),
      ]) {
        final jam = JamUji();
        await detail(tester, _tryout(tutup: tutup), jam: jam);
        await tekan(tester, _tombolMulai);
        expect(isi('Tryout ditutup Selasa, 1 Juni 2027, 07.0'), findsOneWidget, reason: '$tutup');
        expect(isi('jadi waktumu $waktu, bukan 30 menit.'), findsOneWidget, reason: '$tutup');
        expect(isi('Bila kamu perlu waktu penuh, hubungi panitia sebelum mulai.'), findsOneWidget);
      }
    });

    testWidgets('dihitung saat tombolnya ditekan, bukan saat halamannya dibuka', (tester) async {
      final jam = JamUji();
      await detail(tester, _tryout(tutup: const Duration(minutes: 31)), jam: jam);
      await tekan(tester, _tombolMulai);
      expect(isi('Waktu 30 menit langsung berjalan'), findsOneWidget);
      await tekan(tester, find.text('Batal'));
      await jam.lewati(tester, const Duration(minutes: 10));
      await tekan(tester, _tombolMulai);
      expect(isi('jadi waktumu hanya 21 menit, bukan 30 menit.'), findsOneWidget);
    });

    testWidgets('waktunya cukup, atau admin yang mencoba: kalimat yang biasa', (tester) async {
      for (final (tutup, pengguna) in [(const Duration(hours: 2), null), (const Duration(minutes: 5), _admin)]) {
        await detail(tester, _tryout(tutup: tutup), jam: JamUji(), pengguna: pengguna);
        await tekan(tester, _tombolMulai);
        expect(isi('Waktu 30 menit langsung berjalan setelah kamu menekan Mulai dan tidak bisa dijeda.'), findsOneWidget);
        expect(isi('Tryout ditutup'), findsNothing);
      }
    });

    testWidgets('Petunjuk menyebut waktu tutupnya', (tester) async {
      await detail(tester, _tryout(tutup: const Duration(minutes: 5)));
      expect(find.textContaining('Semua subtes berakhir paling lambat saat tryout ditutup, Selasa, 1 Juni 2027, 07.05 WIB.'), findsOneWidget);
    });
  });

  group('aturan pengawasan terbaca sebelum Mulai', () {
    testWidgets('dengan batas dan layar penuh', (tester) async {
      await detail(tester, _tryout(pengaturan: const PengaturanUjian(batasPelanggaran: 3, layarPenuh: true)));
      expect(find.textContaining('Pindah aplikasi, pindah tab, atau menyalin teks dicatat sebagai pelanggaran. Subtes dikumpulkan otomatis setelah 3 pelanggaran.'), findsOneWidget);
      expect(find.textContaining('dikerjakan dalam layar penuh'), findsOneWidget);
      await tekan(tester, _tombolMulai);
      expect(find.textContaining('Jangan pindah aplikasi atau tab: setelah 3 kali tercatat, subtes dikumpulkan otomatis.'), findsOneWidget);
    });

    testWidgets('tanpa batas: hanya dicatat', (tester) async {
      await detail(tester, _tryout(pengaturan: const PengaturanUjian()));
      expect(find.textContaining('dicatat sebagai pelanggaran.'), findsOneWidget);
      expect(find.textContaining('dikumpulkan otomatis setelah'), findsNothing);
      expect(find.textContaining('layar penuh'), findsNothing);
      await tekan(tester, _tombolMulai);
      expect(find.textContaining('Jangan pindah aplikasi atau tab, karena akan dicatat.'), findsOneWidget);
    });

    testWidgets('pengawasan mati: tidak disebut', (tester) async {
      await detail(tester, _tryout(pengaturan: const PengaturanUjian(pengawasan: false, batasPelanggaran: 3, layarPenuh: true)));
      await tekan(tester, _tombolMulai);
      expect(find.textContaining('indah aplikasi'), findsNothing);
      expect(find.textContaining('layar penuh'), findsNothing);
    });

    testWidgets('dialog terpanjang muat di ponsel kecil dengan teks besar, dan Mulai bisa ditekan', (tester) async {
      await detail(
        tester,
        _tryout(tutup: const Duration(minutes: 5), pengaturan: const PengaturanUjian(batasPelanggaran: 3, layarPenuh: true)),
        jam: JamUji(),
        lebar: 360,
        tinggi: 640,
        skala: 1.3,
      );
      await tekan(tester, _tombolMulai);
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Mulai')).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('pelanggaran yang tercatat tetap terbaca di kartu subtes yang selesai', (tester) async {
    for (final (batas, jumlah, teks) in const [
      (3, 3, '3 pelanggaran tercatat di subtes ini (batas 3). Bila menurutmu ini keliru, hubungi panitia.'),
      (3, 1, '1 pelanggaran tercatat di subtes ini.'),
      (0, 7, '7 pelanggaran tercatat di subtes ini.'),
      (3, 0, null),
    ]) {
      await detail(
        tester,
        _tryout(pengaturan: PengaturanUjian(batasPelanggaran: batas)),
        sesi: _sesi(selesai: const ['pu'], pelanggaran: {if (jumlah > 0) 'pu': jumlah}),
      );
      expect(find.textContaining('tercatat di subtes ini'), teks == null ? findsNothing : findsOneWidget, reason: '$batas, $jumlah');
      if (teks != null) expect(find.text(teks), findsOneWidget);
    }
  });

  group('subtes yang sedang berjalan', () {
    RepoTryoutPalsu berakhir(Duration lagi) => RepoTryoutPalsu()..keadaanAwal = (batas: _sekarang.add(lagi), selesai: false);

    testWidgets('jam berakhirnya tampil selama waktunya masih ada', (tester) async {
      final repo = await detail(tester, _tryout(), sesi: _sesi(aktif: 'pu'), repo: berakhir(const Duration(minutes: 20)));
      expect(find.text('Berakhir pukul 07.20 WIB.'), findsOneWidget);
      expect(menyala(tester, _tombolLanjutkan), isTrue);
      expect(repo.dipantau, ['pu']);
    });

    testWidgets('waktunya sudah habis: Kumpulkan, bukan Lanjutkan', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan());
      final router = await pasangTryout(
        tester,
        lokasi: alamatDetail,
        uid: 'x',
        ujian: Stream.value(_tryout()),
        sesi: Stream.value([_sesi(aktif: 'pu')]),
        repo: berakhir(const Duration(minutes: -1)),
        fungsi: fungsi,
      );
      expect(find.textContaining('Waktu habis.'), findsOneWidget);
      expect(_tombolLanjutkan, findsNothing);
      await tekan(tester, find.widgetWithText(FilledButton, 'Kumpulkan'));
      expect(router.state.uri.path, alamatKerjakan);
      expect(fungsi.mulai.single.lanjutSaja, isTrue, reason: 'tidak bisa memulai ulang subtesnya');
    });

    testWidgets('batasnya belum termuat atau gagal dimuat: Lanjutkan tanpa jam', (tester) async {
      final repo = await detail(tester, _tryout(), sesi: _sesi(aktif: 'pu'));
      for (final gagal in [false, true]) {
        if (gagal) repo.keadaan.addError(StateError('tidak terbaca'));
        await tester.pumpAndSettle();
        expect(menyala(tester, _tombolLanjutkan), isTrue, reason: 'gagal: $gagal');
        expect(find.textContaining('Berakhir pukul'), findsNothing);
        expect(find.textContaining('Waktu habis'), findsNothing);
      }
    });

    testWidgets('tidak ada subtes yang berjalan: tidak ada pengerjaan yang dibaca', (tester) async {
      expect((await detail(tester, _tryout())).dipantau, isEmpty);
      expect((await detail(tester, _tryout(), sesi: _sesi(selesai: const ['pu']))).dipantau, isEmpty);
      expect((await detail(tester, _tryout(), sesi: _sesi(aktif: 'sudah-dihapus'))).dipantau, isEmpty);
    });

    testWidgets('sudah bukan peserta programnya: tanpa jam dan tombol, karena server menolaknya', (tester) async {
      final repo = await detail(tester, _tryout(programId: 'p-lama'), sesi: _sesi(aktif: 'pu'), repo: berakhir(const Duration(minutes: -1)));
      expect(find.textContaining('Waktu habis'), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(repo.dipantau, isEmpty);
    });

    testWidgets('tryout ditutup lebih awal: yang sedang berjalan tetap bisa dilanjutkan, yang lain tidak bisa dimulai', (tester) async {
      await detail(tester, _tryout(tutup: const Duration(minutes: -5)), sesi: _sesi(aktif: 'pu'), repo: berakhir(const Duration(minutes: 20)));
      expect(menyala(tester, _tombolLanjutkan), isTrue);
      expect(_tombolMulai, findsNothing);
    });
  });

  group('urutan dan label di daftar', () {
    test('yang sedang dibuka dulu, lalu yang akan dibuka, lalu yang sudah ditutup', () {
      Ujian u(String judul, int buka, int tutup) => _tryout(id: judul, judul: judul, buka: Duration(days: buka), tutup: Duration(days: tutup));
      final daftar = [
        u('Pekan depan', 7, 8),
        u('Lusa', 2, 3),
        u('Tutup sepekan lagi', -1, 7),
        u('Tutup besok', -2, 1),
        u('Kembar B', -2, 1),
        u('Sudah lama', -30, -20),
        u('Kemarin', -3, -1),
      ];
      expect(
        [for (final x in urutanTryoutSiswa(daftar, _sekarang)) x.judul],
        ['Kembar B', 'Tutup besok', 'Tutup sepekan lagi', 'Lusa', 'Pekan depan', 'Kemarin', 'Sudah lama'],
      );
      expect(daftar.first.judul, 'Pekan depan', reason: 'daftar aslinya tidak diubah');
    });

    Future<void> daftar(WidgetTester tester, List<Ujian> isi, {KonteksSaya? konteks, List<Sesi> sesi = const []}) async {
      await tester.pumpWidget(const SizedBox());
      await pasangTryout(tester, lokasi: '/ujian', daftar: Stream.value(isi), sesi: Stream.value(sesi), konteks: konteks);
    }

    testWidgets('tentor membaca tryout programnya "Sedang berlangsung"; tryout umum tetap bisa dikerjakan siapa saja', (tester) async {
      for (final (peran, programId, label) in const [
        (PeranProgram.tentor, 'p1', 'Sedang berlangsung'),
        (PeranProgram.fasilitator, 'p1', 'Sedang berlangsung'),
        (PeranProgram.tentor, null, 'Bisa dikerjakan sekarang'),
        (PeranProgram.peserta, 'p1', 'Bisa dikerjakan sekarang'),
      ]) {
        await daftar(tester, [_tryout(programId: programId)], konteks: _anggota(peran));
        expect(find.text(label), findsOneWidget, reason: '${peran.name}, $programId');
      }
    });

    testWidgets('tryout program lama tetap ada bagi yang pernah mengerjakannya, tidak bagi yang lain', (tester) async {
      final lama = _tryout(tutup: const Duration(days: -5), programId: 'p-lama');
      for (final konteks in [null, _anggota(PeranProgram.peserta, status: StatusPendaftar.menunggu), _anggota(PeranProgram.peserta)]) {
        await daftar(tester, [lama], konteks: konteks, sesi: [_sesi(selesai: const ['pu', 'pk'])]);
        expect(find.text('Selesai dikerjakan'), findsOneWidget);
        await daftar(tester, [lama], konteks: konteks);
        expect(find.text('Tryout Contoh'), findsNothing);
      }
    });
  });

  group('akun yang bukan peserta program tryout ini', () {
    final kalimat = find.textContaining(RegExp('Tryout ini (dikerjakan peserta|khusus peserta|hanya bisa dikerjakan)'));

    testWidgets('sebabnya disebut menurut akunnya, dan tidak ada tombol Mulai', (tester) async {
      for (final (konteks, teks) in [
        (_anggota(PeranProgram.tentor), 'Tryout ini dikerjakan peserta. Di sini kamu hanya bisa melihat jadwal dan subtesnya.'),
        (_anggota(PeranProgram.peserta, programId: 'p2'), 'Tryout ini khusus peserta program lain, jadi tidak bisa dikerjakan dengan akunmu.'),
        (_anggota(PeranProgram.peserta, status: StatusPendaftar.menunggu), 'Tryout ini hanya bisa dikerjakan peserta bimbel yang sudah diterima.'),
        (null, 'Tryout ini hanya bisa dikerjakan peserta bimbel yang sudah diterima.'),
      ]) {
        await detail(tester, _tryout(programId: 'p1'), konteks: konteks);
        expect(find.text(teks), findsOneWidget);
        expect(kalimat, findsOneWidget);
        expect(_tombolMulai, findsNothing);
        expect(find.byIcon(Icons.lock_outline), findsNothing);
      }
      await detail(tester, _tryout(programId: 'p1'), konteks: _anggota(PeranProgram.peserta));
      expect(kalimat, findsNothing);
      expect(menyala(tester, _tombolMulai), isTrue);
    });

    testWidgets('tryout program lama yang sudah ia kerjakan: hasil dan pembahasannya ada, tanpa kalimat larangan', (tester) async {
      const segera = PengaturanUjian(pengawasan: false, hasilSegera: true, tampilkanPembahasan: true);
      const hasil = {'pu': HasilSubtes(benar: 12, jumlah: 20)};
      final lama = _tryout(tutup: const Duration(days: -5), programId: 'p-lama', pengaturan: segera);
      await detail(tester, lama, sesi: _sesi(selesai: const ['pu'], hasil: hasil), konteks: _anggota(PeranProgram.peserta));
      expect(find.text('12/20 benar'), findsOneWidget);
      expect(find.text('Lihat pembahasan'), findsOneWidget);
      expect(kalimat, findsNothing);

      // Masih dibuka dan belum selesai: ia perlu tahu mengapa tidak bisa melanjutkan.
      final buka = _tryout(programId: 'p-lama', pengaturan: segera);
      await detail(tester, buka, sesi: _sesi(selesai: const ['pu'], hasil: hasil));
      expect(kalimat, findsOneWidget);
      expect(_tombolMulai, findsNothing);
      await detail(tester, buka, sesi: _sesi(selesai: const ['pu', 'pk']));
      expect(kalimat, findsNothing);
    });
  });
}
