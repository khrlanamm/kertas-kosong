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
      expect(peta['A_pm']!.tentor, ['budi']);
      expect(peta['A_pk']!.tentor, ['dedi']);
      expect(peta['B_pk']!.tentor, isEmpty);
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

    test('slotBerubah, samaIsi, dan hitungSelKosong', () {
      final dasar = slotPenempatanDari(semuaSlot());
      final baru = aturSel(dasar, peran: Kontrak.peranFasilitator, slotIds: ['A_pk', 'B_pk'], uid: ['fani']);
      expect(slotBerubah(baru, {for (final s in dasar) s.id: s}), ['A_pk', 'B_pk']);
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
      expect(find.textContaining('Kelas A, PK belum punya tentor.'), findsNothing);
      expect(find.textContaining(RegExp(r'^Tampilkan \d+ peringatan$')), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('lipat-peringatan-lunak')));
      expect(find.textContaining('Kelas A, PK belum punya tentor.'), findsOneWidget);
      expect(find.textContaining('A_pk'), findsNothing);
      expect(find.text('Belum diisi'), findsNWidgets(14 + 7));
      await ketukDi(tester, find.byKey(const ValueKey('lipat-peringatan-lunak')));
      expect(find.textContaining('Kelas A, PK belum punya tentor.'), findsNothing);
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
      expect(dalamDialog(find.text('Pilih Tentor untuk Tentor kelas A, Pengetahuan Kuantitatif')), findsOneWidget);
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

    testWidgets('memilih tentor menandai sel, menaikkan penghitung, dan mengunci orang itu di slot lain', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
      expect(find.text('Tentor 1/14'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsWidgets);
      expect(find.text('Belum disimpan (1 slot)'), findsOneWidget);
      expect(aktif(tester, 'Simpan penempatan'), isTrue);
      // Tombol sel berubah menjadi Ganti, dan Dedi tidak lagi ditawarkan untuk slot lain.
      expect(find.descendant(of: pilihSel('A_pk'), matching: find.text('Ganti')), findsOneWidget);
      await ketukDi(tester, pilihSel('B_pk'));
      expect(kandidat('dedi'), findsNothing);
      expect(kandidat('budi'), findsOneWidget);
    });

    testWidgets('menghapus orang dari sel', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pk-dedi')));
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsNothing);
      expect(find.text('Tentor 0/14'), findsOneWidget);
      expect(find.text('Belum disimpan (1 slot)'), findsNothing);
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
    });

    testWidgets('fasilitator berlaku untuk semua kelas pada mapel itu', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await ketukDi(tester, pilihSel('fasilitator_pk'));
      expect(kandidat('fani'), findsOneWidget);
      expect(kandidat('eka'), findsOneWidget);
      expect(kandidat('budi'), findsNothing);
      await tester.tap(kandidat('fani'));
      await tester.pumpAndSettle();
      expect(find.text('Fasilitator 1/7'), findsOneWidget);
      p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'diperbarui': 2, 'peringatan': []}, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(aturSlot(p.fungsi).data, {
        'aksi': Kontrak.aksiKelolaPendaftarAturSlot,
        'programId': pid,
        'slot': [
          {'slotId': 'A_pk', 'tentor': <String>[], 'fasilitator': ['fani']},
          {'slotId': 'B_pk', 'tentor': <String>[], 'fasilitator': ['fani']},
        ],
      });
      // Fani sudah memegang pk: tidak ditawarkan untuk mapel lain.
      await ketukDi(tester, pilihSel('fasilitator_pm'));
      expect(kandidat('fani'), findsNothing);
      expect(kandidat('eka'), findsOneWidget);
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
      expect(find.textContaining('Gita Contoh belum diterima sebagai tentor, jadi belum bisa ditempatkan di kelas A, PU.'), findsOneWidget);
      await pilihOrang(tester, 'A_pk', 'dedi');
      expect(find.text('Belum disimpan (1 slot)'), findsOneWidget);
      expect(aktif(tester, 'Simpan penempatan'), isFalse);
      expect(find.text('Simpan dinonaktifkan sampai peringatan yang harus diperbaiki selesai.'), findsOneWidget);
      // Menghapus orang yang bermasalah membuka Simpan lagi.
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pu-gita')));
      expect(find.byKey(const ValueKey('peringatan-keras')), findsNothing);
      expect(aktif(tester, 'Simpan penempatan'), isTrue);
    });
  });

  group('saran penempatan', () {
    testWidgets('mengisi sel kosong dari preferensi, tanpa menimpa, dan bisa dibatalkan', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'B_pm', 'budi');
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.byKey(const ValueKey('spanduk-saran')), findsOneWidget);
      expect(find.textContaining('Saran diterapkan di 4 sel.'), findsOneWidget);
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

    testWidgets('perubahan manual sesudah saran menutup pembatalan saran', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await ketukDi(tester, find.byKey(const ValueKey('tombol-saran')));
      expect(find.text('Batalkan saran'), findsOneWidget);
      await ketukDi(tester, find.byKey(const ValueKey('hapus-A_pu-citra')));
      expect(find.text('Batalkan saran'), findsNothing);
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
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
    testWidgets('mengirim semua slot yang berubah dalam satu panggilan dan menampilkan hasil server', (tester) async {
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
      expect(find.text('Belum disimpan (3 slot)'), findsOneWidget);
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(p.fungsi.panggilanUntuk(Kontrak.callableKelolaPendaftar, aksi: Kontrak.aksiKelolaPendaftarAturSlot), hasLength(1));
      final data = aturSlot(p.fungsi).data;
      expect(data['aksi'], Kontrak.aksiKelolaPendaftarAturSlot);
      expect(data['programId'], pid);
      expect(data['slot'], [
        {'slotId': 'A_pu', 'tentor': ['citra'], 'fasilitator': ['eka']},
        {'slotId': 'B_pu', 'tentor': <String>[], 'fasilitator': ['eka']},
        {'slotId': 'A_pk', 'tentor': ['dedi'], 'fasilitator': <String>[]},
      ]);
      final banner = find.byKey(const ValueKey('hasil-simpan'));
      expect(find.descendant(of: banner, matching: find.textContaining('Tersimpan: 3 slot diperbarui.')), findsOneWidget);
      expect(find.descendant(of: banner, matching: find.textContaining('Kelas A, PM belum punya tentor.')), findsOneWidget);
      expect(find.text('Belum disimpan (3 slot)'), findsNothing);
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
      expect(find.text('Belum disimpan (1 slot)'), findsOneWidget);
      expect(aktif(tester, 'Simpan penempatan'), isTrue);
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

    testWidgets('buang perubahan mengembalikan isi dari server', (tester) async {
      await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      await ketukDi(tester, find.text('Buang perubahan'));
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsNothing);
      expect(find.text('Belum disimpan (1 slot)'), findsNothing);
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
      expect(lapor, [true, false]);
    });

    testWidgets('data baru dari server tidak menimpa isian yang belum disimpan', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(), tinggi: 3000);
      await pilihOrang(tester, 'A_pk', 'dedi');
      p.repo.isiSlot(pid, semuaSlot(tentor: {'A_pu': ('citra', 'Citra Contoh')}));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-A_pu-citra')), findsOneWidget);
      expect(find.text('Belum disimpan (1 slot)'), findsOneWidget);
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
      expect(find.textContaining('Saran diterapkan di 5 sel.'), findsOneWidget);
      expect(find.byKey(const ValueKey('orang-A_pm-budi')), findsOneWidget, reason: 'orang di slot lama tetap bisa ditempatkan');
      expect(diKartu(find.text('Budi Contoh')), findsOneWidget, reason: 'saran tidak menyentuh slot lama');
      // A_pu, B_pu, A_pk, B_pk, dan A_pm; bukan C_pu.
      expect(find.text('Belum disimpan (5 slot)'), findsOneWidget);
    });

    testWidgets('orangnya dikeluarkan lalu disimpan: slotnya hilang dari layar', (tester) async {
      final p = await pasang(tester, _widget, siapkan: isi(slot: slotLama()), tinggi: 3000);
      p.fungsi.atur(Kontrak.callableKelolaPendaftar, {'diperbarui': 2, 'peringatan': []}, aksi: Kontrak.aksiKelolaPendaftarAturSlot);
      await ketukDi(tester, diKartu(find.byTooltip('Hapus Budi Contoh dari Tentor kelas C')));
      await ketukDi(tester, diKartu(find.byTooltip('Hapus Eka Fasil dari Fasilitator')));
      expect(diKartu(find.text('Belum disimpan')), findsNWidgets(2));
      await pilihOrang(tester, 'A_pk', 'dedi');
      expect(find.text('Belum disimpan (2 slot)'), findsOneWidget, reason: 'mengisi sel lain tidak mengembalikan slot lama');
      await ketukDi(tester, find.text('Simpan penempatan'));
      expect(aturSlot(p.fungsi).data['slot'], [
        {'slotId': 'A_pk', 'tentor': ['dedi'], 'fasilitator': <String>[]},
        {'slotId': 'C_pu', 'tentor': <String>[], 'fasilitator': <String>[]},
      ]);
      expect(kartu, findsNothing);
      expect(find.byKey(const ValueKey('orang-A_pk-dedi')), findsOneWidget);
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

        testWidgets('slot kosong, saran, peringatan, dan pemilih ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          final slot = semuaSlot(tentor: {'A_pu': ('gita', 'Gita Contoh')});
          await pasang(tester, _widget, siapkan: isi(slot: slot), lebar: lebar, tinggi: tinggi, skala: skala);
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
