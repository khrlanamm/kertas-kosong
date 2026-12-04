import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/halaman/bimbel/admin/kabar/hasil_kabar.dart' show pengunduhByteProvider;
import 'package:portal/halaman/bimbel/privasi/bagian_data.dart';
import 'package:portal/halaman/bimbel/privasi/kabar_saya.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../kabar/bantu_kabar.dart' show formulirKabarContoh;
import 'bantu_privasi.dart';

// Data saya memuat semua data kabar milik akun (jawaban formulir beserta keterangan berkasnya, dan catatan baca kabar) serta
// bukti media sosial pendaftaran. Gambar dan isi berkas hanya diambil dari server saat tombol ditekan dan tidak ikut unduhan.

const String _teksGagal = 'Bagian ini belum bisa dimuat. Periksa koneksi lalu coba lagi.';
const String _pidLain = 'seminar-1';
const String _jalurBerkas = 'jawaban/prog-uji-2027/uid-peserta-2/snbp_bukti';

final Kabar _snbp = Kabar(
  id: 'snbp',
  programId: idProgramContoh,
  judul: 'Pendataan SNBP',
  isi: 'Isi formulir',
  jenis: JenisKabar.formulir,
  mulai: DateTime.utc(2027, 3, 1),
  status: StatusKabar.terbit,
  formulir: formulirKabarContoh,
  jumlahJawaban: 1,
);

final JawabanKabar _jawabanSnbp = JawabanKabar(
  id: 'snbp_$uidSaya',
  uid: uidSaya,
  kabarId: 'snbp',
  isian: const {
    'status': IsianKabar.pilihan(['ya']),
    'kampus': IsianKabar.teks('Universitas Contoh'),
    'bukti': IsianKabar.berkas(BerkasJawaban(nama: 'bukti.pdf', tipe: 'application/pdf', ukuran: 2048, path: _jalurBerkas)),
  },
  dikirim: DateTime.utc(2027, 3, 2, 3),
  diperbarui: DateTime.utc(2027, 3, 4, 3),
);

/// Jawaban di program tempat saya hanya mendaftar (belum diterima): kabarnya tidak boleh dibaca.
final JawabanKabar _jawabanLain = JawabanKabar(
  id: 'hadir_$uidSaya',
  uid: uidSaya,
  kabarId: 'hadir',
  isian: const {
    'datang': IsianKabar.pilihan(['y1']),
  },
  dikirim: DateTime.utc(2027, 3, 1, 3),
  diperbarui: DateTime.utc(2027, 3, 1, 3),
);

final BacaanKabar _bacaan = BacaanKabar(terakhirDilihat: DateTime.utc(2027, 3, 10, 3), dikonfirmasi: const ['$idProgramContoh/info-1', '_/libur']);

void _isi(FakeRepoBimbel repo, {Map<PlatformSosmed, String> bukti = const {}, Map<PlatformSosmed, String> buktiLain = const {}}) {
  isiLengkap(repo, pendaftar: pendaftarPeserta(bukti: bukti));
  repo
    ..isiKabarProgram(idProgramContoh, [_snbp])
    ..isiJawabanSaya(idProgramContoh, uidSaya, [_jawabanSnbp])
    ..isiBacaanKabar(uidSaya, _bacaan)
    ..isiProgram(_pidLain, programContoh(id: _pidLain))
    ..isiPendaftarSaya(_pidLain, uidSaya, pendaftarPeserta(pid: _pidLain, status: StatusPendaftar.menunggu, foto: '', bukti: buktiLain))
    // Terisi di repo, tetapi Data saya tidak boleh membacanya: saya bukan anggota diterima program ini.
    ..isiKabarProgram(_pidLain, [Kabar(id: 'hadir', programId: _pidLain, judul: 'JUDUL-TIDAK-BOLEH-TERBACA', status: StatusKabar.terbit)])
    ..isiJawabanSaya(_pidLain, uidSaya, [_jawabanLain]);
}

Finder _baris(String label) => find.byWidgetPredicate((w) => w is BarisData && w.label == label);

