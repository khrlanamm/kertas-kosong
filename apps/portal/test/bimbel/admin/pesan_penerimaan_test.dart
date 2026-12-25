import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/admin/kabar/pesan_penerimaan.dart';
import 'package:portal/tema.dart' show buatTema;

import '../bantu/bantu_telusur.dart' show paragraf;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_langkah.dart';

// Pesan penerimaan (A-183) di langkah Pendaftaran: buat (pengumuman atau formulir), aktifkan, nonaktifkan, galat isian.

Kabar _penerimaan({StatusKabar status = StatusKabar.draf, int jumlahJawaban = 0, FormulirKabar formulir = const FormulirKabar(labelKonfirmasi: 'Sudah bergabung')}) => Kabar(
  id: 'penerimaan-fasilitator',
  programId: idProgramContoh,
  judul: 'Selamat bergabung',
  isi: 'Grup: https://chat.whatsapp.com/contoh',
  jenis: JenisKabar.formulir,
  popup: true,
  mulai: DateTime.utc(2027, 3, 1),
  status: status,
  sasaran: const SasaranKabar(peran: ['fasilitator']),
  formulir: formulir,
  sumber: Kontrak.sumberKabarPenerimaan,
  jumlahJawaban: jumlahJawaban,
);

Future<(FakeFungsiBimbel, FakeRepoBimbel)> _pasang(WidgetTester tester, List<Kabar> kabar, {double lebar = 1280, String? status}) async {
  final repo = FakeRepoBimbel()..isiKabarProgramAdmin(idProgramContoh, kabar);
  final fungsi = FakeFungsiBimbel();
  final p = programUbah(timpa: {'status': ?status});
  await pasangLangkah(
    tester,
    (r) => SingleChildScrollView(child: KartuPesanPenerimaan(program: p, peran: PeranProgram.fasilitator, bacaSaja: status != null)),
    repo: repo,
    fungsi: fungsi,
    lebar: lebar,
    tinggi: 1000,
  );
  return (fungsi, repo);
}

void main() {
  setUpAll(muatFontPortal);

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

  testWidgets('galat isian: label kosong dan formulir tanpa pertanyaan tidak dikirim', (tester) async {
    final (fungsi, _) = await _pasang(tester, const []);
    await tester.tap(find.byKey(const ValueKey('buat-penerimaan-fasilitator')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('label-penerimaan')), '  ');
    await tester.tap(find.byKey(const ValueKey('simpan-penerimaan')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tulis label tombol konfirmasi.', skipOffstage: false), findsOneWidget);
    await tester.tap(find.text('Formulir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kabar formulir butuh minimal satu pertanyaan.', skipOffstage: false), findsOneWidget);
    expect(fungsi.panggilan, isEmpty);
  });

  testWidgets('draf: Aktifkan menerbitkan; terbit: Nonaktifkan menarik setelah konfirmasi', (tester) async {
    final (fungsi, repo) = await _pasang(tester, [_penerimaan()]);
    expect(find.text('Belum aktif'), findsOneWidget);
    expect(find.textContaining('Pengumuman dengan tombol "Sudah bergabung"'), findsOneWidget);
    fungsi.atur(Kontrak.callableKelolaKabar, {'status': 'terbit'}, aksi: Kontrak.aksiKelolaKabarTerbit);
    await tester.tap(find.byKey(const ValueKey('aktifkan-penerimaan-fasilitator')));
    await tester.pumpAndSettle();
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
}
