import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Json;
import 'package:portal/halaman/bimbel/admin/kabar/pesan_penerimaan.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart' show buatTema;

import '../bantu/bantu_telusur.dart' show paragraf, tutupPesan;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_langkah.dart';

// Pesan penerimaan (A-183) di langkah Pendaftaran: buat (pengumuman atau formulir), aktifkan, nonaktifkan, galat isian, dan pesan
// yang diubah admin lain.

const _tautanGrup = 'Grup: https://chat.whatsapp.com/contoh';

Kabar _penerimaan({
  StatusKabar status = StatusKabar.draf,
  int jumlahJawaban = 0,
  FormulirKabar formulir = const FormulirKabar(labelKonfirmasi: 'Sudah bergabung'),
  String isi = _tautanGrup,
}) => Kabar(
  id: 'penerimaan-fasilitator',
  programId: idProgramContoh,
  judul: 'Selamat bergabung',
  isi: isi,
  jenis: JenisKabar.formulir,
  popup: true,
  mulai: DateTime.utc(2027, 3, 1),
  status: status,
  sasaran: const SasaranKabar(peran: ['fasilitator']),
  formulir: formulir,
  sumber: Kontrak.sumberKabarPenerimaan,
  jumlahJawaban: jumlahJawaban,
);

/// [status] program selain terbit membuat kartunya hanya bisa dibaca, seperti di langkah Pendaftaran.
Future<(FakeFungsiBimbel, FakeRepoBimbel)> _pasang(
  WidgetTester tester,
  List<Kabar> kabar, {
  double lebar = 1280,
  double tinggi = 1000,
  double skala = 1.0,
  PeranProgram peran = PeranProgram.fasilitator,
  ProgramBimbel? program,
  String? status,
}) async {
  final repo = FakeRepoBimbel()..isiKabarProgramAdmin(idProgramContoh, kabar);
  final fungsi = FakeFungsiBimbel();
  final p = program ?? programUbah(timpa: {'status': ?status});
  await pasangLangkah(
    tester,
    (r) => SingleChildScrollView(child: KartuPesanPenerimaan(program: p, peran: peran, bacaSaja: status != null)),
    repo: repo,
    fungsi: fungsi,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
  );
  return (fungsi, repo);
}

final _judul = find.byKey(const ValueKey('judul-penerimaan'));
final _isi = find.descendant(of: find.byKey(const ValueKey('isi-penerimaan')), matching: find.byType(TextField));
final _label = find.byKey(const ValueKey('label-penerimaan'));
final _simpan = find.byKey(const ValueKey('simpan-penerimaan'));
final _buat = find.byKey(const ValueKey('buat-penerimaan-fasilitator'));
final _ubah = find.byKey(const ValueKey('ubah-penerimaan-fasilitator'));
final _aktifkan = find.byKey(const ValueKey('aktifkan-penerimaan-fasilitator'));
const _tulisIsi = 'Tulis isi pesannya, misalnya tautan grup WhatsApp.';

List<PanggilanFungsi> _simpanan(FakeFungsiBimbel f) => f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarPenerimaanSimpan);

void _terimaSimpan(FakeFungsiBimbel f) =>
    f.atur(Kontrak.callableKelolaKabar, {'id': 'penerimaan-fasilitator', 'dibuat': false}, aksi: Kontrak.aksiKelolaKabarPenerimaanSimpan);

