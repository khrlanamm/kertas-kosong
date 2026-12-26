import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/halaman/bimbel/admin/langkah_penempatan.dart';
import 'package:portal/halaman/bimbel/admin/penempatan/papan.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show SaluranBerubah;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/penempatan.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import 'bantu_langkah.dart' show programSeminar, skalaTeks, ukuranLayar;
import 'pendaftar/bantu_penempatan.dart';
import 'pendaftar/bantu_seleksi.dart';
import '../bantu/bantu_telusur.dart';

const _widget = LangkahPenempatan(programId: pid);

void Function(FakeRepoBimbel) isi({List<Slot>? slot, List<PendaftarProgram>? pendaftar, String status = 'terbit', bool pertemuanDibuat = true}) => (repo) {
  repo.isiProgram(pid, programBimbel(status: status, pertemuanDibuat: pertemuanDibuat));
  repo.isiSlot(pid, slot ?? semuaSlot());
  repo.isiPendaftarProgram(pid, pendaftar ?? stafContoh());
};

Finder pilihSel(String kunci) => find.byKey(ValueKey('pilih-$kunci'));
Finder kandidat(String uid) => find.byKey(ValueKey('kandidat-$uid'));
Finder dalamDialog(Finder f) => find.descendant(of: find.byType(Dialog), matching: f);
Finder tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
bool aktif(WidgetTester t, String teks) => t.widget<ButtonStyleButton>(tombol(teks)).onPressed != null;

/// Pilih satu orang untuk sel [kunci] lewat pemilih.
Future<void> pilihOrang(WidgetTester tester, String kunci, String uid) async {
  await ketukDi(tester, pilihSel(kunci));
  await tester.tap(kandidat(uid));
  await tester.pumpAndSettle();
}

