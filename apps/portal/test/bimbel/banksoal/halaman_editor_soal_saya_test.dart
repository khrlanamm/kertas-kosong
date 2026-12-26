import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show Keanggotaan;
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/layanan/batas_tulis.dart' show GalatTertunda;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/tulis_bank.dart';
import 'package:portal/widget/editor_konten.dart';

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_bank.dart';
import '../bantu/bantu_telusur.dart';

Future<HasilPasang> _pasang(
  WidgetTester tester,
  String soalId, {
  List<SoalBank>? soal,
  Keanggotaan? anggota,
  FakeTulisBank? tulis,
  PemilihGambar? pemilih,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  String? programContohNama,
}) {
  final a = anggota ?? keanggotaanTentorContoh();
  return pasangBank(
    tester,
    awal: '/soal-saya/$soalId',
    anggota: a,
    program: programContohNama == null ? null : programContoh(nama: programContohNama),
    tulis: tulis,
    pemilih: pemilih,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
    isi: (repo) {
      if (soal != null) repo.isiBankSoalSaya(a.uid, soal);
    },
  );
}

Keanggotaan _tentorSatuMapel() => Keanggotaan(
  uid: uidTentorContoh,
  programId: idProgramContoh,
  peran: PeranProgram.tentor,
  status: StatusPendaftar.diterima,
  mapel: const ['pk'],
  nama: 'Budi Contoh',
);

SoalBank _draf() => butirBank('pilihan ganda draf', id: 's1');
SoalBank _diajukan() => butirBank('pilihan ganda kompleks diajukan', id: 's2');
SoalBank _disetujui() => butirBank('disetujui dengan stimulus dan jejak pemakaian', id: 's5');
SoalBank _revisi() => butirBank('pilihan ganda draf', id: 's7', timpa: {'status': 'perlu_revisi', 'catatanAdmin': 'Pembahasan kurang lengkap.'});

Future<void> _isiPilihan(WidgetTester tester, List<String> teks) async {
  for (var i = 0; i < teks.length; i++) {
    await isiKolom(tester, 'Pilihan ${String.fromCharCode(65 + i)}', teks[i]);
  }
}

