import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/olahan_skor.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/olahan_skor/histogram_skor.dart';
import 'package:portal/halaman/admin/olahan_skor/kartu_olahan_skor.dart';
import 'package:portal/halaman/admin/status_tryout.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/providers_pendaftar.dart' show unduhTeksProvider;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../../bimbel/rute/bantu_rute.dart';
import 'olahan_contoh.dart';

// Kartu pratinjau skor IRT di tab Hasil (A-189): keadaan, peringatan, histogram, rincian, dan tindakan admin.

final _terbitkan = find.byKey(const ValueKey('terbitkan-skor'));
final _tahan = find.byKey(const ValueKey('tahan-skor'));
final _tarik = find.byKey(const ValueKey('tarik-skor'));
final _unduh = find.byKey(const ValueKey('unduh-olahan'));

final _waktuTerbit = DateTime.utc(2027, 5, 2, 4);

typedef _Unduhan = ({String nama, String isi, String mime});

class _Hasil {
  final FungsiSkorPalsu fungsi = FungsiSkorPalsu();
  final List<_Unduhan> unduhan = [];
}

Future<_Hasil> _pasang(
  WidgetTester tester, {
  Map<String, Object?>? olahan,
  Ujian? ujian,
  bool tutup = true,
  bool menghitung = false,
  double lebar = 1280,
  double tinggi = 900,
  double skala = 1.0,
}) async {
  final hasil = _Hasil();
  aturLayar(tester, lebar, tinggi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        olahanSkorProvider.overrideWith((ref, id) => Stream.value(olahan == null ? null : OlahanSkor.dariMap(olahan))),
        fungsiProvider.overrideWithValue(hasil.fungsi),
        unduhTeksProvider.overrideWithValue((nama, isi, {mime = ''}) async => hasil.unduhan.add((nama: nama, isi: isi, mime: mime))),
      ],
      child: MaterialApp(
        builder: skalaBuilder(skala),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: KartuOlahanSkor(ujian: ujian ?? ujianIrt(), tutup: tutup, menghitung: menghitung),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return hasil;
}

Future<void> _ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

bool _aktif(WidgetTester tester, Finder f) => tester.widget<ButtonStyleButton>(f).onPressed != null;

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('keadaan', () {
    testWidgets('belum dihitung: langkah berikutnya, tanpa tombol', (tester) async {
      await _pasang(tester);
      expect(find.text('Belum dihitung'), findsOneWidget);
      expect(find.textContaining('Tekan Hitung skor'), findsOneWidget);
      for (final f in [_terbitkan, _tahan, _tarik, _unduh]) {
        expect(f, findsNothing);
      }
      await _pasang(tester, tutup: false);
      expect(find.textContaining('Setelah tryout ditutup, tekan Hitung skor'), findsOneWidget);
    });

    testWidgets('belum dihitung tetapi skor cara lama masih tampil ke peserta: bisa ditarik', (tester) async {
      await _pasang(tester, ujian: ujianIrt(skorDihitung: _waktuTerbit, skorMetode: MetodeSkor.bobot));
      expect(find.textContaining('masih memakai Bobot kesulitan (cara lama)'), findsOneWidget);
      expect(_tarik, findsOneWidget);
    });

    testWidgets('pratinjau: status dengan kata, keterangan, dan catatan cara membaca skor', (tester) async {
      await _pasang(tester, olahan: olahanContoh());
      expect(find.text('Pratinjau'), findsOneWidget);
      expect(find.text('Hijau: tidak ada masalah'), findsOneWidget);
      expect(find.textContaining('oleh Admin Contoh'), findsOneWidget);
      expect(find.textContaining('Peserta belum melihat pratinjau ini.'), findsOneWidget);
      expect(find.text('Pemeriksaan otomatis tidak menemukan masalah.'), findsOneWidget);
      expect(find.textContaining('Skor Tryout 1 dan Tryout 2 tidak bisa dibandingkan langsung'), findsOneWidget);
      expect(find.textContaining('selisih skor yang kecil tidak banyak berarti'), findsOneWidget);
      expect(_aktif(tester, _terbitkan), isTrue);
      expect(_tarik, findsNothing, reason: 'belum ada skor yang tampil ke peserta');
    });

    testWidgets('ditahan: catatan tampil, masih bisa diterbitkan', (tester) async {
      await _pasang(tester, olahan: olahanContoh(lain: {'keadaan': 'ditahan', 'catatanTahan': 'PU nomor 3 aneh'}));
      expect(find.text('Ditahan'), findsOneWidget);
      expect(find.text('PU nomor 3 aneh'), findsOneWidget);
      expect(find.text('Ubah catatan developer'), findsOneWidget);
      expect(_aktif(tester, _terbitkan), isTrue);
    });

    testWidgets('terbit: tanpa Terbitkan dan Tahan, bisa ditarik', (tester) async {
      await _pasang(
        tester,
        ujian: ujianIrt(skorDihitung: _waktuTerbit),
        olahan: olahanContoh(lain: {'keadaan': 'terbit', 'terbit': {'versi': 'v2', 'oleh': 'Admin'}}),
      );
      expect(find.text('Terbit'), findsOneWidget);
      expect(_terbitkan, findsNothing);
      expect(_tahan, findsNothing);
      expect(_tarik, findsOneWidget);
      expect(find.textContaining('versi sebelumnya'), findsNothing);
      expect(find.textContaining('Peserta belum melihat'), findsNothing);
    });

    testWidgets('dihitung ulang sesudah terbit: skor terbit memakai versi sebelumnya', (tester) async {
      await _pasang(
        tester,
        ujian: ujianIrt(skorDihitung: _waktuTerbit),
        olahan: olahanContoh(lain: {'terbit': {'versi': 'v1', 'oleh': 'Admin'}}),
      );
      expect(find.textContaining('Skor terbit memakai versi sebelumnya'), findsOneWidget);
      expect(_terbitkan, findsOneWidget);
      expect(_tarik, findsOneWidget);
    });

    testWidgets('penerbitan terputus: diperingatkan, bisa diterbitkan lagi atau ditarik', (tester) async {
      await _pasang(tester, ujian: ujianIrt(skorDihitung: _waktuTerbit), olahan: olahanContoh());
      expect(find.textContaining('Penerbitan sebelumnya belum selesai'), findsOneWidget);
      expect(find.textContaining('Peserta belum melihat'), findsNothing);
      expect(_aktif(tester, _terbitkan), isTrue);
      expect(_aktif(tester, _tarik), isTrue);
    });

    testWidgets('diolah developer: catatannya tampil, model dan soal dianulir terbaca', (tester) async {
      await _pasang(
        tester,
        olahan: olahanContoh(
          lain: {
            'sumber': 'developer',
            'oleh': 'developer',
            'catatanSumber': 'PU nomor 2 dianulir.',
            'subtes': [
              subtesContoh('pu', model: 'luar', soal: [soalContoh('pu-1', 1), soalContoh('pu-2', 2, benar: 0, dayaBeda: null, disajikan: 0, tanda: 'kuning')]),
            ],
          },
        ),
      );
      expect(find.textContaining('Diolah developer 2 Mei 2027'), findsOneWidget);
      expect(find.text('PU nomor 2 dianulir.'), findsOneWidget);
      expect(find.text('Tidak ada soal yang ditandai.'), findsOneWidget, reason: 'soal dianulir tidak perlu diperiksa');
      await _ketuk(tester, find.text('Penalaran Umum'));
      expect(find.text('Diolah developer di luar portal.'), findsOneWidget);
      expect(find.text('Dianulir: nomor 2. Tidak dihitung di skor.'), findsOneWidget);
      expect(find.text('Ketidakpastian skor'), findsNothing);
      expect(find.text('0%'), findsNothing);
    });

    testWidgets('gagal memuat: pesan ramah dan Coba lagi', (tester) async {
      var gagal = true;
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            olahanSkorProvider.overrideWith((ref, id) => gagal ? Stream<OlahanSkor?>.error(Exception('permission-denied')) : Stream.value(null)),
          ],
          child: MaterialApp(home: Scaffold(body: KartuOlahanSkor(ujian: ujianIrt(), tutup: true))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Exception'), findsNothing);
      gagal = false;
      await _ketuk(tester, find.text('Coba lagi'));
      expect(find.text('Belum dihitung'), findsOneWidget);
    });
  });

  group('pemeriksaan', () {
    final periksa = olahanContoh(
      lain: {
        'status': 'merah',
        'peringatan': [
          {'tingkat': 'kuning', 'kode': 'curiga-kunci', 'subtesId': 'pk', 'soalId': null, 'pesan': 'Peserta sedikit.'},
          {'tingkat': 'merah', 'kode': 'curiga-kunci', 'subtesId': 'pu', 'soalId': 'pu-3', 'pesan': 'Periksa kuncinya.'},
        ],
        'subtes': [
          subtesContoh('pu', lembarKosong: 2, soal: [soalContoh('pu-1', 1), soalContoh('pu-3', 3, benar: 0.18, dayaBeda: -0.21, tanda: 'merah')]),
          subtesContoh('pk', model: 'rasch', soal: [soalContoh('pk-7', 7, benar: 0.97, dayaBeda: 0.05, tanda: 'kuning')]),
        ],
      },
    );

    testWidgets('peringatan merah lebih dulu, dengan subtes dan nomor soalnya', (tester) async {
      await _pasang(tester, olahan: periksa);
      expect(find.text('Merah: ada masalah serius'), findsOneWidget);
      final merah = find.text('Merah · PU nomor 3');
      final kuning = find.text('Kuning · PK');
      expect(tester.getTopLeft(merah).dy, lessThan(tester.getTopLeft(kuning).dy));
      expect(find.text('Periksa kuncinya.'), findsOneWidget);
    });

    testWidgets('daftar peringatan panjang dipotong dan bisa dibuka', (tester) async {
      await _pasang(
        tester,
        olahan: olahanContoh(
          lain: {
            'status': 'kuning',
            'peringatan': [for (var i = 1; i <= 9; i++) {'tingkat': 'kuning', 'kode': 'x', 'subtesId': null, 'soalId': null, 'pesan': 'Pesan $i'}],
          },
        ),
      );
      expect(find.text('Pesan 7'), findsNothing);
      await _ketuk(tester, find.text('Tampilkan semua 9 peringatan'));
      expect(find.text('Pesan 9'), findsOneWidget);
    });

    testWidgets('tabel soal: hanya yang ditandai, dengan bagian benar, daya beda, dan artinya', (tester) async {
      await _pasang(tester, olahan: periksa);
      final tabel = tester.widget<DataTable>(find.byType(DataTable));
      expect([for (final r in tabel.rows) (r.cells.first.child as Text).data], ['PU nomor 3', 'PK nomor 7']);
      expect(find.text('18%'), findsOneWidget);
      expect(find.text('-0,21'), findsOneWidget);
      expect(find.textContaining('Daya beda negatif berarti periksa kuncinya, belum tentu kuncinya salah.'), findsOneWidget);
    });

    testWidgets('rincian subtes: cara hitung, keandalan, dan ketidakpastian dalam kata biasa', (tester) async {
      await _pasang(tester, olahan: periksa);
      await _ketuk(tester, find.text('Penalaran Umum'));
      expect(find.textContaining('IRT dua parameter'), findsOneWidget);
      expect(find.text('Ditambah 2 lembar tanpa jawaban, bernilai 200.'), findsOneWidget);
      expect(find.text('11,6 dari 20'), findsOneWidget);
      expect(find.text('0,78'), findsOneWidget);
      expect(find.text('± 46 poin'), findsOneWidget);
      expect(find.byType(HistogramSkor), findsNWidgets(2));
      await _ketuk(tester, find.text('Pengetahuan Kuantitatif'));
      expect(find.textContaining('Rasch: hanya tingkat kesulitan soal'), findsOneWidget);
    });

    testWidgets('skor penuh ditulis 1000, tanpa titik ribuan (A-224)', (tester) async {
      final penuh = {...ringkasanContoh(), 'maks': 1000};
      await _pasang(tester, olahan: olahanContoh(peserta: 1, lain: {'gabungan': penuh, 'subtes': [{...subtesContoh('pu'), 'skor': penuh}]}));
      expect(find.text('Rata-rata 500, terendah 232, tertinggi 1000.'), findsOneWidget);
      expect(find.text('120 peserta · skor 232 sampai 1000'), findsOneWidget);
    });

    testWidgets('subtes tanpa skor skala: tidak ada rata-rata, dan konfirmasi terbit menyebutnya', (tester) async {
      final hasil = await _pasang(
        tester,
        olahan: olahanContoh(
          peserta: 3,
          lain: {
            'status': 'kuning',
            'gabungan': ringkasanContoh(peserta: 0),
            'subtes': [subtesContoh('pu'), subtesContoh('pk', model: 'mentah', peserta: 30)],
            'skor': [for (var i = 1; i <= 3; i++) pesertaContoh(i, tanpaSkor: true)],
          },
        ),
      );
      expect(find.textContaining('Tidak ada skor rata-rata'), findsOneWidget);
      expect(find.byType(HistogramSkor), findsNothing);
      expect(find.text('Tanpa skor'), findsNWidgets(3));
      await _ketuk(tester, find.text('Pengetahuan Kuantitatif'));
      expect(find.text('Tanpa skor skala: peserta kurang dari 50.'), findsOneWidget);
      await _ketuk(tester, _terbitkan);
      expect(find.textContaining('Subtes PK tidak punya skor skala'), findsOneWidget);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan'));
      expect(hasil.fungsi.panggilan, ['terbitkan u1 v2 paksa=false']);
    });
  });

  group('peserta', () {
    testWidgets('sepuluh teratas dan terbawah tanpa nama berulang', (tester) async {
      await _pasang(tester, olahan: olahanContoh());
      expect(find.text('10 teratas'), findsOneWidget);
      expect(find.text('10 terbawah'), findsOneWidget);
      expect(find.text('1. Peserta 1'), findsOneWidget);
      expect(find.text('Skor 699,00'), findsOneWidget);
      expect(find.text('59 benar'), findsOneWidget);
      expect(find.text('25. Peserta 25'), findsOneWidget);
      expect(find.text('12. Peserta 12'), findsNothing);

      await _pasang(tester, olahan: olahanContoh(peserta: 13));
      expect(find.text('3 terbawah'), findsOneWidget);
      expect(find.text('10. Peserta 10'), findsOneWidget);
      await _pasang(tester, olahan: olahanContoh(peserta: 4));
      expect(find.text('4 teratas'), findsOneWidget);
      expect(find.textContaining('terbawah'), findsNothing);
    });

    testWidgets('yang skor dan jumlah benarnya sama berbagi nomor, seperti di tabel hasil (A-226)', (tester) async {
      Map<String, Object?> peserta(int i, double rata, int benar) => {...pesertaContoh(i), 'rata': rata, 'benar': benar};
      final skor = [peserta(1, 700, 50), peserta(2, 650, 45), peserta(3, 650, 45), peserta(4, 650, 44), for (var i = 5; i <= 23; i++) pesertaContoh(i), peserta(24, 300, 9), peserta(25, 300, 9)];
      await _pasang(tester, olahan: olahanContoh(lain: {'skor': skor}));
      for (final t in ['1. Peserta 1', '2. Peserta 2', '2. Peserta 3', '4. Peserta 4', '24. Peserta 24', '24. Peserta 25']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      await _ketuk(tester, find.byKey(const ValueKey('semua-peserta-olahan')));
      await tester.enterText(find.byKey(const ValueKey('cari-peserta-olahan')), 'p003');
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('2. Peserta 3')), findsOneWidget);
    });

    testWidgets('semua peserta: cari nama atau kode, urutan tetap peringkat', (tester) async {
      await _pasang(tester, olahan: olahanContoh());
      await _ketuk(tester, find.byKey(const ValueKey('semua-peserta-olahan')));
      expect(find.text('Menampilkan 25 dari 25 peserta.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('cari-peserta-olahan')), 'p012');
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      expect(find.descendant(of: dialog, matching: find.text('12. Peserta 12')), findsOneWidget);
      expect(find.text('Kode P012 · PU 698 (28 benar) · PK tidak dikerjakan'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('cari-peserta-olahan')), 'zzz');
      await tester.pumpAndSettle();
      expect(find.textContaining('Tidak ada yang cocok'), findsOneWidget);
    });
  });

  group('terbitkan', () {
    testWidgets('hijau: konfirmasi biasa, versi yang tampil dikirim', (tester) async {
      final hasil = await _pasang(tester, olahan: olahanContoh());
      await _ketuk(tester, _terbitkan);
      expect(find.byType(TextField), findsNothing);
      await _ketuk(tester, find.text('Batal'));
      expect(hasil.fungsi.panggilan, isEmpty);
      await _ketuk(tester, _terbitkan);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan'));
      expect(hasil.fungsi.panggilan, ['terbitkan u1 v2 paksa=false']);
      expect(find.text('Skor 25 peserta diterbitkan.'), findsOneWidget);
    });

    testWidgets('merah: harus mengetik, lalu paksa dikirim', (tester) async {
      final hasil = await _pasang(tester, olahan: olahanContoh(lain: {'status': 'merah'}));
      await _ketuk(tester, _terbitkan);
      final ya = find.widgetWithText(FilledButton, 'Terbitkan');
      expect(_aktif(tester, ya), isFalse);
      await tester.enterText(find.byType(TextField), 'terbitkan');
      await tester.pumpAndSettle();
      await _ketuk(tester, ya);
      expect(hasil.fungsi.panggilan, ['terbitkan u1 v2 paksa=true']);
    });

    testWidgets('perhitungan tidak stabil: mati dengan penjelasan, Tahan tetap bisa', (tester) async {
      await _pasang(tester, olahan: olahanContoh(lain: {'status': 'merah', 'bisaTerbit': false}));
      expect(_aktif(tester, _terbitkan), isFalse);
      expect(find.textContaining('perhitungannya tidak stabil'), findsOneWidget);
      expect(_aktif(tester, _tahan), isTrue);
    });

    testWidgets('tryout dibuka lagi: terbit dan unduh mati dengan penjelasan', (tester) async {
      await _pasang(tester, olahan: olahanContoh(), tutup: false);
      expect(_aktif(tester, _terbitkan), isFalse);
      expect(_aktif(tester, _unduh), isFalse);
      expect(find.textContaining('Tryout sedang dibuka lagi.'), findsOneWidget);
    });

    testWidgets('sedang dihitung ulang: semua tindakan mati', (tester) async {
      await _pasang(tester, olahan: olahanContoh(), menghitung: true);
      for (final f in [_terbitkan, _tahan, _unduh]) {
        expect(_aktif(tester, f), isFalse);
      }
    });

    testWidgets('ditolak server: pesannya tampil dan tombol hidup lagi', (tester) async {
      final hasil = await _pasang(tester, olahan: olahanContoh());
      hasil.fungsi.galat = const GalatBimbel(kode: 'failed-precondition', pesan: 'Pratinjau sudah diperbarui. Periksa lagi hasil yang baru.');
      await _ketuk(tester, _terbitkan);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan'));
      expect(find.text('Pratinjau sudah diperbarui. Periksa lagi hasil yang baru.'), findsOneWidget);
      expect(_aktif(tester, _terbitkan), isTrue);
    });
  });

  testWidgets('tahan: catatan wajib, dirapikan, paling banyak 500 karakter', (tester) async {
    final hasil = await _pasang(tester, olahan: olahanContoh());
    await _ketuk(tester, _tahan);
    final kolom = find.byKey(const ValueKey('catatan-tahan'));
    await tester.enterText(kolom, '   ');
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Tahan'));
    expect(find.text('Catatan wajib diisi.'), findsOneWidget);
    expect(hasil.fungsi.panggilan, isEmpty);
    await tester.enterText(kolom, 'x' * 600);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(kolom).controller!.text, hasLength(500));
    await tester.enterText(kolom, ' Skor PU rendah ');
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Tahan'));
    expect(hasil.fungsi.panggilan, ['tahan u1 v2 "Skor PU rendah"']);
  });

  testWidgets('tarik: konfirmasi menyebut hadiah dan kabar yang tidak berubah', (tester) async {
    final hasil = await _pasang(
      tester,
      ujian: ujianIrt(skorDihitung: _waktuTerbit),
      olahan: olahanContoh(lain: {'keadaan': 'terbit', 'terbit': {'versi': 'v2'}}),
    );
    await _ketuk(tester, _tarik);
    expect(find.textContaining('Poin yang sudah diberikan sebagai hadiah dan kabar yang sudah dikirim tidak ikut berubah.'), findsOneWidget);
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Tarik'));
    expect(hasil.fungsi.panggilan, ['tarik u1']);
    expect(find.text('Skor 25 peserta ditarik.'), findsOneWidget);
  });

  testWidgets('unduh data olahan: satu berkas CSV tanpa nama peserta', (tester) async {
    final hasil = await _pasang(tester, olahan: olahanContoh());
    hasil.fungsi.matriks = MatriksSkor(
      versi: 'v2',
      soal: const [(id: 'pu-1', subtesId: 'pu', nomor: 1), (id: 'pk-7', subtesId: 'pk', nomor: 7)],
      baris: [for (var i = 1; i <= 25; i++) (kode: 'P${'$i'.padLeft(3, '0')}', nilai: '1k')],
    );
    await _ketuk(tester, _unduh);
    expect(hasil.fungsi.panggilan, ['matriks u1 v2']);
    final (:nama, :isi, :mime) = hasil.unduhan.single;
    expect((nama, mime), ('data-olahan-Tryout-Contoh.csv', 'text/csv'));
    expect(isi, startsWith('kode;pu-1;pk-7\nP001;1;k\n'));
    expect(isi, isNot(contains('Peserta')));
    expect(isi, isNot(contains('uid')));
    expect(isi, isNot(contains('SMA')));
  });

  group('histogram', () {
    const kotak = [1, 3, 8, 14, 20, 24, 22, 14, 8, 4, 1, 0, 0, 0, 0, 0];

    Future<void> pasang(WidgetTester tester, {double lebar = 390, double skala = 1.0, List<int> isi = kotak}) async {
      aturLayar(tester, lebar, 844);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          builder: skalaBuilder(skala),
          home: Scaffold(body: SingleChildScrollView(child: HistogramSkor(judul: 'Sebaran skor', kotak: isi))),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder grafik() => find.descendant(of: find.byType(HistogramSkor), matching: find.byType(CustomPaint));

    test('rentang kotak', () {
      expect((rentangKotak(0), rentangKotak(5), rentangKotak(15)), ('200-249', '450-499', '950-1000'));
    });

    testWidgets('ketuk dan tunjuk menampilkan jumlah satu kotak', (tester) async {
      await pasang(tester);
      expect(find.text('Ketuk satu batang untuk melihat jumlahnya.'), findsOneWidget);
      final kotakGrafik = tester.getRect(grafik());
      await tester.tapAt(kotakGrafik.centerRight - const Offset(16, 0));
      await tester.pumpAndSettle();
      expect(find.text('Skor 950-1000: 0 peserta'), findsOneWidget);

      final tetikus = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(tetikus.removePointer);
      await tetikus.addPointer(location: kotakGrafik.centerLeft + const Offset(1, 0));
      await tetikus.moveTo(kotakGrafik.centerLeft + const Offset(2, 0));
      await tester.pumpAndSettle();
      expect(find.text('Skor 200-249: 1 peserta'), findsOneWidget);
    });

    testWidgets('pembaca layar mendapat semua jumlah', (tester) async {
      final semantik = tester.ensureSemantics();
      await pasang(tester);
      expect(find.bySemanticsLabel(RegExp(r'Sebaran skor\. skor 200 sampai 249: 1 peserta, .*skor 700 sampai 749: 1 peserta\.$')), findsOneWidget);
      await pasang(tester, isi: List.filled(16, 0));
      expect(find.bySemanticsLabel('Sebaran skor. Belum ada peserta.'), findsOneWidget);
      semantik.dispose();
    });

    for (final lebar in [320.0, 390.0, 1280.0]) {
      for (final skala in [1.0, 2.0, 3.0]) {
        testWidgets('tanpa galat pada lebar $lebar, skala teks $skala', (tester) async {
          for (final isi in [kotak, List.filled(16, 0), List.filled(16, 1500)]) {
            await pasang(tester, lebar: lebar, skala: skala, isi: isi);
            await tester.tapAt(tester.getRect(grafik()).center);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        });
      }
    }
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('kartu dan dialog peserta tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(
          tester,
          lebar: lebar,
          tinggi: tinggi,
          skala: skala,
          ujian: ujianIrt(skorDihitung: _waktuTerbit),
          olahan: olahanContoh(
            lain: {
              'status': 'merah',
              'bisaTerbit': false,
              'terbit': {'versi': 'v1'},
              'keadaan': 'ditahan',
              'catatanTahan': 'Catatan panjang untuk developer. ' * 6,
              'peringatan': [
                {'tingkat': 'merah', 'kode': 'x', 'subtesId': 'pu', 'soalId': 'pu-3', 'pesan': 'Peserta yang nilainya tinggi justru lebih sering salah di soal ini.'},
              ],
              'subtes': [
                subtesContoh('pu', lembarKosong: 3, soal: [soalContoh('pu-3', 3, dayaBeda: -0.2, tanda: 'merah')]),
                subtesContoh('pk', model: 'mentah', peserta: 20),
              ],
            },
          ),
        );
        await _ketuk(tester, find.text('Penalaran Umum'));
        expect(tester.takeException(), isNull);
        await _ketuk(tester, find.byKey(const ValueKey('semua-peserta-olahan')));
        expect(tester.takeException(), isNull);
        await _ketuk(tester, find.widgetWithText(FilledButton, 'Tutup'));
        await _ketuk(tester, _tahan);
        expect(tester.takeException(), isNull);
      });
    }
  }

  group('teks status tryout', () {
    final tutup = DateTime.utc(2027, 5, 3);

    test('soal tambahan pada metode IRT tidak memengaruhi skor peserta yang tidak mendapatnya', () {
      expect(akibatUbahSoal(ujianIrt(), tutup, tambah: true), contains('tidak memengaruhi skor'));
      expect(akibatUbahSoal(ujianIrt(), DateTime.utc(2027, 5, 1, 12), tambah: true), contains('tidak dihitung di skor mereka'));
      expect(akibatUbahSoal(ujianIrt(skorDihitung: _waktuTerbit), tutup, hapus: true), contains('terbitkan lagi'));
    });

    test('mengubah soal: versi lama selama belum ditutup, kunci baru, dan hitung ulang bila sudah berskor (A-227)', () {
      const lama = 'Peserta yang sedang mengerjakan melihat versi lama sampai halamannya dimuat ulang.';
      const kunci = 'Kunci baru dipakai untuk semua jawaban, termasuk yang sudah dikumpulkan, saat skor dihitung.';
      final buka = DateTime.utc(2027, 5, 1, 12);
      final bobot = Ujian(id: 'u', judul: 'T', terbit: true, buka: DateTime.utc(2027, 5, 1), tutup: DateTime.utc(2027, 5, 2));
      expect(bobot.pengaturan.metodeSkor, MetodeSkor.bobot);
      for (final u in [ujianIrt(), bobot]) {
        expect(akibatUbahSoal(u, buka, ubah: true), '$lama $kunci');
        expect(akibatUbahSoal(u, tutup, ubah: true), kunci);
      }
      expect(
        akibatUbahSoal(ujianIrt(skorDihitung: _waktuTerbit), tutup, ubah: true),
        '$kunci Skor sudah terbit: tekan "Hitung ulang skor" di tab Hasil, lalu terbitkan lagi supaya perubahan ini masuk ke skor peserta.',
      );
    });

    test('belum ada skor: langkah berikutnya menurut metode', () {
      expect(pesanBelumAdaSkor(ujianIrt()), contains('Terbitkan skor'));
      expect(pesanBelumAdaSkor(ujianIrt(skorDihitung: _waktuTerbit)), contains('tanpa skor rata-rata'));
      final lama = Ujian(id: 'u', judul: 'T', terbit: true, buka: DateTime.utc(2027), tutup: DateTime.utc(2027, 2));
      expect(pesanBelumAdaSkor(lama), 'Hitung skor dulu di halaman Hasil tryout.');
    });
  });
}
