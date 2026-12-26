import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Pengguna;
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/banksoal/penyedia_bank.dart';
import 'package:portal/halaman/bimbel/beranda/halaman_beranda.dart';
import 'package:portal/halaman/bimbel/fasilitator/kartu_pertemuan.dart' as kartu_fasilitator;
import 'package:portal/halaman/bimbel/tentor/beranda_tentor.dart';
import 'package:portal/util/bimbel/draf_form.dart';
import 'package:portal/widget/konten.dart';

import 'bantu/fake_fungsi_bimbel.dart';
import 'bantu/fake_repo_bimbel.dart';
import 'bantu/fixture_bimbel.dart';
import 'daftar/bantu_daftar.dart' as daftar;
import 'fasilitator/bantu_fasilitator.dart' as fasil;
import 'tentor/bantu_tentor.dart' as tentor;

// Dua kelompok tes jam:
// 1. Halaman yang hanya butuh jendela menit (pendaftaran dan formulirnya, beranda fasilitator) tidak boleh dibangun ulang tiap detik
//    (temuan 10): deskripsi markdown program tidak diuraikan ulang dan tiap kartu pertemuan (dua pendengar) tidak dibangun
//    ulang. Pergantian menit tetap memperbarui jendela buka dan tutup.
// 2. Keputusan bergantung waktu ("program sudah berakhir") dibaca dari detak, bukan `sekarang()` sekali baca di `build` yang
//    tidak pernah diperbarui (catatan temuan 8 dan 9): layar yang terbuka saat program berakhir ikut berubah.

const String _pid = idProgramContoh;

/// Pasang halaman pendaftaran dengan jam yang digerakkan tes ([jam]). `pasangDaftar` tidak dipakai karena ia selalu menimpa jam
/// lewat `overrideBimbel(sekarang: ...)`, dan satu provider tidak boleh ditimpa dua kali dalam satu `ProviderScope`.
Future<void> _pasangDaftar(WidgetTester tester, fasil.JamUji jam, FakeRepoBimbel repo, {String lokasi = '/daftar'}) async {
  daftar.aturLayar(tester, 390, 844);
  final router = daftar.routerDaftar(lokasi: lokasi);
  addTearDown(router.dispose);
  addTearDown(repo.tutup);
  final Pengguna pengguna = daftar.penggunaLengkap();
  final fungsi = FakeFungsiBimbel();
  daftar.aturFotoAkunBawaan(fungsi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: fungsi, uid: uidPesertaContoh),
        penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(pengguna)),
        penyimpanDrafProvider.overrideWithValue(PenyimpanDrafMemori()),
        ...jam.override,
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

/// Kirim [jumlah] detak per detik berturut-turut lewat [jam], masing-masing diikuti satu bingkai.
Future<void> _detik(WidgetTester tester, fasil.JamUji jam, int jumlah) async {
  for (var i = 0; i < jumlah; i++) {
    jam.maju(const Duration(seconds: 1));
    await tester.pump();
  }
}

