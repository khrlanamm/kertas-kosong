import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/providers.dart' show layananAuthProvider;
import 'package:portal/halaman/bimbel/daftar/form/bagian_pertanyaan.dart' show pemilihPdfDaftarProvider;
import 'package:portal/layanan/bimbel/tulis_materi.dart' show BerkasPilihan;
import 'package:portal/util/bimbel/draf_form.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../privasi/bantu_privasi.dart' show AuthLayananPalsu;
import 'bantu_daftar.dart';

// Draf di halaman formulir: draf yang terlalu tua tidak dipulihkan, draf baru diberi stempel jam server, dan catatan
// "disimpan di browser ini" dengan tombol Hapus draf selalu terlihat selama ada draf (bukan hanya saat draf dipulihkan).
// Saat mengubah pendaftaran, draf tidak menimpa data yang dikirim sesudahnya, dan Hapus draf mengembalikan data tersimpan.

final String _kunci = kunciDrafForm(uid: uidPesertaContoh, programId: idProgramContoh, peran: 'peserta');

/// Penyimpan yang menolak semua tulisan, seperti `localStorage` yang diblokir.
class _MemoriTolakTulis extends PenyimpanDrafMemori {
  @override
  void tulis(String kunci, String nilai) {}
}

/// Penyimpan yang melempar saat kuncinya didaftar.
class _MemoriGagalDaftar extends PenyimpanDrafMemori {
  @override
  List<String> kunciBerawalan(String awalan) => throw StateError('penyimpanan diblokir');
}

/// Program contoh dengan satu pertanyaan teks dan satu unggahan PDF wajib.
ProgramBimbel _programBerberkas() => programDaftar(
  timpa: {
    'pendaftaran': {
      'peserta': {
        'info': '',
        'pertanyaan': [
          {'id': 'asal', 'label': 'Asal info', 'jenis': 'teks', 'wajib': false},
          {'id': 'bukti', 'label': 'Bukti', 'jenis': 'berkas', 'wajib': true},
        ],
        'jenjang': ['sma'],
      },
    },
  },
);

/// Pemilih berkas yang selalu memilih satu PDF kecil.
Override _pdfPalsu() {
  final data = Uint8List(64)..setRange(0, 5, ascii.encode('%PDF-'));
  return pemilihPdfDaftarProvider.overrideWithValue(() async => BerkasPilihan(nama: 'bukti.pdf', ukuran: data.length, data: data));
}

Future<Pasangan> _pasang(
  WidgetTester tester, {
  PenyimpanDrafMemori? draf,
  PendaftarProgram? saya,
  ProgramBimbel? program,
  List<Override> tambahan = const [],
}) {
  final p = program ?? programDaftar();
  final repo = FakeRepoBimbel()
    ..isiProgram(p.id, p)
    ..isiPendaftarSaya(p.id, uidPesertaContoh, saya);
  final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'menunggu'});
  return pasangDaftar(
    tester,
    lokasi: '/program/${p.id}/daftar/peserta',
    repo: repo,
    fungsi: fungsi,
    pengguna: penggunaLengkap(),
    draf: draf,
    tambahan: tambahan,
  );
}

String _draf({required DateTime ditulis, String jawaban = 'Draf jawaban', List<String>? berkas}) => jsonEncode({
  'v': 2,
  't': ditulis.millisecondsSinceEpoch,
  'teks': {'asal': jawaban},
  'berkas': ?berkas,
});

/// Pendaftaran akun uji yang dikirim pada [dikirim] dan terakhir disentuh (juga oleh panitia) pada [diperbarui].
PendaftarProgram _tersimpan({required DateTime dikirim, DateTime? diperbarui}) {
  final data = Map<String, dynamic>.from(kasusSah('pendaftar').firstWhere((k) => k.nama == 'peserta dewasa gap year, diterima berkelas').data);
  final isi = Map<String, dynamic>.from(data['data'] as Map);
  isi['setuju'] = {...isi['setuju'] as Map, 'pada': Timestamp.fromDate(dikirim)};
  isi['isian'] = {
    'asal': {'teks': 'Jawaban tersimpan'},
  };
  return PendaftarProgram.dariMap(uidPesertaContoh, {...data, 'data': isi, 'diperbarui': Timestamp.fromDate(diperbarui ?? dikirim)}, programIdInduk: idProgramContoh);
}

