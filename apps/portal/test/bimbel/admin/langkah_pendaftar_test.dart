import 'dart:async';
import 'dart:convert';
import 'dart:ui' show CheckedState, SemanticsAction;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart' show CaraHadir;
import 'package:portal/data/bimbel/model_program.dart' show JenisPertanyaanDaftar, PeranProgram;
import 'package:portal/data/bimbel/providers_bimbel.dart' show pembacaPendaftarDitolakProvider;
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/halaman/bimbel/admin/langkah_pendaftar.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/panel_detail.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/ringkasan_keputusan.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/saring.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/hasil_fungsi.dart' show HasilPutuskan;
import 'package:portal/layanan/bimbel/repo_bimbel.dart' show CatatanInternal;
import 'package:portal/widget/bimbel/berkas_pendaftaran.dart';

import '../bantu/bantu_seminar.dart';
import '../bantu/bantu_siklus.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import 'bantu_langkah.dart' show fungsiEditor, pasangAdmin, programSeminar, programUbah, skalaTeks, ukuranLayar;
import '../bantu/bantu_csv.dart';
import 'pendaftar/bantu_seleksi.dart';
import '../bantu/bantu_telusur.dart';

const _widget = LangkahPendaftar(programId: pid);

List<PendaftarProgram> dasar() => [
  buatPeserta('p1', nama: 'Siti Aminah', menit: 0),
  buatPeserta('p2', nama: 'Rudi Hartono', menit: 1, status: 'diterima', kelas: 'A', sekolah: 'SMA Harapan'),
  buatPeserta('p3', nama: 'Dewi Lestari', menit: 2, sekolah: 'SMA Contoh 2'),
  buatStaf('t1', nama: 'Budi Contoh', menit: 3),
  buatStaf('f1', nama: 'Dewi Fasil', peran: 'fasilitator', status: 'diterima', menit: 4),
];

/// Isi repo: program dan pendaftar, serta catatan internal kosong untuk tiap pendaftar (supaya tidak ada indikator memuat
/// yang berputar tanpa henti).
void Function(FakeRepoBimbel) isiDasar({List<PendaftarProgram>? daftar, String status = 'terbit', String id = pid}) => (repo) {
  final d = daftar ?? dasar();
  repo.isiProgram(id, id == pid ? programBimbel(status: status) : programSeminar());
  repo.isiPendaftarProgram(id, d);
  for (final p in d) {
    repo.isiCatatanInternal(id, p.uid, null);
  }
};

/// Isi repo dengan seminar contoh dan [daftar] pendaftarnya.
void Function(FakeRepoBimbel) isiSeminar(List<PendaftarProgram> daftar) => (repo) {
  repo.isiProgram(idSeminar, seminarContoh());
  repo.isiPendaftarProgram(idSeminar, daftar);
  for (final p in daftar) {
    repo.isiCatatanInternal(idSeminar, p.uid, null);
  }
};

/// Cara melihat lagi pendaftar yang ditolak, di akhir setiap dialog Tolak (A-212).
const petunjukTolak = 'Keputusan ini masih bisa diubah lagi: pilih filter Status "Tidak diterima", lalu buka orangnya.';

Finder baris(String uid) => find.byKey(ValueKey('baris-$uid'));
Finder pilih(String uid) => find.byKey(ValueKey('pilih-$uid'));
Finder dalamDialog(Finder f) => find.descendant(of: find.byType(Dialog), matching: f);
Finder dalamAlert(Finder f) => find.descendant(of: find.byType(AlertDialog), matching: f);
Finder tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

PanggilanFungsi putusan(FakeFungsiBimbel f) => f.panggilanUntuk(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarPutuskan).single;

Map<String, Object?> payloadPutuskan(List<Map<String, Object?>> keputusan) => {'aksi': Kontrak.aksiKelolaPendaftarPutuskan, 'programId': pid, 'keputusan': keputusan};

Future<void> bukaDetail(WidgetTester tester, String uid) async {
  await ketukDi(tester, baris(uid));
  expect(find.byType(PanelDetailPendaftar), findsOneWidget);
}

Future<void> pilihFilter(WidgetTester tester, String kunci, String teks) async {
  await ketukDi(tester, find.byKey(ValueKey(kunci)));
  await tester.tap(find.text(teks).last);
  await tester.pumpAndSettle();
}

/// Tombol [teks] di bilah aksi untuk baris yang dipilih.
Finder diBilah(String teks) => find.descendant(of: find.byKey(const ValueKey('batang-massal')), matching: find.text(teks));