void main() {
  setUpAll(daftar.siapkanLokal);

  group('halaman pendaftaran tidak dibangun ulang tiap detik', () {
    testWidgets('HalamanProgram: markdown deskripsi tidak diuraikan ulang', (tester) async {
      final jam = fasil.JamUji(daftar.waktuBuka);
      addTearDown(jam.tutup);
      final repo = FakeRepoBimbel()
        ..isiProgram(_pid, daftar.programDaftar())
        ..isiPendaftarSaya(_pid, uidPesertaContoh, null);
      await _pasangDaftar(tester, jam, repo, lokasi: '/program/$_pid');

      final konten = tester.widget<Konten>(find.byType(Konten).first);
      await _detik(tester, jam, 5);
      expect(identical(tester.widget<Konten>(find.byType(Konten).first), konten), isTrue, reason: 'build puncak berjalan lagi: Konten baru berarti markdown diuraikan ulang');
    });

    testWidgets('HalamanProgram: jendela pendaftaran tetap berganti tepat di pergantian menit', (tester) async {
      final jam = fasil.JamUji(daftar.waktuBuka);
      addTearDown(jam.tutup);
      // Pendaftaran tentor dibuka satu menit sesudah waktu awal.
      final program = daftar.programJendela(bukaTentor: daftar.waktuBuka.add(const Duration(minutes: 1)));
      final repo = FakeRepoBimbel()
        ..isiProgram(_pid, program)
        ..isiPendaftarSaya(_pid, uidPesertaContoh, null);
      await _pasangDaftar(tester, jam, repo, lokasi: '/program/$_pid');
      expect(find.text('Daftar sebagai Tentor'), findsNothing);

      await _detik(tester, jam, 59);
      expect(find.text('Daftar sebagai Tentor'), findsNothing, reason: '59 detik berlalu: masih sebelum jam buka');

      await _detik(tester, jam, 1);
      expect(find.text('Daftar sebagai Tentor'), findsOneWidget, reason: 'tepat jam buka: tombol muncul tanpa memuat ulang halaman');
    });

    testWidgets('HalamanDaftar: daftar program tidak dibangun ulang tiap detik, jendela tetap berganti di pergantian menit', (tester) async {
      final jam = fasil.JamUji(daftar.waktuBuka);
      addTearDown(jam.tutup);
      final program = daftar.programJendela(bukaTentor: daftar.waktuBuka.add(const Duration(minutes: 1)));
      final repo = FakeRepoBimbel()
        ..isiProgramTerbit([program])
        ..isiPendaftarSaya(program.id, uidPesertaContoh, null);
      await _pasangDaftar(tester, jam, repo);

      final judul = tester.widget<Text>(find.text('Pilih programmu'));
      expect(find.text('Daftar sebagai Tentor'), findsNothing);
      await _detik(tester, jam, 5);
      expect(identical(tester.widget<Text>(find.text('Pilih programmu')), judul), isTrue, reason: 'build puncak berjalan lagi tiap detik');

      await _detik(tester, jam, 54);
      expect(find.text('Daftar sebagai Tentor'), findsNothing);
      await _detik(tester, jam, 1);
      expect(find.text('Daftar sebagai Tentor'), findsOneWidget);
    });

    testWidgets('HalamanDaftarPeran: pilihan program tidak dibangun ulang tiap detik', (tester) async {
      final jam = fasil.JamUji(daftar.waktuBuka);
      addTearDown(jam.tutup);
      final repo = FakeRepoBimbel()..isiProgramTerbit([daftar.programJendela(), daftar.programJendela(id: 'prog-dua')]);
      await _pasangDaftar(tester, jam, repo, lokasi: '/daftar/tentor');

      final judul = tester.widget<Text>(find.text('Pilih program'));
      await _detik(tester, jam, 5);
      expect(identical(tester.widget<Text>(find.text('Pilih program')), judul), isTrue, reason: 'build puncak berjalan lagi tiap detik');
    });
  });

  // Tautan di website dan QR menuju formulirnya langsung, jadi pada malam pembukaan banyak orang menunggu di halaman ini.
  group('formulir pendaftaran mengikuti jam server', () {
    FakeRepoBimbel repoDengan(ProgramBimbel program) => FakeRepoBimbel()
      ..isiProgram(_pid, program)
      ..isiPendaftarSaya(_pid, uidPesertaContoh, null);

    testWidgets('formulir yang menunggu waktu buka terbuka sendiri tepat pada waktunya', (tester) async {
      final jam = fasil.JamUji(daftar.waktuBuka);
      addTearDown(jam.tutup);
      final program = daftar.programJendela(bukaTentor: daftar.waktuBuka.add(const Duration(minutes: 1)));
      await _pasangDaftar(tester, jam, repoDengan(program), lokasi: '/program/$_pid/daftar/tentor');
      expect(find.text('Pendaftaran tentor belum dibuka'), findsOneWidget);
      expect(find.text('Kirim pendaftaran'), findsNothing);

      await _detik(tester, jam, 59);
      expect(find.text('Pendaftaran tentor belum dibuka'), findsOneWidget, reason: '59 detik berlalu: masih sebelum jam buka');

      await _detik(tester, jam, 1);
      expect(find.text('Pendaftaran tentor belum dibuka'), findsNothing);
      expect(find.text('Kirim pendaftaran'), findsOneWidget, reason: 'tepat jam buka: formulirnya tampil tanpa memuat ulang halaman');
    });

    testWidgets('formulir yang dibuka dengan jam perangkat meleset ikut betul sesudah jam selaras', (tester) async {
      final jam = fasil.JamUji(daftar.waktuBuka.subtract(const Duration(days: 40)));
      addTearDown(jam.tutup);
      await _pasangDaftar(tester, jam, repoDengan(daftar.programJendela()), lokasi: '/program/$_pid/daftar/tentor');
      expect(find.text('Pendaftaran tentor belum dibuka'), findsOneWidget);

      jam.maju(const Duration(days: 40));
      await tester.pump();
      await tester.pump();
      expect(find.text('Pendaftaran tentor belum dibuka'), findsNothing);
      expect(find.text('Kirim pendaftaran'), findsOneWidget);
    });

    testWidgets('pergantian menit tidak menghapus isian, dan formulir tidak dibangun ulang tiap detik', (tester) async {
      final jam = fasil.JamUji(daftar.waktuBuka);
      addTearDown(jam.tutup);
      await _pasangDaftar(tester, jam, repoDengan(daftar.programJendela()), lokasi: '/program/$_pid/daftar/tentor');
      final kolom = find.byType(EditableText).first;
      await tester.ensureVisible(kolom);
      await tester.enterText(kolom, 'Isian yang sedang ditulis');
      await tester.pump();

      final tombol = tester.widget<Text>(find.text('Kirim pendaftaran'));
      await _detik(tester, jam, 5);
      expect(identical(tester.widget<Text>(find.text('Kirim pendaftaran')), tombol), isTrue, reason: 'formulir dibangun ulang tiap detik');

      await _detik(tester, jam, 60);
      expect(find.text('Isian yang sedang ditulis'), findsOneWidget);
    });
  });

  group('beranda fasilitator tidak dibangun ulang tiap detik', () {
    testWidgets('kartu pertemuan (dua pendengar tiap kartu) tidak dibangun ulang oleh detak detik', (tester) async {
      final env = fasil.LingkunganUji();
      env.isiDasar(pertemuan: [fasil.buatPertemuan(), fasil.buatPertemuan(kelas: 'B')]);
      for (final id in ['A_pu_1', 'B_pu_1']) {
        env.isiPertemuanSaya(id);
      }
      await env.pasang(tester, lokasi: '/beranda');

      final kartu = tester.widget<kartu_fasilitator.KartuPertemuan>(find.byType(kartu_fasilitator.KartuPertemuan).first);
      await _detik(tester, env.jam, 5);
      expect(identical(tester.widget<kartu_fasilitator.KartuPertemuan>(find.byType(kartu_fasilitator.KartuPertemuan).first), kartu), isTrue, reason: 'kartu dibangun ulang tiap detik');
    });
  });

  group('keputusan bergantung waktu mengikuti detak', () {
    // Program berakhir tepat semenit sesudah waktu awal tes.
    final awal = DateTime.utc(2027, 3, 5, 5);
    ProgramBimbel programBerakhirSemenit() => tentor.programUji(timpa: {'berakhir': awal.add(const Duration(minutes: 1))});

    Future<void> pasangTentor(WidgetTester tester, fasil.JamUji jam, FakeRepoBimbel repo) async {
      addTearDown(repo.tutup);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidTentorContoh), ...jam.override],
          child: MaterialApp(home: Scaffold(body: BerandaTentor(konteks: tentor.konteksUji(program: programBerakhirSemenit())))),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('BerandaTentor: program yang berakhir saat layar terbuka menjadi baca saja', (tester) async {
      final jam = fasil.JamUji(awal);
      addTearDown(jam.tutup);
      final repo = FakeRepoBimbel();
      tentor.isiDasbor(repo, program: programBerakhirSemenit());
      tentor.isiMateriKosong(repo);
      repo.isiBankSoalSaya(uidTentorContoh, const []);
      await pasangTentor(tester, jam, repo);
      expect(find.text('Kelola materi'), findsWidgets);
      expect(find.textContaining('Program ini sudah selesai'), findsNothing);

      jam.maju(const Duration(minutes: 1));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Program ini sudah selesai'), findsOneWidget);
      expect(find.text('Kelola materi'), findsNothing);
      expect(find.text('Lihat materi'), findsWidgets);
    });

    testWidgets('HalamanBeranda: program yang berakhir saat layar terbuka diganti kartu "Program sudah selesai"', (tester) async {
      final jam = fasil.JamUji(awal);
      addTearDown(jam.tutup);
      final repo = FakeRepoBimbel();
      final program = programBerakhirSemenit();
      repo
        ..isiKeanggotaan(uidPesertaContoh, keanggotaanPesertaContoh())
        ..isiProgram(_pid, program);
      addTearDown(repo.tutup);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidPesertaContoh), ...jam.override],
          child: const MaterialApp(home: Scaffold(body: HalamanBeranda())),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Program sudah selesai'), findsNothing);

      jam.maju(const Duration(minutes: 1));
      await tester.pump();
      await tester.pump();
      expect(find.text('Program sudah selesai'), findsOneWidget);
    });

    test('aksesTentorProvider: berakhir berganti saat detak melewati batas program', () async {
      final jam = fasil.JamUji(awal);
      addTearDown(jam.tutup);
      final repo = FakeRepoBimbel();
      tentor.isiDasbor(repo, program: programBerakhirSemenit());
      addTearDown(repo.tutup);
      final c = ProviderContainer(overrides: [...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidTentorContoh), ...jam.override]);
      addTearDown(c.dispose);
      final langganan = c.listen(aksesTentorProvider, (_, _) {});
      addTearDown(langganan.close);
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(langganan.read().value?.berakhir, isFalse);

      jam.maju(const Duration(minutes: 1));
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(langganan.read().value?.berakhir, isTrue);
    });
  });
}
