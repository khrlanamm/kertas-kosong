import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_pertemuan.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/abstrak.dart' show batasKirimAbstrak;
import 'package:portal/widget/bimbel/bersama/kartu_abstrak.dart';
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_bersama.dart';

// A_pu_1 selesai 2 Maret 2027 11.30 WIB (04.30 UTC) dengan rekaman; abstrakHari 14 jadi batas kirim 16 Maret 2027 04.30 UTC.
final DateTime _selesai = DateTime.utc(2027, 3, 2, 4, 30);

Pertemuan _a1({String rekaman = rekamanYoutube, DateTime? selesai}) =>
    pertemuanUji('A', 'pu', 1, mulai: DateTime.utc(2027, 3, 2, 3), selesai: selesai ?? _selesai, rekaman: rekaman);

TampilProgram _tampil({
  PeranProgram peran = PeranProgram.peserta,
  String? kelas = 'A',
  bool diterima = true,
  bool admin = false,
  bool tanpaAnggota = false,
  ProgramBimbel? program,
}) => TampilProgram(
  program: program ?? programUji(),
  uid: uidPesertaContoh,
  admin: admin,
  anggota: tanpaAnggota ? null : anggotaUji(peran, kelas: kelas, diterima: diterima, tanpaKelas: kelas == null),
);

bool _berhak({TampilProgram? tampil, Pertemuan? pertemuan, List<String> hadir = const [], DateTime? sekarang}) =>
    berhakKirimAbstrak(tampil: tampil ?? _tampil(), pertemuan: pertemuan ?? _a1(), pertemuanDihadiri: hadir, sekarang: sekarang ?? waktuAktif);

Future<Lingkungan> _pasang(
  WidgetTester tester, {
  Keanggotaan? anggota,
  bool admin = false,
  ProgramBimbel? program,
  Pertemuan? pertemuan,
  List<Absen> absenSaya = const [],
  List<Abstrak> abstrak = const [],
  DateTime? sekarang,
  FakeFungsiBimbel? fungsi,
  RepoPengintai? repoLain,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
}) {
  final a = anggota ?? (admin ? null : anggotaUji(PeranProgram.peserta));
  return pasangPertemuan(
    tester,
    (pid, id) => HalamanPertemuan(programId: pid, pertemuanId: id),
    anggota: a,
    admin: admin,
    program: program,
    pertemuan: [pertemuan ?? _a1(), ...pertemuanLengkap().where((p) => p.id != 'A_pu_1')],
    sekarang: sekarang,
    fungsi: fungsi,
    repoLain: repoLain,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
    siapkan: isiDasarPertemuan('A_pu_1', absenSaya: absenSaya, abstrakSaya: abstrak, uid: a?.uid ?? uidAdminContoh),
  );
}

const String _judulKartu = 'Tidak sempat hadir? Kirim abstrak';

Abstrak _abstrak({StatusAbstrak status = StatusAbstrak.diajukan, String teks = 'Ringkasan lama yang sudah dikirim.', String tautan = '', String catatan = '', int poin = 0}) =>
    Abstrak(id: Abstrak.buatId('A_pu_1', uidPesertaContoh), uid: uidPesertaContoh, pertemuanId: 'A_pu_1', teks: teks, tautan: tautan, status: status, catatan: catatan, poin: poin);

String _teks(int n) => List.filled(n, 'a').join();

Finder get _kolomTeks => find.widgetWithText(TextFormField, 'Ringkasan pertemuan');
Finder get _kolomTautan => find.widgetWithText(TextFormField, 'Tautan pendukung (opsional)');

Future<void> _isi(WidgetTester tester, Finder f, String teks) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.enterText(f, teks);
  await tester.pump();
}

Future<void> _tekan(WidgetTester tester, String label) async {
  final f = find.text(label);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
}

