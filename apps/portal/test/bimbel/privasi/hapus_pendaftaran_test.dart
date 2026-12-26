import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/model.dart' show JenisProgram, StatusPendaftar;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/draf_form.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../daftar/bantu_daftar.dart' show programDaftar, seminarDaftar;
import 'bantu_privasi.dart';

// Pendaftar yang ditolak dan peserta seminar tidak punya keanggotaan, jadi tombol "Keluar dari program" tidak ada untuknya.
// Padahal datanya (foto wajah, alamat, tanggal lahir, jawaban) tetap tersimpan sampai retensi 2 tahun. Tiap pendaftaran di
// "Pendaftaran di program lain" kini punya tombol "Hapus pendaftaran ini" (kontrak 8.2, A-76, A-219).

const String _pidTolak = 'prog-tolak';
const String _pidSeminar = 'seminar-1';

final String _judulTolak = programContoh(id: _pidTolak).judul;

PendaftarProgram _pendaftar(String pid, StatusPendaftar status, {JenisProgram jenis = JenisProgram.bimbel}) =>
    PendaftarProgram(
      uid: uidSaya,
      programId: pid,
      email: 'rani@contoh.id',
      jenis: jenis,
      status: status,
      fotoPath: jenis == JenisProgram.bimbel ? 'foto/$pid/$uidSaya/formal' : '',
      dibuat: DateTime.utc(2027, 1, 10, 3),
      data: pendaftarPeserta().data,
    );

/// Akun tanpa keanggotaan yang ditolak di [_pidTolak].
void _isiDitolak(FakeRepoBimbel repo) {
  repo
    ..isiKeanggotaan(uidSaya, null)
    ..isiProgram(_pidTolak, programContoh(id: _pidTolak))
    ..isiPendaftarSaya(_pidTolak, uidSaya, _pendaftar(_pidTolak, StatusPendaftar.ditolak));
}

Future<HasilPasang> _pasangDitolak(WidgetTester tester, {FakeFungsiBimbel? fungsi, PenyimpanDrafMemori? draf, void Function(FakeRepoBimbel)? tambahIsi, double lebar = 390, double tinggi = 844, double skala = 1.0}) =>
    pasangDataSaya(
      tester,
      isi: (repo) {
        _isiDitolak(repo);
        tambahIsi?.call(repo);
      },
      pendaftaranLama: [pendaftarLama(_pidTolak)],
      fungsi: fungsi,
      lebar: lebar,
      tinggi: tinggi,
      skala: skala,
      tambahan: [if (draf != null) penyimpanDrafProvider.overrideWithValue(draf)],
    );

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Future<void> _tekan(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

final Finder _dialogYa = find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton));

