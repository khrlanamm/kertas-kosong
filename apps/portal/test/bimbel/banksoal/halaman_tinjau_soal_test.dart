import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/model.dart' show Soal, Subtes, TipeSoal, Ujian;
import 'package:portal/layanan/batas_tulis.dart' show GalatTertunda, galatTulisTertunda;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/widget/bilah_nomor.dart';
import 'package:portal/widget/editor_konten.dart';
import 'package:portal/widget/kotak_nomor.dart';
import 'package:portal/widget/umum.dart' show Label;

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_bank.dart';
import '../bantu/bantu_telusur.dart';

SoalBank _diajukan() => butirBank('pilihan ganda draf', id: 'd1', timpa: {'status': 'diajukan', 'teks': 'Berapakah hasil 6 kali 7?', 'pembahasan': 'Enam kali tujuh sama dengan empat puluh dua.'});
SoalBank _diajukanTanpaKunci() => butirBank('pilihan ganda draf', id: 'd2', timpa: {'status': 'diajukan', 'kunci': ''});
SoalBank _revisi() => butirBank('pilihan ganda draf', id: 'r1', timpa: {'status': 'perlu_revisi', 'catatanAdmin': 'Kunci jawaban keliru.'});
SoalBank _disetujui() => butirBank('disetujui dengan stimulus dan jejak pemakaian', id: 's5');
SoalBank _draf() => butirBank('pilihan ganda draf', id: 'f1');
SoalBank _drafAdmin() => butirBank('pilihan ganda draf', id: 'a1', timpa: {'programId': null, 'penulisUid': uidAdminContoh, 'penulisNama': 'Admin Contoh'});

Future<HasilPasang> _pasang(
  WidgetTester tester,
  String id, {
  List<SoalBank>? soal,
  FakeTulisBank? tulis,
  double lebar = 1280,
  double tinggi = 800,
  double skala = 1.0,
  bool tunggu = true,
  PemilihGambar? pemilih,
  List<Ujian>? ujian,
  Stream<List<Ujian>> Function()? aliranUjian,
  Map<String, List<Soal>> soalUjian = const {},
}) => pasangBank(
  tester,
  awal: '/admin/bank-soal/$id',
  admin: true,
  tulis: tulis,
  pemilih: pemilih,
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
  tunggu: tunggu,
  ujian: ujian,
  aliranUjian: aliranUjian,
  soalUjian: soalUjian,
  isi: (r) {
    if (soal != null) r.isiBankSoalSemua(soal);
  },
);

/// Soal lengkap bernomor: [menit] menentukan urutannya di mapel.
SoalBank _n(String id, StatusBank status, int menit, {String mapel = 'pk', bool admin = true, List<String> dipakai = const []}) => butirLengkap(
  id,
  status,
  teks: 'Isi soal $id',
  timpa: {
    'mapel': mapel,
    'dibuat': Timestamp.fromDate(DateTime.utc(2027, 1, 1, 0, menit)),
    if (admin) 'programId': null,
    'dipakaiDi': [
      for (final u in dipakai) {'ujianId': u, 'soalId': 'b-$id'},
    ],
  },
);

/// PK: 1 n1 draf, 2 n2 disetujui, 3 n3 draf, 4 n4 draf tentor. PM: 1 m1 diajukan, 2 m2 disetujui.
List<SoalBank> _bernomor() => [
  _n('n1', StatusBank.draf, 1),
  _n('n2', StatusBank.disetujui, 2),
  _n('n3', StatusBank.draf, 3),
  _n('n4', StatusBank.draf, 4, admin: false),
  _n('m1', StatusBank.diajukan, 1, mapel: 'pm', admin: false),
  _n('m2', StatusBank.disetujui, 2, mapel: 'pm'),
];

Finder _nomor(String id) => find.byKey(ValueKey('nomor-$id'));

final _semua = [_diajukan(), _diajukanTanpaKunci(), _revisi(), _disetujui(), _draf(), _drafAdmin()];

/// Pilih mapel soal baru lewat dropdown.
Future<void> _pilihMapel(WidgetTester tester, String nama) async {
  await ketuk(tester, find.byType(DropdownButtonFormField<String>));
  await tester.tap(find.text(nama).last);
  await tester.pumpAndSettle();
}

