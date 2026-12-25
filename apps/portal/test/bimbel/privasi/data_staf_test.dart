import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/halaman/bimbel/privasi/aksi_akun.dart' show akibatSoal;
import 'package:portal/halaman/bimbel/privasi/bagian_data.dart' show namaMapel;

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_privasi.dart';
import '../bantu/bantu_telusur.dart';

// Data saya menjanjikan "semua data tentangmu". Untuk tentor dan fasilitator itu juga berarti namanya di daftar tim
// pengajar (terbaca semua akun portal) dan soal bank yang ditulisnya (kontrak bagian 12). Keduanya tampil dan ikut diunduh.
// Materi tidak bisa dihitung per penulis tanpa kueri baru (rules mewajibkan `where pertemuanId`), jadi disebut terus terang.

const String _teksGagal = 'Bagian ini belum bisa dimuat. Periksa koneksi lalu coba lagi.';

final Slot _slotA = Slot(
  id: 'A_pu',
  kelas: 'A',
  mapel: 'pu',
  tentor: [Orang(uid: uidSaya, nama: 'Tentor Contoh')],
  tentorUid: [uidSaya],
  fasilitator: const [Orang(uid: 'uid-fasil', nama: 'Fasilitator Lain')],
  fasilitatorUid: const ['uid-fasil'],
);
final Slot _slotB = Slot(
  id: 'B_pk',
  kelas: 'B',
  mapel: 'pk',
  tentor: [const Orang(uid: 'uid-lain', nama: 'Orang Lain'), Orang(uid: uidSaya, nama: 'Tentor Contoh')],
  tentorUid: ['uid-lain', uidSaya],
);
const Slot _slotLain = Slot(id: 'A_pm', kelas: 'A', mapel: 'pm', tentor: [Orang(uid: 'uid-lain', nama: 'Orang Lain')], tentorUid: ['uid-lain']);
final Slot _slotFasilitator = Slot(
  id: 'A_pk',
  kelas: 'A',
  mapel: 'pk',
  tentor: const [Orang(uid: 'uid-lain', nama: 'Orang Lain')],
  tentorUid: const ['uid-lain'],
  fasilitator: [Orang(uid: uidSaya, nama: 'Fasilitator Contoh')],
  fasilitatorUid: [uidSaya],
);

List<SoalBank> _soal() => [
  soalBankContoh(nama: 'pilihan ganda draf'),
  soalBankContoh(nama: 'pilihan ganda kompleks diajukan'),
  soalBankContoh(nama: 'benar-salah'),
  soalBankContoh(nama: 'disetujui dengan stimulus dan jejak pemakaian'),
];

void _isiTentor(FakeRepoBimbel repo, {bool diterima = true, bool soal = true}) {
  final anggota = diterima ? anggotaDiterima(PeranProgram.tentor, uid: uidSaya) : anggotaMenunggu(PeranProgram.tentor, uid: uidSaya);
  isiLengkap(repo, anggota: anggota, pendaftar: pendaftarTentor());
  repo.isiSlot(idProgramContoh, [_slotA, _slotB, _slotLain]);
  if (soal) repo.isiBankSoalSaya(uidSaya, _soal());
}

void _isiFasilitator(FakeRepoBimbel repo) {
  isiLengkap(repo, anggota: anggotaDiterima(PeranProgram.fasilitator, uid: uidSaya), pendaftar: pendaftarTentor());
  repo.isiSlot(idProgramContoh, [_slotFasilitator, _slotLain]);
  repo.isiBankSoalSaya(uidSaya, const []);
}

