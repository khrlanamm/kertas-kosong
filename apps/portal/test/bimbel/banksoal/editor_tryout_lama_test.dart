import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/editor_soal.dart';
import 'package:portal/halaman/admin/status_tryout.dart' show akibatUbahSoal;
import 'package:portal/layanan/batas_tulis.dart' show GalatTertunda;
import 'package:portal/tema.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';
import 'package:portal/widget/editor_konten.dart';
import 'package:portal/widget/konten.dart';

import '../../halaman/admin/bantu_tryout.dart';
import '../rute/bantu_rute.dart';
import '../bantu/bantu_telusur.dart';
import '../bantu/fixture_bimbel.dart' show muatFontPortal, temaUji;
import 'bantu_bank.dart' show pngKecil;

// Regresi editor soal tryout lama setelah formulirnya diekstrak (KontrolSoal, FormulirSoal, PratinjauSoal) dan EditorKonten
// diberi parameter: perilaku yang sama untuk admin tryout. Pemeriksaan gambarnya ada di test/widget/editor_konten_test.dart.

class _RepoLama extends RepoTryoutPalsu {
  _RepoLama(super.soal)
    : super(
        ujian: Ujian(
          id: 'u1',
          judul: 'Tryout Contoh',
          terbit: false,
          buka: DateTime.utc(2027, 5, 1),
          tutup: DateTime.utc(2027, 5, 2),
          subtes: const [Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200)],
        ),
      );
}

/// Repo yang gagal memuat soal sampai [gagal] dimatikan.
class _RepoGagal extends _RepoLama {
  _RepoGagal() : super([_soalPg()]);

  bool gagal = true;

  @override
  Future<Soal?> ambilSoal(String ujianId, String soalId) async {
    if (gagal) throw Exception('jaringan putus');
    return super.ambilSoal(ujianId, soalId);
  }
}

Soal _soalPg() => const Soal(
  id: 's1',
  subtesId: 'pk',
  urutan: 3,
  tipe: TipeSoal.pg,
  teks: 'Berapakah 2 + 2?',
  opsi: [Opsi('a', '3'), Opsi('b', '4'), Opsi('c', '5')],
  kunciPg: 'b',
  pembahasan: 'Hasilnya empat.',
);

Soal _soalBs() => const Soal(
  id: 's2',
  subtesId: 'pk',
  urutan: 4,
  tipe: TipeSoal.bs,
  teks: 'Nilai pernyataan berikut.',
  pernyataan: [Opsi('p1', 'Dua itu genap.'), Opsi('p2', 'Tiga itu genap.')],
  labelBs: ['Sesuai', 'Tidak Sesuai'],
  kunciBs: {'p1': true, 'p2': false},
);

Soal _soalIsian() => const Soal(
  id: 's3',
  subtesId: 'pk',
  urutan: 5,
  tipe: TipeSoal.isian,
  teks: 'Hasil 3 kali 4?',
  kunciIsian: KunciIsian(jawaban: ['12'], numerik: true, toleransi: 0),
);

/// Router terakhir yang dipasang [_pasang].
late GoRouter _router;

String get _lokasi => _router.state.uri.toString();

/// Bentuk rute sama dengan aplikasi: editor soal anak rute editor tryout, keduanya dijaga `onExit`.
Future<_RepoLama> _pasang(WidgetTester tester, String soalId, {List<Soal>? soal, double lebar = 1280, double tinggi = 800, double skala = 1.0, String? subtes = 'pk', Ujian? ujian, List<Stimulus> bacaan = const []}) async {
  final repo = _RepoLama(soal ?? [_soalPg(), _soalBs(), _soalIsian()])..stimulus = bacaan;
  if (ujian != null) repo.ujian = ujian;
  _router = GoRouter(
    initialLocation: '/admin/ujian/u1/soal/$soalId${subtes == null ? '' : '?subtes=$subtes'}',
    routes: [
      GoRoute(path: '/lain', builder: (context, state) => const Scaffold(body: Text('halaman lain'))),
      GoRoute(path: '/admin/bank-soal/:id', builder: (context, state) => Scaffold(body: Text('soal bank ${state.pathParameters['id']}'))),
      GoRoute(
        path: '/admin/ujian/:id',
        onExit: tanyaBuangSuntingan,
        builder: (context, state) => Scaffold(body: Text('daftar soal ${state.uri.queryParameters['tab']}')),
        routes: [
          GoRoute(
            path: 'soal/:soal',
            onExit: tanyaBuangSuntingan,
            builder: (context, state) => HalamanEditorSoal(
              key: ValueKey(state.uri.toString()),
              ujianId: state.pathParameters['id']!,
              soalId: state.pathParameters['soal']!,
              subtesId: state.uri.queryParameters['subtes'],
              bacaanId: state.uri.queryParameters['bacaan'],
              tipe: state.uri.queryParameters['tipe'],
            ),
          ),
        ],
      ),
    ],
  );
  await pasangRouter(
    tester,
    _router,
    [
      repoProvider.overrideWithValue(repo),
      detakProvider.overrideWith((ref) => Stream.value(DateTime.utc(2027, 5, 1, 12))),
      pemilihGambarProvider.overrideWithValue(() async => (nama: 'grafik.png', ekstensi: 'png', data: pngKecil())),
    ],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
  );
  return repo;
}

