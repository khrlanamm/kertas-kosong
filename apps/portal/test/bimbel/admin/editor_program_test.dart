import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_kelas.dart' show Pertemuan;
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/admin/langkah_jadwal.dart';
import 'package:portal/halaman/bimbel/admin/langkah_pemantauan.dart';
import 'package:portal/halaman/bimbel/admin/langkah_pendaftar.dart';
import 'package:portal/halaman/bimbel/admin/langkah_penempatan.dart';
import 'package:portal/halaman/bimbel/admin/langkah_hadiah.dart';
import 'package:portal/halaman/bimbel/admin/langkah_kabar.dart';
import 'package:portal/halaman/bimbel/admin/langkah_peringkat.dart';
import 'package:portal/halaman/bimbel/admin/langkah_struktur.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/baris_pendaftar.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/jadwal_grid.dart' show idPertemuan;
import 'package:portal/widget/bilah_aksi.dart';
import 'package:portal/widget/tab_bagian.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

import 'bantu_langkah.dart';
import 'pendaftar/bantu_penempatan.dart' show semuaSlot;
import 'pendaftar/bantu_seleksi.dart' show buatPeserta;
import '../bantu/bantu_telusur.dart';

const _bimbel = ['info', 'struktur', 'pendaftaran', 'pendaftar', 'penempatan', 'jadwal', 'poin', 'pemantauan', 'peringkat', 'hadiah', 'kabar', 'sertifikat', 'lanjutan'];
const _seminar = ['info', 'pendaftaran', 'pendaftar', 'absen', 'kabar', 'sertifikat', 'lanjutan'];

Finder _langkah(String id) => find.byKey(ValueKey('langkah-$id'));

Finder _kolom(String label) => find.widgetWithText(TextField, label);
Finder get _simpan => find.widgetWithText(FilledButton, 'Simpan');

/// Repo palsu dengan semua sumber yang dibaca langkah editor: program, pertemuan, slot, pendaftar, dan tautan Meet. Langkah
/// Pendaftar, Penempatan, Pemantauan, dan Peringkat memuat datanya sendiri; sumber yang belum diisi membuat spinner abadi.
FakeRepoBimbel _repo(ProgramBimbel p) => FakeRepoBimbel()
  ..isiProgram(p.id, p)
  ..isiProgramAdmin([p])
  ..isiPertemuan(p.id, [])
  ..isiSlot(p.id, [])
  ..isiPendaftarProgram(p.id, [])
  ..isiMeet(p.id, [])
  ..isiKampanye(p.id, [])
  ..isiKabarProgramAdmin(p.id, []);

Future<GoRouterHasil> _buka(
  WidgetTester tester,
  ProgramBimbel p, {
  String? tab,
  FakeFungsiBimbel? fungsi,
  FakeRepoBimbel? repo,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1,
}) async {
  final r = repo ?? _repo(p);
  final f = fungsiEditor(fungsi);
  final router = await pasangAdmin(tester, repo: r, fungsi: f, lokasi: '/admin/program/${p.id}${tab == null ? '' : '?tab=$tab'}', lebar: lebar, tinggi: tinggi, skala: skala);
  return (router: router, repo: r, fungsi: f);
}

/// Dokumen program versi baru sampai lewat pemantaunya. Tanpa `pumpAndSettle`: simpanan yang masih dikirim menampilkan putaran.
Future<void> _terbitkan(WidgetTester tester, FakeRepoBimbel repo, ProgramBimbel p) async {
  repo.isiProgram(p.id, p);
  await tester.pump();
  await tester.pump();
}

typedef GoRouterHasil = ({dynamic router, FakeRepoBimbel repo, FakeFungsiBimbel fungsi});