PanggilanFungsi aturSlot(FakeFungsiBimbel f) => f.panggilanUntuk(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot).single;

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('pembantu murni', () {
    final kandidatDasar = <KandidatPenempatan>[
      (uid: 'budi', nama: 'Budi', peran: 'tentor', status: 'diterima', pilihanMapel: ['pk', 'pm']),
      (uid: 'citra', nama: 'Citra', peran: 'tentor', status: 'diterima', pilihanMapel: ['pu']),
      (uid: 'dedi', nama: 'Dedi', peran: 'tentor', status: 'diterima', pilihanMapel: ['pk']),
      (uid: 'gita', nama: 'Gita', peran: 'tentor', status: 'menunggu', pilihanMapel: ['pk']),
      (uid: 'eka', nama: 'Eka', peran: 'fasilitator', status: 'diterima', pilihanMapel: ['pu']),
      (uid: 'fani', nama: 'Fani', peran: 'fasilitator', status: 'diterima', pilihanMapel: ['pk', 'pm']),
    ];

    test('saranPenempatan hanya memakai kandidat diterima yang cocok dan tidak menimpa isian', () {
      final slot = slotPenempatanDari(semuaSlot());
      final hasil = saranPenempatan(slot, kandidatDasar);
      final peta = {for (final s in hasil.slot) s.id: s};
      expect(hasil.terisi, 5);
      expect(peta['A_pu']!.tentor, ['citra']);
      // Budi dan Dedi sama-sama mendapat Pilihan 1: PK punya dua kelas.
      expect(peta['A_pk']!.tentor, ['budi']);
      expect(peta['B_pk']!.tentor, ['dedi']);
      expect(peta['A_pm']!.tentor, isEmpty);
      expect(hasil.perNomor, {1: 5});
      expect(peta['A_pu']!.fasilitator, ['eka']);
      expect(peta['B_pu']!.fasilitator, ['eka']);
      expect(peta['A_pk']!.fasilitator, ['fani']);
      expect(peta['A_pm']!.fasilitator, isEmpty);
      // Gita belum diterima: tidak dipakai.
      expect(hasil.slot.expand((s) => s.tentor), isNot(contains('gita')));

      // Isian admin dipertahankan dan orangnya tidak dipakai dua kali.
      final manual = aturSel(slot, peran: Kontrak.peranTentor, slotIds: ['B_pm'], uid: ['budi']);
      final lagi = saranPenempatan(manual, kandidatDasar);
      final p2 = {for (final s in lagi.slot) s.id: s};
      expect(p2['B_pm']!.tentor, ['budi']);
      expect(p2['A_pm']!.tentor, isEmpty);
      expect(p2['A_pk']!.tentor, ['dedi']);
    });

    test('saranPenempatan mendahulukan nomor pilihan terkecil untuk mapel sel', () {
      final slot = <SlotPenempatan>[(id: 'A_pk', kelas: 'A', mapel: 'pk', tentor: [], fasilitator: [])];
      final kandidat = <KandidatPenempatan>[
        // Ana dan Fa lebih dulu menurut nama, tetapi PK hanya pilihan 2 mereka.
        (uid: 'ana', nama: 'Ana', peran: 'tentor', status: 'diterima', pilihanMapel: ['pm', 'pk']),
        (uid: 'bayu', nama: 'Bayu', peran: 'tentor', status: 'diterima', pilihanMapel: ['pk']),
        (uid: 'fa', nama: 'Fa', peran: 'fasilitator', status: 'diterima', pilihanMapel: ['pu', 'pk']),
        (uid: 'fb', nama: 'Fb', peran: 'fasilitator', status: 'diterima', pilihanMapel: ['pk', 'pu']),
      ];
      final hasil = saranPenempatan(slot, kandidat);
      expect(hasil.terisi, 2);
      expect(hasil.slot.single.tentor, ['bayu']);
      expect(hasil.slot.single.fasilitator, ['fb']);
    });

    test('saranPenempatan: pilihan 1 mengalahkan orang dengan peminat lebih sedikit', () {
      final slot = <SlotPenempatan>[
        (id: 'A_pk', kelas: 'A', mapel: 'pk', tentor: [], fasilitator: []),
        (id: 'A_pu', kelas: 'A', mapel: 'pu', tentor: [], fasilitator: []),
      ];
      final kandidat = <KandidatPenempatan>[
        // Ana hanya cocok di PK (peminat 0), tetapi PK pilihan 2-nya; Budi memilih PK sebagai pilihan 1 dan juga PU.
        (uid: 'ana', nama: 'Ana', peran: 'tentor', status: 'diterima', pilihanMapel: ['pm', 'pk']),
        (uid: 'budi', nama: 'Budi', peran: 'tentor', status: 'diterima', pilihanMapel: ['pk', 'pu']),
        (uid: 'cici', nama: 'Cici', peran: 'tentor', status: 'diterima', pilihanMapel: ['pu']),
      ];
      final peta = {for (final s in saranPenempatan(slot, kandidat).slot) s.id: s};
      expect(peta['A_pk']!.tentor, ['budi']);
      expect(peta['A_pu']!.tentor, ['cici']);
    });

    KandidatPenempatan staf(String uid, String peran, List<String> pilihan) => (uid: uid, nama: uid, peran: peran, status: 'diterima', pilihanMapel: pilihan);
    Map<String, List<String>> isiTentor(HasilSaran h) => {for (final s in h.slot) if (s.tentor.isNotEmpty) s.id: s.tentor};

    test('saranPenempatan: pilihan 1 yang selnya masih kosong tidak ditukar dengan sel yang sepi peminat', () {
      final hasil = saranPenempatan(slotPenempatanDari(semuaSlot()), [
        staf('rangga', 'tentor', ['pm', 'lbe']),
        staf('dewi', 'tentor', ['pm']),
        staf('eka', 'fasilitator', ['pm', 'pu']),
      ]);
      expect(isiTentor(hasil), {'A_pm': ['dewi'], 'B_pm': ['rangga']});
      expect({for (final s in hasil.slot) if (s.fasilitator.isNotEmpty) s.id: s.fasilitator}, {'A_pm': ['eka'], 'B_pm': ['eka']});
      expect(hasil.terisi, 3);
      expect(hasil.perNomor, {1: 3});
    });

    test('saranPenempatan mengisi sel sebanyak mungkin walau satu orang mendapat pilihan 2', () {
      final slot = <SlotPenempatan>[
        (id: 'A_pk', kelas: 'A', mapel: 'pk', tentor: [], fasilitator: []),
        (id: 'A_pu', kelas: 'A', mapel: 'pu', tentor: [], fasilitator: []),
      ];
      final kandidat = [staf('x', 'tentor', ['pk', 'pu']), staf('y', 'tentor', ['pk'])];
      final hasil = saranPenempatan(slot, kandidat);
      expect(isiTentor(hasil), {'A_pk': ['y'], 'A_pu': ['x']});
      expect(hasil.perNomor, {1: 1, 2: 1});
    });

    test('saranPenempatan tidak bergantung urutan data, dan tanpa kandidat tidak mengubah apa pun', () {
      final slot = slotPenempatanDari(semuaSlot());
      final kandidat = [
        for (var i = 0; i < 9; i++) staf('t$i', 'tentor', [idMapel[i % 3], idMapel[(i + 2) % 7]]),
        for (var i = 0; i < 4; i++) staf('f$i', 'fasilitator', [idMapel[i % 2], idMapel[i + 2]]),
      ];
      final (maju, mundur) = (saranPenempatan(slot, kandidat), saranPenempatan(slot, [...kandidat.reversed]));
      expect(maju.terisi, 13);
      expect(isiTentor(mundur), isiTentor(maju));
      expect([for (final s in mundur.slot) s.fasilitator], [for (final s in maju.slot) s.fasilitator]);

      final kosong = saranPenempatan(slot, const []);
      expect((kosong.terisi, kosong.perNomor.length), (0, 0));
      expect(kosong.slot, slot);
    });

    test('PapanPenempatan: perubahan dicatat per peran di tiap slot, dan hilang bila isinya dikembalikan', () {
      final (tentor, fasilitator) = (Kontrak.peranTentor, Kontrak.peranFasilitator);
      final papan = PapanPenempatan()..sinkron(semuaSlot());
      papan.atur(['A_pk', 'B_pk'], fasilitator, ['fani']);
      expect([papan.berubah('A_pk', fasilitator), papan.berubah('B_pk', fasilitator)], [true, true]);
      expect([papan.berubah('A_pk', tentor), papan.berubah('A_pu', fasilitator)], [false, false]);
      papan.atur(['A_pk'], fasilitator, const []);
      expect([papan.berubah('A_pk', fasilitator), papan.berubah('B_pk', fasilitator)], [false, true]);
      papan.atur(['Z_pk'], tentor, ['budi']);
      expect(papan.isi.keys, isNot(contains('Z_pk')), reason: 'slotnya sudah tidak ada');
    });

    test('samaIsi dan hitungSelKosong', () {
      final dasar = slotPenempatanDari(semuaSlot());
      final baru = aturSel(dasar, peran: Kontrak.peranFasilitator, slotIds: ['A_pk', 'B_pk'], uid: ['fani']);
      expect(samaIsi(['a', 'b'], ['b', 'a']), isTrue);
      expect(samaIsi(['a'], ['a', 'a']), isFalse);
      expect(hitungSelKosong(dasar), 14 + 7);
      expect(hitungSelKosong(baru), 14 + 6);
    });

    test('kandidatDari menambahkan uid slot yang tidak punya pendaftar', () {
      final slot = [buatSlot('A', 'pk', tentor: [('hilang', 'Orang Hilang')])];
      final k = kandidatDari([buatStaf('budi', status: 'diterima')], slot);
      expect(k.map((x) => x.uid), ['budi', 'hilang']);
      expect(k.last.status, 'tidakAda');
      expect(k.last.nama, 'Orang Hilang');
    });

    test('kandidatDari: isian yang belum tersimpan ikut, dan nama yang sudah dikenal didahulukan', () {
      final slot = [buatSlot('A', 'pk', tentor: [('hilang', 'Orang H.')])];
      final lokal = [(id: 'A_pk', kelas: 'A', mapel: 'pk', tentor: ['hilang', 'baru'], fasilitator: ['entah'])];
      final k = kandidatDari(const [], slot, lokal: lokal, namaDikenal: const {'hilang': 'Orang Hilang', 'baru': 'Orang Baru'});
      expect([for (final x in k) (x.nama, x.peran, x.status)], [
        ('Orang Hilang', Kontrak.peranTentor, 'tidakAda'),
        ('Orang Baru', Kontrak.peranTentor, 'tidakAda'),
        (orangTidakTerdaftar, Kontrak.peranFasilitator, 'tidakAda'),
      ]);
    });
  });

  group('keadaan dasar', () {
    testWidgets('memuat lalu galat memuat slot dengan Coba lagi', (tester) async {
      final p = await pasang(tester, _widget, tunggu: false, siapkan: (r) => r.isiProgram(pid, programBimbel()));
      expect(find.text('Memuat penempatan'), findsOneWidget);
      p.repo.gagal(KunciRepo.slot(pid), const GalatBimbel(kode: 'unavailable', pesan: 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Server tidak dapat dihubungi.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('galat memuat pendaftar', (tester) async {
      await pasang(
        tester,
        _widget,
        siapkan: (r) {
          r.isiProgram(pid, programBimbel());
          r.isiSlot(pid, semuaSlot());
          r.gagal(KunciRepo.pendaftarProgram(pid), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
        },
      );
      expect(find.textContaining('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
    });

    testWidgets('pertemuan belum dibuat: kartu arahan ke langkah Struktur', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(pertemuanDibuat: false));
      expect(find.text('Buat pertemuan dulu'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-simpan')), findsNothing);
      await tester.tap(find.text('Buka langkah Struktur'));
      await tester.pumpAndSettle();
      expect(p.router.state.uri.path, '/admin/program/$pid');
      expect(p.router.state.uri.queryParameters['tab'], 'struktur');
      expect(find.text('Editor palsu $pid'), findsOneWidget);
    });

    testWidgets('slot belum ada walau pertemuan sudah dibuat memberi arahan yang sama', (tester) async {
      await pasang(tester, _widget, siapkan: isi(slot: const []));
      expect(find.text('Buat pertemuan dulu'), findsOneWidget);
    });

    testWidgets('seminar tidak punya penempatan', (tester) async {
      await pasang(
        tester,
        const LangkahPenempatan(programId: 'seminar-1'),
        siapkan: (r) {
          r.isiProgram('seminar-1', programSeminar());
          r.isiSlot('seminar-1', const []);
          r.isiPendaftarProgram('seminar-1', const []);
        },
      );
      expect(find.text('Tidak berlaku untuk seminar'), findsOneWidget);
    });

    testWidgets('program tidak ditemukan', (tester) async {
      await pasang(tester, _widget, siapkan: (r) => r.isiProgram(pid, null));
      expect(find.text('Program tidak ditemukan.'), findsOneWidget);
    });
  });

  group('muat dan tampil', () {
    testWidgets('keadaan awal dari slot: penghitung 14/14 dan 7/7, tanpa peringatan', (tester) async {
      final d = penempatanPenuh();
      await pasang(tester, _widget, siapkan: isi(slot: d.slot, pendaftar: d.pendaftar), tinggi: 3000);
      expect(find.text('Tentor 14/14'), findsOneWidget);
      expect(find.text('Fasilitator 7/7'), findsOneWidget);
      expect(find.text('Tidak ada peringatan. Penempatan sudah lengkap.'), findsOneWidget);
      expect(find.byKey(const ValueKey('baris-mapel-pk')), findsOneWidget);
      expect(find.text('Pengetahuan Kuantitatif'), findsOneWidget);
      expect(find.text('Tentor 03'), findsOneWidget);
      expect(find.text('Pilihan 1'), findsWidgets);
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
      expect(find.text('Belum disimpan'), findsNothing);
    });

    testWidgets('slot kosong: penghitung nol dan peringatan lunak dengan sebutan ramah', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      expect(find.text('Tentor 0/14'), findsOneWidget);
      expect(find.text('Fasilitator 0/7'), findsOneWidget);
      expect(find.byKey(const ValueKey('peringatan-lunak')), findsOneWidget);
      expect(find.byKey(const ValueKey('peringatan-keras')), findsNothing);
      // Peringatan lunak terlipat: hanya judul dan jumlahnya.
      expect(find.textContaining('PK kelas A belum punya tentor.'), findsNothing);
      expect(find.textContaining(RegExp(r'^Tampilkan \d+ peringatan$')), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('lipat-peringatan-lunak')));
      expect(find.textContaining('PK kelas A belum punya tentor.'), findsOneWidget);
      expect(find.textContaining('A_pk'), findsNothing);
      expect(find.text('Belum diisi'), findsNWidgets(14 + 7));
      await ketukDi(tester, find.byKey(const ValueKey('lipat-peringatan-lunak')));
      expect(find.textContaining('PK kelas A belum punya tentor.'), findsNothing);
    });

    testWidgets('saringan mapel: semua, belum lengkap, dan diubah', (tester) async {
      final d = penempatanPenuh();
      final slot = [for (final s in d.slot) s.id == 'A_pk' ? Slot(id: s.id, kelas: s.kelas, mapel: s.mapel, fasilitator: s.fasilitator, fasilitatorUid: s.fasilitatorUid) : s];
      await pasang(tester, _widget, siapkan: isi(slot: slot, pendaftar: d.pendaftar), tinggi: 3000);
      expect(find.text('Semua mapel (7)'), findsOneWidget);
      expect(find.text('Belum lengkap (1)'), findsOneWidget);
      expect(find.text('Diubah (0)'), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('saring-penempatan-kosong')));
      expect(find.byKey(const ValueKey('baris-mapel-pk')), findsOneWidget);
      expect(find.byKey(const ValueKey('baris-mapel-pu')), findsNothing);
      await ketukDi(tester, find.byKey(const ValueKey('saring-penempatan-diubah')));
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      await ketukDi(tester, find.text('Tampilkan semua'));
      expect(find.byKey(const ValueKey('baris-mapel-pu')), findsOneWidget);
      await pilihOrang(tester, 'A_pk', 't03');
      expect(find.text('Diubah (1)'), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('saring-penempatan-diubah')));
      expect(find.byKey(const ValueKey('baris-mapel-pk')), findsOneWidget);
      expect(find.byKey(const ValueKey('baris-mapel-pm')), findsNothing);
    });
  });

  group('memilih orang', () {
    testWidgets('pemilih menampilkan kandidat diterima, cocok preferensi dulu, dan bisa dicari', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await ketukDi(tester, pilihSel('A_pk'));
      expect(dalamDialog(find.text('Pilih tentor kelas A, Pengetahuan Kuantitatif')), findsOneWidget);
      expect(find.text('Sudah ditempatkan'), findsNothing, reason: 'belum ada yang ditempatkan');
      expect(kandidat('budi'), findsOneWidget);
      expect(kandidat('dedi'), findsOneWidget);
      expect(kandidat('citra'), findsOneWidget);
      expect(kandidat('gita'), findsNothing);
      expect(kandidat('eka'), findsNothing);
      expect(find.text('Memilih: 1. PK, 2. PM'), findsOneWidget);
      expect(find.text('Bukan pilihan mapel ini'), findsOneWidget);
      expect(find.text('Pilihan 1'), findsNWidgets(2));
      expect(find.text('1 pendaftar lain masih menunggu keputusan dan belum bisa dipilih.'), findsOneWidget);
      // Yang memilih PK (Budi, Dedi) di atas yang tidak memilihnya (Citra).
      expect(tester.getTopLeft(kandidat('dedi')).dy, lessThan(tester.getTopLeft(kandidat('citra')).dy));
      await tester.enterText(find.widgetWithText(TextField, 'Cari nama'), 'ded');
      await tester.pumpAndSettle();
      expect(kandidat('dedi'), findsOneWidget);
      expect(kandidat('budi'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Cari nama'), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada nama yang cocok dengan pencarian.'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('memilih tentor menandai sel dan menaikkan penghitung; untuk sel lain orang itu terpisah di bawah', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
      expect(find.text('Tentor 1/14'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsOneWidget, reason: 'hanya sel yang diubah yang bertanda');
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
      expect(aktif(tester, 'Simpan penempatan'), isTrue);
      // Tombol sel berubah menjadi Ganti. Untuk slot lain, Dedi tidak lagi bercampur dengan yang belum ditempatkan.
      expect(find.descendant(of: pilihSel('A_pk'), matching: find.text('Ganti')), findsOneWidget);
      await ketukDi(tester, pilihSel('B_pk'));
      final letak = [for (final f in [kandidat('budi'), kandidat('citra'), find.text('Sudah ditempatkan'), kandidat('dedi')]) tester.getTopLeft(f).dy];
      expect(letak, [...letak]..sort());
      expect(find.text('Memilihnya menambah tugas, bukan memindahkan.'), findsOneWidget);
      expect(find.descendant(of: kandidat('dedi'), matching: find.text('Sudah di PK kelas A')), findsOneWidget);
      expect(find.textContaining('Sudah di '), findsOneWidget);
    });

    testWidgets('orang yang sudah ditempatkan bisa memegang sel lagi: sel lamanya tetap, peringatannya lunak, dan keduanya tersimpan', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'diperbarui': 2, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      await pilihOrang(tester, 'A_pk', 'dedi');
      await pilihOrang(tester, 'B_pk', 'dedi');
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-B_pk-dedi')), findsOneWidget);
      expect(find.text('Tentor 2/14'), findsOneWidget, reason: 'yang dihitung sel yang terisi, bukan orang');
      await ketukDi(tester, find.byKey(const ValueKey('lipat-peringatan-lunak')));
      expect(find.textContaining('Dedi Contoh ditempatkan di 2 slot'), findsOneWidget);
      expect(find.textContaining('target'), findsNothing);
      expect(find.byKey(const ValueKey('peringatan-keras')), findsNothing);
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(aturSlot(p.fungsi).data['slot'], [
        for (final id in ['A_pk', 'B_pk']) {'slotId': id, 'tentor': ['dedi'], 'dasar': {'tentor': <String>[]}},
      ]);
    });

    testWidgets('satu orang di dua slot: penghitung penuh bila semua sel terisi', (tester) async {
      final d = penempatanPenuh();
      final slot = [for (final s in d.slot) s.id == 'B_pm' ? buatSlot('B', 'pm', tentor: [('t06', 'Tentor 06')], fasilitator: [('f6', 'Fasil 6')]) : s];
      await pasang(tester, _widget, siapkan: isi(slot: slot, pendaftar: d.pendaftar), tinggi: 3000);
      expect(find.text('Tentor 14/14'), findsOneWidget);
      expect(find.text('Fasilitator 7/7'), findsOneWidget);
      expect(find.text('Belum lengkap (0)'), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('lipat-peringatan-lunak')));
      expect(find.textContaining('Tentor 06 ditempatkan di 2 slot'), findsOneWidget);
      expect(find.textContaining('target'), findsNothing);
    });

    testWidgets('mapel yang baru satu kelasnya berfasilitator belum lengkap, dan orang yang sama bisa dipilih untuk semua kelasnya', (tester) async {
      final d = penempatanPenuh();
      final slot = [for (final s in d.slot) s.id == 'B_pm' ? buatSlot('B', 'pm', tentor: [('t13', 'Tentor 13')]) : s];
      final p = await pasang(tester, _widget, siapkan: isi(slot: slot, pendaftar: d.pendaftar), tinggi: 3000);
      p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'diperbarui': 1, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      expect(find.text('Fasilitator 6/7'), findsOneWidget);
      expect(find.text('Belum lengkap (1)'), findsOneWidget);
      final uid = [for (final s in slot) if (s.id == 'A_pm') s.fasilitatorUid.single].single;
      await pilihOrang(tester, 'fasilitator_pm', uid);
      expect(find.text('Fasilitator 7/7'), findsOneWidget);
      expect(find.text('Belum lengkap (0)'), findsOneWidget);
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(aturSlot(p.fungsi).data['slot'], [
        {'slotId': 'B_pm', 'fasilitator': [uid], 'dasar': {'fasilitator': <String>[]}},
      ]);
    });

    testWidgets('pencarian mencakup yang sudah ditempatkan, dan daftar kosong menyebut sebabnya', (tester) async {
      const terima = 'Belum ada fasilitator yang diterima. Terima pendaftarnya di langkah Pendaftar.';
      const semua = 'Semua tentor yang diterima sudah ditempatkan.';
      final tentor = [for (final d in stafContoh()) if (d.peran.nilai == Kontrak.peranTentor && d.uid != 'budi') d];
      await pasang(tester, _widget, siapkan: isi(pendaftar: tentor), tinggi: 3000);
      final cari = find.widgetWithText(TextField, 'Cari nama');
      await ketukDi(tester, pilihSel('fasilitator_pk'));
      expect(find.text(terima), findsOneWidget);
      await ketukDi(tester, find.text('Batal'));

      await pilihOrang(tester, 'A_pk', 'dedi');
      await ketukDi(tester, pilihSel('B_pk'));
      await tester.enterText(cari, 'ded');
      await tester.pumpAndSettle();
      expect(kandidat('dedi'), findsOneWidget);
      expect(kandidat('citra'), findsNothing);
      expect(find.text(semua), findsNothing, reason: 'masih ada yang belum ditempatkan');
      await tester.enterText(cari, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada nama yang cocok dengan pencarian.'), findsOneWidget);
      expect(find.text('Sudah ditempatkan'), findsNothing);
      await ketukDi(tester, find.text('Batal'));

      await pilihOrang(tester, 'A_pu', 'citra');
      await ketukDi(tester, pilihSel('B_pk'));
      expect(find.text(semua), findsOneWidget);
      expect(kandidat('dedi'), findsOneWidget);
      expect(kandidat('citra'), findsOneWidget);
      await tester.enterText(cari, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada nama yang cocok dengan pencarian.'), findsOneWidget);
      expect(find.text(semua), findsNothing);
    });

    testWidgets('satu-satunya tentor yang diterima sudah di sel itu: sebabnya sudah ditempatkan, bukan belum diterima', (tester) async {
      final dedi = [for (final d in stafContoh()) if (d.uid == 'dedi') d];
      await pasang(tester, _widget, siapkan: isi(pendaftar: dedi), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      await ketukDi(tester, pilihSel('A_pk'));
      expect(find.text('Semua tentor yang diterima sudah ditempatkan.'), findsOneWidget);
      expect(kandidat('dedi'), findsNothing);
      expect(find.text('Sudah ditempatkan'), findsNothing);
    });

    testWidgets('menghapus orang dari sel', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pk-dedi')));
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsNothing);
      expect(find.text('Tentor 0/14'), findsOneWidget);
      expect(find.textContaining('Belum disimpan'), findsNothing);
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
    });

    testWidgets('fasilitator berlaku untuk semua kelas pada mapel itu', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await ketukDi(tester, pilihSel('fasilitator_pk'));
      expect(dalamDialog(find.text('Pilih fasilitator Pengetahuan Kuantitatif')), findsOneWidget);
      expect(kandidat('fani'), findsOneWidget);
      expect(kandidat('eka'), findsOneWidget);
      expect(kandidat('budi'), findsNothing);
      await tester.tap(kandidat('fani'));
      await tester.pumpAndSettle();
      expect(find.text('Fasilitator 1/7'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsOneWidget, reason: 'sel tentor mapel itu tidak berubah');
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
      p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'diperbarui': 2, 'peringatan': []}, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(aturSlot(p.fungsi).data, {
        'aksi': Kontrak.aksiKelolaPendaftarAturSlot,
        'programId': pid,
        'slot': [
          {'slotId': 'A_pk', 'fasilitator': ['fani'], 'dasar': {'fasilitator': <String>[]}},
          {'slotId': 'B_pk', 'fasilitator': ['fani'], 'dasar': {'fasilitator': <String>[]}},
        ],
      });
      // Fani sudah memegang pk: untuk mapel lain ia tampil di bawah yang belum ditempatkan.
      await ketukDi(tester, pilihSel('fasilitator_pm'));
      expect(find.descendant(of: kandidat('fani'), matching: find.text('Sudah memegang PK')), findsOneWidget);
      expect(tester.getTopLeft(kandidat('eka')).dy, lessThan(tester.getTopLeft(find.text('Sudah ditempatkan')).dy));
      await tester.tap(kandidat('fani'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('orang-fasilitator_pk-fani')), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-fasilitator_pm-fani')), findsOneWidget);
      expect(find.text('Fasilitator 2/7'), findsOneWidget);
    });

    testWidgets('fasilitator yang tidak seragam antar kelas diberi peringatan', (tester) async {
      final slot = semuaSlot(fasilitator: {'A_pk': ('eka', 'Eka Fasil'), 'B_pk': ('fani', 'Fani Fasil')});
      await pasang(tester, _widget, siapkan: isi(slot: slot), tinggi: 3000);
      expect(find.text('Fasilitator berbeda antar kelas. Memilih di sini menyeragamkannya.'), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-fasilitator_pk-eka')), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-fasilitator_pk-fani')), findsOneWidget);
      // Tanpa disentuh, tidak ada yang berubah.
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
    });
  });

  group('peringatan', () {
    testWidgets('lunak: bukan pilihan mapel tetap bisa disimpan', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'citra');
      await ketukDi(tester, find.byKey(const ValueKey('lipat-peringatan-lunak')));
      expect(find.textContaining('PK bukan pilihan mapel Citra Contoh.'), findsOneWidget);
      expect(find.byKey(const ValueKey('peringatan-keras')), findsNothing);
      expect(find.text('Bukan pilihan mapel ini'), findsOneWidget);
      expect(aktif(tester, 'Simpan penempatan'), isTrue);
    });

    testWidgets('keras: orang belum diterima menonaktifkan Simpan', (tester) async {
      final slot = semuaSlot(tentor: {'A_pu': ('gita', 'Gita Contoh')});
      await pasang(tester, _widget, siapkan: isi(slot: slot), tinggi: 3000);
      expect(find.byKey(const ValueKey('peringatan-keras')), findsOneWidget);
      expect(find.textContaining('Harus diperbaiki sebelum disimpan (1)'), findsOneWidget);
      expect(find.textContaining('Gita Contoh belum diterima sebagai tentor, jadi belum bisa ditempatkan di PU kelas A.'), findsOneWidget);
      await pilihOrang(tester, 'A_pk', 'dedi');
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
      expect(find.text('Simpan dinonaktifkan sampai peringatan yang harus diperbaiki selesai.'), findsOneWidget);
      // Menghapus orang yang bermasalah membuka Simpan lagi.
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pu-gita')));
      expect(find.byKey(const ValueKey('peringatan-keras')), findsNothing);
      expect(aktif(tester, 'Simpan penempatan'), isTrue);
    });
  });

  group('orang yang tidak lagi terdaftar', () {
    const takDikenal = 'Seseorang yang tidak lagi terdaftar';
    List<PendaftarProgram> tanpaDedi() => [for (final d in stafContoh()) if (d.uid != 'dedi') d];

    testWidgets('yang baru dipilih lalu ditolak admin lain tetap bernama, disebut di peringatan, dan bisa dihapus', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      p.repo.isiPendaftarProgram(pid, tanpaDedi());
      await tester.pumpAndSettle();
      final baris = find.byKey(const ValueKey('orang-A_pk-dedi'));
      expect(find.descendant(of: baris, matching: find.text('Dedi Contoh')), findsOneWidget);
      expect(find.textContaining('Dedi Contoh tidak lagi diterima sebagai tentor. Hapus dari PK kelas A.'), findsOneWidget);
      expect(find.textContaining('dedi'), findsNothing, reason: 'uid tidak pernah tampil');
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pk-dedi')));
      expect(baris, findsNothing);
      expect(find.byKey(const ValueKey('peringatan-keras')), findsNothing);
      // Tidak ditawarkan dan tidak dipakai saran lagi.
      await ketukDi(tester, pilihSel('A_pk'));
      expect(kandidat('budi'), findsOneWidget);
      expect(kandidat('dedi'), findsNothing);
      await ketukDi(tester, find.text('Batal'));
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.text('Dedi Contoh'), findsNothing);
    });

    testWidgets('ditolak selagi pemilih terbuka lalu dipilih: tetap bernama', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await ketukDi(tester, pilihSel('A_pk'));
      p.repo.isiPendaftarProgram(pid, tanpaDedi());
      await tester.pumpAndSettle();
      await tester.tap(kandidat('dedi'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Dedi Contoh tidak lagi diterima sebagai tentor.'), findsOneWidget);
      expect(find.textContaining('dedi'), findsNothing);
    });

    testWidgets('namanya tidak pernah dikenal: disebut umum, uid tidak tampil', (tester) async {
      final slot = [
        for (final s in semuaSlot())
          if (s.id == 'A_pk')
            const Slot(id: 'A_pk', kelas: 'A', mapel: 'pk', tentorUid: ['acak-tentor'], fasilitator: [Orang(uid: 'acak-fasil', nama: '')], fasilitatorUid: ['acak-fasil'])
          else
            s,
        // Kelas C sudah dihapus dari struktur.
        const Slot(id: 'C_pk', kelas: 'C', mapel: 'pk', tentorUid: ['acak-luar']),
      ];
      final p = await pasang(tester, _widget, siapkan: isi(slot: slot), tinggi: 3000);
      expect(find.text(takDikenal), findsNWidgets(3));
      expect(find.textContaining('$takDikenal tidak lagi diterima sebagai tentor. Hapus dari PK kelas A.'), findsOneWidget);
      expect(find.textContaining('acak'), findsNothing);
      // Sel yang bentrok dengan orang tak dikenal juga tidak menyebut uid.
      await pilihOrang(tester, 'B_pk', 'dedi');
      p.repo.isiSlot(pid, [for (final s in slot) s.id == 'B_pk' ? const Slot(id: 'B_pk', kelas: 'B', mapel: 'pk', tentorUid: ['acak-lain']) : s]);
      await tester.pumpAndSettle();
      expect(find.text('Diubah orang lain menjadi $takDikenal.'), findsOneWidget);
      expect(find.textContaining('acak'), findsNothing);
    });
  });

  group('saran penempatan', () {
    testWidgets('mengisi sel kosong dari preferensi, tanpa menimpa, dan bisa dibatalkan', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'B_pm', 'budi');
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.byKey(const ValueKey('spanduk-saran')), findsOneWidget);
      expect(find.textContaining('Saran diterapkan di 4 sel (4 Pilihan 1). Periksa dulu, lalu simpan.'), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-B_pm-budi')), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-A_pm-budi')), findsNothing);
      expect(find.byKey(const ValueKey('orang-A_pu-citra')), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-fasilitator_pu-eka')), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-fasilitator_pk-fani')), findsOneWidget);
      expect(find.text('Tentor 3/14'), findsOneWidget);
      expect(find.text('Fasilitator 2/7'), findsOneWidget);

      await ketukDi(tester, find.text('Batalkan saran'));
      expect(find.byKey(const ValueKey('spanduk-saran')), findsNothing);
      expect(find.byKey(const ValueKey('orang-A_pu-citra')), findsNothing);
      expect(find.byKey(const ValueKey('orang-fasilitator_pk-fani')), findsNothing);
      // Pilihan admin sebelum saran tetap ada.
      expect(find.byKey(const ValueKey('orang-B_pm-budi')), findsOneWidget);
      expect(find.text('Tentor 1/14'), findsOneWidget);
    });

    testWidgets('Batalkan saran tidak mengembalikan orang yang tadi dihapus admin', (tester) async {
      await pasang(tester, _widget, siapkan: isi(slot: semuaSlot(tentor: {'A_pu': ('hadi', 'Hadi Contoh')})), tinggi: 3000);
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pu-hadi')));
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.byKey(const ValueKey('orang-A_pu-citra')), findsOneWidget);
      await ketukDi(tester, find.text('Batalkan saran'));
      expect(find.byKey(const ValueKey('orang-A_pu-citra')), findsNothing);
      expect(find.byKey(const ValueKey('orang-A_pu-hadi')), findsNothing);
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
    });

    testWidgets('Batalkan saran juga mengosongkan sel yang diisinya dengan orang yang tadi dihapus admin', (tester) async {
      await pasang(tester, _widget, siapkan: isi(slot: semuaSlot(tentor: {'A_pu': ('citra', 'Citra Contoh')})), tinggi: 3000);
      final citra = find.byKey(const ValueKey('orang-A_pu-citra'));
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pu-citra')));
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(citra, findsOneWidget);
      await ketukDi(tester, find.text('Batalkan saran'));
      expect(citra, findsNothing);
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
    });

    testWidgets('perubahan manual sesudah saran menutup pembatalan saran', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.text('Batalkan saran'), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pu-citra')));
      expect(find.text('Batalkan saran'), findsNothing);
      expect(find.byKey(const ValueKey('orang-B_pk-dedi')), findsOneWidget);
    });

    testWidgets('pesannya menyebut jumlah per nomor pilihan', (tester) async {
      final pendaftar = [
        buatStaf('xena', nama: 'Xena Contoh', status: 'diterima', mapel: ['pk', 'pu']),
        for (final uid in ['yuda', 'zaki']) buatStaf(uid, nama: '$uid Contoh', status: 'diterima', mapel: ['pk']),
      ];
      await pasang(tester, _widget, siapkan: isi(pendaftar: pendaftar), tinggi: 3000);
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.byKey(const ValueKey('orang-A_pu-xena')), findsOneWidget);
      expect(find.text('Saran diterapkan di 3 sel (2 Pilihan 1, 1 Pilihan 2). Periksa dulu, lalu simpan. Isian yang sudah kamu pilih tidak diubah.'), findsOneWidget);
    });

    testWidgets('tanpa kandidat yang cocok: pesan dan tidak ada perubahan', (tester) async {
      await pasang(tester, _widget, siapkan: isi(pendaftar: [buatStaf('gita', nama: 'Gita Contoh', status: 'menunggu')]), tinggi: 3000);
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.textContaining('Belum ada saran'), findsOneWidget);
      expect(find.byKey(const ValueKey('spanduk-saran')), findsNothing);
      expect(find.text('Tentor 0/14'), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('tutup-info-saran')));
      expect(find.textContaining('Belum ada saran'), findsNothing);
    });

    testWidgets('yang memilih mapel sel kosong sudah ditempatkan semua: tidak dipakai lagi, dan pesannya menyebut sebabnya', (tester) async {
      final citra = [for (final d in stafContoh()) if (d.uid == 'citra') d];
      await pasang(tester, _widget, siapkan: isi(pendaftar: citra), tinggi: 3000);
      await pilihOrang(tester, 'A_pu', 'citra');
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.byKey(const ValueKey('orang-B_pu-citra')), findsNothing);
      expect(find.text('Belum ada saran: tidak ada orang yang belum ditempatkan dan memilih mapel sel yang masih kosong.'), findsOneWidget);
    });

    testWidgets('Tutup catatan saran tidak membuang saran yang sudah diterapkan', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      await ketukDi(tester, find.byKey(const ValueKey('tutup-saran')));
      expect(find.byKey(const ValueKey('spanduk-saran')), findsNothing);
      expect(find.byKey(const ValueKey('orang-A_pu-citra')), findsOneWidget);
      expect(find.textContaining('Belum disimpan ('), findsOneWidget);
    });

    testWidgets('tombol saran nonaktif bila tidak ada sel kosong', (tester) async {
      final d = penempatanPenuh();
      await pasang(tester, _widget, siapkan: isi(slot: d.slot, pendaftar: d.pendaftar), tinggi: 3000);
      expect(aktif(tester, 'Saran penempatan'), isFalse);
    });
  });

  group('simpan', () {
    testWidgets('mengirim hanya yang berubah beserta isi lamanya dalam satu panggilan, dan menampilkan hasil server', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      p.fungsi.atur(
        Kontrak.callableKelolaPendaftar,
        {
          'diperbarui': 3,
          'peringatan': ['Slot A_pm belum punya tentor.'],
        },
        aksi: Kontrak.aksiKelolaPendaftarAturSlot,
      );
      await pilihOrang(tester, 'A_pk', 'dedi');
      await pilihOrang(tester, 'A_pu', 'citra');
      await pilihOrang(tester, 'fasilitator_pu', 'eka');
      expect(find.text('Belum disimpan (3 sel)'), findsOneWidget);
      expect(find.text('Diubah (2)'), findsOneWidget, reason: 'jumlah mapel');
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot), hasLength(1));
      final data = aturSlot(p.fungsi).data;
      expect(data['aksi'], Kontrak.aksiKelolaPendaftarAturSlot);
      expect(data['programId'], pid);
      expect(data['slot'], [
        {'slotId': 'A_pu', 'tentor': ['citra'], 'fasilitator': ['eka'], 'dasar': {'tentor': <String>[], 'fasilitator': <String>[]}},
        {'slotId': 'B_pu', 'fasilitator': ['eka'], 'dasar': {'fasilitator': <String>[]}},
        {'slotId': 'A_pk', 'tentor': ['dedi'], 'dasar': {'tentor': <String>[]}},
      ]);
      final banner = find.byKey(const ValueKey('hasil-simpan'));
      // Tanpa angka slot dari server, yang satuannya berbeda dari jumlah sel di bilah.
      expect(find.descendant(of: banner, matching: find.textContaining('Tersimpan.')), findsOneWidget);
      expect(find.text('Penempatan disimpan.'), findsOneWidget);
      expect(find.textContaining('slot diperbarui'), findsNothing);
      expect(find.descendant(of: banner, matching: find.textContaining('Catatan:\n• PM kelas A belum punya tentor.')), findsOneWidget);
      expect(find.textContaining('Belum disimpan'), findsNothing);
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
      expect(find.text('Tentor 2/14'), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('tutup-hasil-simpan')));
      expect(banner, findsNothing);
    });

    testWidgets('galat dari server (belum diterima) ditampilkan dan perubahan tetap ada', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      p.fungsi.aturGalat(
        Kontrak.callableKelolaPendaftar,
        const GalatBimbel(kode: 'failed-precondition', pesan: 'Dedi Contoh belum diterima sebagai tentor.'),
        aksi: Kontrak.aksiKelolaPendaftarAturSlot,
      );
      await pilihOrang(tester, 'A_pk', 'dedi');
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(find.descendant(of: find.byKey(const ValueKey('galat-simpan')), matching: find.text('Dedi Contoh belum diterima sebagai tentor.')), findsOneWidget);
      expect(find.byKey(const ValueKey('hasil-simpan')), findsNothing);
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
      expect(aktif(tester, 'Simpan penempatan'), isTrue);
    });

    testWidgets('panel kesiapan diperiksa ulang sesudah simpan berhasil, juga bila langkahnya sudah ditutup; bukan sesudah ditolak server', (tester) async {
      final fungsi = fungsiKesiapan();
      final terbuka = ValueNotifier(true);
      addTearDown(terbuka.dispose);
      final langkah = ValueListenableBuilder(valueListenable: terbuka, builder: (context, buka, _) => buka ? _widget : const SizedBox());
      await pasang(tester, denganPanelKesiapan(langkah), siapkan: isi(), tinggi: 3000, fungsi: fungsi);
      expect(panggilanKesiapan(fungsi), 1);
      await pilihOrang(tester, 'A_pk', 'dedi');
      fungsi.aturGalat(Kontrak.callableKelolaPendaftar, const GalatBimbel(kode: 'failed-precondition', pesan: 'Dedi Contoh belum diterima sebagai tentor.'), aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(panggilanKesiapan(fungsi), 1);
      fungsi.atur(Kontrak.callableKelolaPendaftar, {'diperbarui': 1, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(panggilanKesiapan(fungsi), 2);

      await pilihOrang(tester, 'A_pu', 'citra');
      final tahan = fungsi.tahan(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      await tester.tap(find.text('Simpan penempatan'));
      await tester.pump();
      terbuka.value = false;
      await tester.pumpAndSettle();
      tahan.complete({'diperbarui': 1, 'peringatan': <Object?>[]});
      await tester.pumpAndSettle();
      expect(panggilanKesiapan(fungsi), 3);
    });

    group('jawaban simpan hilang (A-203)', () {
      const terputus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      const ternyata = 'Penempatan yang tadi dikirim ternyata sudah tersimpan.';
      const belum = 'Perubahan sesudahnya belum, jadi simpan lagi.';
      final galat = find.byKey(const ValueKey('galat-simpan'));
      List<Slot> denganDedi() => semuaSlot(tentor: {'A_pk': ('dedi', 'Dedi Contoh')});

      /// Dedi dikirim dan jawabannya hilang, lalu selnya diganti Budi.
      Future<Pemasangan> gantiSesudahHilang(WidgetTester tester) async {
        final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
        p.fungsi.aturGalat(Kontrak.callableKelolaPendaftar, terputus, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
        await pilihOrang(tester, 'A_pk', 'dedi');
        await ketukDi(tester, find.text('Simpan penempatan'));
        await tutupPesan(tester);
        await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pk-dedi')));
        await pilihOrang(tester, 'A_pk', 'budi');
        return p;
      }

      const selnyaBerubah = GalatBimbel(
        kode: 'failed-precondition',
        pesan: 'Penempatan PK kelas A baru diubah orang lain. Periksa lagi, lalu simpan ulang.',
        rincian: {'alasan': 'berubah'},
      );
      const belumDiterima = GalatBimbel(kode: 'failed-precondition', pesan: 'Budi Contoh belum diterima sebagai tentor.');

      testWidgets('simpanannya ternyata masuk: spanduk merahnya hilang, diberi tahu, dan kesiapan diperiksa ulang', (tester) async {
        final fungsi = fungsiKesiapan()..aturGalat(Kontrak.callableKelolaPendaftar, terputus, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
        final p = await pasang(tester, denganPanelKesiapan(_widget), siapkan: isi(), tinggi: 3000, fungsi: fungsi);
        await pilihOrang(tester, 'A_pk', 'dedi');
        await ketukDi(tester, find.text('Simpan penempatan'));
        expect(galat, findsOneWidget);
        expect(panggilanKesiapan(fungsi), 2, reason: 'penempatannya mungkin sudah berubah');

        p.repo.isiSlot(pid, denganDedi());
        await tester.pumpAndSettle();
        expect(galat, findsNothing);
        expect(find.text(ternyata), findsOneWidget);
        expect(aktif(tester, 'Simpan penempatan'), isFalse);
        expect(panggilanKesiapan(fungsi), 3);
      });

      testWidgets('datanya sampai lebih dulu daripada galatnya: tidak ada spanduk merah yang tertinggal', (tester) async {
        final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
        final tahan = p.fungsi.tahan(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
        await pilihOrang(tester, 'A_pk', 'dedi');
        await tester.tap(find.text('Simpan penempatan'));
        await tester.pump();
        p.repo.isiSlot(pid, denganDedi());
        await tester.pump();
        tahan.completeError(terputus);
        await tester.pumpAndSettle();
        expect(galat, findsNothing);
        expect(find.text(ternyata), findsOneWidget);
      });

      testWidgets('selnya sudah diubah lagi sebelum datanya sampai: tidak disebut diubah orang lain, dan bisa langsung disimpan', (tester) async {
        final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
        p.fungsi.aturGalat(Kontrak.callableKelolaPendaftar, terputus, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
        await pilihOrang(tester, 'A_pk', 'dedi');
        await ketukDi(tester, find.text('Simpan penempatan'));
        await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pk-dedi')));
        await pilihOrang(tester, 'A_pk', 'budi');
        p.repo.isiSlot(pid, denganDedi());
        await tester.pumpAndSettle();
        expect(find.text('$ternyata $belum'), findsOneWidget);
        expect(find.textContaining('orang lain'), findsNothing);
        expect(aktif(tester, 'Simpan penempatan'), isTrue);
        await tutupPesan(tester);
        await ketukDi(tester, find.text('Simpan penempatan'));
        expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot).last.data['slot'], [
          {'slotId': 'A_pk', 'tentor': ['budi'], 'dasar': {'tentor': ['dedi']}},
        ]);
      });

      for (final dataDulu in [true, false]) {
        final kapan = dataDulu ? 'data sampai sebelum penolakannya' : 'data sampai sesudah penolakannya';

        /// Kiriman kedua (Budi) dijawab [tolak].
        Future<Pemasangan> kirimLagi(WidgetTester tester, GalatBimbel tolak) async {
          final p = await gantiSesudahHilang(tester);
          final tahan = p.fungsi.tahan(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
          await tester.tap(find.text('Simpan penempatan'));
          await tester.pump();
          if (dataDulu) {
            p.repo.isiSlot(pid, denganDedi());
            await tester.pump();
          }
          tahan.completeError(tolak);
          await tester.pumpAndSettle();
          if (!dataDulu) {
            await tutupPesan(tester);
            p.repo.isiSlot(pid, denganDedi());
            await tester.pumpAndSettle();
          }
          return p;
        }

        testWidgets('kiriman berikutnya ditolak karena simpanan itu, $kapan: disebut belum tersimpan, dan bisa disimpan lagi', (tester) async {
          final p = await kirimLagi(tester, selnyaBerubah);
          expect(find.text('$ternyata $belum'), findsOneWidget);
          expect(galat, findsNothing);
          expect(find.textContaining('orang lain'), findsNothing);
          expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
          expect(find.byKey(const ValueKey('orang-A_pk-budi')), findsOneWidget);
          await tutupPesan(tester);
          p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'diperbarui': 1, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
          await ketukDi(tester, find.text('Simpan penempatan'));
          expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot).last.data['slot'], [
            {'slotId': 'A_pk', 'tentor': ['budi'], 'dasar': {'tentor': ['dedi']}},
          ]);
        });

        testWidgets('kiriman berikutnya ditolak karena sebab lain, $kapan: sebabnya tetap terbaca', (tester) async {
          await kirimLagi(tester, belumDiterima);
          expect(find.text('$ternyata Perubahan sesudahnya belum tersimpan: ${belumDiterima.pesan}'), findsOneWidget);
          expect(find.descendant(of: galat, matching: find.text(belumDiterima.pesan)), findsOneWidget);
          expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
        });
      }

      testWidgets('kiriman yang sama diulang lalu ditolak, padahal yang pertama sudah masuk: tidak ada galat yang tertinggal', (tester) async {
        final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
        p.fungsi.aturGalat(Kontrak.callableKelolaPendaftar, terputus, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
        await pilihOrang(tester, 'A_pk', 'dedi');
        await ketukDi(tester, find.text('Simpan penempatan'));
        await tutupPesan(tester);
        final tahan = p.fungsi.tahan(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
        await tester.tap(find.text('Simpan penempatan'));
        await tester.pump();
        p.repo.isiSlot(pid, denganDedi());
        await tester.pump();
        tahan.completeError(const GalatBimbel(kode: 'aborted', pesan: 'Server sedang sibuk. Coba lagi.'));
        await tester.pumpAndSettle();
        expect(find.text(ternyata), findsOneWidget);
        expect(galat, findsNothing);
        expect(find.textContaining('Belum disimpan'), findsNothing);
      });

      testWidgets('perubahannya dibuang admin sendiri: tidak dikira tersimpan', (tester) async {
        final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
        p.fungsi.aturGalat(Kontrak.callableKelolaPendaftar, terputus, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
        await pilihOrang(tester, 'A_pk', 'dedi');
        await ketukDi(tester, find.text('Simpan penempatan'));
        await ketukDi(tester, find.text('Buang perubahan'));
        await ketukDi(tester, find.text('Buang'));
        expect(find.text('Belum disimpan (1 sel)'), findsNothing);
        expect(find.text(ternyata), findsNothing);
      });
    });

    testWidgets('tombol dinonaktifkan selama menyimpan', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      final tahan = p.fungsi.tahan(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      await pilihOrang(tester, 'A_pk', 'dedi');
      await tester.ensureVisible(find.text('Simpan penempatan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan penempatan'));
      await tester.pump();
      expect(find.text('Menyimpan'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Menyimpan')).onPressed, isNull);
      expect(aktif(tester, 'Saran penempatan'), isFalse);
      tahan.complete({'diperbarui': 1, 'peringatan': []});
      await tester.pumpAndSettle();
      expect(find.text('Simpan penempatan'), findsOneWidget);
    });

    testWidgets('buang perubahan bertanya dulu, lalu mengembalikan isi dari server', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      await pilihOrang(tester, 'fasilitator_pk', 'fani');
      await ketukDi(tester, find.text('Buang perubahan'));
      expect(find.text('2 sel penempatan yang belum disimpan akan dibuang.'), findsOneWidget);
      await ketukDi(tester, find.text('Batal'));
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
      expect(find.text('Belum disimpan (2 sel)'), findsOneWidget);

      await ketukDi(tester, find.text('Buang perubahan'));
      await ketukDi(tester, find.text('Buang'));
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsNothing);
      expect(find.byKey(const ValueKey('orang-fasilitator_pk-fani')), findsNothing);
      expect(find.textContaining('Belum disimpan'), findsNothing);
    });

    testWidgets('melapor perubahan ke saluran editor program: memilih orang true, membuang false', (tester) async {
      final lapor = <bool>[];
      await pasang(tester, SaluranBerubah(padaBerubah: lapor.add, child: _widget), siapkan: isi(), tinggi: 3000);
      expect(lapor, isEmpty);
      await pilihOrang(tester, 'A_pk', 'dedi');
      expect(lapor, [true]);
      await pilihOrang(tester, 'B_pk', 'budi');
      expect(lapor, [true], reason: 'nilai sama tidak dilaporkan ulang');
      await ketukDi(tester, find.text('Buang perubahan'));
      await ketukDi(tester, find.text('Buang'));
      expect(lapor, [true, false]);
    });

    testWidgets('data baru dari server tidak menimpa isian yang belum disimpan', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      p.repo.isiSlot(pid, semuaSlot(tentor: {'A_pu': ('citra', 'Citra Contoh')}));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-A_pu-citra')), findsOneWidget);
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
    });
  });

  group('dua admin sekaligus', () {
    const kirimanA = {'slotId': 'A_pk', 'tentor': ['dedi'], 'dasar': {'tentor': <String>[]}};
    final simpan = find.text('Simpan penempatan');
    Finder orang(String kunci, String uid) => find.byKey(ValueKey('orang-$kunci-$uid'));
    void jawabSimpan(FakeFungsiBimbel f) =>
        f.atur(Kontrak.callableKelolaPendaftar, {'diperbarui': 1, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaPendaftarAturSlot);

    testWidgets('fasilitator datang dari server selagi tentor belum disimpan: keduanya tampil dan hanya tentor yang terkirim', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      jawabSimpan(p.fungsi);
      await pilihOrang(tester, 'A_pk', 'dedi');
      p.repo.isiSlot(pid, semuaSlot(fasilitator: {'A_pk': ('fani', 'Fani Fasil'), 'B_pk': ('fani', 'Fani Fasil')}));
      await tester.pumpAndSettle();
      expect(orang('A_pk', 'dedi'), findsOneWidget);
      expect(orang('fasilitator_pk', 'fani'), findsOneWidget);
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
      await ketukDi(tester, simpan);
      expect(aturSlot(p.fungsi).data['slot'], [kirimanA]);
    });

    testWidgets('slot lain berubah selagi pemilih terbuka: isinya tampil, tidak ikut belum disimpan', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      jawabSimpan(p.fungsi);
      await ketukDi(tester, pilihSel('A_pk'));
      p.repo.isiSlot(pid, semuaSlot(tentor: {'A_pu': ('citra', 'Citra Contoh')}, fasilitator: {'A_pk': ('fani', 'Fani Fasil'), 'B_pk': ('fani', 'Fani Fasil')}));
      await tester.pumpAndSettle();
      await tester.tap(kandidat('dedi'));
      await tester.pumpAndSettle();
      expect(orang('A_pk', 'dedi'), findsOneWidget);
      expect(orang('A_pu', 'citra'), findsOneWidget);
      expect(orang('fasilitator_pk', 'fani'), findsOneWidget);
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
      await ketukDi(tester, simpan);
      expect(aturSlot(p.fungsi).data['slot'], [kirimanA]);
    });

    testWidgets('sel yang sama diubah orang lain: ditandai, Simpan menunggu, dan admin memilih isinya', (tester) async {
      const tanda = 'Diubah orang lain menjadi Budi Contoh.';
      const tahan = 'Simpan menunggu: 1 sel juga diubah orang lain. Pilih dulu isinya di sel yang bertanda.';
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      jawabSimpan(p.fungsi);
      // Diubah selagi pemilih terbuka: isi yang tertutup dialog itu tidak diam-diam diganti.
      await ketukDi(tester, pilihSel('A_pk'));
      p.repo.isiSlot(pid, semuaSlot(tentor: {'A_pk': ('budi', 'Budi Contoh')}));
      await tester.pumpAndSettle();
      await tester.tap(kandidat('dedi'));
      await tester.pumpAndSettle();
      expect(find.text(tanda), findsOneWidget);
      expect(find.text(tahan), findsOneWidget);
      expect(orang('A_pk', 'dedi'), findsOneWidget);
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
      expect(pilihSel('A_pk'), findsNothing, reason: 'pilih isinya dulu, baru ubah lagi');

      await ketukDi(tester, find.text('Pakai yang terbaru'));
      expect(orang('A_pk', 'budi'), findsOneWidget);
      expect(orang('A_pk', 'dedi'), findsNothing);
      expect(find.textContaining('Belum disimpan'), findsNothing);
      expect(find.text(tahan), findsNothing);

      // Diubah sesudah dipilih, lalu admin ini mempertahankan isiannya.
      await pilihOrang(tester, 'A_pk', 'dedi');
      p.repo.isiSlot(pid, semuaSlot(tentor: {'A_pk': ('citra', 'Citra Contoh')}));
      await tester.pumpAndSettle();
      expect(find.text('Diubah orang lain menjadi Citra Contoh.'), findsOneWidget);
      await ketukDi(tester, find.text('Tetap pakai isianku'));
      expect(find.textContaining('Diubah orang lain'), findsNothing);
      expect(find.text('Belum disimpan (1 sel)'), findsOneWidget);
      await ketukDi(tester, simpan);
      expect(aturSlot(p.fungsi).data['slot'], [
        {'slotId': 'A_pk', 'tentor': ['dedi'], 'dasar': {'tentor': ['citra']}},
      ]);
    });

    testWidgets('sel fasilitator dikosongkan orang lain; isi yang sama dengan server dianggap tersimpan', (tester) async {
      final penuh = {'A_pk': ('eka', 'Eka Fasil'), 'B_pk': ('eka', 'Eka Fasil')};
      final p = await pasang(tester, _widget, siapkan: isi(slot: semuaSlot(fasilitator: penuh)), tinggi: 3000);
      await pilihOrang(tester, 'fasilitator_pk', 'fani');
      p.repo.isiSlot(pid, semuaSlot());
      await tester.pumpAndSettle();
      expect(find.text('Dikosongkan orang lain.'), findsOneWidget);
      p.repo.isiSlot(pid, semuaSlot(fasilitator: {'A_pk': ('fani', 'Fani Fasil'), 'B_pk': ('fani', 'Fani Fasil')}));
      await tester.pumpAndSettle();
      expect(find.text('Dikosongkan orang lain.'), findsNothing);
      expect(orang('fasilitator_pk', 'fani'), findsOneWidget);
      expect(find.textContaining('Belum disimpan'), findsNothing);
    });

    testWidgets('data server tiba sebelum jawaban simpan: tidak dianggap diubah orang lain, dan isi yang lebih baru dipakai', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      for (final (uid, nama) in [('dedi', 'Dedi Contoh'), ('citra', 'Citra Contoh')]) {
        final tahan = p.fungsi.tahan(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
        await pilihOrang(tester, 'A_pk', 'dedi');
        await tester.tap(simpan);
        await tester.pump();
        p.repo.isiSlot(pid, semuaSlot(tentor: {'A_pk': (uid, nama)}));
        await tester.pump();
        tahan.complete({'diperbarui': 1, 'peringatan': <Object?>[]});
        await tester.pumpAndSettle();
        expect(orang('A_pk', uid), findsOneWidget);
        expect(find.textContaining('Belum disimpan'), findsNothing, reason: uid);
        expect(find.textContaining('orang lain'), findsNothing, reason: uid);
        p.repo.isiSlot(pid, semuaSlot());
        await tester.pumpAndSettle();
      }
    });

    testWidgets('Batalkan saran sesudah data server berubah hanya mengosongkan sel dari saran', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(orang('A_pu', 'citra'), findsOneWidget);
      // Admin lain menempatkan tentor di sel yang tidak diisi saran, dan menyimpan orang yang sama dengan saran di PU.
      p.repo.isiSlot(pid, semuaSlot(tentor: {'A_lbe': ('hadi', 'Hadi Contoh')}, fasilitator: {'A_pu': ('eka', 'Eka Fasil'), 'B_pu': ('eka', 'Eka Fasil')}));
      await tester.pumpAndSettle();
      await ketukDi(tester, find.text('Batalkan saran'));
      expect(orang('A_pu', 'citra'), findsNothing);
      expect(orang('A_lbe', 'hadi'), findsOneWidget);
      expect(orang('fasilitator_pu', 'eka'), findsOneWidget, reason: 'sudah tersimpan di server');
      expect(find.textContaining('Belum disimpan'), findsNothing);
    });

    testWidgets('Batalkan saran tidak mengosongkan sel yang sesudah saran diganti orang lain', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(slot: semuaSlot(tentor: {'A_pu': ('citra', 'Citra Contoh')})), tinggi: 3000);
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pu-citra')));
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(orang('A_pu', 'citra'), findsOneWidget);
      p.repo.isiSlot(pid, semuaSlot(tentor: {'A_pu': ('hadi', 'Hadi Contoh')}));
      await tester.pumpAndSettle();
      await ketukDi(tester, find.text('Batalkan saran'));
      expect(orang('A_pu', 'hadi'), findsOneWidget);
      expect(find.textContaining('Belum disimpan'), findsNothing);
    });

    testWidgets('sel yang juga diubah orang lain tampil di filter mana pun, karena Simpan menunggu pilihannya', (tester) async {
      final d = penempatanPenuh();
      List<Slot> slot({Staf? tentorPu}) => [
        for (final s in d.slot)
          if (s.id == 'A_pu')
            buatSlot('A', 'pu', tentor: [?tentorPu], fasilitator: [for (final o in s.fasilitator) (o.uid, o.nama)])
          else
            s,
      ];
      final p = await pasang(tester, _widget, siapkan: isi(slot: slot(), pendaftar: d.pendaftar), tinggi: 3000);
      final barisPu = find.byKey(const ValueKey('baris-mapel-pu'));
      await ketukDi(tester, find.byKey(const ValueKey('saring-penempatan-kosong')));
      await pilihOrang(tester, 'A_pu', 't00');
      expect(barisPu, findsNothing, reason: 'sel kosong terakhirnya sudah diisi');
      p.repo.isiSlot(pid, slot(tentorPu: ('t07', 'Tentor 07')));
      await tester.pumpAndSettle();
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
      expect(find.descendant(of: barisPu, matching: find.text('Diubah orang lain menjadi Tentor 07.')), findsOneWidget);
      expect(find.text('Tidak ada yang cocok'), findsNothing);
      await ketukDi(tester, find.text('Tetap pakai isianku'));
      expect(barisPu, findsNothing);
      expect(aktif(tester, 'Simpan penempatan'), isTrue);
    });
  });

  group('slot di luar struktur (belum diselaraskan)', () {
    // Kelas C dan mapel "kimia" sudah dihapus dari struktur. Hanya C_pu yang masih berisi orang.
    List<Slot> slotLama() => [
      ...semuaSlot(),
      buatSlot('C', 'pu', tentor: [('budi', 'Budi Contoh')], fasilitator: [('eka', 'Eka Fasil')]),
      buatSlot('C', 'pk'),
      buatSlot('A', 'kimia'),
    ];
    final kartu = find.byKey(const ValueKey('slot-luar-C_pu'));
    Finder diKartu(Finder f) => find.descendant(of: kartu, matching: f);

    testWidgets('yang berisi orang tampil bertanda; tidak masuk matriks, target, dan saran', (tester) async {
      await pasang(tester, _widget, siapkan: isi(slot: slotLama()), tinggi: 3000);
      expect(diKartu(find.text('Kelas C, Penalaran Umum')), findsOneWidget);
      expect(diKartu(find.text('Tidak ada lagi di struktur, keluarkan orangnya.')), findsOneWidget);
      expect(diKartu(find.text('Budi Contoh')), findsOneWidget);
      expect(diKartu(find.text('Eka Fasil')), findsOneWidget);
      expect(diKartu(find.byType(OutlinedButton)), findsNothing, reason: 'tidak bisa diisi orang baru');
      expect(find.textContaining('Tidak ada lagi di struktur'), findsOneWidget, reason: 'slot kosong di luar struktur tidak tampil');
      expect(find.textContaining('kimia'), findsNothing);
      expect(find.text('Tentor kelas C'), findsOneWidget, reason: 'matriks hanya memuat kelas di struktur');

      expect(find.text('Tentor 0/14'), findsOneWidget);
      expect(find.text('Fasilitator 0/7'), findsOneWidget);
      expect(find.text('Semua mapel (7)'), findsOneWidget);
      expect(find.text('Belum lengkap (7)'), findsOneWidget);

      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.textContaining('Saran diterapkan di 5 sel (5 Pilihan 1).'), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-A_pk-budi')), findsOneWidget, reason: 'orang di slot lama tetap bisa ditempatkan');
      expect(diKartu(find.text('Budi Contoh')), findsOneWidget, reason: 'saran tidak menyentuh slot lama');
      expect(find.text('Belum disimpan (5 sel)'), findsOneWidget, reason: 'sama dengan jumlah sel yang diisi saran');
    });

    testWidgets('orangnya dikeluarkan lalu disimpan: slotnya hilang dari layar', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(slot: slotLama()), tinggi: 3000);
      p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'diperbarui': 2, 'peringatan': []}, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      await ketukDi(tester, diKartu(find.byTooltip('Hapus Budi Contoh dari Tentor kelas C')));
      await ketukDi(tester, diKartu(find.byTooltip('Hapus Eka Fasil dari Fasilitator')));
      expect(diKartu(find.text('Belum disimpan')), findsNWidgets(2));
      await pilihOrang(tester, 'A_pk', 'dedi');
      expect(find.text('Belum disimpan (3 sel)'), findsOneWidget, reason: 'mengisi sel lain tidak mengembalikan slot lama');
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(aturSlot(p.fungsi).data['slot'], [
        {'slotId': 'A_pk', 'tentor': ['dedi'], 'dasar': {'tentor': <String>[]}},
        {'slotId': 'C_pu', 'tentor': <String>[], 'fasilitator': <String>[], 'dasar': {'tentor': ['budi'], 'fasilitator': ['eka']}},
      ]);
      expect(kartu, findsNothing);
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
    });

    testWidgets('juga diubah orang lain: hanya bisa memakai yang terbaru', (tester) async {
      const budi = ('budi', 'Budi Contoh');
      List<Slot> isiC(List<Staf> tentor) => [...semuaSlot(), buatSlot('C', 'pu', tentor: tentor)];
      final p = await pasang(tester, _widget, siapkan: isi(slot: isiC([budi, ('citra', 'Citra Contoh')])), tinggi: 3000);
      await ketukDi(tester, diKartu(find.byTooltip('Hapus Budi Contoh dari Tentor kelas C')));
      p.repo.isiSlot(pid, isiC([budi]));
      await tester.pumpAndSettle();
      expect(diKartu(find.text('Diubah orang lain menjadi Budi Contoh.')), findsOneWidget);
      expect(find.text('Tetap pakai isianku'), findsNothing, reason: 'server menolak orang yang sudah tidak ada di slot itu');
      await ketukDi(tester, find.text('Pakai yang terbaru'));
      expect(diKartu(find.byTooltip('Hapus Budi Contoh dari Tentor kelas C')), findsOneWidget);
      expect(diKartu(find.text('Citra Contoh')), findsNothing);
      expect(find.textContaining('Belum disimpan'), findsNothing);
    });

    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('tanpa overflow ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await pasang(tester, _widget, siapkan: isi(slot: slotLama()), lebar: lebar, tinggi: tinggi, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(['Kelas C, Penalaran Umum', 'Tidak ada lagi di struktur, keluarkan orangnya.', 'Budi Contoh', 'Eka Fasil', 'Penalaran Matematika']));
        });
      }
    }
  });

  group('hanya baca', () {
    testWidgets('program selesai: isi tampil tetapi tidak bisa diubah', (tester) async {
      final d = penempatanPenuh();
      await pasang(tester, _widget, siapkan: isi(slot: d.slot, pendaftar: d.pendaftar, status: 'selesai'), tinggi: 3000);
      expect(find.text('Program ini sudah selesai. Penempatan hanya bisa dibaca.'), findsOneWidget);
      expect(find.text('Tentor 03'), findsOneWidget);
      expect(find.text('Simpan penempatan'), findsNothing);
      expect(find.byKey(const ValueKey('tombol-saran')), findsNothing);
      expect(find.byKey(const ValueKey('pilih-A_pk')), findsNothing);
      expect(find.byKey(const ValueKey('hapus-A_pk-t03')), findsNothing);
    });
  });

  group('empat ukuran dan dua skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('penempatan penuh ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          final d = penempatanPenuh();
          await pasang(tester, _widget, siapkan: isi(slot: d.slot, pendaftar: d.pendaftar), lebar: lebar, tinggi: tinggi, skala: skala);
// Telusuri ketujuh mapel bertahap: mapel pertama sampai terakhir dengan tentor dan fasilitatornya.
final h = await telusuriSemua(tester);
expect(h.teks, containsAll([
  'Penempatan',
  'Tentor 14/14',
  'Fasilitator 7/7',
  'Tidak ada peringatan. Penempatan sudah lengkap.',
  'Simpan penempatan',
  'Penalaran Umum',
  'Tentor 00',
  'Fasil 0',
  'Pengetahuan Kuantitatif',
  'Tentor 10',
  'Penalaran Matematika',
  'Tentor 13',
  'Fasil 6',
]));
expect(find.byKey(const ValueKey('baris-mapel-pm')), findsOneWidget);
        });

        testWidgets('slot kosong, saran, peringatan, pemilih, dan sel yang diubah orang lain ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          const gita = ('gita', 'Gita Contoh');
          final p = await pasang(tester, _widget, siapkan: isi(slot: semuaSlot(tentor: {'A_pu': gita})), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.byKey(const ValueKey('lipat-peringatan-lunak')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('lipat-peringatan-lunak')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.byKey(const ValueKey('tombol-saran')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('tombol-saran')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await gulirKe(tester, pilihSel('A_pk'));
          await tester.tap(pilihSel('A_pk'));
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Batal'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          p.repo.isiSlot(pid, semuaSlot(tentor: {'A_pu': gita, 'A_pk': ('hadi', 'Hadi Contoh Bernama Panjang')}));
          await tester.pumpAndSettle();
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(['Diubah orang lain menjadi Hadi Contoh Bernama Panjang.', 'Pakai yang terbaru', 'Tetap pakai isianku']));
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
          r.gagal(KunciRepo.slot(pid), const GalatBimbel(kode: 'unavailable', pesan: 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'));
          r.isiPendaftarProgram(pid, stafContoh());
        },
      );
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('arahan 360x640 skala 2.0', (tester) async {
      await pasang(tester, _widget, lebar: 360, tinggi: 640, skala: 2.0, siapkan: isi(pertemuanDibuat: false));
      expect(find.text('Buat pertemuan dulu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