/// Isi dialog konfirmasi yang sedang terbuka.
String isiAlert(WidgetTester tester) => [for (final t in tester.widgetList<Text>(dalamAlert(find.byType(Text)))) t.data ?? ''].join('\n');

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('pembantu murni', () {
    test('saringPendaftar menyaring peran, status, kelas, kata kunci, dan mengurutkan', () {
      final semua = dasar();
      expect([for (final d in saringPendaftar(semua, peran: semua[0].peran)) d.uid], ['p1', 'p2', 'p3']);
      expect([for (final d in saringPendaftar(semua, peran: semua[0].peran, status: StatusPendaftar.menunggu)) d.uid], ['p1', 'p3']);
      expect([for (final d in saringPendaftar(semua, peran: semua[0].peran, kelas: 'A')) d.uid], ['p2']);
      expect([for (final d in saringPendaftar(semua, peran: semua[0].peran, kelas: kelasBelumDibagi)) d.uid], ['p1', 'p3']);
      expect([for (final d in saringPendaftar(semua, peran: semua[0].peran, kelas: kelasBelumDibagi, kelasProgram: const ['A', 'B'])) d.uid], ['p1', 'p3']);
      expect(
        [for (final d in saringPendaftar(semua, peran: semua[0].peran, kelas: kelasBelumDibagi, kelasProgram: const ['B'])) d.uid],
        ['p1', 'p2', 'p3'],
        reason: 'Kelas A sudah dibuang dari program (A-212)',
      );
      expect([for (final d in saringPendaftar(semua, cari: 'HARAPAN')) d.uid], ['p2']);
      expect([for (final d in saringPendaftar(semua, cari: 'p3@contoh')) d.uid], ['p3']);
      expect([for (final d in saringPendaftar(semua, cari: 'universitas contoh')) d.uid], ['t1', 'f1']);
      expect([for (final d in saringPendaftar(semua, peran: semua[0].peran, urutan: UrutanPendaftar.terbaru)) d.uid], ['p3', 'p2', 'p1']);
      expect([for (final d in saringPendaftar(semua, peran: semua[0].peran, urutan: UrutanPendaftar.nama)) d.uid], ['p3', 'p2', 'p1']);
    });

    test('pencarian memakai aturan per kata yang sama dengan daftar lain (A-212)', () {
      final semua = [
        buatPeserta('b1', nama: 'Budi Santoso', sekolah: 'SMAN 1 Gresik'),
        buatPeserta('b2', nama: 'Budi Pratama', sekolah: 'SMAN 2 Gresik'),
        buatPeserta('b3', nama: "Nur'aini Putri", sekolah: 'SMAN 1 Sidayu'),
      ];
      List<String> cari(String kata) => [for (final d in saringPendaftar(semua, cari: kata)) d.uid];
      expect(cari('budi sman 1'), ['b1']);
      expect(cari('sidayu nuraini'), ['b3']);
      expect(cari('nur’aini'), ['b3'], reason: 'papan ketik iPhone mengirim petik lengkung');
      expect(cari('budi   santoso'), ['b1']);
      expect(cari('budi sidayu'), isEmpty);
      expect(cari('  '), ['b1', 'b2', 'b3']);
    });

    // Barisnya tidak menampilkan email, dan "Pilih semua yang tampil" mengenai semua yang ada di daftar.
    test('sekolah bernomor: email dan nomor sekolah lain tidak ikut cocok (A-213)', () {
      final semua = [
        buatPeserta('b1', nama: 'Budi Santoso', sekolah: 'SMA Negeri 1 Gresik', email: 'budi2009@gmail.com'),
        buatPeserta('b2', nama: 'Siti Aminah', sekolah: 'SMA Negeri 2 Gresik'),
        buatPeserta('b3', nama: 'Rudi Hartono', sekolah: 'SMA Negeri 12 Gresik'),
      ];
      List<String> cari(String kata) => [for (final d in saringPendaftar(semua, cari: kata)) d.uid];
      expect(cari('SMA Negeri 2 Gresik'), ['b2']);
      expect(cari('budi2009'), ['b1']);
      expect(cari('budi budi2009@gmail.com'), ['b1']);
    });

    test('hitungPendaftar dan menungguBerikutnya', () {
      final h = hitungPendaftar(dasar());
      expect((h.menunggu, h.diterima, h.ditolak, h.total, h.terpakai), (3, 2, 0, 5, 5));
      StatusPendaftar? status(String u) => {'a': StatusPendaftar.diterima, 'b': StatusPendaftar.menunggu, 'c': StatusPendaftar.ditolak, 'd': StatusPendaftar.menunggu}[u];
      expect(menungguBerikutnya(['a', 'b', 'c', 'd'], 'a', status), 'b');
      expect(menungguBerikutnya(['a', 'b', 'c', 'd'], 'b', status), 'd');
      expect(menungguBerikutnya(['a', 'b', 'c', 'd'], 'd', status), 'b');
      expect(menungguBerikutnya(['a', 'c'], 'a', status), isNull);
    });

    test('csvPendaftar memuat semua data pendaftaran peserta dan namaBerkasCsv aman', () {
      final isi = csvPendaftar(dasar().take(2).toList(), program: programBimbel(), peran: PeranProgram.peserta);
      final tanya = programBimbel().aturan(PeranProgram.peserta).pertanyaan.single.label;
      expect(uraiCsv(isi).first, [
        'Nama', 'Email', 'Peran', 'Status pendaftaran', 'Kelas bimbel', 'Sekolah atau kampus', 'Dibuat', //
        'Nomor WhatsApp saat mendaftar', 'Instagram', 'Jenis kelamin', 'Tanggal lahir', 'Alamat', 'Kabupaten atau kota', 'Provinsi', 'Kode pos', 'Negara', 'Kota di luar negeri', //
        'Status pendidikan', 'Sekolah', 'Kelas sekolah', 'Tahun lulus', 'Minat jurusan dan kampus', //
        'Kampus S1', 'Fakultas S1', 'Program studi S1', 'Tahun masuk S1', 'Kampus S2', 'Fakultas S2', 'Program studi S2', 'Tahun masuk S2', //
        'Setuju rekaman kelas', 'Setuju kontrak belajar', 'Izin orang tua atau wali', 'Versi kebijakan', 'Catatan untuk pendaftar', //
        tanya,
      ]);
      final rudi = petaCsv(isi)[1];
      expect(rudi['Nama'], 'Rudi Hartono');
      expect(rudi['Kelas bimbel'], 'A');
      expect(rudi['Nomor WhatsApp saat mendaftar'], '0812 3456 7890');
      expect(rudi['Tanggal lahir'], '2010-05-17');
      expect(rudi['Alamat'], 'Jalan Contoh Nomor 1');
      expect(rudi['Status pendidikan'], 'Siswa SMA');
      expect(rudi['Kelas sekolah'], 'XII');
      expect(rudi['Minat jurusan dan kampus'], 'Teknik Contoh, Universitas Contoh');
      expect(rudi['Kampus S1'], '');
      expect(rudi['Setuju kontrak belajar'], 'Ya');
      expect(rudi[tanya], 'Dari teman');
      expect(isi, isNot(contains('foto/')));
      expect(namaBerkasCsv('Bimbel UTBK / 2027!', 'Peserta'), 'pendaftar-bimbel-utbk-2027-peserta.csv');
      expect(namaBerkasCsv('???', null), 'pendaftar-program.csv');
    });

    test('csvPendaftar: kolom staf, jawaban berupa label dan nama berkas, jawaban lama, dan teks berbahaya dinetralkan', () {
      final program = programUbah(nama: 'seminar dengan jenjang dan semua jenis pertanyaan');
      final tanya = program.aturan(PeranProgram.peserta).pertanyaan;
      PendaftarProgram isi(Map<String, Object?> data) => PendaftarProgram.dariMap('u1', {
        'uid': 'u1',
        'email': 'u1@contoh.id',
        'peran': 'peserta',
        'status': 'menunggu',
        'data': {'nama': '=1+1', 'jenjang': 's2', 'negara': 'Singapura', 'kotaLuar': '@kota', 'noHp': '+6591234567', ...data},
      });
      final jawaban = {
        for (final q in tanya)
          q.id: switch (q.jenis) {
            JenisPertanyaanDaftar.teks => {'teks': '=HYPERLINK("x")\r\nbaris dua'},
            JenisPertanyaanDaftar.pilihan => {'pilihan': [q.opsi.last.id]},
            _ => {
              'berkas': {'nama': '-rumus.pdf', 'tipe': 'application/pdf', 'ukuran': 10, 'path': 'jawaban/rahasia'},
            },
          },
        'dihapus1': {'teks': 'isian lama'},
      };
      final csv = csvPendaftar(
        [isi({'kampus': 'Kampus Dua', 'jurusan': 'Fisika', 's1': {'kampus': 'Kampus Satu', 'prodi': 'Kimia', 'tahunMasuk': '2018'}, 'isian': jawaban})],
        program: program,
        peran: PeranProgram.peserta,
      );
      final b = petaCsv(csv).single;
      expect(b['Nama'], "'=1+1");
      expect(b['Nomor WhatsApp saat mendaftar'], "'+6591234567");
      expect(b['Kota di luar negeri'], "'@kota");
      expect(b['Kampus S1'], 'Kampus Satu');
      expect(b['Program studi S1'], 'Kimia');
      expect(b['Kampus S2'], 'Kampus Dua');
      expect(b['Program studi S2'], 'Fisika');
      expect(b['Jawaban lama (dihapus1)'], 'isian lama');
      for (final q in tanya) {
        expect(b[q.label], switch (q.jenis) {
          JenisPertanyaanDaftar.teks => '\'=HYPERLINK("x")\r\nbaris dua',
          JenisPertanyaanDaftar.pilihan => q.opsi.last.label,
          _ => "'-rumus.pdf",
        });
      }
      expect(csv, isNot(contains('jawaban/rahasia')));
      expect(b.keys, isNot(contains('Kelas bimbel')));

      final staf = petaCsv(csvPendaftar([buatStaf('t1')], program: programBimbel(), peran: PeranProgram.tentor)).single;
      // Bernomor menurut urutan pilihan pendaftar (buatStaf memilih pk lalu pm).
      final p = programBimbel();
      expect(staf['Mapel yang dipilih'], '1. ${p.namaMapel('pk')}, 2. ${p.namaMapel('pm')}');
      expect(staf['Pengalaman mengajar'], 'Pernah mengajar privat dua tahun.');
      expect(staf['Sanggup mengikuti program'], 'Ya');
      expect(staf['Setuju tampil di tim pengajar'], 'Ya');
      expect(staf['Program studi S1'], 'Matematika');
      expect(staf.keys, isNot(contains('Setuju kontrak belajar')));
    });

    test('csvPendaftar: jawaban teks berupa angka panjang ditulis berkelompok, juga jawaban lama; pilihan tetap labelnya (A-212)', () {
      final program = programUbah(nama: 'seminar dengan jenjang dan semua jenis pertanyaan');
      final tanya = program.aturan(PeranProgram.peserta).pertanyaan;
      final teks = tanya.firstWhere((q) => q.jenis == JenisPertanyaanDaftar.teks);
      final pilihan = tanya.firstWhere((q) => q.jenis == JenisPertanyaanDaftar.pilihan);
      PendaftarProgram isi(String uid, String jawaban) => PendaftarProgram.dariMap(uid, {
        'uid': uid,
        'peran': 'peserta',
        'status': 'menunggu',
        'data': {
          'nama': uid,
          'jenjang': 'sma',
          'isian': {
            teks.id: {'teks': jawaban},
            'dihapus1': {'teks': jawaban},
            pilihan.id: {'pilihan': [pilihan.opsi.first.id]},
          },
        },
      });
      final jawaban = ['0061234567', '3525011234567890', '85', 'NIS 0061234567'];
      final b = petaCsv(csvPendaftar([for (final (i, j) in jawaban.indexed) isi('u$i', j)], program: program, peran: PeranProgram.peserta));
      const harapan = ['0061 2345 67', '3525 0112 3456 7890', '85', 'NIS 0061234567'];
      expect([for (final r in b) r[teks.label]], harapan);
      expect([for (final r in b) r['Jawaban lama (dihapus1)']], harapan);
      expect(b.first[pilihan.label], pilihan.opsi.first.label);
    });

    test('ringkasKeputusan menghitung berhasil, galat, peringatan, dan uid tanpa jawaban', () {
      final hasil = HasilPutuskan.dariMap({
        'hasil': [
          {'uid': 'a', 'ok': true},
          {'uid': 'b', 'ok': false, 'galat': 'Kelas tidak dikenal.'},
          {'uid': 'c', 'ok': true, 'peringatan': 'Skor dibangun ulang.'},
        ],
      });
      final r = ringkasKeputusan('Terima', hasil, ['a', 'b', 'c', 'd'], (u) => 'Nama $u');
      expect(r.berhasil, 2);
      expect(r.galat.map((g) => g.uid), ['b', 'd']);
      expect(r.galat.first.pesan, 'Kelas tidak dikenal.');
      expect(r.peringatan.single.nama, 'Nama c');
      expect(r.kalimat, 'Terima: 2 berhasil, 2 gagal.');
      expect(r.semuaBerhasil, isFalse);
    });
  });

  group('keadaan dasar', () {
    testWidgets('memuat, lalu galat pendaftar dengan Coba lagi', (tester) async {
      final p = await pasang(tester, _widget, tunggu: false, siapkan: (r) => r.isiProgram(pid, programBimbel()));
      expect(find.text('Memuat pendaftar'), findsOneWidget);
      p.repo.gagal(KunciRepo.pendaftarProgram(pid), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('program tidak ditemukan', (tester) async {
      await pasang(tester, _widget, siapkan: (r) => r.isiProgram(pid, null));
      expect(find.text('Program tidak ditemukan.'), findsOneWidget);
    });

    testWidgets('belum ada pendaftar', (tester) async {
      await pasang(tester, _widget, siapkan: isiDasar(daftar: const []));
      expect(find.text('Belum ada pendaftar'), findsOneWidget);
      expect(find.text('Unduh CSV (0)'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Unduh CSV (0)')).onPressed, isNull);
    });

    testWidgets('tab peran, hitungan status, dan pemakaian kuota', (tester) async {
      await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      expect(find.text('Peserta (3)'), findsOneWidget);
      expect(find.text('Tentor (1)'), findsOneWidget);
      expect(find.text('Fasilitator (1)'), findsOneWidget);
      expect(find.text('3 pendaftar'), findsOneWidget);
      expect(find.text('2 menunggu'), findsOneWidget);
      expect(find.text('1 diterima'), findsOneWidget);
      // Pendaftar ditolak dibaca terpisah dan baru dimuat saat saringan "Tidak diterima" dibuka: sebelum itu jumlahnya tidak
      // diketahui, jadi tidak ditampilkan sebagai "0".
      expect(find.textContaining('tidak diterima'), findsNothing);
      expect(find.text('Kuota 3/200'), findsOneWidget);
      expect(baris('p1'), findsOneWidget);
      expect(baris('t1'), findsNothing);
      expect(find.text('Bagi kelas otomatis'), findsOneWidget);

      await ketukDi(tester, find.byKey(const ValueKey('tab-peran-tentor')));
      expect(find.text('Kuota 1/14'), findsOneWidget);
      expect(find.text('1 menunggu'), findsOneWidget);
      expect(baris('t1'), findsOneWidget);
      expect(baris('p1'), findsNothing);
      expect(find.text('Bagi kelas otomatis'), findsNothing);
      expect(find.byKey(const ValueKey('saring-kelas')), findsNothing);

      await ketukDi(tester, find.byKey(const ValueKey('tab-peran-fasilitator')));
      expect(find.text('Kuota 1/14'), findsOneWidget);
      expect(find.text('1 diterima'), findsOneWidget);
      expect(baris('f1'), findsOneWidget);
    });

    testWidgets('tanpa kuota: yang dibacakan pembaca layar sama dengan yang tertulis (A-212)', (tester) async {
      final semantik = tester.ensureSemantics();
      for (final (id, program, teks) in [
        (pid, programUbah(nama: 'bimbel lengkap 7 mapel 2 kelas 3 fase', timpa: {'kuota': 0}), 'Kuota belum diatur'),
        (idSeminar, seminarContoh(timpa: {'kuota': 0}), 'Tanpa batas kuota'),
      ]) {
        await pasang(
          tester,
          LangkahPendaftar(programId: id),
          tinggi: 1400,
          siapkan: (r) => r
            ..isiProgram(id, program)
            ..isiPendaftarProgram(id, const []),
        );
        expect(find.text(teks), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(teks)), findsWidgets, reason: teks);
        expect(find.bySemanticsLabel(RegExp(teks == 'Tanpa batas kuota' ? 'Kuota belum diatur' : 'Tanpa batas kuota')), findsNothing);
      }
      semantik.dispose();
    });

    testWidgets('pembaca layar: kotak centang dan isi barisnya dua kendali sendiri, dan isinya tombol (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      final kotak = find.semantics.byLabel('Pilih Siti Aminah').evaluate().single;
      final isi = find.semantics.byPredicate((n) => n.flagsCollection.isButton && n.label.startsWith('Siti Aminah'));
      final simpulIsi = isi.evaluate().single;
      expect(simpulIsi.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(kotak.getSemanticsData().flagsCollection.isButton, isFalse);
      for (SemanticsNode? n = kotak.parent; n != null; n = n.parent) {
        expect(n.id, isNot(simpulIsi.id), reason: 'kotak centang di luar tombolnya');
        expect(n.getSemanticsData().hasAction(SemanticsAction.tap), isFalse, reason: 'tidak ada tombol yang memuat kotak centang');
      }

      // Kotaknya hanya memilih, juga tepat di bawahnya; isinya membuka detail.
      await tester.tap(pilih('p1'));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getBottomLeft(pilih('p1')) + const Offset(28, 6));
      await tester.pumpAndSettle();
      expect(find.byType(PanelDetailPendaftar), findsNothing);
      expect(find.semantics.byLabel('Pilih Siti Aminah').evaluate().single.flagsCollection.isChecked, CheckedState.isTrue);
      tester.semantics.tap(isi);
      await tester.pumpAndSettle();
      expect(find.byType(PanelDetailPendaftar), findsOneWidget);
      semantik.dispose();
    });

    testWidgets('kuota penuh ditandai', (tester) async {
      final daftar = [for (var i = 0; i < 14; i++) buatStaf('t$i', nama: 'Tentor $i', menit: i)];
      await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      await ketukDi(tester, find.byKey(const ValueKey('tab-peran-tentor')));
      expect(find.text('Kuota 14/14'), findsOneWidget);
      expect(find.text('Kuota penuh'), findsOneWidget);
    });
  });

  group('daftar', () {
    testWidgets('pencarian menurut nama, email, dan sekolah', (tester) async {
      await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      final cari = find.widgetWithText(TextField, 'Cari nama, email, sekolah, atau kampus');
      await tester.enterText(cari, 'rudi');
      await tester.pumpAndSettle();
      expect(baris('p2'), findsOneWidget);
      expect(baris('p1'), findsNothing);
      expect(find.text('Menampilkan 1 dari 3 pendaftar.'), findsOneWidget);

      await tester.enterText(cari, 'p3@contoh');
      await tester.pumpAndSettle();
      expect(baris('p3'), findsOneWidget);
      expect(baris('p2'), findsNothing);

      await tester.enterText(cari, 'harapan');
      await tester.pumpAndSettle();
      expect(baris('p2'), findsOneWidget);

      await tester.enterText(cari, 'tidak ada orang ini');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      expect(
        find.text('Ubah kata kunci atau filter. Daftar ini memakai nama saat mendaftar; yang sudah ganti nama bisa dicari di menu Pengguna.'),
        findsOneWidget,
        reason: 'daftar dan pencarian memakai salinan saat mendaftar (A-181)',
      );
    });

    testWidgets('filter tanpa hasil dan tanpa pencarian tidak menyebut menu Pengguna; keterangan CSV selalu tampil (A-212)', (tester) async {
      await pasang(tester, _widget, siapkan: isiDasar(daftar: [buatPeserta('p1')]), tinggi: 1400);
      final csv = find.text('CSV berisi data saat mendaftar. Untuk nama dan nomor WhatsApp terbaru, pakai Ekspor di menu Pengguna.');
      expect(csv, findsOneWidget);
      expect(tester.getTopLeft(csv).dy, greaterThan(tester.getBottomLeft(find.text('Unduh CSV (1)')).dy));
      await ketukDi(tester, find.byKey(const ValueKey('saring-status')));
      await tester.tap(find.text('Diterima').last);
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      expect(find.text('Ubah kata kunci atau filter untuk melihat pendaftar lain.'), findsOneWidget);
      expect(find.textContaining('yang sudah ganti nama'), findsNothing);
    });

    testWidgets('saring status dan kelas, dan urutan nama', (tester) async {
      await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      await ketukDi(tester, find.byKey(const ValueKey('saring-status')));
      await tester.tap(find.text('Diterima').last);
      await tester.pumpAndSettle();
      expect(baris('p2'), findsOneWidget);
      expect(baris('p1'), findsNothing);
      expect(baris('p3'), findsNothing);

      await ketukDi(tester, find.byKey(const ValueKey('saring-status')));
      await tester.tap(find.text('Menunggu dan diterima').last);
      await tester.pumpAndSettle();
      await ketukDi(tester, find.byKey(const ValueKey('saring-kelas')));
      await tester.tap(find.text('Belum dibagi').last);
      await tester.pumpAndSettle();
      expect(baris('p1'), findsOneWidget);
      expect(baris('p3'), findsOneWidget);
      expect(baris('p2'), findsNothing);

      await ketukDi(tester, find.byKey(const ValueKey('saring-kelas')));
      await tester.tap(find.text('Kelas A').last);
      await tester.pumpAndSettle();
      expect(baris('p2'), findsOneWidget);
      expect(baris('p1'), findsNothing);

      await ketukDi(tester, find.byKey(const ValueKey('saring-kelas')));
      await tester.tap(find.text('Semua kelas').last);
      await tester.pumpAndSettle();
      await ketukDi(tester, find.byKey(const ValueKey('saring-urutan')));
      await tester.tap(find.text('Nama A-Z').last);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(baris('p3')).dy, lessThan(tester.getTopLeft(baris('p2')).dy));
      expect(tester.getTopLeft(baris('p2')).dy, lessThan(tester.getTopLeft(baris('p1')).dy));
    });

    testWidgets('baris menampilkan nama, sekolah, status dengan teks, kelas, dan waktu daftar', (tester) async {
      await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      expect(find.descendant(of: baris('p2'), matching: find.text('Rudi Hartono')), findsOneWidget);
      expect(find.descendant(of: baris('p2'), matching: find.text('SMA Harapan · Kota Contoh')), findsOneWidget);
      expect(find.descendant(of: baris('p2'), matching: find.text('Diterima')), findsOneWidget);
      expect(find.descendant(of: baris('p2'), matching: find.text('Kelas A')), findsOneWidget);
      expect(find.descendant(of: baris('p2'), matching: find.text('5 Jan 2027, 10.01 WIB')), findsOneWidget);
      expect(find.descendant(of: baris('p1'), matching: find.text('Menunggu')), findsOneWidget);
    });
  });

  group('panel detail', () {
    testWidgets('peserta: semua data, jawaban tambahan, dan persetujuan', (tester) async {
      await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      await bukaDetail(tester, 'p1');
      for (final teks in [
        'p1@contoh.id',
        '081234567890',
        '17 Mei 2010',
        'Jalan Contoh Nomor 1, Kota Contoh, Jawa Timur 61155',
        'Siswa SMA',
        'SMA Contoh 1',
        'XII',
        'Teknik Contoh, Universitas Contoh',
        'Dari mana kamu tahu program ini?',
        'Dari teman',
        'Izin orang tua atau wali',
        '2026-12-08',
      ]) {
        expect(dalamDialog(find.text(teks)), findsOneWidget, reason: teks);
      }
    });

    testWidgets('jawaban unggahan: nama berkas tampil dan bisa dibuka atas nama pendaftar itu', (tester) async {
      final dasarP = buatPeserta('p9');
      final berkas = PendaftarProgram.dariMap('p9', {
        'uid': 'p9',
        'email': 'p9@contoh.id',
        'peran': 'peserta',
        'status': 'menunggu',
        'data': {
          ...dasarP.data.keMap(),
          'isian': {
            // Pertanyaan yang sudah dihapus dari program tetap tampil dengan id-nya, di bawah yang masih ada.
            'lama1': {'berkas': {'nama': 'bukti-ikuti.png', 'tipe': 'image/png', 'ukuran': 10}},
            'asal': {'teks': 'Dari teman'},
          },
        },
        'dibuat': dasarP.dibuat == null ? null : Timestamp.fromDate(dasarP.dibuat!),
      }, programIdInduk: pid);
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: [berkas]), tinggi: 1400);
      await bukaDetail(tester, 'p9');
      expect(dalamDialog(find.text('bukti-ikuti.png')), findsOneWidget);
      expect(tester.getTopLeft(find.text('Dari teman')).dy, lessThan(tester.getTopLeft(find.text('bukti-ikuti.png')).dy));
      expect(find.byKey(const ValueKey('lihat-berkas-asal')), findsNothing);
      p.fungsi.atur(Kontrak.callableAmbilFoto, {'tipe': 'application/pdf', 'base64': base64Encode([37, 80, 68, 70]), 'nama': 'bukti.pdf'}, aksi: Kontrak.aksiAmbilFotoJawaban);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto), isEmpty, reason: 'berkas baru diminta saat tombol ditekan');
      await ketukDi(tester, find.byKey(const ValueKey('lihat-berkas-lama1')));
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoJawaban).single.data, {
        'aksi': Kontrak.aksiAmbilFotoJawaban,
        'programId': pid,
        'qid': 'lama1',
        'uid': 'p9',
      });
      expect(find.text('bukti.pdf berupa PDF. Unduh untuk membukanya.'), findsOneWidget);
      expect(tester.widget<DialogBerkasPendaftaran>(find.byType(DialogBerkasPendaftaran)).pengirim, dasarP.data.nama);
    });

    testWidgets('tentor: data staf, nama mapel, dan pengalaman', (tester) async {
      await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      await ketukDi(tester, find.byKey(const ValueKey('tab-peran-tentor')));
      await bukaDetail(tester, 't1');
      for (final teks in ['Matematika, Fakultas MIPA, Universitas Contoh (masuk 2023)', '1. Pengetahuan Kuantitatif, 2. Penalaran Matematika', 'Pernah mengajar privat dua tahun.', 'Tampil di tim pengajar']) {
        expect(dalamDialog(find.text(teks)), findsOneWidget, reason: teks);
      }
    });

    testWidgets('foto dimuat malas: Foto Profil terbaru dulu (akunAdmin), lalu bisa beralih ke foto saat mendaftar', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      await bukaDetail(tester, 'p1');
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto), isEmpty);
      expect(find.byType(Image), findsNothing);
      final tahan = p.fungsi.tahan(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunAdmin);
      await tester.ensureVisible(find.text('Tampilkan foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tampilkan foto'));
      await tester.pump();
      expect(find.text('Memuat foto'), findsOneWidget);
      tahan.complete({
        'foto': [
          {'uid': 'p1', 'status': 'ada', 'tipe': 'image/png', 'base64': pngKecilBase64},
        ],
      });
      await tester.pumpAndSettle();
      expect(find.text('Memuat foto'), findsNothing);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Foto profil terbaru'), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).single.data, {'aksi': Kontrak.aksiAmbilFotoAkunAdmin, 'uids': ['p1']});

      p.fungsi.atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': pngKecilBase64});
      await ketukDi(tester, find.text('Lihat foto saat mendaftar'));
      expect(find.text('Foto saat mendaftar'), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).last.data, {'programId': pid, 'uid': 'p1'});
    });

    testWidgets('foto: galat ramah dan base64 rusak, lalu coba lagi berhasil', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      await bukaDetail(tester, 'p1');
      p.fungsi.aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'not-found', pesan: 'Foto tidak ditemukan.'));
      await ketukDi(tester, find.text('Tampilkan foto'));
      expect(find.text('Foto tidak ditemukan.'), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      p.fungsi.atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': '###bukan-base64###'});
      await ketukDi(tester, find.text('Coba lagi'));
      expect(find.text('Foto tidak bisa ditampilkan. Coba lagi.'), findsOneWidget);

      p.fungsi.atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': pngKecilBase64});
      await ketukDi(tester, find.text('Coba lagi'));
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Foto tidak bisa ditampilkan. Coba lagi.'), findsNothing);
    });

    testWidgets('pendaftar tanpa salinan foto: Foto Profil terbaru tetap bisa dimuat (A-181)', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: [buatPeserta('p1', foto: false)]), tinggi: 1400);
      await bukaDetail(tester, 'p1');
      p.fungsi.atur(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunAdmin, {
        'foto': [
          {'uid': 'p1', 'status': 'kosong'},
        ],
      });
      await ketukDi(tester, find.text('Tampilkan foto'));
      expect(find.text('Akun ini belum punya foto profil.'), findsOneWidget);

      p.fungsi.atur(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunAdmin, {
        'foto': [
          {'uid': 'p1', 'status': 'ada', 'tipe': 'image/png', 'base64': pngKecilBase64},
        ],
      });
      await ketukDi(tester, find.text('Coba lagi'));
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Foto profil terbaru'), findsOneWidget);
      expect(find.text('Lihat foto saat mendaftar'), findsNothing, reason: 'tanpa salinan foto di pendaftaran');
      expect(p.fungsi.panggilan.where((x) => x.aksi == null && x.nama == Kontrak.callableAmbilFoto), isEmpty);
    });

    testWidgets('catatan untuk pendaftar dan catatan internal tersimpan lewat repo', (tester) async {
      final p = await pasang(
        tester,
        _widget,
        tinggi: 1400,
        siapkan: (r) {
          isiDasar(daftar: [buatPeserta('p1', catatan: 'Lengkapi berkas.')])(r);
          r.isiCatatanInternal(pid, 'p1', CatatanInternal(uid: 'p1', teks: 'Wawancara bagus'));
        },
      );
      await bukaDetail(tester, 'p1');
      expect(find.text('Lengkapi berkas.'), findsOneWidget);
      expect(find.text('Wawancara bagus'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Simpan catatan')).onPressed, isNull);

      await tester.enterText(find.widgetWithText(TextField, 'Catatan untuk pendaftar'), 'Berkas sudah lengkap.');
      await tester.pumpAndSettle();
      expect(find.text('Belum disimpan'), findsOneWidget);
      await ketukDi(tester, find.text('Simpan catatan'));
      expect(p.repo.catatanAdminDitulis.single, (pid: pid, uid: 'p1', teks: 'Berkas sudah lengkap.'));
      expect(find.text('Belum disimpan'), findsNothing);
      expect(find.text('Catatan untuk pendaftar disimpan.'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Catatan internal'), 'Wawancara sangat bagus');
      await tester.pumpAndSettle();
      await ketukDi(tester, find.text('Simpan catatan internal'));
      expect(p.repo.catatanInternalDitulis.single, (pid: pid, uid: 'p1', teks: 'Wawancara sangat bagus'));
    });

    testWidgets('catatan yang belum disimpan ikut tersimpan saat memutuskan', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p1');
      await tester.enterText(find.widgetWithText(TextField, 'Catatan untuk pendaftar'), 'Selamat bergabung.');
      await tester.pumpAndSettle();
      await ketukDi(tester, find.text('Terima'));
      expect(p.repo.catatanAdminDitulis.single, (pid: pid, uid: 'p1', teks: 'Selamat bergabung.'));
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p1', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
      ]));
    });

    testWidgets('galat menyimpan catatan ditampilkan di bawah kotaknya', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      await bukaDetail(tester, 'p1');
      p.repo.galatTulis = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      await tester.enterText(find.widgetWithText(TextField, 'Catatan untuk pendaftar'), 'Coba');
      await tester.pumpAndSettle();
      await ketukDi(tester, find.text('Simpan catatan'));
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsOneWidget);
    });

    group('catatan yang diubah admin lain selagi diketik (A-212)', () {
      const ketikan = 'Lengkapi berkas. Bawa rapor.';
      const punyaLain = 'Sudah wawancara, nilainya baik.';
      const spanduk = 'Catatan ini baru diubah admin lain: "$punyaLain"';
      final kotak = find.widgetWithText(TextField, 'Catatan untuk pendaftar');

      TextField kolom(WidgetTester tester) => tester.widget<TextField>(kotak);
      bool aktif(WidgetTester tester, String teks) => tester.widget<ButtonStyleButton>(tombol(teks)).onPressed != null;
      void adminLain(FakeRepoBimbel repo, String catatan) => repo.isiPendaftarProgram(pid, [buatPeserta('p1', catatan: catatan)]);

      /// Buka panel p1, ketik [isi] di catatan untuk pendaftar, lalu admin lain menyimpan [baru].
      Future<({FakeRepoBimbel repo, FakeFungsiBimbel fungsi})> bentrok(
        WidgetTester tester, {
        String isi = ketikan,
        String baru = punyaLain,
        double lebar = 1280,
        double tinggi = 1400,
        double skala = 1.0,
      }) async {
        final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: [buatPeserta('p1', catatan: 'Lengkapi berkas.')]), lebar: lebar, tinggi: tinggi, skala: skala);
        programPutuskan(p.fungsi);
        await gulirKe(tester, baris('p1'));
        await bukaDetail(tester, 'p1');
        await tester.ensureVisible(kotak);
        await tester.enterText(kotak, isi);
        await tester.pumpAndSettle();
        adminLain(p.repo, baru);
        await tester.pumpAndSettle();
        return (repo: p.repo, fungsi: p.fungsi);
      }

      testWidgets('isi barunya tampil, dan tidak ada yang terkirim sebelum admin memilih', (tester) async {
        final p = await bentrok(tester);
        expect(find.text(spanduk), findsOneWidget);
        expect(kolom(tester).controller!.text, ketikan);
        expect(tester.state<EditableTextState>(find.descendant(of: kotak, matching: find.byType(EditableText))).widget.focusNode.hasFocus, isTrue, reason: 'masih bisa langsung mengetik');
        expect(find.text('Belum disimpan'), findsOneWidget);
        expect(aktif(tester, 'Simpan catatan'), isFalse);
        await ketukDi(tester, find.text('Terima'));
        expect(p.repo.catatanAdminDitulis, isEmpty);
        expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar), isEmpty);
        expect(find.text('Admin lain baru saja mengubah "Catatan untuk pendaftar". Pilih dulu tulisan mana yang dipakai.'), findsOneWidget);
      });

      for (final jawaban in ['Pakai yang terbaru', 'Tetap pakai isianku', 'Gabungkan', 'dikembalikan admin lain']) {
        testWidgets('kalimat "Pilih dulu" di atas tombol keputusan hilang begitu tidak ada lagi yang perlu dipilih: $jawaban (A-213)', (tester) async {
          final p = await bentrok(tester);
          await ketukDi(tester, find.text('Terima'));
          expect(find.textContaining('Pilih dulu'), findsOneWidget);
          if (jawaban == 'dikembalikan admin lain') {
            adminLain(p.repo, 'Lengkapi berkas.');
            await tester.pumpAndSettle();
          } else {
            await ketukDi(tester, find.text(jawaban));
          }
          expect(find.textContaining('Pilih dulu'), findsNothing);
          await ketukDi(tester, find.text('Terima'));
          expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar), hasLength(1));
        });
      }

      testWidgets('kabar lain di atas tombol keputusan tidak ikut hilang saat bentroknya dijawab (A-213)', (tester) async {
        final p = await bentrok(tester);
        await ketukDi(tester, find.text('Tetap pakai isianku'));
        p.repo.galatTulis = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
        await ketukDi(tester, find.text('Terima'));
        const gagal = 'Catatan belum bisa disimpan, jadi keputusan belum dikirim. Coba lagi.';
        expect(find.text(gagal), findsOneWidget);
        adminLain(p.repo, 'Isi ketiga.');
        await tester.pumpAndSettle();
        await ketukDi(tester, find.text('Tetap pakai isianku'));
        expect(find.text(gagal), findsOneWidget);
      });

      testWidgets('Tetap pakai isianku: ketikan tetap dan bisa disimpan', (tester) async {
        final p = await bentrok(tester);
        await ketukDi(tester, find.text('Tetap pakai isianku'));
        expect(find.text(spanduk), findsNothing);
        expect(kolom(tester).controller!.text, ketikan);
        await ketukDi(tester, find.text('Simpan catatan'));
        expect(p.repo.catatanAdminDitulis.single.teks, ketikan);
      });

      testWidgets('Gabungkan: catatan admin lain ditambahkan di bawah ketikan', (tester) async {
        final p = await bentrok(tester);
        await ketukDi(tester, find.text('Gabungkan'));
        expect(find.text(spanduk), findsNothing);
        expect(kolom(tester).controller!.text, '$ketikan\n$punyaLain');
        await ketukDi(tester, find.text('Terima'));
        expect(p.repo.catatanAdminDitulis.single.teks, '$ketikan\n$punyaLain', reason: 'ikut tersimpan saat memutuskan');
        expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar), hasLength(1));
      });

      testWidgets('Pakai yang terbaru: kotak mengikuti catatan admin lain, dan panel bisa ditutup tanpa ditanya', (tester) async {
        final p = await bentrok(tester);
        await ketukDi(tester, find.text('Pakai yang terbaru'));
        expect(find.text(spanduk), findsNothing);
        expect(kolom(tester).controller!.text, punyaLain);
        expect(find.text('Belum disimpan'), findsNothing);
        expect(aktif(tester, 'Simpan catatan'), isFalse);
        await tester.tap(dalamDialog(find.byTooltip('Tutup')));
        await tester.pumpAndSettle();
        expect(find.byType(PanelDetailPendaftar), findsNothing);
        expect(p.repo.catatanAdminDitulis, isEmpty);
      });

      testWidgets('Gabungkan mati bila hasilnya melebihi batas atau catatan admin lain kosong; isi panjang dipotong', (tester) async {
        final p = await bentrok(tester, isi: 'a' * 300, baru: 'b' * 250);
        expect(find.text('Catatan ini baru diubah admin lain: "${'b' * 200}…"'), findsOneWidget);
        expect(aktif(tester, 'Gabungkan'), isFalse);
        expect(aktif(tester, 'Tetap pakai isianku'), isTrue);
        adminLain(p.repo, 'b' * 199);
        await tester.pumpAndSettle();
        expect(aktif(tester, 'Gabungkan'), isTrue, reason: 'tepat 500 karakter dengan baris barunya');
        adminLain(p.repo, '');
        await tester.pumpAndSettle();
        expect(find.text('Catatan ini baru dikosongkan admin lain.'), findsOneWidget);
        expect([for (final t in ['Pakai yang terbaru', 'Tetap pakai isianku', 'Gabungkan']) aktif(tester, t)], [true, true, false]);
      });

      testWidgets('spanduk hilang bila admin lain mengembalikan catatannya; kotak yang belum diedit mengikuti isi baru', (tester) async {
        final p = await bentrok(tester);
        adminLain(p.repo, 'Lengkapi berkas.');
        await tester.pumpAndSettle();
        expect(find.textContaining('admin lain'), findsNothing);
        expect(kolom(tester).controller!.text, ketikan);
        expect(aktif(tester, 'Simpan catatan'), isTrue);

        await tester.enterText(kotak, 'Lengkapi berkas.');
        await tester.pumpAndSettle();
        adminLain(p.repo, punyaLain);
        await tester.pumpAndSettle();
        expect(find.textContaining('admin lain'), findsNothing);
        expect(kolom(tester).controller!.text, punyaLain);
      });

      testWidgets('tulisan sendiri yang kembali dari server bukan bentrok, dan panel tahu tidak ada lagi yang belum disimpan', (tester) async {
        final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: [buatPeserta('p1', catatan: 'Lengkapi berkas.')]), tinggi: 1400);
        final selesai = Completer<void>();
        p.repo.selamaMenulisCatatanAdmin = (teks) {
          adminLain(p.repo, teks);
          return selesai.future;
        };
        await bukaDetail(tester, 'p1');
        await tester.enterText(kotak, '$ketikan ');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Simpan catatan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Simpan catatan'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(p.repo.catatanAdminDitulis.single.teks, ketikan);
        expect(find.textContaining('admin lain'), findsNothing);
        selesai.complete();
        await tester.pumpAndSettle();
        expect(find.textContaining('admin lain'), findsNothing);
        expect(find.text('Belum disimpan'), findsNothing);

        // Admin lain kebetulan menyimpan kalimat yang sama persis dengan yang sedang diketik: tidak ada lagi yang belum disimpan.
        await tester.enterText(kotak, punyaLain);
        await tester.pumpAndSettle();
        adminLain(p.repo, punyaLain);
        await tester.pumpAndSettle();
        expect(find.text('Belum disimpan'), findsNothing);
        await tester.tap(dalamDialog(find.byTooltip('Tutup')));
        await tester.pumpAndSettle();
        expect(find.byType(PanelDetailPendaftar), findsNothing);
      });

      testWidgets('admin lain menyimpan sesaat sesudah simpananku: yang tersimpan sekarang tidak disembunyikan', (tester) async {
        // Dengan jeda, tulisan sendiri sempat tampil dulu; tanpa jeda, layar langsung menerima tulisan admin lain.
        for (final jeda in const [Duration(milliseconds: 150), Duration.zero]) {
          final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: [buatPeserta('p1', catatan: 'Lengkapi berkas.')]), tinggi: 1400);
          p.repo.selamaMenulisCatatanAdmin = (teks) async {
            adminLain(p.repo, teks);
            await Future<void>.delayed(jeda);
            adminLain(p.repo, punyaLain);
            await Future<void>.delayed(const Duration(milliseconds: 150));
          };
          await bukaDetail(tester, 'p1');
          await tester.enterText(kotak, ketikan);
          await tester.pumpAndSettle();
          await ketukDi(tester, find.text('Simpan catatan'));
          expect(p.repo.catatanAdminDitulis.single.teks, ketikan);
          if (jeda > Duration.zero) {
            expect(kolom(tester).controller!.text, punyaLain);
            expect(find.text('Belum disimpan'), findsNothing);
          } else {
            expect(kolom(tester).controller!.text, ketikan);
            expect(find.text(spanduk), findsOneWidget);
            expect(find.text('Belum disimpan'), findsOneWidget);
          }
        }
      });

      testWidgets('catatan internal punya penjaga yang sama', (tester) async {
        final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
        programPutuskan(p.fungsi);
        await bukaDetail(tester, 'p1');
        await tester.enterText(find.widgetWithText(TextField, 'Catatan internal'), 'Ramah.');
        await tester.pumpAndSettle();
        p.repo.isiCatatanInternal(pid, 'p1', CatatanInternal(uid: 'p1', teks: punyaLain));
        await tester.pumpAndSettle();
        expect(find.text(spanduk), findsOneWidget);
        expect(aktif(tester, 'Simpan catatan internal'), isFalse);
        await ketukDi(tester, find.text('Tolak'));
        await tester.tap(dalamAlert(find.text('Tolak')));
        await tester.pumpAndSettle();
        expect(find.text('Admin lain baru saja mengubah "Catatan internal". Pilih dulu tulisan mana yang dipakai.'), findsOneWidget);
        expect(p.repo.catatanInternalDitulis, isEmpty);
        expect(p.fungsi.panggilan, isEmpty);
      });

      testWidgets('spanduk dan tiga tombolnya muat di 360x640 skala 2', (tester) async {
        await bentrok(tester, lebar: 360, tinggi: 640, skala: 2.0);
        for (final t in ['Pakai yang terbaru', 'Tetap pakai isianku', 'Gabungkan']) {
          await tester.ensureVisible(tombol(t));
          await tester.pumpAndSettle();
          expect(tester.getSize(tombol(t)).height, greaterThanOrEqualTo(48), reason: t);
        }
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('galat memuat catatan internal punya tombol coba lagi', (tester) async {
      await pasang(
        tester,
        _widget,
        tinggi: 1400,
        siapkan: (r) {
          isiDasar(daftar: [buatPeserta('p1')])(r);
          r.gagal(KunciRepo.catatanInternal(pid, 'p1'), const GalatBimbel(kode: 'unavailable', pesan: 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'));
        },
      );
      await bukaDetail(tester, 'p1');
      expect(find.textContaining('Catatan internal belum bisa dimuat'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  // Dari detail akun di menu Pengguna. Dulu yang terbuka selalu tab Peserta, jadi tentor dan yang ditolak harus dicari lagi.
  group('satu pendaftar dibuka lewat alamat (A-213)', () {
    final tab = {for (final r in PeranProgram.values) r: find.byKey(ValueKey('tab-peran-${r.nilai}'))};
    final panel = find.byType(PanelDetailPendaftar);
    bool terpilih(WidgetTester tester, PeranProgram r) => tester.widget<ChoiceChip>(tab[r]!).selected;

    /// Editor yang dibuka di `bagian` [bagian]. [ditolak]: pendaftar yang ditolak, yang dibaca terpisah dari daftar utama.
    Future<(FakeRepoBimbel, GoRouter)> buka(WidgetTester tester, String? bagian, {void Function(FakeRepoBimbel)? siapkan, String id = pid, List<PendaftarProgram> ditolak = const []}) async {
      final repo = FakeRepoBimbel();
      (siapkan ?? isiDasar())(repo);
      final pembaca = PembacaDitolakPalsu(PenjagaPendengar()..akunMasuk = true)..isi(id, ditolak);
      addTearDown(pembaca.tutup);
      for (final d in ditolak) {
        repo.isiCatatanInternal(id, d.uid, null);
      }
      final router = await pasangAdmin(
        tester,
        repo: repo,
        fungsi: fungsiEditor(),
        lokasi: Rute.adminProgramEditor(id, langkah: 'pendaftar', bagian: bagian),
        lebar: 1280,
        tinggi: 1400,
        tambahan: [pembacaPendaftarDitolakProvider.overrideWithValue(pembaca)],
      );
      return (repo, router);
    }

    testWidgets('tab perannya dan panelnya terbuka, sekali saja', (tester) async {
      final (repo, _) = await buka(tester, 'tentor/t1');
      expect(terpilih(tester, PeranProgram.tentor), isTrue);
      expect(panel, findsOneWidget);
      expect(dalamDialog(find.text('Budi Contoh')), findsWidgets);
      await tester.tap(dalamDialog(find.byTooltip('Tutup')));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      // Daftarnya berubah (admin lain menerima seseorang): panelnya tidak muncul lagi.
      repo.isiPendaftarProgram(pid, [...dasar(), buatPeserta('p9', nama: 'Baru Mendaftar', menit: 9)]);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(terpilih(tester, PeranProgram.tentor), isTrue);
      expect(baris('t1'), findsOneWidget);
    });

    testWidgets('data pendaftar datang belakangan: panelnya menunggu', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram(pid, programBimbel());
      await pasangAdmin(tester, repo: repo, fungsi: fungsiEditor(), lokasi: Rute.adminProgramEditor(pid, langkah: 'pendaftar', bagian: 'fasilitator/f1'), lebar: 1280, tinggi: 1400, tunggu: false);
      expect(panel, findsNothing);
      isiDasar()(repo);
      await tester.pumpAndSettle();
      expect(terpilih(tester, PeranProgram.fasilitator), isTrue);
      expect(dalamDialog(find.text('Dewi Fasil')), findsWidgets);
    });

    testWidgets('yang ditolak: panelnya terbuka walau tidak ada di daftar yang tampil', (tester) async {
      await buka(tester, 'peserta/p7', ditolak: [buatPeserta('p7', nama: 'Gita Ditolak', menit: 7, status: 'ditolak')]);
      expect(baris('p7'), findsNothing);
      expect(panel, findsOneWidget);
      expect(dalamDialog(find.text('Gita Ditolak')), findsWidgets);
    });

    testWidgets('alamat berganti orang di langkah yang sama: tab dan panel orang itu', (tester) async {
      final (_, router) = await buka(tester, null);
      expect(terpilih(tester, PeranProgram.peserta), isTrue);
      expect(panel, findsNothing);
      router.go(Rute.adminProgramEditor(pid, langkah: 'pendaftar', bagian: 'fasilitator/f1'));
      await tester.pumpAndSettle();
      expect(terpilih(tester, PeranProgram.fasilitator), isTrue);
      expect(dalamDialog(find.text('Dewi Fasil')), findsWidgets);
    });

    testWidgets('seminar: panelnya terbuka tanpa tab peran', (tester) async {
      final d = buatPeserta('s1', nama: 'Sari Seminar', programId: idSeminar, jenis: 'seminar');
      await buka(tester, 'peserta/s1', siapkan: isiSeminar([d]), id: idSeminar);
      expect(tab[PeranProgram.peserta], findsNothing);
      expect(dalamDialog(find.text('Sari Seminar')), findsWidgets);
    });

    testWidgets('sudah dihapus: panel mengatakannya; peran yang tidak dikenal diabaikan', (tester) async {
      await buka(tester, 'peserta/hilang');
      expect(find.text('Pendaftar tidak ditemukan. Mungkin datanya sudah dihapus.'), findsOneWidget);
      await buka(tester, 'panitia/t1');
      expect(panel, findsNothing);
      expect(terpilih(tester, PeranProgram.peserta), isTrue);
    });

    testWidgets('Muat ulang di editor tidak membuka panelnya lagi', (tester) async {
      final (repo, _) = await buka(tester, 'tentor/t1');
      await tester.tap(dalamDialog(find.byTooltip('Tutup')));
      await tester.pumpAndSettle();
      repo.isiProgram(pid, programUbah(timpa: {'judul': 'Diubah admin lain', 'diperbarui': Timestamp.fromDate(DateTime.utc(2027, 1, 9)), 'diperbaruiOleh': 'admin-lain'}));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Muat ulang'));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    });
  });

  group('keputusan tunggal', () {
    testWidgets('terima peserta ke kelas yang dipilih', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, dalamDialog(find.byType(DropdownButtonFormField<String?>)));
      await tester.tap(find.text('Kelas B').last);
      await tester.pumpAndSettle();
      await ketukDi(tester, find.text('Terima'));
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p1', 'status': 'diterima', 'kelas': 'B', 'dasar': {'status': 'menunggu'}},
      ]));
      expect(find.text('Terima: Siti Aminah berhasil.'), findsOneWidget);
    });

    testWidgets('terima tanpa memilih kelas tidak mengirim kunci kelas', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, find.text('Terima'));
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p1', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
      ]));
    });

    testWidgets('tolak meminta konfirmasi lalu mengirim status ditolak', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, find.text('Tolak'));
      expect(find.text('Tolak Siti Aminah?'), findsOneWidget);
      expect(isiAlert(tester), allOf(contains('Siti Aminah akan ditandai tidak diterima.'), contains(petunjukTolak)));
      expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar), isEmpty);
      await tester.tap(dalamAlert(find.text('Batal')));
      await tester.pumpAndSettle();
      expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar), isEmpty);

      await ketukDi(tester, find.text('Tolak'));
      await tester.tap(dalamAlert(find.text('Tolak')));
      await tester.pumpAndSettle();
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p1', 'status': 'ditolak', 'dasar': {'status': 'menunggu'}},
      ]));
      expect(p.fungsi.kunciPanggilan, ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarPutuskan}'], reason: 'satu putusan saja; tidak ada hapus atau callable lain');
      expect(find.text('Siti Aminah ditandai tidak diterima. Untuk melihatnya lagi, pilih filter Status "Tidak diterima".'), findsOneWidget);
    });

    testWidgets('tolak yang sudah diterima: akibatnya dan cara melihatnya lagi disebut, juga sesudah tersimpan (A-212)', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi, peringatan: {'p2': 'Dikeluarkan dari slot A_pu.'});
      await bukaDetail(tester, 'p2');
      await ketukDi(tester, find.text('Tolak'));
      expect(isiAlert(tester), allOf(contains('Rudi Hartono akan dikeluarkan dari kelas dan peringkat'), contains(petunjukTolak)));
      await tester.tap(dalamAlert(find.text('Tolak')));
      await tester.pumpAndSettle();
      expect(
        find.text('Rudi Hartono ditandai tidak diterima. Untuk melihatnya lagi, pilih filter Status "Tidak diterima". Catatan: Dikeluarkan dari PU kelas A.'),
        findsOneWidget,
      );
    });

    testWidgets('kembalikan yang diterima ke menunggu mengosongkan kelas', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p2');
      await ketukDi(tester, find.text('Kembalikan ke menunggu'));
      expect(find.text('Kembalikan ke menunggu?'), findsOneWidget);
      await tester.tap(dalamAlert(find.text('Kembalikan')));
      await tester.pumpAndSettle();
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p2', 'status': 'menunggu', 'kelas': null, 'dasar': {'status': 'diterima'}},
      ]));
    });

    testWidgets('ubah kelas peserta yang sudah diterima', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p2');
      ButtonStyleButton simpan() => tester.widget<ButtonStyleButton>(tombol('Simpan kelas'));
      // Diukur dari pilihan kelasnya, karena isi dialog ikut tergulir saat diketuk.
      double jarak() => tester.getTopLeft(tombol('Kembalikan ke menunggu')).dy - tester.getTopLeft(dalamDialog(find.byType(DropdownButtonFormField<String?>))).dy;
      final semula = jarak();
      expect(simpan().onPressed, isNull, reason: 'kelasnya belum diganti');
      await ketukDi(tester, dalamDialog(find.byType(DropdownButtonFormField<String?>)));
      await tester.tap(find.text('Kelas B').last);
      await tester.pumpAndSettle();
      expect(simpan().onPressed, isNotNull);
      expect(jarak(), semula, reason: 'tombol di bawahnya tidak bergeser');
      await ketukDi(tester, find.text('Simpan kelas'));
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p2', 'status': 'diterima', 'kelas': 'B', 'dasar': {'status': 'diterima'}},
      ]));
      // Penerimaannya sudah lama; yang baru saja terjadi hanya kelasnya yang berganti (A7-u03).
      expect(find.text('Kelas Rudi Hartono diubah ke B.'), findsOneWidget);
      expect(find.textContaining('Terima:'), findsNothing);
    });

    testWidgets('pembaca layar: letak tombol sama dengan gambarnya sesudah kelas dipilih dan sesudah disimpan (A8-u01)', (tester) async {
      final semantik = tester.ensureSemantics();
      final p = await pasang(tester, _widget, siapkan: isiDasar(), lebar: 1440, tinggi: 900);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p2');
      void cocok(String saat) {
        for (final teks in ['Simpan kelas', 'Kembalikan ke menunggu']) {
          final simpul = tester.getSemantics(tombol(teks));
          var letak = simpul.rect;
          for (SemanticsNode? s = simpul; s != null; s = s.parent) {
            if (s.transform case final t?) letak = MatrixUtils.transformRect(t, letak);
          }
          final rasio = tester.view.devicePixelRatio;
          final gambar = tester.getRect(tombol(teks));
          expect(letak.center.dx / rasio, moreOrLessEquals(gambar.center.dx, epsilon: 1), reason: '$teks, $saat');
          expect(letak.center.dy / rasio, moreOrLessEquals(gambar.center.dy, epsilon: 1), reason: '$teks, $saat');
        }
      }

      // Flutter bisa membiarkan letak semantik yang lama, juga beberapa detik kemudian, bila tombol di dialog bergeser selagi menu
      // pilihannya menutup.
      await ketukDi(tester, dalamDialog(find.byType(DropdownButtonFormField<String?>)));
      await tester.tap(find.text('Kelas B').last);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      cocok('sesudah kelas dipilih');
      await ketukDi(tester, find.text('Simpan kelas'));
      expect(find.text('Kelas Rudi Hartono diubah ke B.'), findsOneWidget);
      cocok('sesudah disimpan');
      semantik.dispose();
    });

    testWidgets('kelas peserta yang sudah diterima dikosongkan (A7-u03)', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p2');
      await ketukDi(tester, dalamDialog(find.byType(DropdownButtonFormField<String?>)));
      await tester.tap(find.text('Belum dibagi').last);
      await tester.pumpAndSettle();
      await ketukDi(tester, find.text('Simpan kelas'));
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p2', 'status': 'diterima', 'kelas': null, 'dasar': {'status': 'diterima'}},
      ]));
      expect(find.text('Rudi Hartono sekarang belum dibagi kelas.'), findsOneWidget);
    });

    testWidgets('catatan server sesudah keputusan menyebut mapel dan kelas, bukan id slot', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi, peringatan: {'p2': 'Dikeluarkan dari slot A_pu, B_pu.'});
      await bukaDetail(tester, 'p2');
      await ketukDi(tester, find.text('Kembalikan ke menunggu'));
      await tester.tap(dalamAlert(find.text('Kembalikan')));
      await tester.pumpAndSettle();
      expect(find.textContaining('berhasil. Catatan: Dikeluarkan dari PU kelas A, PU kelas B.'), findsOneWidget);
    });

    testWidgets('galat satu orang dari server tampil di panel', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi, gagal: {'p1': 'Kuota penuh; naikkan kuota dulu.'});
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, find.text('Terima'));
      expect(find.text('Kuota penuh; naikkan kuota dulu.'), findsOneWidget);
      expect(find.text('Terima: Siti Aminah berhasil.'), findsNothing);
    });

    testWidgets('galat panggilan ditampilkan dan tombol aktif lagi', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      p.fungsi.aturGalat(Kontrak.callableKelolaPendaftar, const GalatBimbel(kode: 'unavailable', pesan: 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'), aksi: Kontrak.aksiKelolaPendaftarPutuskan);
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, find.text('Terima'));
      expect(find.text('Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Terima')).onPressed, isNotNull);
    });

    testWidgets('tombol dinonaktifkan selama proses', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      final tahan = p.fungsi.tahan(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarPutuskan);
      await bukaDetail(tester, 'p1');
      await tester.ensureVisible(find.text('Terima'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terima'));
      await tester.pump();
      expect(find.text('Memproses'), findsWidgets);
      expect(tester.widget<ButtonStyleButton>(tombol('Terima')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(tombol('Tolak')).onPressed, isNull);
      tahan.complete({
        'hasil': [
          {'uid': 'p1', 'ok': true},
        ],
      });
      await tester.pumpAndSettle();
      expect(find.text('Memproses'), findsNothing);
    });

    testWidgets('Terima & berikutnya maju ke pendaftar menunggu berikutnya', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, find.text('Terima & berikutnya'));
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p1', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
      ]));
      // p2 sudah diterima, jadi p3 yang berikutnya.
      expect(dalamDialog(find.text('Dewi Lestari')), findsWidgets);
      expect(dalamDialog(find.text('Siti Aminah')), findsNothing);
    });

    testWidgets('Terima & berikutnya tanpa pendaftar menunggu lain memberi tahu', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: [buatPeserta('p1')]), tinggi: 1400);
      programPutuskan(p.fungsi);
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, find.text('Terima & berikutnya'));
      expect(find.textContaining('Tidak ada pendaftar menunggu lainnya.'), findsOneWidget);
      expect(dalamDialog(find.text('Siti Aminah')), findsWidgets);
    });

    testWidgets('hapus pendaftar meminta ketikan HAPUS lalu memanggil hapusPendaftar', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'dihapus': true}, aksi: Kontrak.aksiKelolaPendaftarHapus);
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, find.text('Hapus pendaftar'));
      expect(find.text('Hapus data Siti Aminah?'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Hapus data')).onPressed, isNull);
      await tester.enterText(dalamAlert(find.byType(TextField)), 'HAPUS');
      await tester.pumpAndSettle();
      await tester.tap(tombol('Hapus data'));
      await tester.pumpAndSettle();
      expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarHapus).single.data, {
        'aksi': Kontrak.aksiKelolaPendaftarHapus,
        'programId': pid,
        'uid': 'p1',
      });
      expect(p.fungsi.kunciPanggilan, ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarHapus}'], reason: 'hanya hapus pendaftar itu; tidak ada putusan, hapus program, atau callable lain');
      expect(find.byType(PanelDetailPendaftar), findsNothing);
      expect(find.text('Data Siti Aminah dihapus.'), findsOneWidget);
    });

    testWidgets('hapus tentor menyebut soal bank yang ikut terhapus; peserta dan fasilitator tidak (A-212)', (tester) async {
      await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      for (final (peran, uid) in [('peserta', 'p1'), ('tentor', 't1'), ('fasilitator', 'f1')]) {
        await ketukDi(tester, find.byKey(ValueKey('tab-peran-$peran')));
        await bukaDetail(tester, uid);
        await ketukDi(tester, find.text('Hapus pendaftar'));
        final isi = isiAlert(tester);
        expect(isi.contains('Soalnya di bank soal yang masih draf atau perlu revisi ikut terhapus. Soal yang sudah diajukan atau disetujui dan materinya tetap ada tanpa namanya.'), peran == 'tentor', reason: peran);
        expect(isi, contains('Ini tidak bisa dibatalkan.'));
        await tester.tap(dalamAlert(find.text('Batal')));
        await tester.pumpAndSettle();
        await tester.tap(dalamDialog(find.byTooltip('Tutup')));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('galat hapus ditampilkan dan panel tetap terbuka', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      p.fungsi.aturGalat(Kontrak.callableKelolaPendaftar, const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'), aksi: Kontrak.aksiKelolaPendaftarHapus);
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, find.text('Hapus pendaftar'));
      await tester.enterText(dalamAlert(find.byType(TextField)), 'HAPUS');
      await tester.pumpAndSettle();
      await tester.tap(tombol('Hapus data'));
      await tester.pumpAndSettle();
      expect(find.byType(PanelDetailPendaftar), findsOneWidget);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(p.fungsi.kunciPanggilan, ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarHapus}'], reason: 'satu percobaan hapus, tanpa pengulangan otomatis');
    });
  });

  group('aksi massal', () {
    testWidgets('terima beberapa baris: payload benar dan ringkasan hasil', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await ketukDi(tester, pilih('p1'));
      await ketukDi(tester, pilih('p3'));
      expect(find.text('2 dipilih'), findsOneWidget);
      await ketukDi(tester, find.descendant(of: find.byKey(const ValueKey('batang-massal')), matching: find.text('Terima')));
      expect(find.text('Terima 2 pendaftar?'), findsOneWidget);
      expect(isiAlert(tester), contains('Mereka akan menjadi anggota program dan melihat statusnya saat membuka portal (portal tidak mengirim email).'));
      expect(isiAlert(tester), isNot(contains('dilewati')), reason: 'semua yang dipilih diproses');
      expect(isiAlert(tester), isNot(contains('Kuota')), reason: 'tidak ada yang sebelumnya ditolak');
      await tester.tap(dalamAlert(find.text('Terima')));
      await tester.pumpAndSettle();
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p1', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
        {'uid': 'p3', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
      ]));
      expect(p.fungsi.kunciPanggilan, ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarPutuskan}'], reason: 'terima massal = satu panggilan putuskan; tidak ada bagi kelas, hapus, atau callable lain');
      expect(find.textContaining('Terima: 2 pendaftar berhasil diproses.'), findsWidgets);
      expect(find.text('2 dipilih'), findsNothing);
    });

    testWidgets('status yang dikirim adalah yang tampil saat dialog dibuka, walau admin lain mengubahnya selagi dialog terbuka (A-212)', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi, gagal: {'p3': 'Status orang ini baru diubah admin lain menjadi tidak diterima. Periksa lagi, lalu ulangi.'});
      await ketukDi(tester, pilih('p1'));
      await ketukDi(tester, pilih('p3'));
      await ketukDi(tester, find.descendant(of: find.byKey(const ValueKey('batang-massal')), matching: find.text('Terima')));
      // Admin lain menolak p3: ia keluar dari daftar aktif selagi dialog masih terbuka.
      p.repo.isiPendaftarProgram(pid, [for (final d in dasar()) if (d.uid != 'p3') d]);
      await tester.pumpAndSettle();
      await tester.tap(dalamAlert(find.text('Terima')));
      await tester.pumpAndSettle();
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p1', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
        {'uid': 'p3', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
      ]));
      final banner = find.byKey(const ValueKey('hasil-massal'));
      expect(find.descendant(of: banner, matching: find.textContaining('Dewi Lestari: Status orang ini baru diubah admin lain menjadi tidak diterima.')), findsOneWidget);
    });

    testWidgets('pesan hasil ditutup begitu pendaftar berikutnya dicentang, supaya bilah aksinya tidak tertutup', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), lebar: 390, tinggi: 844);
      programPutuskan(p.fungsi);
      final bilah = find.byKey(const ValueKey('batang-massal'));
      await tester.scrollUntilVisible(pilih('p1'), 300, scrollable: find.byType(Scrollable).first);
      await ketukDi(tester, pilih('p1'));
      await ketukDi(tester, find.descendant(of: bilah, matching: find.text('Terima')));
      await tester.tap(dalamAlert(find.text('Terima')));
      await tester.pumpAndSettle();
      expect(bilah, findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      await ketukDi(tester, pilih('p3'));
      expect(find.descendant(of: bilah, matching: find.text('Terima')).hitTestable(), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing, reason: 'pesannya di dasar layar, tepat di atas bilah yang baru muncul');
    });

    testWidgets('galat satu baris tidak membatalkan yang lain dan baris gagal tetap terpilih', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi, gagal: {'p3': 'Orang ini sudah terdaftar di program lain.'}, peringatan: {'p1': 'Dikeluarkan dari slot A_pu.'});
      await ketukDi(tester, pilih('p1'));
      await ketukDi(tester, pilih('p3'));
      await ketukDi(tester, find.descendant(of: find.byKey(const ValueKey('batang-massal')), matching: find.text('Terima')));
      await tester.tap(dalamAlert(find.text('Terima')));
      await tester.pumpAndSettle();
      final banner = find.byKey(const ValueKey('hasil-massal'));
      expect(find.descendant(of: banner, matching: find.textContaining('Terima: 1 berhasil, 1 gagal.')), findsOneWidget);
      expect(find.descendant(of: banner, matching: find.textContaining('Dewi Lestari: Orang ini sudah terdaftar di program lain.')), findsOneWidget);
      expect(find.descendant(of: banner, matching: find.textContaining('Catatan untuk Siti Aminah: Dikeluarkan dari PU kelas A.')), findsOneWidget);
      expect(find.text('1 dipilih'), findsOneWidget);
    });

    testWidgets('tolak beberapa baris meminta konfirmasi dan melewati yang sudah ditolak', (tester) async {
      final daftar = [buatPeserta('p1', menit: 0), buatPeserta('p2', menit: 1, status: 'diterima', kelas: 'A', nama: 'Rudi Hartono'), buatPeserta('p9', menit: 2, status: 'ditolak', nama: 'Tono')];
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      programPutuskan(p.fungsi);
      await ketukDi(tester, find.byKey(const ValueKey('pilih-semua')));
      expect(find.text('3 dipilih'), findsOneWidget);
      await ketukDi(tester, find.descendant(of: find.byKey(const ValueKey('batang-massal')), matching: find.text('Tolak')));
      expect(find.text('Tolak 2 pendaftar?'), findsOneWidget);
      expect(
        isiAlert(tester),
        allOf(
          contains('1 dari 3 yang dipilih sudah ditolak dan dilewati.'),
          contains('1 di antaranya sudah diterima dan akan dikeluarkan dari kelas, peringkat, atau slot penempatan: Rudi Hartono.'),
          contains(petunjukTolak),
        ),
      );
      await tester.tap(dalamAlert(find.text('Tolak')));
      await tester.pumpAndSettle();
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p1', 'status': 'ditolak', 'dasar': {'status': 'menunggu'}},
        {'uid': 'p2', 'status': 'ditolak', 'dasar': {'status': 'diterima'}},
      ]));
      expect(p.fungsi.kunciPanggilan, ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarPutuskan}'], reason: 'tolak massal = satu panggilan putuskan saja');
    });

    testWidgets('tentukan kelas hanya untuk peserta diterima', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi);
      await ketukDi(tester, pilih('p1'));
      await ketukDi(tester, find.text('Tentukan kelas'));
      expect(find.text('Kelas hanya bisa ditentukan untuk peserta yang sudah diterima.'), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar), isEmpty);

      await ketukDi(tester, pilih('p2'));
      await ketukDi(tester, find.text('Tentukan kelas'));
      expect(find.text('Tentukan kelas untuk 1 peserta'), findsOneWidget);
      expect(find.text('1 pilihan lain dilewati karena belum diterima.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('kelas-massal-B')));
      await tester.pumpAndSettle();
      expect(find.text('Pindahkan 1 peserta ke Kelas B?'), findsOneWidget);
      expect(isiAlert(tester), contains('1 dari Kelas A akan pindah ke Kelas B.'));
      expect(isiAlert(tester), isNot(contains('belum punya kelas')), reason: 'semua yang dikirim memang pindah');
      await tester.tap(dalamAlert(find.text('Pindahkan')));
      await tester.pumpAndSettle();
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p2', 'status': 'diterima', 'kelas': 'B', 'dasar': {'status': 'diterima'}},
      ]));
    });

    testWidgets('tentukan kelas: isi tiap kelas tampil, yang pindah dikonfirmasi, yang sudah di sana tidak dikirim (A-212)', (tester) async {
      final daftar = [
        buatPeserta('k1', nama: 'Ani', menit: 0, status: 'diterima', kelas: 'A'),
        buatPeserta('k2', nama: 'Budi', menit: 1, status: 'diterima', kelas: 'A'),
        buatPeserta('k3', nama: 'Citra', menit: 2, status: 'diterima', kelas: 'B'),
        buatPeserta('k4', nama: 'Dodi', menit: 3, status: 'diterima'),
      ];
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      programPutuskan(p.fungsi);
      await ketukDi(tester, find.byKey(const ValueKey('pilih-semua')));
      await ketukDi(tester, diBilah('Tentukan kelas'));
      expect(find.text('Tentukan kelas untuk 4 peserta'), findsOneWidget);
      expect(find.text('3 di antaranya sudah punya kelas. Memilih kelas lain akan memindahkannya.'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('kelas-massal-A')), matching: find.text('Kelas A · 2 peserta')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('kelas-massal-B')), matching: find.text('Kelas B · 1 peserta')), findsOneWidget);
      expect(tester.widget(find.byKey(const ValueKey('kelas-massal-A'))), isA<OutlinedButton>());

      await tester.tap(find.byKey(const ValueKey('kelas-massal-B')));
      await tester.pumpAndSettle();
      expect(find.text('Pindahkan 2 peserta ke Kelas B?'), findsOneWidget);
      expect(
        isiAlert(tester),
        allOf(
          contains('2 dari Kelas A akan pindah ke Kelas B. Pembagian kelas sebelumnya tidak bisa dikembalikan otomatis.'),
          contains('1 peserta yang belum punya kelas ikut masuk ke Kelas B.'),
          contains('Untuk mengisi yang belum punya kelas saja, tekan Batal lalu pakai filter Kelas: Belum dibagi.'),
        ),
      );
      await tester.tap(dalamAlert(find.text('Batal')));
      await tester.pumpAndSettle();
      expect(p.fungsi.panggilan, isEmpty, reason: 'dibatalkan');
      expect(find.text('4 dipilih'), findsOneWidget, reason: 'pilihannya tetap');

      await ketukDi(tester, diBilah('Tentukan kelas'));
      await tester.tap(find.byKey(const ValueKey('kelas-massal-B')));
      await tester.pumpAndSettle();
      await tester.tap(dalamAlert(find.text('Pindahkan')));
      await tester.pumpAndSettle();
      final data = putusan(p.fungsi).data;
      expect({for (final k in data['keputusan'] as List) (k as Map)['uid']}, {'k1', 'k2', 'k4'}, reason: 'k3 sudah di Kelas B');
      expect((data['keputusan'] as List).every((k) => (k as Map)['kelas'] == 'B' && (k['dasar'] as Map)['status'] == 'diterima'), isTrue);
    });

    testWidgets('tentukan kelas: yang belum punya kelas langsung dikirim, dan semua yang sudah di sana tidak memanggil server (A-212)', (tester) async {
      final daftar = [
        buatPeserta('k1', nama: 'Ani', menit: 0, status: 'diterima'),
        // Kelas C sudah dibuang dari program: dianggap belum punya kelas.
        buatPeserta('k2', nama: 'Budi', menit: 1, status: 'diterima', kelas: 'C'),
        buatPeserta('k3', nama: 'Citra', menit: 2, status: 'diterima', kelas: 'B'),
      ];
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      programPutuskan(p.fungsi);
      await ketukDi(tester, pilih('k3'));
      await ketukDi(tester, diBilah('Tentukan kelas'));
      await tester.tap(find.byKey(const ValueKey('kelas-massal-B')));
      await tester.pumpAndSettle();
      expect(find.text('Semua peserta yang dipilih sudah di Kelas B.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(p.fungsi.panggilan, isEmpty);

      await ketukDi(tester, pilih('k3'));
      await ketukDi(tester, pilih('k1'));
      await ketukDi(tester, pilih('k2'));
      await ketukDi(tester, diBilah('Tentukan kelas'));
      expect(find.textContaining('sudah punya kelas'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('kelas-massal-A')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing, reason: 'tidak ada yang dipindahkan');
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'k1', 'status': 'diterima', 'kelas': 'A', 'dasar': {'status': 'diterima'}},
        {'uid': 'k2', 'status': 'diterima', 'kelas': 'A', 'dasar': {'status': 'diterima'}},
      ]));
    });

    testWidgets('tentukan kelas: yang diberi kelas oleh admin lain selagi dialognya terbuka dikonfirmasi dulu (A-213)', (tester) async {
      PendaftarProgram orang(String uid, String nama, {String status = 'diterima', String? kelas}) => buatPeserta(uid, nama: nama, status: status, kelas: kelas);
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: [orang('k1', 'Ani'), orang('k2', 'Budi'), orang('k3', 'Citra')]), tinggi: 1400);
      programPutuskan(p.fungsi);
      await ketukDi(tester, find.byKey(const ValueKey('pilih-semua')));
      await ketukDi(tester, diBilah('Tentukan kelas'));
      expect(find.textContaining('sudah punya kelas'), findsNothing);
      // Admin lain menekan Bagi kelas otomatis, lalu mengembalikan Citra ke menunggu.
      p.repo.isiPendaftarProgram(pid, [orang('k1', 'Ani', kelas: 'A'), orang('k2', 'Budi', kelas: 'B'), orang('k3', 'Citra', status: 'menunggu')]);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('kelas-massal-A')));
      await tester.pumpAndSettle();
      expect(find.text('Pindahkan 1 peserta ke Kelas A?'), findsOneWidget);
      expect(isiAlert(tester), contains('1 dari Kelas B akan pindah ke Kelas A.'));
      await tester.tap(dalamAlert(find.text('Pindahkan')));
      await tester.pumpAndSettle();
      // Status yang dikirim tetap yang dilihat saat dialognya dibuka, jadi server menolak Citra sendiri.
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'k2', 'status': 'diterima', 'kelas': 'A', 'dasar': {'status': 'diterima'}},
        {'uid': 'k3', 'status': 'diterima', 'kelas': 'A', 'dasar': {'status': 'diterima'}},
      ]));
    });

    for (final (lebar, tinggi, skala) in const [(390.0, 844.0, 1.0), (360.0, 640.0, 2.0)]) {
      testWidgets('dialog massal muat di ${lebar.toInt()}x${tinggi.toInt()} skala $skala (A-212)', (tester) async {
        final daftar = [
          for (var i = 0; i < 7; i++) buatPeserta('k$i', nama: 'Peserta Bernama Cukup Panjang $i', menit: i, status: 'diterima', kelas: i.isEven ? 'A' : 'B'),
          buatPeserta('k7', nama: 'Belum Berkelas', menit: 7, status: 'diterima'),
        ];
        await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), lebar: lebar, tinggi: tinggi, skala: skala);
        await gulirKe(tester, find.byKey(const ValueKey('pilih-semua')));
        await tester.tap(find.byKey(const ValueKey('pilih-semua')));
        await tester.pumpAndSettle();
        await ketukDi(tester, diBilah('Tentukan kelas'));
        expect(tester.takeException(), isNull);
        final tombolB = find.byKey(const ValueKey('kelas-massal-B'));
        expect(tester.getSize(tombolB).height, greaterThanOrEqualTo(48));
        await tester.ensureVisible(tombolB);
        await tester.pumpAndSettle();
        await tester.tap(tombolB);
        await tester.pumpAndSettle();
        expect(find.text('Pindahkan 4 peserta ke Kelas B?'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(dalamAlert(find.text('Batal')));
        await tester.pumpAndSettle();
        await ketukDi(tester, diBilah('Tolak'));
        expect(isiAlert(tester), contains('dan 3 lainnya'));
        expect(tester.takeException(), isNull);
        await tester.tap(dalamAlert(find.text('Batal')));
        await tester.pumpAndSettle();
      });
    }

    testWidgets('terima menyebut yang dilewati dan kuota untuk yang sebelumnya ditolak (A-212)', (tester) async {
      final daftar = [buatPeserta('p1', menit: 0), buatPeserta('p2', menit: 1, status: 'diterima', kelas: 'A', nama: 'Rudi Hartono'), buatPeserta('p9', menit: 2, status: 'ditolak', nama: 'Tono')];
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      programPutuskan(p.fungsi);
      await ketukDi(tester, find.byKey(const ValueKey('pilih-semua')));
      await ketukDi(tester, diBilah('Terima'));
      expect(find.text('Terima 2 pendaftar?'), findsOneWidget);
      expect(
        isiAlert(tester),
        allOf(
          contains('1 dari 3 yang dipilih sudah diterima dan dilewati.'),
          contains('Kuota ikut diperiksa untuk 1 orang yang sebelumnya ditolak.'),
        ),
      );
      await tester.tap(dalamAlert(find.text('Terima')));
      await tester.pumpAndSettle();
      expect(putusan(p.fungsi).data, payloadPutuskan([
        {'uid': 'p1', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
        {'uid': 'p9', 'status': 'diterima', 'dasar': {'status': 'ditolak'}},
      ]));
    });

    testWidgets('tolak tujuh orang yang sudah diterima: lima nama lalu jumlah sisanya (A-212)', (tester) async {
      final daftar = [for (final (i, nama) in ['Ani', 'Budi', 'Citra', 'Dodi', 'Eka', 'Fani', 'Gita'].indexed) buatPeserta('n$i', nama: nama, menit: i, status: 'diterima', kelas: 'A')];
      await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      await ketukDi(tester, find.byKey(const ValueKey('pilih-semua')));
      await ketukDi(tester, diBilah('Tolak'));
      expect(isiAlert(tester), contains('7 di antaranya sudah diterima dan akan dikeluarkan dari kelas, peringkat, atau slot penempatan: Ani, Budi, Citra, Dodi, Eka, dan 2 lainnya.'));
      expect(isiAlert(tester), isNot(contains('dilewati')));
      expect(isiAlert(tester), isNot(contains('tercatat hadir')));
    });

    testWidgets('bilah aksi massal menempel di bawah layar selama daftar panjang digulir', (tester) async {
      final daftar = [for (var i = 0; i < 40; i++) buatPeserta('x$i', nama: 'Peserta $i', menit: i)];
      await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), lebar: 390, tinggi: 844);
      final bilah = find.byKey(const ValueKey('batang-massal'));
      expect(bilah, findsNothing, reason: 'tanpa pilihan tidak ada bilah');
      await tester.scrollUntilVisible(pilih('x0'), 300, scrollable: find.byType(Scrollable).first);
      await ketukDi(tester, pilih('x0'));
      expect(find.descendant(of: bilah, matching: find.text('1 dipilih')), findsOneWidget);
      final bawah = tester.getBottomLeft(bilah).dy;
      expect(bawah, closeTo(844, 1), reason: 'di tepi bawah layar');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(bilah).dy, bawah, reason: 'tidak ikut tergulir');
      await tester.tap(find.descendant(of: bilah, matching: find.text('Kosongkan pilihan')));
      await tester.pumpAndSettle();
      expect(bilah, findsNothing);
    });

    testWidgets('pilih semua dibatasi 300 sekali proses', (tester) async {
      final daftar = [for (var i = 0; i < 301; i++) buatPeserta('x$i', nama: 'Peserta $i', menit: i % 50)];
      await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      await ketukDi(tester, find.byKey(const ValueKey('pilih-semua')));
      expect(find.text('300 dipilih'), findsOneWidget);
      expect(find.text('Batas sekali proses 300 pendaftar, jadi 1 yang tampil tidak ikut dipilih.'), findsOneWidget);
      await ketukDi(tester, find.text('Kosongkan pilihan'));
      expect(find.text('300 dipilih'), findsNothing);
    });

    testWidgets('mengganti filter mengosongkan pilihan, jadi pilih semua berikutnya mencentang semuanya (A-212)', (tester) async {
      final daftar = [
        for (var i = 0; i < 250; i++) buatPeserta('m$i', nama: 'Peserta M$i', menit: i % 50),
        for (var i = 0; i < 120; i++) buatPeserta('d$i', nama: 'Peserta D$i', status: 'diterima', kelas: 'A', menit: i % 50),
      ];
      await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      final bilah = find.byKey(const ValueKey('batang-massal'));
      final semua = find.byKey(const ValueKey('pilih-semua'));
      await pilihFilter(tester, 'saring-status', 'Menunggu');
      await ketukDi(tester, semua);
      expect(find.text('250 dipilih'), findsOneWidget);
      await pilihFilter(tester, 'saring-status', 'Diterima');
      expect(bilah, findsNothing);
      await ketukDi(tester, semua);
      expect(find.text('120 dipilih'), findsOneWidget);
      expect(find.textContaining('Batas sekali proses'), findsNothing);
      await pilihFilter(tester, 'saring-kelas', 'Kelas A');
      expect(bilah, findsNothing);
      await pilihFilter(tester, 'saring-status', 'Menunggu dan diterima');
      expect(bilah, findsNothing, reason: 'pilihan lama tidak muncul lagi');
    });

    testWidgets('spanduk hasil menulis "yang gagal tetap terpilih" hanya selama memang masih terpilih (A-212)', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      programPutuskan(p.fungsi, gagal: {'p3': 'Kuota sudah penuh.'});
      await ketukDi(tester, pilih('p1'));
      await ketukDi(tester, pilih('p3'));
      await ketukDi(tester, diBilah('Terima'));
      await tester.tap(dalamAlert(find.text('Terima')));
      await tester.pumpAndSettle();
      final tetap = find.text('Yang gagal tetap terpilih supaya bisa dicoba lagi.');
      expect(find.byKey(const ValueKey('hasil-massal')), findsOneWidget);
      expect(find.text('1 dipilih'), findsOneWidget);
      expect(tetap, findsOneWidget);
      await pilihFilter(tester, 'saring-status', 'Menunggu');
      expect(find.byKey(const ValueKey('batang-massal')), findsNothing);
      expect(find.byKey(const ValueKey('hasil-massal')), findsOneWidget, reason: 'hasilnya masih bisa dibaca');
      expect(tetap, findsNothing);
    });

    // Nama-nama hasil wawancara dicari satu per satu, lalu diterima sekaligus.
    group('pilihan bertahan selama mencari dan mengurutkan (A-213)', () {
      final bilah = find.byKey(const ValueKey('batang-massal'));
      final semua = find.byKey(const ValueKey('pilih-semua'));

      Future<void> cari(WidgetTester tester, String teks) async {
        await tester.enterText(find.widgetWithText(TextField, 'Cari nama, email, sekolah, atau kampus'), teks);
        await tester.pumpAndSettle();
      }

      bool tercentang(WidgetTester tester, String uid) => tester.widget<Checkbox>(find.descendant(of: pilih(uid), matching: find.byType(Checkbox))).value!;

      testWidgets('orang dari dua pencarian diproses bersama; yang tidak tampil disebut di bilah dan di dialognya', (tester) async {
        final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
        programPutuskan(p.fungsi);
        await ketukDi(tester, pilih('p1'));
        await pilihFilter(tester, 'saring-urutan', 'Nama A-Z');
        expect(find.text('1 dipilih'), findsOneWidget);
        await cari(tester, 'dewi');
        expect(find.text('1 dipilih, 1 tidak tampil'), findsOneWidget);
        await ketukDi(tester, pilih('p3'));
        expect(find.text('2 dipilih, 1 tidak tampil'), findsOneWidget);

        for (final (aksi, tutup) in [('Tolak', 'Batal'), ('Terima', 'Terima')]) {
          await ketukDi(tester, diBilah(aksi));
          expect(find.text('$aksi 2 pendaftar?'), findsOneWidget);
          expect(isiAlert(tester), contains('1 dari 2 yang dipilih tidak tampil di pencarian ini.'), reason: aksi);
          await tester.tap(dalamAlert(find.text(tutup)));
          await tester.pumpAndSettle();
        }
        expect(putusan(p.fungsi).data, payloadPutuskan([
          {'uid': 'p3', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
          {'uid': 'p1', 'status': 'diterima', 'dasar': {'status': 'menunggu'}},
        ]));
        expect(bilah, findsNothing);
      });

      testWidgets('mengosongkan pencarian mengembalikan daftarnya beserta centangnya', (tester) async {
        await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
        await cari(tester, 'dewi');
        await ketukDi(tester, pilih('p3'));
        await cari(tester, '');
        expect(find.text('1 dipilih'), findsOneWidget);
        expect([for (final u in ['p1', 'p3']) tercentang(tester, u)], [false, true]);
        await ketukDi(tester, diBilah('Terima'));
        expect(isiAlert(tester), isNot(contains('tidak tampil')));
      });

      testWidgets('Pilih semua yang tampil hanya menambah dan mengurangi yang tampil; Kosongkan pilihan mengosongkan semuanya', (tester) async {
        await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
        await ketukDi(tester, pilih('p1'));
        await cari(tester, 'dewi');
        await ketukDi(tester, semua);
        expect(find.text('2 dipilih, 1 tidak tampil'), findsOneWidget);
        await ketukDi(tester, semua);
        expect(find.text('1 dipilih, 1 tidak tampil'), findsOneWidget);
        await ketukDi(tester, find.text('Kosongkan pilihan'));
        expect(bilah, findsNothing);
        await cari(tester, '');
        expect(tercentang(tester, 'p1'), isFalse);
      });

      testWidgets('tentukan kelas menyebut yang tidak tampil juga', (tester) async {
        final daftar = [buatPeserta('k1', nama: 'Ani', status: 'diterima'), buatPeserta('k2', nama: 'Budi', status: 'diterima', menit: 1)];
        await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
        await ketukDi(tester, semua);
        await cari(tester, 'budi');
        await ketukDi(tester, diBilah('Tentukan kelas'));
        expect(find.text('Tentukan kelas untuk 2 peserta'), findsOneWidget);
        expect(dalamAlert(find.text('1 dari 2 yang dipilih tidak tampil di pencarian ini.')), findsOneWidget);
      });

      testWidgets('batas 300 dihitung bersama yang tidak tampil', (tester) async {
        final daftar = [
          for (var i = 0; i < 250; i++) buatPeserta('m$i', nama: 'Peserta $i', sekolah: 'SMA Satu', menit: i % 50),
          for (var i = 0; i < 120; i++) buatPeserta('d$i', nama: 'Peserta $i', sekolah: 'SMA Dua', menit: i % 50),
        ];
        await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
        await cari(tester, 'sma satu');
        await ketukDi(tester, semua);
        await cari(tester, 'sma dua');
        await ketukDi(tester, semua);
        expect(find.text('300 dipilih, 250 tidak tampil'), findsOneWidget);
        expect(find.text('Batas sekali proses 300 pendaftar, jadi 70 yang tampil tidak ikut dipilih.'), findsOneWidget);
      });
    });

    testWidgets('pilihan yang sudah keluar dari daftar tidak memakan batas 300 (A-212)', (tester) async {
      final daftar = [for (var i = 0; i < 301; i++) buatPeserta('x$i', nama: 'Peserta $i', menit: i % 50)];
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      await ketukDi(tester, find.byKey(const ValueKey('pilih-semua')));
      final urut = [for (final d in saringPendaftar(daftar, peran: PeranProgram.peserta)) d.uid];
      // Admin lain menolak tiga orang yang sedang tercentang: mereka keluar dari daftar aktif.
      p.repo.isiPendaftarProgram(pid, [for (final d in daftar) if (!urut.take(3).contains(d.uid)) d]);
      await tester.pumpAndSettle();
      expect(find.text('297 dipilih'), findsOneWidget);
      await tester.scrollUntilVisible(pilih(urut.last), 3000, maxScrolls: 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(pilih(urut.last));
      await tester.pumpAndSettle();
      expect(find.text('298 dipilih'), findsOneWidget);
      expect(find.text('Paling banyak 300 pendaftar sekali proses.'), findsNothing);
    });

    testWidgets('pilih satu per satu juga dibatasi 300', (tester) async {
      final daftar = [for (var i = 0; i < 301; i++) buatPeserta('x$i', nama: 'Peserta $i', menit: i % 50)];
      await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      await ketukDi(tester, find.byKey(const ValueKey('pilih-semua')));
      // Satu baris yang belum terpilih tetap ada di akhir urutan; mencoba memilihnya ditolak.
      final belum = saringPendaftar(daftar, peran: PeranProgram.peserta).last.uid;
      await tester.scrollUntilVisible(pilih(belum), 3000, maxScrolls: 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(pilih(belum));
      await tester.pumpAndSettle();
      expect(find.text('Paling banyak 300 pendaftar sekali proses.'), findsOneWidget);
      expect(kotakPesan(tester).bottom, lessThanOrEqualTo(tester.getTopLeft(find.byKey(const ValueKey('batang-massal'))).dy), reason: 'bilah pilihan tidak tertutup');
      expect(tester.widget<Checkbox>(find.descendant(of: pilih(belum), matching: find.byType(Checkbox))).value, isFalse);
    });

    testWidgets('bagi kelas otomatis memanggil bagiKelas dan menampilkan jumlah', (tester) async {
      final daftar = [...dasar(), buatPeserta('p4', nama: 'Tono Wijaya', status: 'diterima', menit: 6)];
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'dibagi': 1}, aksi: Kontrak.aksiKelolaPendaftarBagiKelas);
      await ketukDi(tester, find.text('Bagi kelas otomatis'));
      expect(find.text('Bagi 1 peserta ke kelas?'), findsOneWidget);
      await tester.tap(dalamAlert(find.text('Bagi kelas')));
      await tester.pumpAndSettle();
      expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarBagiKelas).single.data, {
        'aksi': Kontrak.aksiKelolaPendaftarBagiKelas,
        'programId': pid,
      });
      expect(p.fungsi.kunciPanggilan, ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarBagiKelas}']);
      expect(find.text('1 peserta dibagi ke kelas.'), findsWidgets);
    });

    testWidgets('peserta diterima yang kelasnya sudah tidak ada di program ikut dibagi dan tampil di filter Belum dibagi (A-212)', (tester) async {
      final daftar = [...dasar(), buatPeserta('p4', nama: 'Tono Wijaya', status: 'diterima', kelas: 'C', menit: 6)];
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'dibagi': 1}, aksi: Kontrak.aksiKelolaPendaftarBagiKelas);
      await ketukDi(tester, find.byKey(const ValueKey('saring-kelas')));
      await tester.tap(find.text('Belum dibagi').last);
      await tester.pumpAndSettle();
      expect(baris('p4'), findsOneWidget);
      expect(baris('p2'), findsNothing, reason: 'p2 di Kelas A yang masih ada');

      await ketukDi(tester, find.text('Bagi kelas otomatis'));
      expect(find.text('Bagi 1 peserta ke kelas?'), findsOneWidget);
      await tester.tap(dalamAlert(find.text('Bagi kelas')));
      await tester.pumpAndSettle();
      expect(p.fungsi.kunciPanggilan, ['${Kontrak.callableKelolaPendaftar}.${Kontrak.aksiKelolaPendaftarBagiKelas}']);
    });

    testWidgets('bagi kelas tanpa peserta yang perlu dibagi tidak memanggil server', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      await ketukDi(tester, find.text('Bagi kelas otomatis'));
      expect(find.text('Semua peserta yang diterima sudah punya kelas.'), findsOneWidget);
      expect(p.fungsi.panggilan, isEmpty);
    });

    testWidgets('galat bagi kelas ditampilkan', (tester) async {
      final daftar = [buatPeserta('p4', nama: 'Tono Wijaya', status: 'diterima')];
      final p = await pasang(tester, _widget, siapkan: isiDasar(daftar: daftar), tinggi: 1400);
      p.fungsi.aturGalat(Kontrak.callableKelolaPendaftar, const GalatBimbel(kode: 'failed-precondition', pesan: 'Tambahkan kelas dulu.'), aksi: Kontrak.aksiKelolaPendaftarBagiKelas);
      await ketukDi(tester, find.text('Bagi kelas otomatis'));
      await tester.tap(dalamAlert(find.text('Bagi kelas')));
      await tester.pumpAndSettle();
      expect(find.text('Tambahkan kelas dulu.'), findsWidgets);
    });
  });

  group('panel kesiapan diperiksa ulang', () {
    const galat = GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
    const terputus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
    final terimaMassal = find.descendant(of: find.byKey(const ValueKey('batang-massal')), matching: find.text('Terima'));

    Future<FakeFungsiBimbel> buka(WidgetTester tester) async {
      final fungsi = fungsiKesiapan();
      final daftar = [...dasar(), buatPeserta('p4', nama: 'Tono Wijaya', status: 'diterima', menit: 6)];
      await pasang(tester, denganPanelKesiapan(_widget), siapkan: isiDasar(daftar: daftar), tinggi: 1400, fungsi: fungsi);
      expect(panggilanKesiapan(fungsi), 1);
      return fungsi;
    }

    testWidgets('sesudah keputusan massal yang berhasil, juga sebagian; bukan bila semuanya gagal', (tester) async {
      final fungsi = await buka(tester);
      Future<void> terimaSemuaPilihan() async {
        await ketukDi(tester, terimaMassal);
        await tester.tap(dalamAlert(find.text('Terima')));
        await tester.pumpAndSettle();
      }

      await ketukDi(tester, pilih('p1'));
      await ketukDi(tester, pilih('p3'));
      fungsi.aturGalat(Kontrak.callableKelolaPendaftar, galat, aksi: Kontrak.aksiKelolaPendaftarPutuskan);
      await terimaSemuaPilihan();
      expect(panggilanKesiapan(fungsi), 1, reason: 'panggilannya gagal');
      programPutuskan(fungsi, gagal: {'p1': 'Kuota penuh.', 'p3': 'Kuota penuh.'});
      await terimaSemuaPilihan();
      expect(panggilanKesiapan(fungsi), 1, reason: 'tidak ada yang diproses');
      programPutuskan(fungsi, gagal: {'p3': 'Kuota penuh.'});
      await terimaSemuaPilihan();
      expect(panggilanKesiapan(fungsi), 2);
    });

    testWidgets('sesudah Bagi kelas otomatis; bukan bila gagal', (tester) async {
      final fungsi = await buka(tester);
      Future<void> bagi() async {
        await ketukDi(tester, find.text('Bagi kelas otomatis'));
        await tester.tap(dalamAlert(find.text('Bagi kelas')));
        await tester.pumpAndSettle();
      }

      fungsi.aturGalat(Kontrak.callableKelolaPendaftar, galat, aksi: Kontrak.aksiKelolaPendaftarBagiKelas);
      await bagi();
      expect(panggilanKesiapan(fungsi), 1);
      fungsi.atur(Kontrak.callableKelolaPendaftar, {'dibagi': 1}, aksi: Kontrak.aksiKelolaPendaftarBagiKelas);
      await bagi();
      expect(panggilanKesiapan(fungsi), 2);
    });

    testWidgets('sesudah keputusan di panel detail, juga bila panelnya ditutup sebelum jawaban datang; bukan bila ditolak server', (tester) async {
      final fungsi = await buka(tester);
      programPutuskan(fungsi, gagal: {'p1': 'Kuota penuh.'});
      await bukaDetail(tester, 'p1');
      await ketukDi(tester, dalamDialog(find.text('Terima')));
      expect(panggilanKesiapan(fungsi), 1);
      programPutuskan(fungsi);
      await ketukDi(tester, dalamDialog(find.text('Terima')));
      expect(panggilanKesiapan(fungsi), 2);

      final tahan = fungsi.tahan(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarPutuskan);
      await tester.tap(dalamDialog(find.text('Terima')));
      await tester.pump();
      await tester.tap(dalamDialog(find.byTooltip('Tutup')));
      await tester.pumpAndSettle();
      expect(find.byType(PanelDetailPendaftar), findsNothing);
      tahan.complete({
        'hasil': [
          {'uid': 'p1', 'ok': true},
        ],
      });
      await tester.pumpAndSettle();
      expect(panggilanKesiapan(fungsi), 3);
    });

    testWidgets('jawaban servernya hilang: keputusannya mungkin sudah tersimpan, jadi diperiksa juga (A-203)', (tester) async {
      final fungsi = await buka(tester);
      for (final aksi in [Kontrak.aksiKelolaPendaftarPutuskan, Kontrak.aksiKelolaPendaftarBagiKelas, Kontrak.aksiKelolaPendaftarHapus]) {
        fungsi.aturGalat(Kontrak.callableKelolaPendaftar, terputus, aksi: aksi);
      }
      await ketukDi(tester, find.text('Bagi kelas otomatis'));
      await tester.tap(dalamAlert(find.text('Bagi kelas')));
      await tester.pumpAndSettle();
      expect(panggilanKesiapan(fungsi), 2, reason: 'bagi kelas');

      await ketukDi(tester, pilih('p1'));
      await ketukDi(tester, terimaMassal);
      await tester.tap(dalamAlert(find.text('Terima')));
      await tester.pumpAndSettle();
      expect(panggilanKesiapan(fungsi), 3, reason: 'keputusan massal');

      await bukaDetail(tester, 'p1');
      await ketukDi(tester, dalamDialog(find.text('Terima')));
      expect(panggilanKesiapan(fungsi), 4, reason: 'keputusan di panel');
      await ketukDi(tester, find.text('Hapus pendaftar'));
      await tester.enterText(dalamAlert(find.byType(TextField)), 'HAPUS');
      await tester.pumpAndSettle();
      await tester.tap(tombol('Hapus data'));
      await tester.pumpAndSettle();
      expect(panggilanKesiapan(fungsi), 5, reason: 'hapus');
    });

    testWidgets('sesudah pendaftar dihapus; bukan bila gagal', (tester) async {
      final fungsi = await buka(tester);
      Future<void> hapus() async {
        await ketukDi(tester, find.text('Hapus pendaftar'));
        await tester.enterText(dalamAlert(find.byType(TextField)), 'HAPUS');
        await tester.pumpAndSettle();
        await tester.tap(tombol('Hapus data'));
        await tester.pumpAndSettle();
      }

      await bukaDetail(tester, 'p1');
      fungsi.aturGalat(Kontrak.callableKelolaPendaftar, galat, aksi: Kontrak.aksiKelolaPendaftarHapus);
      await hapus();
      expect(panggilanKesiapan(fungsi), 1);
      fungsi.atur(Kontrak.callableKelolaPendaftar, {'dihapus': true}, aksi: Kontrak.aksiKelolaPendaftarHapus);
      await hapus();
      expect(find.byType(PanelDetailPendaftar), findsNothing);
      expect(panggilanKesiapan(fungsi), 2);
    });
  });

  group('CSV', () {
    testWidgets('mengunduh daftar yang tampil dengan data lengkap tanpa foto', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      await ketukDi(tester, find.text('Unduh CSV (3)'));
      final u = p.unduh.unduhan.single;
      expect(u.nama, 'pendaftar-bimbel-utbk-angkatan-contoh-peserta.csv');
      expect(u.mime, 'text/csv');
      final baris = u.isi.split('\n');
      expect(baris, hasLength(4));
      expect(baris[1], startsWith('Siti Aminah;p1@contoh.id;Peserta;Menunggu verifikasi;;SMA Contoh 1;"5 Jan 2027, 10.00 WIB";0812 3456 7890;contoh.peserta;Perempuan;2010-05-17;Jalan Contoh Nomor 1;'));
      expect(u.isi, isNot(contains('foto/')));
    });

    testWidgets('mengikuti pencarian dan tab staf', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      await tester.enterText(find.widgetWithText(TextField, 'Cari nama, email, sekolah, atau kampus'), 'rudi');
      await tester.pumpAndSettle();
      await ketukDi(tester, find.text('Unduh CSV (1)'));
      expect(p.unduh.unduhan.last.isi.split('\n'), hasLength(2));

      await tester.enterText(find.widgetWithText(TextField, 'Cari nama, email, sekolah, atau kampus'), '');
      await ketukDi(tester, find.byKey(const ValueKey('tab-peran-tentor')));
      await ketukDi(tester, find.text('Unduh CSV (1)'));
      expect(p.unduh.unduhan.last.nama, 'pendaftar-bimbel-utbk-angkatan-contoh-tentor.csv');
      expect(p.unduh.unduhan.last.isi, contains('Budi Contoh;t1@contoh.id;Tentor;Menunggu verifikasi;;Universitas Contoh;'));
    });

    testWidgets('galat unduhan memberi pesan ramah', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(), tinggi: 1400);
      p.unduh.galat = UnsupportedError('hanya web');
      await ketukDi(tester, find.text('Unduh CSV (3)'));
      expect(find.text('Berkas CSV belum bisa diunduh di perangkat ini. Coba lewat browser.'), findsOneWidget);
    });
  });

  group('seminar dan baca saja', () {
    testWidgets('seminar: satu daftar tanpa tab peran dan tanpa kelas', (tester) async {
      final p = await pasang(
        tester,
        const LangkahPendaftar(programId: 'seminar-1'),
        tinggi: 1400,
        siapkan: isiDasar(
          id: 'seminar-1',
          daftar: [buatPeserta('s1', nama: 'Ani Seminar', programId: 'seminar-1', jenis: 'seminar'), buatPeserta('s2', nama: 'Bayu Seminar', programId: 'seminar-1', jenis: 'seminar', status: 'diterima', menit: 1)],
        ),
      );
      expect(find.byKey(const ValueKey('tab-peran-peserta')), findsNothing);
      expect(find.text('Bagi kelas otomatis'), findsNothing);
      expect(find.byKey(const ValueKey('saring-kelas')), findsNothing);
      expect(find.text('2 pendaftar'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('baris-s1')), matching: find.text('Menunggu')), findsOneWidget);
      expect(find.text('Belum dibagi'), findsNothing);

      programPutuskan(p.fungsi);
      await ketukDi(tester, baris('s1'));
      expect(find.byType(DropdownButtonFormField<String?>), findsNothing);
      await ketukDi(tester, find.text('Terima'));
      expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarPutuskan).single.data['programId'], 'seminar-1');
    });

    testWidgets('keterangan "Catatan untuk pendaftar" menyebut di mana catatannya terlihat, menurut jenis programnya (A-199)', (tester) async {
      const beranda = 'di berandanya sampai ia mendapat kelas atau penempatan';
      const kabari = 'Portal tidak mengirim pemberitahuan, jadi kabari juga lewat WhatsApp.';
      await pasang(tester, _widget, tinggi: 1400, siapkan: isiDasar(daftar: [buatPeserta('p1')]));
      await bukaDetail(tester, 'p1');
      expect(dalamDialog(find.textContaining(kabari)), findsOneWidget);
      expect(dalamDialog(find.textContaining(beranda)), findsOneWidget);
      await pasang(tester, const LangkahPendaftar(programId: idSeminar), tinggi: 1400, siapkan: isiSeminar([pendaftarSeminar(uid: 's1', nama: 'Ani Lestari')]));
      await bukaDetail(tester, 's1');
      expect(dalamDialog(find.textContaining(kabari)), findsOneWidget);
      expect(dalamDialog(find.textContaining(beranda)), findsNothing);
    });

    testWidgets('seminar: detail menampilkan jam hadir; dialog Tolak dan Kembalikan menyebut catatan hadirnya, tanpa kata bimbel (A-212)', (tester) async {
      final hadir = pendaftarSeminar(uid: 's1', nama: 'Ani Lestari', hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.qr));
      final belum = pendaftarSeminar(uid: 's2', nama: 'Bayu Seminar');
      await pasang(tester, const LangkahPendaftar(programId: idSeminar), tinggi: 1400, siapkan: isiSeminar([hadir, belum]));
      const catatan = 'Ia sudah tercatat hadir. Catatan hadirnya tetap tersimpan; bila ingin dihapus, lakukan dulu di langkah Absen sebelum melanjutkan.';
      for (final (uid, nama, ada) in [('s1', 'Ani Lestari', true), ('s2', 'Bayu Seminar', false)]) {
        await bukaDetail(tester, uid);
        expect(dalamDialog(find.text('Hadir 6 Mar 2027, 08.10 WIB')), ada ? findsOneWidget : findsNothing, reason: nama);
        for (final (tombolnya, akibat) in [
          ('Tolak', '$nama tidak bisa lagi absen dan melihat status "tidak diterima" saat membuka portal (portal tidak mengirim email).'),
          ('Kembalikan ke menunggu', '$nama tidak bisa absen sampai diterima lagi.'),
          ('Hapus pendaftar', 'Semua data $nama di seminar ini dihapus permanen: pendaftaran beserta berkasnya, catatan hadir, jawaban formulir, dan sertifikat. Ini tidak bisa dibatalkan.'),
        ]) {
          await ketukDi(tester, find.text(tombolnya));
          final isi = isiAlert(tester);
          expect(isi, contains(akibat));
          expect(isi.contains(catatan), ada && tombolnya != 'Hapus pendaftar', reason: '$nama: $tombolnya');
          expect(isi.contains(petunjukTolak), tombolnya == 'Tolak');
          for (final kata in ['kelas', 'peringkat', 'slot', 'poin']) {
            expect(isi.toLowerCase(), isNot(contains(kata)), reason: '$tombolnya: $kata');
          }
          await tester.tap(dalamAlert(find.text('Batal')));
          await tester.pumpAndSettle();
        }
        await tester.tap(dalamDialog(find.byTooltip('Tutup')));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('seminar: yang hadir lalu dikembalikan ke menunggu tidak disuruh ke langkah Absen, karena di sana tidak bisa dihapus (A-212)', (tester) async {
      final d = pendaftarSeminar(uid: 's1', nama: 'Ani Lestari', status: StatusPendaftar.menunggu, hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.qr));
      await pasang(tester, const LangkahPendaftar(programId: idSeminar), tinggi: 1400, siapkan: isiSeminar([d]));
      await bukaDetail(tester, 's1');
      await ketukDi(tester, find.text('Tolak'));
      expect(isiAlert(tester), contains('Ia sudah tercatat hadir. Catatan hadirnya tetap tersimpan.'));
      expect(isiAlert(tester), isNot(contains('langkah Absen')));
    });

    testWidgets('seminar: dialog massal tanpa kata bimbel dan menyebut yang sudah hadir (A-212)', (tester) async {
      final daftar = [
        pendaftarSeminar(uid: 's1', nama: 'Ani Lestari', hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.qr)),
        pendaftarSeminar(uid: 's2', nama: 'Bayu Seminar'),
        pendaftarSeminar(uid: 's3', nama: 'Citra Dewi', status: StatusPendaftar.menunggu),
      ];
      await pasang(tester, const LangkahPendaftar(programId: idSeminar), tinggi: 1400, siapkan: isiSeminar(daftar));
      await ketukDi(tester, find.byKey(const ValueKey('pilih-semua')));
      await ketukDi(tester, diBilah('Terima'));
      final terima = isiAlert(tester);
      expect(
        terima,
        allOf(
          contains('Mereka akan terdaftar sebagai peserta dan melihat statusnya saat membuka portal (portal tidak mengirim email).'),
          contains('2 dari 3 yang dipilih sudah diterima dan dilewati.'),
        ),
      );
      await tester.tap(dalamAlert(find.text('Batal')));
      await tester.pumpAndSettle();
      await ketukDi(tester, diBilah('Tolak'));
      final tolak = isiAlert(tester);
      expect(
        tolak,
        allOf(
          contains('2 di antaranya sudah diterima dan tidak bisa lagi absen: Ani Lestari dan Bayu Seminar.'),
          contains('1 di antaranya sudah tercatat hadir; catatan hadirnya tetap tersimpan.'),
          contains(petunjukTolak),
        ),
      );
      for (final kata in ['anggota program', 'kelas', 'peringkat', 'slot', 'poin']) {
        expect('$terima\n$tolak'.toLowerCase(), isNot(contains(kata)), reason: kata);
      }
    });

    testWidgets('program selesai: hanya baca, keputusan dan pilihan massal nonaktif', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isiDasar(status: 'selesai'), tinggi: 1400);
      expect(find.textContaining('Program ini sudah selesai. Daftar pendaftar hanya bisa dibaca'), findsOneWidget);
      expect(find.byKey(const ValueKey('pilih-semua')), findsNothing);
      expect(tester.widget<ButtonStyleButton>(tombol('Bagi kelas otomatis')).onPressed, isNull);
      expect(tester.widget<InkWell>(pilih('p1')).onTap, isNull);
      // Daftar dan CSV tetap bisa dipakai.
      await ketukDi(tester, find.text('Unduh CSV (3)'));
      expect(p.unduh.unduhan, hasLength(1));

      await bukaDetail(tester, 'p1');
      expect(find.text('Program sudah selesai. Keputusan tidak bisa diubah lagi.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Terima')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(tombol('Tolak')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(tombol('Terima & berikutnya')).onPressed, isNull);
      expect(find.byType(DropdownButtonFormField<String?>), findsOneWidget);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Catatan untuk pendaftar')).enabled, isFalse);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar), isEmpty);
    });
  });

  group('empat ukuran dan dua skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('daftar, pilihan massal, dan panel detail ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          final p = await pasang(tester, _widget, siapkan: isiDasar(), lebar: lebar, tinggi: tinggi, skala: skala);
          // Telusuri bertahap: ringkasan, saringan, lalu pendaftar pertama sampai terakhir.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Peserta (3)',
            'Tentor (1)',
            '3 pendaftar',
            'Bagi kelas otomatis',
            'Menampilkan 3 dari 3 pendaftar.',
            'Siti Aminah',
            'Rudi Hartono',
            'Dewi Lestari',
          ]));
          await gulirKeAwal(tester);
          await gulirKe(tester, baris('p1'));
          await tester.tap(pilih('p1'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await gulirKe(tester, find.text('Tentukan kelas'));
          expect(tester.takeException(), isNull);

          await gulirKe(tester, baris('p2'));
          await tester.tap(baris('p2'));
          await tester.pumpAndSettle();
          expect(find.byType(PanelDetailPendaftar), findsOneWidget);
          expect(tester.takeException(), isNull);

          p.fungsi.atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': pngKecilBase64});
          await ketukDi(tester, find.text('Tampilkan foto'));
          expect(tester.takeException(), isNull);
          await ketukDi(tester, find.text('Hapus pendaftar'));
          await tester.tap(dalamAlert(find.text('Batal')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('galat dan kosong ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await pasang(tester, _widget, siapkan: isiDasar(daftar: const []), lebar: lebar, tinggi: tinggi, skala: skala);
          await gulirKe(tester, find.text('Belum ada pendaftar'));
          expect(find.text('Belum ada pendaftar'), findsOneWidget);
          expect((await telusuriSemua(tester)).teks, containsAll(['Belum ada pendaftar', 'Pendaftar peserta muncul di sini setelah mereka mendaftar lewat portal.']));
        });
      }
    }

    testWidgets('galat memuat 360x640 skala 2.0', (tester) async {
      await pasang(
        tester,
        _widget,
        lebar: 360,
        tinggi: 640,
        skala: 2.0,
        siapkan: (r) {
          r.isiProgram(pid, programBimbel());
          r.gagal(KunciRepo.pendaftarProgram(pid), const GalatBimbel(kode: 'unavailable', pesan: 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'));
        },
      );
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