final String _mapelPu = namaMapel('pu', programContoh());
final String _mapelPk = namaMapel('pk', programContoh());

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Future<void> _tekan(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  const judulTim = 'Nama di tim pengajar';
  const judulSoal = 'Soal bank yang kamu tulis';

  group('tampilan', () {
    testWidgets('tentor diterima: namanya di tiap slot yang ia pegang dan ringkasan soal banknya', (tester) async {
      await pasangDataSaya(tester, isi: _isiTentor);
      expect(find.text(judulTim), findsOneWidget);
      expect(find.text('Kelas A, $_mapelPu'), findsOneWidget);
      expect(find.text('Kelas B, $_mapelPk'), findsOneWidget);
      expect(find.textContaining('Tampil sebagai "Tentor Contoh"'), findsNWidgets(2));
      // Penjelasannya benar juga untuk staf yang tidak mengizinkan nama lengkapnya tampil (A-219).
      expect(find.textContaining('Nama lengkap hanya tampil bila kamu mengizinkannya'), findsOneWidget);
      // Slot yang bukan miliknya dan nama orang lain tidak tampil.
      expect(find.textContaining('Orang Lain'), findsNothing);
      expect(find.textContaining('Fasilitator Lain'), findsNothing);

      expect(find.text(judulSoal), findsOneWidget);
      expect(find.text('Total 4 soal'), findsOneWidget);
      expect(find.text('Draf 2 · Diajukan 1 · Disetujui 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fasilitator diterima: nama di tim pengajar, tanpa bagian soal bank', (tester) async {
      await pasangDataSaya(tester, isi: _isiFasilitator);
      expect(find.text(judulTim), findsOneWidget);
      expect(find.textContaining('Tampil sebagai "Fasilitator Contoh"'), findsOneWidget);
      expect(find.text(judulSoal), findsNothing);
    });

    testWidgets('tentor yang masih menunggu belum ada di slot, soal bank lamanya tetap dihitung', (tester) async {
      await pasangDataSaya(tester, isi: (repo) => _isiTentor(repo, diterima: false));
      expect(find.text('Namamu belum ada di daftar tim pengajar mana pun.'), findsOneWidget);
      expect(find.text('Total 4 soal'), findsOneWidget);
    });

    testWidgets('tentor tanpa soal bank: pesan kosong', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) {
          _isiTentor(repo, soal: false);
          repo.isiBankSoalSaya(uidSaya, const []);
        },
      );
      expect(find.text('Kamu belum menulis soal bank.'), findsOneWidget);
    });

    testWidgets('admin dan bekas admin dengan soal bank melihat dan mengunduhnya', (tester) async {
      final h = await pasangDataSaya(
        tester,
        admin: true,
        isi: (repo) {
          isiKosong(repo);
          repo.isiBankSoalSaya(uidSaya, _soal());
        },
      );
      expect(find.text(judulSoal), findsOneWidget);
      expect(find.text(judulTim), findsNothing);
      await _tekan(tester, _tombol('Unduh data saya'));
      expect((jsonDecode(h.unduhan.daftar.single.isi) as Map<String, dynamic>)['soalBank'], hasLength(4));

      await pasangDataSaya(
        tester,
        isi: (repo) {
          isiKosong(repo);
          repo.isiBankSoalSaya(uidSaya, _soal());
        },
      );
      expect(find.text(judulSoal), findsOneWidget);
    });

    testWidgets('peserta, admin, dan akun tanpa keanggotaan tidak melihat bagian ini', (tester) async {
      await pasangDataSaya(tester, isi: isiLengkap);
      expect(find.text(judulTim), findsNothing);
      expect(find.text(judulSoal), findsNothing);
      await pasangDataSaya(tester, isi: (repo) => isiKosong(repo));
      expect(find.text(judulTim), findsNothing);
      expect(find.text(judulSoal), findsNothing);
      await pasangDataSaya(tester, isi: (repo) => isiKosong(repo), admin: true);
      expect(find.text(judulTim), findsNothing);
      expect(find.text(judulSoal), findsNothing);
    });

    testWidgets('kalimat pembuka menyebut data yang ada, dan materi disebut terus terang', (tester) async {
      await pasangDataSaya(tester, isi: isiLengkap);
      expect(find.textContaining('Soal bank yang kamu tulis ikut ditampilkan'), findsOneWidget);
      expect(find.textContaining('Materi yang kamu tulis sebagai tentor'), findsOneWidget);
      expect(find.textContaining('semua data tentangmu'), findsNothing);
    });

    testWidgets('soal bank gagal dimuat: pesan galat hanya di bagian itu', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) {
          _isiTentor(repo);
          repo.gagal(KunciRepo.bankSoalSaya(uidSaya), Exception('x'));
        },
      );
      expect(find.text(judulSoal), findsOneWidget);
      expect(find.text(_teksGagal), findsOneWidget);
      expect(find.textContaining('Tampil sebagai "Tentor Contoh"'), findsNWidgets(2));
    });

    for (final (lebar, tinggi) in ukuranLayar) {
      testWidgets('tanpa overflow ${lebar.toInt()}x${tinggi.toInt()} skala 2.0', (tester) async {
        await pasangDataSaya(tester, isi: _isiTentor, lebar: lebar, tinggi: tinggi, skala: 2.0);
        // Telusuri seluruh halaman bertahap: bagian khusus staf ada di tengah, tindakan di paling bawah.
        final h = await telusuriSemua(tester);
        expect(h.teks, containsAll([
          'Semua datamu di portal',
          'Keanggotaan program',
          'Tentor',
          judulTim,
          judulSoal,
          'Kelola datamu',
          'Hapus akun saya',
        ]));
      });
    }
  });

  // Server menghapus draf dan soal perlu revisi, dan melepas nama dari yang lain (kontrak 8.10). Tulisan itu hasil kerja, jadi
  // tentornya diberi tahu sebelum terlambat.
  group('nasib soal bank dan materi di dialog penghapusan', () {
    SoalBank soal(StatusBank status, {String id = 's', String pid = idProgramContoh}) => SoalBank.dariMap(id, {'status': status.nilai, 'programId': pid});
    const hilang = 'soal bank milikmu yang masih draf atau perlu revisi ikut terhapus';
    const ikut = '$hilang; ajukan dulu bila masih ingin dipakai panitia.';
    const simpan = '$hilang; isinya bisa kamu simpan dulu lewat Unduh data saya.';
    const tetap = 'Soal yang sudah diajukan atau disetujui tetap ada tanpa namamu.';
    const materi = 'Materi yang kamu unggah tetap ada tanpa namamu.';
    Finder diDialog(String teks) => find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(teks));

    Future<void> batal(WidgetTester tester) async {
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
    }

    test('akibatSoal', () {
      expect(akibatSoal(const [], bisaAjukan: true), '');
      expect(akibatSoal([soal(StatusBank.draf), soal(StatusBank.perluRevisi)], bisaAjukan: true), '2 $ikut');
      expect(akibatSoal([soal(StatusBank.draf), soal(StatusBank.perluRevisi)], bisaAjukan: false), '2 $simpan');
      expect(akibatSoal([soal(StatusBank.disetujui)], bisaAjukan: false), tetap);
      expect(akibatSoal([soal(StatusBank.diajukan), soal(StatusBank.draf)], bisaAjukan: true), '1 $ikut $tetap');
    });

    void isiSoalDuaProgram(FakeRepoBimbel repo) {
      _isiTentor(repo, soal: false);
      repo.isiKeanggotaan(
        uidSaya,
        const Keanggotaan(uid: uidSaya, programId: idProgramContoh, peran: PeranProgram.tentor, status: StatusPendaftar.diterima, mapel: ['pu'], nama: 'Rani Contoh'),
      );
      repo.isiBankSoalSaya(uidSaya, [
        soal(StatusBank.draf, id: 's1'),
        soal(StatusBank.perluRevisi, id: 's2'),
        soal(StatusBank.draf, id: 's3', pid: 'prog-lama'),
        soal(StatusBank.disetujui, id: 's4'),
      ]);
    }

    testWidgets('Keluar dari program menghitung soal program itu, Hapus akun menghitung semuanya', (tester) async {
      await pasangDataSaya(tester, isi: isiSoalDuaProgram);
      await _tekan(tester, _tombol('Keluar dari program'));
      expect(diDialog('dibuka atau diverifikasi lagi. 2 $ikut $tetap $materi Hasil tryoutmu'), findsOneWidget);
      await batal(tester);
      await _tekan(tester, _tombol('Hapus akun saya'));
      expect(diDialog('tidak bisa dikembalikan. 3 $ikut $tetap'), findsOneWidget);
    });

    testWidgets('Hapus pendaftaran ini di program lama menghitung soal program lama itu', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) {
          isiSoalDuaProgram(repo);
          repo
            ..isiProgram('prog-lama', programContoh(id: 'prog-lama'))
            ..isiPendaftarSaya('prog-lama', uidSaya, pendaftarPeserta(pid: 'prog-lama', peran: PeranProgram.tentor));
        },
        pendaftaranLama: [pendaftarLama('prog-lama')],
      );
      await _tekan(tester, _tombol('Hapus pendaftaran ini'));
      expect(diDialog('1 $ikut $materi'), findsOneWidget);
      expect(diDialog(tetap), findsNothing);
    });

    // Halaman Soal saya hanya membuka pengajuan bagi tentor yang diterima, punya mapel, dan programnya masih berjalan.
    for (final (nama, ubah) in <(String, void Function(FakeRepoBimbel))>[
      ('programnya sudah selesai', (repo) => repo.isiProgram(idProgramContoh, ProgramBimbel.dariMap(idProgramContoh, {...kasusSah('program').first.data, 'status': 'selesai'}))),
      ('ia dikembalikan ke menunggu', (repo) => repo.isiKeanggotaan(uidSaya, anggotaMenunggu(PeranProgram.tentor, uid: uidSaya))),
      ('mapelnya sudah dilepas', (repo) => repo.isiKeanggotaan(uidSaya, anggotaDiterima(PeranProgram.tentor, uid: uidSaya))),
    ]) {
      testWidgets('$nama: soal tidak bisa diajukan lagi, jadi yang disarankan menyimpan isinya', (tester) async {
        await pasangDataSaya(
          tester,
          isi: (repo) {
            isiSoalDuaProgram(repo);
            ubah(repo);
          },
        );
        for (final (tombol, jumlah) in [('Keluar dari program', 2), ('Hapus akun saya', 3)]) {
          await _tekan(tester, _tombol(tombol));
          expect(diDialog('$jumlah $simpan $tetap'), findsOneWidget, reason: tombol);
          await batal(tester);
        }
      });
    }

    testWidgets('daftar soal gagal dimuat: tentor tetap diberi tahu, tanpa jumlah', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) {
          _isiTentor(repo);
          repo.gagal(KunciRepo.bankSoalSaya(uidSaya), Exception('x'));
        },
      );
      for (final tombol in ['Keluar dari program', 'Hapus akun saya']) {
        await _tekan(tester, _tombol(tombol));
        expect(diDialog('Soal bank milikmu yang masih draf atau perlu revisi ikut terhapus. $tetap'), findsOneWidget, reason: tombol);
        await batal(tester);
      }
    });

    testWidgets('peserta tidak melihat kalimat soal dan materi', (tester) async {
      await pasangDataSaya(tester, isi: isiLengkap);
      for (final tombol in ['Keluar dari program', 'Hapus akun saya']) {
        await _tekan(tester, _tombol(tombol));
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(diDialog('oal bank'), findsNothing);
        expect(diDialog('Materi'), findsNothing);
        await batal(tester);
      }
    });

    testWidgets('muat di layar 320x568 dengan teks terbesar', (tester) async {
      await pasangDataSaya(tester, isi: isiSoalDuaProgram, lebar: 320, tinggi: 568, skala: 2.0);
      for (final tombol in ['Keluar dari program', 'Hapus akun saya']) {
        await _tekan(tester, _tombol(tombol));
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(tester.takeException(), isNull);
        await batal(tester);
      }
    });
  });

  group('unduhan JSON', () {
    testWidgets('memuat nama di tim pengajar dan isi soal bank, tanpa uid atau nama penulis', (tester) async {
      final h = await pasangDataSaya(tester, isi: _isiTentor);
      await _tekan(tester, _tombol('Unduh data saya'));
      final j = jsonDecode(h.unduhan.daftar.single.isi) as Map<String, dynamic>;

      final tim = (j['namaDiTimPengajar'] as List).cast<Map<String, dynamic>>();
      expect(tim.map((e) => e['slotId']), ['A_pu', 'B_pk']);
      expect(tim.first, {'slotId': 'A_pu', 'kelas': 'A', 'mapel': 'pu', 'peran': 'tentor', 'namaTampil': 'Tentor Contoh'});

      final soal = (j['soalBank'] as List).cast<Map<String, dynamic>>();
      expect(soal, hasLength(4));
      expect(soal.first['id'], 'soal-1');
      expect(soal.first['status'], 'draf');
      expect(soal.first['teks'], 'Berapakah 2 + 2?');
      expect(soal.first['kunci'], 'B');
      expect(soal.first['pembahasan'], isNotEmpty);

      final semua = jsonEncode(j);
      expect(semua, isNot(contains('uid-tentor-1')));
      expect(semua, isNot(contains('Budi Contoh')));
      expect(semua, isNot(contains('uid-lain')));
      expect(j['bagianGagalDimuat'], isEmpty);
    });

    testWidgets('akun lain mendapat daftar kosong, dan bagian yang gagal dicatat', (tester) async {
      final h = await pasangDataSaya(tester, isi: isiLengkap);
      await _tekan(tester, _tombol('Unduh data saya'));
      final j = jsonDecode(h.unduhan.daftar.single.isi) as Map<String, dynamic>;
      expect(j['namaDiTimPengajar'], isEmpty);
      expect(j['soalBank'], isEmpty);

      final g = await pasangDataSaya(
        tester,
        isi: (repo) {
          _isiTentor(repo);
          repo.gagal(KunciRepo.bankSoalSaya(uidSaya), Exception('x'));
        },
      );
      await _tekan(tester, _tombol('Unduh data saya'));
      expect(find.text('Ada bagian yang gagal dimuat dan tidak ikut diunduh.'), findsOneWidget);
      final gagal = jsonDecode(g.unduhan.daftar.single.isi) as Map<String, dynamic>;
      expect(gagal.containsKey('soalBank'), isFalse);
      expect(gagal['bagianGagalDimuat'], ['soalBank']);
    });

    testWidgets('unduhan menunggu sampai slot dan soal bank selesai dimuat', (tester) async {
      await pasangDataSaya(
        tester,
        soalBankMemuat: true,
        isi: (repo) {
          _isiTentor(repo, soal: false); // soal bank belum diisi: masih memuat
        },
      );
      expect(tester.widget<ButtonStyleButton>(_tombol('Unduh data saya').first).onPressed, isNull);
      expect(find.text('Tombol unduh aktif setelah semua bagian selesai dimuat.'), findsOneWidget);
    });
  });
}