Finder get _kolomTeks => find.byType(TextField);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('keadaan data', () {
    testWidgets('memuat soal yang belum datang', (tester) async {
      await _pasang(tester, 's1', tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Memuat soal'), findsOneWidget);
    });

    testWidgets('galat membaca soal tampil dengan Coba lagi', (tester) async {
      final h = await _pasang(tester, 's1', tunggu: false);
      h.repo.gagal(KunciRepo.bankSoalSaya(uidTentorContoh), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
      await tester.pumpAndSettle();
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('soal tidak ditemukan', (tester) async {
      await _pasang(tester, 'tidak-ada', soal: [_draf()]);
      expect(find.text('Soal tidak ditemukan.'), findsOneWidget);
    });

    testWidgets('bukan tentor: halaman dijelaskan', (tester) async {
      await _pasang(tester, 'baru', anggota: keanggotaanPesertaContoh());
      expect(find.text('Halaman ini untuk tentor'), findsOneWidget);
      expect(tombolBank('Simpan draf'), findsNothing);
    });
  });

  group('soal baru', () {
    testWidgets('dua mapel: mapel wajib dipilih', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const []);
      expect(find.text('Soal baru'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsWidgets);
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(find.text('Pilih mapel soal dulu.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('simpan draf: payload persis kunci rules, status draf, lalu kembali ke daftar', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel());
      expect(find.text('Mapel: Pengetahuan Kuantitatif'), findsOneWidget);
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
      await ketuk(tester, tombolBank('Simpan draf'));

      expect(h.tulis.tulisan, hasLength(1));
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'buat');
      expect(t.payload.keys.toSet(), kunciBuatBank.toSet());
      expect(t.payload['status'], 'draf');
      expect(t.payload['mapel'], 'pk');
      expect(t.payload['programId'], idProgramContoh);
      expect(t.payload['penulisUid'], uidTentorContoh);
      expect(t.payload['penulisNama'], 'Budi Contoh');
      expect(t.payload['teks'], 'Berapakah 3 + 4?');
      expect(t.payload['tipe'], 'pg');
      expect(t.payload['kunci'], '', reason: 'pilihan ganda tanpa kunci dikirim sebagai teks kosong');
      expect(t.payload['stimulus'], isNull);
      for (final k in ['catatanAdmin', 'ditinjauOleh', 'ditinjauPada', 'dipakaiDi']) {
        expect(t.payload.containsKey(k), isFalse);
      }
      expect(h.lokasi, '/soal-saya');
      expect(find.text('Draf tersimpan.'), findsOneWidget);
    });

    testWidgets('validasi: teks kosong ditolak untuk draf; ajukan menuntut soal lengkap', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel());
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(find.text('Teks soal masih kosong.'), findsOneWidget);

      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
      await ketuk(tester, tombolBank('Ajukan'));
      expect(find.text('Pilihan A, B, C, D, dan E masih kosong. Isi, atau hapus pilihan itu.'), findsOneWidget);

      await _isiPilihan(tester, ['5', '6', '7', '8', '9']);
      await ketuk(tester, tombolBank('Ajukan'));
      expect(find.text('Pilih kunci jawaban.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('batas panjang: teks soal lebih dari 5000 karakter ditolak', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel());
      await isiKolom(tester, 'Pertanyaan', 'a' * 5001);
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(find.textContaining('Teks soal terlalu panjang'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('ajukan lengkap: konfirmasi lalu dokumen berstatus diajukan', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel());
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
      await _isiPilihan(tester, ['5', '6', '7', '8', '9']);
      await isiKolom(tester, 'Pembahasan', '3 + 4 = 7');
      await isiKolom(tester, 'Kelompok (opsional)', 'aritmetika');
      await ketuk(tester, find.byTooltip('Jadikan pilihan C kunci'));
      await ketuk(tester, tombolBank('Ajukan'));
      expect(find.text('Ajukan soal ini?'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty, reason: 'belum menulis sebelum dikonfirmasi');
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, isEmpty);

      await ketuk(tester, tombolBank('Ajukan'));
      await tester.tap(tombolBank('Ajukan').last);
      await tester.pumpAndSettle();
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'buat');
      expect(t.payload['status'], 'diajukan');
      expect(t.payload.keys.toSet(), kunciBuatBank.toSet());
      expect(t.payload['kunci'], 'c', reason: 'kunci memakai id pilihan ketiga');
      expect(t.payload['kelompok'], 'aritmetika');
      expect(t.payload['pembahasan'], '3 + 4 = 7');
      expect(((t.payload['opsi'] as List).map((o) => (o as Map)['teks'])), ['5', '6', '7', '8', '9']);
      expect(h.lokasi, '/soal-saya');
      expect(find.text('Soal diajukan ke panitia.'), findsOneWidget);
    });

    testWidgets('bacaan diisi menjadi stimulus {judul, teks}', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel());
      await isiKolom(tester, 'Pertanyaan', 'Apa ide pokok bacaan?');
      await isiKolom(tester, 'Judul bacaan', 'Hutan Kota');
      await isiKolom(tester, 'Isi bacaan', 'Hutan kota menyerap polusi udara.');
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(h.tulis.tulisan.single.payload['stimulus'], {'judul': 'Hutan Kota', 'teks': 'Hutan kota menyerap polusi udara.'});
    });

    testWidgets('galat tulis: pesan Indonesia, tombol aktif lagi, tetap di editor', (tester) async {
      final tulis = FakeTulisBank()..galat = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel(), tulis: tulis);
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(find.text('Gagal menyimpan: Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(h.lokasi, '/soal-saya/baru');
      expect(tester.widget<ButtonStyleButton>(tombolBank('Simpan draf')).onPressed, isNotNull);
    });

    testWidgets('koneksi terputus: terkunci sampai server menjawab, boleh ditinggalkan, dan tidak tersimpan dua kali (A-227)', (tester) async {
      const pesan = 'Koneksi terputus. Soal ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini.';
      bool aktif(String label) => tester.widget<ButtonStyleButton>(tombolBank(label)).enabled;
      for (final akhir in ['tersimpan', 'ditolak', 'ditinggalkan']) {
        final server = Completer<String>();
        final tulis = FakeTulisBank()..galat = GalatTertunda(server.future);
        final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel(), tulis: tulis);
        await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
        await ketuk(tester, tombolBank('Simpan draf'));
        await tester.pump(const Duration(seconds: 10));
        expect(find.text(pesan).hitTestable(), findsOneWidget, reason: 'menetap');
        expect(aktif('Simpan draf'), isFalse);
        expect(aktif('Ajukan'), isFalse);
        expect(find.byType(TextField).hitTestable(), findsNothing, reason: 'isian terkunci');
        switch (akhir) {
          case 'tersimpan':
            server.complete('baru-1');
            await tester.pumpAndSettle();
            expect(h.lokasi, '/soal-saya');
            expect(find.text('Draf tersimpan.'), findsOneWidget);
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
            expect(h.lokasi, '/soal-saya');
            server.complete('baru-1');
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
        }
        expect(tulis.percobaan, 1);
      }
    });

    testWidgets('tersimpan selagi tertutup halaman lain: halaman itu tetap terbuka, lalu Kembali menuju daftar soal (A-227)', (tester) async {
      final server = Completer<String>();
      final tulis = FakeTulisBank()..galat = GalatTertunda(server.future);
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel(), tulis: tulis);
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
      await ketuk(tester, tombolBank('Simpan draf'));
      unawaited(h.router.push<void>('/profil'));
      await tester.pumpAndSettle();
      server.complete('baru-1');
      await tester.pumpAndSettle();
      expect(h.lokasi, '/profil');
      expect(find.text('Draf tersimpan.'), findsOneWidget);
      h.router.pop();
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya');
      expect(tulis.percobaan, 1);
    });

    testWidgets('soal baru dengan bacaan soal lain: mapel, bacaan, dan kelompoknya terisi tanpa dianggap berubah, lalu disimpan sebagai soal baru (A-227)', (tester) async {
      const label = 'Soal lain dengan bacaan ini';
      await _pasang(tester, 's1', soal: [_draf()]);
      expect(find.text(label), findsNothing, reason: 'soal tanpa bacaan');

      final asal = _disetujui();
      final h = await _pasang(tester, 's5', soal: [asal]);
      await ketuk(tester, find.text(label));
      expect(h.lokasi, '/soal-saya/baru?dari=s5');
      String isi(String kolom) => tester.widget<TextField>(find.widgetWithText(TextField, kolom).first).controller!.text;
      expect(isi('Judul bacaan'), asal.stimulus!.judul);
      expect(isi('Isi bacaan'), asal.stimulus!.teks);
      expect(isi('Kelompok (opsional)'), asal.kelompok);
      expect(isi('Pertanyaan'), isEmpty);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(h.lokasi, '/soal-saya');

      h.router.go('/soal-saya/baru?dari=s5');
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
      await ketuk(tester, tombolBank('Simpan draf'));
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'buat');
      expect(t.payload['mapel'], asal.mapel);
      expect(t.payload['kelompok'], asal.kelompok);
      expect(t.payload['stimulus'], {'judul': asal.stimulus!.judul, 'teks': asal.stimulus!.teks});
    });

    testWidgets('Soal lain dengan bacaan ini: perubahan yang belum disimpan ditanyakan dulu; soal yang tidak ada membuka formulir kosong (A-227)', (tester) async {
      final draf = butirBank('disetujui dengan stimulus dan jejak pemakaian', id: 's8', timpa: {'status': 'draf'});
      final h = await _pasang(tester, 's8', soal: [draf]);
      await isiKolom(tester, 'Pertanyaan', 'Diubah');
      await ketuk(tester, find.text('Soal lain dengan bacaan ini'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Batal'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya/s8');
      await ketuk(tester, find.text('Soal lain dengan bacaan ini'));
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya/baru?dari=s8');

      await _pasang(tester, 'baru?dari=tidak-ada', soal: [draf]);
      expect(find.text('Soal baru'), findsOneWidget);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Judul bacaan').first).controller!.text, isEmpty);
    });

    testWidgets('pembaca layar: isian yang digulir keluar layar tetap ada, dan isinya tidak hilang (a1-33, A-227)', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel());
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
      final isian = find.widgetWithText(TextField, 'Pertanyaan');
      await tester.ensureVisible(find.widgetWithText(TextField, 'Kelompok (opsional)'));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(isian.hitTestable(), findsNothing, reason: 'sudah di luar layar');
      expect(isian, findsOneWidget);
      expect(namaKolomTerbaca(tester, isian), contains('Pertanyaan'));
      expect(tester.widget<TextField>(isian).controller!.text, 'Berapakah 3 + 4?');
      semantik.dispose();
    });

    testWidgets('bacaan harus berjudul dan berisi untuk diajukan; draf tidak (A-227)', (tester) async {
      final h = await _pasang(tester, 's8', soal: [butirBank('disetujui dengan stimulus dan jejak pemakaian', id: 's8', timpa: {'status': 'draf'})]);
      await isiKolom(tester, 'Judul bacaan', '');
      await ketuk(tester, tombolBank('Ajukan'));
      expect(find.text('Judul bacaan masih kosong.'), findsOneWidget);
      expect(h.tulis.tulisan, isEmpty);
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(h.tulis.tulisan.single.payload['stimulus'], containsPair('judul', ''));
    });

    testWidgets('tombol dinonaktifkan selama proses simpan', (tester) async {
      final tulis = FakeTulisBank()..tahan = Completer<void>();
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel(), tulis: tulis);
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 3 + 4?');
      await tester.ensureVisible(tombolBank('Simpan draf'));
      await tester.tap(tombolBank('Simpan draf'));
      await tester.pump();
      expect(tester.widget<ButtonStyleButton>(tombolBank('Simpan draf')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Ajukan')).onPressed, isNull);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      tulis.tahan!.complete();
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, hasLength(1));
      expect(h.lokasi, '/soal-saya');
    });

    testWidgets('kembali dengan perubahan meminta konfirmasi', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel());
      await isiKolom(tester, 'Pertanyaan', 'Setengah jadi');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya/baru');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya');
      expect(h.tulis.tulisan, isEmpty);
    });

    testWidgets('program selesai: soal baru tidak bisa dibuat', (tester) async {
      await _pasang(tester, 'baru', soal: const [], programContohNama: 'tampilNama lengkap dan rekaman diturunkan');
      expect(find.text('Program sudah selesai, jadi soal baru tidak bisa dibuat.'), findsOneWidget);
      expect(tombolBank('Simpan draf'), findsNothing);
    });
  });

  group('ubah soal yang ada', () {
    testWidgets('draf terbuka dengan isinya; simpan draf memakai kunci ubah rules saja', (tester) async {
      final h = await _pasang(tester, 's1', soal: [_draf()]);
      expect(find.text('Ubah soal'), findsOneWidget);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Pertanyaan').first).controller!.text, 'Berapakah 2 + 2?');
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 2 + 3?');
      await ketuk(tester, tombolBank('Simpan draf'));
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'ubahPenulis');
      expect(t.id, 's1');
      expect(t.payload.keys.toSet(), kunciUbahBank.toSet());
      expect(t.payload['status'], 'draf');
      expect(t.payload['teks'], 'Berapakah 2 + 3?');
      expect(t.payload['kunci'], 'B');
      expect(t.payload.containsKey('mapel'), isFalse);
      expect(h.lokasi, '/soal-saya');
    });

    testWidgets('toleransi yang tidak terbaca menahan Simpan draf dan Ajukan (A-221)', (tester) async {
      final isian = butirBank('pilihan ganda draf', id: 's1', timpa: {'tipe': 'isian', 'kunci': {'jawaban': ['12'], 'numerik': true, 'toleransi': 0}});
      final h = await _pasang(tester, 's1', soal: [isian]);
      await isiKolom(tester, 'Toleransi (±)', 'setengah');
      for (final tombol in ['Simpan draf', 'Ajukan']) {
        await ketuk(tester, tombolBank(tombol));
        expect(find.text('Toleransi harus berupa angka 0 atau lebih.'), findsWidgets, reason: tombol);
        expect(find.text('Ajukan soal ini?'), findsNothing);
        expect(h.tulis.tulisan, isEmpty, reason: tombol);
      }
      await isiKolom(tester, 'Toleransi (±)', '0,5');
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(h.tulis.tulisan.single.payload['kunci'], {'jawaban': ['12'], 'numerik': true, 'toleransi': 0.5});
    });

    testWidgets('gambar dari situs luar menahan Simpan draf dan Ajukan (A-226)', (tester) async {
      final h = await _pasang(tester, 's1', soal: [_draf()]);
      await isiKolom(tester, 'Pertanyaan', 'Lihat ![grafik](https://i.imgur.com/contoh.png)');
      for (final t in ['Simpan draf', 'Ajukan']) {
        await ketuk(tester, tombolBank(t));
        expect(find.text('Ada gambar dari situs luar yang tidak akan tampil. Unggah gambarnya lewat tombol gambar.'), findsOneWidget, reason: t);
        expect(h.tulis.tulisan, isEmpty, reason: t);
        await tutupPesan(tester);
      }
    });

    testWidgets('perlu revisi: catatan admin tampil dan soal bisa diajukan ulang', (tester) async {
      final h = await _pasang(tester, 's7', soal: [_revisi()]);
      expect(find.text('Perlu revisi'), findsOneWidget);
      expect(find.text('Pembahasan kurang lengkap.'), findsOneWidget);
      await ketuk(tester, tombolBank('Ajukan'));
      await tester.tap(tombolBank('Ajukan').last);
      await tester.pumpAndSettle();
      final t = h.tulis.tulisan.single;
      expect(t.aksi, 'ubahPenulis');
      expect(t.payload['status'], 'diajukan');
      expect(t.payload.keys.toSet(), kunciUbahBank.toSet());
    });

    for (final (nama, butir, pesan) in [
      ('diajukan', _diajukan, 'Soal ini sedang diperiksa panitia dan tidak bisa diubah dulu.'),
      ('disetujui', _disetujui, 'Soal ini sudah disetujui panitia dan tidak bisa diubah.'),
    ]) {
      testWidgets('$nama: hanya baca, tanpa tombol simpan, ajukan, dan hapus', (tester) async {
        final b = butir();
        await _pasang(tester, b.id, soal: [b]);
        expect(find.text('Lihat soal'), findsOneWidget);
        expect(find.text(pesan), findsOneWidget);
        expect(tombolBank('Simpan draf'), findsNothing);
        expect(tombolBank('Ajukan'), findsNothing);
        expect(find.byTooltip('Hapus soal'), findsNothing);
        expect(_kolomTeks, findsNothing, reason: 'tidak ada kolom isian');
        expect(find.text('Tampilan peserta (dengan kunci dan pembahasan)'), findsOneWidget);
      });
    }

    testWidgets('sesudah Simpan draf, catatan panitia tetap terbaca di draf; tidak di soal yang sudah diajukan lagi (A-228)', (tester) async {
      SoalBank bercatatan(StatusBank status) => butirLengkap('s8', status, timpa: {'catatanAdmin': 'Pembahasan kurang lengkap.'});
      await _pasang(tester, 's8', soal: [bercatatan(StatusBank.draf)]);
      expect(find.text('Pembahasan kurang lengkap.'), findsOneWidget);
      await _pasang(tester, 's8', soal: [bercatatan(StatusBank.diajukan)]);
      expect(find.text('Pembahasan kurang lengkap.'), findsNothing);
      await _pasang(tester, 's1', soal: [_draf()]);
      expect(find.text('Catatan dari panitia'), findsNothing);
    });

    testWidgets('ajukan tanpa pembahasan: akibatnya disebut, dan tetap bisa diajukan (A-228)', (tester) async {
      const kalimat = 'Pembahasan belum diisi, jadi peserta tidak akan melihat penjelasan soal ini.';
      final h = await _pasang(tester, 's9', soal: [butirLengkap('s9', StatusBank.draf, timpa: {'pembahasan': ''})]);
      await ketuk(tester, tombolBank('Ajukan'));
      expect(find.textContaining(kalimat), findsOneWidget);
      await tester.tap(tombolBank('Ajukan').last);
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.payload['status'], 'diajukan');

      await _pasang(tester, 's9', soal: [butirLengkap('s9', StatusBank.draf)]);
      await ketuk(tester, tombolBank('Ajukan'));
      expect(find.text('Ajukan soal ini?'), findsOneWidget);
      expect(find.textContaining(kalimat), findsNothing);
    });

    testWidgets('tentor tanpa mapel di slot: alasannya bukan program selesai (A-228)', (tester) async {
      final tanpaMapel = Keanggotaan(
        uid: uidTentorContoh,
        programId: idProgramContoh,
        peran: PeranProgram.tentor,
        status: StatusPendaftar.diterima,
        nama: 'Budi Contoh',
      );
      await _pasang(tester, 's1', soal: [_draf()], anggota: tanpaMapel);
      expect(find.text('Kamu belum punya mapel di slot mana pun. Hubungi panitia untuk mengubah soal ini.'), findsOneWidget);
      expect(find.textContaining('Program sudah selesai'), findsNothing);
      expect(tombolBank('Simpan draf'), findsNothing);
      await _pasang(tester, 'baru', soal: const [], anggota: tanpaMapel);
      expect(find.text('Kamu belum punya mapel di slot mana pun. Hubungi panitia untuk menulis soal.'), findsOneWidget);
      final diajukan = _diajukan();
      await _pasang(tester, diajukan.id, soal: [diajukan], anggota: tanpaMapel);
      expect(find.text('Soal ini sedang diperiksa panitia dan tidak bisa diubah dulu.'), findsOneWidget);
    });

    testWidgets('program selesai membekukan draf juga', (tester) async {
      await _pasang(tester, 's1', soal: [_draf()], programContohNama: 'tampilNama lengkap dan rekaman diturunkan');
      expect(find.text('Program sudah selesai, jadi soal ini tidak bisa diubah lagi.'), findsOneWidget);
      expect(tombolBank('Simpan draf'), findsNothing);
    });

    testWidgets('hapus draf: konfirmasi lalu dokumen dihapus', (tester) async {
      final h = await _pasang(tester, 's1', soal: [_draf()]);
      await tester.tap(find.byTooltip('Hapus soal'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus soal ini?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan, isEmpty);
      await tester.tap(find.byTooltip('Hapus soal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus').last);
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.aksi, 'hapus');
      expect(h.tulis.tulisan.single.id, 's1');
      expect(h.lokasi, '/soal-saya');
    });

    testWidgets('hapus gagal: pesan galat dan tetap di editor', (tester) async {
      final tulis = FakeTulisBank()..galat = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      final h = await _pasang(tester, 's1', soal: [_draf()], tulis: tulis);
      await tester.tap(find.byTooltip('Hapus soal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus').last);
      await tester.pumpAndSettle();
      expect(find.text('Gagal menghapus: Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(h.lokasi, '/soal-saya/s1');
    });

    testWidgets('tipe lain (tabel benar/salah dan isian) memakai kunci masing-masing', (tester) async {
      final bs = butirBank('benar-salah', id: 's3');
      final isian = butirBank('isian numerik', id: 's4');
      final h = await _pasang(tester, 's3', soal: [bs, isian]);
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(h.tulis.tulisan.single.payload['kunci'], {'p1': true, 'p2': false});
      expect(h.tulis.tulisan.single.payload['labelBs'], ['Benar', 'Salah']);
      h.router.go('/soal-saya/s4');
      await tester.pumpAndSettle();
      await ketuk(tester, tombolBank('Simpan draf'));
      final k = h.tulis.tulisan.last.payload['kunci'] as Map;
      expect(k.keys.toSet(), {'jawaban', 'numerik', 'toleransi'});
      expect(h.tulis.tulisan.last.payload['opsi'], isEmpty);
    });
  });

  group('soal berubah di tempat lain selagi halamannya terbuka (A-228)', () {
    const spanduk = 'Soal ini diubah di tempat lain sesudah kamu membukanya.';
    SoalBank soal(StatusBank status, String teks, {String catatan = '', Map<String, Object?> timpa = const {}}) =>
        butirLengkap('k1', status, teks: teks, timpa: {'catatanAdmin': catatan, ...timpa});
    Finder kolom(String label) => find.widgetWithText(TextField, label);
    String isi(WidgetTester tester, String label) => tester.widget<TextField>(kolom(label).first).controller!.text;
    bool aktif(WidgetTester tester, String teks) => tester.widget<ButtonStyleButton>(tombolBank(teks)).onPressed != null;
    Future<void> datang(WidgetTester tester, HasilPasang h, SoalBank baru) async {
      h.repo.isiBankSoalSaya(uidTentorContoh, [baru]);
      await tester.pumpAndSettle();
    }

    testWidgets('dibetulkan panitia selagi diperiksa: tampilan dan formulirnya ikut, dan yang diajukan lagi isi terbaru', (tester) async {
      final h = await _pasang(tester, 'k1', soal: [soal(StatusBank.diajukan, 'Teks lama')]);
      await datang(tester, h, soal(StatusBank.diajukan, 'Teks dibetulkan'));
      expect(find.text('Teks dibetulkan'), findsOneWidget);
      expect(find.text('Teks lama'), findsNothing);
      await datang(tester, h, soal(StatusBank.perluRevisi, 'Teks dibetulkan', catatan: 'Tambah pilihan.'));
      expect(isi(tester, 'Pertanyaan'), 'Teks dibetulkan');
      expect(find.text(spanduk), findsNothing);
      await isiKolom(tester, 'Pembahasan', 'Pembahasan baru');
      await ketuk(tester, tombolBank('Ajukan'));
      await tester.tap(tombolBank('Ajukan').last);
      await tester.pumpAndSettle();
      expect(h.tulis.tulisan.single.payload['teks'], 'Teks dibetulkan');
      expect(h.tulis.tulisan.single.payload['pembahasan'], 'Pembahasan baru');
    });

    testWidgets('pilihannya tidak tertumpuk saat isinya dimuat lagi', (tester) async {
      final h = await _pasang(tester, 'k1', soal: [soal(StatusBank.draf, 'Teks lama')]);
      final sebelum = find.byTooltip(RegExp('^Hapus pilihan')).evaluate().length;
      expect(sebelum, greaterThan(1));
      await datang(tester, h, soal(StatusBank.draf, 'Teks baru'));
      expect(isi(tester, 'Pertanyaan'), 'Teks baru');
      expect(find.byTooltip(RegExp('^Hapus pilihan')).evaluate().length, sebelum);
    });

    testWidgets('sedang disunting: diberi tahu, dan tidak bisa disimpan sebelum memilih; Tetap pakai isianku menyimpan isian sendiri', (tester) async {
      final h = await _pasang(tester, 'k1', soal: [soal(StatusBank.draf, 'Teks lama')]);
      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri');
      await datang(tester, h, soal(StatusBank.draf, 'Dari tab lain'));
      expect(find.text(spanduk), findsOneWidget);
      expect(isi(tester, 'Pertanyaan'), 'Isian sendiri');
      expect(aktif(tester, 'Simpan draf'), isFalse);
      expect(aktif(tester, 'Ajukan'), isFalse);
      await ketuk(tester, tombolBank('Tetap pakai isianku'));
      expect(find.text(spanduk), findsNothing);
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(h.tulis.tulisan.single.payload['teks'], 'Isian sendiri');
    });

    testWidgets('Muat versi terbaru mengganti isian sesudah konfirmasi, dan perubahan berikutnya diberitahukan lagi', (tester) async {
      final h = await _pasang(tester, 'k1', soal: [soal(StatusBank.draf, 'Teks lama')]);
      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri');
      await datang(tester, h, soal(StatusBank.draf, 'Dari tab lain'));
      await ketuk(tester, tombolBank('Muat versi terbaru'));
      await tester.tap(find.widgetWithText(TextButton, 'Batal'));
      await tester.pumpAndSettle();
      expect(isi(tester, 'Pertanyaan'), 'Isian sendiri');
      await ketuk(tester, tombolBank('Muat versi terbaru'));
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(isi(tester, 'Pertanyaan'), 'Dari tab lain');
      expect(find.text(spanduk), findsNothing);
      expect(aktif(tester, 'Simpan draf'), isTrue);
      // Tidak ada yang belum disimpan lagi: kembali tanpa pertanyaan, dan versi berikutnya langsung dimuat.
      await datang(tester, h, soal(StatusBank.draf, 'Dari tab lain lagi'));
      expect(isi(tester, 'Pertanyaan'), 'Dari tab lain lagi');
      await isiKolom(tester, 'Pertanyaan', 'Isian kedua');
      await datang(tester, h, soal(StatusBank.draf, 'Versi keempat'));
      expect(find.text(spanduk), findsOneWidget);
    });

    testWidgets('hanya status atau catatannya yang berubah: isian tetap, tanpa pemberitahuan', (tester) async {
      final h = await _pasang(tester, 'k1', soal: [soal(StatusBank.draf, 'Teks lama')]);
      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri');
      await datang(tester, h, soal(StatusBank.perluRevisi, 'Teks lama', catatan: 'Perbaiki.'));
      expect(find.text(spanduk), findsNothing);
      expect(isi(tester, 'Pertanyaan'), 'Isian sendiri');
      expect(aktif(tester, 'Ajukan'), isTrue);
    });

    testWidgets('simpanan sendiri tidak dianggap perubahan orang lain, juga bila gagal lalu isiannya diteruskan', (tester) async {
      final tulis = FakeTulisBank()..tahan = Completer<void>();
      final h = await _pasang(tester, 'k1', soal: [soal(StatusBank.draf, 'Teks lama')], tulis: tulis);
      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri');
      await tester.tap(tombolBank('Simpan draf'));
      await tester.pump();
      // Firestore menampilkan tulisan sendiri sebelum server menjawab.
      h.repo.isiBankSoalSaya(uidTentorContoh, [soal(StatusBank.draf, 'Isian sendiri')]);
      await tester.pump();
      await tester.pump();
      expect(find.text(spanduk), findsNothing);
      tulis.galat = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      tulis.tahan!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Gagal menyimpan'), findsOneWidget);
      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri diteruskan');
      expect(find.text(spanduk), findsNothing);
      await datang(tester, h, soal(StatusBank.draf, 'Teks lama'));
      expect(find.text(spanduk), findsNothing, reason: 'tulisan sendiri ditolak server: kembali ke isi yang tadi dibuka');
      expect(isi(tester, 'Pertanyaan'), 'Isian sendiri diteruskan');
    });

    testWidgets('berubah selagi "Ajukan soal ini?" terbuka: isi lama tidak terkirim (A-228)', (tester) async {
      const minta = 'Soal ini baru saja diubah di tempat lain. Periksa isinya dulu, lalu ajukan lagi.';
      for (final menyunting in [false, true]) {
        final h = await _pasang(tester, 'k1', soal: [soal(StatusBank.perluRevisi, 'Teks lama')]);
        if (menyunting) await isiKolom(tester, 'Pembahasan', 'Isian sendiri');
        await ketuk(tester, tombolBank('Ajukan'));
        expect(find.text('Ajukan soal ini?'), findsOneWidget);
        await datang(tester, h, soal(StatusBank.perluRevisi, 'Dibetulkan panitia'));
        await tester.tap(tombolBank('Ajukan').last);
        await tester.pumpAndSettle();
        expect(h.tulis.percobaan, 0, reason: 'menyunting: $menyunting');
        expect(find.text(minta), findsOneWidget);
        expect(find.text(spanduk), menyunting ? findsOneWidget : findsNothing);
        if (!menyunting) {
          expect(isi(tester, 'Pertanyaan'), 'Dibetulkan panitia');
          await ketuk(tester, tombolBank('Ajukan'));
          await tester.tap(tombolBank('Ajukan').last);
          await tester.pumpAndSettle();
          expect(h.tulis.tulisan.single.payload['teks'], 'Dibetulkan panitia');
        }
      }
    });

    testWidgets('soalnya dihapus: isian yang belum disimpan tetap terbaca dan tidak bisa disimpan; tanpa isian, soalnya tidak ditemukan (A-228)', (tester) async {
      const dihapus = 'Soal ini sudah dihapus. Salin isinya bila masih perlu, lalu tutup.';
      Future<HasilPasang> hilang(bool menyunting, {double lebar = 390, double tinggi = 844, double skala = 1}) async {
        final h = await _pasang(tester, 'k1', soal: [soal(StatusBank.perluRevisi, 'Teks lama')], lebar: lebar, tinggi: tinggi, skala: skala);
        if (menyunting) await isiKolom(tester, 'Pembahasan', 'Pembahasan panjang');
        h.repo.isiBankSoalSaya(uidTentorContoh, const []);
        await tester.pumpAndSettle();
        return h;
      }

      await hilang(false);
      expect(find.text('Soal tidak ditemukan.'), findsOneWidget);
      expect(find.text(dihapus), findsNothing);

      final h = await hilang(true);
      expect(find.text(dihapus), findsOneWidget);
      expect(isi(tester, 'Pembahasan'), 'Pembahasan panjang');
      expect(aktif(tester, 'Simpan draf'), isFalse);
      expect(aktif(tester, 'Ajukan'), isFalse);
      expect(find.byTooltip('Hapus soal'), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(tombolBank('Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya');

      await hilang(true, lebar: 320, tinggi: 568, skala: 2);
      expect(tester.takeException(), isNull);

      // Dihapus selagi "Ajukan soal ini?" terbuka.
      final d = await _pasang(tester, 'k1', soal: [soal(StatusBank.perluRevisi, 'Teks lama')]);
      await isiKolom(tester, 'Pembahasan', 'Pembahasan panjang');
      await ketuk(tester, tombolBank('Ajukan'));
      d.repo.isiBankSoalSaya(uidTentorContoh, const []);
      await tester.pumpAndSettle();
      await tester.tap(tombolBank('Ajukan').last);
      await tester.pumpAndSettle();
      expect(d.tulis.percobaan, 0);
      expect(isi(tester, 'Pembahasan'), 'Pembahasan panjang');
    });

    testWidgets('spanduknya muat di layar kecil dengan teks besar', (tester) async {
      final h = await _pasang(tester, 'k1', soal: [soal(StatusBank.draf, 'Teks lama')], lebar: 360, tinggi: 640, skala: 2);
      await isiKolom(tester, 'Pertanyaan', 'Isian sendiri');
      await datang(tester, h, soal(StatusBank.draf, 'Dari tab lain'));
      expect(tester.takeException(), isNull);
      await ketuk(tester, tombolBank('Tetap pakai isianku'));
      expect(find.text(spanduk), findsNothing);
    });
  });

  group('gambar', () {
    Future<void> pilihGambar(WidgetTester tester, BerkasGambar berkas) async {
      _terakhir = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel(), pemilih: () async => berkas);
    }

    testWidgets('gambar png valid diunggah ke penulis bank dan disisipkan sebagai Markdown', (tester) async {
      await pilihGambar(tester, (nama: 'diagram.png', ekstensi: 'png', data: pngKecil()));
      await ketuk(tester, find.text('Gambar').at(1));
      expect(_terakhir!.tulis.unggahan, hasLength(1));
      expect(_terakhir!.tulis.unggahan.single.uid, uidTentorContoh);
      final teks = tester.widget<TextField>(find.widgetWithText(TextField, 'Pertanyaan').first).controller!.text;
      expect(teks, contains('![gambar](https://kertaskosong.id/bank/gambar.png)'));
    });

    for (final (jenis, berkas) in <(String, BerkasGambar)>[
      ('jpeg', (nama: 'foto.JPG', ekstensi: 'JPG', data: jpegKecil())),
      ('webp', (nama: 'foto.webp', ekstensi: 'webp', data: webpKecil())),
    ]) {
      testWidgets('$jenis valid juga diterima', (tester) async {
        await pilihGambar(tester, berkas);
        await ketuk(tester, find.text('Gambar').at(1));
        expect(_terakhir!.tulis.unggahan, hasLength(1));
      });
    }

    for (final (nama, berkas, pesan) in <(String, BerkasGambar, String)>[
      ('gif', (nama: 'anim.gif', ekstensi: 'gif', data: Uint8List.fromList('GIF89a'.codeUnits)), 'Gambar harus berformat JPEG, PNG, atau WebP.'),
      ('svg', (nama: 'bagan.svg', ekstensi: 'svg', data: Uint8List.fromList('<svg/>'.codeUnits)), 'Gambar harus berformat JPEG, PNG, atau WebP.'),
      ('isi bukan gambar', (nama: 'palsu.png', ekstensi: 'png', data: Uint8List.fromList([1, 2, 3, 4, 5])), 'Isi berkas bukan gambar JPEG, PNG, atau WebP yang sah.'),
      ('tepat 2 MiB', (nama: 'besar.png', ekstensi: 'png', data: Uint8List(batasGambarBankByte)..setRange(0, 8, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])), 'Ukuran gambar harus kurang dari 2 MB.'),
      ('kosong', (nama: 'kosong.png', ekstensi: 'png', data: Uint8List(0)), 'Berkas gambar kosong.'),
    ]) {
      testWidgets('gambar tidak valid ditolak ($nama): pesan tampil dan tidak ada unggahan', (tester) async {
        await pilihGambar(tester, berkas);
        await ketuk(tester, find.text('Gambar').at(1));
        expect(find.text(pesan), findsOneWidget);
        expect(_terakhir!.tulis.unggahan, isEmpty);
        final teks = tester.widget<TextField>(find.widgetWithText(TextField, 'Pertanyaan').first).controller!.text;
        expect(teks, isEmpty);
      });
    }

    testWidgets('unggahan gagal: pesan galat, teks tidak berubah', (tester) async {
      final tulis = FakeTulisBank()..galat = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel(), tulis: tulis, pemilih: () async => (nama: 'a.png', ekstensi: 'png', data: pngKecil()));
      await ketuk(tester, find.text('Gambar').at(1));
      expect(find.text('Gagal mengunggah gambar. Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(h.tulis.unggahan, isEmpty);
    });
  });

  group('gambar yang masih dikirim (A-227)', () {
    const tunggu = 'Tunggu gambar selesai diunggah.';

    testWidgets('Simpan draf dan Ajukan menunggu gambar dari kolom mana pun, termasuk bacaan', (tester) async {
      // Tombol "Gambar" pertama milik bacaan, kedua milik pertanyaan.
      for (final (ke, label) in [(0, 'Isi bacaan'), (1, 'Pertanyaan')]) {
        final tulis = FakeTulisBank()..tahanUnggah = Completer<void>();
        final h = await _pasang(tester, 's1', soal: [_draf()], tulis: tulis, pemilih: () async => (nama: 'a.png', ekstensi: 'png', data: pngKecil()));
        final tombol = find.text('Gambar').at(ke);
        await tester.ensureVisible(tombol);
        await tester.pump();
        await tester.tap(tombol);
        await tester.pump();
        await tester.pump();
        expect(find.text(tunggu), findsOneWidget, reason: label);
        expect(tester.widget<OutlinedButton>(tombolBank('Simpan draf')).enabled, isFalse);
        expect(tester.widget<FilledButton>(tombolBank('Ajukan')).enabled, isFalse);
        tulis.tahanUnggah!.complete();
        await tester.pumpAndSettle();
        expect(find.text(tunggu), findsNothing);
        expect(tester.widget<TextField>(find.widgetWithText(TextField, label).first).controller!.text, contains('![gambar]('));
        await ketuk(tester, tombolBank('Simpan draf'));
        expect(h.tulis.untuk('ubahPenulis'), hasLength(1));
      }
    });

    testWidgets('kembali selagi mengirim ditanyakan, dan gambar yang terlambat tidak menimbulkan galat', (tester) async {
      final tulis = FakeTulisBank()..tahanUnggah = Completer<void>();
      final h = await _pasang(tester, 's1', soal: [_draf()], tulis: tulis, pemilih: () async => (nama: 'a.png', ekstensi: 'png', data: pngKecil()));
      final tombol = find.text('Gambar').at(1);
      await tester.ensureVisible(tombol);
      await tester.pump();
      await tester.tap(tombol);
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya');
      tulis.tahanUnggah!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('tombol kembali sistem (PopScope)', () {
    /// Editor yang dibuka dengan push dari daftar, seperti lewat tombol "Soal baru": riwayat profil, daftar, editor.
    Future<HasilPasang> pasangDariDaftar(WidgetTester tester, String soalId, {List<SoalBank> soal = const []}) async {
      final a = _tentorSatuMapel();
      final h = await pasangBank(tester, awal: '/profil', anggota: a, isi: (repo) => repo.isiBankSoalSaya(a.uid, soal));
      h.router.push('/soal-saya');
      await tester.pumpAndSettle();
      h.router.push('/soal-saya/$soalId');
      await tester.pumpAndSettle();
      return h;
    }

    Future<void> kembaliSistem(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    String isiPertanyaan(WidgetTester tester) => tester.widget<TextField>(find.widgetWithText(TextField, 'Pertanyaan').first).controller!.text;

    testWidgets('dengan perubahan: konfirmasi dulu, Batal menjaga isian, Buang kembali ke daftar lewat pop', (tester) async {
      final h = await pasangDariDaftar(tester, 'baru');
      await isiKolom(tester, 'Pertanyaan', 'Soal panjang yang belum disimpan');

      await kembaliSistem(tester);
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya/baru');
      expect(isiPertanyaan(tester), 'Soal panjang yang belum disimpan');

      await kembaliSistem(tester);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya');
      expect(h.router.canPop(), isTrue, reason: 'editor dibuka dengan push, jadi keluarnya pop: riwayat di bawahnya (profil) tetap ada');
      expect(h.tulis.tulisan, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('soal yang ada: mengubah teks lalu kembali sistem juga meminta konfirmasi', (tester) async {
      final h = await pasangDariDaftar(tester, 's1', soal: [_draf()]);
      await isiKolom(tester, 'Pertanyaan', 'Berapakah 2 + 3?');
      await kembaliSistem(tester);
      expect(find.text('Buang perubahan?'), findsOneWidget);
      expect(h.lokasi, '/soal-saya/s1');
    });

    testWidgets('tanpa perubahan: kembali sistem langsung keluar tanpa konfirmasi', (tester) async {
      final h = await pasangDariDaftar(tester, 'baru');
      await kembaliSistem(tester);
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(h.lokasi, '/soal-saya');
      expect(h.router.canPop(), isTrue);
    });

    testWidgets('dibuka langsung tanpa riwayat: Buang menuju daftar lewat go', (tester) async {
      final h = await _pasang(tester, 'baru', soal: const [], anggota: _tentorSatuMapel());
      await isiKolom(tester, 'Pertanyaan', 'Setengah jadi');
      await kembaliSistem(tester);
      expect(find.text('Buang perubahan?'), findsOneWidget);
      expect(h.lokasi, '/soal-saya/baru');
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tombol kembali di bilah atas ikut memakai pop bila editor dibuka dengan push', (tester) async {
      final h = await pasangDariDaftar(tester, 'baru');
      await isiKolom(tester, 'Pertanyaan', 'Setengah jadi');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya');
      expect(h.router.canPop(), isTrue);
    });

    testWidgets('soal hanya baca: kembali sistem langsung keluar', (tester) async {
      final h = await pasangDariDaftar(tester, 's5', soal: [_disetujui()]);
      await kembaliSistem(tester);
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(h.lokasi, '/soal-saya');
    });
  });

  group('ukuran layar dan skala teks', () {
    // Isi khas tiap soal contoh: s1 pilihan ganda, s3 tabel benar/salah, s4 isian numerik.
    const isiTipe = <String, List<String>>{
      's1': ['Pilihan jawaban (pilih satu kunci)', 'Pilihan A', 'Pilihan E', 'Tambah pilihan'],
      's3': ['Pernyataan dan kunci', 'Benar / Salah', 'Pernyataan 2', 'Tambah pernyataan'],
      's4': ['Kunci jawaban isian', 'Jawaban berupa angka', 'Jawaban yang diterima (satu per baris)'],
    };
    for (final (l, t) in ukuranLayar) {
      for (final skala in skalaTeks) {
        for (final id in ['s1', 's3', 's4']) {
          testWidgets('editor draf $id ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
            await _pasang(tester, id, soal: [_draf(), butirBank('benar-salah', id: 's3'), butirBank('isian numerik', id: 's4')], lebar: l, tinggi: t, skala: skala);
            // Telusuri seluruh editor bertahap sampai tombol di paling bawah; isi khas tiap tipe soal harus tampil.
            final h = await telusuriSemua(tester);
            expect(h.teks, containsAll(['Draf', 'Pengetahuan Kuantitatif', 'Tipe soal', 'Bacaan (opsional)', 'Pertanyaan', 'Pembahasan', 'Pengelompokan', 'Kelompok (opsional)', 'Simpan draf', 'Ajukan', ...isiTipe[id]!]), reason: id);
            expect(tombolBank('Ajukan'), findsOneWidget);
          });
        }
        testWidgets('editor pilihan ganda kompleks ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, 's9', soal: [butirBank('pilihan ganda kompleks diajukan', id: 's9', timpa: {'status': 'draf'})], lebar: l, tinggi: t, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Draf',
            'Tipe soal',
            'Bacaan (opsional)',
            'Pertanyaan',
            'Pilihan jawaban (centang semua yang benar)',
            'Pilihan A',
            'Pilihan E',
            'Tambah pilihan',
            'Pembahasan',
            'Pengelompokan',
            'Kelompok (opsional)',
            'Simpan draf',
            'Ajukan',
          ]));
        });
        testWidgets('editor baru ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, 'baru', soal: const [], lebar: l, tinggi: t, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Mapel soal',
            'Pilih dari mapel yang kamu ampu. Tidak bisa diubah setelah disimpan.',
            'Tipe soal',
            'Bacaan (opsional)',
            'Pertanyaan',
            'Pilihan jawaban (pilih satu kunci)',
            'Pilihan E',
            'Pembahasan',
            'Pengelompokan',
            'Kelompok (opsional)',
            'Simpan draf',
          ]));
        });
        testWidgets('hanya baca ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, 's5', soal: [_disetujui()], lebar: l, tinggi: t, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Disetujui',
            'Soal ini sudah disetujui panitia dan tidak bisa diubah.',
            'Tampilan peserta (dengan kunci dan pembahasan)',
            'Berapakah 2 + 2?',
            'Dua ditambah dua sama dengan empat.',
          ]));
          expect(h.ada('Simpan draf'), isFalse, reason: 'soal disetujui hanya bisa dibaca');
        });
      }
    }
  });
}

HasilPasang? _terakhir;
