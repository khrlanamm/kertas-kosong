import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show Keanggotaan, Orang, Slot;
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart' show ProgramBimbel;
import 'package:portal/halaman/bimbel/tentor/form_materi.dart';
import 'package:portal/halaman/bimbel/tentor/providers_tentor.dart' show PemilihBerkas;
import 'package:portal/layanan/batas_tulis.dart' show GalatTertunda;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/tulis_materi.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/widget/konten.dart' show bantuanMarkdown;

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_tentor.dart';
import '../bantu/bantu_telusur.dart';

const String _pid = idProgramContoh;

/// Materi awal: tautan dan berkas milik saya, catatan milik tentor lain.
List<Materi> _awal() => [
  materiUji(n: 1, judul: 'Tautan saya'),
  materiUji(n: 2, jenis: JenisMateri.berkas, judul: 'Berkas saya'),
  materiUji(n: 3, jenis: JenisMateri.catatan, judul: 'Catatan tentor lain', penulis: 'uid-tentor-lain', teks: 'Isi **penting**.'),
];

class _Uji {
  _Uji(this.repo, this.penyimpan, this.pembuka);

  final FakeRepoBimbel repo;
  final PenyimpanPalsu penyimpan;
  final PembukaPalsu pembuka;
}

Future<_Uji> _buka(
  WidgetTester tester, {
  List<Materi>? awal,
  PemilihBerkas? pemilih,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  ProgramBimbel? program,
  void Function(PenyimpanPalsu)? atur,
}) async {
  final repo = FakeRepoBimbel();
  final prog = program ?? programUji();
  isiDasbor(repo, program: prog);
  isiMateriKosong(repo);
  repo.isiAbsenPertemuan(_pid, 'A_pk_1', const []);
  repo.isiBankSoalSaya(uidTentorContoh, const []);
  final penyimpan = PenyimpanPalsu(repo: repo);
  isiMateriAwal(penyimpan, awal ?? _awal());
  atur?.call(penyimpan);
  final pembuka = PembukaPalsu();
  await pasangBeranda(
    tester,
    repo: repo,
    konteks: konteksUji(program: prog),
    penyimpan: penyimpan,
    pembuka: pembuka,
    pemilih: pemilih,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
  );
  await sentuh(tester, find.widgetWithText(FilledButton, prog.status.nilai == 'selesai' ? 'Lihat materi' : 'Kelola materi').first);
  await tunggu(tester, 8);
  return _Uji(repo, penyimpan, pembuka);
}

Finder _kolom(String label) => find.widgetWithText(TextField, label);

Future<void> _isi(WidgetTester tester, String label, String teks) async {
  await tester.enterText(_kolom(label), teks);
  await tester.pump();
}

Finder get _simpan => find.widgetWithText(FilledButton, 'Simpan');

/// Batal dengan isian yang berubah bertanya dulu.
Future<void> _batalBuang(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(TextButton, 'Batal'));
  await tunggu(tester);
  expect(find.text('Buang perubahan?'), findsOneWidget);
  await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
  await tunggu(tester);
  expect(find.text('Buang perubahan?'), findsNothing);
}

Future<void> _bukaForm(WidgetTester tester, String tombol) async {
  await sentuh(tester, find.widgetWithText(FilledButton, tombol));
  await tunggu(tester, 4);
}

PemilihBerkas _pemilih(String nama, {int? ukuran, Uint8List? data, bool tanpaData = false}) =>
    () async => BerkasPilihan(nama: nama, ukuran: ukuran ?? (data?.length ?? 1024), data: tanpaData ? null : (data ?? Uint8List.fromList(List.filled(1024, 1))));

