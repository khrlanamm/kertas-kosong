import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/halaman/bimbel/bersama/halaman_pertemuan.dart';
import 'package:portal/layanan/bimbel/tulis_pertemuan.dart' show penulisPertemuanProvider;
import 'package:portal/widget/bimbel/bersama/baris_jadwal.dart' show labelLintasKelas;

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../fasilitator/bantu_fasilitator.dart' show PenulisPalsu;
import 'bantu_bersama.dart';
import '../bantu/bantu_telusur.dart';

/// Daftar pertemuan: A_pu_1 selesai dengan rekaman dan catatan.
List<Pertemuan> _daftar() => [
  pertemuanUji(
    'A',
    'pu',
    1,
    mulai: DateTime.utc(2027, 3, 2, 3),
    selesai: DateTime.utc(2027, 3, 2, 4, 30),
    rekaman: rekamanYoutube,
    catatan: 'Bawa **kalkulator** ya',
  ),
  ...pertemuanLengkap().where((p) => p.id != 'A_pu_1'),
];

Future<Lingkungan> _pasang(
  WidgetTester tester, {
  String pertemuanId = 'A_pu_1',
  Keanggotaan? anggota,
  bool admin = false,
  ProgramBimbel? program,
  bool programKosong = false,
  List<Pertemuan>? pertemuan,
  List<Slot>? slot,
  DateTime? sekarang,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  Future<String> Function(String path)? urlUnduh,
  RepoPengintai? repoLain,
  List<Materi> materi = const [],
  List<Absen> absen = const [],
  Meet? meet,
  List<Skor> skor = const [],
  void Function(RepoPengintai repo)? tambahan,
  PenulisPalsu? penulis,
}) {
  final a = anggota ?? (admin ? null : anggotaUji(PeranProgram.peserta));
  return pasangPertemuan(
    tester,
    (pid, id) => HalamanPertemuan(programId: pid, pertemuanId: id),
    pertemuanId: pertemuanId,
    anggota: a,
    admin: admin,
    program: program,
    programKosong: programKosong,
    pertemuan: pertemuan ?? _daftar(),
    slot: slot,
    sekarang: sekarang,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
    urlUnduh: urlUnduh,
    repoLain: repoLain,
    overrideLain: [if (penulis != null) penulisPertemuanProvider.overrideWithValue(penulis)],
    siapkan: isiDasarPertemuan(pertemuanId, materi: materi, absen: absen, meet: meet, skor: skor, uid: a?.uid ?? (admin ? uidAdminContoh : uidPesertaContoh), tambahan: tambahan),
  );
}

Future<void> _lihat(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
}