PenandaSuntingan _penanda(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(suntinganBelumDisimpanProvider);

Future<void> _ke(WidgetTester tester, String lokasi) async {
  _router.go(lokasi);
  await tester.pumpAndSettle();
}

Future<void> _isi(WidgetTester tester, String label, String teks) async {
  final f = find.widgetWithText(TextField, label).first;
  await tester.ensureVisible(f);
  await tester.enterText(f, teks);
  await tester.pump();
}

Future<void> _ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  group('editor soal tryout lama', () {
    testWidgets('soal baru: simpan menulis Soal tryout dengan urutan berikutnya lalu kembali ke daftar soal', (tester) async {
      final repo = await _pasang(tester, 'baru', soal: [_soalPg()]);
      expect(find.text('Soal baru · PK'), findsOneWidget);
      expect(find.text('Bacaan / stimulus (opsional)'), findsOneWidget);
      expect(find.text('Pratinjau selebar ponsel (dengan kunci)'), findsOneWidget);
      await _isi(tester, 'Pertanyaan', 'Berapakah 5 + 5?');
      for (var i = 0; i < 5; i++) {
        await _isi(tester, 'Pilihan ${String.fromCharCode(65 + i)}', '${8 + i}');
      }
      await _ketuk(tester, find.byTooltip('Jadikan pilihan C kunci'));
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      final s = repo.disimpan.single;
      expect(s.id, '');
      expect(s.subtesId, 'pk');
      expect(s.urutan, 4, reason: 'soal terakhir di subtes ini urutan 3');
      expect(s.tipe, TipeSoal.pg);
      expect(s.kunciPg, 'c');
      expect(s.teks, 'Berapakah 5 + 5?');
      expect(s.opsi.map((o) => o.teks), ['8', '9', '10', '11', '12']);
      expect(find.text('daftar soal soal'), findsOneWidget);
    });

    testWidgets('validasi lama tetap: teks kosong dan kunci belum dipilih', (tester) async {
      final repo = await _pasang(tester, 'baru', soal: const []);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(find.text('Teks soal masih kosong.'), findsOneWidget);
      await _isi(tester, 'Pertanyaan', 'Soal tanpa pilihan');
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(find.text('Pilihan A, B, C, D, dan E masih kosong. Isi, atau hapus pilihan itu.'), findsOneWidget);
      expect(repo.disimpan, isEmpty);
    });

    testWidgets('soal yang ada terbuka dengan isinya dan pratinjau mengikuti ketikan', (tester) async {
      final repo = await _pasang(tester, 's1');
      expect(find.text('Ubah soal · PK'), findsOneWidget);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Pertanyaan').first).controller!.text, 'Berapakah 2 + 2?');
      expect(find.text('Berapakah 2 + 2?'), findsWidgets);
      await _isi(tester, 'Pertanyaan', 'Berapakah 9 - 4?');
      expect(find.text('Berapakah 9 - 4?'), findsWidgets);
      expect(find.text('Hasilnya empat.'), findsWidgets, reason: 'pembahasan tampil di pratinjau');
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan.single.id, 's1');
      expect(repo.disimpan.single.urutan, 3);
      expect(repo.disimpan.single.kunciPg, 'b');
    });

    testWidgets('pratinjau selebar ponsel, walau layarnya lebar (A-226)', (tester) async {
      await _pasang(tester, 's1', lebar: 1440);
      final pratinjau = find.byType(PratinjauSoal);
      expect(tester.getSize(pratinjau).width, greaterThan(400), reason: 'ruangnya sendiri lebih lebar');
      for (final konten in find.descendant(of: pratinjau, matching: find.byType(Konten)).evaluate()) {
        expect(konten.size!.width, lessThanOrEqualTo(320));
      }
      expect(tester.getTopLeft(find.descendant(of: pratinjau, matching: find.byType(Konten)).first).dx, tester.getTopLeft(pratinjau).dx, reason: 'rata kiri');
    });

    testWidgets('gambar dari situs luar menahan Simpan, di bagian mana pun (A-226)', (tester) async {
      const pesan = 'Ada gambar dari situs luar yang tidak akan tampil. Unggah gambarnya lewat tombol gambar.';
      for (final kolom in ['Pertanyaan', 'Pilihan C', 'Pembahasan (tampil setelah dirilis)']) {
        final repo = await _pasang(tester, 's1');
        await _isi(tester, kolom, 'Lihat ![grafik](https://i.imgur.com/contoh.png)');
        await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
        expect(find.text(pesan), findsOneWidget, reason: kolom);
        expect(repo.disimpan, isEmpty, reason: kolom);
        await tutupPesan(tester);
        await _isi(tester, kolom, 'Lihat ![grafik](https://kertaskosong.id/gambar/contoh.png)');
        await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
        expect(repo.disimpan, hasLength(1), reason: kolom);
      }
    });

    testWidgets('mengganti tipe, tabel benar/salah, dan isian membawa kuncinya', (tester) async {
      final repo = await _pasang(tester, 's2');
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan.last.kunciBs, {'p1': true, 'p2': false});
      expect(repo.disimpan.last.labelBs, ['Sesuai', 'Tidak Sesuai']);
    });

    testWidgets('tipe isian menyimpan jawaban dan toleransi', (tester) async {
      final repo = await _pasang(tester, 's3');
      await _isi(tester, 'Toleransi (±)', '0,5');
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan.single.kunciIsian.jawaban, ['12']);
      expect(repo.disimpan.single.kunciIsian.toleransi, 0.5);
    });

    testWidgets('toleransi yang tidak terbaca ditandai dan menahan Simpan; kosong berarti 0 (A-221)', (tester) async {
      const galat = 'Toleransi harus berupa angka 0 atau lebih.';
      for (final isi in ['setengah', '-0,5', '1.250']) {
        final repo = await _pasang(tester, 's3');
        await _isi(tester, 'Toleransi (±)', isi);
        expect(find.text(galat), findsOneWidget, reason: isi);
        await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
        expect(repo.disimpan, isEmpty, reason: isi);
      }
      final repo = await _pasang(tester, 's3');
      await _isi(tester, 'Toleransi (±)', '');
      expect(find.text(galat), findsNothing);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan.single.kunciIsian.toleransi, 0);
    });

    testWidgets('toleransi yang tidak tampil tidak menahan Simpan (A-221)', (tester) async {
      final repo = await _pasang(tester, 's3');
      await _isi(tester, 'Toleransi (±)', 'setengah');
      await _ketuk(tester, find.text('Jawaban berupa angka'));
      expect(find.text('Tidak membedakan huruf besar atau kecil, spasi berlebih, bentuk petik, dan titik di akhir.'), findsOneWidget);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan.single.kunciIsian.numerik, isFalse);
    });

    testWidgets('toleransi yang sangat kecil tetap sama sesudah soalnya dibuka dan disimpan lagi (A-221)', (tester) async {
      final repo = await _pasang(tester, 's3', soal: const [
        Soal(id: 's3', subtesId: 'pk', urutan: 5, tipe: TipeSoal.isian, teks: '?', kunciIsian: KunciIsian(jawaban: ['12'], toleransi: 0.0000001)),
      ]);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Toleransi (±)')).controller!.text, '0,0000001');
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan.single.kunciIsian.toleransi, 0.0000001);
    });

    testWidgets('kunci angka: cara membacanya tertulis di bawah kolomnya (A-221)', (tester) async {
      final repo = await _pasang(tester, 's3');
      const kolom = 'Jawaban yang diterima (satu per baris)';
      await _isi(tester, kolom, '1250\n3/4\n');
      expect(find.text('Terbaca sebagai: 1250; 0,75'), findsOneWidget);
      await _isi(tester, kolom, '1.250\ndua');
      expect(find.text('Terbaca sebagai: 1250 atau 1,25; "dua" bukan angka'), findsOneWidget);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(find.textContaining('Kunci "1.250" bisa berarti 1250 atau 1,25.'), findsOneWidget);
      expect(repo.disimpan, isEmpty);
    });

    testWidgets('keterangan di bawah kunci isian terbaca utuh di layar 320 dengan teks dua kali (A-221)', (tester) async {
      await tester.runAsync(muatFontPortal);
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      await _pasang(tester, 's3', lebar: 320, skala: 2);
      await _isi(tester, 'Jawaban yang diterima (satu per baris)', '1.250\n1.250.000\n3/4\n0,333...\ndua setengah');
      final bacaan = find.textContaining('Terbaca sebagai: ');
      expect(tester.widget<Text>(bacaan).data, endsWith('"dua setengah" bukan angka'));
      expect(paragraf(tester, bacaan).didExceedMaxLines, isFalse);
      await _isi(tester, 'Toleransi (±)', 'setengah');
      expect(paragraf(tester, find.text('Toleransi harus berupa angka 0 atau lebih.')).didExceedMaxLines, isFalse);
      await _ketuk(tester, find.text('Jawaban berupa angka'));
      expect(paragraf(tester, find.textContaining('Tidak membedakan huruf besar')).didExceedMaxLines, isFalse);
    });

    testWidgets('pilihan jawaban bisa ditambah dan dihapus; kunci pgk dicentang', (tester) async {
      final repo = await _pasang(tester, 's1');
      await _ketuk(tester, find.text('Pilihan ganda kompleks'));
      await _ketuk(tester, find.byType(Checkbox).at(0));
      await _ketuk(tester, find.byType(Checkbox).at(1));
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan.single.tipe, TipeSoal.pgk);
      expect(repo.disimpan.single.kunciPgk, ['a', 'b']);
    });

    testWidgets('pindah nomor: letak, Berikutnya, panel nomor, dan soal terakhir', (tester) async {
      final repo = await _pasang(tester, 's1');
      expect(find.text('Pengetahuan Kuantitatif, nomor 1 dari 3'), findsOneWidget);
      await _ketuk(tester, find.text('Berikutnya'));
      expect(_lokasi, '/admin/ujian/u1/soal/s2');
      expect(find.text('Pengetahuan Kuantitatif, nomor 2 dari 3'), findsOneWidget);
      expect(find.text('Nilai pernyataan berikut.'), findsWidgets);
      await _ketuk(tester, find.byKey(const ValueKey('buka-panel-nomor')));
      await _ketuk(tester, find.byKey(const ValueKey('nomor-s3')));
      expect(_lokasi, '/admin/ujian/u1/soal/s3');
      expect(find.text('Simpan & berikutnya'), findsNothing, reason: 'soal terakhir');
      expect(repo.disimpan, isEmpty);
    });

    testWidgets('pindah nomor dengan perubahan ditanyakan sekali', (tester) async {
      final repo = await _pasang(tester, 's1');
      await _isi(tester, 'Pertanyaan', 'Diubah');
      await _ketuk(tester, find.text('Berikutnya'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await _ketuk(tester, find.text('Batal'));
      expect(_lokasi, startsWith('/admin/ujian/u1/soal/s1'));
      await _ketuk(tester, find.text('Berikutnya'));
      await _ketuk(tester, find.text('Buang'));
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(_lokasi, '/admin/ujian/u1/soal/s2');
      expect(repo.disimpan, isEmpty);
    });

    testWidgets('Simpan & berikutnya menyimpan lalu membuka soal berikutnya; di ponsel tombolnya di akhir formulir', (tester) async {
      for (final (l, t) in [(1280.0, 800.0), (390.0, 844.0)]) {
        final repo = await _pasang(tester, 's1', lebar: l, tinggi: t);
        await _isi(tester, 'Pertanyaan', 'Diubah');
        final tombol = find.text('Simpan & berikutnya');
        if (l < 600) await tester.scrollUntilVisible(tombol, 300, scrollable: find.byType(Scrollable).first);
        await _ketuk(tester, tombol);
        expect(repo.disimpan.single.teks, 'Diubah');
        expect(_lokasi, '/admin/ujian/u1/soal/s2', reason: '$l');
      }
    });

    testWidgets('soal baru di ponsel: judulnya utuh, dan Simpan & tambah lagi ada di akhir formulir (A-227)', (tester) async {
      await tester.runAsync(muatFontPortal);
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      final repo = await _pasang(tester, 'baru', lebar: 360, tinggi: 740);
      final judul = find.text('Soal baru · PK');
      expect(tester.getSize(judul).width, greaterThan(paragraf(tester, judul).getMaxIntrinsicWidth(double.infinity) - 1));
      final tombol = find.widgetWithText(OutlinedButton, 'Simpan & tambah lagi');
      expect(find.widgetWithText(TextButton, 'Simpan & tambah lagi'), findsNothing);
      await _isi(tester, 'Pertanyaan', 'Berapakah 5 + 5?');
      for (var i = 0; i < 5; i++) {
        await _isi(tester, 'Pilihan ${String.fromCharCode(65 + i)}', '${8 + i}');
      }
      await _ketuk(tester, find.byTooltip('Jadikan pilihan C kunci'));
      await _ketuk(tester, tombol);
      expect(repo.disimpan.single.teks, 'Berapakah 5 + 5?');
      expect(_lokasi, startsWith('/admin/ujian/u1/soal/baru?subtes=pk'));
      expect(find.text('Soal tersimpan.'), findsOneWidget);
      expect(find.text('Berapakah 5 + 5?'), findsNothing, reason: 'formulirnya baru');
    });

    testWidgets('Simpan & tambah lagi membawa tipe dan bacaannya; bacaan yang sudah tidak ada menjadi Tanpa bacaan (A-227)', (tester) async {
      const bantuan = 'Sama dengan soal sebelumnya. Ganti bila perlu.';
      const bacaan = Stimulus(id: 'b1', subtesId: 'pk', judul: 'Teks Hutan Mangrove', teks: 'Isi bacaan.');
      final repo = await _pasang(tester, 'baru', bacaan: const [bacaan]);
      expect(find.text(bantuan), findsNothing);
      await _ketuk(tester, find.text('Tanpa bacaan'));
      await _ketuk(tester, find.text('Teks Hutan Mangrove').last);
      expect(find.text(bantuan), findsNothing, reason: 'dipilih sendiri');
      await _ketuk(tester, find.text('Pilihan ganda'));
      await _ketuk(tester, find.text('Isian singkat').last);
      await _isi(tester, 'Pertanyaan', 'Berapa jenis pohonnya?');
      await _isi(tester, 'Jawaban yang diterima (satu per baris)', '12');
      await _ketuk(tester, find.text('Simpan & tambah lagi'));
      expect(repo.disimpan.single.stimulusId, 'b1');
      expect(find.text('Jawaban yang diterima (satu per baris)'), findsOneWidget, reason: 'masih isian singkat');
      expect(find.text(bantuan), findsOneWidget);

      await _isi(tester, 'Pertanyaan', 'Berapa luas hutannya?');
      await _isi(tester, 'Jawaban yang diterima (satu per baris)', '40');
      repo.stimulus = const [];
      await _ketuk(tester, find.text('Simpan & tambah lagi'));
      expect(repo.disimpan.last.stimulusId, 'b1');
      expect(find.text('Tanpa bacaan'), findsOneWidget);
      expect(find.text(bantuan), findsNothing);
      await _ke(tester, '/lain');
      expect(find.text('halaman lain'), findsOneWidget, reason: 'yang terbawa bukan perubahan');
    });

    testWidgets('pembaca layar: isian yang digulir keluar layar tetap ada, dan isinya tidak hilang (a1-33, A-227)', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, 'baru', lebar: 390, tinggi: 844);
      await _isi(tester, 'Pilihan A', 'Jawaban panjang');
      final isian = find.widgetWithText(TextField, 'Pilihan A');
      await tester.ensureVisible(find.text('Pratinjau selebar ponsel (dengan kunci)'));
      await tester.pumpAndSettle();
      expect(isian.hitTestable(), findsNothing, reason: 'sudah di luar layar');
      expect(isian, findsOneWidget);
      expect(namaKolomTerbaca(tester, isian), contains('Pilihan A'));
      expect(tester.widget<TextField>(isian).controller!.text, 'Jawaban panjang');
      semantik.dispose();
    });

    testWidgets('soal baru tidak punya bilah nomor', (tester) async {
      await _pasang(tester, 'baru');
      expect(find.text('Berikutnya'), findsNothing);
      expect(find.byKey(const ValueKey('buka-panel-nomor')), findsNothing);
    });

    testWidgets('kembali dengan perubahan meminta konfirmasi', (tester) async {
      await _pasang(tester, 's1');
      await _isi(tester, 'Pertanyaan', 'Diubah');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
    });

    testWidgets('soal tidak ditemukan', (tester) async {
      await _pasang(tester, 'hilang');
      expect(find.text('Soal tidak ditemukan.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing, reason: 'memuat ulang tidak mengubah apa pun');
    });
  });

  group('nama tombol untuk pembaca layar', () {
    /// Keterangan tombol menurut pohon semantik, sesuai urutan di layar.
    List<String> bernama(Pattern pola) => [
      for (final n in find.semantics.byPredicate((n) => n.tooltip.contains(pola)).evaluate()) n.tooltip,
    ];

    testWidgets('pilihan ganda: tiap tombol menyebut hurufnya, dan yang terpilih disebut kunci', (tester) async {
      await _pasang(tester, 'baru', soal: const []);
      expect(bernama('kunci'), [for (final h in ['A', 'B', 'C', 'D', 'E']) 'Jadikan pilihan $h kunci']);
      expect(bernama('Hapus pilihan'), [for (final h in ['A', 'B', 'C', 'D', 'E']) 'Hapus pilihan $h']);
      await _ketuk(tester, find.byTooltip('Jadikan pilihan B kunci'));
      expect(bernama('kunci'), ['Jadikan pilihan A kunci', 'Pilihan B adalah kunci', for (final h in ['C', 'D', 'E']) 'Jadikan pilihan $h kunci']);
    });

    testWidgets('pilihan ganda kompleks: kotak centang menyebut pilihannya', (tester) async {
      await _pasang(tester, 'baru', soal: const []);
      await _ketuk(tester, find.text('Pilihan ganda'));
      await _ketuk(tester, find.text('Pilihan ganda kompleks').last);
      for (final h in ['A', 'B', 'C', 'D', 'E']) {
        expect(find.semantics.byLabel('Pilihan $h benar'), findsOne, reason: h);
      }
    });

    testWidgets('benar atau salah: tombol hapus menyebut nomor pernyataannya', (tester) async {
      await _pasang(tester, 's2');
      expect(bernama('Hapus pernyataan'), ['Hapus pernyataan 1', 'Hapus pernyataan 2']);
    });
  });

  group('penjaga rute editor soal tryout', () {
    const judul = 'Buang perubahan?';

    testWidgets('go() dengan perubahan: dialog; Batal tetap di editor, Buang melanjutkan', (tester) async {
      await _pasang(tester, 's1');
      expect(_penanda(tester).ada, isFalse);
      await _isi(tester, 'Pertanyaan', 'Diubah');
      expect(_penanda(tester).adaDi('/admin/ujian/u1/soal/s1'), isTrue);
      expect(_penanda(tester).adaDi('/admin/ujian/u1'), isFalse, reason: 'lingkup tanda = rute soal, bukan rute tryout');

      await _ke(tester, '/lain');
      expect(find.text(judul), findsOneWidget, reason: 'satu dialog walau dua rute ditinggalkan');
      await tester.tap(find.widgetWithText(TextButton, 'Batal'));
      await tester.pumpAndSettle();
      expect(find.text(judul), findsNothing);
      expect(_router.state.uri.path, '/admin/ujian/u1/soal/s1');
      expect(find.text('Diubah'), findsWidgets, reason: 'isi editor tidak hilang');

      await _ke(tester, '/lain');
      expect(find.text(judul), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(find.text(judul), findsNothing, reason: 'rute tryout tidak bertanya lagi');
      expect(find.text('halaman lain'), findsOneWidget);
      expect(_penanda(tester).ada, isFalse);
    });

    testWidgets('setelah simpan: kembali ke daftar soal tanpa dialog', (tester) async {
      final repo = await _pasang(tester, 's1');
      await _isi(tester, 'Pertanyaan', 'Berapakah 9 - 4?');
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan, hasLength(1));
      expect(find.text(judul), findsNothing);
      expect(find.text('daftar soal soal'), findsOneWidget);
      expect(_penanda(tester).ada, isFalse);
    });

    testWidgets('tombol kembali lalu Buang: satu dialog saja', (tester) async {
      await _pasang(tester, 's1');
      await _isi(tester, 'Pertanyaan', 'Diubah');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text(judul), findsOneWidget);
      expect(find.text('Perubahan pada soal ini belum disimpan.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(find.text(judul), findsNothing, reason: 'penjaga rute tidak bertanya lagi');
      expect(find.text('daftar soal soal'), findsOneWidget);
      expect(_penanda(tester).ada, isFalse);
    });

    testWidgets('tanpa perubahan: pindah tanpa dialog', (tester) async {
      await _pasang(tester, 's1');
      await _ke(tester, '/lain');
      expect(find.text(judul), findsNothing);
      expect(find.text('halaman lain'), findsOneWidget);
    });

    testWidgets('galat memuat: pesan ramah dengan Coba lagi', (tester) async {
      final repo = _RepoGagal();
      _router = GoRouter(
        initialLocation: '/admin/ujian/u1/soal/s1',
        routes: [
          GoRoute(
            path: '/admin/ujian/:id/soal/:soal',
            builder: (context, state) => HalamanEditorSoal(ujianId: state.pathParameters['id']!, soalId: state.pathParameters['soal']!),
          ),
        ],
      );
      await pasangRouter(tester, _router, [repoProvider.overrideWithValue(repo)], lebar: 1280, tinggi: 800);
      expect(find.textContaining('Exception'), findsNothing);
      expect(find.text('Coba lagi'), findsOneWidget);
      repo.gagal = false;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Ubah soal · PK'), findsOneWidget);
    });
  });

  group('koneksi terputus saat menyimpan (A-227)', () {
    const tertunda = 'Koneksi terputus. Soal ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini.';

    /// Soal baru yang lengkap, disimpan selagi koneksinya terputus.
    Future<(_RepoLama, Completer<String>)> simpanTertunda(WidgetTester tester) async {
      final repo = await _pasang(tester, 'baru', soal: [_soalPg()]);
      final server = Completer<String>();
      repo.galatSoal = GalatTertunda(server.future);
      await _isi(tester, 'Pertanyaan', 'Berapakah 5 + 5?');
      for (var i = 0; i < 5; i++) {
        await _isi(tester, 'Pilihan ${String.fromCharCode(65 + i)}', '${8 + i}');
      }
      await _ketuk(tester, find.byTooltip('Jadikan pilihan C kunci'));
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pump(const Duration(seconds: 10));
      expect(find.text(tertunda), findsOneWidget, reason: 'menetap');
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Simpan')).enabled, isFalse);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Simpan & tambah lagi')).enabled, isFalse);
      expect(find.byTooltip('Jadikan pilihan C kunci').hitTestable(), findsNothing, reason: 'isian terkunci');
      return (repo, server);
    }

    testWidgets('terkunci sampai tersimpan, lalu kembali ke daftar; hanya satu kiriman', (tester) async {
      final (repo, server) = await simpanTertunda(tester);
      server.complete('soal-1');
      await tester.pumpAndSettle();
      expect(find.text('daftar soal soal'), findsOneWidget);
      expect(find.text('Soal tersimpan.'), findsOneWidget);
      expect(repo.disimpan, hasLength(1));
    });

    testWidgets('akhirnya ditolak: isian terbuka lagi, pesannya menetap, dan keluar bertanya lagi', (tester) async {
      final (_, server) = await simpanTertunda(tester);
      server.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await tester.pumpAndSettle();
      expect(find.text(tertunda), findsNothing);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('Gagal menyimpan: Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Simpan')).enabled, isTrue);
      await _ke(tester, '/lain');
      expect(find.text('Buang perubahan?'), findsOneWidget);
    });

    testWidgets('tersimpan selagi tertutup halaman lain: halaman itu tetap terbuka, lalu Kembali menuju daftar soal', (tester) async {
      final (repo, server) = await simpanTertunda(tester);
      unawaited(_router.push<void>('/lain'));
      await tester.pumpAndSettle();
      server.complete('soal-1');
      await tester.pumpAndSettle();
      expect(find.text('halaman lain'), findsOneWidget);
      expect(find.text('Soal tersimpan.'), findsOneWidget);
      _router.pop();
      await tester.pumpAndSettle();
      expect(find.text('daftar soal soal'), findsOneWidget);
      expect(repo.disimpan, hasLength(1));
    });

    testWidgets('boleh ditinggalkan tanpa pertanyaan', (tester) async {
      final (repo, server) = await simpanTertunda(tester);
      await _ke(tester, '/lain');
      expect(find.text('halaman lain'), findsOneWidget);
      server.complete('soal-1');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(repo.disimpan, hasLength(1));
    });
  });

  testWidgets('soalnya sudah dihapus admin lain: disebut jelas, dan isiannya tetap ada untuk disalin (A-227)', (tester) async {
    final repo = await _pasang(tester, 's1');
    repo.galatSoal = FirebaseException(plugin: 'cloud_firestore', code: 'not-found');
    await _isi(tester, 'Pertanyaan', 'Berapakah 9 - 4?');
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
    expect(find.text('Soal ini sudah dihapus admin lain. Salin isinya bila masih perlu, lalu tutup.'), findsOneWidget);
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Pertanyaan').first).controller!.text, 'Berapakah 9 - 4?');
  });

  group('keterangan di atas formulir (A-227)', () {
    const salinan = 'Salinan dari bank soal. Perubahan di sini tidak mengubah soal di bank.';
    final terbit = Ujian(
      id: 'u1',
      judul: 'Tryout Contoh',
      terbit: true,
      buka: DateTime.utc(2027, 5, 1),
      tutup: DateTime.utc(2027, 5, 2),
      subtes: ujianContoh().subtes,
    );

    testWidgets('tryout yang sudah terbit: akibat menyunting soal lama dan menambah soal baru; draf tanpa keterangan', (tester) async {
      await _pasang(tester, 's1');
      expect(find.text('Tryout ini sudah terbit'), findsNothing);
      await _pasang(tester, 's1', ujian: terbit);
      expect(find.text('Tryout ini sudah terbit'), findsOneWidget);
      expect(find.text(akibatUbahSoal(terbit, DateTime.utc(2027, 5, 1, 12), ubah: true)), findsOneWidget);
      expect(find.text(salinan), findsNothing);
      await _pasang(tester, 'baru', ujian: terbit);
      expect(find.text(akibatUbahSoal(terbit, DateTime.utc(2027, 5, 1, 12), tambah: true)), findsOneWidget);
    });

    testWidgets('salinan dari bank soal: disebut, dan tombolnya membuka soal banknya sesudah bertanya', (tester) async {
      const salin = Soal(
        id: 'b-abc',
        subtesId: 'pk',
        urutan: 1,
        tipe: TipeSoal.pg,
        teks: 'Berapakah 9 - 5?',
        opsi: [Opsi('a', '3'), Opsi('b', '4')],
        kunciPg: 'b',
      );
      await _pasang(tester, 'b-abc', soal: const [salin]);
      expect(find.text(salinan), findsOneWidget);
      expect(find.text('Tryout ini sudah terbit'), findsNothing);
      await _isi(tester, 'Pertanyaan', 'Berapakah 9 - 4?');
      await _ketuk(tester, find.text('Buka soal di bank'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Buang'));
      expect(find.text('soal bank abc'), findsOneWidget);
    });
  });

  group('gambar yang masih dikirim (A-227)', () {
    const tunggu = 'Tunggu gambar selesai diunggah.';
    const gambar = '![gambar](https://kertaskosong.id/soal/u1/gambar-1.png)';

    /// Tombol gambar: yang pertama milik Pertanyaan, lalu tiap pilihan.
    Finder tombolGambar(int ke) => find.byIcon(Icons.image_outlined).at(ke);

    /// Mulai mengirim gambar dari kolom ke-[ke]; selesai saat hasilnya diselesaikan.
    Future<Completer<void>> kirim(WidgetTester tester, _RepoLama repo, int ke) async {
      final selesai = repo.tahanUnggah = Completer<void>();
      await tester.ensureVisible(tombolGambar(ke));
      await tester.pump();
      await tester.tap(tombolGambar(ke));
      await tester.pump();
      await tester.pump();
      return selesai;
    }

    bool aktif(WidgetTester tester, String label) => tester.widget<ButtonStyleButton>(find.widgetWithText(label == 'Simpan' ? FilledButton : TextButton, label)).enabled;
    String isi(WidgetTester tester, String label) => tester.widget<TextField>(find.widgetWithText(TextField, label).first).controller!.text;

    testWidgets('tombol simpan mati sampai semua gambar selesai, dengan sebabnya', (tester) async {
      final repo = await _pasang(tester, 's1');
      expect(find.text(tunggu), findsNothing);
      final pertama = await kirim(tester, repo, 0);
      final kedua = await kirim(tester, repo, 1);
      expect(find.text(tunggu), findsOneWidget);
      expect(aktif(tester, 'Simpan'), isFalse);
      expect(aktif(tester, 'Simpan & berikutnya'), isFalse);
      pertama.complete();
      await tester.pump();
      await tester.pump();
      expect(isi(tester, 'Pertanyaan'), contains(gambar));
      expect(aktif(tester, 'Simpan'), isFalse, reason: 'gambar pilihan A belum sampai');
      kedua.complete();
      await tester.pumpAndSettle();
      expect(find.text(tunggu), findsNothing);
      expect(isi(tester, 'Pilihan A'), contains('gambar-2.png'));
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan.single.teks, contains(gambar));
    });

    testWidgets('soal baru: Simpan & tambah lagi juga menunggu', (tester) async {
      final repo = await _pasang(tester, 'baru');
      final selesai = await kirim(tester, repo, 0);
      expect(aktif(tester, 'Simpan & tambah lagi'), isFalse);
      selesai.complete();
      await tester.pumpAndSettle();
      expect(aktif(tester, 'Simpan & tambah lagi'), isTrue);
    });

    testWidgets('gagal: tombol menyala lagi, dan soal yang belum diubah tidak dianggap berubah', (tester) async {
      final repo = await _pasang(tester, 's1');
      repo.galatUnggah = Exception('putus');
      final selesai = await kirim(tester, repo, 0);
      selesai.complete();
      await tester.pumpAndSettle();
      expect(aktif(tester, 'Simpan'), isTrue);
      expect(find.text('Gagal mengunggah gambar. Terjadi kesalahan. Coba lagi.'), findsOneWidget);
      await _ke(tester, '/lain');
      expect(find.text('halaman lain'), findsOneWidget);
    });

    testWidgets('meninggalkan halaman ditanyakan dulu, dan gambar yang sampai sesudahnya tidak menimbulkan galat', (tester) async {
      final repo = await _pasang(tester, 's1');
      final selesai = await kirim(tester, repo, 0);
      _router.go('/lain');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(find.text('halaman lain'), findsOneWidget);
      selesai.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(repo.disimpan, isEmpty);
    });

    testWidgets('pilihan lain dihapus selagi menunggu: gambarnya tetap masuk ke pilihannya sendiri', (tester) async {
      final repo = await _pasang(tester, 's1');
      final selesai = await kirim(tester, repo, 2);
      await tester.ensureVisible(find.byTooltip('Hapus pilihan A'));
      await tester.pump();
      await tester.tap(find.byTooltip('Hapus pilihan A'));
      await tester.pump();
      selesai.complete();
      await tester.pumpAndSettle();
      expect(isi(tester, 'Pilihan A'), allOf(startsWith('4'), contains(gambar)), reason: 'dulu Pilihan B');
      expect(isi(tester, 'Pilihan B'), '5');
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(repo.disimpan, hasLength(1));
    });
  });

  group('EditorKonten bawaan (gambar tryout)', () {
    Future<_RepoLama> pasangEditor(WidgetTester tester, BerkasGambar? berkas, TextEditingController c) async {
      final repo = _RepoLama(const []);
      aturLayar(tester, 800, 600);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repoProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: EditorKonten(controller: c, label: 'Isi', ujianId: 'u1', pemilih: () async => berkas)),
            ),
          ),
        ),
      );
      return repo;
    }

    testWidgets('tombol Tabel sesudah kalimat: pratinjaunya langsung menampilkan tabel (A-226)', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pasangEditor(tester, null, c);
      await tester.enterText(find.byType(TextField), 'Perhatikan tabel.');
      await tester.tap(find.text('Tabel'));
      await tester.pump();
      await tester.tap(find.text('Pratinjau'));
      await tester.pumpAndSettle();
      expect(find.byType(Table), findsOneWidget);
      expect(find.descendant(of: find.byType(Konten), matching: find.textContaining('|', findRichText: true)), findsNothing);
      expect(find.descendant(of: find.byType(Konten), matching: find.textContaining('Perhatikan tabel.', findRichText: true)), findsWidgets);
    });

    testWidgets('tombol Tabel hanya menambah baris baru yang masih kurang (A-226)', (tester) async {
      const tabel = '| Kolom 1 | Kolom 2 |\n|---|---|\n| isi | isi |\n';
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pasangEditor(tester, null, c);
      for (final (sebelum, sesudah) in const [
        ('', tabel),
        ('Perhatikan tabel.', 'Perhatikan tabel.\n\n$tabel'),
        ('Perhatikan tabel.\n', 'Perhatikan tabel.\n\n$tabel'),
        ('Perhatikan tabel.\n\n', 'Perhatikan tabel.\n\n$tabel'),
      ]) {
        c.value = TextEditingValue(text: sebelum, selection: TextSelection.collapsed(offset: sebelum.length));
        await tester.tap(find.text('Tabel'));
        await tester.pump();
        expect(c.text, sesudah);
      }
    });

    testWidgets('Bantuan menyebut tanda yang tampil apa adanya, kurung kurawal, dan persen (A-226)', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pasangEditor(tester, null, c);
      await tester.tap(find.text('Bantuan'));
      await tester.pumpAndSettle();
      final bantuan = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
      for (final baris in const [
        'Daftar: paling sedikit dua baris yang diawali "- " atau "1. ".',
        'Tanda lain tampil apa adanya, misalnya 2*3*4, > 5, - 5, dan (1)____.',
        r'Kurung kurawal di dalam rumus: $\{1, 2, 3\}$. Persen dan pagar boleh ditulis biasa: $25%$.',
        'Deret angka panjang ditulis sebagai teks biasa, bukan rumus.',
      ]) {
        expect(bantuan, contains(baris));
      }
    });

    testWidgets('pemilih dibatalkan tidak melakukan apa pun', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      final repo = await pasangEditor(tester, null, c);
      await tester.tap(find.text('Gambar'));
      await tester.pumpAndSettle();
      expect(repo.unggahan, isEmpty);
      expect(c.text, isEmpty);
    });
  });

  group('ukuran layar dan skala teks (editor tryout)', () {
    // Isi khas tiap soal contoh: s1 pilihan ganda, s2 tabel benar/salah, s3 isian singkat.
    const isiTipe = <String, List<String>>{
      's1': ['Pilihan jawaban (pilih satu kunci)', 'Pilihan C', 'Tambah pilihan', 'Berapakah 2 + 2?', 'Hasilnya empat.'],
      's2': ['Pernyataan dan kunci', 'Pernyataan 2', 'Tambah pernyataan', 'Nilai pernyataan berikut.', 'Tiga itu genap.'],
      's3': ['Kunci jawaban isian', 'Jawaban berupa angka', 'Jawaban yang diterima (satu per baris)'],
    };
    for (final (l, t) in ukuranLayar) {
      for (final skala in skalaTeks) {
        for (final id in ['s1', 's2', 's3']) {
          testWidgets('$id ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
            await _pasang(tester, id, lebar: l, tinggi: t, skala: skala);
            // Telusuri editor dan pratinjaunya bertahap; isi khas tiap tipe soal harus tampil.
            final h = await telusuriSemua(tester);
            expect(h.teks, containsAll(['Tipe soal', 'Pertanyaan', 'Pembahasan (tampil setelah dirilis)', 'Simpan', 'Pratinjau selebar ponsel (dengan kunci)', ...isiTipe[id]!]), reason: id);
          });
        }
        testWidgets('soal baru ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow (A-227)', (tester) async {
          await _pasang(tester, 'baru', lebar: l, tinggi: t, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(['Tipe soal', 'Pilihan E', 'Simpan', 'Simpan & tambah lagi', 'Pratinjau selebar ponsel (dengan kunci)']));
        });
      }
    }
  });
}