void main() {
  setUpAll(() async {
    await siapkanLokal();
    await muatFontPortal();
  });

  group('daftar materi', () {
    testWidgets('menampilkan jenis, judul, penulis, dan aksi hanya untuk milik sendiri', (tester) async {
      await _buka(tester);
      expect(find.textContaining('Kelas A · Pengetahuan Kuantitatif'), findsOneWidget);
      expect(find.text('Tautan saya'), findsOneWidget);
      expect(find.text('Berkas saya'), findsOneWidget);
      expect(find.text('Catatan tentor lain'), findsOneWidget);
      expect(find.text('oleh Budi Contoh'), findsNWidgets(2));
      expect(find.text('oleh tentor lain atau panitia'), findsOneWidget);
      expect(find.textContaining('Untuk mengubah atau menghapus materi tentor lain, hubungi panitia.'), findsOneWidget);
      expect(find.text('3 dari 20 materi'), findsOneWidget);
      expect(find.text('Tautan ke contoh.id'), findsOneWidget);
      expect(find.text('modul.pdf (2,0 MB)'), findsOneWidget);
      // Ubah dan hapus hanya pada dua materi buatan sendiri.
      expect(find.widgetWithText(TextButton, 'Ubah'), findsNWidgets(2));
      expect(find.widgetWithText(TextButton, 'Hapus'), findsNWidgets(2));
      expect(find.text('Buatanmu'), findsNWidgets(2));
    });

    testWidgets('urut menurut waktu dibuat', (tester) async {
      await _buka(tester, awal: [materiUji(n: 1, judul: 'Terbaru', dibuat: DateTime.utc(2027, 3, 4)), materiUji(n: 2, judul: 'Terlama', dibuat: DateTime.utc(2027, 3, 1))]);
      expect(tester.getTopLeft(find.text('Terlama')).dy, lessThan(tester.getTopLeft(find.text('Terbaru')).dy));
    });

    testWidgets('penulis yang akunnya dihapus', (tester) async {
      await _buka(tester, awal: [materiUji(n: 1, penulis: null)]);
      expect(find.text('oleh Akun penulis sudah dihapus'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Ubah'), findsNothing);
    });

    testWidgets('kosong', (tester) async {
      await _buka(tester, awal: const []);
      expect(find.text('Belum ada materi'), findsOneWidget);
      expect(find.text('0 dari 20 materi'), findsOneWidget);
    });

    testWidgets('galat membaca materi menampilkan pesan dan coba lagi', (tester) async {
      final u = await _buka(tester);
      u.repo.gagal(KunciRepo.materi(_pid, 'A_pk_1'), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await tunggu(tester, 4);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('memuat saat aliran materi belum tiba', (tester) async {
      final repo = FakeRepoBimbel();
      isiDasbor(repo);
      repo.isiAbsenPertemuan(_pid, 'A_pk_1', const []);
      repo.isiBankSoalSaya(uidTentorContoh, const []);
      await pasangBeranda(tester, repo: repo, penyimpan: PenyimpanPalsu(repo: repo));
      await sentuh(tester, find.widgetWithText(FilledButton, 'Kelola materi').first);
      await tunggu(tester, 4);
      expect(find.text('Memuat materi'), findsOneWidget);
    });

    testWidgets('tautan: buka di tab baru lewat pembuka', (tester) async {
      final u = await _buka(tester);
      await sentuh(tester, find.text('Buka tautan'));
      expect(u.pembuka.dibuka.map((e) => e.toString()), ['https://contoh.id/materi']);
    });

    testWidgets('berkas: unduh membuka alamat unduhan di tab baru', (tester) async {
      final u = await _buka(tester);
      await sentuh(tester, find.text('Unduh'));
      await tunggu(tester);
      expect(u.penyimpan.log, contains('url:materi/$_pid/A_pk_1/A_pk_1_2.pdf'));
      expect(u.pembuka.dibuka.single.scheme, 'https');
      expect(u.pembuka.dibuka.single.host, 'firebasestorage.googleapis.com');
      // Safari di iPhone menahan tab yang dibuka sesudah menunggu (r5-25).
      expect(find.text('Berkas dibuka di tab baru. Bila tidak terbuka, tekan Buka lagi.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.widgetWithText(SnackBarAction, 'Buka lagi'));
      await tester.pump();
      expect(u.pembuka.dibuka, hasLength(2));
      expect(u.pembuka.dibuka.toSet(), hasLength(1));
      expect(u.penyimpan.log.where((l) => l.startsWith('url:')), hasLength(1));
    });

    testWidgets('berkas: galat unduh menampilkan pesan', (tester) async {
      final u = await _buka(tester, atur: (p) => p.galatUrl = FirebaseException(plugin: 'firebase_storage', code: 'object-not-found'));
      await sentuh(tester, find.text('Unduh'));
      await tunggu(tester);
      expect(find.textContaining('Berkas belum bisa diunduh'), findsOneWidget);
      expect(u.pembuka.dibuka, isEmpty);
    });

    testWidgets('catatan memakai Konten (tautan luar tampil dengan host)', (tester) async {
      await _buka(tester, awal: [materiUji(n: 1, jenis: JenisMateri.catatan, teks: '[Latihan](https://contoh.id/latihan) dan ![x](https://tracker.evil.com/p.gif)')]);
      await sentuh(tester, find.text('Lihat catatan'));
      expect(find.textContaining('(contoh.id)', findRichText: true), findsOneWidget);
      expect(find.text('Gambar dari situs luar tidak ditampilkan'), findsOneWidget);
    });
  });

  testWidgets('pembaca layar: tombol tiap materi menyebut judulnya (A-205)', (tester) async {
    final semantik = tester.ensureSemantics();
    await _buka(
      tester,
      awal: [
        materiUji(n: 1, judul: 'Rangkuman'),
        materiUji(n: 2, judul: 'Latihan'),
        materiUji(n: 3, jenis: JenisMateri.berkas, judul: 'Modul'),
      ],
      tinggi: 2000,
    );
    periksaNamaTombol([
      for (final judul in ['Rangkuman', 'Latihan']) 'Buka tautan $judul',
      'Unduh Modul',
      for (final judul in ['Rangkuman', 'Latihan', 'Modul']) ...['Ubah $judul', 'Hapus $judul'],
    ]);
    semantik.dispose();
  });

  group('tambah tautan', () {
    testWidgets('menyimpan dokumen dengan nomor bebas terkecil dan menampilkan host serta peringatan', (tester) async {
      final u = await _buka(tester, awal: [materiUji(n: 1), materiUji(n: 3)]);
      await _bukaForm(tester, 'Tambah tautan');
      expect(find.textContaining('Tautan membuka situs luar'), findsOneWidget);
      await _isi(tester, 'Judul materi', 'Latihan soal');
      await _isi(tester, 'Tautan (https://...)', 'https://latihan.contoh.id/soal?x=1');
      expect(find.text('Tujuan tautan: latihan.contoh.id'), findsOneWidget);
      await sentuh(tester, _simpan);
      await tunggu(tester, 4);
      expect(find.text('Materi ditambahkan.'), findsOneWidget);
      final d = u.penyimpan.dokumen['$_pid/A_pk_1_2']!;
      expect(d['judul'], 'Latihan soal');
      expect(d['url'], 'https://latihan.contoh.id/soal?x=1');
      expect(d.keys.toSet(), KunciMateri.tautan);
      expect(d['penulisUid'], uidTentorContoh);
      expect(find.text('Latihan soal'), findsOneWidget);
    });

    testWidgets('tautan tidak sah ditolak dengan pesan, tidak ada tulisan', (tester) async {
      final u = await _buka(tester);
      await _bukaForm(tester, 'Tambah tautan');
      await _isi(tester, 'Judul materi', 'Latihan');
      for (final url in ['http://contoh.id/x', 'javascript:alert(1)', 'https://127.0.0.1/x', 'https://contoh.id:8080']) {
        await _isi(tester, 'Tautan (https://...)', url);
        await sentuh(tester, _simpan);
        expect(find.textContaining('Tautan harus diawali https://'), findsWidgets, reason: url);
      }
      expect(u.penyimpan.log.where((l) => l.startsWith('buat')), isEmpty);
      expect(find.text('Tujuan tautan: contoh.id'), findsNothing);
    });

    testWidgets('pesan tautan rapat terbaca utuh di layar 320 dengan teks dua kali', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      await _buka(tester, lebar: 320, tinggi: 1600, skala: 2);
      // Yang pertama selalu pesan di bawah kolomnya; catatan menampilkan pesan yang sama sekali lagi di spanduk.
      void utuh(String pesan) => expect(paragraf(tester, find.text(pesan).first).didExceedMaxLines, isFalse, reason: pesan);

      await _bukaForm(tester, 'Tambah tautan');
      await _isi(tester, 'Judul materi', 'Kelas https://meet.google.com/abc-defg-hij');
      await _isi(tester, 'Tautan (https://...)', 'https://meet.google.com/abc-defg-hij');
      await sentuh(tester, _simpan);
      utuh('Judul tidak boleh memuat tautan rapat (Meet atau Zoom).');
      utuh('Tautan rapat (Meet atau Zoom) tidak bisa dijadikan materi. Tautan rapat dibagikan fasilitator.');
      await _batalBuang(tester);

      await _bukaForm(tester, 'Tambah catatan');
      await _isi(tester, 'Catatan', 'Gabung https://meet.google.com/abc-defg-hij');
      await sentuh(tester, _simpan);
      utuh('Catatan tidak boleh memuat tautan rapat (Meet atau Zoom). Tautan rapat dibagikan fasilitator.');
    });

    testWidgets('judul kosong ditolak', (tester) async {
      final u = await _buka(tester);
      await _bukaForm(tester, 'Tambah tautan');
      await _isi(tester, 'Tautan (https://...)', 'https://contoh.id/x');
      await sentuh(tester, _simpan);
      expect(find.text('Judul belum diisi.'), findsWidgets);
      expect(u.penyimpan.log.where((l) => l.startsWith('buat')), isEmpty);
    });

    testWidgets('batal menutup tanpa menulis', (tester) async {
      final u = await _buka(tester);
      await _bukaForm(tester, 'Tambah tautan');
      await sentuh(tester, find.widgetWithText(TextButton, 'Batal'));
      await tunggu(tester);
      expect(find.byType(FormMateri), findsNothing);
      expect(u.penyimpan.log.where((l) => l.startsWith('buat')), isEmpty);
    });

    testWidgets('galat tulis ditampilkan di dialog dan tombol aktif lagi', (tester) async {
      final u = await _buka(tester, atur: (p) => p.galatBuat = FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await _bukaForm(tester, 'Tambah tautan');
      await _isi(tester, 'Judul materi', 'Latihan');
      await _isi(tester, 'Tautan (https://...)', 'https://contoh.id/x');
      await sentuh(tester, _simpan);
      await tunggu(tester);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.byType(FormMateri), findsOneWidget);
      expect(tester.widget<FilledButton>(_simpan).onPressed, isNotNull);
      expect(u.penyimpan.percobaanBuat, hasLength(1));
    });

    testWidgets('koneksi terputus: formulir terkunci sampai server menjawab, boleh ditutup, dan tidak tersimpan dua kali (A-227)', (tester) async {
      const pesan = 'Koneksi terputus. Materi ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini.';
      for (final akhir in ['tersimpan', 'ditolak', 'ditutup']) {
        await tester.pumpWidget(const SizedBox());
        final server = Completer<void>();
        final u = await _buka(tester, atur: (p) => p.galatBuat = GalatTertunda(server.future));
        await _bukaForm(tester, 'Tambah tautan');
        await _isi(tester, 'Judul materi', 'Latihan');
        await _isi(tester, 'Tautan (https://...)', 'https://contoh.id/x');
        await sentuh(tester, _simpan);
        await tester.pump(const Duration(seconds: 10));
        expect(find.text(pesan).hitTestable(), findsOneWidget, reason: 'masih tampil');
        expect(tester.widget<FilledButton>(_simpan).onPressed, isNull);
        expect(tester.widget<TextField>(_kolom('Judul materi')).enabled, isFalse);
        expect(find.bySemanticsLabel('Menyimpan'), findsNothing);
        switch (akhir) {
          case 'tersimpan':
            server.complete();
            await tunggu(tester);
            expect(find.byType(FormMateri), findsNothing);
            expect(find.text('Materi ditambahkan.'), findsOneWidget);
          case 'ditolak':
            server.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
            await tunggu(tester);
            expect(find.text(pesan), findsNothing);
            expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
            expect(tester.widget<FilledButton>(_simpan).onPressed, isNotNull);
            await _batalBuang(tester);
          case 'ditutup':
            await sentuh(tester, find.widgetWithText(TextButton, 'Tutup'));
            await tunggu(tester);
            expect(find.text('Buang perubahan?'), findsNothing);
            expect(find.byType(FormMateri), findsNothing);
            server.complete();
            await tunggu(tester);
            expect(tester.takeException(), isNull);
        }
        expect(u.penyimpan.percobaanBuat, hasLength(1));
      }
    });
  });

  group('Simpan ditolak: sebabnya terlihat dan terdengar (A-217)', () {
    const periksa = 'Periksa lagi isian yang ditandai.';

    /// Pesan [teks] tepat di atas tombol, di dalam layar, dan dibacakan pembaca layar.
    void terlihat(WidgetTester tester, String teks) {
      final pesan = find.text(teks).hitTestable();
      expect(pesan, findsOneWidget, reason: teks);
      expect(tester.getRect(pesan).bottom, lessThanOrEqualTo(tester.getRect(_simpan).top));
      expect(
        find.semantics.byPredicate((n) => n.label == teks && n.flagsCollection.isLiveRegion && !n.flagsCollection.isHidden),
        findsOne,
        reason: teks,
      );
    }

    testWidgets('ponsel dengan papan ketik terbuka: isian yang salah dan jawaban server di atas tombol', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      final semantik = tester.ensureSemantics();
      final galat = FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      final u = await _buka(tester, atur: (p) => p.galatBuat = galat);
      await _bukaForm(tester, 'Tambah tautan');
      tester.view.physicalSize = const Size(390, 330);
      await tunggu(tester);
      expect(find.text(periksa), findsNothing, reason: 'belum pernah ditekan Simpan');
      await tester.tap(_simpan);
      await tunggu(tester);
      terlihat(tester, periksa);
      expect(u.penyimpan.percobaanBuat, isEmpty);

      await _isi(tester, 'Judul materi', 'Latihan');
      await _isi(tester, 'Tautan (https://...)', 'https://contoh.id/x');
      expect(find.text(periksa), findsNothing);
      // Gagang kursor kolom yang berfokus digambar di atas dialog, tepat di tempat pesannya.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.tap(_simpan);
      await tunggu(tester, 4);
      terlihat(tester, GalatBimbel.dari(galat).pesan);
      expect(tester.takeException(), isNull);
      semantik.dispose();
    });

    testWidgets('360x640 dengan teks 200%: tanpa luapan', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      await _buka(tester, lebar: 360, tinggi: 640, skala: 2);
      for (final jenis in ['Tambah tautan', 'Tambah catatan']) {
        await _bukaForm(tester, jenis);
        await tester.tap(_simpan);
        await tunggu(tester);
        expect(find.text(periksa), findsOneWidget, reason: jenis);
        expect(tester.takeException(), isNull, reason: jenis);
        await tester.tap(find.widgetWithText(TextButton, 'Batal'));
        await tunggu(tester);
      }
    });
  });

  group('tambah catatan', () {
    testWidgets('menyimpan catatan, dengan pratinjau memakai Konten', (tester) async {
      final u = await _buka(tester, awal: const []);
      await _bukaForm(tester, 'Tambah catatan');
      await _isi(tester, 'Judul materi', 'Ringkasan');
      expect(find.text('$bantuanMarkdown\n0/5000 karakter'), findsOneWidget);
      await _isi(tester, 'Catatan', 'Rumus **penting** dan ![x](https://tracker.evil.com/p.gif)');
      await sentuh(tester, find.text('Pratinjau'));
      expect(find.text('Gambar dari situs luar tidak ditampilkan'), findsOneWidget);
      await sentuh(tester, _simpan);
      await tunggu(tester, 4);
      expect(find.text('Materi ditambahkan.'), findsOneWidget);
      final d = u.penyimpan.dokumen['$_pid/A_pk_1_1']!;
      expect(d['jenis'], 'catatan');
      expect(d.keys.toSet(), KunciMateri.catatan);
    });

    testWidgets('tautan rapat memunculkan peringatan langsung dan ditolak saat simpan', (tester) async {
      final u = await _buka(tester, awal: const []);
      await _bukaForm(tester, 'Tambah catatan');
      await _isi(tester, 'Judul materi', 'Ringkasan');
      for (final t in ['Gabung https://meet.google.com/abc-defg-hij', 'https://us02web.zoom.us/j/123456', 'zoom.us/wc/9', 'zoom.us/my/nama']) {
        await _isi(tester, 'Catatan', t);
        expect(find.textContaining('tidak boleh memuat tautan rapat'), findsWidgets, reason: t);
        await sentuh(tester, _simpan);
        expect(find.textContaining('tidak boleh memuat tautan rapat'), findsWidgets);
      }
      expect(u.penyimpan.log.where((l) => l.startsWith('buat')), isEmpty);
    });

    testWidgets('lebih dari 5000 karakter ditolak', (tester) async {
      final u = await _buka(tester, awal: const []);
      await _bukaForm(tester, 'Tambah catatan');
      await _isi(tester, 'Judul materi', 'Panjang');
      await _isi(tester, 'Catatan', 'a' * 5001);
      await sentuh(tester, _simpan);
      expect(find.textContaining('maksimal 5000'), findsWidgets);
      expect(u.penyimpan.log.where((l) => l.startsWith('buat')), isEmpty);
    });
  });

  group('tambah berkas', () {
    testWidgets('pilih, unggah dengan metadata benar, lalu dokumen dibuat', (tester) async {
      final u = await _buka(tester, awal: [materiUji(n: 1)], pemilih: _pemilih('Modul Fisika.pdf'));
      await _bukaForm(tester, 'Unggah berkas');
      await sentuh(tester, find.text('Pilih berkas'));
      expect(find.text('Modul Fisika.pdf (1 KB)'), findsOneWidget);
      // Judul terisi dari nama berkas.
      expect(tester.widget<TextField>(_kolom('Judul materi')).controller!.text, 'Modul Fisika');
      await sentuh(tester, find.widgetWithText(FilledButton, 'Unggah'));
      await tunggu(tester, 4);
      expect(find.text('Berkas diunggah.'), findsOneWidget);
      const path = 'materi/$_pid/A_pk_1/A_pk_1_2.pdf';
      expect(u.penyimpan.metaBerkas[path], (tipe: 'application/pdf', uid: uidTentorContoh));
      final d = u.penyimpan.dokumen['$_pid/A_pk_1_2']!;
      expect(d['path'], path);
      expect(d.keys.toSet(), KunciMateri.berkas);
    });

    testWidgets('tanpa berkas dipilih: pesan, tidak mengunggah', (tester) async {
      final u = await _buka(tester, pemilih: _pemilih('x.pdf'));
      await _bukaForm(tester, 'Unggah berkas');
      await _isi(tester, 'Judul materi', 'Modul');
      await sentuh(tester, find.widgetWithText(FilledButton, 'Unggah'));
      expect(find.text('Pilih berkas dulu.'), findsWidgets);
      expect(u.penyimpan.log.where((l) => l.startsWith('unggah')), isEmpty);
    });

    testWidgets('berkas lebih dari 20 MB ditolak', (tester) async {
      final u = await _buka(tester, pemilih: _pemilih('besar.pdf', ukuran: 25 * 1024 * 1024, tanpaData: true));
      await _bukaForm(tester, 'Unggah berkas');
      await sentuh(tester, find.text('Pilih berkas'));
      await _isi(tester, 'Judul materi', 'Besar');
      await sentuh(tester, find.widgetWithText(FilledButton, 'Unggah'));
      expect(find.text('Ukuran berkas maksimal 20 MB.'), findsWidgets);
      expect(u.penyimpan.log.where((l) => l.startsWith('unggah')), isEmpty);
    });

    testWidgets('jenis berkas terlarang ditolak', (tester) async {
      final u = await _buka(tester, pemilih: _pemilih('halaman.html'));
      await _bukaForm(tester, 'Unggah berkas');
      await sentuh(tester, find.text('Pilih berkas'));
      await sentuh(tester, find.widgetWithText(FilledButton, 'Unggah'));
      expect(find.textContaining('Jenis berkas tidak diizinkan'), findsWidgets);
      expect(u.penyimpan.log.where((l) => l.startsWith('unggah')), isEmpty);
    });

    testWidgets('kemajuan tampil, tombol dinonaktifkan, dan unggahan bisa dibatalkan', (tester) async {
      final tahan = Completer<void>();
      final u = await _buka(tester, pemilih: _pemilih('modul.pdf'), atur: (p) => p.tahanUnggah = tahan);
      await _bukaForm(tester, 'Unggah berkas');
      await sentuh(tester, find.text('Pilih berkas'));
      await sentuh(tester, find.widgetWithText(FilledButton, 'Unggah'));
      expect(find.text('Mengunggah 40%'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Unggah')).onPressed, isNull);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Batal')).onPressed, isNull);
      await sentuh(tester, find.text('Batalkan unggahan'));
      await tunggu(tester);
      expect(find.textContaining('Unggahan dibatalkan'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(u.penyimpan.dokumen.keys.where((k) => k.endsWith('_4')), isEmpty);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Unggah')).onPressed, isNotNull);
    });

    testWidgets('unggahan yang diam 15 detik memberi tahu sebabnya, dan pesannya hilang begitu bergerak lagi (b1-39)', (tester) async {
      final tahan = Completer<void>();
      final u = await _buka(tester, pemilih: _pemilih('modul.pdf'), atur: (p) => p.tahanUnggah = tahan);
      await _bukaForm(tester, 'Unggah berkas');
      await sentuh(tester, find.text('Pilih berkas'));
      await sentuh(tester, find.widgetWithText(FilledButton, 'Unggah'));
      final diam = find.textContaining('Unggahan belum bergerak. Periksa koneksimu.');
      await tester.pump(const Duration(seconds: 14));
      expect(diam, findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(diam, findsOneWidget);
      // Kabar ulang dengan angka yang sama bukan kemajuan.
      u.penyimpan.kemajuanUnggah!(0.4);
      await tester.pump();
      expect(diam, findsOneWidget);
      u.penyimpan.kemajuanUnggah!(0.5);
      await tester.pump();
      expect(diam, findsNothing);
      await tester.pump(const Duration(seconds: 15));
      expect(diam, findsOneWidget);
      await sentuh(tester, find.text('Batalkan unggahan'));
      await tunggu(tester);
      expect(find.byType(FormMateri), findsOneWidget);
      expect(diam, findsNothing);
      await _batalBuang(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('selesai unggah menutup dialog setelah kemajuan', (tester) async {
      final tahan = Completer<void>();
      final u = await _buka(tester, pemilih: _pemilih('modul.pdf'), atur: (p) => p.tahanUnggah = tahan);
      await _bukaForm(tester, 'Unggah berkas');
      await sentuh(tester, find.text('Pilih berkas'));
      await sentuh(tester, find.widgetWithText(FilledButton, 'Unggah'));
      tahan.complete();
      await tunggu(tester, 5);
      expect(find.byType(FormMateri), findsNothing);
      expect(u.penyimpan.dokumen.keys.where((k) => k.contains('A_pk_1_')), hasLength(4));
    });

    testWidgets('berkas sudah terunggah, dokumennya tertunda: tanpa kemajuan dan tombol batal unggahan (A-227)', (tester) async {
      final u = await _buka(tester, pemilih: _pemilih('modul.pdf'), atur: (p) => p.galatBuat = GalatTertunda(Completer<void>().future));
      await _bukaForm(tester, 'Unggah berkas');
      await sentuh(tester, find.text('Pilih berkas'));
      await sentuh(tester, find.widgetWithText(FilledButton, 'Unggah'));
      await tunggu(tester);
      expect(find.textContaining('Materi ini terkirim sendiri'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Batalkan unggahan'), findsNothing);
      expect(u.penyimpan.berkas, hasLength(greaterThan(0)), reason: 'berkasnya tidak dibuang');
    });
  });

  group('nomor id, balapan, dan batas', () {
    testWidgets('balapan: nomor berikutnya dipakai dan kedua materi tampil', (tester) async {
      final u = await _buka(tester, atur: (p) => p.bentrokId.add('A_pk_1_4'));
      await _bukaForm(tester, 'Tambah tautan');
      await _isi(tester, 'Judul materi', 'Balapan');
      await _isi(tester, 'Tautan (https://...)', 'https://contoh.id/x');
      await sentuh(tester, _simpan);
      await tunggu(tester, 4);
      expect(u.penyimpan.percobaanBuat, ['A_pk_1_4', 'A_pk_1_5']);
      expect(find.text('Materi ditambahkan.'), findsOneWidget);
      expect(find.text('Balapan'), findsOneWidget);
      expect(find.text('Materi tentor lain'), findsOneWidget);
    });

    testWidgets('balapan terus-menerus: pesan jelas setelah tiga percobaan', (tester) async {
      final u = await _buka(tester, atur: (p) => p.bentrokId.addAll(['A_pk_1_4', 'A_pk_1_5', 'A_pk_1_6', 'A_pk_1_7']));
      await _bukaForm(tester, 'Tambah tautan');
      await _isi(tester, 'Judul materi', 'Balapan');
      await _isi(tester, 'Tautan (https://...)', 'https://contoh.id/x');
      await sentuh(tester, _simpan);
      await tunggu(tester, 4);
      expect(find.textContaining('ditambahkan bersamaan'), findsOneWidget);
      expect(u.penyimpan.percobaanBuat, hasLength(3));
      expect(find.byType(FormMateri), findsOneWidget);
    });

    testWidgets('batas 20 materi: tombol tambah nonaktif dengan penjelasan', (tester) async {
      await _buka(tester, awal: [for (var i = 1; i <= 20; i++) materiUji(n: i, judul: 'Materi $i')]);
      expect(find.text('20 dari 20 materi'), findsOneWidget);
      for (final t in ['Tambah tautan', 'Tambah catatan', 'Unggah berkas']) {
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, t)).onPressed, isNull, reason: t);
      }
      expect(find.textContaining('batas maksimal'), findsOneWidget);
      expect(find.textContaining('minta panitia menghapus materi tentor lain'), findsOneWidget);
    });

    testWidgets('19 materi: masih bisa menambah nomor 20', (tester) async {
      final u = await _buka(tester, awal: [for (var i = 1; i <= 19; i++) materiUji(n: i, judul: 'Materi $i')]);
      await _bukaForm(tester, 'Tambah tautan');
      await _isi(tester, 'Judul materi', 'Terakhir');
      await _isi(tester, 'Tautan (https://...)', 'https://contoh.id/x');
      await sentuh(tester, _simpan);
      await tunggu(tester, 4);
      expect(u.penyimpan.dokumen.keys, contains('$_pid/A_pk_1_20'));
    });
  });

  group('ubah dan hapus', () {
    testWidgets('ubah tautan milik sendiri: isian terisi, tersimpan lewat pembaruan', (tester) async {
      final u = await _buka(tester);
      await sentuh(tester, find.widgetWithText(TextButton, 'Ubah').first);
      await tunggu(tester, 4);
      expect(find.text('Ubah tautan'), findsOneWidget);
      expect(tester.widget<TextField>(_kolom('Judul materi')).controller!.text, 'Tautan saya');
      await _isi(tester, 'Judul materi', 'Judul baru');
      await sentuh(tester, find.widgetWithText(FilledButton, 'Simpan perubahan'));
      await tunggu(tester, 4);
      expect(find.text('Perubahan disimpan.'), findsOneWidget);
      expect(u.penyimpan.log, contains('perbarui:A_pk_1_1'));
      expect(u.penyimpan.dokumen['$_pid/A_pk_1_1']!['judul'], 'Judul baru');
      expect(find.text('Judul baru'), findsOneWidget);
    });

    testWidgets('ubah berkas: hanya judul', (tester) async {
      await _buka(tester);
      await sentuh(tester, find.widgetWithText(TextButton, 'Ubah').last);
      await tunggu(tester, 4);
      expect(find.text('Ubah berkas'), findsOneWidget);
      expect(find.textContaining('Berkas tidak bisa diganti'), findsOneWidget);
      expect(find.text('Pilih berkas'), findsNothing);
    });

    testWidgets('hapus: konfirmasi, berkas lalu dokumen terhapus', (tester) async {
      final u = await _buka(tester);
      await sentuh(tester, find.widgetWithText(TextButton, 'Hapus').last);
      expect(find.text('Hapus materi ini?'), findsOneWidget);
      await sentuh(tester, find.widgetWithText(FilledButton, 'Hapus'));
      await tunggu(tester, 4);
      expect(find.text('Materi dihapus.'), findsOneWidget);
      expect(u.penyimpan.log.where((l) => l.startsWith('hapus')).toList(), ['hapusBerkas:materi/$_pid/A_pk_1/A_pk_1_2.pdf', 'hapusDokumen:A_pk_1_2']);
      expect(find.text('Berkas saya'), findsNothing);
    });

    testWidgets('hapus dibatalkan di konfirmasi: tidak ada yang terhapus', (tester) async {
      final u = await _buka(tester);
      await sentuh(tester, find.widgetWithText(TextButton, 'Hapus').first);
      await sentuh(tester, find.widgetWithText(TextButton, 'Batal'));
      await tunggu(tester);
      expect(u.penyimpan.log.where((l) => l.startsWith('hapus')), isEmpty);
      expect(find.text('Tautan saya'), findsOneWidget);
    });

    testWidgets('berkas belum bisa dihapus: materinya tetap ada supaya bisa dihapus lagi (r8-31)', (tester) async {
      final u = await _buka(tester, atur: (p) => p.galatHapusBerkas = FirebaseException(plugin: 'firebase_storage', code: 'retry-limit-exceeded'));
      Future<void> hapus() async {
        await sentuh(tester, find.widgetWithText(TextButton, 'Hapus').last);
        await sentuh(tester, find.widgetWithText(FilledButton, 'Hapus'));
        await tunggu(tester, 4);
      }

      await hapus();
      expect(find.text('Penghapusan berkas belum selesai. Periksa koneksi, lalu tekan Hapus lagi.'), findsOneWidget);
      expect(find.text('Berkas saya'), findsOneWidget);
      expect(u.penyimpan.dokumen.keys, contains('$_pid/A_pk_1_2'));
      u.penyimpan.galatHapusBerkas = null;
      await hapus();
      expect(find.text('Berkas saya'), findsNothing);
      expect(find.text('Materi dihapus.'), findsOneWidget);
    });

    testWidgets('selama berkasnya dihapus yang bertulisan Menghapus tombol Hapus, bukan Unduh (A10-u01)', (tester) async {
      final tahan = Completer<void>();
      await _buka(tester, atur: (p) => p.tahanHapusBerkas = tahan);
      await sentuh(tester, find.widgetWithText(TextButton, 'Hapus').last);
      await sentuh(tester, find.widgetWithText(FilledButton, 'Hapus'));
      await tunggu(tester, 4);
      expect(find.text('Menyiapkan...'), findsNothing);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Unduh')).onPressed, isNull);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Menghapus...')).onPressed, isNull);
      tahan.complete();
      await tunggu(tester, 4);
      expect(find.text('Materi dihapus.'), findsOneWidget);
      expect(find.text('Menghapus...'), findsNothing);
    });

    testWidgets('galat hapus dokumen: pesan galat dan materi tetap ada', (tester) async {
      await _buka(tester, atur: (p) => p.galatHapusDokumen = FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await sentuh(tester, find.widgetWithText(TextButton, 'Hapus').first);
      await sentuh(tester, find.widgetWithText(FilledButton, 'Hapus'));
      await tunggu(tester, 4);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Tautan saya'), findsOneWidget);
    });

    testWidgets('materi tentor lain tidak punya tombol ubah dan hapus', (tester) async {
      await _buka(tester, awal: [materiUji(n: 1, judul: 'Milik lain', penulis: 'uid-tentor-lain')]);
      expect(find.widgetWithText(TextButton, 'Ubah'), findsNothing);
      expect(find.widgetWithText(TextButton, 'Hapus'), findsNothing);
      expect(find.text('Buatanmu'), findsNothing);
    });
  });

  group('program selesai', () {
    testWidgets('baca saja: tanpa tambah, ubah, dan hapus; buka dan unduh tetap ada', (tester) async {
      await _buka(tester, program: programSelesaiUji());
      expect(find.textContaining('hanya bisa dilihat'), findsOneWidget);
      expect(find.text('Tambah tautan'), findsNothing);
      expect(find.widgetWithText(TextButton, 'Ubah'), findsNothing);
      expect(find.widgetWithText(TextButton, 'Hapus'), findsNothing);
      expect(find.text('Buka tautan'), findsOneWidget);
      expect(find.text('Unduh'), findsOneWidget);
    });
  });

  // Halaman ini punya alamat sendiri, jadi bisa dibuka siapa pun yang mengetik atau menerima alamatnya.
  group('alamatnya dibuka langsung', () {
    Future<_Uji> langsung(
      WidgetTester tester, {
      Keanggotaan? anggota,
      bool admin = false,
      ProgramBimbel? program,
      List<Slot>? slot,
      String pertemuanId = 'A_pk_1',
      List<Materi>? materi,
    }) async {
      final repo = FakeRepoBimbel();
      isiDasbor(repo, program: program, slot: slot);
      isiMateriKosong(repo);
      final uid = admin ? 'uid-admin' : (anggota?.uid ?? uidTentorContoh);
      if (admin || anggota != null) repo.isiKeanggotaan(uid, anggota);
      repo.isiBankSoalSaya(uidTentorContoh, const []);
      final penyimpan = PenyimpanPalsu(repo: repo);
      isiMateriAwal(penyimpan, materi ?? _awal());
      final router = await pasangBeranda(tester, repo: repo, konteks: konteksUji(program: program), penyimpan: penyimpan, uid: uid, admin: admin);
      router.go(Rute.kelolaMateri(_pid, pertemuanId));
      await tunggu(tester, 8);
      return _Uji(repo, penyimpan, PembukaPalsu());
    }

    void ditolak() {
      expect(find.text('Hanya tentor kelas ini'), findsOneWidget);
      expect(find.text('Tambah catatan'), findsNothing);
      expect(find.text('Tautan saya'), findsNothing);
    }

    testWidgets('tentor slotnya mengelola materi, lengkap dengan judul kelas dan nama penulis', (tester) async {
      await langsung(tester);
      expect(find.text('Kelas A · Pengetahuan Kuantitatif · Fase 1'), findsOneWidget);
      expect(find.text('oleh Budi Contoh'), findsNWidgets(2));
      expect(find.widgetWithText(FilledButton, 'Tambah catatan'), findsOneWidget);
    });

    testWidgets('tentor yang tidak tercatat di slot itu: penjelasan dan jalan ke halaman pertemuan', (tester) async {
      await langsung(tester, slot: [slotUji(tentor: const [Orang(uid: 'uid-tentor-lain', nama: 'Tentor Lain')])]);
      ditolak();
      await sentuh(tester, find.widgetWithText(FilledButton, 'Buka pertemuan'));
      await tunggu(tester, 6);
      expect(find.text('Halaman pertemuan'), findsOneWidget);
    });

    testWidgets('peserta tidak bisa mengelola materi', (tester) async {
      await langsung(tester, anggota: keanggotaanPesertaContoh());
      ditolak();
    });

    testWidgets('admin mengelola materi tanpa terdaftar di program', (tester) async {
      await langsung(tester, admin: true);
      expect(find.widgetWithText(FilledButton, 'Tambah catatan'), findsOneWidget);
      expect(find.text('Tautan saya'), findsOneWidget);
    });

    testWidgets('materi yang ditambahkan admin sendiri tidak disebut buatan tentor lain', (tester) async {
      await langsung(tester, admin: true, materi: [materiUji(n: 1, judul: 'Tautan saya', penulis: 'uid-admin')]);
      expect(find.text('Buatanmu'), findsOneWidget);
      expect(find.text('oleh kamu'), findsOneWidget);
    });

    testWidgets('admin mengubah dan menghapus materi buatan tentor (r3-22)', (tester) async {
      final u = await langsung(tester, admin: true);
      expect(find.textContaining('Sebagai admin, kamu bisa mengubah dan menghapus semua materi.'), findsOneWidget);
      expect(find.textContaining('hubungi panitia'), findsNothing);
      expect(find.text('Buatanmu'), findsNothing);
      expect(find.widgetWithText(TextButton, 'Ubah'), findsNWidgets(3));
      expect(find.widgetWithText(TextButton, 'Hapus'), findsNWidgets(3));
      await sentuh(tester, find.widgetWithText(TextButton, 'Ubah').first);
      await tunggu(tester, 4);
      await _isi(tester, 'Judul materi', 'Judul dari admin');
      await sentuh(tester, find.widgetWithText(FilledButton, 'Simpan perubahan'));
      await tunggu(tester, 4);
      expect(u.penyimpan.dokumen['$_pid/A_pk_1_1']!['judul'], 'Judul dari admin');
      expect(u.penyimpan.dokumen['$_pid/A_pk_1_1']!['penulisUid'], uidTentorContoh, reason: 'penulisnya tetap');
      await tutupPesan(tester);
      await sentuh(tester, find.widgetWithText(TextButton, 'Hapus').last);
      await sentuh(tester, find.widgetWithText(FilledButton, 'Hapus'));
      await tunggu(tester, 4);
      expect(u.penyimpan.dokumen.keys, isNot(contains('$_pid/A_pk_1_3')));
    });

    testWidgets('admin masih bisa mengubah dan menghapus sesudah program selesai (r3-22)', (tester) async {
      await langsung(tester, admin: true, program: programSelesaiUji());
      expect(find.textContaining('hanya bisa dilihat'), findsNothing);
      expect(find.widgetWithText(TextButton, 'Hapus'), findsNWidgets(3));
    });

    testWidgets('program yang sudah selesai: baca saja', (tester) async {
      await langsung(tester, program: programSelesaiUji());
      expect(find.textContaining('hanya bisa dilihat'), findsOneWidget);
      expect(find.text('Tambah catatan'), findsNothing);
    });

    testWidgets('pertemuan yang tidak ada', (tester) async {
      await langsung(tester, pertemuanId: 'Z_pk_1');
      expect(find.text('Pertemuan tidak ditemukan'), findsOneWidget);
      expect(find.text('Tambah catatan'), findsNothing);
    });

    testWidgets('baru dicatat sebagai tentor slotnya: halaman terbuka sendiri', (tester) async {
      final u = await langsung(tester, slot: const []);
      ditolak();
      u.repo.isiSlot(_pid, [slotUji()]);
      await tunggu(tester, 4);
      expect(find.text('Hanya tentor kelas ini'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Tambah catatan'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('daftar dan dialog tanpa overflow ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await _buka(tester, lebar: lebar, tinggi: tinggi, skala: skala, pemilih: _pemilih('modul-dengan-nama-yang-sangat-panjang-sekali-untuk-menguji-tata-letak.pdf'));
          // Telusuri daftar materi bertahap: materi pertama sampai terakhir.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            '3 dari 20 materi',
            'Tambah tautan',
            'Tambah catatan',
            'Unggah berkas',
            'Tautan saya',
            'Buatanmu',
            'Buka tautan',
            'Berkas saya',
            'modul.pdf (2,0 MB)',
            'Unduh',
            'Catatan tentor lain',
            'Lihat catatan',
          ]));
          await gulirKeAwal(tester);
          await _bukaForm(tester, 'Tambah tautan');
          await _isi(tester, 'Judul materi', 'Judul yang cukup panjang untuk menguji pembungkusan baris pada layar kecil');
          await _isi(tester, 'Tautan (https://...)', 'https://sub.domain-yang-panjang.contoh.id/jalur/panjang/sekali');
          expect(tester.takeException(), isNull);
          await _batalBuang(tester);
          await _bukaForm(tester, 'Tambah catatan');
          await _isi(tester, 'Catatan', 'Gabung https://meet.google.com/abc-defg-hij');
          expect(tester.takeException(), isNull);
          await _batalBuang(tester);
          await _bukaForm(tester, 'Unggah berkas');
          await tester.tap(find.text('Pilih berkas'));
          await tunggu(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  test('formatUkuranBerkas', () {
    expect(formatUkuranBerkas(500), '500 B');
    expect(formatUkuranBerkas(2048), '2 KB');
    expect(formatUkuranBerkas(5 * 1024 * 1024), '5,0 MB');
  });
}