void main() {
  setUpAll(siapkanLokal);

  testWidgets('memuat: pesan memuat tampil selama program belum datang', (tester) async {
    final repo = FakeRepoBimbel();
    await pasangAdmin(tester, repo: repo, lokasi: '/admin/program/$idProgramContoh', tunggu: false);
    expect(find.text('Memuat program'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('galat: pesan Indonesia dan tombol Coba lagi', (tester) async {
    final repo = FakeRepoBimbel()..gagal(KunciRepo.program(idProgramContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
    await pasangAdmin(tester, repo: repo, lokasi: '/admin/program/$idProgramContoh');
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  testWidgets('program tidak ada: sebabnya dan tombol ke daftar program', (tester) async {
    final repo = FakeRepoBimbel()
      ..isiProgram(idProgramContoh, null)
      ..isiProgramAdmin([]);
    final router = await pasangAdmin(tester, repo: repo, lokasi: '/admin/program/$idProgramContoh');
    expect(find.text('Program tidak ditemukan'), findsOneWidget);
    expect(find.text('Program ini sudah dihapus, atau tautannya salah.'), findsOneWidget);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Ke daftar program'));
    expect(router.state.uri.path, '/admin/program');
  });

  testWidgets('program dihapus admin lain saat ada isian yang belum disimpan: keluar tanpa ditanya soal perubahannya (A-211)', (tester) async {
    final program = programUbah();
    final h = await _buka(tester, program, tab: 'poin');
    await isi(tester, _kolom('Poin hadir'), '30');
    h.repo
      ..isiProgram(program.id, null)
      ..isiProgramAdmin([]);
    await tester.pumpAndSettle();
    expect(find.text('Program ini sudah dihapus, atau tautannya salah.'), findsOneWidget);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Ke daftar program'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(h.router.state.uri.path, '/admin/program');
  });

  testWidgets('kerangka: judul, status, jenis, penanda uji, dan semua langkah bimbel', (tester) async {
    await _buka(tester, programUbah());
    expect(find.text('Bimbel UTBK Angkatan Contoh'), findsWidgets);
    expect(find.text('Terbit'), findsOneWidget);
    expect(find.text('Bimbel'), findsOneWidget);
    expect(find.text('Uji'), findsOneWidget);
    for (final id in _bimbel) {
      expect(_langkah(id), findsOneWidget, reason: id);
    }
    expect(find.text('Judul'), findsOneWidget);
  });

  testWidgets('seminar: tujuh langkah, Absen di antara Pendaftar dan Lanjutan, Kabar dan Sertifikat sebelum Lanjutan', (tester) async {
    // Layar lebar: daftar langkah tegak, jadi urutannya terbaca dari posisi vertikal.
    await _buka(tester, programSeminar(), lebar: 1280, tinggi: 800);
    for (final id in {..._bimbel, ..._seminar}) {
      expect(_langkah(id), _seminar.contains(id) ? findsOneWidget : findsNothing, reason: id);
    }
    expect(tester.getTopLeft(_langkah('absen')).dy, greaterThan(tester.getTopLeft(_langkah('pendaftar')).dy));
    expect(tester.getTopLeft(_langkah('absen')).dy, lessThan(tester.getTopLeft(_langkah('lanjutan')).dy));
    expect(tester.getTopLeft(_langkah('kabar')).dy, greaterThan(tester.getTopLeft(_langkah('absen')).dy));
    expect(tester.getTopLeft(_langkah('kabar')).dy, lessThan(tester.getTopLeft(_langkah('lanjutan')).dy));
  });

  testWidgets('bimbel tidak punya langkah Absen', (tester) async {
    await _buka(tester, programUbah());
    expect(_langkah('absen'), findsNothing);
  });

  testWidgets('navigasi langkah lewat chip memperbarui alamat; query tab dihormati; tab asing menjadi Info', (tester) async {
    final h = await _buka(tester, programUbah());
    await ketuk(tester, _langkah('poin'));
    expect(_kolom('Poin hadir'), findsOneWidget);
    expect(h.router.state.uri.queryParameters['tab'], 'poin');
    await ketuk(tester, _langkah('struktur'));
    expect(find.text('Kelas'), findsWidgets);
    expect(find.byType(LangkahJadwal), findsNothing);
    await ketuk(tester, _langkah('jadwal'));
    expect(find.byType(LangkahJadwal), findsOneWidget);
    // Empat langkah lainnya tersambung ke halaman aslinya masing-masing, dan alamat mengikuti langkah yang dibuka.
    final langkah = {'pendaftar': find.byType(LangkahPendaftar), 'penempatan': find.byType(LangkahPenempatan), 'pemantauan': find.byType(LangkahPemantauan), 'peringkat': find.byType(LangkahPeringkat), 'hadiah': find.byType(LangkahHadiah), 'kabar': find.byType(LangkahKabar)};
    for (final e in langkah.entries) {
      await ketuk(tester, _langkah(e.key));
      expect(e.value, findsOneWidget, reason: e.key);
      for (final lain in langkah.entries.where((x) => x.key != e.key)) {
        expect(lain.value, findsNothing, reason: '${e.key} tidak boleh menampilkan ${lain.key}');
      }
      expect(h.router.state.uri.queryParameters['tab'], e.key);
    }

    await _buka(tester, programUbah(), tab: 'poin');
    expect(_kolom('Poin hadir'), findsOneWidget);
    await _buka(tester, programUbah(), tab: 'tidakada');
    expect(find.text('Deskripsi dan syarat'), findsOneWidget);
    expect(_kolom('Poin hadir'), findsNothing);
    await _buka(tester, programSeminar(), tab: 'struktur');
    expect(_kolom('Judul'), findsOneWidget);
  });

  testWidgets('layar lebar memakai rail vertikal untuk berpindah langkah', (tester) async {
    await _buka(tester, programUbah(), lebar: 1280, tinggi: 800);
    expect(find.descendant(of: _langkah('poin'), matching: find.byType(Icon)), findsOneWidget);
    expect(tester.widget(_langkah('poin')), isA<ListTile>());
    await ketuk(tester, _langkah('poin'));
    expect(_kolom('Poin hadir'), findsOneWidget);
  });

  group('daftar langkah di layar lebar (A-211)', () {
    final batang = find.ancestor(of: _langkah('info'), matching: find.byType(Scrollbar));

    /// Butir [id] terlihat utuh di dalam daftarnya.
    void terlihat(WidgetTester tester, String id) {
      final butir = tester.getRect(_langkah(id));
      final daftar = tester.getRect(find.ancestor(of: _langkah(id), matching: find.byType(Scrollable)).first);
      expect(butir.top, greaterThanOrEqualTo(daftar.top), reason: id);
      expect(butir.bottom, lessThanOrEqualTo(daftar.bottom), reason: id);
    }

    for (final tab in ['sertifikat', 'lanjutan']) {
      testWidgets('1366 x 650: langkah $tab yang dibuka dari alamat terlihat dan tersorot, dengan batang gulir', (tester) async {
        await _buka(tester, programUbah(), tab: tab, lebar: 1366, tinggi: 650);
        terlihat(tester, tab);
        expect(tester.widget<ListTile>(_langkah(tab)).selected, isTrue);
        expect(batang, findsWidgets);
        expect(tester.widgetList<Scrollbar>(batang).any((b) => b.thumbVisibility ?? false), isTrue, reason: 'tanda masih ada langkah lain di luar layar');
        for (final id in _bimbel) {
          expect(tester.getSize(_langkah(id)).height, greaterThanOrEqualTo(48), reason: id);
        }
        await ketuk(tester, _langkah('info'));
        terlihat(tester, 'info');
      });
    }

    testWidgets('1440 x 900: ketiga belas langkah terlihat tanpa menggulir', (tester) async {
      await _buka(tester, programUbah(), lebar: 1440, tinggi: 900);
      expect(Scrollable.of(tester.element(_langkah('info'))).position.maxScrollExtent, 0);
      for (final id in _bimbel) {
        terlihat(tester, id);
      }
    });

    testWidgets('jendela yang dilebarkan dari 800 ke 1200 px, lalu dipendekkan: langkah yang dibuka tetap terlihat', (tester) async {
      await _buka(tester, programUbah(), tab: 'lanjutan', lebar: 800, tinggi: 900);
      for (final ukuran in const [Size(1200, 900), Size(1200, 500), Size(800, 500)]) {
        tester.view.physicalSize = ukuran;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$ukuran');
        expect(_langkah('lanjutan').hitTestable(), findsOneWidget, reason: '$ukuran');
      }
    });
  });

  group('tepi kiri dan tombol semua langkah sejajar (A-211)', () {
    final judul = find.byType(KepalaLangkah);
    final simpan = find.byKey(const Key('simpan-langkah'));

    double kiri(WidgetTester tester, Finder f) => tester.getTopLeft(f).dx;
    double kanan(WidgetTester tester, Finder f) => tester.getTopRight(f).dx;

    /// Pertemuan, slot, dan pendaftar secukupnya supaya Penempatan dan Jadwal menampilkan tabelnya.
    FakeRepoBimbel penuh(ProgramBimbel p) => _repo(p)
      ..isiSlot(p.id, semuaSlot())
      ..isiPendaftarProgram(p.id, [buatPeserta('p1', programId: p.id, jenis: p.bimbel ? 'bimbel' : 'seminar')])
      ..isiPertemuan(p.id, [
        for (final k in p.kelas)
          for (final m in p.mapel)
            for (final f in p.fase) Pertemuan(id: idPertemuan(k, m.id, f.no), kelas: k, mapel: m.id, fase: f.no),
      ]);

    for (final (lebar, tinggi) in const [(1920.0, 1080.0), (1366.0, 768.0), (800.0, 1100.0), (390.0, 844.0)]) {
      for (final bimbel in [true, false]) {
        testWidgets('${bimbel ? 'bimbel' : 'seminar'}, $lebar x $tinggi', (tester) async {
          final p = bimbel ? programUbah() : programSeminar();
          await _buka(tester, p, repo: penuh(p), lebar: lebar, tinggi: tinggi);
          for (final id in bimbel ? _bimbel : _seminar) {
            await ketuk(tester, _langkah(id));
            expect(kiri(tester, judul), kiri(tester, find.byType(LabelStatusProgram).first), reason: '$id: judul langkah');
            if (bimbel) expect(kiri(tester, judul), kiri(tester, find.byKey(const Key('panel-kesiapan'))), reason: '$id: kartu Kesiapan program');
            if (simpan.evaluate().isNotEmpty) expect(kanan(tester, simpan), kanan(tester, judul), reason: '$id: tombol Simpan di ujung kanan formulirnya');
          }
        });
      }
    }

    testWidgets('ponsel: jarak tepinya tetap 16', (tester) async {
      await _buka(tester, programUbah());
      expect(kiri(tester, judul), 16);
      expect(kanan(tester, simpan), 390 - 16);
    });

    testWidgets('bilah editor kabar, editor kampanye, dan pilihan pendaftar sejajar dengan isinya', (tester) async {
      final p = programUbah();
      final survei = Kabar(
        id: 'survei',
        programId: p.id,
        judul: 'Survei kepuasan',
        jenis: JenisKabar.formulir,
        mulai: DateTime.utc(2027, 3, 25),
        formulir: const FormulirKabar(pertanyaan: [PertanyaanKabar(id: 'saran', label: 'Saran', maks: 300)]),
      );
      await _buka(tester, p, repo: penuh(p)..isiKabarProgramAdmin(p.id, [survei]), tab: 'kabar', lebar: 1920, tinggi: 1080);
      final awal = kiri(tester, judul);
      await ketuk(tester, find.text('Buat kabar'));
      expect(kiri(tester, _kolom('Judul')), awal);
      expect(kiri(tester, find.widgetWithText(TextButton, 'Daftar kabar')), awal);
      expect(kanan(tester, find.widgetWithText(OutlinedButton, 'Terbitkan')), kanan(tester, _kolom('Judul')));
      await ketuk(tester, find.widgetWithText(TextButton, 'Daftar kabar'));
      await ketuk(tester, find.text('Survei kepuasan'));
      expect(kiri(tester, find.byType(TabBagian)), awal, reason: 'tab Isian dan Hasil');
      await ketuk(tester, find.widgetWithText(TextButton, 'Daftar kabar'));

      await ketuk(tester, _langkah('pendaftar'));
      await ketuk(tester, find.byKey(const ValueKey('pilih-p1')));
      expect(kiri(tester, find.byType(BarisPendaftar)), awal);
      expect(kiri(tester, find.byIcon(Icons.checklist)), awal);
      // Font tes yang lebar membuat tombolnya turun ke baris kedua, jadi yang diperiksa hanya batasnya.
      expect(kanan(tester, find.widgetWithText(FilledButton, 'Terima')), lessThanOrEqualTo(kanan(tester, find.byType(BarisPendaftar))));

      await ketuk(tester, _langkah('hadiah'));
      await ketuk(tester, find.text('Buat kampanye'));
      expect(kiri(tester, _kolom('Judul kampanye')), awal);
      expect(kiri(tester, find.widgetWithText(TextButton, 'Semua kampanye')), awal);
      expect(kanan(tester, find.widgetWithText(FilledButton, 'Simpan kampanye')), kanan(tester, _kolom('Judul kampanye')));
    });
  });

  testWidgets('tombol Simpan mengirim hanya kunci langkahnya dengan token diperbaruiMs', (tester) async {
    final program = programUbah();
    final h = await _buka(tester, program, tab: 'poin', fungsi: fungsiEditorSimpan(program.id));
    await isi(tester, _kolom('Poin hadir'), '30');
    await ketuk(tester, _simpan);
    final panggilan = h.fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan);
    expect(panggilan, hasLength(1));
    expect(panggilan.single.data['programId'], program.id);
    expect((panggilan.single.data['perubahan'] as Map).keys, ['poin']);
    expect(panggilan.single.data['diperbaruiMs'], program.tokenKonkurensi);
    expect(find.text('Perubahan disimpan.'), findsOneWidget);
    expect(find.text('Tersimpan'), findsOneWidget);
    // Daftar lengkap: selain membaca kesiapan (saat dibuka dan sesudah simpan), hanya satu simpan yang terkirim.
    expect([for (final k in h.fungsi.kunciPanggilan) if (k != '${Kontrak.callableKelolaProgram}.${Kontrak.aksiKelolaProgramKesiapan}') k], ['${Kontrak.callableKelolaProgram}.${Kontrak.aksiKelolaProgramSimpan}']);
  });

  group('bilah Simpan menempel di bawah', () {
    final tombol = find.byKey(const Key('simpan-langkah'));

    testWidgets('Struktur yang digulir 2000 px: tombol Simpan tetap di layar dan menyimpan', (tester) async {
      final program = programUbah();
      final h = await _buka(tester, program, tab: 'struktur', fungsi: fungsiEditorSimpan(program.id), lebar: 1280, tinggi: 800);
      expect(tombol, findsOneWidget);
      expect(find.text('Tersimpan'), findsOneWidget);
      await isi(tester, _kolom('Nama mapel 1'), 'Penalaran Umum Baru');
      await tester.drag(find.byType(LangkahStruktur), const Offset(0, -2000));
      await tester.pumpAndSettle();
      final kotak = tester.getRect(tombol);
      expect(kotak.bottom, lessThanOrEqualTo(800));
      expect(kotak.top, greaterThan(400), reason: 'bilah di tepi bawah editor');
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      final p = h.fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan).single;
      expect((p.data['perubahan'] as Map).keys, ['kelas', 'mapel', 'fase']);
      expect(find.text('Tersimpan'), findsOneWidget);
    });

    for (final (lebar, tinggi) in const [(390.0, 844.0), (1280.0, 800.0)]) {
      testWidgets('pesan tampil di atas bilah Simpan, bukan menutupinya ($lebar x $tinggi)', (tester) async {
        final program = programUbah();
        final fungsi = fungsiEditorSimpan(program.id);
        await pasangAdmin(tester, repo: _repo(program), fungsi: fungsi, lokasi: '/admin/program/${program.id}?tab=poin', lebar: lebar, tinggi: tinggi, shell: true);
        double bilah() => tester.getTopLeft(find.byType(BilahAksi)).dy;

        await isi(tester, _kolom('Poin hadir'), '30');
        await ketuk(tester, _simpan);
        expect(find.text('Perubahan disimpan.'), findsOneWidget);
        expect(kotakPesan(tester).bottom, lessThanOrEqualTo(bilah()), reason: 'pesan dari editor');

        // Pesan dari langkahnya sendiri.
        await isi(tester, _kolom('Poin hadir'), '');
        await ketuk(tester, _simpan);
        expect(find.textContaining('Periksa isian: '), findsOneWidget);
        expect(kotakPesan(tester).bottom, lessThanOrEqualTo(bilah()), reason: 'pesan dari langkah');
        expect(kotakPesan(tester).bottom, greaterThan(bilah() - 40), reason: 'tepat di atas bilah, bukan di tengah layar');
      });
    }

    testWidgets('tombol nonaktif tanpa perubahan; hanya ada satu tombol Simpan', (tester) async {
      await _buka(tester, programUbah(), tab: 'poin', lebar: 1280, tinggi: 800);
      expect(tester.widget<FilledButton>(tombol).onPressed, isNull);
      await isi(tester, _kolom('Poin hadir'), '30');
      expect(tester.widget<FilledButton>(tombol).onPressed, isNotNull);
      expect(_simpan, findsOneWidget);
    });

    testWidgets('tanpa bilah di langkah yang menyimpan sendiri dan di program selesai', (tester) async {
      await _buka(tester, programUbah(), tab: 'penempatan');
      expect(find.byType(LangkahPenempatan), findsOneWidget);
      expect(tombol, findsNothing);
      await ketuk(tester, _langkah('poin'));
      expect(tombol, findsOneWidget);
      await ketuk(tester, _langkah('penempatan'));
      expect(tombol, findsNothing, reason: 'bilah dilepas saat langkahnya ditutup');

      for (final tab in ['poin', 'jadwal']) {
        await _buka(tester, programUbah(nama: 'tampilNama lengkap dan rekaman diturunkan'), tab: tab);
        expect(tombol, findsNothing, reason: tab);
        expect(find.text('Tersimpan'), findsNothing, reason: tab);
      }
    });

    for (final (lebar, tinggi) in const [(390.0, 844.0), (1440.0, 900.0)]) {
      testWidgets('Jadwal: sesudah baris terakhir diubah, Simpan terlihat dan aktif tanpa menggulir ($lebar x $tinggi) (A-207)', (tester) async {
        final program = programUbah();
        final id = idPertemuan(program.kelas.last, program.mapel.last.id, 1);
        final repo = _repo(program)
          ..isiPertemuan(program.id, [
            for (final k in program.kelas)
              for (final m in program.mapel)
                for (final f in program.fase) Pertemuan(id: idPertemuan(k, m.id, f.no), kelas: k, mapel: m.id, fase: f.no),
          ]);
        final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'diterapkan': 1, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaProgramAturJadwal);
        await _buka(tester, program, tab: 'jadwal', repo: repo, fungsi: fungsi, lebar: lebar, tinggi: tinggi);
        expect(tester.widget<FilledButton>(tombol).onPressed, isNull);
        expect(find.byKey(const Key('simpan-jadwal')), findsNothing, reason: 'satu tombol Simpan saja');

        await ketuk(tester, find.byKey(Key('sel-$id')));
        await isi(tester, _kolom('Judul pertemuan (opsional)'), 'Latihan akhir fase');
        await ketuk(tester, find.widgetWithText(FilledButton, 'Terapkan'));
        expect(tombol.hitTestable(), findsOneWidget);
        expect(tester.getRect(tombol).bottom, lessThanOrEqualTo(tinggi));
        expect(find.text('1 perubahan belum disimpan'), findsOneWidget);
        await tester.tap(tombol);
        await tester.pumpAndSettle();
        expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramAturJadwal).single.data['pertemuan'], [
          {
            'id': id,
            'judul': 'Latihan akhir fase',
            'dasar': {'judul': ''},
          },
        ]);
        expect(find.text('Tersimpan'), findsOneWidget);
        expect(tester.widget<FilledButton>(tombol).onPressed, isNull);

        await ketuk(tester, _langkah('pemantauan'));
        expect(find.byType(LangkahPemantauan), findsOneWidget);
        expect(tombol, findsNothing, reason: 'bilah dilepas saat langkahnya ditutup');
      });
    }
  });

  testWidgets('konflik token: pesan server, tombol Muat ulang, dan konfirmasi sebelum membuang perubahan', (tester) async {
    final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'aborted', pesan: 'Data sudah diubah orang lain. Muat ulang.'), aksi: Kontrak.aksiKelolaProgramSimpan);
    await _buka(tester, programUbah(), tab: 'poin', fungsi: fungsi);
    await isi(tester, _kolom('Poin hadir'), '30');
    await ketuk(tester, _simpan);
    expect(find.text('Data sudah diubah orang lain. Muat ulang.'), findsWidgets);
    expect(find.widgetWithText(OutlinedButton, 'Muat ulang'), findsOneWidget);
    expect(find.text('Belum disimpan'), findsWidgets);

    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Muat ulang'));
    expect(find.text('Muat ulang program?'), findsOneWidget);
    await ketuk(tester, find.text('Batal'));
    expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, '30');
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Muat ulang'));
    await ketuk(tester, find.text('Buang dan muat ulang'));
    expect(find.widgetWithText(OutlinedButton, 'Muat ulang'), findsNothing);
    expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, '10');
    expect(find.text('Belum disimpan'), findsNothing);
  });

  group('Buat pertemuan menandai program', () {
    ProgramBimbel versi(int jam, {bool dibuat = true}) => programDraf(timpa: {'pertemuanDibuat': dibuat, 'diperbarui': ts(DateTime.utc(2027, 1, 2, jam))});
    final spanduk = find.textContaining('baru saja diubah orang lain');

    testWidgets('perubahan dari tanda itu bukan perubahan orang lain, juga bila datang sebelum jawaban server', (tester) async {
      final jawaban = Completer<Map<String, Object?>>();
      final fungsi = FakeFungsiBimbel()..aturDengan(Kontrak.callableKelolaProgram, (_) => jawaban.future, aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
      final h = await _buka(tester, versi(3, dibuat: false), tab: 'struktur', fungsi: fungsi);
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Buat pertemuan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Buat pertemuan'));
      await tester.pump();
      await _terbitkan(tester, h.repo, versi(4));
      expect(spanduk, findsNothing);
      jawaban.complete({'dibuat': 4, 'ada': 0, 'peringatan': <Object?>[]});
      await tester.pumpAndSettle();
      expect(spanduk, findsNothing);
      // Perubahan sesudahnya tetap dikenali sebagai milik orang lain.
      await _terbitkan(tester, h.repo, versi(5));
      expect(spanduk, findsOneWidget);
    });

    testWidgets('ditolak server: perubahan berikutnya tetap dianggap milik orang lain', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'failed-precondition', pesan: 'Struktur program belum lengkap.'), aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
      final h = await _buka(tester, versi(3, dibuat: false), tab: 'struktur', fungsi: fungsi);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Buat pertemuan'));
      expect(find.text('Struktur program belum lengkap.'), findsOneWidget);
      await _terbitkan(tester, h.repo, versi(4, dibuat: false));
      expect(spanduk, findsOneWidget);
    });

    for (final kode in ['unavailable', 'deadline-exceeded']) {
      /// Buat pertemuan yang jawabannya hilang; simpan sesudahnya berhasil.
      Future<GoRouterHasil> putus(WidgetTester tester) async {
        final fungsi = FakeFungsiBimbel()
          ..aturGalat(Kontrak.callableKelolaProgram, GalatBimbel(kode: kode, pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaProgramBuatPertemuan)
          ..atur(Kontrak.callableKelolaProgram, {'programId': idProgramContoh}, aksi: Kontrak.aksiKelolaProgramSimpan);
        final h = await _buka(tester, versi(3, dibuat: false), tab: 'struktur', fungsi: fungsi);
        await ketuk(tester, find.widgetWithText(FilledButton, 'Buat pertemuan'));
        expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Buat pertemuan')).onPressed, isNotNull, reason: 'bisa ditekan lagi');
        return h;
      }

      testWidgets('jawabannya hilang ($kode): tanda dari admin ini bukan perubahan orang lain, dan Simpan sesudahnya memakai versi baru (A-211)', (tester) async {
        final h = await putus(tester);
        await _terbitkan(tester, h.repo, versi(4));
        await tester.pumpAndSettle();
        expect(spanduk, findsNothing);
        await isi(tester, _kolom('Nama mapel 1'), 'Penalaran');
        await ketuk(tester, _simpan);
        final simpan = h.fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan).single;
        expect(simpan.data['diperbaruiMs'], versi(4).tokenKonkurensi);
        expect(find.text('Perubahan disimpan.'), findsOneWidget);
      });

      testWidgets('jawabannya hilang ($kode) dan yang mengubah programnya orang lain: spanduk tampil (A-211)', (tester) async {
        final h = await putus(tester);
        await _terbitkan(tester, h.repo, programDraf(timpa: {'pertemuanDibuat': false, 'diperbarui': ts(DateTime.utc(2027, 1, 2, 4)), 'diperbaruiOleh': 'uid-admin-lain'}));
        expect(spanduk, findsOneWidget);
      });
    }

    testWidgets('Selaraskan tidak menulis dokumen program, jadi perubahan sesudahnya milik orang lain', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'dibuat': 0, 'ada': 4, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
      final h = await _buka(tester, versi(3), tab: 'struktur', fungsi: fungsi);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Selaraskan pertemuan'));
      await _terbitkan(tester, h.repo, versi(4));
      expect(spanduk, findsOneWidget);
    });
  });

  group('simpanan sendiri bukan perubahan orang lain (A-211)', () {
    const konflik = GalatBimbel(kode: 'failed-precondition', pesan: 'Data sudah diubah orang lain. Muat ulang.');
    const terputus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
    const ternyata = 'Perubahan di langkah Poin ternyata sudah tersimpan.';
    const tunggu = 'Perubahan sebelumnya mungkin sudah tersimpan. Tunggu sebentar, lalu coba lagi.';
    final spanduk = find.widgetWithText(OutlinedButton, 'Muat ulang');

    ProgramBimbel versi(int jam, {String oleh = uidAdminContoh, Map<String, Object?> timpa = const {}}) =>
        programUbah(timpa: {'diperbarui': ts(DateTime.utc(2027, 1, 2, jam)), 'diperbaruiOleh': oleh, ...timpa});
    int token(int jam) => DateTime.utc(2027, 1, 2, jam).millisecondsSinceEpoch;
    int tokenTerkirim(FakeFungsiBimbel f) => f.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan).last.data['diperbaruiMs']! as int;
    void gagalkan(FakeFungsiBimbel f, GalatBimbel g) => f.aturGalat(Kontrak.callableKelolaProgram, g, aksi: Kontrak.aksiKelolaProgramSimpan);
    void berhasilkan(FakeFungsiBimbel f) => f.atur(Kontrak.callableKelolaProgram, {'programId': idProgramContoh}, aksi: Kontrak.aksiKelolaProgramSimpan);

    /// Editor langkah Poin dengan satu simpanan yang jawabannya masih ditunggu.
    Future<(FakeRepoBimbel, FakeFungsiBimbel, Completer<Map<String, Object?>>)> menyimpan(WidgetTester tester) async {
      final fungsi = FakeFungsiBimbel();
      final jawaban = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan);
      final h = await _buka(tester, versi(3), tab: 'poin', fungsi: fungsi);
      await isi(tester, _kolom('Poin hadir'), '30');
      await tester.tap(_simpan);
      await tester.pump();
      return (h.repo, fungsi, jawaban);
    }

    testWidgets('dokumennya datang sebelum jawaban server: spanduk tidak pernah tampil, dan simpan berikutnya memakai versi baru', (tester) async {
      final (repo, fungsi, jawaban) = await menyimpan(tester);
      await _terbitkan(tester, repo, versi(4));
      expect(spanduk, findsNothing);
      jawaban.complete({'programId': idProgramContoh});
      await tester.pump();
      expect(spanduk, findsNothing);
      await tester.pumpAndSettle();
      expect(spanduk, findsNothing);
      expect(find.text('Perubahan disimpan.'), findsOneWidget);

      await isi(tester, _kolom('Poin hadir'), '31');
      await ketuk(tester, _simpan);
      expect(tokenTerkirim(fungsi), token(4));
      await _terbitkan(tester, repo, versi(5));
      expect(spanduk, findsNothing);
      await _terbitkan(tester, repo, versi(6, oleh: 'uid-admin-lain'));
      expect(spanduk, findsOneWidget, reason: 'perubahan orang lain sesudah simpanan sendiri tetap diberitahukan');
    });

    testWidgets('orang lain menyimpan sesudah simpanan sendiri tetapi sebelum jawabannya datang: spanduk tampil', (tester) async {
      final (repo, _, jawaban) = await menyimpan(tester);
      await _terbitkan(tester, repo, versi(5, oleh: 'uid-admin-lain'));
      jawaban.complete({'programId': idProgramContoh});
      await tester.pumpAndSettle();
      expect(spanduk, findsOneWidget);
    });

    for (final (nama, oleh) in const [('orang lain', 'uid-admin-lain'), ('admin yang sama di tab lain', uidAdminContoh)]) {
      testWidgets('simpan ditolak karena $nama sudah mengubah programnya: spanduk tampil', (tester) async {
        final (repo, _, jawaban) = await menyimpan(tester);
        await _terbitkan(tester, repo, versi(4, oleh: oleh));
        jawaban.completeError(konflik);
        await tester.pumpAndSettle();
        expect(spanduk, findsOneWidget);
        expect(find.text(konflik.pesan), findsWidgets);
      });
    }

    testWidgets('simpan ditolak karena isiannya, dan orang lain mengubah programnya sementara itu: spanduk tampil', (tester) async {
      final (repo, _, jawaban) = await menyimpan(tester);
      await _terbitkan(tester, repo, versi(4, oleh: 'uid-admin-lain'));
      jawaban.completeError(const GalatBimbel(kode: 'invalid-argument', pesan: 'Poin hadir terlalu besar.'));
      await tester.pumpAndSettle();
      expect(spanduk, findsOneWidget);
      expect(find.text('Poin hadir terlalu besar.'), findsOneWidget);
    });

    for (final kode in ['unavailable', 'deadline-exceeded']) {
      final putus = GalatBimbel(kode: kode, pesan: GalatBimbel.pesanTakTerjangkau);

      testWidgets('jawabannya hilang ($kode) lalu dokumennya datang: diberi tahu sudah tersimpan, dan simpan lagi berhasil', (tester) async {
        final fungsi = FakeFungsiBimbel();
        gagalkan(fungsi, putus);
        final h = await _buka(tester, versi(3), tab: 'poin', fungsi: fungsi);
        await isi(tester, _kolom('Poin hadir'), '30');
        await ketuk(tester, _simpan);
        expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
        await _terbitkan(tester, h.repo, versi(4));
        expect(spanduk, findsNothing);
        await tester.pumpAndSettle();
        expect(find.text(ternyata), findsOneWidget);
        expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, '30');

        berhasilkan(fungsi);
        await ketuk(tester, _simpan);
        expect(tokenTerkirim(fungsi), token(4));
        expect(find.text('Tersimpan'), findsOneWidget);
      });

      testWidgets('jawabannya hilang ($kode) sesudah dokumennya datang: diberi tahu sudah tersimpan, tanpa spanduk', (tester) async {
        final (repo, _, jawaban) = await menyimpan(tester);
        await _terbitkan(tester, repo, versi(4));
        jawaban.completeError(putus);
        await tester.pumpAndSettle();
        expect(spanduk, findsNothing);
        expect(find.text(ternyata), findsOneWidget);
      });

      testWidgets('jawabannya hilang ($kode) dan yang mengubah programnya orang lain: spanduk tampil', (tester) async {
        final fungsi = FakeFungsiBimbel();
        gagalkan(fungsi, putus);
        final h = await _buka(tester, versi(3), tab: 'poin', fungsi: fungsi);
        await isi(tester, _kolom('Poin hadir'), '30');
        await ketuk(tester, _simpan);
        await _terbitkan(tester, h.repo, versi(4, oleh: 'uid-admin-lain'));
        await tester.pumpAndSettle();
        expect(spanduk, findsOneWidget);
        expect(find.text(ternyata), findsNothing);
      });
    }

    testWidgets('simpan ulang ditolak sebelum dokumennya datang: diminta menunggu, tanpa spanduk Muat ulang', (tester) async {
      final fungsi = FakeFungsiBimbel();
      gagalkan(fungsi, terputus);
      final h = await _buka(tester, versi(3), tab: 'poin', fungsi: fungsi);
      await isi(tester, _kolom('Poin hadir'), '30');
      await ketuk(tester, _simpan);
      gagalkan(fungsi, konflik);
      await ketuk(tester, _simpan);
      expect(spanduk, findsNothing);
      expect(find.text(konflik.pesan), findsNothing);
      expect(find.text(tunggu), findsOneWidget);
      expect(find.text('Belum disimpan'), findsWidgets);

      await _terbitkan(tester, h.repo, versi(4));
      await tester.pumpAndSettle();
      expect(spanduk, findsNothing);
      expect(find.text(ternyata), findsOneWidget);
      berhasilkan(fungsi);
      await ketuk(tester, _simpan);
      expect(tokenTerkirim(fungsi), token(4));
    });

    testWidgets('simpan kedua mendahului dokumen simpanan pertama: diminta menunggu, tanpa spanduk Muat ulang', (tester) async {
      final fungsi = FakeFungsiBimbel();
      berhasilkan(fungsi);
      final h = await _buka(tester, versi(3), tab: 'poin', fungsi: fungsi);
      await isi(tester, _kolom('Poin hadir'), '30');
      await ketuk(tester, _simpan);
      gagalkan(fungsi, konflik);
      await isi(tester, _kolom('Poin hadir'), '31');
      await ketuk(tester, _simpan);
      expect(spanduk, findsNothing);
      expect(find.text(tunggu), findsOneWidget);

      await _terbitkan(tester, h.repo, versi(4));
      expect(spanduk, findsNothing);
      berhasilkan(fungsi);
      await ketuk(tester, _simpan);
      expect(tokenTerkirim(fungsi), token(4));
    });

    testWidgets('dokumen simpanan yang sudah dijawab bukan bukti untuk simpanan berikutnya yang jawabannya hilang', (tester) async {
      final fungsi = FakeFungsiBimbel();
      berhasilkan(fungsi);
      final h = await _buka(tester, versi(3), tab: 'poin', fungsi: fungsi);
      await isi(tester, _kolom('Poin hadir'), '30');
      await ketuk(tester, _simpan);
      gagalkan(fungsi, terputus);
      await isi(tester, _kolom('Poin hadir'), '31');
      await ketuk(tester, _simpan);
      await _terbitkan(tester, h.repo, versi(4));
      await tester.pumpAndSettle();
      expect(spanduk, findsNothing);
      expect(find.text(ternyata), findsNothing);
      expect(find.text('Belum disimpan'), findsWidgets);
    });

    testWidgets('nama tampil yang tersimpan tanpa jawaban tetap dihitung ulang di peringkat', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableHitungUlangSkor, {'diperiksa': 3, 'diperbaiki': 3});
      gagalkan(fungsi, terputus);
      final h = await _buka(tester, versi(3), fungsi: fungsi);
      await ketuk(tester, find.text('Lengkap'));
      await ketuk(tester, _simpan);
      expect(fungsi.panggilanUntuk(Kontrak.callableHitungUlangSkor), isEmpty);
      await _terbitkan(tester, h.repo, versi(4, timpa: {'tampilNama': Kontrak.tampilNamaLengkap}));
      await tester.pumpAndSettle();
      expect(spanduk, findsNothing);
      expect(fungsi.panggilanUntuk(Kontrak.callableHitungUlangSkor), hasLength(1));
      expect(find.text('Perubahan di langkah Info ternyata sudah tersimpan. Menghitung ulang nama di peringkat.'), findsOneWidget);
    });

    testWidgets('pindah langkah sesudah jawabannya hilang: pesannya menyebut langkah asalnya, dan isian langkah yang baru tetap belum disimpan (A-211)', (tester) async {
      final fungsi = FakeFungsiBimbel();
      gagalkan(fungsi, terputus);
      final h = await _buka(tester, versi(3), fungsi: fungsi);
      await isi(tester, _kolom('Judul'), 'Judul baru');
      await ketuk(tester, _simpan);
      await ketuk(tester, _langkah('poin'));
      await ketuk(tester, find.text('Buang dan pindah'));
      await tutupPesan(tester);
      await isi(tester, _kolom('Poin hadir'), '30');

      await _terbitkan(tester, h.repo, versi(4, timpa: {'judul': 'Judul baru'}));
      await tester.pumpAndSettle();
      expect(spanduk, findsNothing);
      expect(find.text('Perubahan di langkah Info ternyata sudah tersimpan.'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsWidgets);
      expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, '30');
      berhasilkan(fungsi);
      await ketuk(tester, _simpan);
      expect(tokenTerkirim(fungsi), token(4));
    });

    group('langkah yang jawabannya hilang dibuka lagi sebelum dokumennya datang (A-203)', () {
      Future<void> pindah(WidgetTester tester, String id) async {
        await ketuk(tester, _langkah(id));
        if (find.text('Buang dan pindah').evaluate().isNotEmpty) await ketuk(tester, find.text('Buang dan pindah'));
      }

      String judul(WidgetTester tester) => tester.widget<TextField>(_kolom('Judul')).controller!.text;
      final judulLama = programUbah().judul;

      testWidgets('isiannya dari program lama: dimuat ulang begitu dokumennya datang, jadi simpan berikutnya tidak mengembalikannya', (tester) async {
        final fungsi = FakeFungsiBimbel();
        gagalkan(fungsi, terputus);
        final h = await _buka(tester, versi(3), fungsi: fungsi);
        await isi(tester, _kolom('Judul'), 'Judul baru');
        await ketuk(tester, _simpan);
        await pindah(tester, 'poin');
        await pindah(tester, 'info');
        await tutupPesan(tester);
        expect(judul(tester), judulLama);

        await _terbitkan(tester, h.repo, versi(4, timpa: {'judul': 'Judul baru'}));
        await tester.pumpAndSettle();
        expect(find.text('Perubahan di langkah Info ternyata sudah tersimpan.'), findsOneWidget);
        expect(spanduk, findsNothing);
        expect(judul(tester), 'Judul baru');
        berhasilkan(fungsi);
        await tutupPesan(tester);
        await isi(tester, _kolom('Deskripsi dan syarat'), 'Deskripsi baru');
        await ketuk(tester, _simpan);
        expect(tokenTerkirim(fungsi), token(4));
        final kiriman = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan).last.data['perubahan']! as Map;
        expect(kiriman['judul'] ?? 'Judul baru', 'Judul baru');
      });

      testWidgets('sudah ada tulisan baru di atasnya: tulisannya tidak hilang, dan Muat ulang tampil sebelum bisa disimpan', (tester) async {
        final fungsi = FakeFungsiBimbel();
        gagalkan(fungsi, terputus);
        final h = await _buka(tester, versi(3), fungsi: fungsi);
        await isi(tester, _kolom('Judul'), 'Judul baru');
        await ketuk(tester, _simpan);
        await pindah(tester, 'poin');
        await pindah(tester, 'info');
        await tutupPesan(tester);
        await isi(tester, _kolom('Deskripsi dan syarat'), 'Deskripsi baru');

        await _terbitkan(tester, h.repo, versi(4, timpa: {'judul': 'Judul baru'}));
        await tester.pumpAndSettle();
        expect(spanduk, findsOneWidget);
        expect(find.textContaining('diubah orang lain'), findsNothing, reason: 'yang mengubahnya admin ini sendiri');
        expect(find.textContaining('dibuka sebelum simpananmu masuk'), findsOneWidget);
        expect(judul(tester), judulLama);
        expect(tester.widget<TextField>(_kolom('Deskripsi dan syarat')).controller!.text, 'Deskripsi baru');
        gagalkan(fungsi, konflik);
        await tutupPesan(tester);
        await ketuk(tester, _simpan);
        expect(tokenTerkirim(fungsi), token(3), reason: 'server menolaknya, jadi judul barunya tidak dikembalikan');

        await ketuk(tester, spanduk);
        await ketuk(tester, find.text('Buang dan muat ulang'));
        expect(judul(tester), 'Judul baru');
        expect(spanduk, findsNothing);
      });

      testWidgets('tulisan barunya dibuang dengan pindah langkah: langkah yang dibuka sesudahnya sudah yang terbaru dan bisa disimpan', (tester) async {
        final fungsi = FakeFungsiBimbel();
        gagalkan(fungsi, terputus);
        final h = await _buka(tester, versi(3), fungsi: fungsi);
        await isi(tester, _kolom('Judul'), 'Judul baru');
        await ketuk(tester, _simpan);
        await pindah(tester, 'poin');
        await pindah(tester, 'info');
        await tutupPesan(tester);
        await isi(tester, _kolom('Deskripsi dan syarat'), 'Deskripsi baru');
        await _terbitkan(tester, h.repo, versi(4, timpa: {'judul': 'Judul baru'}));
        await tester.pumpAndSettle();
        expect(spanduk, findsOneWidget);
        await tutupPesan(tester);

        await pindah(tester, 'poin');
        expect(spanduk, findsNothing);
        await pindah(tester, 'info');
        expect(judul(tester), 'Judul baru');
        await isi(tester, _kolom('Judul'), 'Judul ketiga');
        berhasilkan(fungsi);
        await ketuk(tester, _simpan);
        expect(tokenTerkirim(fungsi), token(4));
      });

      testWidgets('dibuka lagi selagi jawabannya masih ditunggu: sama saja', (tester) async {
        final fungsi = FakeFungsiBimbel();
        final jawaban = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan);
        final h = await _buka(tester, versi(3), fungsi: fungsi);
        await isi(tester, _kolom('Judul'), 'Judul baru');
        await tester.tap(_simpan);
        await tester.pump();
        // Selagi menyimpan ada lingkaran yang berputar, jadi tidak bisa menunggu sampai tenang.
        Future<void> tekan(Finder f) async {
          await tester.ensureVisible(f.first);
          await tester.pump(const Duration(milliseconds: 500));
          await tester.tap(f.first);
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }

        await tekan(_langkah('poin'));
        await tekan(find.text('Buang dan pindah'));
        await tekan(_langkah('info'));
        expect(judul(tester), judulLama);
        jawaban.completeError(terputus);
        await tester.pumpAndSettle();
        await tutupPesan(tester);
        await _terbitkan(tester, h.repo, versi(4, timpa: {'judul': 'Judul baru'}));
        await tester.pumpAndSettle();
        expect(judul(tester), 'Judul baru');
        expect(spanduk, findsNothing);
      });

      testWidgets('kembali sesudah dokumennya datang: isiannya sudah yang baru, dan tulisan di atasnya bisa disimpan', (tester) async {
        final fungsi = FakeFungsiBimbel();
        gagalkan(fungsi, terputus);
        final h = await _buka(tester, versi(3), fungsi: fungsi);
        await isi(tester, _kolom('Judul'), 'Judul baru');
        await ketuk(tester, _simpan);
        await pindah(tester, 'poin');
        await _terbitkan(tester, h.repo, versi(4, timpa: {'judul': 'Judul baru'}));
        await tester.pumpAndSettle();
        await tutupPesan(tester);
        await pindah(tester, 'info');
        expect(judul(tester), 'Judul baru');
        expect(spanduk, findsNothing);
      });
    });

    testWidgets('dua langkah yang jawabannya hilang: tidak bisa dipastikan yang mana, jadi keduanya disebut (A-211)', (tester) async {
      final fungsi = FakeFungsiBimbel();
      gagalkan(fungsi, terputus);
      final h = await _buka(tester, versi(3), fungsi: fungsi);
      await isi(tester, _kolom('Judul'), 'Judul baru');
      await ketuk(tester, _simpan);
      await ketuk(tester, _simpan);
      await ketuk(tester, _langkah('poin'));
      await ketuk(tester, find.text('Buang dan pindah'));
      await isi(tester, _kolom('Poin hadir'), '30');
      await ketuk(tester, _simpan);
      await _terbitkan(tester, h.repo, versi(4));
      await tester.pumpAndSettle();
      expect(find.text('Perubahan di langkah Info atau Poin ternyata sudah tersimpan.'), findsOneWidget);

      // Catatannya selesai di situ: simpanan berikutnya yang hilang hanya menyebut langkahnya sendiri.
      await tutupPesan(tester);
      await ketuk(tester, _simpan);
      await _terbitkan(tester, h.repo, versi(5));
      await tester.pumpAndSettle();
      expect(find.text(ternyata), findsOneWidget);
    });

    testWidgets('Terbitkan yang jawabannya hilang, lalu ditekan lagi: pesan biasa, bukan dialog penolakan, dan kesiapan tidak ditanyakan lagi (A-211)', (tester) async {
      final p = programDraf(timpa: {'diperbarui': ts(DateTime.utc(2027, 1, 2, 3))});
      final fungsi = FakeFungsiBimbel();
      gagalkan(fungsi, terputus);
      final h = await _buka(tester, p, tab: 'lanjutan', fungsi: fungsi);
      int kesiapan() => fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan).length;
      final awal = kesiapan();
      Future<void> tekanTerbitkan() async {
        await ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan'));
        await ketuk(tester, find.widgetWithText(FilledButton, 'Terbitkan').last);
      }

      await tekanTerbitkan();
      expect(find.text('Program belum bisa diterbitkan'), findsNothing, reason: 'programnya mungkin sudah terbit');
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      gagalkan(fungsi, konflik);
      await tutupPesan(tester);
      await tekanTerbitkan();
      expect(find.text('Program belum bisa diterbitkan'), findsNothing);
      expect(find.text(tunggu), findsOneWidget);
      expect(kesiapan(), awal);

      await _terbitkan(tester, h.repo, programDraf(timpa: {'status': 'terbit', 'diperbarui': ts(DateTime.utc(2027, 1, 2, 4)), 'diperbaruiOleh': uidAdminContoh}));
      await tester.pumpAndSettle();
      expect(spanduk, findsNothing);
      expect(find.text('Perubahan di langkah Lanjutan ternyata sudah tersimpan.'), findsOneWidget);
    });
  });

  group('program selesai: centang Konsultasi Jurusan sama dengan yang tersimpan (A-211)', () {
    ProgramBimbel versi(int jam, {required bool konsultasi, String oleh = uidAdminContoh}) =>
        programUbah(timpa: {'status': 'selesai', 'konsultasi': konsultasi, 'diperbarui': ts(DateTime.utc(2027, 1, 2, jam)), 'diperbaruiOleh': oleh});
    final kotak = find.widgetWithText(CheckboxListTile, 'Aktifkan Konsultasi Jurusan');
    bool tercentang(WidgetTester tester) => tester.widget<CheckboxListTile>(kotak).value!;
    const terputus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);

    testWidgets('jawabannya hilang lalu dokumennya datang: centangnya menyala seperti di server', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaProgram, terputus, aksi: Kontrak.aksiKelolaProgramSimpan);
      final h = await _buka(tester, versi(3, konsultasi: false), fungsi: fungsi);
      await ketuk(tester, kotak);
      expect(tercentang(tester), isFalse, reason: 'belum terbukti tersimpan');
      await _terbitkan(tester, h.repo, versi(4, konsultasi: true));
      await tester.pumpAndSettle();
      expect(find.text('Perubahan di langkah Info ternyata sudah tersimpan.'), findsOneWidget);
      expect(tercentang(tester), isTrue);
    });

    testWidgets('dokumennya datang lebih dulu, baru jawabannya hilang: centangnya tetap menyala', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final jawaban = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan);
      final h = await _buka(tester, versi(3, konsultasi: false), fungsi: fungsi);
      await tester.ensureVisible(kotak);
      await tester.pumpAndSettle();
      await tester.tap(kotak);
      await tester.pump();
      await _terbitkan(tester, h.repo, versi(4, konsultasi: true));
      jawaban.completeError(terputus);
      await tester.pumpAndSettle();
      expect(tercentang(tester), isTrue);
    });

    testWidgets('admin lain mengubahnya: centangnya ikut berubah', (tester) async {
      final h = await _buka(tester, versi(3, konsultasi: true));
      expect(tercentang(tester), isTrue);
      await _terbitkan(tester, h.repo, versi(4, konsultasi: false, oleh: 'uid-admin-lain'));
      await tester.pumpAndSettle();
      expect(tercentang(tester), isFalse);
    });

    testWidgets('program ditandai selesai orang lain selagi centangnya diubah tetapi belum disimpan: kembali ke yang tersimpan', (tester) async {
      ProgramBimbel p(int jam, String status) => programUbah(timpa: {'status': status, 'konsultasi': false, 'diperbarui': ts(DateTime.utc(2027, 1, 2, jam)), 'diperbaruiOleh': 'uid-admin-lain'});
      final h = await _buka(tester, p(3, 'terbit'));
      await ketuk(tester, kotak);
      expect(tercentang(tester), isTrue);
      await _terbitkan(tester, h.repo, p(4, 'selesai'));
      await tester.pumpAndSettle();
      expect(tercentang(tester), isFalse);
    });
  });

  testWidgets('program diubah orang lain saat dibuka: spanduk Muat ulang; simpanan sendiri tidak memicunya', (tester) async {
    final program = programUbah();
    final h = await _buka(tester, program, tab: 'poin', fungsi: fungsiEditorSimpan(program.id));
    await isi(tester, _kolom('Poin hadir'), '30');
    await ketuk(tester, _simpan);
    // Server menerbitkan versi baru hasil simpanan kita: token diadopsi tanpa spanduk.
    h.repo.isiProgram(program.id, programUbah(timpa: {'diperbarui': ts(DateTime.utc(2027, 1, 2, 4))}));
    await tester.pumpAndSettle();
    expect(find.textContaining('baru saja diubah orang lain'), findsNothing);
    // Simpan lagi memakai token baru. Pesan "Perubahan disimpan." masih tampil, di atas bilah Simpan.
    expect(find.text('Perubahan disimpan.'), findsOneWidget);
    await isi(tester, _kolom('Poin hadir'), '31');
    await ketuk(tester, _simpan);
    final panggilan = h.fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan);
    expect(panggilan.last.data['diperbaruiMs'], DateTime.utc(2027, 1, 2, 4).millisecondsSinceEpoch);
    // Simpanan kedua: kemunculan berikutnya dianggap hasil simpanan kita; yang sesudahnya berarti orang lain mengubahnya.
    h.repo.isiProgram(program.id, programUbah(timpa: {'diperbarui': ts(DateTime.utc(2027, 1, 2, 5))}));
    await tester.pumpAndSettle();
    expect(find.textContaining('baru saja diubah orang lain'), findsNothing);
    h.repo.isiProgram(program.id, programUbah(timpa: {'diperbarui': ts(DateTime.utc(2027, 1, 2, 6))}));
    await tester.pumpAndSettle();
    expect(find.textContaining('baru saja diubah orang lain'), findsOneWidget);
  });

  testWidgets('orang lain mengubah program tanpa simpanan kita: spanduk muncul dan Muat ulang menyembunyikannya', (tester) async {
    final program = programUbah();
    final h = await _buka(tester, program, tab: 'poin', fungsi: fungsiEditorSimpan(program.id));
    h.repo.isiProgram(program.id, programUbah(timpa: {'diperbarui': ts(DateTime.utc(2027, 1, 2, 9))}));
    await tester.pumpAndSettle();
    expect(find.textContaining('baru saja diubah orang lain'), findsOneWidget);
    await ketuk(tester, find.widgetWithText(OutlinedButton, 'Muat ulang'));
    expect(find.textContaining('baru saja diubah orang lain'), findsNothing);
    await isi(tester, _kolom('Poin hadir'), '30');
    await ketuk(tester, _simpan);
    final p = h.fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan).single;
    expect(p.data['diperbaruiMs'], DateTime.utc(2027, 1, 2, 9).millisecondsSinceEpoch);
  });

  testWidgets('peringatan server ditampilkan dan bisa ditutup', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {'programId': idProgramContoh, 'peringatan': ['Pertemuan 3 jatuh di luar rentang fase baru.', '1 pertemuan terjadwal di luar rentang fase yang baru: A_pu_1.']}, aksi: Kontrak.aksiKelolaProgramSimpan);
    await _buka(tester, programUbah(), tab: 'poin', fungsi: fungsi);
    await isi(tester, _kolom('Poin hadir'), '30');
    await ketuk(tester, _simpan);
    expect(find.textContaining('Tersimpan, dengan catatan:'), findsOneWidget);
    expect(find.textContaining('Pertemuan 3 jatuh di luar rentang fase baru.'), findsOneWidget);
    expect(find.textContaining('1 pertemuan terjadwal di luar rentang fase yang baru: PU kelas A Fase 1.'), findsOneWidget);
    await ketuk(tester, find.text('Tutup catatan'));
    expect(find.textContaining('Tersimpan, dengan catatan:'), findsNothing);
  });

  testWidgets('catatan "Struktur berubah" hilang sesudah Selaraskan pertemuan berhasil; catatan lain tetap, dan bila gagal tidak ada yang hilang', (tester) async {
    const sinkron = 'Struktur berubah setelah pertemuan dibuat. Tekan Selaraskan pertemuan supaya slot dan pertemuan mengikuti struktur baru.';
    const lain = 'Pertemuan 3 jatuh di luar rentang fase baru.';
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {'programId': idProgramContoh, 'peringatan': [sinkron, lain]}, aksi: Kontrak.aksiKelolaProgramSimpan)
      ..aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
    await _buka(tester, programUbah(), tab: 'struktur', fungsi: fungsi, lebar: 1280, tinggi: 1000);
    await isi(tester, _kolom('Nama mapel 1'), 'Penalaran');
    await ketuk(tester, _simpan);
    expect(find.textContaining(sinkron), findsOneWidget);

    final selaras = find.widgetWithText(FilledButton, 'Selaraskan pertemuan');
    await ketuk(tester, selaras);
    expect(find.textContaining(sinkron), findsOneWidget, reason: 'gagal: catatannya masih berlaku');

    fungsi.atur(Kontrak.callableKelolaProgram, {'dibuat': 0, 'ada': 42, 'dihapus': 6, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaProgramBuatPertemuan);
    await ketuk(tester, selaras);
    expect(find.textContaining('Struktur berubah setelah pertemuan dibuat.'), findsNothing);
    expect(find.textContaining(lain), findsOneWidget);
  });

  testWidgets('ganti nama tampil: server meminta hitung ulang, editor memanggil hitungUlangSkor', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {'programId': idProgramContoh, 'perluHitungUlang': true}, aksi: Kontrak.aksiKelolaProgramSimpan)
      ..atur(Kontrak.callableHitungUlangSkor, {'diperiksa': 3, 'diperbaiki': 3});
    await _buka(tester, programUbah(), fungsi: fungsi);
    await ketuk(tester, find.text('Lengkap'));
    await ketuk(tester, _simpan);
    expect(fungsi.panggilanUntuk(Kontrak.callableHitungUlangSkor), hasLength(1));
    expect(find.text('Nama di peringkat sudah diperbarui.'), findsOneWidget);
  });

  testWidgets('hitung ulang gagal: simpanan tetap sah dan pesan galat tampil', (tester) async {
    final fungsi = FakeFungsiBimbel()
      ..atur(Kontrak.callableKelolaProgram, {'programId': idProgramContoh, 'perluHitungUlang': true}, aksi: Kontrak.aksiKelolaProgramSimpan)
      ..aturGalat(Kontrak.callableHitungUlangSkor, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
    await _buka(tester, programUbah(), fungsi: fungsi);
    await ketuk(tester, find.text('Lengkap'));
    await ketuk(tester, _simpan);
    expect(find.textContaining('peringkat belum dihitung ulang'), findsOneWidget);
    expect(find.text('Tersimpan'), findsOneWidget);
  });

  testWidgets('selesai: banner, semua isian nonaktif, dan tanpa tombol Simpan', (tester) async {
    await _buka(tester, programUbah(nama: 'tampilNama lengkap dan rekaman diturunkan'));
    final spanduk = tester.widget<Text>(find.textContaining('sudah selesai dan tidak bisa diubah lagi')).data!;
    for (final masihBisa in ['kabar dan formulir', 'sertifikat', 'Konsultasi Jurusan', 'koreksi', 'hadiah poin', 'hitung ulang peringkat', 'menurunkan rekaman']) {
      expect(spanduk, contains(masihBisa));
    }
    expect(spanduk, isNot(contains('daftar hadir')));
    expect(tester.widget<TextField>(_kolom('Judul')).enabled, isFalse);
    expect(_simpan, findsNothing);
    await ketuk(tester, _langkah('poin'));
    expect(tester.widget<TextField>(_kolom('Poin hadir')).enabled, isFalse);
    await ketuk(tester, _langkah('struktur'));
    expect(tester.widget<TextField>(_kolom('Nama mapel 1')).enabled, isFalse);
    await ketuk(tester, _langkah('pendaftaran'));
    expect(_simpan, findsNothing);
  });

  testWidgets('selesai: Konsultasi Jurusan yang dimatikan di langkah Info langsung sampai ke server (A-210)', (tester) async {
    final program = programUbah(timpa: {'status': 'selesai', 'konsultasi': true});
    final h = await _buka(tester, program, fungsi: fungsiEditorSimpan(program.id));
    await ketuk(tester, find.widgetWithText(CheckboxListTile, 'Aktifkan Konsultasi Jurusan'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Tutup konsultasi'));
    final p = h.fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramSimpan).single;
    expect(p.data['perubahan'], {'konsultasi': false});
    expect(p.data['diperbaruiMs'], program.tokenKonkurensi);
    expect(find.text('Perubahan disimpan.'), findsOneWidget);
  });

  testWidgets('keterangan langkah seminar tidak menyebut yang hanya ada di bimbel; keterangan bimbel tetap (A-210)', (tester) async {
    const bimbel = {
      'info': 'Judul, deskripsi, cara nama tampil di papan peringkat, dan tanggal program berakhir.',
      'pendaftaran': 'Waktu buka dan tutup, kuota, info, dan pertanyaan tambahan untuk setiap peran.',
      'lanjutan': 'Status program, salin ke angkatan baru, data contoh, rekaman, dan hapus program.',
    };
    const seminar = {
      'info': 'Judul, deskripsi, waktu, dan tempat acara.',
      'pendaftaran': 'Waktu buka dan tutup, kuota, info, dan pertanyaan tambahan.',
      'lanjutan': 'Status program dan hapus program.',
    };
    for (final (p, keterangan) in [(programUbah(), bimbel), (programSeminar(), seminar)]) {
      for (final MapEntry(key: id, value: teks) in keterangan.entries) {
        await _buka(tester, p, tab: id);
        expect(find.text(teks), findsOneWidget, reason: '${p.jenis.name}, langkah $id');
      }
    }
  });

  testWidgets('seminar selesai: banner menyebut kabar, sertifikat, Konsultasi Jurusan, dan daftar hadir, bukan aksi bimbel', (tester) async {
    await _buka(tester, programUbah(nama: 'seminar lama dengan kuota besar', timpa: {'status': 'selesai'}));
    final spanduk = tester.widget<Text>(find.textContaining('sudah selesai dan tidak bisa diubah lagi')).data!;
    for (final masihBisa in ['kabar dan formulir', 'sertifikat', 'Konsultasi Jurusan', 'daftar hadir']) {
      expect(spanduk, contains(masihBisa));
    }
    expect(spanduk, allOf(isNot(contains('rekaman')), isNot(contains('poin')), isNot(contains('peringkat'))));
  });

  testWidgets('sedang dihapus: banner hanya-baca', (tester) async {
    await _buka(tester, programUbah(timpa: {'status': 'dihapus'}));
    expect(find.textContaining('Program sedang dihapus. Isian tidak bisa diubah.'), findsOneWidget);
    expect(find.text('Sedang dihapus'), findsOneWidget);
    expect(tester.widget<TextField>(_kolom('Judul')).enabled, isFalse);
  });

  testWidgets('pindah langkah dengan perubahan: konfirmasi, batal bertahan, buang berpindah', (tester) async {
    final h = await _buka(tester, programUbah(), tab: 'poin');
    await isi(tester, _kolom('Poin hadir'), '30');
    expect(find.text('Belum disimpan'), findsNWidgets(2));
    await ketuk(tester, _langkah('info'));
    expect(find.text('Pindah langkah?'), findsOneWidget);
    expect(find.textContaining('belum disimpan dan akan hilang'), findsOneWidget);
    await ketuk(tester, find.text('Batal'));
    expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, '30');
    expect(h.router.state.uri.queryParameters['tab'], 'poin');
    await ketuk(tester, _langkah('info'));
    await ketuk(tester, find.text('Buang dan pindah'));
    expect(_kolom('Judul'), findsOneWidget);
    expect(find.text('Belum disimpan'), findsNothing);
    expect(h.router.state.uri.queryParameters['tab'], 'info');
  });

  testWidgets('pindah langkah tanpa perubahan langsung tanpa konfirmasi', (tester) async {
    await _buka(tester, programUbah());
    await ketuk(tester, _langkah('poin'));
    expect(find.text('Pindah langkah?'), findsNothing);
    expect(_kolom('Poin hadir'), findsOneWidget);
  });

  testWidgets('tombol kembali: langsung bila tersimpan, konfirmasi bila ada perubahan', (tester) async {
    final h = await _buka(tester, programUbah(), tab: 'poin');
    await isi(tester, _kolom('Poin hadir'), '30');
    await ketuk(tester, find.byType(BackButton));
    expect(find.text('Tinggalkan halaman?'), findsOneWidget);
    await ketuk(tester, find.text('Batal'));
    expect(h.router.state.uri.path, '/admin/program/$idProgramContoh');
    await ketuk(tester, find.byType(BackButton));
    await ketuk(tester, find.text('Buang dan keluar'));
    expect(h.router.state.uri.path, '/admin/program');

    final h2 = await _buka(tester, programUbah(), tab: 'poin');
    await ketuk(tester, find.byType(BackButton));
    expect(find.text('Tinggalkan halaman?'), findsNothing);
    expect(h2.router.state.uri.path, '/admin/program');
  });

  testWidgets('panel kesiapan: tautan peran ke langkah yang sedang dibuka menambah bagian ke alamat; Buka langkah lain berpindah', (tester) async {
    final p = programUbah();
    final fungsi = fungsiEditor()
      ..atur(Kontrak.callableKelolaProgram, {
        'tahap': Kontrak.tahapKesiapanTerbit,
        'blokir': [
          {'kode': 'berakhirTidakSah', 'pesan': 'Tanggal berakhir belum diatur.', 'langkah': 'info'},
        ],
        'peringatan': [
          {'kode': 'waktuDaftarTentor', 'pesan': 'Pendaftaran tentor belum punya tanggal buka dan tutup.', 'langkah': 'pendaftaran'},
        ],
      }, aksi: Kontrak.aksiKelolaProgramKesiapan);
    final router = await pasangAdmin(tester, repo: _repo(p), fungsi: fungsi, lokasi: '/admin/program/${p.id}?tab=pendaftaran', lebar: 1280, tinggi: 800);
    expect(find.byKey(const Key('sedang-dibuka-pendaftaran')), findsOneWidget);
    expect(find.text('Pendaftaran Peserta'), findsOneWidget);
    expect(find.byKey(const ValueKey('lencana-kesiapan-tentor')), findsOneWidget, reason: 'butir kesiapan peran tentor');
    expect(find.byKey(const ValueKey('lencana-kesiapan-peserta')), findsNothing);
    await ketuk(tester, find.text('Buka tab Tentor'));
    expect(router.state.uri.queryParameters['tab'], 'pendaftaran');
    expect(router.state.uri.queryParameters['bagian'], 'tentor');
    expect(find.text('Pindah langkah?'), findsNothing);
    expect(find.text('Pendaftaran Tentor'), findsOneWidget);
    // Admin pindah tab sendiri, lalu tautan yang sama membuka tab tentor lagi.
    await ketuk(tester, find.byKey(const ValueKey('tab-pendaftaran-peserta')));
    expect(find.text('Pendaftaran Peserta'), findsOneWidget);
    await ketuk(tester, find.text('Buka tab Tentor'));
    expect(find.text('Pendaftaran Tentor'), findsOneWidget);
    await ketuk(tester, find.byKey(const Key('buka-langkah-info')));
    expect(router.state.uri.queryParameters['tab'], 'info');
    expect(router.state.uri.queryParameters.containsKey('bagian'), isFalse);
    expect(_kolom('Judul'), findsOneWidget);
    expect(find.byKey(const Key('sedang-dibuka-info')), findsOneWidget);
  });

  testWidgets('draf yang pendaftarannya sudah tutup: peringatan di panel dan lencana di tab perannya', (tester) async {
    final p = programDraf();
    Future<void> buka(DateTime sekarang) =>
        pasangAdmin(tester, repo: _repo(p), fungsi: fungsiEditor(), lokasi: '/admin/program/${p.id}?tab=pendaftaran', lebar: 1280, tinggi: 1000, sekarang: sekarang);
    final lencana = find.byKey(const ValueKey('lencana-kesiapan-tentor'));
    await buka(DateTime.utc(2027, 2, 20));
    expect(lencana, findsNothing);
    await buka(DateTime.utc(2027, 2, 21));
    expect(lencana, findsOneWidget);
    await ketuk(tester, find.byKey(const Key('lipat-kesiapan')));
    expect(find.textContaining('Pendaftaran tentor sudah ditutup sejak 20 Februari 2027.', findRichText: true), findsOneWidget);
    await ketuk(tester, find.text('Buka tab Tentor'));
    expect(find.text('Pendaftaran Tentor'), findsOneWidget);
  });

  testWidgets('Hadiah: kampanye baru yang sudah diisi menahan pindah langkah; yang masih kosong tidak', (tester) async {
    await _buka(tester, programUbah(), tab: 'hadiah');
    await ketuk(tester, find.text('Buat kampanye'));
    await ketuk(tester, _langkah('poin'));
    expect(find.text('Pindah langkah?'), findsNothing);
    expect(_kolom('Poin hadir'), findsOneWidget);

    await ketuk(tester, _langkah('hadiah'));
    await ketuk(tester, find.text('Buat kampanye'));
    await isi(tester, _kolom('Judul kampanye'), 'Juara Kuis');
    expect(find.text('Belum disimpan'), findsWidgets);
    await ketuk(tester, _langkah('poin'));
    expect(find.text('Pindah langkah?'), findsOneWidget);
    await ketuk(tester, find.text('Batal'));
    expect(tester.widget<TextField>(_kolom('Judul kampanye')).controller!.text, 'Juara Kuis');
    await ketuk(tester, _langkah('poin'));
    await ketuk(tester, find.text('Buang dan pindah'));
    expect(_kolom('Poin hadir'), findsOneWidget);
    expect(find.text('Belum disimpan'), findsNothing);
  });

  testWidgets('Pendaftaran otomatis selagi ada peserta menunggu: tombol Buka Pendaftar membuka langkah Pendaftar (A-211)', (tester) async {
    final p = programUbah(timpa: {'seleksi': Kontrak.seleksiOtomatis});
    final h = await _buka(tester, p, tab: 'pendaftaran', repo: _repo(p)..isiPendaftarProgram(p.id, [buatPeserta('p1')]));
    await ketuk(tester, find.widgetWithText(TextButton, 'Buka Pendaftar'));
    expect(h.router.state.uri.queryParameters['tab'], 'pendaftar');
    expect(find.byType(LangkahPendaftar), findsOneWidget);
  });

  testWidgets('Jadwal tanpa pertemuan: tombol Ke langkah Struktur membuka langkah Struktur', (tester) async {
    final h = await _buka(tester, programDraf(timpa: {'pertemuanDibuat': false}), tab: 'jadwal');
    await ketuk(tester, find.text('Ke langkah Struktur'));
    expect(h.router.state.uri.queryParameters['tab'], 'struktur');
    expect(find.byType(LangkahJadwal), findsNothing);
    expect(find.text('Kelas'), findsWidgets);
  });

  testWidgets('alamat berganti langkah (Back peramban) saat ada perubahan: konfirmasi dulu, Batal mengembalikan alamat', (tester) async {
    final h = await _buka(tester, programUbah(), tab: 'poin');
    await isi(tester, _kolom('Poin hadir'), '30');
    h.router.go('/admin/program/$idProgramContoh?tab=info');
    await tester.pumpAndSettle();
    expect(find.text('Pindah langkah?'), findsOneWidget);
    await ketuk(tester, find.text('Batal'));
    expect(tester.widget<TextField>(_kolom('Poin hadir')).controller!.text, '30');
    expect(h.router.state.uri.queryParameters['tab'], 'poin');
    expect(_kolom('Judul'), findsNothing);

    h.router.go('/admin/program/$idProgramContoh?tab=info');
    await tester.pumpAndSettle();
    await ketuk(tester, find.text('Buang dan pindah'));
    expect(_kolom('Judul'), findsOneWidget);
    expect(h.router.state.uri.queryParameters['tab'], 'info');
    expect(find.text('Belum disimpan'), findsNothing);
  });

  testWidgets('alamat berganti langkah tanpa perubahan: langsung pindah', (tester) async {
    final h = await _buka(tester, programUbah(), tab: 'poin');
    h.router.go('/admin/program/$idProgramContoh?tab=info');
    await tester.pumpAndSettle();
    expect(find.text('Pindah langkah?'), findsNothing);
    expect(_kolom('Judul'), findsOneWidget);
  });

  testWidgets('kembali ke alamat tanpa tab: langkah Info lagi, dan perubahan yang belum disimpan ditanyakan dulu', (tester) async {
    const tanpaTab = '/admin/program/$idProgramContoh';
    final h = await _buka(tester, programUbah());
    await ketuk(tester, _langkah('struktur'));
    expect(_kolom('Judul'), findsNothing);
    h.router.go(tanpaTab);
    await tester.pumpAndSettle();
    expect(find.text('Pindah langkah?'), findsNothing);
    expect(_kolom('Judul'), findsOneWidget);

    await ketuk(tester, _langkah('struktur'));
    await isi(tester, _kolom('Nama mapel 1'), 'Penalaran');
    h.router.go(tanpaTab);
    await tester.pumpAndSettle();
    expect(find.text('Pindah langkah?'), findsOneWidget);
    await ketuk(tester, find.text('Batal'));
    expect(h.router.state.uri.queryParameters['tab'], 'struktur');
    expect(tester.widget<TextField>(_kolom('Nama mapel 1')).controller!.text, 'Penalaran');

    h.router.go(tanpaTab);
    await tester.pumpAndSettle();
    await ketuk(tester, find.text('Buang dan pindah'));
    expect(_kolom('Judul'), findsOneWidget);
    expect(find.text('Belum disimpan'), findsNothing);
  });

  testWidgets('lihat sebagai siswa membuka halaman program', (tester) async {
    final h = await _buka(tester, programUbah());
    await ketuk(tester, find.byTooltip('Lihat sebagai siswa'));
    expect(h.router.state.uri.path, '/program/$idProgramContoh');
    expect(find.text('Halaman siswa'), findsOneWidget);
  });

  // Isi yang pasti ada di tiap langkah (dari awal sampai akhir halaman) untuk program contoh tanpa pendaftar dan pertemuan.
  const isiBimbel = <String, List<String>>{
    'info': ['Judul dan deskripsi', 'Nama di papan peringkat', 'Program berakhir', 'Pakai bawaan'],
    'struktur': ['Kelas A', 'Mata pelajaran', 'Mapel 1', 'Mapel 7', 'Fase 3', '2 kelas x 7 mapel x 3 fase = 42 pertemuan', 'Selaraskan pertemuan'],
    'pendaftaran': ['Peserta', 'Tentor', 'Fasilitator', 'Pendaftaran Peserta', 'Salin tautan peserta'],
    'pendaftar': ['Peserta (0)', 'Bagi kelas otomatis', 'Belum ada pendaftar'],
    'penempatan': ['Buat pertemuan dulu', 'Buka langkah Struktur'],
    'jadwal': ['Belum ada pertemuan.', 'Isian cepat', 'Fase 1 (0/0)'],
    'poin': ['Poin dan absen', 'Poin hadir', 'Masa abstrak (hari)', 'Kembalikan bawaan'],
    'pemantauan': ['Belum ada pertemuan'],
    'peringkat': ['Peringkat peserta', 'Hitung ulang peringkat', 'Belum ada peserta yang punya poin'],
    'hadiah': ['Kampanye poin', 'Buat kampanye', 'Belum ada kampanye'],
    'kabar': ['Kabar dan formulir', 'Buat kabar', 'Belum ada kabar'],
    'sertifikat': ['Pengaturan', 'Siapkan', 'Tambahan', 'Daftar (0)', 'Pengaturan sertifikat', 'Templat nomor', 'Sertifikat bisa dibuka'],
    'lanjutan': ['Status program', 'Tandai selesai', 'Salin program', 'Turunkan rekaman', 'Hapus program beserta datanya'],
  };
  const isiSeminar = <String, List<String>>{
    'info': ['Judul dan deskripsi', 'Acara', 'Waktu acara', 'Tempat'],
    'pendaftaran': ['Pendaftaran Peserta', 'Kuota peserta', 'Salin tautan peserta'],
    'pendaftar': ['0 pendaftar', 'Belum ada pendaftar'],
    'absen': ['Absen belum dibuka.', 'Buka absen', 'Buka layar QR', 'Unduh CSV', '0 dari 0 peserta sudah hadir', 'Belum ada peserta diterima'],
    'kabar': ['Kabar dan formulir', 'Buat kabar', 'Belum ada kabar'],
    'sertifikat': ['Pengaturan', 'Siapkan', 'Tambahan', 'Daftar (0)', 'Pengaturan sertifikat', 'Templat nomor', 'Sertifikat bisa dibuka'],
    'lanjutan': ['Status program', 'Tandai selesai', 'Hapus program beserta datanya'],
  };

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala (semua langkah)', (tester) async {
        final peringatan = FakeFungsiBimbel()
          ..atur(Kontrak.callableKelolaProgram, {'programId': idProgramContoh, 'peringatan': ['Catatan satu.', 'Catatan dua yang agak panjang supaya terbungkus.']}, aksi: Kontrak.aksiKelolaProgramSimpan);
        await _buka(tester, programUbah(), tab: 'poin', fungsi: peringatan, lebar: lebar, tinggi: tinggi, skala: skala);
        await isi(tester, _kolom('Poin hadir'), '30');
        await ketuk(tester, _simpan);
        expect(find.textContaining('Catatan dua yang agak panjang supaya terbungkus.'), findsOneWidget);
        await isi(tester, _kolom('Poin hadir'), '31');
        expect(tester.takeException(), isNull);
        expect(find.text('Belum disimpan'), findsWidgets);
        expect(isiBimbel.keys, _bimbel, reason: 'setiap langkah bimbel punya isi yang ditegaskan');
        expect(isiSeminar.keys, _seminar, reason: 'setiap langkah seminar punya isi yang ditegaskan');
        for (final id in _bimbel) {
          await ketuk(tester, _langkah(id));
          if (find.text('Buang dan pindah').evaluate().isNotEmpty) await ketuk(tester, find.text('Buang dan pindah'));
          // Tiap langkah ditelusuri bertahap sampai ujung, dan isi kuncinya (awal dan akhir) harus benar-benar tampil.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(isiBimbel[id]!), reason: id);
          await gulirKeAwal(tester);
        }
        await _buka(tester, programUbah(nama: 'tampilNama lengkap dan rekaman diturunkan'), lebar: lebar, tinggi: tinggi, skala: skala);
        expect((await telusuriSemua(tester)).teks, containsAll(['Judul dan deskripsi', 'Nama di papan peringkat', 'Program berakhir']));
        await _buka(tester, programSeminar(), lebar: lebar, tinggi: tinggi, skala: skala);
        for (final id in _seminar) {
          await ketuk(tester, _langkah(id));
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(isiSeminar[id]!), reason: id);
          await gulirKeAwal(tester);
        }
      });
    }
  }
}