Finder get _kolom => find.descendant(of: find.byKey(const ValueKey('pertanyaan-asal')), matching: find.byType(TextField));

String _isiKolom(WidgetTester tester) => tester.widget<TextField>(_kolom).controller!.text;

Future<void> _ketik(WidgetTester tester, String teks) async {
  await tester.ensureVisible(_kolom);
  await tester.enterText(_kolom, teks);
  await tester.pump();
}

void main() {
  setUpAll(siapkanLokal);

  final banner = find.byKey(const ValueKey('banner-draf'));

  group('umur draf saat formulir dibuka', () {
    testWidgets('draf berumur 6 hari masih dipulihkan', (tester) async {
      final draf = PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka.subtract(const Duration(days: 6)))});
      await _pasang(tester, draf: draf);
      expect(_isiKolom(tester), 'Draf jawaban');
      // Nama selalu dari profil, bukan dari draf lama.
      expect(find.text('Nama Dari Draf'), findsNothing);
      expect(banner, findsOneWidget);
    });

    testWidgets('draf berumur 8 hari diabaikan dan dihapus dari browser', (tester) async {
      final draf = PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka.subtract(const Duration(days: 8)))});
      await _pasang(tester, draf: draf);
      expect(_isiKolom(tester), isEmpty);
      expect(find.descendant(of: find.byKey(const ValueKey('ringkasan-akun')), matching: find.text('Rani Contoh')), findsOneWidget);
      expect(banner, findsNothing);
      expect(draf.isi, isEmpty);
    });
  });

  group('Keluar selagi ada jawaban yang belum dikirim (A-200)', () {
    const pesan = 'Draf pendaftaran di browser ini akan dihapus. Pendaftaran yang sudah terkirim tidak berubah.';
    Future<void> tekanKeluar(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(PopupMenuItem<String>), matching: find.text('Keluar')));
      await tester.pumpAndSettle();
    }

    testWidgets('bertanya dulu; Batal membiarkan drafnya', (tester) async {
      final auth = AuthLayananPalsu();
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, draf: draf, tambahan: [layananAuthProvider.overrideWithValue(auth)]);
      await _ketik(tester, 'Dari teman');
      await tester.pump(const Duration(seconds: 2));
      expect(draf.isi, contains(_kunci));

      await tekanKeluar(tester);
      expect(find.text('Keluar sekarang?'), findsOneWidget);
      expect(find.text(pesan), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(auth.keluarDipanggil, 0);
      expect(draf.isi, contains(_kunci));

      await tekanKeluar(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
      await tester.pumpAndSettle();
      expect(auth.keluarDipanggil, 1);
    });

    testWidgets('tanpa draf, atau hanya draf milik akun lain: langsung keluar', (tester) async {
      final auth = AuthLayananPalsu();
      final draf = PenyimpanDrafMemori({kunciDrafForm(uid: 'akun-lain', programId: idProgramContoh, peran: 'peserta'): _draf(ditulis: waktuBuka)});
      await _pasang(tester, draf: draf, tambahan: [layananAuthProvider.overrideWithValue(auth)]);
      await tekanKeluar(tester);
      expect(find.text(pesan), findsNothing);
      expect(auth.keluarDipanggil, 1);
    });

    testWidgets('penyimpanan browser yang gagal dibaca tidak menghalangi Keluar', (tester) async {
      final auth = AuthLayananPalsu();
      await _pasang(tester, draf: _MemoriGagalDaftar(), tambahan: [layananAuthProvider.overrideWithValue(auth)]);
      await tekanKeluar(tester);
      expect(tester.takeException(), isNull);
      expect(auth.keluarDipanggil, 1);
    });
  });

  group('draf saat mengubah pendaftaran', () {
    final dikirim = waktuBuka.subtract(const Duration(days: 2));

    testWidgets('lebih tua dari pengiriman terakhir: diabaikan dan dihapus dari browser', (tester) async {
      final draf = PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka.subtract(const Duration(days: 3)))});
      await _pasang(tester, draf: draf, saya: _tersimpan(dikirim: dikirim));
      expect(_isiKolom(tester), 'Jawaban tersimpan');
      expect(banner, findsNothing);
      expect(draf.isi, isEmpty);
    });

    testWidgets('lebih baru: dipulihkan, juga bila panitia baru saja menulis catatan', (tester) async {
      final draf = PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka.subtract(const Duration(days: 1)))});
      await _pasang(tester, draf: draf, saya: _tersimpan(dikirim: dikirim, diperbarui: waktuBuka.subtract(const Duration(hours: 1))));
      expect(_isiKolom(tester), 'Draf jawaban');
      expect(banner, findsOneWidget);
    });

    testWidgets('jawaban yang dikosongkan di draf tetap kosong', (tester) async {
      final draf = PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka.subtract(const Duration(days: 1)), jawaban: '')});
      await _pasang(tester, draf: draf, saya: _tersimpan(dikirim: dikirim));
      expect(_isiKolom(tester), isEmpty);
      expect(banner, findsOneWidget);
    });

    testWidgets('Hapus draf mengembalikan jawaban tersimpan, dan drafnya benar-benar hilang', (tester) async {
      final draf = PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka.subtract(const Duration(days: 1)))});
      await _pasang(tester, draf: draf, saya: _tersimpan(dikirim: dikirim));
      await ketuk(tester, find.text('Hapus draf'));
      expect(_isiKolom(tester), 'Jawaban tersimpan');
      expect(draf.isi, isEmpty);
      expect(banner, findsNothing);
      expect(find.text('Draf dihapus. Isian kembali ke data yang terakhir tersimpan.'), findsOneWidget);

      await _ketik(tester, 'Jawaban baru');
      expect(draf.isi.containsKey(_kunci), isTrue);
      expect(banner, findsOneWidget);
    });
  });

  group('menyimpan draf', () {
    testWidgets('draf yang ditulis diberi stempel waktu jam server', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, draf: draf);
      await _ketik(tester, 'Draf yang sedang kuketik');
      final tersimpan = jsonDecode(draf.isi[_kunci]!) as Map;
      expect(tersimpan['t'], waktuBuka.millisecondsSinceEpoch);
    });
  });

  group('catatan draf dan tombol Hapus draf', () {
    testWidgets('belum ada draf: tidak ada catatan; sesudah mengetik: catatan dan tombol muncul', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, draf: draf);
      expect(banner, findsNothing);
      expect(find.text('Hapus draf'), findsNothing);

      await _ketik(tester, 'Draf yang sedang kuketik');
      expect(banner, findsOneWidget);
      expect(find.text('Draf disimpan di browser ini.'), findsOneWidget);
      expect(find.textContaining('komputer bersama'), findsOneWidget);
      expect(find.textContaining('7 hari'), findsOneWidget);
      expect(find.text('Hapus draf'), findsOneWidget);
      expect(find.textContaining('tidak ikut tersimpan'), findsNothing);
    });

    testWidgets('draf yang dipulihkan ditandai, dan menyebut apa yang harus diisi lagi', (tester) async {
      const centang = 'Centang persetujuan tidak ikut tersimpan, jadi centang lagi. Hapus draf bila';
      const berkas = 'Berkas yang tadi dipilih dan centang persetujuan tidak ikut tersimpan, jadi isi lagi. Hapus draf bila';
      for (final (program, dipilih, kalimat, bukan) in [
        (programDaftar(), null, centang, berkas),
        // Programnya meminta berkas, tetapi belum ada yang dipilih: berkasnya tidak disebut.
        (_programBerberkas(), null, centang, berkas),
        (_programBerberkas(), <String>[], centang, berkas),
        (_programBerberkas(), ['bukti'], berkas, centang),
      ]) {
        await _pasang(tester, draf: PenyimpanDrafMemori({_kunci: _draf(ditulis: waktuBuka, berkas: dipilih)}), program: program);
        expect(find.text('Isian terakhirmu dipulihkan dari draf di browser ini.'), findsOneWidget);
        expect(find.textContaining(kalimat), findsOneWidget, reason: 'berkas yang pernah dipilih: $dipilih');
        expect(find.textContaining(bukan), findsNothing, reason: 'berkas yang pernah dipilih: $dipilih');
        expect(find.text('Hapus draf'), findsOneWidget);
      }
    });

    testWidgets('berkas dan centang diminta lagi hanya selama belum diisi lagi', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, draf: draf, program: _programBerberkas(), tambahan: [_pdfPalsu()]);
      await _ketik(tester, 'Dari teman');
      await ketuk(tester, find.text('Pilih berkas'));

      Finder kalimat(String teks) => find.descendant(of: banner, matching: find.textContaining(teks));
      Future<void> centang() async {
        for (final k in ['setuju-data', 'setuju-rekaman', 'setuju-kontrak']) {
          await ketuk(tester, find.descendant(of: find.byKey(ValueKey(k)), matching: find.byType(Checkbox)));
        }
      }

      // Tab dimuat ulang: berkasnya dulu yang dipilih lagi, lalu centangnya.
      await _pasang(tester, draf: PenyimpanDrafMemori({...draf.isi}), program: _programBerberkas(), tambahan: [_pdfPalsu()]);
      expect(kalimat('Berkas yang tadi dipilih dan centang persetujuan tidak ikut tersimpan, jadi isi lagi.'), findsOneWidget);
      await ketuk(tester, find.text('Pilih berkas'));
      expect(kalimat('Berkas yang tadi dipilih'), findsNothing);
      expect(kalimat('Centang persetujuan tidak ikut tersimpan, jadi centang lagi.'), findsOneWidget);
      await centang();
      expect(kalimat('tidak ikut tersimpan'), findsNothing);
      expect(kalimat('Hapus draf bila kamu memakai komputer bersama.'), findsOneWidget);

      // Urutan sebaliknya.
      await _pasang(tester, draf: PenyimpanDrafMemori({...draf.isi}), program: _programBerberkas(), tambahan: [_pdfPalsu()]);
      await centang();
      expect(kalimat('Berkas yang tadi dipilih tidak ikut tersimpan, jadi pilih lagi.'), findsOneWidget);
      expect(kalimat('entang persetujuan'), findsNothing);
      await ketuk(tester, find.text('Pilih berkas'));
      expect(kalimat('tidak ikut tersimpan'), findsNothing);
      // Sengaja dibatalkan: tidak diminta lagi oleh spanduk ini.
      await ketuk(tester, find.text('Batal pilih'));
      expect(kalimat('tidak ikut tersimpan'), findsNothing);
    });

    testWidgets('Hapus draf pada draf yang baru diketik menghapusnya dari browser dan menyembunyikan catatan', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, draf: draf);
      await _ketik(tester, 'Draf yang sedang kuketik');
      expect(draf.isi.containsKey(_kunci), isTrue);

      await ketuk(tester, find.text('Hapus draf'));
      expect(draf.isi, isEmpty);
      expect(banner, findsNothing);
      expect(find.text('Draf dihapus dari browser ini.'), findsOneWidget);

      // Mengetik lagi membuat draf baru, dan catatannya muncul lagi.
      await _ketik(tester, 'Draf yang sedang kuketik lagi');
      expect(banner, findsOneWidget);
      expect(draf.isi.containsKey(_kunci), isTrue);
    });

    testWidgets('penyimpanan yang diblokir: tidak ada catatan yang berbohong soal draf tersimpan', (tester) async {
      await _pasang(tester, draf: _MemoriTolakTulis());
      await _ketik(tester, 'Draf yang sedang kuketik');
      expect(banner, findsNothing);
      expect(find.text('Hapus draf'), findsNothing);
    });
  });
}