void main() {
  setUpAll(siapkanLokal);

  group('berhakKirimAbstrak', () {
    test('semua syarat terpenuhi', () => expect(_berhak(), isTrue));

    test('hanya peserta diterima', () {
      expect(_berhak(tampil: _tampil(diterima: false)), isFalse, reason: 'menunggu');
      expect(_berhak(tampil: _tampil(peran: PeranProgram.tentor, kelas: null)), isFalse, reason: 'tentor');
      expect(_berhak(tampil: _tampil(peran: PeranProgram.fasilitator, kelas: null)), isFalse, reason: 'fasilitator');
      expect(_berhak(tampil: _tampil(admin: true, tanpaAnggota: true)), isFalse, reason: 'admin');
      expect(_berhak(tampil: _tampil(tanpaAnggota: true)), isFalse, reason: 'bukan anggota');
    });

    test('hanya kelas pertemuan sendiri', () {
      expect(_berhak(tampil: _tampil(kelas: 'B')), isFalse);
      expect(_berhak(tampil: _tampil(kelas: null)), isFalse, reason: 'belum dibagi kelas');
    });

    test('pertemuan harus sudah selesai', () {
      expect(_berhak(sekarang: _selesai.subtract(const Duration(minutes: 1))), isFalse);
      expect(_berhak(sekarang: _selesai), isTrue, reason: 'tepat saat selesai');
      expect(_berhak(pertemuan: pertemuanUji('A', 'pu', 1, rekaman: rekamanYoutube)), isFalse, reason: 'belum dijadwalkan');
    });

    test('rekaman harus terisi', () => expect(_berhak(pertemuan: _a1(rekaman: '')), isFalse));

    test('belum absen di pertemuan itu', () {
      expect(_berhak(hadir: ['A_pu_1']), isFalse);
      expect(_berhak(hadir: ['B_pu_1', 'A_pk_1']), isTrue, reason: 'absen di pertemuan lain tidak menghalangi');
    });

    test('dalam abstrakHari hari sejak selesai', () {
      final batas = _selesai.add(const Duration(days: 14));
      expect(_berhak(sekarang: batas), isTrue, reason: 'tepat batas');
      expect(_berhak(sekarang: batas.add(const Duration(minutes: 1))), isFalse);
      final panjang = programUji(poin: const PengaturanPoin(abstrakHari: 30));
      expect(_berhak(tampil: _tampil(program: panjang), sekarang: batas.add(const Duration(days: 5))), isTrue);
      expect(batasKirimAbstrak(_tampil().program, _a1()), batas);
      expect(batasKirimAbstrak(_tampil().program, pertemuanUji('A', 'pu', 1)), isNull);
    });

    test('program harus masih aktif', () {
      expect(_berhak(tampil: _tampil(program: programUji(status: StatusProgram.selesai))), isFalse);
      expect(_berhak(tampil: _tampil(program: programUji(berakhir: DateTime.utc(2027, 3, 10)))), isFalse);
    });
  });

  group('kartu tampil hanya bagi yang berhak', () {
    testWidgets('berhak: formulir dengan penghitung dan poin', (tester) async {
      await _pasang(tester);
      await _lihat(tester, find.text(_judulKartu));
      expect(find.text(_judulKartu), findsOneWidget);
      expect(find.textContaining('kamu dapat 5 poin'), findsOneWidget);
      expect(find.textContaining('Batas kirim 16 Mar 2027'), findsOneWidget);
      expect(find.text('0 dari 1500 karakter (minimal 100)'), findsOneWidget);
      expect(find.text('Kirim abstrak'), findsOneWidget);
    });

    final tidakBerhak = <String, Future<void> Function(WidgetTester)>{
      'kelas lain': (t) => _pasang(t, anggota: anggotaUji(PeranProgram.peserta, kelas: 'B')),
      'belum selesai': (t) => _pasang(t, sekarang: _selesai.subtract(const Duration(minutes: 30))),
      'tanpa rekaman': (t) => _pasang(t, pertemuan: _a1(rekaman: '')),
      'sudah absen': (t) => _pasang(t, absenSaya: [absenUji('A_pu_1', uidPesertaContoh)]),
      'lewat batas hari': (t) => _pasang(t, sekarang: DateTime.utc(2027, 3, 17)),
      'program selesai': (t) => _pasang(t, program: programUji(status: StatusProgram.selesai)),
      'menunggu': (t) => _pasang(t, anggota: anggotaUji(PeranProgram.peserta, diterima: false)),
      'belum dapat kelas': (t) => _pasang(t, anggota: anggotaUji(PeranProgram.peserta, tanpaKelas: true)),
      'tentor': (t) => _pasang(t, anggota: anggotaUji(PeranProgram.tentor)),
      'fasilitator': (t) => _pasang(t, anggota: anggotaUji(PeranProgram.fasilitator)),
      'admin': (t) => _pasang(t, admin: true),
    };
    tidakBerhak.forEach((nama, pasang) {
      testWidgets('tidak berhak: $nama', (tester) async {
        await pasang(tester);
        expect(find.text(_judulKartu), findsNothing);
        expect(find.text('Abstrakmu'), findsNothing);
        expect(find.byType(FormAbstrak), findsNothing);
      });
    });

    testWidgets('memeriksa: indikator hanya untuk pertemuan yang mungkin memenuhi syarat', (tester) async {
      await _pasang(tester, repoLain: RepoPengintai()..tahanAbstrakSaya = true, tunggu: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Memeriksa abstrakmu'), findsOneWidget);
    });

    testWidgets('memeriksa: tidak ada indikator untuk pertemuan tanpa rekaman', (tester) async {
      await _pasang(tester, pertemuan: _a1(rekaman: ''), repoLain: RepoPengintai()..tahanAbstrakSaya = true, tunggu: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Memeriksa abstrakmu'), findsNothing);
    });

    testWidgets('galat membaca abstrak: pesan dan coba lagi', (tester) async {
      final repo = RepoPengintai();
      await _pasang(tester, repoLain: repo);
      repo.gagal(KunciRepo.abstrakSaya(idProgramContoh, uidPesertaContoh), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
      await tester.pumpAndSettle();
      expect(find.text('Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'), findsOneWidget);
      repo.isiAbstrakSaya(idProgramContoh, uidPesertaContoh, const []);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text(_judulKartu), findsOneWidget);
    });
  });

  group('kirim abstrak', () {
    void atur(FakeFungsiBimbel f, {String status = 'diajukan'}) => f.atur(Kontrak.callableKelolaAbstrak, {'status': status}, aksi: Kontrak.aksiKelolaAbstrakKirim);

    testWidgets('mengirim teks dan tautan lewat callable', (tester) async {
      final f = FakeFungsiBimbel();
      atur(f);
      await _pasang(tester, fungsi: f);
      await _isi(tester, _kolomTeks, _teks(120));
      await _isi(tester, _kolomTautan, ' https://contoh.org/ringkasan ');
      expect(find.text('120 dari 1500 karakter (minimal 100)'), findsOneWidget);
      await _tekan(tester, 'Kirim abstrak');
      await tester.pumpAndSettle();
      final p = f.panggilanUntuk(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakKirim).single;
      expect(p.data, {
        'aksi': Kontrak.aksiKelolaAbstrakKirim,
        'programId': idProgramContoh,
        'pertemuanId': 'A_pu_1',
        'teks': _teks(120),
        'tautan': 'https://contoh.org/ringkasan',
      });
      expect(find.text('Abstrak terkirim. Fasilitator kelasmu akan meninjaunya.'), findsOneWidget);
    });

    testWidgets('tautan kosong tidak dikirim sebagai kunci', (tester) async {
      final f = FakeFungsiBimbel();
      atur(f);
      await _pasang(tester, fungsi: f);
      await _isi(tester, _kolomTeks, _teks(100));
      await _tekan(tester, 'Kirim abstrak');
      await tester.pumpAndSettle();
      final data = f.panggilanUntuk(Kontrak.callableKelolaAbstrak).single.data;
      expect(data.containsKey('tautan'), isFalse);
    });

    testWidgets('teks dihitung setelah dipangkas', (tester) async {
      final f = FakeFungsiBimbel();
      atur(f);
      await _pasang(tester, fungsi: f);
      await _isi(tester, _kolomTeks, '${_teks(99)}   \n ');
      expect(find.text('99 dari 1500 karakter (minimal 100)'), findsOneWidget);
      await _tekan(tester, 'Kirim abstrak');
      expect(find.text('Abstrak minimal 100 karakter.'), findsOneWidget);
      expect(f.panggilan, isEmpty);
    });

    testWidgets('terlalu panjang ditolak di klien', (tester) async {
      final f = FakeFungsiBimbel();
      await _pasang(tester, fungsi: f);
      await _isi(tester, _kolomTeks, _teks(1501));
      await _tekan(tester, 'Kirim abstrak');
      expect(find.text('Abstrak maksimal 1500 karakter.'), findsOneWidget);
      expect(f.panggilan, isEmpty);
    });

    testWidgets('tautan yang tidak sah ditolak di klien', (tester) async {
      final f = FakeFungsiBimbel();
      await _pasang(tester, fungsi: f);
      await _isi(tester, _kolomTeks, _teks(120));
      await _isi(tester, _kolomTautan, 'http://contoh.org/x');
      await _tekan(tester, 'Kirim abstrak');
      expect(find.text('Tautan harus diawali https:// dan berupa alamat situs yang sah.'), findsOneWidget);
      expect(f.panggilan, isEmpty);
    });

    testWidgets('selama mengirim tombol dan kolom dinonaktifkan', (tester) async {
      final f = FakeFungsiBimbel();
      final c = f.tahan(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakKirim);
      await _pasang(tester, fungsi: f);
      await _isi(tester, _kolomTeks, _teks(120));
      await _tekan(tester, 'Kirim abstrak');
      expect(find.text('Mengirim'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Mengirim')).onPressed, isNull);
      expect(tester.widget<TextField>(find.descendant(of: _kolomTeks, matching: find.byType(TextField))).enabled, isFalse);
      c.complete({'status': 'diajukan'});
      await tester.pumpAndSettle();
      expect(find.text('Kirim abstrak'), findsOneWidget);
      expect(f.panggilan, hasLength(1));
    });

    testWidgets('galat server tampil sebagai pesan dan tombol aktif lagi', (tester) async {
      final f = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaAbstrak, const GalatBimbel(kode: 'failed-precondition', pesan: 'Batas waktu kirim abstrak sudah lewat.'), aksi: Kontrak.aksiKelolaAbstrakKirim);
      await _pasang(tester, fungsi: f);
      await _isi(tester, _kolomTeks, _teks(120));
      await _tekan(tester, 'Kirim abstrak');
      await tester.pumpAndSettle();
      expect(find.text('Batas waktu kirim abstrak sudah lewat.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Kirim abstrak')).onPressed, isNotNull);
    });
  });

  group('abstrak sendiri', () {
    void atur(FakeFungsiBimbel f) => f.atur(Kontrak.callableKelolaAbstrak, {'status': 'diajukan'}, aksi: Kontrak.aksiKelolaAbstrakKirim);

    testWidgets('diajukan: tampil dengan status dan bisa diubah', (tester) async {
      final f = FakeFungsiBimbel();
      atur(f);
      await _pasang(tester, fungsi: f, abstrak: [_abstrak(tautan: 'https://contoh.org/ringkasan')]);
      await _lihat(tester, find.text('Abstrakmu'));
      expect(find.text('Abstrakmu'), findsOneWidget);
      expect(find.text('Diajukan, menunggu tinjauan'), findsOneWidget);
      expect(find.text('Ringkasan lama yang sudah dikirim.'), findsOneWidget);
      expect(find.text('Tautan: contoh.org'), findsOneWidget);
      expect(find.text(_judulKartu), findsNothing);

      await _tekan(tester, 'Ubah abstrak');
      expect(find.text('Simpan perubahan'), findsOneWidget);
      // Formulir terisi dengan abstrak lama.
      expect(tester.widget<TextField>(find.descendant(of: _kolomTeks, matching: find.byType(TextField))).controller!.text, 'Ringkasan lama yang sudah dikirim.');
      await _isi(tester, _kolomTeks, _teks(130));
      await _tekan(tester, 'Simpan perubahan');
      await tester.pumpAndSettle();
      final data = f.panggilanUntuk(Kontrak.callableKelolaAbstrak).single.data;
      expect(data['teks'], _teks(130));
      expect(data['tautan'], 'https://contoh.org/ringkasan');
      // Formulir menutup setelah berhasil.
      expect(find.text('Simpan perubahan'), findsNothing);
    });

    testWidgets('batal mengubah menutup formulir tanpa mengirim', (tester) async {
      final f = FakeFungsiBimbel();
      await _pasang(tester, fungsi: f, abstrak: [_abstrak()]);
      await _tekan(tester, 'Ubah abstrak');
      await _tekan(tester, 'Batal');
      expect(find.text('Simpan perubahan'), findsNothing);
      expect(find.text('Ubah abstrak'), findsOneWidget);
      expect(f.panggilan, isEmpty);
    });

    testWidgets('diterima: poin tampil dan tidak bisa diubah', (tester) async {
      await _pasang(tester, abstrak: [_abstrak(status: StatusAbstrak.diterima, poin: 7)]);
      await _lihat(tester, find.text('Abstrakmu'));
      expect(find.text('Diterima, +7 poin'), findsOneWidget);
      expect(find.text('Ubah abstrak'), findsNothing);
      expect(find.text('Batas waktu mengubah abstrak sudah lewat.'), findsNothing);
    });

    testWidgets('diterima dengan poin tersimpan 0: tampil +0, bukan poin program sekarang (5)', (tester) async {
      // Abstrak diterima saat poin.abstrak masih 0, lalu pengaturan diubah menjadi 5: yang diberikan tetap 0.
      await _pasang(tester, abstrak: [_abstrak(status: StatusAbstrak.diterima)]);
      await _lihat(tester, find.text('Abstrakmu'));
      expect(find.text('Diterima, +0 poin'), findsOneWidget);
      expect(find.textContaining('+5 poin'), findsNothing);
    });

    testWidgets('ditolak: catatan peninjau dan kirim ulang', (tester) async {
      final f = FakeFungsiBimbel();
      atur(f);
      await _pasang(tester, fungsi: f, abstrak: [_abstrak(status: StatusAbstrak.ditolak, catatan: 'Kurang rinci.')]);
      await _lihat(tester, find.text('Abstrakmu'));
      expect(find.text('Ditolak'), findsOneWidget);
      expect(find.text('Catatan peninjau: Kurang rinci.'), findsOneWidget);
      await _tekan(tester, 'Perbaiki dan kirim ulang');
      await _isi(tester, _kolomTeks, _teks(150));
      await _tekan(tester, 'Simpan perubahan');
      await tester.pumpAndSettle();
      expect(f.panggilanUntuk(Kontrak.callableKelolaAbstrak), hasLength(1));
    });

    testWidgets('lewat batas waktu: tampil tetapi tidak bisa diubah', (tester) async {
      await _pasang(tester, abstrak: [_abstrak()], sekarang: DateTime.utc(2027, 3, 17));
      await _lihat(tester, find.text('Abstrakmu'));
      expect(find.text('Abstrakmu'), findsOneWidget);
      expect(find.text('Ubah abstrak'), findsNothing);
      expect(find.text('Batas waktu mengubah abstrak sudah lewat.'), findsOneWidget);
    });

    testWidgets('tautan abstrak dibuka setelah peringatan', (tester) async {
      final l = await _pasang(tester, abstrak: [_abstrak(tautan: 'https://contoh.org/ringkasan')]);
      await _tekan(tester, 'Tautan: contoh.org');
      await tester.pumpAndSettle();
      expect(find.text('Buka situs di luar portal?'), findsOneWidget);
      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();
      expect(l.dibuka, ['https://contoh.org/ringkasan']);
    });

    testWidgets('tautan abstrak yang tidak sah tidak punya tombol', (tester) async {
      await _pasang(tester, abstrak: [_abstrak(tautan: 'http://contoh.org/x')]);
      await _lihat(tester, find.text('Abstrakmu'));
      expect(find.text('Tautan tidak valid.'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('formulir ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          await _lihat(tester, find.text(_judulKartu));
          await _isi(tester, _kolomTeks, _teks(30));
          expect(tester.takeException(), isNull);
        });
        testWidgets('abstrak ditolak ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await _pasang(
            tester,
            lebar: lebar,
            tinggi: tinggi,
            skala: skala,
            abstrak: [_abstrak(status: StatusAbstrak.ditolak, catatan: 'Catatan peninjau yang cukup panjang supaya baris membungkus di layar sempit dengan teks besar.', tautan: 'https://contoh.org/ringkasan')],
          );
          await _lihat(tester, find.text('Abstrakmu'));
          await _tekan(tester, 'Perbaiki dan kirim ulang');
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}

Future<void> _lihat(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
}