/// Isi soal pilihan ganda sampai lengkap.
Future<void> _isiLengkap(WidgetTester tester) async {
  await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 3?');
  for (final (i, huruf) in ['A', 'B', 'C', 'D', 'E'].indexed) {
    await isiKolom(tester, 'Pilihan $huruf', '${i + 4}');
  }
  await ketuk(tester, find.byTooltip('Jadikan pilihan C kunci'));
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('tampilan', () {
    testWidgets('soal diajukan: pratinjau seperti peserta dengan kunci dan pembahasan', (tester) async {
      await _pasang(tester, 'd1', soal: _semua);
      expect(find.text('Tinjau soal'), findsOneWidget);
      expect(find.text('Diajukan'), findsWidgets);
      expect(find.text('Pengetahuan Kuantitatif'), findsWidgets);
      expect(find.text('Penulis: Budi Contoh'), findsOneWidget);
      expect(find.text('Tampilan peserta (dengan kunci dan pembahasan)'), findsOneWidget);
      expect(find.text('Berapakah hasil 6 kali 7?'), findsOneWidget);
      expect(find.text('Pembahasan'), findsOneWidget);
      expect(find.text('Enam kali tujuh sama dengan empat puluh dua.'), findsOneWidget);
      // Lima pilihan tampil dan pilihan benar memakai penanda selain warna.
      for (final o in ['3', '4', '5', '6', '7']) {
        expect(find.textContaining(o), findsWidgets);
      }
    });

    testWidgets('soal disetujui menampilkan bacaan, kelompok, tingkat, dan pemakaian di tryout', (tester) async {
      await _pasang(tester, 's5', soal: _semua);
      expect(find.text('Disetujui'), findsWidgets);
      expect(find.text('Bacaan'), findsOneWidget);
      expect(find.text('Kelompok: g1 · Tingkat: sedang'), findsOneWidget);
      expect(find.text('Dipakai di 1 tryout'), findsOneWidget);
      expect(find.text('Tryout UTBK 1'), findsOneWidget);
    });

    testWidgets('bacaan langsung terbuka, dengan urutan yang sama seperti di layar peserta (A-226)', (tester) async {
      for (final (judul, tertulis) in [('Teks A', 'Teks A'), ('', 'Bacaan')]) {
        final butir = butirLengkap('b1', StatusBank.diajukan, teks: 'Apa gagasan utamanya?', timpa: {
          'stimulus': {'judul': judul, 'teks': 'Ruang terbuka hijau perlu ditambah.'},
        });
        await _pasang(tester, 'b1', soal: [butir]);
        double atas(String teks) => tester.getTopLeft(find.text(teks)).dy;
        expect(atas(TipeSoal.pg.petunjuk), lessThan(atas(tertulis)));
        expect(atas(tertulis), lessThan(atas('Ruang terbuka hijau perlu ditambah.')));
        expect(atas('Ruang terbuka hijau perlu ditambah.'), lessThan(atas('Apa gagasan utamanya?')));
      }
    });

    testWidgets('perlu revisi menampilkan catatan admin', (tester) async {
      await _pasang(tester, 'r1', soal: _semua);
      expect(find.text('Perlu revisi'), findsWidgets);
      expect(find.text('Kunci jawaban keliru.'), findsOneWidget);
    });

    testWidgets('penulis yang sudah dianonimkan', (tester) async {
      await _pasang(tester, 'x', soal: [butirBank('dianonimkan setelah penulis menghapus akun', id: 'x')]);
      expect(find.text('Penulis: Penulis tidak diketahui'), findsOneWidget);
    });

    testWidgets('memuat, galat, dan tidak ditemukan', (tester) async {
      final h = await _pasang(tester, 'd1', tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Memuat soal'), findsOneWidget);
      h.repo.gagal(KunciRepo.bankSoalSemua, FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      h.repo.isiBankSoalSemua(_semua);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Berapakah hasil 6 kali 7?'), findsOneWidget);

      final t = await _pasang(tester, 'tidak-ada', soal: _semua, tunggu: false);
      t.repo.isiBankSoalSatu('tidak-ada', null);
      await tester.pumpAndSettle();
      expect(find.text('Soal tidak ditemukan.'), findsOneWidget);
    });

    testWidgets('butir di luar batas muat dibaca sendiri', (tester) async {
      final h = await _pasang(tester, 'lama', soal: _semua, tunggu: false);
      h.repo.isiBankSoalSatu('lama', butirLengkap('lama', StatusBank.diajukan, teks: 'Soal lama di luar daftar'));
      await tester.pumpAndSettle();
      expect(find.text('Soal lama di luar daftar'), findsOneWidget);
      expect(find.text('Soal tidak ditemukan.'), findsNothing);
    });

    testWidgets('tombol kembali menuju bank soal', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal');
    });
  });

  group('tindakan menurut status', () {
    for (final (nama, id, ada, tiada) in [
      ('diajukan', 'd1', ['Ubah isi', 'Minta revisi', 'Setujui'], ['Kembalikan ke diajukan']),
      ('perlu revisi', 'r1', ['Ubah isi', 'Kembalikan ke diajukan'], ['Setujui', 'Minta revisi']),
      ('disetujui', 's5', ['Ubah isi', 'Minta revisi', 'Kembalikan ke diajukan'], ['Setujui']),
      ('draf', 'f1', ['Ubah isi'], ['Setujui', 'Minta revisi', 'Kembalikan ke diajukan']),
    ]) {
      testWidgets('$nama: tombol yang tersedia', (tester) async {
        await _pasang(tester, id, soal: _semua);
        for (final t in ada) {
          expect(tombolBank(t), findsOneWidget, reason: t);
        }
        for (final t in tiada) {
          expect(tombolBank(t), findsNothing, reason: t);
        }
      });
    }
  });

  testWidgets('label status membedakan draf tentor, dan menjelaskan mengapa belum bisa disetujui (A-228)', (tester) async {
    const penjelasan = 'Belum diajukan. Kamu bisa menyetujuinya sesudah penulisnya menekan Ajukan.';
    Finder label(String teks) => find.widgetWithText(Label, teks);
    await _pasang(tester, 'f1', soal: _semua, lebar: 390, tinggi: 844);
    expect(label('Draf tentor'), findsOneWidget);
    expect(find.text(penjelasan), findsOneWidget);
    expect(tombolBank('Setujui'), findsNothing);
    await _pasang(tester, 'a1', soal: _semua, lebar: 390, tinggi: 844);
    expect(label('Draf'), findsOneWidget);
    expect(find.text(penjelasan), findsNothing);
    expect(tombolBank('Setujui & berikutnya'), findsOneWidget);
    await _pasang(tester, 'd1', soal: _semua, lebar: 390, tinggi: 844);
    expect(label('Diajukan'), findsOneWidget);
    expect(find.text(penjelasan), findsNothing);
  });

  testWidgets('Minta revisi hanya untuk soal yang penulisnya tentor (A-228)', (tester) async {
    final soal = [
      _n('admin', StatusBank.disetujui, 1),
      butirLengkap('anonim', StatusBank.diajukan, timpa: {'penulisUid': null, 'penulisNama': null}),
      _n('tentor', StatusBank.disetujui, 2, admin: false),
    ];
    for (final (id, ada) in [('admin', false), ('anonim', false), ('tentor', true)]) {
      await _pasang(tester, id, soal: soal);
      expect(tombolBank('Minta revisi'), ada ? findsOneWidget : findsNothing, reason: id);
      expect(tombolBank('Ubah isi'), findsOneWidget, reason: id);
      if (id != 'anonim') expect(tombolBank('Kembalikan ke diajukan'), findsOneWidget, reason: id);
      await _pasang(tester, id, soal: soal, lebar: 390, tinggi: 844);
      if (id != 'anonim') {
        await tester.tap(find.byTooltip('Tindakan lain'));
        await tester.pumpAndSettle();
        expect(find.text('Kembalikan ke diajukan'), findsOneWidget, reason: id);
      } else {
        expect(find.byTooltip('Tindakan lain'), findsNothing);
      }
      expect(find.text('Minta revisi'), ada ? findsOneWidget : findsNothing, reason: id);
    }
  });

  group('tanpa pembahasan (A-228)', () {
    SoalBank tanpa(String id, StatusBank status, {bool admin = false}) =>
        butirLengkap(id, status, timpa: {'pembahasan': '', if (admin) 'programId': null});

    testWidgets('diingatkan sebelum menyetujui, dan tetap bisa disetujui', (tester) async {
      for (final (soal, pesan) in [
        (
          tanpa('t', StatusBank.diajukan),
          'Belum ada pembahasan. Kamu tetap bisa menyetujui soal ini, atau minta revisi supaya penulisnya melengkapi.',
        ),
        (tanpa('a', StatusBank.draf, admin: true), 'Belum ada pembahasan. Kamu tetap bisa menyetujui soal ini, atau menambahkannya lewat Ubah isi.'),
        (tanpa('s', StatusBank.disetujui), 'Belum ada pembahasan. Kamu bisa menambahkannya lewat Ubah isi.'),
      ]) {
        await _pasang(tester, soal.id, soal: [soal]);
        expect(find.text(pesan), findsOneWidget);
        if (soal.status != StatusBank.disetujui) expect(tester.widget<ButtonStyleButton>(tombolBank('Setujui')).onPressed, isNotNull);
        await tester.tap(tombolBank('Ubah isi'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Belum ada pembahasan'), findsNothing, reason: 'kolomnya sedang terbuka');
      }
    });

    testWidgets('ada pembahasan, atau masih draf tentor: tanpa peringatan', (tester) async {
      await _pasang(tester, 'd1', soal: _semua);
      expect(find.textContaining('Belum ada pembahasan'), findsNothing);
      await _pasang(tester, 'd', soal: [tanpa('d', StatusBank.draf)]);
      expect(find.textContaining('Belum ada pembahasan'), findsNothing);
    });
  });

  group('setujui', () {
    testWidgets('menulis status disetujui dengan peninjau dan waktu server', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'setujui');
      expect(t.id, 'd1');
      expect(t.payload['status'], 'disetujui');
      expect(t.payload['ditinjauOleh'], uidAdminContoh);
      expect(t.payload['ditinjauPada'], isA<FieldValue>());
      expect(t.payload['diperbarui'], isA<FieldValue>());
      // Masih ada soal lain yang menunggu: tetap di halaman.
      expect(find.text('PK 2 disetujui.'), findsOneWidget);
      expect(h.lokasi, '/admin/bank-soal/d1');
    });

    testWidgets('soal yang belum lengkap tidak disetujui', (tester) async {
      final h = await _pasang(tester, 'd2', soal: _semua);
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Soal ini belum bisa disetujui.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('soal dengan pilihan kembar tidak disetujui (A-221)', (tester) async {
      final kembar = butirBank('pilihan ganda draf', id: 'k1', timpa: {
        'status': 'diajukan',
        'opsi': [for (final (id, teks) in [('A', '4'), ('B', '5'), ('C', ' 4 ')]) {'id': id, 'teks': teks}],
      });
      final h = await _pasang(tester, 'k1', soal: [kembar]);
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      expect(find.text('Soal ini belum bisa disetujui. Pilihan A dan C isinya sama. Ubah salah satunya.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('soal bergambar dari situs luar tidak disetujui, juga bila gambarnya di bacaan (A-226)', (tester) async {
      const luar = '![grafik](https://i.imgur.com/contoh.png)';
      for (final timpa in [
        {'teks': 'Lihat $luar'},
        {'pembahasan': luar},
        {
          'stimulus': {'judul': 'Teks A', 'teks': luar},
        },
      ]) {
        final h = await _pasang(tester, 'g1', soal: [butirLengkap('g1', StatusBank.diajukan, timpa: timpa)]);
        await tester.tap(tombolBank('Setujui'));
        await tester.pumpAndSettle();
        expect(
          find.text('Soal ini belum bisa disetujui. Ada gambar dari situs luar yang tidak akan tampil. Unggah gambarnya lewat tombol gambar.'),
          findsOneWidget,
          reason: '$timpa',
        );
        expect(h.tulis.tulisan, isEmpty, reason: '$timpa');
      }
    });

    testWidgets('galat tulis: pesan Indonesia dan tombol aktif lagi', (tester) async {
      final tulis = FakeTulisBank()..galat = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      await _pasang(tester, 'd1', soal: _semua, tulis: tulis);
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      expect(find.text('Gagal menyetujui: Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Setujui')).onPressed, isNotNull);
    });
  });

  group('setujui & berikutnya', () {
    testWidgets('draf admin: setujui lalu pindah ke nomor berikutnya yang menunggu', (tester) async {
      final h = await _pasang(tester, 'n1', soal: _bernomor());
      await tester.tap(tombolBank('Setujui & berikutnya'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.aksi, 'setujui');
      expect(h.tulis.tulisan.single.id, 'n1');
      expect(h.lokasi, '/admin/bank-soal/n3', reason: 'n2 sudah disetujui, dilewati');
      expect(find.text('Isi soal n3'), findsOneWidget);
      expect(find.text('PK 1 disetujui.'), findsOneWidget);
      // Dari n3: draf tentor n4 dilewati, lanjut ke soal diajukan di mapel berikutnya.
      // Pesan "PK 1 disetujui." masih tampil dan tidak menutupi tombol.
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(tombolBank('Setujui & berikutnya'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/m1');
    });

    testWidgets('filter dari halaman asal dipakai dan dibawa terus', (tester) async {
      final h = await _pasang(tester, 'n3?status=draf&pakai=belum', soal: _bernomor());
      expect(find.text('Filter: Draf, belum dipakai'), findsOneWidget);
      await tester.tap(tombolBank('Setujui & berikutnya'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n1?status=draf&pakai=belum', reason: 'm1 berstatus diajukan, di luar filter');
    });

    testWidgets('setujui biasa saat masih ada yang menunggu: tetap di halaman', (tester) async {
      final h = await _pasang(tester, 'n1', soal: _bernomor());
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.id, 'n1');
      expect(h.lokasi, '/admin/bank-soal/n1');
    });

    testWidgets('satu-satunya yang menunggu: hanya Setujui, lalu kembali ke bank soal', (tester) async {
      final h = await _pasang(tester, 'd1', soal: [_diajukan()]);
      expect(tombolBank('Setujui & berikutnya'), findsNothing);
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.id, 'd1');
      expect(find.text('PK 1 disetujui. Tidak ada lagi soal yang menunggu.'), findsOneWidget);
      expect(h.lokasi, '/admin/bank-soal');
    });

    testWidgets('yang terakhir di filter: pesannya menyebut filter', (tester) async {
      await _pasang(tester, 'm1?status=diajukan', soal: _bernomor());
      await tester.tap(tombolBank('Setujui'));
      await tester.pumpAndSettle();
      expect(find.text('PM 1 disetujui. Tidak ada lagi soal yang menunggu di filter ini.'), findsOneWidget);
    });

    for (final jeda in [150, 250, 400]) {
      testWidgets('ketukan kedua sesudah $jeda ms tidak menyetujui soal yang belum dibaca (A-228)', (tester) async {
        final h = await _pasang(tester, 'n1', soal: _bernomor());
        final tombol = tester.getCenter(tombolBank('Setujui & berikutnya'));
        await tester.tapAt(tombol);
        await tester.pump();
        await tester.pump(Duration(milliseconds: jeda));
        expect(find.text('Isi soal n3'), findsOneWidget);
        await tester.tapAt(tombol);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect([for (final t in h.tulis.tulisan) t.id], ['n1']);
        expect(find.text('Isi soal n3'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 800));
        await tester.tapAt(tombol);
        await tester.pumpAndSettle();
        expect([for (final t in h.tulis.tulisan) t.id], ['n1', 'n3']);
      });
    }

    testWidgets('halaman yang ditutup segera sesudah pindah nomor tidak menyisakan pewaktu (A-228)', (tester) async {
      final h = await _pasang(tester, 'n1', soal: _bernomor());
      await tester.tap(tombolBank('Setujui & berikutnya'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(h.lokasi, '/admin/bank-soal/n3');
      // Pewaktu yang tertinggal menggagalkan tes ini saat selesai.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('soal di luar batas daftar: pesannya tanpa nomor', (tester) async {
      final h = await _pasang(tester, 'lama', soal: _bernomor(), tunggu: false);
      h.repo.isiBankSoalSatu('lama', butirLengkap('lama', StatusBank.diajukan));
      await tester.pumpAndSettle();
      await tester.tap(tombolBank('Setujui & berikutnya'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Soal disetujui.'), findsOneWidget);
    });

    testWidgets('soal yang tidak menunggu tidak punya tombol Setujui', (tester) async {
      for (final id in ['n2', 'n4']) {
        await _pasang(tester, id, soal: _bernomor());
        expect(tombolBank('Setujui'), findsNothing, reason: id);
        expect(tombolBank('Setujui & berikutnya'), findsNothing, reason: id);
      }
    });
  });

  group('pindah nomor', () {
    testWidgets('letak soal, Sebelumnya dan Berikutnya, melewati batas mapel', (tester) async {
      final h = await _pasang(tester, 'n4', soal: _bernomor());
      expect(find.text('Pengetahuan Kuantitatif, nomor 4 dari 4'), findsOneWidget);
      await tester.tap(tombolBank('Berikutnya'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/m1');
      expect(find.text('Penalaran Matematika, nomor 1 dari 2'), findsOneWidget);
      expect(find.text('Isi soal m1'), findsOneWidget);
      await tester.tap(tombolBank('Sebelumnya'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n4');
      // Kembali menuju bank soal, bukan ke soal yang dibuka sebelumnya.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal');
    });

    testWidgets('soal pertama dan terakhir: tombol ke arah itu mati', (tester) async {
      await _pasang(tester, 'n1', soal: _bernomor());
      expect(tester.widget<ButtonStyleButton>(tombolBank('Sebelumnya')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Berikutnya')).onPressed, isNotNull);
      await _pasang(tester, 'm2', soal: _bernomor());
      expect(tester.widget<ButtonStyleButton>(tombolBank('Berikutnya')).onPressed, isNull);
    });

    testWidgets('panah keyboard pindah soal, termasuk setelah pindah', (tester) async {
      final h = await _pasang(tester, 'n1', soal: _bernomor());
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n3');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n2');
    });

    testWidgets('panel samping: nomor mapel ini, nomor aktif ditandai, ketuk untuk pindah', (tester) async {
      final h = await _pasang(tester, 'n1', soal: _bernomor());
      expect(find.byKey(const ValueKey('buka-panel-nomor')), findsNothing);
      expect(find.byType(KotakNomor), findsNWidgets(4), reason: 'hanya nomor mapel soal ini');
      expect(tester.widget<KotakNomor>(find.descendant(of: _nomor('n1'), matching: find.byType(KotakNomor))).aktif, isTrue);
      await tester.tap(_nomor('n3'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n3');
      expect(tester.widget<KotakNomor>(find.descendant(of: _nomor('n3'), matching: find.byType(KotakNomor))).aktif, isTrue);
    });

    testWidgets('perubahan yang belum disimpan ditanyakan dulu', (tester) async {
      final h = await _pasang(tester, 'n1', soal: _bernomor());
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', 'Diubah sebentar');
      await tester.tap(tombolBank('Berikutnya'));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Batal').last);
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n1');
      expect(find.text('Diubah sebentar'), findsWidgets);
      await tester.tap(tombolBank('Berikutnya'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n2');
      expect(find.text('Isi soal n2'), findsOneWidget);
      expect(find.text('Simpan draf'), findsNothing, reason: 'mode ubah soal sebelumnya tidak terbawa');
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('panah keyboard tidak memindahkan soal selama mengubah isi', (tester) async {
      final h = await _pasang(tester, 'n1', soal: _bernomor());
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n1');
      expect(find.byType(KotakNomor), findsNothing, reason: 'panel samping disembunyikan');
    });
  });

  group('soal berganti selagi menunggu', () {
    testWidgets('Back peramban menutup menu Tindakan lain dan lembar nomor', (tester) async {
      final h = await _pasang(tester, 'm1', soal: _bernomor(), lebar: 390, tinggi: 844);
      await tester.tap(find.byTooltip('Tindakan lain'));
      await tester.pumpAndSettle();
      expect(find.text('Minta revisi'), findsOneWidget);
      await h.peramban('/admin/bank-soal/n1');
      await tester.pumpAndSettle();
      expect(find.text('Isi soal n1'), findsOneWidget);
      expect(find.text('Minta revisi'), findsNothing, reason: 'menu milik m1 tidak boleh tertinggal di atas n1');
      await tester.tap(find.byKey(const ValueKey('buka-panel-nomor')));
      await tester.pumpAndSettle();
      expect(find.byType(KotakNomor), findsNWidgets(4));
      await h.peramban('/admin/bank-soal/n2');
      await tester.pumpAndSettle();
      expect(find.byType(KotakNomor), findsNothing);
    });

    testWidgets('dari bank soal: Back sesudah pindah nomor menutup menu milik soal sebelumnya', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      final h = await pasangBank(tester, awal: '/admin/bank-soal', admin: true, isi: (r) => r.isiBankSoalSemua(_bernomor()));
      await ketuk(tester, _nomor('n1'));
      await tester.tap(find.byTooltip('Soal berikutnya'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Soal berikutnya'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n3');
      await tester.tap(find.byTooltip('Tindakan lain'));
      await tester.pumpAndSettle();
      expect(find.text('Setujui'), findsOneWidget);
      await riwayat.kembali(h.router);
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n2', reason: '${riwayat.alamat}');
      expect(find.text('Isi soal n2'), findsOneWidget);
      expect(find.text('Setujui'), findsNothing);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('setujui yang selesai terlambat tidak memindahkan soal lain', (tester) async {
      final tulis = FakeTulisBank()..tahan = Completer<void>();
      final h = await _pasang(tester, 'n1', soal: _bernomor(), tulis: tulis);
      await tester.tap(tombolBank('Setujui & berikutnya'));
      await tester.pump();
      await h.peramban('/admin/bank-soal/m2');
      await tester.pumpAndSettle();
      tulis.tahan!.complete();
      await tester.pumpAndSettle();
      expect(tulis.tulisan.single.id, 'n1');
      expect(find.text('PK 1 disetujui.'), findsOneWidget);
      expect(h.lokasi, '/admin/bank-soal/m2');
    });

    testWidgets('simpan yang selesai terlambat tidak membuang suntingan soal lain', (tester) async {
      final tulis = FakeTulisBank()..tahan = Completer<void>();
      final h = await _pasang(tester, 'n2', soal: _bernomor(), tulis: tulis);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', 'Versi baru n2');
      await tester.tap(tombolBank('Simpan perubahan'));
      await tester.pump();
      unawaited(h.peramban('/admin/bank-soal/m2'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Buang'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Isi soal m2'), findsOneWidget);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', 'Sedang ditulis');
      tulis.tahan!.complete();
      await tester.pumpAndSettle();
      expect(tulis.tulisan.single.id, 'n2');
      expect(find.text('Sedang ditulis'), findsWidgets);
      expect(tombolBank('Simpan perubahan'), findsOneWidget);
    });

    testWidgets('dua ketukan beruntun hanya menulis sekali', (tester) async {
      // Bingkai belum digambar ulang di antara dua ketukan, jadi tombolnya masih tampak aktif.
      final tulis = FakeTulisBank()..tahan = Completer<void>();
      await _pasang(tester, 'n1', soal: _bernomor(), tulis: tulis);
      await tester.tap(tombolBank('Setujui'));
      await tester.tap(tombolBank('Setujui'));
      tulis.tahan!.complete();
      await tester.pumpAndSettle();
      expect(tulis.tulisan, hasLength(1));
    });
  });

  testWidgets('panah keyboard jalan lagi sesudah selesai mengubah isi', (tester) async {
    final h = await _pasang(tester, 'n1', soal: _bernomor());
    await tester.tap(tombolBank('Ubah isi'));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.widgetWithText(TextField, 'Pertanyaan').first);
    await tester.pumpAndSettle();
    await tester.tap(tombolBank('Batal'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(h.lokasi, '/admin/bank-soal/n2');
  });

  testWidgets('teks 200% di layar sedang: bilah nomor tetap ringkas', (tester) async {
    await _pasang(tester, 'n1?status=draf&pakai=belum', soal: _bernomor(), lebar: 760, tinggi: 400, skala: 2.0);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(BilahNomor)).height, lessThan(150));
  });

  group('ponsel', () {
    testWidgets('panel nomor dibuka lewat tombol; pilih nomor menutup panel dan pindah', (tester) async {
      final h = await _pasang(tester, 'n1', soal: _bernomor(), lebar: 390, tinggi: 844);
      expect(find.text('PK 1 dari 4'), findsOneWidget);
      expect(find.byType(KotakNomor), findsNothing);
      await tester.tap(find.byKey(const ValueKey('buka-panel-nomor')));
      await tester.pumpAndSettle();
      expect(find.byType(KotakNomor), findsNWidgets(4));
      await tester.tap(_nomor('n3'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n3');
      expect(find.byType(KotakNomor), findsNothing);
      await tester.tap(find.byTooltip('Soal sebelumnya'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n2');
    });

    testWidgets('satu tombol utama; tindakan lain di menu', (tester) async {
      final h = await _pasang(tester, 'm1', soal: _bernomor(), lebar: 390, tinggi: 844);
      expect(tombolBank('Setujui & berikutnya'), findsOneWidget);
      expect(find.byTooltip('Ubah isi'), findsOneWidget);
      expect(find.text('Minta revisi'), findsNothing);
      await tester.tap(find.byTooltip('Tindakan lain'));
      await tester.pumpAndSettle();
      expect(find.text('Setujui'), findsOneWidget);
      await tester.tap(find.text('Minta revisi'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan revisi'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Perjelas pembahasan.');
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.aksi, 'mintaRevisi');
    });

    testWidgets('soal disetujui: Ubah isi menjadi tombol utama', (tester) async {
      await _pasang(tester, 'm2', soal: _bernomor(), lebar: 390, tinggi: 844);
      expect(tombolBank('Ubah isi'), findsOneWidget);
      await tester.tap(find.byTooltip('Tindakan lain'));
      await tester.pumpAndSettle();
      expect(find.text('Kembalikan ke diajukan'), findsOneWidget);
    });
  });

  group('dipakai di', () {
    Ujian u(String id, String judul, {bool terbit = false}) => Ujian(
      id: id,
      judul: judul,
      terbit: terbit,
      buka: DateTime.utc(2027, 5, 1),
      tutup: DateTime.utc(2027, 5, 2),
      subtes: const [Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200)],
    );
    Soal isi(String id) => Soal(id: id, subtesId: 'pk', urutan: 0, tipe: TipeSoal.pg, teks: id);
    final soal = [_n('n1', StatusBank.disetujui, 1, dipakai: ['u1', 'u2', 'hilang']), _n('n2', StatusBank.disetujui, 2)];

    testWidgets('tryout, subtes, nomor, dan status; ketuk membuka soal di editor tryout', (tester) async {
      final h = await _pasang(
        tester,
        'n1',
        soal: soal,
        ujian: [u('u1', 'Tryout Satu'), u('u2', 'Tryout Dua', terbit: true)],
        soalUjian: {
          'u1': [isi('lain'), isi('b-n1')],
          'u2': [isi('b-n1')],
        },
      );
      expect(find.text('Dipakai di 2 tryout'), findsOneWidget, reason: 'tryout yang sudah dihapus tidak dihitung');
      expect(find.text('Tryout Satu'), findsOneWidget);
      expect(find.text('PK nomor 2'), findsOneWidget);
      expect(find.text('PK nomor 1'), findsOneWidget);
      expect(find.text('Draf'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('pemakaian-u1')));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/ujian/u1/soal/b-n1');
    });

    testWidgets('soal yang sudah dikeluarkan dari tryout tidak ditampilkan', (tester) async {
      await _pasang(
        tester,
        'n1',
        soal: soal,
        ujian: [u('u1', 'Tryout Satu'), u('u2', 'Tryout Dua')],
        soalUjian: {
          'u1': [isi('lain')],
          'u2': [isi('b-n1')],
        },
      );
      expect(find.text('Dipakai di 1 tryout'), findsOneWidget);
      expect(find.text('Tryout Satu'), findsNothing);
      // Catatan lama tanpa satu pun tryout yang masih memuatnya: titik di kotak nomor dijelaskan.
      await _pasang(tester, 'n1', soal: soal, ujian: [u('u1', 'Tryout Satu')], soalUjian: {'u1': [isi('lain')]});
      expect(find.text('Pernah dipakai, tetapi sudah dikeluarkan dari tryoutnya.'), findsOneWidget);
    });

    testWidgets('mengubah soal yang sudah dipakai: diingatkan bahwa salinannya tidak ikut berubah (A-228)', (tester) async {
      const peringatan =
          'Salinan soal ini di tryout tidak ikut berubah. Sesudah menyimpan di sini, buka tiap tryout di atas dan betulkan juga di sana.';
      final ujian = [u('u1', 'Tryout Satu'), u('u2', 'Tryout Dua')];
      await _pasang(tester, 'n1', soal: soal, ujian: ujian);
      expect(find.text(peringatan), findsNothing);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      expect(find.text(peringatan), findsOneWidget);
      await ketuk(tester, tombolBank('Simpan perubahan'));
      expect(find.text('Perubahan soal tersimpan. Salinan di 2 tryout belum berubah.'), findsOneWidget, reason: 'tryout yang sudah dihapus tidak dihitung');

      await _pasang(tester, 'n2', soal: soal, ujian: ujian);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      expect(find.text(peringatan), findsNothing);
      await ketuk(tester, tombolBank('Simpan perubahan'));
      expect(find.text('Perubahan soal tersimpan.'), findsOneWidget);
    });

    testWidgets('catatan pemakaian yang tertinggal tidak dihitung saat mengubah dan mengembalikan ke antrean (A-228)', (tester) async {
      final ujian = [u('u1', 'Tryout Satu'), u('u2', 'Tryout Dua')];
      for (final (isiDua, jumlah) in [(isi('b-n1'), 1), (isi('lain'), 0)]) {
        await _pasang(tester, 'n1', soal: soal, ujian: ujian, soalUjian: {'u1': [isi('lain')], 'u2': [isiDua]});
        await tester.tap(tombolBank('Kembalikan ke diajukan'));
        await tester.pumpAndSettle();
        expect(find.textContaining('sudah dipakai di'), jumlah == 0 ? findsNothing : findsOneWidget);
        if (jumlah > 0) expect(find.textContaining('sudah dipakai di $jumlah tryout'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Batal'));
        await tester.pumpAndSettle();
        await tester.tap(tombolBank('Ubah isi'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Salinan soal ini di tryout tidak ikut berubah.'), jumlah == 0 ? findsNothing : findsOneWidget);
        await ketuk(tester, tombolBank('Simpan perubahan'));
        expect(find.text('Perubahan soal tersimpan.${jumlah == 0 ? '' : ' Salinan di $jumlah tryout belum berubah.'}'), findsOneWidget);
      }
    });

    testWidgets('daftar tryout belum termuat atau gagal: tidak mengaku belum dipakai (A-228)', (tester) async {
      const belum = 'Belum dipakai di tryout mana pun.';
      const gagal = 'Daftar tryout belum bisa dimuat, jadi pemakaian soal ini belum diketahui.';
      final datang = StreamController<List<Ujian>>();
      addTearDown(datang.close);
      await _pasang(tester, 'n1', soal: soal, aliranUjian: () => datang.stream);
      expect(find.text('Memuat pemakaian di tryout'), findsOneWidget);
      expect(find.text(belum), findsNothing);
      datang.add([u('u1', 'Tryout Satu')]);
      await tester.pumpAndSettle();
      expect(find.text('Tryout Satu'), findsOneWidget);

      var putus = true;
      Stream<List<Ujian>> aliran() => putus ? Stream.error(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')) : Stream.value([u('u1', 'Tryout Satu')]);
      await _pasang(tester, 'n1', soal: soal, aliranUjian: aliran, tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(gagal), findsOneWidget);
      expect(find.text(belum), findsNothing);
      putus = false;
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.text('Tryout Satu'), findsOneWidget);
      expect(find.text(gagal), findsNothing);

      final tidakDatang = StreamController<List<Ujian>>();
      addTearDown(tidakDatang.close);
      await _pasang(tester, 'n2', soal: soal, aliranUjian: () => tidakDatang.stream);
      expect(find.text(belum), findsOneWidget, reason: 'soal ini memang tidak punya catatan pemakaian');
    });

    testWidgets('belum dipakai; asal impor ditulis', (tester) async {
      await _pasang(tester, 'to1-pk-05', soal: [_n('to1-pk-05', StatusBank.draf, 1)]);
      expect(find.text('Belum dipakai di tryout mana pun.'), findsOneWidget);
      expect(find.text('Asal: Tryout 1 tahun lalu, nomor 5'), findsOneWidget);
    });
  });

  group('minta revisi', () {
    testWidgets('tanpa catatan ditolak dan dialog tetap terbuka', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan revisi'), findsOneWidget);
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan revisi wajib diisi.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
      // Hanya spasi sama dengan kosong.
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan revisi wajib diisi.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('catatan terlalu panjang ditolak', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'x' * 501);
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Catatan terlalu panjang'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('dengan catatan: status perlu_revisi, catatanAdmin, dan peninjau', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  Pembahasan perlu diperjelas.  ');
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'mintaRevisi');
      expect(t.payload['status'], 'perlu_revisi');
      expect(t.payload['catatanAdmin'], 'Pembahasan perlu diperjelas.');
      expect(t.payload['ditinjauOleh'], uidAdminContoh);
      expect(find.text('Permintaan revisi dikirim ke penulis.'), findsOneWidget);
    });

    testWidgets('ditolak server: dialognya terbuka lagi dengan catatan dan pesan galatnya, lalu bisa dikirim ulang (A-203)', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      final dialog = find.byType(AlertDialog);
      h.tulis.galat = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Pembahasan perlu diperjelas.');
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: dialog, matching: find.textContaining('Kamu tidak punya izin untuk melakukan ini.')), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Pembahasan perlu diperjelas.');
      expect(find.byType(SnackBar), findsNothing, reason: 'pesan bawah layar tertutup dialog');

      // Catatan yang ditolak belum tersimpan di mana pun.
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Batal').last);
      await tester.pumpAndSettle();

      h.tulis.galat = null;
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(h.tulis.tulisan.single.payload['catatanAdmin'], 'Pembahasan perlu diperjelas.');
      expect(find.text('Permintaan revisi dikirim ke penulis.'), findsOneWidget);
    });

    testWidgets('tertunda karena koneksi: dialognya tidak dibuka lagi, karena catatannya terkirim sendiri (A-203)', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      h.tulis.galat = GalatTertunda(Completer<void>().future);
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Pembahasan perlu diperjelas.');
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining(galatTulisTertunda.pesan), findsOneWidget);
    });

    testWidgets('batal tidak menulis apa pun', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Minta revisi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('catatan yang belum dikirim tidak dibuang tanpa bertanya, lewat Batal maupun Back peramban (A-194)', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      final tanya = find.text('Buang perubahan?');
      const catatan = 'Pembahasan perlu diperjelas.';
      Future<void> tulis() async {
        await tester.tap(tombolBank('Minta revisi'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), catatan);
        await tester.pumpAndSettle();
      }

      await tulis();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(tanya, findsOneWidget);
      await tester.tap(find.text('Batal').last);
      await tester.pumpAndSettle();
      expect(find.text(catatan), findsOneWidget, reason: 'tulisannya tetap ada');

      await h.peramban('/admin/bank-soal');
      await tester.pumpAndSettle();
      expect(tanya, findsOneWidget);
      await tester.tap(find.text('Batal').last);
      await tester.pumpAndSettle();
      expect(find.text(catatan), findsOneWidget);
      expect(h.lokasi, '/admin/bank-soal/d1');

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(h.tulis.tulisan, isEmpty);

      // Sesudah terkirim tidak ada lagi yang perlu ditanyakan.
      await tulis();
      await tester.tap(tombolBank('Kirim revisi'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.payload['catatanAdmin'], catatan);
      expect(tanya, findsNothing);
      await h.peramban('/admin/bank-soal');
      await tester.pumpAndSettle();
      expect(tanya, findsNothing);
      expect(h.lokasi, '/admin/bank-soal');
    });
  });

  group('kembalikan ke diajukan', () {
    testWidgets('konfirmasi lalu status diajukan', (tester) async {
      final h = await _pasang(tester, 'r1', soal: _semua);
      await tester.tap(tombolBank('Kembalikan ke diajukan'));
      await tester.pumpAndSettle();
      expect(find.text('Kembalikan ke antrean?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, isEmpty);
      await tester.tap(tombolBank('Kembalikan ke diajukan'));
      await tester.pumpAndSettle();
      await tester.tap(tombolBank('Kembalikan'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.aksi, 'kembalikanKeDiajukan');
      expect(h.tulis.tulisan.single.payload['status'], 'diajukan');
    });

    testWidgets('butir yang sudah dipakai diperingatkan', (tester) async {
      await _pasang(tester, 's5', soal: _semua);
      await tester.tap(tombolBank('Kembalikan ke diajukan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('sudah dipakai di 1 tryout'), findsOneWidget);
    });
  });

  group('ubah isi', () {
    testWidgets('admin mengubah isi tanpa mengubah status', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      expect(tombolBank('Setujui'), findsNothing, reason: 'tindakan tinjau tersembunyi selama mengubah');
      await isiKolom(tester, 'Pertanyaan', 'Berapakah hasil 6 kali 8?');
      await ketuk(tester, tombolBank('Simpan perubahan'));
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'ubahAdmin');
      expect(t.id, 'd1');
      expect(t.payload['teks'], 'Berapakah hasil 6 kali 8?');
      expect(t.payload.containsKey('status'), isFalse);
      expect(t.payload['diperbarui'], isA<FieldValue>());
      expect(find.text('Perubahan soal tersimpan.'), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsNothing, reason: 'kembali ke tampilan tinjau');
    });

    testWidgets('validasi lokal sama: teks kosong ditolak', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', '');
      await ketuk(tester, tombolBank('Simpan perubahan'));
      expect(find.text('Teks soal masih kosong.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('gambar dari situs luar menahan semua tombol simpan (A-226)', (tester) async {
      for (final (timpa, tombol) in [
        (const {'status': 'diajukan'}, ['Simpan perubahan']),
        ({'programId': null, 'penulisUid': uidAdminContoh, 'penulisNama': 'Admin Contoh'}, ['Simpan draf', 'Simpan dan setujui']),
      ]) {
        final h = await _pasang(tester, 'g1', soal: [butirBank('pilihan ganda draf', id: 'g1', timpa: timpa)]);
        await tester.tap(tombolBank('Ubah isi'));
        await tester.pumpAndSettle();
        await isiKolom(tester, 'Pertanyaan', 'Lihat ![grafik](https://i.imgur.com/contoh.png)');
        for (final t in tombol) {
          await ketuk(tester, tombolBank(t));
          expect(find.text('Ada gambar dari situs luar yang tidak akan tampil. Unggah gambarnya lewat tombol gambar.'), findsOneWidget, reason: t);
          expect(h.tulis.tulisan, isEmpty, reason: t);
          await tutupPesan(tester);
        }
      }
    });

    testWidgets('toleransi yang tidak terbaca menahan semua tombol simpan (A-221)', (tester) async {
      const isian = {'tipe': 'isian', 'kunci': {'jawaban': ['12'], 'numerik': true, 'toleransi': 0}};
      final milikAdmin = {...isian, 'programId': null, 'penulisUid': uidAdminContoh, 'penulisNama': 'Admin Contoh'};
      for (final (timpa, tombol) in [
        ({...isian, 'status': 'diajukan'}, ['Simpan perubahan']),
        (milikAdmin, ['Simpan draf', 'Simpan dan setujui']),
      ]) {
        final h = await _pasang(tester, 'i1', soal: [butirBank('pilihan ganda draf', id: 'i1', timpa: timpa)]);
        await tester.tap(tombolBank('Ubah isi'));
        await tester.pumpAndSettle();
        await isiKolom(tester, 'Toleransi (±)', '-1');
        for (final t in tombol) {
          await ketuk(tester, tombolBank(t));
          expect(find.text('Toleransi harus berupa angka 0 atau lebih.'), findsWidgets, reason: t);
          expect(h.tulis.tulisan, isEmpty, reason: t);
        }
      }
    });

    testWidgets('batal dengan perubahan meminta konfirmasi', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', 'Diubah sebentar');
      await ketuk(tester, tombolBank('Batal'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, isEmpty);
      expect(find.text('Berapakah hasil 6 kali 7?'), findsOneWidget, reason: 'isi asli tetap');
    });

    testWidgets('gambar pada soal tentor diunggah ke folder admin', (tester) async {
      final h = await _pasang(tester, 'd1', soal: _semua, pemilih: () async => (nama: 'grafik.png', ekstensi: 'png', data: pngKecil()));
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Gambar').at(1));
      expect(h.tulis.unggahan.single.uid, uidAdminContoh);
      await ketuk(tester, tombolBank('Simpan perubahan'));
      expect(h.tulis.tulisan.single.payload['teks'], contains(h.tulis.urlGambar));
    });

    testWidgets('selama gambar dikirim semua tombol simpan mati, dan pindah nomor bertanya dulu (A-227)', (tester) async {
      const tunggu = 'Tunggu gambar selesai diunggah.';
      for (final (id, label) in [('n4', ['Simpan perubahan']), ('n1', ['Simpan draf', 'Simpan dan setujui']), ('baru', ['Simpan draf', 'Simpan dan setujui'])]) {
        final tulis = FakeTulisBank()..tahanUnggah = Completer<void>();
        final h = await _pasang(tester, id, soal: _bernomor(), tulis: tulis, pemilih: () async => (nama: 'a.png', ekstensi: 'png', data: pngKecil()));
        if (id != 'baru') await ketuk(tester, find.text('Ubah isi'));
        final tombol = find.text('Gambar').at(1);
        await tester.ensureVisible(tombol);
        await tester.pump();
        await tester.tap(tombol);
        await tester.pump();
        await tester.pump();
        expect(find.text(tunggu), findsOneWidget, reason: id);
        bool aktif(String l) => tester.widget<ButtonStyleButton>(find.ancestor(of: find.text(l), matching: find.bySubtype<ButtonStyleButton>())).enabled;
        for (final l in label) {
          expect(aktif(l), isFalse, reason: '$id $l');
        }
        if (id == 'n4') {
          await tester.tap(find.text('Sebelumnya'));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('Buang perubahan?'), findsOneWidget);
          await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
          await tester.pumpAndSettle();
          expect(h.lokasi, startsWith('/admin/bank-soal/n3'));
        }
        tulis.tahanUnggah!.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (id == 'n4') continue;
        expect(find.text(tunggu), findsNothing);
        for (final l in label) {
          expect(aktif(l), isTrue, reason: '$id $l');
        }
      }
    });

    testWidgets('layar lebar: formulir dan pratinjau berdampingan; ponsel bertumpuk', (tester) async {
      await _pasang(tester, 'd1', soal: _semua, lebar: 1280, tinggi: 800);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      expect(find.byType(VerticalDivider), findsOneWidget);
      final pratinjau = tester.getTopLeft(find.text('Pratinjau selebar ponsel (dengan kunci)'));
      expect(pratinjau.dx, greaterThan(tester.getTopLeft(find.text('Tipe soal')).dx + 400));
      expect(pratinjau.dy, lessThan(200), reason: 'pratinjau di atas, sejajar formulir');

      await _pasang(tester, 'd1', soal: _semua, lebar: 390, tinggi: 844);
      await tester.tap(find.byTooltip('Ubah isi'));
      await tester.pumpAndSettle();
      expect(find.byType(VerticalDivider), findsNothing);
    });

    testWidgets('galat simpan: pesan dan tetap dalam mode ubah', (tester) async {
      final tulis = FakeTulisBank()..galat = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      await _pasang(tester, 'd1', soal: _semua, tulis: tulis);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await ketuk(tester, tombolBank('Simpan perubahan'));
      expect(find.text('Gagal menyimpan: ${GalatBimbel.pesanTakTerjangkau}'), findsOneWidget);
      expect(find.text('Simpan perubahan'), findsOneWidget);
    });
  });

  group('soal berubah di tempat lain selama Ubah isi (A-228)', () {
    const spanduk = 'Soal ini diubah di tempat lain sesudah kamu membukanya.';
    SoalBank soal(String teks, {StatusBank status = StatusBank.diajukan}) => butirLengkap('k1', status, teks: teks);
    String pertanyaan(WidgetTester tester) => tester.widget<TextField>(find.widgetWithText(TextField, 'Pertanyaan').first).controller!.text;
    Future<HasilPasang> ubah(WidgetTester tester, {FakeTulisBank? tulis}) async {
      final h = await _pasang(tester, 'k1', soal: [soal('Teks lama')], tulis: tulis);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      return h;
    }

    testWidgets('belum menyunting: formulirnya memuat isi terbaru', (tester) async {
      final h = await ubah(tester);
      h.repo.isiBankSoalSemua([soal('Dibetulkan admin lain')]);
      await tester.pumpAndSettle();
      expect(pertanyaan(tester), 'Dibetulkan admin lain');
      expect(find.text(spanduk), findsNothing);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Simpan perubahan')).onPressed, isNotNull);
    });

    testWidgets('sedang menyunting: memilih dulu, lalu yang tersimpan sesuai pilihannya', (tester) async {
      final h = await ubah(tester);
      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri');
      h.repo.isiBankSoalSemua([soal('Dibetulkan admin lain')]);
      await tester.pumpAndSettle();
      expect(find.text(spanduk), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Simpan perubahan')).onPressed, isNull);
      await ketuk(tester, tombolBank('Muat versi terbaru'));
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(pertanyaan(tester), 'Dibetulkan admin lain');

      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri');
      h.repo.isiBankSoalSemua([soal('Versi ketiga')]);
      await tester.pumpAndSettle();
      await ketuk(tester, tombolBank('Tetap pakai isianku'));
      expect(find.text(spanduk), findsNothing);
      await ketuk(tester, tombolBank('Simpan perubahan'));
      expect(h.tulis.tulisan.single.payload['teks'], 'Isian sendiri');
    });

    testWidgets('soalnya dihapus: isian tetap terbaca dan tidak bisa disimpan; tanpa isian, soalnya tidak ditemukan (A-228)', (tester) async {
      const dihapus = 'Soal ini sudah dihapus. Salin isinya bila masih perlu, lalu tutup.';
      Future<HasilPasang> hilang(bool menyunting) async {
        final h = await ubah(tester);
        if (menyunting) await isiKolom(tester, 'Pertanyaan', 'Isian sendiri');
        h.repo.isiBankSoalSemua(const []);
        await tester.pump();
        await tester.pump();
        if (menyunting) {
          expect(find.text(dihapus), findsNothing, reason: 'belum pasti dihapus: soalnya bisa di luar batas daftar');
          expect(pertanyaan(tester), 'Isian sendiri');
        }
        h.repo.isiBankSoalSatu('k1', null);
        await tester.pumpAndSettle();
        return h;
      }

      await hilang(false);
      expect(find.text('Soal tidak ditemukan.'), findsOneWidget);

      final h = await hilang(true);
      expect(find.text(dihapus), findsOneWidget);
      expect(pertanyaan(tester), 'Isian sendiri');
      expect(tester.widget<ButtonStyleButton>(tombolBank('Simpan perubahan')).onPressed, isNull);
      expect(find.byTooltip('Hapus soal'), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(tombolBank('Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal');
      expect(h.tulis.percobaan, 0);
    });

    testWidgets('draf admin yang kuncinya dihapus dan simpanannya terputus: kiriman sendiri tidak disebut perubahan orang lain (A-228)', (tester) async {
      final tulis = FakeTulisBank()..galat = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      SoalBank draf(Map<String, Object?> timpa) => butirLengkap('k1', StatusBank.draf, timpa: {'programId': null, ...timpa});
      final h = await _pasang(tester, 'k1', soal: [draf({})], tulis: tulis);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      final kunci = draf({}).soal.kunciPg!;
      final huruf = String.fromCharCode(65 + draf({}).soal.opsi.indexWhere((o) => o.id == kunci));
      await ketuk(tester, find.byTooltip('Hapus pilihan $huruf'));
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(tulis.percobaan, 1);
      // Tulisannya sudah tampil dari simpanan lokal, dengan kunci kosong.
      final opsi = [for (final o in draf({}).soal.opsi) if (o.id != kunci) o.keMap()];
      h.repo.isiBankSoalSemua([draf({'opsi': opsi, 'kunci': ''})]);
      await tester.pumpAndSettle();
      expect(find.text(spanduk), findsNothing);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Simpan draf')).onPressed, isNotNull);
    });

    testWidgets('hanya statusnya yang berubah, atau simpanan sendiri: tanpa pemberitahuan', (tester) async {
      final tulis = FakeTulisBank();
      final h = await ubah(tester, tulis: tulis);
      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri');
      h.repo.isiBankSoalSemua([soal('Teks lama', status: StatusBank.disetujui)]);
      await tester.pumpAndSettle();
      expect(find.text(spanduk), findsNothing);
      tulis.galat = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      await ketuk(tester, tombolBank('Simpan perubahan'));
      h.repo.isiBankSoalSemua([soal('Isian sendiri', status: StatusBank.disetujui)]);
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri diteruskan');
      expect(find.text(spanduk), findsNothing);
    });
  });

  group('soal baru oleh admin', () {
    testWidgets('tampil tanpa menunggu daftar soal, tanpa tombol tinjau', (tester) async {
      await _pasang(tester, 'baru');
      expect(find.text('Soal baru'), findsOneWidget);
      expect(find.text('Mapel soal'), findsOneWidget);
      expect(tombolBank('Simpan draf'), findsOneWidget);
      expect(tombolBank('Simpan dan setujui'), findsOneWidget);
      for (final t in ['Batal', 'Setujui', 'Ubah isi', 'Simpan perubahan']) {
        expect(tombolBank(t), findsNothing, reason: t);
      }
      expect(find.byTooltip('Hapus soal'), findsNothing);
    });

    testWidgets('mapel wajib dipilih', (tester) async {
      final h = await _pasang(tester, 'baru');
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 3?');
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(find.text('Pilih mapel soal dulu.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('draf setengah jadi tersimpan tanpa program dan tanpa peninjau', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const []);
      await _pilihMapel(tester, 'Pengetahuan Kuantitatif');
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 3?');
      await ketuk(tester, tombolBank('Simpan draf'));
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'buat');
      expect(t.payload['status'], 'draf');
      expect(t.payload['programId'], isNull);
      expect(t.payload['mapel'], 'pk');
      expect(t.payload['penulisUid'], uidAdminContoh);
      expect(t.payload['penulisNama'], 'Admin Contoh');
      expect(t.payload.containsKey('ditinjauOleh'), isFalse);
      expect(h.lokasi, '/admin/bank-soal');
      expect(find.text('Draf tersimpan di bank soal.'), findsOneWidget);
    });

    testWidgets('soal belum lengkap tidak bisa disetujui', (tester) async {
      final h = await _pasang(tester, 'baru');
      await _pilihMapel(tester, 'Pengetahuan Kuantitatif');
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 3?');
      await ketuk(tester, tombolBank('Simpan dan setujui'));
      expect(h.tulis.tulisan, isEmpty);
      expect(h.lokasi, '/admin/bank-soal/baru');
    });

    testWidgets('simpan dan setujui: satu tulisan dengan jejak peninjau', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const []);
      await _pilihMapel(tester, 'Pengetahuan Kuantitatif');
      await _isiLengkap(tester);
      await ketuk(tester, tombolBank('Simpan dan setujui'));
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'buat');
      expect(t.payload['status'], 'disetujui');
      expect(t.payload['programId'], isNull);
      expect(t.payload['ditinjauOleh'], uidAdminContoh);
      expect(t.payload['ditinjauPada'], isA<FieldValue>());
      expect(t.payload['catatanAdmin'], '');
      expect(find.text('Soal disimpan dan disetujui.'), findsOneWidget);
    });

    testWidgets('koneksi terputus: terkunci sampai server menjawab, boleh ditinggalkan, dan tidak tersimpan dua kali (A-227)', (tester) async {
      const pesan = 'Koneksi terputus. Soal ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini.';
      bool aktif(String label) => tester.widget<ButtonStyleButton>(tombolBank(label)).enabled;
      for (final akhir in ['tersimpan', 'ditolak', 'ditinggalkan']) {
        final server = Completer<String>();
        final tulis = FakeTulisBank()..galat = GalatTertunda(server.future);
        final h = await _pasang(tester, 'baru', soal: const [], tulis: tulis);
        await _pilihMapel(tester, 'Pengetahuan Kuantitatif');
        await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 3?');
        await ketuk(tester, tombolBank('Simpan draf'));
        await tester.pump(const Duration(seconds: 10));
        expect(find.text(pesan).hitTestable(), findsOneWidget, reason: 'menetap');
        expect(aktif('Simpan draf'), isFalse);
        expect(aktif('Simpan dan setujui'), isFalse);
        expect(find.byType(TextField).hitTestable(), findsNothing, reason: 'isian terkunci');
        switch (akhir) {
          case 'tersimpan':
            server.complete('baru-1');
            await tester.pumpAndSettle();
            expect(h.lokasi, '/admin/bank-soal');
            expect(find.text('Draf tersimpan di bank soal.'), findsOneWidget);
          case 'ditolak':
            server.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
            await tester.pumpAndSettle();
            expect(find.text(pesan), findsNothing);
            expect(find.text('Gagal menyimpan: Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
            expect(aktif('Simpan draf'), isTrue);
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            expect(find.text('Buang perubahan?'), findsOneWidget);
          case 'ditinggalkan':
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            expect(h.lokasi, '/admin/bank-soal');
            server.complete('baru-1');
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
        }
        expect(tulis.percobaan, 1);
      }
    });

    testWidgets('tersimpan selagi tertutup halaman lain atau menu: hanya formulirnya yang tertutup, dan tidak bisa disimpan lagi (A-227)', (tester) async {
      Future<(HasilPasang, FakeTulisBank, Completer<String>)> simpanTertunda() async {
        final server = Completer<String>();
        final tulis = FakeTulisBank()..galat = GalatTertunda(server.future);
        final h = await _pasang(tester, 'baru', soal: const [], tulis: tulis);
        await _pilihMapel(tester, 'Pengetahuan Kuantitatif');
        await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 3?');
        await ketuk(tester, tombolBank('Simpan draf'));
        return (h, tulis, server);
      }

      final (h, tulis, server) = await simpanTertunda();
      unawaited(h.router.push<void>('/profil'));
      await tester.pumpAndSettle();
      server.complete('baru-1');
      await tester.pumpAndSettle();
      expect(h.lokasi, '/profil');
      expect(find.text('Draf tersimpan di bank soal.'), findsOneWidget);
      h.router.pop();
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal');
      expect(tulis.percobaan, 1);

      final (menu, _, jawaban) = await simpanTertunda();
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      expect(find.text('Keluar'), findsOneWidget);
      jawaban.complete('baru-1');
      await tester.pumpAndSettle();
      expect(find.text('Keluar'), findsNothing);
      expect(menu.lokasi, '/admin/bank-soal');
    });

    testWidgets('tersimpan selagi tertutup halaman lain, lalu dibuka soal lain: soal itu tidak ikut ditutup (A-227)', (tester) async {
      final server = Completer<String>();
      final h = await _pasang(tester, 'baru', soal: _bernomor(), tulis: FakeTulisBank()..galat = GalatTertunda(server.future));
      await _pilihMapel(tester, 'Pengetahuan Kuantitatif');
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 3?');
      await ketuk(tester, tombolBank('Simpan draf'));
      unawaited(h.router.push<void>('/profil'));
      await tester.pumpAndSettle();
      server.complete('baru-1');
      await tester.pumpAndSettle();
      h.router.go('/admin/bank-soal/n1');
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/n1');
      expect(find.text('Isi soal n1'), findsOneWidget);
    });

    testWidgets('kembali dengan perubahan meminta konfirmasi', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const []);
      await isiKolom(tester, 'Pertanyaan', 'Belum selesai');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/baru');
      // Navigasi di luar tombol kembali (menu, alamat diketik) ditahan penjaga rute.
      h.router.go('/admin/bank-soal');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal');
      expect(h.tulis.tulisan, isEmpty);
    });
  });

  group('draf buatan admin', () {
    testWidgets('bisa diubah, disetujui, dan dihapus; draf tentor tidak bisa dihapus', (tester) async {
      await _pasang(tester, 'a1', soal: _semua);
      expect(tombolBank('Ubah isi'), findsOneWidget);
      expect(tombolBank('Setujui'), findsOneWidget);
      expect(find.byTooltip('Hapus soal'), findsOneWidget);
      await _pasang(tester, 'f1', soal: _semua);
      expect(find.byTooltip('Hapus soal'), findsNothing);
    });

    testWidgets('ubah isi: simpan draf lalu simpan dan setujui', (tester) async {
      final h = await _pasang(tester, 'a1', soal: _semua);
      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', '');
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(find.text('Teks soal masih kosong.'), findsOneWidget);
      await isiKolom(tester, 'Pertanyaan', 'Masih setengah jadi');
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(h.tulis.tulisan.single.aksi, 'ubahAdmin');
      expect(h.tulis.tulisan.single.payload.containsKey('status'), isFalse);

      await tester.tap(tombolBank('Ubah isi'));
      await tester.pumpAndSettle();
      await ketuk(tester, tombolBank('Simpan dan setujui'));
      final t = h.tulis.tulisan.last;
      expect(t.aksi, 'ubahAdmin');
      expect(t.payload['status'], 'disetujui');
      expect(t.payload['ditinjauOleh'], uidAdminContoh);
    });

    testWidgets('hapus meminta konfirmasi lalu kembali ke antrean', (tester) async {
      final h = await _pasang(tester, 'a1', soal: _semua);
      await tester.tap(find.byTooltip('Hapus soal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, isEmpty);
      await tester.tap(find.byTooltip('Hapus soal'));
      await tester.pumpAndSettle();
      await tester.tap(tombolBank('Hapus'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.aksi, 'hapus');
      expect(h.tulis.tulisan.single.id, 'a1');
      expect(h.lokasi, '/admin/bank-soal');
    });
  });

  group('hapus soal selain draf admin (A-228)', () {
    Future<void> tekanHapus(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Hapus soal'));
      await tester.pumpAndSettle();
    }

    testWidgets('disetujui dan belum dipakai: terhapus sesudah konfirmasi; soal tentor menyebut penulisnya', (tester) async {
      for (final (soal, isi) in [
        (_n('n2', StatusBank.disetujui, 1), 'Soal yang dihapus tidak bisa dikembalikan.'),
        (
          _n('n3', StatusBank.diajukan, 1, admin: false),
          'Soal ini ditulis Budi Contoh. Soal juga hilang dari Soal saya miliknya dan tidak bisa dikembalikan.',
        ),
        (
          butirLengkap('n4', StatusBank.disetujui, penulisNama: ' '),
          'Soal ini ditulis tentor. Soal juga hilang dari Soal saya miliknya dan tidak bisa dikembalikan.',
        ),
        (butirLengkap('n5', StatusBank.disetujui, timpa: {'penulisUid': null, 'penulisNama': null}), 'Soal yang dihapus tidak bisa dikembalikan.'),
      ]) {
        final h = await _pasang(tester, soal.id, soal: [soal]);
        await tekanHapus(tester);
        expect(find.text(isi), findsOneWidget, reason: soal.id);
        await tester.tap(tombolBank('Hapus'));
        await tester.pumpAndSettle();
        expect([for (final t in h.tulis.tulisan) (t.aksi, t.id)], [('hapus', soal.id)]);
        expect(h.lokasi, '/admin/bank-soal');
      }
    });

    testWidgets('yang dipakai di tryout ditolak, juga selama daftar tryout belum termuat', (tester) async {
      final soal = _n('n1', StatusBank.disetujui, 1, dipakai: ['ujian-1', 'hilang']);
      final h = await _pasang(tester, 'n1', soal: [soal]);
      await tekanHapus(tester);
      expect(find.text('Soal ini sudah dipakai di 1 tryout, jadi tidak bisa dihapus.'), findsOneWidget);
      expect(tombolBank('Hapus'), findsNothing);
      expect(h.tulis.percobaan, 0);

      final tidakDatang = StreamController<List<Ujian>>();
      addTearDown(tidakDatang.close);
      final t = await _pasang(tester, 'n1', soal: [soal], aliranUjian: () => tidakDatang.stream);
      await tekanHapus(tester);
      expect(find.text('Soal ini sudah dipakai di 2 tryout, jadi tidak bisa dihapus.'), findsOneWidget);
      expect(t.tulis.percobaan, 0);

      // Catatannya tertinggal: tryoutnya masih ada, tetapi soalnya sudah dikeluarkan dari sana (A-228).
      const lain = Soal(id: 'lain', subtesId: 'pk', urutan: 0, tipe: TipeSoal.pg, teks: 'lain');
      final k = await _pasang(tester, 'n1', soal: [soal], soalUjian: {'ujian-1': [lain]});
      await tekanHapus(tester);
      await tester.tap(tombolBank('Hapus'));
      await tester.pumpAndSettle();
      expect(k.tulis.tulisan.single.aksi, 'hapus');

      // Semua tryout yang memakainya sudah dihapus: boleh dihapus.
      final b = await _pasang(tester, 'n1', soal: [soal], ujian: const []);
      await tekanHapus(tester);
      await tester.tap(tombolBank('Hapus'));
      await tester.pumpAndSettle();
      expect(b.tulis.tulisan.single.aksi, 'hapus');
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (l, t) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('soal baru ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, 'baru', lebar: l, tinggi: t, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(['Mapel soal', 'Tipe soal', 'Pengelompokan', 'Simpan draf', 'Simpan dan setujui']));
        });
      }
    }

    /// Buka tindakan [teks]: tombol di bilah, ikon, atau menu "Tindakan lain" di ponsel.
    Future<void> tindakan(WidgetTester tester, String teks) async {
      if (tombolBank(teks).evaluate().isEmpty && find.byTooltip(teks).evaluate().isEmpty) {
        await tester.tap(find.byTooltip('Tindakan lain'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(teks));
      } else {
        await tester.tap(tombolBank(teks).evaluate().isEmpty ? find.byTooltip(teks) : tombolBank(teks));
      }
      await tester.pumpAndSettle();
    }

    // Isi khas tiap soal contoh: d1 diajukan, s5 disetujui dan sudah dipakai, r1 perlu revisi.
    const isiStatus = <String, List<String>>{
      'd1': ['Diajukan', 'Berapakah hasil 6 kali 7?', 'Enam kali tujuh sama dengan empat puluh dua.', 'Setujui & berikutnya'],
      's5': ['Disetujui', 'Dipakai di 1 tryout', 'Tryout UTBK 1', 'Berapakah 2 + 2?'],
      'r1': ['Perlu revisi', 'Catatan dari panitia', 'Kunci jawaban keliru.', 'Berapakah 2 + 2?'],
    };
    for (final (l, t) in ukuranLayar) {
      for (final skala in skalaTeks) {
        for (final id in ['d1', 's5', 'r1']) {
          testWidgets('tinjau $id ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
            await _pasang(tester, id, soal: _semua, lebar: l, tinggi: t, skala: skala);
            // Telusuri halaman tinjau bertahap: kepala, tampilan peserta, dan tombol keputusan yang sesuai statusnya.
            final h = await telusuriSemua(tester);
            expect(h.teks, containsAll(['Tinjau soal', 'Penulis: Budi Contoh', 'Tampilan peserta (dengan kunci dan pembahasan)', 'Pembahasan', ...isiStatus[id]!]), reason: id);
          });
        }
        testWidgets('ubah isi ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, 's5', soal: _semua, lebar: l, tinggi: t, skala: skala);
          await tindakan(tester, 'Ubah isi');
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Tipe soal',
            'Pilihan A',
            'Pilihan E',
            'Pengelompokan',
            'Tingkat kesulitan (opsional)',
            'Pratinjau selebar ponsel (dengan kunci)',
            'Dua ditambah dua sama dengan empat.',
            'Batal',
            'Simpan perubahan',
          ]));
        });
        testWidgets('panel nomor ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, 'n1', soal: _bernomor(), lebar: l, tinggi: t, skala: skala);
          final buka = find.byKey(const ValueKey('buka-panel-nomor'));
          if (buka.evaluate().isNotEmpty) {
            await tester.tap(buka);
            await tester.pumpAndSettle();
          }
          expect(find.byType(KotakNomor), findsNWidgets(4));
          expect(tester.takeException(), isNull);
        });
        testWidgets('dialog revisi ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, 'd1', soal: _semua, lebar: l, tinggi: t, skala: skala);
          await tindakan(tester, 'Minta revisi');
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Tulis bagian yang perlu diperbaiki. Penulis akan membaca catatan ini.',
            'Catatan revisi',
            'Batal',
            'Kirim revisi',
          ]));
        });
      }
    }
  });
}