void main() {
  setUpAll(siapkanLokal);

  group('rincian', () {
    testWidgets('judul, mapel, kelas, fase, jadwal, status, catatan, dan rekaman', (tester) async {
      await _pasang(tester);
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
      expect(find.text('Penalaran Umum'), findsOneWidget);
      expect(find.text('Kelas A'), findsOneWidget);
      expect(find.text('Fase 1'), findsWidgets);
      expect(find.text('Selesai'), findsOneWidget);
      expect(find.text('Selasa, 2 Maret 2027, 10.00 sampai 11.30\u00a0WIB'), findsOneWidget);
      expect(find.textContaining('1 Maret 2027 sampai 14 Maret 2027'), findsOneWidget);
      expect(find.text('Catatan'), findsOneWidget);
      expect(find.textContaining('kalkulator', findRichText: true), findsOneWidget);
      expect(find.text('Tonton rekaman (YouTube)'), findsOneWidget);
    });

    testWidgets('rekaman dibuka di tab baru', (tester) async {
      final l = await _pasang(tester);
      await tester.tap(find.text('Tonton rekaman (YouTube)'));
      await tester.pump();
      expect(l.dibuka, [rekamanYoutube]);
    });

    testWidgets('belum dijadwalkan dan tanpa rekaman', (tester) async {
      await _pasang(tester, pertemuanId: 'A_pk_1');
      expect(find.text('Belum dijadwalkan'), findsOneWidget);
      expect(find.text('Jadwal belum ditentukan'), findsOneWidget);
      expect(find.text('Rekaman belum tersedia'), findsOneWidget);
      expect(find.text('Catatan'), findsNothing);
    });

    testWidgets('peserta kelas lain diberi label lintas kelas', (tester) async {
      await _pasang(tester, anggota: anggotaUji(PeranProgram.peserta, kelas: 'B'));
      expect(find.text(labelLintasKelas), findsOneWidget);
      // Program yang sudah berakhir tidak lagi mengajak ikut (c2-20).
      await _pasang(tester, anggota: anggotaUji(PeranProgram.peserta, kelas: 'B'), program: programUji(status: StatusProgram.selesai));
      expect(find.text(labelLintasKelas), findsNothing);
    });

    testWidgets('jadwal yang digeser bertanda dengan jadwal semula dan alasannya, hanya selama gesernya berlaku (r3-23)', (tester) async {
      final asli = _daftar().first;
      Pertemuan digeser({required DateTime mulaiBaru}) => Pertemuan(
        id: asli.id,
        kelas: asli.kelas,
        mapel: asli.mapel,
        fase: asli.fase,
        judul: asli.judul,
        mulai: asli.mulai,
        selesai: asli.selesai,
        riwayatJadwal: [
          GeserJadwal(
            mulaiLama: DateTime.utc(2027, 3, 1, 3),
            selesaiLama: DateTime.utc(2027, 3, 1, 4, 30),
            mulaiBaru: mulaiBaru,
            selesaiBaru: asli.selesai,
            alasan: 'Bentrok dengan ujian sekolah.',
            olehPeran: 'fasilitator',
            pada: DateTime.utc(2027, 2, 25),
          ),
        ],
      );
      await _pasang(tester, pertemuan: [digeser(mulaiBaru: asli.mulai!)]);
      expect(find.text('Jadwal digeser'), findsOneWidget);
      expect(find.text('Semula Senin, 1 Maret 2027, 10.00 sampai 11.30\u00a0WIB.'), findsOneWidget);
      expect(find.text('Alasan: Bentrok dengan ujian sekolah.'), findsOneWidget);
      await _pasang(tester, pertemuan: [digeser(mulaiBaru: DateTime.utc(2027, 3, 1, 3))]);
      expect(find.text('Jadwal digeser'), findsNothing);
    });

    testWidgets('tidak ditemukan: kosong ramah dan tombol ke jadwal', (tester) async {
      await _pasang(tester, pertemuanId: 'A_pu_9');
      expect(find.text('Pertemuan tidak ditemukan'), findsOneWidget);
      await tester.tap(find.text('Lihat jadwal'));
      await tester.pumpAndSettle();
      expect(find.text('tujuan /jadwal'), findsOneWidget);
    });

    testWidgets('dibuka langsung tanpa riwayat: tombol ke beranda', (tester) async {
      await _pasang(tester);
      await tester.tap(find.byTooltip('Ke beranda'));
      await tester.pumpAndSettle();
      expect(find.text('tujuan beranda'), findsOneWidget);
    });
  });

  group('keadaan', () {
    testWidgets('memuat pertemuan', (tester) async {
      await _pasang(tester, repoLain: RepoPengintai()..tahanPertemuan = true, tunggu: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Memuat pertemuan'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('galat pertemuan dan coba lagi', (tester) async {
      final repo = RepoPengintai();
      await _pasang(tester, repoLain: repo, tambahan: (r) => r.gagal(KunciRepo.pertemuan(idProgramContoh), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')));
      expect(find.text('Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'), findsOneWidget);
      repo.isiPertemuan(idProgramContoh, _daftar());
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
    });

    testWidgets('program tidak terbaca', (tester) async {
      await _pasang(tester, programKosong: true);
      expect(find.text('Program belum bisa dibuka'), findsOneWidget);
    });

    testWidgets('galat materi', (tester) async {
      await _pasang(
        tester,
        tambahan: (r) => r.gagal(KunciRepo.materi(idProgramContoh, 'A_pu_1'), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')),
      );
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
    });

    testWidgets('kehadiran memuat', (tester) async {
      await _pasang(tester, repoLain: RepoPengintai()..tahanAbsenPertemuan = true, tunggu: false);
      await tester.pump(const Duration(milliseconds: 200));
      await _lihat(tester, find.text('Memuat kehadiran'));
      expect(find.text('Memuat kehadiran'), findsOneWidget);
    });

    testWidgets('galat kehadiran dan coba lagi', (tester) async {
      final repo = RepoPengintai();
      await _pasang(
        tester,
        repoLain: repo,
        skor: [skorUji('u1', 'Siti Aminah', 10)],
        tambahan: (r) => r.gagal(KunciRepo.absenPertemuan(idProgramContoh, 'A_pu_1'), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')),
      );
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(repo.absenPertemuanDibaca, ['A_pu_1']);
      await _lihat(tester, find.text('Coba lagi'));
      repo.isiAbsenPertemuan(idProgramContoh, 'A_pu_1', [absenUji('A_pu_1', 'u1', waktu: DateTime.utc(2027, 3, 2, 3, 5))]);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(repo.absenPertemuanDibaca, ['A_pu_1', 'A_pu_1'], reason: 'Coba lagi membaca ulang dari server');
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsNothing);
      expect(find.text('Siti A.'), findsOneWidget);
    });
  });

  group('materi', () {
    final materi = [
      materiUji('A_pu_1', 1, JenisMateri.tautan, judul: 'Latihan soal', url: 'https://contoh.org/soal'),
      materiUji('A_pu_1', 2, JenisMateri.berkas, judul: 'Slide pertemuan', path: 'materi/$idProgramContoh/A_pu_1/A_pu_1_2.pdf', nama: 'slide.pdf', ukuran: 1572864),
      materiUji('A_pu_1', 3, JenisMateri.catatan, judul: 'Rangkuman', teks: 'Ingat **rumus** dasar'),
    ];

    testWidgets('tiga jenis materi tampil dengan keterangan', (tester) async {
      await _pasang(tester, materi: materi);
      expect(find.text('Materi (3)'), findsOneWidget);
      expect(find.text('Latihan soal'), findsOneWidget);
      expect(find.text('Situs: contoh.org'), findsOneWidget);
      expect(find.text('Slide pertemuan'), findsOneWidget);
      expect(find.text('slide.pdf · 1,5 MB'), findsOneWidget);
      expect(find.text('Rangkuman'), findsOneWidget);
      expect(find.textContaining('rumus', findRichText: true), findsOneWidget);
    });

    testWidgets('urut menurut waktu dibuat: nomor bekas materi yang dihapus tidak menaikkan materi baru (b1-18)', (tester) async {
      Materi m(int n, DateTime? dibuat) => Materi(id: Materi.buatId('A_pu_1', n), pertemuanId: 'A_pu_1', jenis: JenisMateri.catatan, judul: 'Materi nomor $n', teks: 'x', dibuat: dibuat);
      await _pasang(tester, materi: [m(1, DateTime.utc(2027, 3, 1)), m(2, DateTime.utc(2027, 3, 9)), m(3, DateTime.utc(2027, 3, 2))]);
      final y = [for (final n in [1, 3, 2]) tester.getTopLeft(find.text('Materi nomor $n')).dy];
      expect(y, orderedEquals([...y]..sort()));
    });

    testWidgets('tidak ada materi: keterangan ramah', (tester) async {
      await _pasang(tester);
      expect(find.text('Belum ada materi untuk pertemuan ini.'), findsOneWidget);
    });

    testWidgets('tautan: peringatan dengan nama host lalu dibuka di tab baru', (tester) async {
      final l = await _pasang(tester, materi: materi);
      await _lihat(tester, find.text('Buka tautan'));
      await tester.tap(find.text('Buka tautan'));
      await tester.pumpAndSettle();
      expect(find.text('Buka situs di luar portal?'), findsOneWidget);
      expect(find.textContaining('contoh.org'), findsWidgets);
      expect(l.dibuka, isEmpty);
      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();
      expect(l.dibuka, ['https://contoh.org/soal']);
    });

    testWidgets('tautan: batal tidak membuka', (tester) async {
      final l = await _pasang(tester, materi: materi);
      await _lihat(tester, find.text('Buka tautan'));
      await tester.tap(find.text('Buka tautan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(l.dibuka, isEmpty);
    });

    testWidgets('tautan yang tidak sah tidak punya tombol buka', (tester) async {
      await _pasang(tester, materi: [materiUji('A_pu_1', 1, JenisMateri.tautan, judul: 'Rusak', url: 'http://contoh.org/x')]);
      expect(find.text('Tautan tidak valid'), findsOneWidget);
      expect(find.text('Buka tautan'), findsNothing);
    });

    testWidgets('berkas: mengambil URL unduhan lalu membukanya', (tester) async {
      final l = await _pasang(tester, materi: materi);
      await _lihat(tester, find.text('Buka berkas'));
      await tester.tap(find.text('Buka berkas'));
      await tester.pumpAndSettle();
      expect(l.diminta, ['materi/$idProgramContoh/A_pu_1/A_pu_1_2.pdf']);
      expect(l.dibuka.single, startsWith('https://berkas.contoh.id/unduh'));
    });

    // Safari di iPhone menahan tab yang dibuka sesudah menunggu; `launchUrl` tetap melaporkan berhasil.
    testWidgets('berkas: Buka lagi membuka tautan yang sama langsung dari ketukan (r5-25)', (tester) async {
      final l = await _pasang(tester, materi: materi);
      await _lihat(tester, find.text('Buka berkas'));
      await tester.tap(find.text('Buka berkas'));
      await tester.pumpAndSettle();
      expect(find.text('Berkas dibuka di tab baru. Bila tidak terbuka, tekan Buka lagi.'), findsOneWidget);
      await tester.tap(find.widgetWithText(SnackBarAction, 'Buka lagi'));
      await tester.pump();
      expect(l.dibuka, hasLength(2));
      expect(l.dibuka.last, l.dibuka.first);
      expect(l.diminta, hasLength(1), reason: 'alamatnya tidak diminta lagi, jadi tidak ada yang ditunggu');
    });

    testWidgets('berkas: tombol dinonaktifkan selama proses', (tester) async {
      final c = Completer<String>();
      final l = await _pasang(tester, materi: materi, urlUnduh: (_) => c.future);
      await _lihat(tester, find.text('Buka berkas'));
      await tester.tap(find.text('Buka berkas'));
      await tester.pump();
      expect(find.text('Menyiapkan'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Menyiapkan')).onPressed, isNull);
      c.complete('https://berkas.contoh.id/x');
      await tester.pumpAndSettle();
      expect(find.text('Buka berkas'), findsOneWidget);
      expect(l.dibuka, ['https://berkas.contoh.id/x']);
    });

    testWidgets('berkas: galat Storage tampil sebagai pesan Indonesia', (tester) async {
      final l = await _pasang(tester, materi: materi, urlUnduh: (_) => Future.error(FirebaseException(plugin: 'firebase_storage', code: 'unavailable')));
      await _lihat(tester, find.text('Buka berkas'));
      await tester.tap(find.text('Buka berkas'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Berkas tidak bisa dibuka.'), findsOneWidget);
      expect(find.text('Buka lagi'), findsNothing);
      expect(l.dibuka, isEmpty);
      expect(find.text('Buka berkas'), findsOneWidget);
    });

    testWidgets('berkas dengan jalur di luar folder pertemuan tidak diminta ke Storage', (tester) async {
      final l = await _pasang(tester, materi: [materiUji('A_pu_1', 1, JenisMateri.berkas, judul: 'Curang', path: 'foto/$idProgramContoh/uid/formal', nama: 'x.png')]);
      await _lihat(tester, find.text('Buka berkas'));
      await tester.tap(find.text('Buka berkas'));
      await tester.pumpAndSettle();
      expect(l.diminta, isEmpty);
      expect(find.text('Berkas ini tidak bisa dibuka karena alamatnya tidak sah.'), findsOneWidget);
    });
  });

  group('kehadiran', () {
    final absen = [
      absenUji('A_pu_1', 'u1', waktu: DateTime.utc(2027, 3, 2, 3, 5)),
      absenUji('A_pu_1', uidPesertaContoh, waktu: DateTime.utc(2027, 3, 2, 3, 10)),
      absenUji('A_pu_1', 'u3', kelasAsal: 'B', lintas: true, waktu: DateTime.utc(2027, 3, 2, 3, 20)),
    ];
    final skor = [skorUji('u1', 'Siti Aminah', 10), skorUji(uidPesertaContoh, 'Rani Contoh', 10), skorUji('u3', 'Budi Santoso Wijaya', 10, kelas: 'B')];

    testWidgets('nama tampil, kelas asal, lintas kelas, dan waktu', (tester) async {
      await _pasang(tester, absen: absen, skor: skor);
      await _lihat(tester, find.text('3 hadir, 1 lintas kelas'));
      expect(find.text('3 hadir, 1 lintas kelas'), findsOneWidget);
      expect(find.text('Siti A.'), findsOneWidget);
      expect(find.text('Rani C.'), findsOneWidget);
      expect(find.text('Budi S.'), findsOneWidget);
      expect(find.text('Lintas kelas'), findsOneWidget);
      expect(find.text('Kamu'), findsOneWidget);
      expect(find.text('10.05 WIB'), findsOneWidget);
      expect(find.text('10.20 WIB'), findsOneWidget);
      // Urut menurut waktu hadir.
      final a = tester.getTopLeft(find.text('Siti A.')).dy;
      final b = tester.getTopLeft(find.text('Budi S.')).dy;
      expect(a, lessThan(b));
    });

    testWidgets('nama lengkap bila program memakai tampilNama lengkap', (tester) async {
      await _pasang(tester, absen: absen, skor: skor, program: programUji(tampilNama: TampilNama.lengkap));
      expect(find.text('Siti Aminah'), findsOneWidget);
      expect(find.text('Budi Santoso Wijaya'), findsOneWidget);
    });

    testWidgets('nama yang tidak ada di skor tampil sebagai tanpa nama', (tester) async {
      await _pasang(tester, absen: absen);
      expect(find.text('(tanpa nama)'), findsNWidgets(3));
    });

    testWidgets('yang baru pertama kali hadir: skornya sendiri yang dibaca, daftar skor tetap sekali (A-215)', (tester) async {
      final l = await _pasang(tester, absen: absen.sublist(0, 2), skor: skor.sublist(0, 2));
      expect(l.repo.peringkatDibaca, hasLength(1));
      l.repo.isiSkorSaya(idProgramContoh, 'u3', skor.last);
      l.repo.isiAbsenPertemuan(idProgramContoh, 'A_pu_1', absen);
      await tester.pumpAndSettle();
      expect(find.text('Budi S.'), findsOneWidget);
      expect(l.repo.peringkatDibaca, hasLength(1));
      expect(l.repo.skorDipantau, ['u3']);
    });

    testWidgets('nama diambil dari skor, bukan dari nama lengkap keanggotaan', (tester) async {
      await _pasang(tester, absen: absen, skor: skor);
      expect(find.textContaining('Lengkap'), findsNothing);
    });

    testWidgets('belum ada yang hadir', (tester) async {
      await _pasang(tester);
      expect(find.text('Belum ada yang hadir di pertemuan ini.'), findsOneWidget);
    });

    testWidgets('paling banyak 300 baris', (tester) async {
      await _pasang(tester, absen: [for (var i = 0; i < 320; i++) absenUji('A_pu_1', 'u$i', waktu: DateTime.utc(2027, 3, 2, 3, 0, i % 60))], skor: const []);
      expect(find.text('Menampilkan 300 dari 320 yang hadir.', skipOffstage: false), findsOneWidget);
      expect(find.text('(tanpa nama)', skipOffstage: false), findsNWidgets(300));
    });

    testWidgets('galat membaca skor: daftar tetap tampil dengan catatan', (tester) async {
      await _pasang(tester, absen: absen, tambahan: (r) => r.gagal(KunciRepo.peringkat(idProgramContoh), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')));
      expect(find.text('Nama peserta belum bisa dimuat.'), findsOneWidget);
      expect(find.text('3 hadir, 1 lintas kelas'), findsOneWidget);
    });
  });

  group('tautan Meet dan layar QR', () {
    // A_pu_2 mulai 12.30 WIB; pada 12.20 WIB Meet sudah aktif.
    final sekarang = DateTime.utc(2027, 3, 15, 5, 20);
    const meet = Meet(id: 'A_pu_2', tautan: tautanMeet);

    testWidgets('peserta diterima mendapat tombol Meet', (tester) async {
      final l = await _pasang(tester, pertemuanId: 'A_pu_2', meet: meet, sekarang: sekarang);
      expect(find.text('Buka Google Meet'), findsOneWidget);
      await tester.tap(find.text('Buka Google Meet'));
      await tester.pump();
      expect(l.dibuka, [tautanMeet]);
    });

    testWidgets('tautan Zoom disebut Zoom (b1-06)', (tester) async {
      const zoom = Meet(id: 'A_pu_2', tautan: 'https://us05web.zoom.us/j/123456789');
      final l = await _pasang(tester, pertemuanId: 'A_pu_2', meet: zoom, sekarang: sekarang);
      expect(find.text('Buka Google Meet'), findsNothing);
      await tester.tap(find.text('Buka Zoom'));
      await tester.pump();
      expect(l.dibuka, [zoom.tautan]);
      await _pasang(tester, pertemuanId: 'A_pu_2', meet: zoom, sekarang: DateTime.utc(2027, 3, 15, 5));
      expect(find.text('Zoom aktif pukul 12.15 WIB'), findsOneWidget);
    });

    testWidgets('anggota yang menunggu tidak melihat Meet', (tester) async {
      await _pasang(tester, pertemuanId: 'A_pu_2', anggota: anggotaUji(PeranProgram.peserta, diterima: false), meet: meet, sekarang: sekarang);
      expect(find.text('Buka Google Meet'), findsNothing);
      expect(find.textContaining('Meet'), findsNothing);
    });

    testWidgets('bukan anggota program ini tidak melihat Meet', (tester) async {
      await _pasang(
        tester,
        pertemuanId: 'A_pu_2',
        anggota: Keanggotaan(uid: uidPesertaContoh, programId: 'program-lain', peran: PeranProgram.peserta, status: StatusPendaftar.diterima, kelas: 'A'),
        meet: meet,
        sekarang: sekarang,
        tambahan: (r) => r.isiProgram(idProgramContoh, programUji()),
      );
      expect(find.text('Buka Google Meet'), findsNothing);
      expect(find.text(labelLintasKelas), findsNothing);
    });

    testWidgets('program selesai: Meet tidak dimuat dan tidak ada galat (A-222)', (tester) async {
      for (final program in [programUji(status: StatusProgram.selesai), programUji(berakhir: DateTime.utc(2027, 3, 15, 5))]) {
        final l = await _pasang(
          tester,
          pertemuanId: 'A_pu_2',
          program: program,
          sekarang: sekarang,
          tambahan: (r) => r.gagal(KunciRepo.meetPertemuan(idProgramContoh, 'A_pu_2'), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')),
        );
        expect(l.repo.meetDibaca, isEmpty);
        expect(find.text('Sesi PU A fase 2'), findsOneWidget);
        expect(find.textContaining('Meet'), findsNothing);
      }
    });

    testWidgets('admin mendapat Meet dan tombol layar QR', (tester) async {
      await _pasang(tester, pertemuanId: 'A_pu_2', admin: true, meet: meet, sekarang: sekarang);
      expect(find.text('Buka Google Meet'), findsOneWidget);
      expect(find.text('Buka layar QR absen'), findsOneWidget);
    });

    testWidgets('fasilitator slot ini mendapat tombol QR yang membuka layar QR', (tester) async {
      final l = await _pasang(
        tester,
        pertemuanId: 'A_pu_2',
        anggota: anggotaUji(PeranProgram.fasilitator),
        slot: [slotUji('A', 'pu', fasilitator: [uidPesertaContoh])],
        meet: meet,
        sekarang: sekarang,
      );
      expect(find.text('Buka Google Meet'), findsOneWidget);
      await tester.tap(find.text('Buka layar QR absen'));
      await tester.pumpAndSettle();
      expect(l.lokasi, '/pertemuan/$idProgramContoh/A_pu_2/qr');
      expect(find.text('qr A_pu_2'), findsOneWidget);
    });

    testWidgets('program sudah berakhir: layar QR dibuka untuk melihat daftar hadir, bukan untuk absen (c2-20)', (tester) async {
      final selesai = programUji(status: StatusProgram.selesai);
      final slot = [slotUji('A', 'pu', fasilitator: [uidPesertaContoh])];
      final l = await _pasang(tester, pertemuanId: 'A_pu_2', anggota: anggotaUji(PeranProgram.fasilitator), slot: slot, program: selesai);
      expect(find.text('Buka layar QR absen'), findsNothing);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Lihat daftar hadir'));
      await tester.pumpAndSettle();
      expect(l.lokasi, '/pertemuan/$idProgramContoh/A_pu_2/qr');

      // Admin masih bisa meninjau abstrak di sana.
      await _pasang(tester, pertemuanId: 'A_pu_2', admin: true, program: selesai);
      expect(find.widgetWithText(OutlinedButton, 'Lihat daftar hadir dan abstrak'), findsOneWidget);
      expect(find.text('Buka layar QR absen'), findsNothing);
    });

    testWidgets('fasilitator slot lain, tentor, dan peserta tidak mendapat tombol QR', (tester) async {
      await _pasang(
        tester,
        pertemuanId: 'A_pu_2',
        anggota: anggotaUji(PeranProgram.fasilitator),
        slot: [slotUji('B', 'pu', fasilitator: [uidPesertaContoh])],
      );
      expect(find.text('Buka layar QR absen'), findsNothing);
      await _pasang(tester, pertemuanId: 'A_pu_2', anggota: anggotaUji(PeranProgram.tentor), slot: [slotUji('A', 'pu', tentor: [uidPesertaContoh])]);
      expect(find.text('Buka layar QR absen'), findsNothing);
      await _pasang(tester, pertemuanId: 'A_pu_2');
      expect(find.text('Buka layar QR absen'), findsNothing);
    });

    testWidgets('peserta: absen terbuka memberi tombol Absen yang membuka halaman absen', (tester) async {
      // B_pk_2 absen terbuka sampai 13.00\u00a0WIB; peserta kelas A boleh absen lintas kelas.
      final l = await _pasang(tester, pertemuanId: 'B_pk_2', sekarang: sekarang);
      final tombol = find.widgetWithText(FilledButton, 'Absen');
      expect(tombol, findsOneWidget);
      await _lihat(tester, tombol);
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(l.lokasi, '/absen');
      expect(find.textContaining('s=B_pk_2'), findsOneWidget);
    });

    testWidgets('tanpa tombol Absen: absen tertutup, atau bukan peserta', (tester) async {
      await _pasang(tester, pertemuanId: 'A_pu_2', sekarang: sekarang);
      expect(find.widgetWithText(FilledButton, 'Absen'), findsNothing);
      await _pasang(tester, pertemuanId: 'B_pk_2', sekarang: DateTime.utc(2027, 3, 15, 6, 1));
      expect(find.widgetWithText(FilledButton, 'Absen'), findsNothing);
      await _pasang(tester, pertemuanId: 'B_pk_2', anggota: anggotaUji(PeranProgram.tentor), sekarang: sekarang);
      expect(find.widgetWithText(FilledButton, 'Absen'), findsNothing);
      await _pasang(tester, pertemuanId: 'B_pk_2', anggota: anggotaUji(PeranProgram.peserta, diterima: false), sekarang: sekarang);
      expect(find.widgetWithText(FilledButton, 'Absen'), findsNothing);
    });

    testWidgets('program sudah berakhir selagi absennya terbuka: tanpa tombol Absen dan label Absen terbuka (A-217)', (tester) async {
      for (final program in [programUji(), programUji(status: StatusProgram.selesai), programUji(berakhir: sekarang)]) {
        final aktif = program.aktif(sekarang);
        await _pasang(tester, pertemuanId: 'B_pk_2', program: program, sekarang: sekarang);
        expect(find.widgetWithText(FilledButton, 'Absen'), aktif ? findsOneWidget : findsNothing);
        expect(find.text('Absen terbuka'), aktif ? findsOneWidget : findsNothing);
        expect(find.text('Selesai'), aktif ? findsNothing : findsOneWidget, reason: 'kelasnya sudah selesai, absennya saja yang masih terbuka');
      }
    });

    testWidgets('sudah absen: keterangan berjam menggantikan tombol Absen (A-199)', (tester) async {
      for (final (waktu, teks) in [(DateTime.utc(2027, 3, 15, 3, 20), 'Kamu sudah absen, 15 Mar 2027, 10.20 WIB'), (null, 'Kamu sudah absen')]) {
        const id = 'B_pk_2';
        final absen = Absen(id: Absen.buatId(id, uidPesertaContoh), uid: uidPesertaContoh, pertemuanId: id, mapel: 'pk', fase: 2, kelasAsal: 'A', kelasPertemuan: 'B', lintasKelas: true, waktu: waktu);
        await _pasang(tester, pertemuanId: id, sekarang: sekarang, tambahan: (r) => r.isiAbsenSaya(idProgramContoh, uidPesertaContoh, [absen]));
        expect(find.text(teks), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Absen'), findsNothing);
      }
    });

    testWidgets('abstrak sudah diterima dan absen dibuka lagi: keterangan poin, bukan tombol Absen; selain diterima tombolnya tetap ada (A-199)', (tester) async {
      // A_pu_1 selesai 2 Maret; admin membuka lagi absennya sampai 15 Maret 13.00 WIB.
      final a1 = pertemuanUji('A', 'pu', 1, mulai: DateTime.utc(2027, 3, 2, 3), selesai: DateTime.utc(2027, 3, 2, 4, 30), rekaman: rekamanYoutube, absenDibuka: true, absenSampai: DateTime.utc(2027, 3, 15, 6));
      const teks = 'Poin sudah didapat dari abstrak';
      for (final status in StatusAbstrak.values) {
        final abstrak = Abstrak(id: Abstrak.buatId('A_pu_1', uidPesertaContoh), uid: uidPesertaContoh, pertemuanId: 'A_pu_1', teks: 'Ringkasan pertemuan.', status: status, poin: status == StatusAbstrak.diterima ? 5 : 0);
        final diterima = status == StatusAbstrak.diterima;
        await _pasang(tester, pertemuan: [a1], sekarang: sekarang, tambahan: (r) => r.isiAbstrakSaya(idProgramContoh, uidPesertaContoh, [abstrak]));
        expect(find.text(teks), diterima ? findsOneWidget : findsNothing, reason: status.name);
        expect(find.widgetWithText(FilledButton, 'Absen'), diterima ? findsNothing : findsOneWidget, reason: status.name);
      }
      // Sesudah absennya ditutup, keterangannya tidak perlu lagi: kartu Abstrakmu sudah menyebut poinnya.
      final abstrak = Abstrak(id: Abstrak.buatId('A_pu_1', uidPesertaContoh), uid: uidPesertaContoh, pertemuanId: 'A_pu_1', teks: 'Ringkasan pertemuan.', status: StatusAbstrak.diterima, poin: 5);
      await _pasang(tester, sekarang: sekarang, tambahan: (r) => r.isiAbstrakSaya(idProgramContoh, uidPesertaContoh, [abstrak]));
      expect(find.text(teks), findsNothing);
      expect(find.text('Diterima, +5 poin'), findsOneWidget);
    });

    testWidgets('meninjau abstrak tidak ada di layar ini', (tester) async {
      await _pasang(tester, admin: true);
      expect(find.textContaining('Tinjau'), findsNothing);
      expect(find.text('Tidak sempat hadir? Kirim abstrak'), findsNothing);
    });
  });

  group('admin mengurus tautan, rekaman, dan materi dari halaman pertemuan (c2-22, r3-22)', () {
    final sekarang = DateTime.utc(2027, 3, 15, 5, 20);
    const meet = Meet(id: 'A_pu_2', tautan: tautanMeet);

    testWidgets('Pasang Meet menyimpan atas nama admin', (tester) async {
      final penulis = PenulisPalsu();
      await _pasang(tester, pertemuanId: 'A_pu_2', admin: true, sekarang: sekarang, penulis: penulis);
      await _lihat(tester, find.text('Pasang Meet'));
      await tester.tap(find.text('Pasang Meet'));
      await tester.pumpAndSettle();
      expect(find.text('Tautan Meet: Penalaran Umum, kelas A'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Tautan Meet'), tautanMeet);
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(penulis.meet, [(programId: idProgramContoh, pertemuanId: 'A_pu_2', uid: uidAdminContoh, tautan: tautanMeet)]);
      expect(find.text('Tautan Meet disimpan.'), findsOneWidget);
    });

    testWidgets('Ubah Meet memuat tautan yang terpasang, dan bisa menghapusnya', (tester) async {
      final penulis = PenulisPalsu();
      await _pasang(tester, pertemuanId: 'A_pu_2', admin: true, meet: meet, sekarang: sekarang, penulis: penulis);
      expect(find.text('Pasang Meet'), findsNothing);
      await _lihat(tester, find.text('Ubah Meet'));
      await tester.tap(find.text('Ubah Meet'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, tautanMeet), findsWidgets);
      await tester.tap(find.text('Hapus tautan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await tester.pumpAndSettle();
      expect(penulis.hapus, [(programId: idProgramContoh, pertemuanId: 'A_pu_2')]);
      expect(find.text('Tautan Meet dihapus.'), findsOneWidget);
    });

    testWidgets('selama Meet belum terbaca, tombol pasangnya tidak ada: tautan yang ada akan tertimpa', (tester) async {
      await _pasang(
        tester,
        pertemuanId: 'A_pu_2',
        admin: true,
        sekarang: sekarang,
        tambahan: (r) => r.gagal(KunciRepo.meetPertemuan(idProgramContoh, 'A_pu_2'), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')),
      );
      expect(find.text('Tautan Meet belum bisa dimuat.'), findsOneWidget);
      expect(find.text('Pasang Meet'), findsNothing);
    });

    testWidgets('rekaman bisa diturunkan dari satu pertemuan, juga sesudah program selesai', (tester) async {
      for (final program in [programUji(), programUji(status: StatusProgram.selesai)]) {
        final penulis = PenulisPalsu();
        await _pasang(tester, admin: true, program: program, penulis: penulis);
        await _lihat(tester, find.text('Ubah rekaman dan catatan'));
        await tester.tap(find.text('Ubah rekaman dan catatan'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Tautan rekaman'), '');
        await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
        await tester.pumpAndSettle();
        expect(penulis.rekaman, [(programId: idProgramContoh, pertemuanId: 'A_pu_1', uid: uidAdminContoh, linkRekaman: '', catatan: null)]);
        expect(find.text('Rekaman dan catatan disimpan.'), findsOneWidget);
      }
      await _pasang(tester, pertemuanId: 'A_pk_1', admin: true);
      expect(find.text('Pasang rekaman dan catatan'), findsOneWidget);
    });

    testWidgets('Kelola materi membuka halaman materinya', (tester) async {
      final l = await _pasang(tester, admin: true);
      await _lihat(tester, find.text('Kelola materi'));
      await tester.tap(find.text('Kelola materi'));
      await tester.pumpAndSettle();
      expect(l.lokasi, '/pertemuan/$idProgramContoh/A_pu_1/materi');
    });

    testWidgets('selain admin tidak melihatnya di sini', (tester) async {
      for (final peran in PeranProgram.values) {
        await _pasang(tester, pertemuanId: 'A_pu_2', anggota: anggotaUji(peran), slot: [slotUji('A', 'pu', tentor: [uidPesertaContoh], fasilitator: [uidPesertaContoh])], meet: meet, sekarang: sekarang);
        for (final teks in ['Ubah Meet', 'Pasang rekaman dan catatan', 'Kelola materi']) {
          expect(find.text(teks), findsNothing, reason: '$peran: $teks');
        }
      }
    });
  });

  group('ukuran layar dan skala teks', () {
    final materi = [
      materiUji('A_pu_1', 1, JenisMateri.tautan, judul: 'Latihan soal penalaran umum yang judulnya cukup panjang sekali', url: 'https://contoh.org/soal'),
      materiUji('A_pu_1', 2, JenisMateri.berkas, judul: 'Slide', path: 'materi/$idProgramContoh/A_pu_1/A_pu_1_2.pdf', nama: 'slide-penalaran-umum-pertemuan-pertama.pdf', ukuran: 1500000),
      materiUji('A_pu_1', 3, JenisMateri.catatan, judul: 'Rangkuman', teks: 'Isi **rangkuman** pertemuan.'),
    ];
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await _pasang(
            tester,
            lebar: lebar,
            tinggi: tinggi,
            skala: skala,
            materi: materi,
            absen: [for (var i = 0; i < 5; i++) absenUji('A_pu_1', 'u$i', lintas: i == 2)],
            skor: [for (var i = 0; i < 5; i++) skorUji('u$i', 'Muhammad Rizky Pratama Nugraha $i', 10)],
          );
// Telusuri seluruh halaman bertahap: kepala, formulir abstrak, ketiga materi, dan daftar hadir sampai baris terakhir.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Sesi PU A fase 1',
            'Jadwal',
            'Bawa kalkulator ya',
            'Tonton rekaman (YouTube)',
            'Kirim abstrak',
            'Materi (3)',
            'Latihan soal penalaran umum yang judulnya cukup panjang sekali',
            'slide-penalaran-umum-pertemuan-pertama.pdf · 1,4 MB',
            'Rangkuman',
            'Kehadiran',
            '5 hadir, 1 lintas kelas',
            'Muhammad R.',
            'Lintas kelas',
          ]));
          expect(h.posisiAkhir, h.maksimum);
        });
      }
    }
  });
}