/// Tombol [teks] di dialog teratas.
Finder _diDialog(String teks) => find.descendant(of: find.byType(AlertDialog).last, matching: find.text(teks));

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await muatFontPortal();
  });

  testWidgets('Lihat tanggapan: tanggapan yang masuk selagi dialognya terbuka diberi tahu, dan bisa dimuat ulang (A-218)', (tester) async {
    final terbit = _penerimaan(status: StatusKabar.terbit, jumlahJawaban: 1);
    final (fungsi, repo) = await _pasang(tester, [terbit]);
    Json jawab(String uid, String nama) => {
      'uid': uid,
      'nama': nama,
      'peran': 'fasilitator',
      'kelas': null,
      'isian': <String, Object?>{},
      'dikirimMs': 1,
      'diperbaruiMs': 1,
    };
    void hasil(List<Json> jawaban) => fungsi.atur(Kontrak.callableKelolaKabar, {
      'jumlahJawaban': jawaban.length,
      'terpotong': false,
      'jawaban': jawaban,
      'belum': <Object?>[],
    }, aksi: Kontrak.aksiKelolaKabarHasil);
    hasil([jawab('u1', 'Alya')]);
    await ketuk(tester, find.text('Lihat tanggapan'));
    expect(_diDialog('Alya'), findsOneWidget);
    expect(_diDialog('Ada tanggapan baru.'), findsNothing);

    hasil([jawab('u1', 'Alya'), jawab('u2', 'Bagas')]);
    repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan(status: StatusKabar.terbit, jumlahJawaban: 2)]);
    await tester.pumpAndSettle();
    expect(_diDialog('Ada tanggapan baru.'), findsOneWidget);
    await ketuk(tester, _diDialog('Muat ulang').first);
    expect(_diDialog('Bagas'), findsOneWidget);
    expect(_diDialog('Ada tanggapan baru.'), findsNothing);
  });

  testWidgets('ponsel 320 px: pilihan Pengumuman satu baris dan label isi pesan utuh', (tester) async {
    temaUji = buatTema();
    addTearDown(() => temaUji = null);
    await _pasang(tester, const [], lebar: 320);
    await tester.tap(find.byKey(const ValueKey('buat-penerimaan-fasilitator')));
    await tester.pumpAndSettle();
    final pilihan = paragraf(tester, find.descendant(of: find.byKey(const ValueKey('mode-penerimaan')), matching: find.text('Pengumuman')));
    expect(pilihan.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(pilihan.size.width + 0.5));
    final label = find.descendant(of: find.byKey(const ValueKey('isi-penerimaan')), matching: find.textContaining('Isi pesan'));
    expect(paragraf(tester, label).didExceedMaxLines, isFalse);
  });

  testWidgets('belum ada: Buat pesan penerimaan, pengumuman dengan label tombol, Simpan memanggil penerimaanSimpan', (tester) async {
    final (fungsi, _) = await _pasang(tester, const []);
    expect(find.text('Belum ada pesan penerimaan untuk fasilitator.'), findsOneWidget);
    fungsi.atur(Kontrak.callableKelolaKabar, {'id': 'penerimaan-fasilitator', 'dibuat': true}, aksi: Kontrak.aksiKelolaKabarPenerimaanSimpan);
    await tester.tap(find.byKey(const ValueKey('buat-penerimaan-fasilitator')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('judul-penerimaan')), 'Selamat bergabung');
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('isi-penerimaan')), matching: find.byType(TextField)), 'Grup: https://chat.whatsapp.com/contoh');
    await tester.enterText(find.byKey(const ValueKey('label-penerimaan')), ' Sudah gabung ');
    await tester.tap(find.byKey(const ValueKey('simpan-penerimaan')));
    await tester.pumpAndSettle();
    final d = fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarPenerimaanSimpan).single.data;
    expect(d['programId'], idProgramContoh);
    expect(d['peran'], 'fasilitator');
    expect(d['judul'], 'Selamat bergabung');
    expect(d['pertanyaan'], isEmpty);
    expect(d['labelKonfirmasi'], 'Sudah gabung');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Pesan penerimaan disimpan.'), findsOneWidget);
  });

  testWidgets('galat isian: isi dan label kosong, serta formulir tanpa pertanyaan, tidak dikirim', (tester) async {
    final (fungsi, _) = await _pasang(tester, const []);
    await ketuk(tester, _buat);
    expect(find.textContaining(_tulisIsi), findsNothing, reason: 'belum pernah ditekan Simpan');
    await isi(tester, _isi, '  \n ');
    await isi(tester, _label, '  ');
    await ketuk(tester, _simpan);
    // Di atas tombol, dan di daftar lengkap pada dasar isian. Label tombol juga ditandai di kolomnya.
    expect(find.text('Ada 2 hal yang perlu diperbaiki: $_tulisIsi'), findsOneWidget);
    expect(find.text('• $_tulisIsi'), findsOneWidget);
    expect(find.text('• Tulis label tombol konfirmasi.'), findsOneWidget);
    expect(tester.widget<TextField>(_label).decoration!.errorText, 'Tulis label tombol konfirmasi.');
    await ketuk(tester, find.text('Formulir'));
    expect(find.text('Ada 1 hal yang perlu diperbaiki: Kabar formulir butuh minimal satu pertanyaan.'), findsOneWidget);
    expect(find.textContaining(_tulisIsi), findsNothing, reason: 'formulir boleh tanpa isi');
    expect(fungsi.panggilan, isEmpty);
  });

  testWidgets('formulir boleh tanpa isi pesan (A-217)', (tester) async {
    final (fungsi, _) = await _pasang(tester, const []);
    _terimaSimpan(fungsi);
    await ketuk(tester, _buat);
    await ketuk(tester, find.text('Formulir'));
    await ketuk(tester, find.text('Tambah teks'));
    await isi(tester, find.widgetWithText(TextField, 'Pertanyaan'), 'Ukuran kaos');
    await ketuk(tester, _simpan);
    expect(_simpanan(fungsi).single.data['isi'], '');
  });

  testWidgets('draf: Aktifkan menerbitkan setelah konfirmasi; terbit: Nonaktifkan menarik setelah konfirmasi', (tester) async {
    final (fungsi, repo) = await _pasang(tester, [_penerimaan()]);
    expect(find.text('Belum aktif'), findsOneWidget);
    expect(find.textContaining('Pengumuman dengan tombol "Sudah bergabung"'), findsOneWidget);
    fungsi.atur(Kontrak.callableKelolaKabar, {'status': 'terbit'}, aksi: Kontrak.aksiKelolaKabarTerbit);
    await ketuk(tester, _aktifkan);
    expect(find.text('Aktifkan pesan penerimaan?'), findsOneWidget);
    expect(
      find.text(
        'Pesan ini langsung tampil sebagai popup untuk semua fasilitator yang sudah diterima, dan untuk yang diterima berikutnya, '
        'sampai mereka menanggapinya.',
      ),
      findsOneWidget,
    );
    await ketuk(tester, _diDialog('Batal'));
    expect(fungsi.panggilan, isEmpty);
    await ketuk(tester, _aktifkan);
    await ketuk(tester, _diDialog('Aktifkan'));
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarTerbit).single.data['id'], 'penerimaan-fasilitator');

    repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan(status: StatusKabar.terbit, jumlahJawaban: 2)]);
    await tester.pumpAndSettle();
    expect(find.text('Aktif'), findsOneWidget);
    expect(find.text('2 sudah menanggapi'), findsOneWidget);
    expect(find.text('Hapus'), findsNothing, reason: 'sudah ditanggapi');
    fungsi.atur(Kontrak.callableKelolaKabar, {'status': 'ditarik'}, aksi: Kontrak.aksiKelolaKabarTarik);
    await tester.tap(find.text('Nonaktifkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
    await tester.pumpAndSettle();
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarTarik), hasLength(1));
  });

  testWidgets('program selesai: pesannya tetap bisa dinonaktifkan, tetapi tidak bisa diubah atau diaktifkan (A-199)', (tester) async {
    VoidCallback? tekan(String teks) => tester.widget<ButtonStyleButton>(find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton))).onPressed;
    final (fungsi, repo) = await _pasang(tester, [_penerimaan(status: StatusKabar.terbit)], status: 'selesai');
    expect(tekan('Ubah'), isNull);
    expect(tekan('Hapus'), isNull);
    fungsi.atur(Kontrak.callableKelolaKabar, {'status': 'ditarik'}, aksi: Kontrak.aksiKelolaKabarTarik);
    await tester.tap(find.text('Nonaktifkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
    await tester.pumpAndSettle();
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarTarik), hasLength(1));
    repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan(status: StatusKabar.ditarik)]);
    await tester.pumpAndSettle();
    expect(tekan('Aktifkan'), isNull);
  });

  testWidgets('formulir yang sudah ditanggapi tidak bisa kembali menjadi pengumuman', (tester) async {
    const q = PertanyaanKabar(id: 'ukuran', label: 'Ukuran kaos', jenis: JenisPertanyaan.teks);
    await _pasang(tester, [_penerimaan(status: StatusKabar.terbit, jumlahJawaban: 1, formulir: const FormulirKabar(pertanyaan: [q]))]);
    await tester.tap(find.byKey(const ValueKey('ubah-penerimaan-fasilitator')));
    await tester.pumpAndSettle();
    expect(find.text('Formulir ini sudah ditanggapi, jadi tidak bisa diubah menjadi pengumuman.', skipOffstage: false), findsOneWidget);
  });

  testWidgets('Escape menutup dialog yang belum disentuh, dan bertanya dulu bila sudah ada isian (A-218)', (tester) async {
    await _pasang(tester, const []);
    await ketuk(tester, _buat);
    expect(Focus.of(tester.element(_diDialog('Batal'))).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await ketuk(tester, _buat);
    await isi(tester, _isi, 'Grup');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNWidgets(2));
    await ketuk(tester, _diDialog('Batal'));
    expect(tester.widget<TextField>(_isi).controller!.text, 'Grup');
  });

  testWidgets('tulisan yang belum disimpan tidak dibuang tanpa bertanya, lewat Batal maupun tombol mundur (A-194)', (tester) async {
    final (fungsi, _) = await _pasang(tester, const []);
    final tanya = find.text('Buang perubahan?');
    Future<void> buka() async {
      await tester.tap(find.byKey(const ValueKey('buat-penerimaan-fasilitator')));
      await tester.pumpAndSettle();
    }

    Future<void> ketuk(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await buka();
    await ketuk(find.text('Batal'));
    expect(tanya, findsNothing);
    expect(find.byType(AlertDialog), findsNothing);

    await buka();
    await tester.enterText(find.byKey(const ValueKey('judul-penerimaan')), 'Selamat bergabung');
    await tester.pumpAndSettle();
    await ketuk(find.text('Batal'));
    expect(tanya, findsOneWidget);
    await ketuk(find.text('Batal').last);
    expect(find.text('Selamat bergabung'), findsOneWidget, reason: 'tulisannya tetap ada');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tanya, findsOneWidget);
    await ketuk(find.widgetWithText(FilledButton, 'Buang'));
    expect(find.byType(AlertDialog), findsNothing);

    // Isi pesan, label tombol, dan bentuknya juga dihitung.
    for (final (nama, ubah) in <(String, Future<void> Function())>[
      ('isi', () => tester.enterText(find.descendant(of: find.byKey(const ValueKey('isi-penerimaan')), matching: find.byType(TextField)), 'Tulisan.')),
      ('label', () => tester.enterText(find.byKey(const ValueKey('label-penerimaan')), 'Oke')),
      ('bentuk', () => tester.tap(find.text('Formulir'))),
    ]) {
      await buka();
      await ubah();
      await tester.pumpAndSettle();
      await ketuk(find.text('Batal'));
      expect(tanya, findsOneWidget, reason: nama);
      await ketuk(find.widgetWithText(FilledButton, 'Buang'));
      expect(find.byType(AlertDialog), findsNothing, reason: nama);
    }
    expect(fungsi.panggilan, isEmpty);
  });

  for (final lebar in [360.0, 1280.0]) {
    testWidgets('tanpa overflow pada lebar $lebar', (tester) async {
      await _pasang(tester, [_penerimaan(status: StatusKabar.terbit, jumlahJawaban: 3)], lebar: lebar);
      await tester.tap(find.byKey(const ValueKey('ubah-penerimaan-fasilitator')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('kartu menampilkan cuplikan isi pesan; pengumuman lama yang kosong ditandai dan tidak bisa diaktifkan (A-217)', (tester) async {
    const kosong = 'Isi pesannya masih kosong.';
    final (fungsi, repo) = await _pasang(tester, [_penerimaan()]);
    expect(find.text(_tautanGrup), findsOneWidget);
    expect(find.text(kosong), findsNothing);
    for (final status in [StatusKabar.draf, StatusKabar.ditarik]) {
      repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan(status: status, isi: ' \n')]);
      await tester.pumpAndSettle();
      expect(find.text(kosong), findsOneWidget, reason: status.label);
      await ketuk(tester, _aktifkan);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Isi pesannya masih kosong. Tekan Ubah, lalu tulis isinya dulu.'), findsOneWidget);
      await tutupPesan(tester);
    }
    expect(fungsi.panggilan, isEmpty);
    // Formulir menjelaskan dirinya lewat pertanyaannya.
    const formulir = FormulirKabar(pertanyaan: [PertanyaanKabar(id: 'ukuran', label: 'Ukuran kaos')]);
    repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan(isi: '', formulir: formulir)]);
    await tester.pumpAndSettle();
    expect(find.text(kosong), findsNothing);
    await ketuk(tester, _aktifkan);
    expect(find.text('Aktifkan pesan penerimaan?'), findsOneWidget);
  });

  testWidgets('keterangan kartu menyebut seleksi otomatis hanya untuk peserta yang seleksinya otomatis (A-217)', (tester) async {
    for (final (peran, seleksi, teks) in [
      (
        PeranProgram.tentor,
        Kontrak.seleksiOtomatis,
        'Muncul sebagai popup untuk tentor setelah kamu menerimanya, dan terus muncul sampai ditanggapi. Contoh: tautan grup WhatsApp.',
      ),
      (
        PeranProgram.peserta,
        Kontrak.seleksiOtomatis,
        'Muncul sebagai popup untuk peserta yang diterima, langsung setelah mendaftar karena seleksinya otomatis, dan terus muncul sampai '
            'ditanggapi. Contoh: tautan grup WhatsApp.',
      ),
      (
        PeranProgram.peserta,
        Kontrak.seleksiManual,
        'Muncul sebagai popup untuk peserta setelah kamu menerimanya, dan terus muncul sampai ditanggapi. Contoh: tautan grup WhatsApp.',
      ),
    ]) {
      await _pasang(tester, const [], peran: peran, program: programUbah(timpa: {'seleksi': seleksi}));
      expect(find.text(teks), findsOneWidget, reason: '${peran.nilai} $seleksi');
    }
  });

  group('pengumuman yang sudah ditanggapi lalu diberi pertanyaan (A-217)', () {
    const tidakBolehWajib = 'Pertanyaan baru pada formulir yang sudah dijawab tidak boleh wajib.';
    final saklar = find.widgetWithText(SwitchListTile, 'Wajib diisi');

    testWidgets('sakelar Wajib diisi mati dengan alasannya, dan pertanyaannya terkirim tidak wajib', (tester) async {
      final (fungsi, _) = await _pasang(tester, [_penerimaan(status: StatusKabar.terbit, jumlahJawaban: 1)]);
      _terimaSimpan(fungsi);
      await ketuk(tester, _ubah);
      await ketuk(tester, find.text('Formulir'));
      await ketuk(tester, find.text('Tambah teks'));
      expect(tester.widget<SwitchListTile>(saklar).onChanged, isNull);
      expect(find.text(tidakBolehWajib), findsOneWidget);
      expect(find.byTooltip('Turunkan'), findsOneWidget, reason: 'pertanyaan baru tetap boleh disusun');
      await isi(tester, find.widgetWithText(TextField, 'Pertanyaan'), 'Ukuran kaos');
      await ketuk(tester, _simpan);
      expect(((_simpanan(fungsi).single.data['pertanyaan'] as List).single as Map)['wajib'], isFalse);
    });

    testWidgets('pertanyaan baru: diberi tahu bahwa popup tidak muncul lagi untuk yang sudah menanggapi (A-218)', (tester) async {
      final peringatan = find.textContaining('Popup tidak muncul lagi untuk mereka');
      final (_, repo) = await _pasang(tester, [_penerimaan(status: StatusKabar.terbit)]);
      await ketuk(tester, _ubah);
      await ketuk(tester, find.text('Formulir'));
      await ketuk(tester, find.text('Tambah teks'));
      expect(peringatan, findsNothing, reason: 'belum ada yang menanggapi');
      repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan(status: StatusKabar.terbit, jumlahJawaban: 2)]);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(peringatan).data, startsWith('2 orang sudah menanggapi pesan ini.'));
      await ketuk(tester, find.byTooltip('Hapus pertanyaan'));
      expect(peringatan, findsNothing, reason: 'tidak ada pertanyaan baru');
    });

    testWidgets('formulir yang sudah ditanggapi dan tidak ditambah: tanpa peringatan itu (A-218)', (tester) async {
      const q = PertanyaanKabar(id: 'ukuran', label: 'Ukuran kaos', jenis: JenisPertanyaan.teks);
      await _pasang(tester, [_penerimaan(status: StatusKabar.terbit, jumlahJawaban: 1, formulir: const FormulirKabar(pertanyaan: [q]))]);
      await ketuk(tester, _ubah);
      expect(find.textContaining('Popup tidak muncul lagi'), findsNothing);
      await ketuk(tester, find.text('Tambah teks'));
      expect(find.textContaining('Popup tidak muncul lagi'), findsOneWidget);
    });

    testWidgets('tanggapan pertama masuk sesudah Wajib dinyalakan: Simpan menjelaskan sebabnya, dan Wajib bisa dimatikan', (tester) async {
      final (fungsi, repo) = await _pasang(tester, [_penerimaan(status: StatusKabar.terbit)]);
      _terimaSimpan(fungsi);
      await ketuk(tester, _ubah);
      await ketuk(tester, find.text('Formulir'));
      await ketuk(tester, find.text('Tambah teks'));
      await isi(tester, find.widgetWithText(TextField, 'Pertanyaan'), 'Ukuran kaos');
      expect(find.text(tidakBolehWajib), findsNothing);
      await ketuk(tester, saklar);
      repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan(status: StatusKabar.terbit, jumlahJawaban: 1)]);
      await tester.pumpAndSettle();
      await ketuk(tester, _simpan);
      expect(find.text('Ada 1 hal yang perlu diperbaiki: Formulir sudah dijawab; pertanyaan baru tidak boleh wajib.'), findsOneWidget);
      expect(fungsi.panggilan, isEmpty);
      await ketuk(tester, saklar);
      expect(tester.widget<SwitchListTile>(saklar).value, isFalse);
      await ketuk(tester, _simpan);
      expect(((_simpanan(fungsi).single.data['pertanyaan'] as List).single as Map)['wajib'], isFalse);
    });
  });

  group('pesan yang sama diubah admin lain (A-217)', () {
    const bentrok = 'Pesan ini baru diubah admin lain. Kalau kamu menyimpan, tulisannya tertimpa. Untuk melihat versi terbarunya, tutup lalu buka lagi.';
    const dihapus = 'Pesan ini sudah dihapus admin lain. Kalau kamu menekan Simpan, pesan ini dibuat lagi dan belum aktif.';

    testWidgets('diberi tahu di dalam dialog, dan Simpan bertanya sebelum menimpa', (tester) async {
      final (fungsi, repo) = await _pasang(tester, [_penerimaan()]);
      _terimaSimpan(fungsi);
      await ketuk(tester, _ubah);
      await isi(tester, _judul, 'Selamat datang');
      repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan(jumlahJawaban: 2, status: StatusKabar.terbit)]);
      await tester.pumpAndSettle();
      expect(find.text(bentrok), findsNothing, reason: 'hanya status dan jumlah tanggapan yang berubah');
      repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan(isi: 'Grup baru: https://chat.whatsapp.com/lain')]);
      await tester.pumpAndSettle();
      expect(find.text(bentrok), findsOneWidget);
      await ketuk(tester, _simpan);
      expect(find.text('Timpa perubahan admin lain?'), findsOneWidget);
      await ketuk(tester, _diDialog('Batal'));
      expect(fungsi.panggilan, isEmpty);
      await ketuk(tester, _simpan);
      await ketuk(tester, _diDialog('Timpa'));
      expect(_simpanan(fungsi).single.data['judul'], 'Selamat datang');
      expect(find.byType(DialogPesanPenerimaan), findsNothing);
    });

    testWidgets('dihapus atau baru dibuat admin lain', (tester) async {
      final (_, repo) = await _pasang(tester, [_penerimaan()]);
      await ketuk(tester, _ubah);
      repo.isiKabarProgramAdmin(idProgramContoh, const []);
      await tester.pumpAndSettle();
      expect(find.text(dihapus), findsOneWidget);
      await ketuk(tester, _diDialog('Batal'));
      await ketuk(tester, _buat);
      expect(find.text(dihapus), findsNothing);
      repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan()]);
      await tester.pumpAndSettle();
      expect(find.text(bentrok), findsOneWidget);
    });

    testWidgets('simpanan sendiri yang tersimpan walau jawabannya putus tidak dianggap milik admin lain', (tester) async {
      final (fungsi, repo) = await _pasang(tester, [_penerimaan()]);
      fungsi.aturGalat(Kontrak.callableKelolaKabar, const GalatBimbel(kode: 'unavailable', pesan: 'Koneksi terputus.'), aksi: Kontrak.aksiKelolaKabarPenerimaanSimpan);
      await ketuk(tester, _ubah);
      await isi(tester, _isi, '$_tautanGrup\n');
      await ketuk(tester, _simpan);
      expect(find.text('Koneksi terputus.'), findsOneWidget);
      repo.isiKabarProgramAdmin(idProgramContoh, [_penerimaan()]);
      await tester.pumpAndSettle();
      expect(find.text(bentrok), findsNothing);
    });
  });

  group('Simpan ditolak: sebabnya terlihat dan terdengar (A-217)', () {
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
      final (fungsi, _) = await _pasang(tester, const [], lebar: 390, tinggi: 330);
      await ketuk(tester, _buat);
      await ketuk(tester, _simpan);
      terlihat(tester, 'Ada 1 hal yang perlu diperbaiki: $_tulisIsi');
      expect(tester.takeException(), isNull);
      await isi(tester, _isi, _tautanGrup);
      expect(find.textContaining('perlu diperbaiki'), findsNothing);
      fungsi.aturGalat(
        Kontrak.callableKelolaKabar,
        const GalatBimbel(kode: 'unavailable', pesan: 'Server sedang sibuk. Coba lagi.'),
        aksi: Kontrak.aksiKelolaKabarPenerimaanSimpan,
      );
      await ketuk(tester, _simpan);
      terlihat(tester, 'Server sedang sibuk. Coba lagi.');
      expect(tester.widget<ButtonStyleButton>(_simpan).enabled, isTrue);
      semantik.dispose();
    });

    testWidgets('isian yang salah digulir ke layar: isi pesan, lalu pertanyaan yang diciutkan', (tester) async {
      final (fungsi, _) = await _pasang(tester, const [], lebar: 390, tinggi: 640);
      await ketuk(tester, _buat);
      await isi(tester, _judul, '');
      await tester.ensureVisible(_label);
      await tester.pumpAndSettle();
      expect(_judul.hitTestable(), findsNothing);
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(_judul.hitTestable(), findsOneWidget);
      expect(tester.widget<TextField>(_judul).decoration!.errorText, 'Judul minimal ${Kontrak.batasKabarJudulMin} karakter.');
      await isi(tester, _judul, 'Selamat bergabung');
      expect(tester.widget<TextField>(_judul).decoration!.errorText, isNull);

      await ketuk(tester, find.text('Formulir'));
      for (var i = 0; i < 3; i++) {
        await ketuk(tester, find.text('Tambah teks'));
      }
      final kolom = find.widgetWithText(TextField, 'Pertanyaan');
      await isi(tester, kolom.at(1), 'Tanya 2');
      await isi(tester, kolom.at(2), 'Tanya 3');
      await ketuk(tester, find.byTooltip('Ciutkan pertanyaan 1'));
      expect(kolom, findsNWidgets(2));
      await tester.ensureVisible(find.text('Tambah teks'));
      await tester.pumpAndSettle();
      await tester.tap(_simpan);
      await tester.pumpAndSettle();
      expect(kolom, findsNWidgets(3), reason: 'kartu yang salah dibuka');
      expect(kolom.first.hitTestable(), findsOneWidget);
      expect(tester.widget<TextField>(kolom.first).decoration!.errorText, 'Tulis pertanyaannya.');
      expect(fungsi.panggilan, isEmpty);
    });

    testWidgets('360x640 dengan teks 200%: tanpa luapan', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      await _pasang(tester, const [], lebar: 360, tinggi: 640, skala: 2);
      await ketuk(tester, _buat);
      await ketuk(tester, _simpan);
      expect(find.text('Ada 1 hal yang perlu diperbaiki: $_tulisIsi'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await ketuk(tester, find.text('Formulir'));
      await ketuk(tester, find.text('Tambah pilihan'));
      expect(tester.takeException(), isNull);
    });
  });
}