String _nilai(WidgetTester tester, String label) => tester.widget<BarisData>(_baris(label)).nilai;

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Future<void> _tekan(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('jawaban formulir kabar', () {
    testWidgets('judul, label pertanyaan, label pilihan, dan keterangan berkas; kabar program lain tidak dibaca', (tester) async {
      await pasangDataSaya(tester, isi: _isi, pendaftaranLama: [pendaftarLama(_pidLain)]);
      expect(find.text('Jawaban formulir kabar'), findsOneWidget);
      expect(find.text('Pendataan SNBP'), findsOneWidget);
      expect(_nilai(tester, 'Status SNBP'), 'Ya');
      expect(_nilai(tester, 'Kampus'), 'Universitas Contoh');
      expect(_nilai(tester, 'Bukti'), 'bukti.pdf (PDF, 2 KB)');
      expect(find.textContaining('diubah'), findsOneWidget);

      // Program yang belum menerima saya: kabarnya tidak dibaca, jadi tampil sebagai kode.
      expect(find.text('JUDUL-TIDAK-BOLEH-TERBACA'), findsNothing);
      expect(find.text('Formulir hadir'), findsOneWidget);
      expect(find.text('Kabarnya sudah tidak bisa dibaca, jadi pertanyaan dan pilihan tampil sebagai kode.'), findsOneWidget);
      expect(_nilai(tester, 'datang'), 'y1');

      // Terbaru di atas.
      expect(tester.getTopLeft(find.text('Pendataan SNBP')).dy, lessThan(tester.getTopLeft(find.text('Formulir hadir')).dy));
    });

    testWidgets('Unduh berkas mengambil berkas milik sendiri lewat kelolaKabar.ambilBerkas lalu mengunduhnya', (tester) async {
      final pdf = Uint8List.fromList('%PDF-1.4 contoh'.codeUnits);
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaKabar, {'tipe': 'application/pdf', 'base64': base64Encode(pdf), 'nama': 'bukti.pdf'}, aksi: Kontrak.aksiKelolaKabarAmbilBerkas);
      final diunduh = <({String nama, Uint8List data, String mime})>[];
      Future<void> catat(String nama, Uint8List data, {String mime = 'application/octet-stream'}) async => diunduh.add((nama: nama, data: data, mime: mime));
      await pasangDataSaya(tester, isi: _isi, fungsi: fungsi, tambahan: [pengunduhByteProvider.overrideWithValue(catat)]);

      await _tekan(tester, _tombol('Unduh berkas'));
      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarAmbilBerkas).single;
      expect(p.data['programId'], idProgramContoh);
      expect(p.data['id'], 'snbp');
      expect(p.data['qid'], 'bukti');
      expect(diunduh.single.nama, 'bukti.pdf');
      expect(diunduh.single.data, pdf);
      expect(diunduh.single.mime, 'application/pdf');
      expect(find.text('Berkas diunduh.'), findsOneWidget);
    });

    testWidgets('galat mengambil berkas tampil di bawah tombol', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaKabar, {'tipe': 'application/pdf', 'base64': '', 'nama': 'bukti.pdf'}, aksi: Kontrak.aksiKelolaKabarAmbilBerkas);
      await pasangDataSaya(tester, isi: _isi, fungsi: fungsi);
      await _tekan(tester, _tombol('Unduh berkas'));
      expect(find.text('Berkas tidak bisa dibaca.'), findsOneWidget);
    });

    testWidgets('galat membaca jawaban: bagian itu saja yang gagal', (tester) async {
      await pasangDataSaya(
        tester,
        isi: (repo) {
          isiLengkap(repo);
          repo.gagal(KunciRepo.jawabanSaya(idProgramContoh, uidSaya), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
        },
      );
      expect(find.text(_teksGagal), findsOneWidget);
      expect(find.text('Total 2 kali hadir'), findsOneWidget);
    });

    testWidgets('tanpa jawaban dan tanpa catatan baca: keadaan kosong', (tester) async {
      await pasangDataSaya(tester, isi: (repo) => isiKosong(repo));
      expect(find.text('Belum ada formulir kabar yang kamu isi.'), findsOneWidget);
      expect(find.textContaining('Belum ada catatan baca kabar.'), findsOneWidget);
    });
  });

  group('catatan baca kabar', () {
    testWidgets('waktu terakhir dibuka dan popup yang sudah dikonfirmasi', (tester) async {
      await pasangDataSaya(tester, isi: _isi, pendaftaranLama: [pendaftarLama(_pidLain)]);
      expect(_nilai(tester, 'Halaman Kabar terakhir dibuka'), contains('WIB'));
      expect(_nilai(tester, 'Popup kabar yang sudah dikonfirmasi'), '2 kabar');
      expect(_nilai(tester, 'Kode kabar yang dikonfirmasi'), '$idProgramContoh/info-1\n_/libur');
    });

    testWidgets('awal epoch berarti halaman Kabar belum pernah dibuka', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IsiBacaanKabar(bacaan: BacaanKabar(terakhirDilihat: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true), dikonfirmasi: const ['_/a'])),
          ),
        ),
      );
      expect(_nilai(tester, 'Halaman Kabar terakhir dibuka'), 'Belum pernah');
      expect(_nilai(tester, 'Popup kabar yang sudah dikonfirmasi'), '1 kabar');
    });
  });

  group('bukti media sosial', () {
    testWidgets('pendaftaran program: kartu bukti, ambilFoto dengan jenis, dan hanya platform yang tersimpan', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': pngKecilBase64});
      await pasangDataSaya(tester, isi: (repo) => _isi(repo, bukti: {PlatformSosmed.instagram: 'bukti/prog/uid/instagram'}), fungsi: fungsi);
      expect(_nilai(tester, 'Bukti media sosial'), 'Instagram');
      expect(find.text('Tampilkan bukti YouTube'), findsNothing);

      await _tekan(tester, _tombol('Tampilkan bukti Instagram'));
      final p = fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).single;
      expect(p.data['programId'], idProgramContoh);
      expect(p.data['jenis'], 'instagram');
      expect(find.bySemanticsLabel('Bukti Instagram milikmu'), findsOneWidget);

      await _tekan(tester, _tombol('Sembunyikan bukti Instagram'));
      expect(find.bySemanticsLabel('Bukti Instagram milikmu'), findsNothing);
    });

    testWidgets('tanpa bukti tidak ada kartu bukti', (tester) async {
      await pasangDataSaya(tester, isi: _isi, pendaftaranLama: [pendaftarLama(_pidLain)]);
      // Baris "Bukti media sosial" di pendaftaran tersembunyi bila kosong, dan kartunya tidak ada.
      expect(find.text('Bukti media sosial'), findsNothing);
      expect(find.textContaining('Tampilkan bukti'), findsNothing);
    });

    testWidgets('pendaftaran di program lain (mis. seminar) juga menampilkan buktinya', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, {'tipe': 'image/png', 'base64': pngKecilBase64});
      await pasangDataSaya(
        tester,
        isi: (repo) => _isi(repo, buktiLain: {PlatformSosmed.youtube: 'bukti/seminar/uid/youtube'}),
        pendaftaranLama: [pendaftarLama(_pidLain)],
        fungsi: fungsi,
      );
      await _tekan(tester, _tombol('Tampilkan bukti YouTube'));
      final p = fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).single;
      expect(p.data['programId'], _pidLain);
      expect(p.data['jenis'], 'youtube');
    });
  });

  group('unduhan JSON', () {
    testWidgets('jawaban, catatan baca, dan ada atau tidaknya bukti; tanpa gambar, isi berkas, dan jalur Storage', (tester) async {
      final h = await pasangDataSaya(
        tester,
        isi: (repo) => _isi(repo, bukti: {PlatformSosmed.instagram: 'bukti/prog/uid/instagram'}),
        pendaftaranLama: [pendaftarLama(_pidLain)],
      );
      await _tekan(tester, find.text('Unduh data saya'));
      final isi = h.unduhan.daftar.single.isi;
      final j = jsonDecode(isi) as Map<String, dynamic>;

      final jawaban = j['jawabanFormulir'] as List<dynamic>;
      expect(jawaban, hasLength(2));
      expect(jawaban.first['judulKabar'], 'Pendataan SNBP');
      expect(jawaban.first['programId'], idProgramContoh);
      expect(jawaban.first['dikirim'], '2027-03-02T03:00:00.000Z');
      expect(jawaban.first['diperbarui'], '2027-03-04T03:00:00.000Z');
      expect(jawaban.first['isian']['status'], {
        'pertanyaan': 'Status SNBP',
        'pilihan': ['ya'],
        'labelPilihan': ['Ya'],
      });
      expect(jawaban.first['isian']['kampus'], {'pertanyaan': 'Kampus', 'teks': 'Universitas Contoh'});
      expect(jawaban.first['isian']['bukti'], {
        'pertanyaan': 'Bukti',
        'berkas': {'nama': 'bukti.pdf', 'tipe': 'application/pdf', 'ukuran': 2048},
      });
      expect(jawaban.last['judulKabar'], isNull);
      expect(jawaban.last['isian']['datang'], {
        'pilihan': ['y1'],
      });

      expect(j['bacaanKabar'], {
        'terakhirDilihat': '2027-03-10T03:00:00.000Z',
        'dikonfirmasi': ['$idProgramContoh/info-1', '_/libur'],
      });
      expect(j['pendaftaran']['adaBuktiSosmed'], {'instagram': true, 'youtube': false});
      expect(j['pendaftaranLain'].single['adaBuktiSosmed'], {'instagram': false, 'youtube': false});
      expect(j['bagianGagalDimuat'], isEmpty);

      expect(isi, isNot(contains(_jalurBerkas)));
      expect(isi, isNot(contains('bukti/prog/uid/instagram')));
      expect(isi, isNot(contains('JUDUL-TIDAK-BOLEH-TERBACA')));
      expect(isi, isNot(contains('base64')));
    });
  });
}