Future<void> _isiKonfirmasi(WidgetTester tester, String kata) async {
  await tester.enterText(find.byType(TextField), kata);
  await tester.pump();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('pendaftar bimbel yang ditolak dan tanpa keanggotaan', () {
    testWidgets('melihat datanya dan tombol Hapus pendaftaran ini, tanpa tombol Keluar dari program', (tester) async {
      await _pasangDitolak(tester);
      expect(find.text('Tidak diterima'), findsWidgets);
      expect(find.text('Hapus pendaftaran ini'), findsOneWidget);
      expect(find.text('Keluar dari program'), findsNothing);
    });

    testWidgets('konfirmasi ketik HAPUS, memanggil keluarProgram dengan programId yang benar, lalu pesan dan draf program itu hilang', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKeluarProgram, {'keluar': true});
      final draf = PenyimpanDrafMemori({
        kunciDrafForm(uid: uidSaya, programId: _pidTolak, peran: 'peserta'): '{"v":1}',
        kunciDrafForm(uid: uidSaya, programId: 'prog-lain', peran: 'peserta'): '{"v":1}',
      });
      final h = await _pasangDitolak(tester, fungsi: fungsi, draf: draf);

      await _tekan(tester, _tombol('Hapus pendaftaran ini'));
      expect(find.text('Hapus pendaftaran ini?'), findsOneWidget);
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(_judulTolak)), findsOneWidget);
      expect(find.textContaining('Ketik HAPUS untuk melanjutkan', findRichText: true), findsWidgets);
      expect(fungsi.panggilanUntuk(Kontrak.callableKeluarProgram), isEmpty);

      await _isiKonfirmasi(tester, 'hapus');
      await tester.tap(_dialogYa);
      await tester.pumpAndSettle();

      final panggilan = fungsi.panggilanUntuk(Kontrak.callableKeluarProgram);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data, {'programId': _pidTolak});
      expect(fungsi.panggilanUntuk(Kontrak.callableBatalDaftarProgram), isEmpty);
      expect(fungsi.kunciPanggilan, [Kontrak.callableKeluarProgram], reason: 'hanya keluarProgram');
      expect(h.lama.hapusDipanggil, 0, reason: 'hapusAkunSaya tidak boleh terpanggil');
      expect(h.auth.keluarDipanggil, 0, reason: 'keluar akun tidak boleh terpanggil');
      expect(find.text('Pendaftaranmu dan datanya di program ini sudah dihapus.'), findsOneWidget);
      expect(draf.isi.keys, [kunciDrafForm(uid: uidSaya, programId: 'prog-lain', peran: 'peserta')]);
    });

    testWidgets('sesudah berhasil, data disegarkan: pendaftaran itu hilang dari daftar', (tester) async {
      FakeRepoBimbel? repo;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableKeluarProgram, (data) {
          // Meniru server: dokumen pendaftar terhapus.
          repo!.isiPendaftarSaya(_pidTolak, uidSaya, null);
          return {'keluar': true};
        });
      await _pasangDitolak(tester, fungsi: fungsi, tambahIsi: (r) => repo = r);
      expect(find.text(_judulTolak), findsWidgets);

      await _tekan(tester, _tombol('Hapus pendaftaran ini'));
      await _isiKonfirmasi(tester, 'HAPUS');
      await tester.tap(_dialogYa);
      await tester.pumpAndSettle();

      expect(find.text('Hapus pendaftaran ini'), findsNothing);
      expect(find.text('Tidak ada pendaftaran di program lain.'), findsOneWidget);
    });

    // Server menghapus dokumen pendaftar lebih dulu, jauh sebelum selesai: baris beserta tombolnya sudah hilang saat ia menjawab.
    Future<void> hapusSampaiBarisHilang(WidgetTester tester, FakeFungsiBimbel fungsi) async {
      final h = await _pasangDitolak(tester, fungsi: fungsi);
      await _tekan(tester, _tombol('Hapus pendaftaran ini'));
      await _isiKonfirmasi(tester, 'HAPUS');
      await tester.tap(_dialogYa);
      await tester.pump();
      h.repo.isiPendaftarSaya(_pidTolak, uidSaya, null);
      await tester.pumpAndSettle();
      expect(find.text('Hapus pendaftaran ini'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    }

    testWidgets('barisnya hilang sebelum server menjawab: pesan berhasil tetap tampil', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKeluarProgram);
      await hapusSampaiBarisHilang(tester, fungsi);
      tahan.complete({'keluar': true});
      await tester.pumpAndSettle();
      expect(find.text('Pendaftaranmu dan datanya di program ini sudah dihapus.'), findsOneWidget);
    });

    testWidgets('barisnya hilang lalu server gagal: galatnya tampil dan menyebut apa yang bisa dilakukan tanpa tombolnya', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKeluarProgram);
      await hapusSampaiBarisHilang(tester, fungsi);
      tahan.completeError(const GalatBimbel(kode: 'internal', pesan: 'Server sedang sibuk. Coba lagi.'));
      await tester.pumpAndSettle();
      expect(
        find.text('Server sedang sibuk. Coba lagi. Bila pendaftarannya sudah tidak ada di Data saya, hubungi panitia supaya sisa datanya ikut dihapus.'),
        findsOneWidget,
      );
    });

    testWidgets('kata yang salah tidak membuka tombol; batal tidak memanggil apa pun', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasangDitolak(tester, fungsi: fungsi);
      await _tekan(tester, _tombol('Hapus pendaftaran ini'));
      await _isiKonfirmasi(tester, 'KELUAR');
      expect(tester.widget<FilledButton>(_dialogYa).onPressed, isNull);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(fungsi.panggilan, isEmpty);
      expect(find.text('Hapus pendaftaran ini'), findsOneWidget);
    });

    testWidgets('galat server tampil sebagai pesan dan tombol bisa dicoba lagi', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKeluarProgram, const GalatBimbel(kode: 'aborted', pesan: 'Server sedang sibuk. Coba lagi.'));
      final draf = PenyimpanDrafMemori({kunciDrafForm(uid: uidSaya, programId: _pidTolak, peran: 'peserta'): '{"v":1}'});
      await _pasangDitolak(tester, fungsi: fungsi, draf: draf);
      await _tekan(tester, _tombol('Hapus pendaftaran ini'));
      await _isiKonfirmasi(tester, 'HAPUS');
      await tester.tap(_dialogYa);
      await tester.pumpAndSettle();
      expect(find.text('Server sedang sibuk. Coba lagi.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_tombol('Hapus pendaftaran ini')).onPressed, isNotNull);
      expect(draf.isi, hasLength(1));
    });

    testWidgets('tombol dinonaktifkan selama proses', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKeluarProgram);
      await _pasangDitolak(tester, fungsi: fungsi);
      await _tekan(tester, _tombol('Hapus pendaftaran ini'));
      await _isiKonfirmasi(tester, 'HAPUS');
      await tester.tap(_dialogYa);
      await tester.pump();
      await tester.pump();
      expect(tester.widget<ButtonStyleButton>(_tombol('Hapus pendaftaran ini')).onPressed, isNull);
      tahan.complete({'keluar': true});
      await tester.pumpAndSettle();
    });

    testWidgets('muat di layar terkecil dengan teks terbesar', (tester) async {
      await _pasangDitolak(tester, lebar: 360, tinggi: 640, skala: 2.0);
      await _tekan(tester, _tombol('Hapus pendaftaran ini'));
      await _isiKonfirmasi(tester, 'salah');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('beberapa pendaftaran dan seminar', () {
    void isiBanyak(FakeRepoBimbel repo, {StatusPendaftar statusSeminar = StatusPendaftar.menunggu}) {
      _isiDitolak(repo);
      repo
        ..isiProgram(_pidSeminar, programContoh(nama: 'seminar lama dengan kuota besar', id: _pidSeminar))
        ..isiPendaftarSaya(_pidSeminar, uidSaya, _pendaftar(_pidSeminar, statusSeminar, jenis: JenisProgram.seminar));
    }

    Future<HasilPasang> pasangBanyak(WidgetTester tester, FakeFungsiBimbel fungsi, {StatusPendaftar statusSeminar = StatusPendaftar.menunggu}) => pasangDataSaya(
      tester,
      isi: (repo) => isiBanyak(repo, statusSeminar: statusSeminar),
      pendaftaranLama: [pendaftarLama(_pidTolak), pendaftarLama(_pidSeminar)],
      fungsi: fungsi,
    );

    // Status apa pun, termasuk yang sudah diterima (juga sesudah hadir) dan yang tidak diterima (A-219).
    for (final status in StatusPendaftar.values) {
      testWidgets('seminar berstatus ${status.name} punya tombol hapus dan memakai keluarProgram, sama dengan bimbel', (tester) async {
        final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKeluarProgram, {'keluar': true});
        final h = await pasangBanyak(tester, fungsi, statusSeminar: status);
        expect(find.text('Hapus pendaftaran ini'), findsNWidgets(2));

        // Urutan daftar menurut id program: prog-tolak lalu seminar-1.
        await _tekan(tester, _tombol('Hapus pendaftaran ini').last);
        await _isiKonfirmasi(tester, 'HAPUS');
        await tester.tap(_dialogYa);
        await tester.pumpAndSettle();
        expect(fungsi.panggilanUntuk(Kontrak.callableKeluarProgram).single.data, {'programId': _pidSeminar});
        expect(find.text('Pendaftaranmu dan datanya di program ini sudah dihapus.'), findsOneWidget);

        await _tekan(tester, _tombol('Hapus pendaftaran ini').first);
        await _isiKonfirmasi(tester, 'HAPUS');
        await tester.tap(_dialogYa);
        await tester.pumpAndSettle();
        expect(fungsi.panggilanUntuk(Kontrak.callableKeluarProgram).last.data, {'programId': _pidTolak});
        expect(fungsi.kunciPanggilan, [Kontrak.callableKeluarProgram, Kontrak.callableKeluarProgram], reason: 'hanya keluarProgram');
        expect(h.lama.hapusDipanggil, 0);
        expect(h.auth.keluarDipanggil, 0);
      });
    }

    testWidgets('dialog seminar dan bimbel menyebut semua yang ikut hilang, dan yang tetap ada', (tester) async {
      await pasangBanyak(tester, FakeFungsiBimbel(), statusSeminar: StatusPendaftar.diterima);
      final judulSeminar = programContoh(nama: 'seminar lama dengan kuota besar', id: _pidSeminar).judul;

      await _tekan(tester, _tombol('Hapus pendaftaran ini').last);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining(
            'Pendaftaranmu di $judulSeminar dan semua datanya di seminar itu (data pendaftaran, jawaban dan berkas yang kamu unggah, '
            'catatan hadir, jawaban formulir kabar, dan sertifikat) dihapus permanen dan tidak bisa dikembalikan. Sertifikat yang '
            'terhapus tidak bisa dibuka atau diverifikasi lagi. Akunmu dan data di profilmu tetap ada.',
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await _tekan(tester, _tombol('Hapus pendaftaran ini').first);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining(
            'Pendaftaranmu di $_judulTolak akan dihapus. Pendaftaran, keanggotaan, poin, riwayat hadir, abstrak, koreksi poin, hadiah poin, foto dan '
            'berkas pendaftaran, jawaban formulir kabar beserta berkasnya, dan sertifikatmu di program ini dihapus permanen dan tidak bisa '
            'dikembalikan. Sertifikat yang terhapus tidak bisa dibuka atau diverifikasi lagi. Hasil tryoutmu tetap tersimpan sampai akunmu dihapus. '
            'Akunmu dan data di profilmu tetap ada.',
          ),
        ),
        findsOneWidget,
      );
    });

    // Kalimat terakhir menjawab yang paling ingin diketahui orangnya: masih bisa kembali atau tidak. Yang ditolak membaca di kartu
    // statusnya bahwa ia tidak bisa mendaftar lagi di program itu, jadi dialognya tidak menyebut mendaftar lagi (A-200).
    for (final (nama, seminar) in [('bimbel', false), ('seminar', true)]) {
      for (final (keadaan, timpa, akhir) in <(String, Map<String, Object?>, String)>[
        ('masih dibuka', {'tutup': DateTime.utc(2027, 3, 20, 16, 59)}, 'Kamu bisa mendaftar lagi sampai 20 Mar 2027, 23.59 WIB.'),
        ('sudah ditutup', {'tutup': DateTime.utc(2027, 3, 1, 16, 59)}, 'Pendaftaran sudah ditutup, jadi kamu tidak bisa mendaftar lagi di program ini.'),
      ]) {
        for (final status in StatusPendaftar.values) {
          testWidgets('dialog $nama, pendaftaran $keadaan, status ${status.name}: kalimat terakhirnya mengikuti', (tester) async {
            final program = seminar ? seminarDaftar(timpa: timpa) : programDaftar(id: _pidTolak, timpa: timpa);
            await pasangDataSaya(
              tester,
              isi: (repo) => repo
                ..isiKeanggotaan(uidSaya, null)
                ..isiProgram(program.id, program)
                ..isiPendaftarSaya(program.id, uidSaya, _pendaftar(program.id, status, jenis: program.jenis)),
              pendaftaranLama: [pendaftarLama(program.id)],
            );
            await _tekan(tester, _tombol('Hapus pendaftaran ini'));
            Finder dialog(String teks) => find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(teks));
            if (status == StatusPendaftar.ditolak) {
              expect(dialog('Akunmu dan data di profilmu tetap ada.'), findsOneWidget);
              expect(dialog('mendaftar lagi'), findsNothing);
            } else {
              expect(dialog('Akunmu dan data di profilmu tetap ada. $akhir'), findsOneWidget);
            }
          });
        }
      }
    }

    testWidgets('dialog seminar muat di layar terkecil dengan teks terbesar', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) => isiBanyak(repo, statusSeminar: StatusPendaftar.diterima),
        pendaftaranLama: [pendaftarLama(_pidTolak), pendaftarLama(_pidSeminar)],
        lebar: 360,
        tinggi: 640,
        skala: 2.0,
      );
      await _tekan(tester, _tombol('Hapus pendaftaran ini').last);
      await _isiKonfirmasi(tester, 'salah');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('anggota program', () {
    testWidgets('pendaftaran program sendiri tidak ditambah tombol: keluar lewat Keluar dari program', (tester) async {
      await pasangDataSaya(tester, isi: isiLengkap);
      expect(find.text('Hapus pendaftaran ini'), findsNothing);
      expect(find.text('Keluar dari program'), findsWidgets);
    });

    testWidgets('anggota dengan pendaftaran ditolak di program lain: hanya yang lain itu punya tombol', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) {
          isiLengkap(repo);
          repo
            ..isiProgram(_pidTolak, programContoh(id: _pidTolak))
            ..isiPendaftarSaya(_pidTolak, uidSaya, _pendaftar(_pidTolak, StatusPendaftar.ditolak));
        },
        pendaftaranLama: [pendaftarLama(_pidTolak), pendaftarLama(idProgramContoh)],
      );
      expect(find.text('Hapus pendaftaran ini'), findsOneWidget);
      expect(find.text('Keluar dari program'), findsWidgets);
    });
  });
}
