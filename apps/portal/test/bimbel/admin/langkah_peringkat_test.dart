import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show PendaftarProgram;
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/halaman/bimbel/admin/langkah_peringkat.dart';
import 'package:portal/halaman/bimbel/admin/pemantauan/penyedia.dart';
import 'package:portal/halaman/bimbel/admin/peringkat/baris_peringkat.dart';
import 'package:portal/halaman/bimbel/admin/peringkat/susunan_peringkat.dart';
import 'package:portal/data/bimbel/model_program.dart' show TampilNama;
import 'package:portal/data/model.dart' show Pengguna;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/widget/bimbel/bersama/riwayat_poin.dart' show BarisEntriPoin;

import '../bantu/bantu_csv.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bersama/bantu_bersama.dart' show absenUji;
import 'bantu_langkah.dart';
import '../bantu/bantu_telusur.dart';
import 'pendaftar/bantu_seleksi.dart' show buatPeserta, buatStaf;

// Tes langkah Peringkat: papan (urut, seri, pencarian, kelas), identitas peserta, koreksi poin (payload, id idempoten, galat),
// hitung ulang berhalaman, catatan nama tampil, CSV, keadaan memuat dan galat, dan tampilan pada empat ukuran dan dua skala teks.
// Tes yang tidak mengisi pendaftar memeriksa papan selama daftar pendaftarnya belum termuat.

const String _pid = idProgramContoh;
final DateTime _sekarang = DateTime.utc(2027, 3, 1, 5);

Skor _skor(String uid, String nama, int poin, {int hadir = 1, String kelas = 'A', int lintas = 0, int bonus = 0, int abstrak = 0, int koreksi = 0}) =>
    Skor.dariMap(uid, {'nama': nama, 'kelas': kelas, 'poin': poin, 'hadir': hadir, 'lintas': lintas, 'bonus': bonus, 'abstrak': abstrak, 'koreksi': koreksi});

/// Papan contoh: Budi dan Citra seri di peringkat 2 (Citra lebih sering hadir, jadi tampil lebih dulu), Dewi di peringkat 4.
List<Skor> _papan() => [
  _skor('u-dewi', 'Dewi K.', 10, hadir: 1, kelas: 'B'),
  _skor('u-budi', 'Budi S.', 40, hadir: 3, lintas: 1, bonus: 5, koreksi: -5),
  _skor('u-ani', 'Ani P.', 55, hadir: 4, abstrak: 5),
  _skor('u-citra', 'Citra R.', 40, hadir: 4, kelas: 'B'),
];

/// Nama lengkap peserta di balik [_papan].
List<PendaftarProgram> _pendaftar() => [
  buatPeserta('u-dewi', nama: 'Dewi Kartika', status: 'diterima', kelas: 'B'),
  buatPeserta('u-budi', nama: 'Budi Santoso', status: 'diterima', kelas: 'A'),
  buatPeserta('u-ani', nama: 'Ani Pratiwi', status: 'diterima', kelas: 'A'),
  buatPeserta('u-citra', nama: 'Citra Rahma', status: 'diterima', kelas: 'B'),
];

class _Unduhan {
  final List<({String nama, String isi, String mime})> berkas = [];

  Future<void> panggil(String nama, String isi, {String mime = 'text/plain'}) async => berkas.add((nama: nama, isi: isi, mime: mime));
}

/// Aliran pendaftar berhenti sesudah gagal, seperti Firestore: daftarnya baru datang bila alirannya dibuka lagi.
class _RepoPendaftarGagalDulu extends FakeRepoBimbel {
  _RepoPendaftarGagalDulu(this.pendaftar);

  final List<PendaftarProgram> pendaftar;
  bool _pernahDibuka = false;

  @override
  Stream<List<PendaftarProgram>> pantauPendaftarProgram(String pid) {
    if (_pernahDibuka) return Stream.value(pendaftar);
    _pernahDibuka = true;
    return Stream.error(GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
  }
}

/// Repo yang koreksi poinnya gagal dimuat pada langganan pertama, dengan sebab yang sama.
class _RepoKoreksiGagalDulu extends FakeRepoBimbel {
  bool _pernahDibuka = false;

  @override
  Stream<List<Koreksi>> pantauKoreksiSaya(String pid, String uid) {
    if (_pernahDibuka) return Stream.value(const []);
    _pernahDibuka = true;
    return Stream.error(GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
  }
}

FakeRepoBimbel _repo({
  List<Skor>? skor,
  Map<String, List<Skor>> perKelas = const {},
  Map<String, Object?> programTimpa = const {},
  List<PendaftarProgram>? pendaftar,
}) {
  final r = FakeRepoBimbel()
    ..isiProgram(_pid, programUbah(timpa: programTimpa))
    ..isiPeringkat(_pid, skor ?? _papan());
  if (pendaftar != null) r.isiPendaftarProgram(_pid, pendaftar);
  for (final e in perKelas.entries) {
    r.isiPeringkat(_pid, e.value, kelas: e.key);
  }
  return r;
}

/// Pembuat id berurutan supaya tes bisa membedakan id baru dari id yang dipakai ulang.
String Function() _idBerurutan() {
  var n = 0;
  return () => 'id-tes-${++n}';
}

Future<void> _pasang(
  WidgetTester tester, {
  required FakeRepoBimbel repo,
  FakeFungsiBimbel? fungsi,
  _Unduhan? unduhan,
  String Function()? pembuatId,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
}) async {
  aturLayar(tester, lebar, tinggi);
  addTearDown(repo.tutup);
  final router = GoRouter(
    initialLocation: '/uji',
    routes: [GoRoute(path: '/uji', builder: (context, state) => const Scaffold(body: LangkahPeringkat(programId: _pid)))],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uidAdminContoh, sekarang: _sekarang),
        if (unduhan != null) pengunduhProvider.overrideWithValue(unduhan.panggil),
        pembuatIdKoreksiProvider.overrideWithValue(pembuatId ?? _idBerurutan()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  if (tunggu) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

const String _labelCari = 'Cari nama atau email peserta';

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
Finder _kolom(String label) => find.widgetWithText(TextField, label);

/// Urutan nama pada baris papan yang tampil.
List<String> _urutanNama(WidgetTester tester) {
  final hasil = <String>[];
  for (final b in tester.widgetList<BarisPeringkat>(find.byType(BarisPeringkat))) {
    hasil.add(b.baris.skor.nama);
  }
  return hasil;
}

Finder _diBaris(String uid, String teks) => find.descendant(of: find.byKey(ValueKey('peringkat-$uid')), matching: find.text(teks));
Finder _diDialog(String teks) => find.descendant(of: find.byType(AlertDialog), matching: find.text(teks));

/// Tombol "Koreksi poin" milik baris [uid].
Finder _koreksiUntuk(String uid) => find.descendant(of: find.byKey(ValueKey('peringkat-$uid')), matching: find.text('Koreksi poin'));

PanggilanFungsi _panggilanKoreksi(FakeFungsiBimbel f, int i) => f.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiKoreksi)[i];

void main() {
  setUpAll(siapkanLokal);

  group('papan peringkat', () {
    testWidgets('urut menurut poin, seri berbagi peringkat dan diurut hadir lalu nama', (tester) async {
      await _pasang(tester, repo: _repo());
      expect(_urutanNama(tester), ['Ani P.', 'Citra R.', 'Budi S.', 'Dewi K.']);
      final peringkat = [for (final b in tester.widgetList<BarisPeringkat>(find.byType(BarisPeringkat))) b.baris.peringkat];
      expect(peringkat, [1, 2, 2, 4]);
      expect(find.text('Menampilkan 4 dari 4 peserta.'), findsOneWidget);
    });

    testWidgets('baris memuat nama, kelas, poin, dan rincian', (tester) async {
      await _pasang(tester, repo: _repo());
      final budi = find.byKey(const ValueKey('peringkat-u-budi'));
      for (final teks in ['Budi S.', 'Kelas A', '40 poin', 'Hadir 3', 'Lintas kelas 1', 'Bonus 5', 'Abstrak 0', 'Hadiah 0', 'Koreksi -5']) {
        expect(find.descendant(of: budi, matching: find.text(teks)), findsOneWidget, reason: teks);
      }
      final ani = find.byKey(const ValueKey('peringkat-u-ani'));
      expect(find.descendant(of: ani, matching: find.text('Abstrak 5')), findsOneWidget);
      expect(find.descendant(of: ani, matching: find.text('Koreksi 0')), findsOneWidget);
    });

    testWidgets('poin negatif tampil 0 dengan nilai aslinya, juga di dialog koreksi dan pesan sesudahnya (A-216)', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'poin': -10}, aksi: Kontrak.aksiKelolaPresensiKoreksi);
      await _pasang(tester, repo: _repo(skor: [_skor('u1', 'Eka L.', -15, koreksi: -25)]), fungsi: fungsi);
      expect(find.text('(asli -15)'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('peringkat-u1')), matching: find.text('0 poin')), findsOneWidget);
      await ketuk(tester, _koreksiUntuk('u1'));
      expect(_diDialog('Poin sekarang: 0 (asli -15)'), findsOneWidget);
      await isi(tester, _kolom('Perubahan poin'), '5');
      await isi(tester, _kolom('Alasan'), 'Membantu panitia');
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(find.text('Koreksi disimpan. Poin Eka L. sekarang 0 (asli -10).'), findsOneWidget);
    });

    testWidgets('poin ribuan ditulis dengan titik di layar, dan tanpa titik di CSV (A-216)', (tester) async {
      final unduh = _Unduhan();
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'poin': 1030}, aksi: Kontrak.aksiKelolaPresensiKoreksi);
      final papan = [
        Skor.dariMap('u1', {'nama': 'Eka L.', 'kelas': 'A', 'poin': 2030, 'hadir': 3, 'hadiah': 2000}),
        Skor.dariMap('u2', {'nama': 'Fani M.', 'kelas': 'A', 'poin': -1015, 'hadir': 1, 'koreksi': -1025}),
      ];
      await _pasang(tester, repo: _repo(skor: papan), fungsi: fungsi, unduhan: unduh);
      expect(_diBaris('u1', '2.030 poin'), findsOneWidget);
      expect(_diBaris('u1', 'Hadiah 2.000'), findsOneWidget);
      expect(_diBaris('u2', '(asli -1.015)'), findsOneWidget);
      expect(_diBaris('u2', 'Koreksi -1.025'), findsOneWidget);
      await ketuk(tester, _tombol('Unduh CSV'));
      expect([for (final b in petaCsv(unduh.berkas.single.isi)) b['Total poin']], ['2030', '-1015']);

      await ketuk(tester, _koreksiUntuk('u1'));
      expect(_diDialog('Poin sekarang: 2.030'), findsOneWidget);
      await isi(tester, _kolom('Perubahan poin'), '-1000');
      await isi(tester, _kolom('Alasan'), 'Salah catat');
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(find.text('Koreksi disimpan. Poin Eka L. sekarang 1.030.'), findsOneWidget);
    });

    testWidgets('nama kosong tampil "(tanpa nama)" dan kelas kosong "Tanpa kelas"', (tester) async {
      await _pasang(tester, repo: _repo(skor: [Skor.dariMap('u1', {'nama': '  ', 'poin': 5})]));
      expect(find.text('(tanpa nama)'), findsOneWidget);
      expect(find.text('Tanpa kelas'), findsOneWidget);
    });

    testWidgets('pencarian menyaring menurut nama tanpa mengubah nomor peringkat', (tester) async {
      await _pasang(tester, repo: _repo());
      await isi(tester, _kolom(_labelCari), 'dEw');
      expect(_urutanNama(tester), ['Dewi K.']);
      expect(tester.widget<BarisPeringkat>(find.byType(BarisPeringkat)).baris.peringkat, 4);
      expect(find.text('Menampilkan 1 dari 4 peserta.'), findsOneWidget);
      await isi(tester, _kolom(_labelCari), 'zzz');
      expect(find.text('Tidak ada nama yang cocok'), findsOneWidget);
      await ketuk(tester, find.byTooltip('Hapus pencarian'));
      expect(find.byType(BarisPeringkat), findsNWidgets(4));
    });

    testWidgets('kolom cari dibacakan dengan namanya saja', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, repo: _repo());
      expect(namaKolomTerbaca(tester, _kolom(_labelCari)), _labelCari);
      semantik.dispose();
    });

    testWidgets('memilih kelas membaca papan kelas itu', (tester) async {
      final repo = _repo(perKelas: {'B': [_skor('u-citra', 'Citra R.', 40, kelas: 'B'), _skor('u-dewi', 'Dewi K.', 10, kelas: 'B')]});
      await _pasang(tester, repo: repo);
      await ketuk(tester, find.widgetWithText(ChoiceChip, 'Kelas B'));
      expect(_urutanNama(tester), ['Citra R.', 'Dewi K.']);
      expect(tester.widget<BarisPeringkat>(find.byType(BarisPeringkat).first).baris.peringkat, 1);
      await ketuk(tester, find.widgetWithText(ChoiceChip, 'Semua kelas'));
      expect(find.byType(BarisPeringkat), findsNWidgets(4));
    });

    testWidgets('belum ada skor: keadaan kosong menyebut asal poin', (tester) async {
      await _pasang(tester, repo: _repo(skor: const []));
      expect(find.text('Belum ada peserta yang punya poin'), findsOneWidget);
      expect(find.text('Poin muncul setelah peserta absen, abstraknya diterima, mendapat hadiah, atau dikoreksi.'), findsOneWidget);
    });

    testWidgets('300 baris: ada catatan batas baca', (tester) async {
      final banyak = [for (var i = 0; i < 300; i++) _skor('u$i', 'Peserta $i', 300 - i)];
      await _pasang(tester, repo: _repo(skor: banyak));
      expect(find.textContaining('Hanya 300 peringkat teratas'), findsOneWidget);
    });
  });

  group('identitas peserta (A-216)', () {
    // Dua "Muhammad R." di kelas yang sama, dan satu orang yang sudah bukan peserta lagi.
    FakeRepoBimbel kembar() => _repo(
      skor: [_skor('u-rizky', 'Muhammad R.', 40), _skor('u-rafi', 'Muhammad R.', 30), _skor('u-lama', 'Eko P.', 20)],
      pendaftar: [
        buatPeserta('u-rizky', nama: 'Muhammad Rizky', status: 'diterima', kelas: 'A', email: 'rizky@contoh.id'),
        buatPeserta('u-rafi', nama: 'Muhammad Rafi', status: 'diterima', kelas: 'A', email: 'rafi@contoh.id'),
      ],
    );

    testWidgets('dua nama papan yang sama terbaca berbeda di daftar, di dialog koreksi, dan di pesan sesudahnya', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'poin': 35}, aksi: Kontrak.aksiKelolaPresensiKoreksi);
      await _pasang(tester, repo: kembar(), fungsi: fungsi);
      expect(_diBaris('u-rizky', 'Muhammad Rizky'), findsOneWidget);
      expect(_diBaris('u-rizky', 'Kelas A · di papan: Muhammad R. · rizky@contoh.id'), findsOneWidget);
      expect(_diBaris('u-rafi', 'Muhammad Rafi'), findsOneWidget);
      expect(_diBaris('u-rafi', 'Kelas A · di papan: Muhammad R. · rafi@contoh.id'), findsOneWidget);
      expect(_diBaris('u-lama', 'Eko P.'), findsOneWidget, reason: 'bukan peserta lagi: nama papannya saja');
      expect(_diBaris('u-lama', 'Kelas A'), findsOneWidget);

      await ketuk(tester, _koreksiUntuk('u-rafi'));
      expect(_diDialog('Muhammad Rafi'), findsOneWidget);
      expect(_diDialog('Kelas A · di papan: Muhammad R. · rafi@contoh.id'), findsOneWidget);
      expect(_diDialog('Poin sekarang: 30'), findsOneWidget);
      await isi(tester, _kolom('Perubahan poin'), '5');
      await isi(tester, _kolom('Alasan'), 'Bonus');
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(_panggilanKoreksi(fungsi, 0).data['uid'], 'u-rafi');
      expect(find.text('Koreksi disimpan. Poin Muhammad Rafi sekarang 35.'), findsOneWidget);
    });

    testWidgets('pencarian menemukan nama lengkap, email, dan nama papan', (tester) async {
      await _pasang(tester, repo: kembar());
      for (final (kueri, uid) in [('rizky', ['u-rizky']), ('muhammad rafi', ['u-rafi']), ('RAFI@contoh', ['u-rafi']), ('eko p.', ['u-lama']), ('muhammad', ['u-rizky', 'u-rafi'])]) {
        await isi(tester, _kolom(_labelCari), kueri);
        expect([for (final b in tester.widgetList<BarisPeringkat>(find.byType(BarisPeringkat))) b.baris.skor.uid], uid, reason: kueri);
      }
    });

    testWidgets('program dengan nama lengkap di papan: nama papan tidak ditulis dua kali', (tester) async {
      final repo = _repo(
        programTimpa: {'tampilNama': 'lengkap'},
        skor: [_skor('u1', 'Siti Aminah', 10)],
        pendaftar: [buatPeserta('u1', nama: 'Siti Aminah', status: 'diterima', kelas: 'A')],
      );
      await _pasang(tester, repo: repo);
      expect(_diBaris('u1', 'Kelas A · u1@contoh.id'), findsOneWidget);
      expect(find.textContaining('di papan:'), findsNothing);
    });

    testWidgets('nama lengkap yang gagal dimuat tidak menahan papan, dan Segarkan memuatnya lagi', (tester) async {
      final repo = _RepoPendaftarGagalDulu([buatPeserta('u-rizky', nama: 'Muhammad Rizky', status: 'diterima', kelas: 'A')])
        ..isiProgram(_pid, programUbah())
        ..isiPeringkat(_pid, [_skor('u-rizky', 'Muhammad R.', 40), _skor('u-rafi', 'Muhammad R.', 30), _skor('u-lama', 'Eko P.', 20)]);
      await _pasang(tester, repo: repo);
      expect(_urutanNama(tester), ['Muhammad R.', 'Muhammad R.', 'Eko P.']);
      expect(_diBaris('u-rizky', 'Muhammad R.'), findsOneWidget);
      const catatan = 'Nama lengkap dan email peserta belum bisa dimuat. Tekan "Segarkan" untuk mencoba lagi.';
      expect(find.text(catatan), findsOneWidget);
      await ketuk(tester, _tombol('Segarkan'));
      expect(_diBaris('u-rizky', 'Muhammad Rizky'), findsOneWidget);
      expect(find.text(catatan), findsNothing);
    });
  });

  group('belum punya poin (A-216)', () {
    List<PendaftarProgram> pendaftar() => [
      ..._pendaftar(),
      buatPeserta('u-gita', nama: 'Gita Lestari', status: 'diterima', kelas: 'B', email: 'gita@contoh.id'),
      buatPeserta('u-fajar', nama: 'Fajar Hidayat', status: 'diterima', kelas: 'A'),
      buatPeserta('u-hana', nama: 'Hana Tanpa Kelas', status: 'diterima'),
      buatPeserta('u-tunggu', nama: 'Indah Menunggu'),
      buatStaf('u-tentor', nama: 'Joko Tentor', status: 'diterima'),
    ];
    Finder baris(String uid) => find.byKey(ValueKey('tanpa-poin-$uid'));

    testWidgets('peserta diterima tanpa skor tampil di bawah papan urut nama, mengikuti filter kelas dan pencarian', (tester) async {
      await _pasang(tester, repo: _repo(perKelas: {'B': [_skor('u-citra', 'Citra R.', 40, kelas: 'B'), _skor('u-dewi', 'Dewi K.', 10, kelas: 'B')]}, pendaftar: pendaftar()));
      expect(find.text('Belum punya poin (3)'), findsOneWidget);
      final urut = [for (final uid in ['u-fajar', 'u-gita', 'u-hana']) tester.getTopLeft(baris(uid)).dy];
      expect(urut, [...urut]..sort());
      expect(urut.first, greaterThan(tester.getBottomLeft(find.byType(BarisPeringkat).last).dy));
      expect(find.descendant(of: baris('u-gita'), matching: find.text('Kelas B · gita@contoh.id')), findsOneWidget);
      expect(find.descendant(of: baris('u-hana'), matching: find.text('Tanpa kelas · u-hana@contoh.id')), findsOneWidget);
      expect(find.text('Indah Menunggu'), findsNothing);
      expect(find.text('Joko Tentor'), findsNothing);

      await isi(tester, _kolom(_labelCari), 'gita@contoh');
      expect(find.text('Belum punya poin (1)'), findsOneWidget);
      expect(find.byType(BarisPeringkat), findsNothing);
      expect(find.text('Tidak ada nama yang cocok'), findsNothing, reason: 'yang dicari ada di bagian ini');
      await isi(tester, _kolom(_labelCari), 'zzz');
      expect(find.text('Tidak ada nama yang cocok'), findsOneWidget);
      expect(find.textContaining('Belum punya poin'), findsNothing);
      await isi(tester, _kolom(_labelCari), '');

      await ketuk(tester, find.widgetWithText(ChoiceChip, 'Kelas B'));
      expect(find.text('Belum punya poin (1)'), findsOneWidget);
      expect(baris('u-gita'), findsOneWidget);
    });

    testWidgets('papan masih kosong: koreksi pertama dimulai dari sini, lalu orangnya pindah ke papan', (tester) async {
      final repo = _repo(skor: const [], pendaftar: [for (final p in pendaftar()) if (p.uid == 'u-gita' || p.uid == 'u-fajar') p]);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'poin': 5}, aksi: Kontrak.aksiKelolaPresensiKoreksi);
      await _pasang(tester, repo: repo, fungsi: fungsi);
      expect(find.text('Belum ada peserta yang punya poin'), findsOneWidget);
      expect(find.text('Belum punya poin (2)'), findsOneWidget);

      await ketuk(tester, find.descendant(of: baris('u-gita'), matching: find.text('Koreksi poin')));
      expect(_diDialog('Gita Lestari'), findsOneWidget);
      expect(_diDialog('Poin sekarang: 0'), findsOneWidget);
      await isi(tester, _kolom('Perubahan poin'), '5');
      await isi(tester, _kolom('Alasan'), 'Membantu panitia');
      repo.isiPeringkat(_pid, [_skor('u-gita', 'Gita L.', 5, hadir: 0, kelas: 'B', koreksi: 5)]);
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(_panggilanKoreksi(fungsi, 0).data['uid'], 'u-gita');
      expect(find.text('Koreksi disimpan. Poin Gita Lestari sekarang 5.'), findsOneWidget);
      expect(find.byKey(const ValueKey('peringkat-u-gita')), findsOneWidget);
      expect(baris('u-gita'), findsNothing);
      expect(find.text('Belum punya poin (1)'), findsOneWidget);
    });

    testWidgets('300 skor terbaca: bagian ini tidak tampil karena daftarnya mungkin terpotong', (tester) async {
      await _pasang(tester, repo: _repo(skor: [for (var i = 0; i < 300; i++) _skor('u$i', 'Peserta $i', 300 - i)], pendaftar: pendaftar()));
      expect(find.textContaining('Belum punya poin'), findsNothing);
    });
  });

  group('riwayat poin satu peserta (A-216)', () {
    const uid = 'u-budi';
    FakeRepoBimbel repoRiwayat({List<Absen>? absen}) => _repo(pendaftar: _pendaftar())
      ..isiPertemuan(_pid, const [])
      ..isiAbsenSaya(_pid, uid, absen ?? [absenUji('A_pu_1', uid, bonus: 5)])
      ..isiAbstrakSaya(_pid, uid, [
        Abstrak(id: 'A_pu_1_$uid', uid: uid, pertemuanId: 'A_pu_1', status: StatusAbstrak.diterima, poin: 5, ditinjauPada: DateTime.utc(2027, 3, 2, 9)),
      ])
      ..isiHadiahSaya(_pid, uid, [
        Hadiah(id: 'kam-1_$uid', uid: uid, kampanyeId: 'kam-1', judul: 'Juara Tryout', poin: 25, olehUid: uidAdminContoh, waktu: DateTime.utc(2027, 3, 3)),
      ])
      ..isiKoreksiSaya(_pid, uid, [
        Koreksi(id: 'k1', uid: uid, delta: -3, alasan: 'Salah catat', olehUid: 'u-rina', waktu: DateTime.utc(2027, 3, 4)),
        Koreksi(id: 'k2', uid: uid, delta: 2, alasan: 'Membantu panitia', olehUid: 'u-hilang', waktu: DateTime.utc(2027, 3, 5)),
      ])
      ..isiProfilTerbaru('u-rina', Pengguna.dariMap('u-rina', const {'nama': 'Rina Panitia', 'email': 'rina@contoh.id'}));
    Finder riwayat(String uid) => find.descendant(of: find.byKey(ValueKey('peringkat-$uid')), matching: find.text('Riwayat poin'));
    Finder entri(String kunci, String teks) => find.descendant(of: find.byKey(ValueKey('entri-$kunci')), matching: find.text(teks));

    testWidgets('memuat semua sumber poin peserta itu beserta siapa yang memberi koreksi dan hadiah', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, repo: repoRiwayat(), tinggi: 2400);
      expect(find.bySemanticsLabel('Riwayat poin Budi Santoso'), findsOneWidget);
      await ketuk(tester, riwayat(uid));
      expect(_diDialog('Riwayat poin Budi Santoso'), findsOneWidget);
      expect(_diDialog('1 kali hadir'), findsOneWidget);
      // 10 dasar + 5 bonus + 5 abstrak + 25 hadiah - 3 + 2 koreksi.
      expect(_diDialog('44'), findsOneWidget);
      expect(_diDialog('Abstrak'), findsWidgets);
      expect(entri('hadiah-kam-1_$uid', 'Oleh kamu'), findsOneWidget);
      expect(entri('koreksi-k1', 'Oleh Rina Panitia'), findsOneWidget);
      expect(entri('koreksi-k2', 'Oleh admin lain'), findsOneWidget, reason: 'profilnya belum termuat atau akunnya sudah tidak ada');
      expect(find.descendant(of: find.byKey(const ValueKey('entri-hadir-A_pu_1_$uid')), matching: find.textContaining('Oleh')), findsNothing);
      await ketuk(tester, _diDialog('Tutup'));
      expect(find.byType(AlertDialog), findsNothing);
      semantik.dispose();
    });

    testWidgets('Escape menutup Riwayat poin dan Koreksi poin yang isinya belum disentuh', (tester) async {
      await _pasang(tester, repo: repoRiwayat());
      for (final (tombol, fokus) in [('Riwayat poin', 'Tutup'), ('Koreksi poin', 'Batal')]) {
        await ketuk(tester, _diBaris(uid, tombol));
        // Di browser, Escape baru sampai ke dialog bila ada isinya yang berfokus.
        expect(Focus.of(tester.element(_diDialog(fokus))).hasPrimaryFocus, isTrue, reason: tombol);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing, reason: tombol);
      }
    });

    testWidgets('catatan panjang dibuka bertahap, dan yang kosong dikatakan', (tester) async {
      final repo = repoRiwayat()
        ..isiHadiahSaya(_pid, uid, [for (var i = 0; i < 40; i++) Hadiah(id: 'kam-${i}_$uid', uid: uid, kampanyeId: 'kam-$i', judul: 'Hadiah $i', poin: 1, waktu: DateTime.utc(2027, 3, 6, 0, i))]);
      await _pasang(tester, repo: repo, tinggi: 2400);
      await ketuk(tester, riwayat(uid));
      expect(find.byType(BarisEntriPoin), findsNWidgets(30));
      await ketuk(tester, _diDialog('Tampilkan lebih banyak (14 lagi)'));
      expect(find.byType(BarisEntriPoin), findsNWidgets(44));
      expect(find.textContaining('Tampilkan lebih banyak'), findsNothing);
      await ketuk(tester, _diDialog('Tutup'));

      repo
        ..isiAbsenSaya(_pid, uid, const [])
        ..isiAbstrakSaya(_pid, uid, const [])
        ..isiHadiahSaya(_pid, uid, const [])
        ..isiKoreksiSaya(_pid, uid, const []);
      await ketuk(tester, riwayat(uid));
      expect(_diDialog('Belum ada poin yang tercatat.'), findsOneWidget);
    });

    testWidgets('data contoh di program uji: poin awalnya tidak punya catatan, jadi dikatakan dan jumlahnya tidak ditulis (A-217)', (tester) async {
      const catatan = 'Poin awal data contoh tidak punya catatan. Yang tampil di sini hanya yang ditambahkan sesudahnya.';
      Future<void> buka(int poin, {List<Absen> absen = const [], List<Koreksi> koreksi = const []}) async {
        final skor = Skor.dariMap(uid, {'nama': 'Budi S.', 'kelas': 'A', 'poin': poin, 'hadir': 19, 'bonus': 15, 'uji': true});
        final repo = _repo(skor: [skor], pendaftar: _pendaftar())
          ..isiPertemuan(_pid, const [])
          ..isiAbsenSaya(_pid, uid, absen)
          ..isiAbstrakSaya(_pid, uid, const [])
          ..isiHadiahSaya(_pid, uid, const [])
          ..isiKoreksiSaya(_pid, uid, koreksi);
        await _pasang(tester, repo: repo, tinggi: 2400);
        await ketuk(tester, riwayat(uid));
      }

      await buka(205);
      expect(_diDialog(catatan), findsOneWidget);
      expect(_diDialog('Belum ada poin yang tercatat.'), findsNothing);

      await buka(210, koreksi: [Koreksi(id: 'k1', uid: uid, delta: 5, alasan: 'Mencoba koreksi', olehUid: uidAdminContoh, waktu: DateTime.utc(2027, 3, 4))]);
      expect(_diDialog(catatan), findsOneWidget);
      expect(entri('koreksi-k1', 'Oleh kamu'), findsOneWidget);
      for (final teks in ['Total', '0 kali hadir']) {
        expect(_diDialog(teks), findsNothing, reason: 'papannya menulis 210 poin dan 19 kali hadir');
      }

      // Admin yang mencoba absen sendiri: semua poinnya punya catatan, jadi tampil seperti biasa.
      await buka(15, absen: [absenUji('A_pu_1', uid, bonus: 5)]);
      expect(_diDialog(catatan), findsNothing);
      expect(_diDialog('Total'), findsOneWidget);
    });

    testWidgets('gagal dimuat: pesan dan Coba lagi', (tester) async {
      final repo = _RepoKoreksiGagalDulu()
        ..isiProgram(_pid, programUbah())
        ..isiPeringkat(_pid, _papan())
        ..isiPendaftarProgram(_pid, _pendaftar())
        ..isiPertemuan(_pid, const [])
        ..isiAbsenSaya(_pid, uid, [absenUji('A_pu_1', uid, bonus: 5)])
        ..isiAbstrakSaya(_pid, uid, const [])
        ..isiHadiahSaya(_pid, uid, const []);
      await _pasang(tester, repo: repo);
      await ketuk(tester, riwayat(uid));
      expect(_diDialog(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      await ketuk(tester, _diDialog('Coba lagi'));
      expect(_diDialog(GalatBimbel.pesanTakTerjangkau), findsNothing);
      expect(_diDialog('1 kali hadir'), findsOneWidget);
      expect(_diDialog('15'), findsOneWidget);
    });
  });

  group('koreksi poin', () {
    testWidgets('dialognya mengatakan bahwa peserta membaca alasannya (A-216)', (tester) async {
      await _pasang(tester, repo: _repo());
      await ketuk(tester, _koreksiUntuk('u-budi'));
      expect(
        _diDialog('Koreksi tercatat, dan peserta membaca alasannya di Riwayat poin. Koreksi tidak boleh membuat poin peserta menjadi negatif.'),
        findsOneWidget,
      );
      expect(_diDialog('Minimal 3 karakter. Peserta membaca alasan ini.'), findsOneWidget);
    });

    testWidgets('mengirim delta, alasan, dan idKoreksi; menampilkan poin hasilnya dan menyegarkan papan', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'poin': 45}, aksi: Kontrak.aksiKelolaPresensiKoreksi);
      final repo = _repo();
      await _pasang(tester, repo: repo, fungsi: fungsi);
      await ketuk(tester, _koreksiUntuk('u-budi'));
      expect(find.text('Koreksi poin'), findsWidgets);
      await isi(tester, _kolom('Perubahan poin'), '+5');
      await isi(tester, _kolom('Alasan'), '  Bonus kegiatan  ');
      await ketuk(tester, find.text('Simpan koreksi'));
      final p = _panggilanKoreksi(fungsi, 0);
      expect(p.data, {'aksi': Kontrak.aksiKelolaPresensiKoreksi, 'programId': _pid, 'uid': 'u-budi', 'delta': 5, 'alasan': 'Bonus kegiatan', 'idKoreksi': 'id-tes-1'});
      expect(find.text('Koreksi disimpan. Poin Budi S. sekarang 45.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('delta negatif diterima', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'poin': 37}, aksi: Kontrak.aksiKelolaPresensiKoreksi);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _koreksiUntuk('u-budi'));
      await isi(tester, _kolom('Perubahan poin'), '-3');
      await isi(tester, _kolom('Alasan'), 'Salah catat');
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(_panggilanKoreksi(fungsi, 0).data['delta'], -3);
    });

    testWidgets('validasi: delta bukan bilangan bulat, nol, di luar 1000; alasan kurang dari 3 karakter; tidak ada panggilan', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _koreksiUntuk('u-budi'));
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(find.text('Isi bilangan bulat, mis. 5 atau -3.'), findsOneWidget);
      expect(find.text('Alasan minimal 3 karakter.'), findsOneWidget);
      await isi(tester, _kolom('Perubahan poin'), '0');
      expect(find.text('Perubahan poin tidak boleh 0.'), findsOneWidget);
      await isi(tester, _kolom('Perubahan poin'), '1001');
      expect(find.text('Perubahan poin paling banyak 1000 (naik atau turun).'), findsOneWidget);
      await isi(tester, _kolom('Perubahan poin'), '-1001');
      expect(find.text('Perubahan poin paling banyak 1000 (naik atau turun).'), findsOneWidget);
      await isi(tester, _kolom('Perubahan poin'), '5-');
      expect(find.text('Isi bilangan bulat, mis. 5 atau -3.'), findsOneWidget);
      await isi(tester, _kolom('Alasan'), 'ab');
      expect(find.text('Alasan minimal 3 karakter.'), findsOneWidget);
      await isi(tester, _kolom('Alasan'), '   a ');
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi), isEmpty);
      // Batas: 1000 dan -1000 sah.
      await isi(tester, _kolom('Perubahan poin'), '1000');
      await isi(tester, _kolom('Alasan'), 'abc');
      expect(find.text('Perubahan poin paling banyak 1000 (naik atau turun).'), findsNothing);
      expect(find.text('Alasan minimal 3 karakter.'), findsNothing);
    });

    testWidgets('koma dan titik tampil seperti yang diketik lalu ditolak, tidak dibuang diam-diam (A-216)', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _koreksiUntuk('u-budi'));
      await isi(tester, _kolom('Alasan'), 'Nilai kuis');
      for (final teks in ['2,5', '-2.5']) {
        await isi(tester, _kolom('Perubahan poin'), teks);
        expect(tester.widget<TextField>(_kolom('Perubahan poin')).controller!.text, teks);
        await ketuk(tester, find.text('Simpan koreksi'));
        expect(find.text('Isi bilangan bulat, mis. 5 atau -3.'), findsOneWidget, reason: teks);
      }
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi), isEmpty);
    });

    testWidgets('alasan dibatasi 200 karakter', (tester) async {
      await _pasang(tester, repo: _repo());
      await ketuk(tester, _koreksiUntuk('u-budi'));
      await isi(tester, _kolom('Alasan'), 'a' * 250);
      expect(tester.widget<TextField>(_kolom('Alasan')).controller!.text.length, 200);
    });

    testWidgets('galat server (poin jadi negatif) tampil di dialog; mengulang memakai idKoreksi yang sama', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(
          Kontrak.callableKelolaPresensi,
          const GalatBimbel(kode: 'failed-precondition', pesan: 'Koreksi ini membuat poin peserta menjadi negatif.'),
          aksi: Kontrak.aksiKelolaPresensiKoreksi,
        );
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _koreksiUntuk('u-dewi'));
      await isi(tester, _kolom('Perubahan poin'), '-50');
      await isi(tester, _kolom('Alasan'), 'Pelanggaran');
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(find.text('Koreksi ini membuat poin peserta menjadi negatif.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'dialog tetap terbuka supaya bisa diulang');
      // Ulangi persis sama.
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiKoreksi), hasLength(2));
      expect(_panggilanKoreksi(fungsi, 0).data['idKoreksi'], 'id-tes-1');
      expect(_panggilanKoreksi(fungsi, 1).data['idKoreksi'], 'id-tes-1', reason: 'percobaan ulang yang sama memakai id yang sama (idempoten)');
    });

    group('jawaban server hilang: koreksinya mungkin sudah tersimpan (A-203)', () {
      const terputus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      const mungkin = 'Koreksi ini mungkin sudah tersimpan. Tekan Simpan koreksi lagi untuk memastikannya: poinnya tidak akan berubah dua kali.';
      const ternyata =
          'Koreksi yang tadi dikirim ternyata sudah tersimpan, jadi isian ini belum dikirim. Tekan Batal untuk melihat poin terbarunya, atau tekan '
          'Simpan koreksi bila ini memang koreksi tambahan.';

      /// Server tiruan yang menyimpan koreksi menurut idnya seperti `koreksiPoin`, dan yang jawaban pertamanya hilang. [sampai]:
      /// kiriman pertama itu sampai di server.
      (FakeFungsiBimbel, Map<String, int>) server({required bool sampai}) {
        final tersimpan = <String, int>{};
        final isiTersimpan = <String, (Object?, Object?)>{};
        var ke = 0;
        final f = FakeFungsiBimbel()
          ..aturDengan(Kontrak.callableKelolaPresensi, (d) {
            final id = d['idKoreksi']! as String;
            final pertama = ke++ == 0;
            if (pertama && !sampai) throw terputus;
            final isi = (d['delta'], d['alasan']);
            if (isiTersimpan[id] case final ada?) {
              if (ada != isi) throw const GalatBimbel(kode: 'already-exists', pesan: 'Id koreksi sudah dipakai untuk koreksi lain.');
              return {'poin': 10 + tersimpan.values.fold(0, (a, b) => a + b), 'sudah': true};
            }
            isiTersimpan[id] = isi;
            tersimpan[id] = d['delta']! as int;
            if (pertama) throw terputus;
            return {'poin': 10 + tersimpan.values.fold(0, (a, b) => a + b)};
          }, aksi: Kontrak.aksiKelolaPresensiKoreksi);
        return (f, tersimpan);
      }

      Future<void> kirim(WidgetTester tester, {String? delta, String? alasan}) async {
        if (delta != null) await isi(tester, _kolom('Perubahan poin'), delta);
        if (alasan != null) await isi(tester, _kolom('Alasan'), alasan);
        await ketuk(tester, find.text('Simpan koreksi'));
      }

      testWidgets('dialognya mengatakan itu, dan isi yang diubah sesudahnya tidak ikut tersimpan diam-diam', (tester) async {
        final (f, tersimpan) = server(sampai: true);
        await _pasang(tester, repo: _repo(), fungsi: f);
        await ketuk(tester, _koreksiUntuk('u-dewi'));
        await kirim(tester, delta: '10', alasan: 'Bonus');
        expect(_diDialog('${GalatBimbel.pesanTakTerjangkau} $mungkin'), findsOneWidget);

        await kirim(tester, alasan: 'Bonus lomba');
        expect(tersimpan.values, [10]);
        expect(_diDialog(ternyata), findsOneWidget);

        // Ditekan lagi dengan sadar: itu koreksi kedua.
        await kirim(tester);
        expect(tersimpan.values, [10, 10]);
        expect(find.byType(AlertDialog), findsNothing);
      });

      testWidgets('kiriman yang hilang memang tidak sampai: yang tersimpan hanya isi yang terakhir', (tester) async {
        final (f, tersimpan) = server(sampai: false);
        await _pasang(tester, repo: _repo(), fungsi: f);
        await ketuk(tester, _koreksiUntuk('u-dewi'));
        await kirim(tester, delta: '10', alasan: 'Bonus');
        await kirim(tester, delta: '7');
        expect(tersimpan.values, [7]);
        expect(find.byType(AlertDialog), findsNothing);
      });

      testWidgets('dialog dibatalkan lalu dibuka lagi: koreksi yang sama tidak tercatat dua kali, dan orang lain tidak terpengaruh', (tester) async {
        const belum =
            'Koreksi terakhir untuk peserta ini belum dijawab server, jadi poin di atas mungkin belum terbaru. Bila koreksi itu ternyata sudah '
            'tersimpan, poinnya tidak akan berubah dua kali.';
        final (f, tersimpan) = server(sampai: true);
        await _pasang(tester, repo: _repo(), fungsi: f);
        await ketuk(tester, _koreksiUntuk('u-dewi'));
        expect(_diDialog(belum), findsNothing);
        await kirim(tester, delta: '10', alasan: 'Bonus');
        await ketuk(tester, find.text('Batal'));

        await ketuk(tester, _koreksiUntuk('u-budi'));
        expect(_diDialog(belum), findsNothing);
        await ketuk(tester, find.text('Batal'));

        // Papannya masih memuat poin lama, jadi admin mengira koreksinya belum masuk.
        await ketuk(tester, _koreksiUntuk('u-dewi'));
        expect(_diDialog(belum), findsOneWidget);
        await kirim(tester, delta: '10', alasan: 'Bonus');
        expect(tersimpan.values, [10]);
        expect(find.text('Koreksi ini sudah pernah diterapkan. Poin Dewi K. sekarang 20.'), findsOneWidget);

        // Sesudah server menjawab, koreksi berikutnya koreksi tersendiri. Pesan di bawah layar ditunggu hilang: ia menutup barisnya.
        await tester.pump(const Duration(seconds: 15));
        await tester.pumpAndSettle();
        await ketuk(tester, _koreksiUntuk('u-dewi'));
        expect(_diDialog(belum), findsNothing);
        await kirim(tester, delta: '10', alasan: 'Bonus');
        expect(tersimpan.values, [10, 10]);
      });

      testWidgets('dialog ditutup sesudahnya: papan dibaca ulang; ditutup tanpa mengirim apa pun: tidak', (tester) async {
        final (f, _) = server(sampai: true);
        final repo = _repo();
        await _pasang(tester, repo: repo, fungsi: f);
        await ketuk(tester, _koreksiUntuk('u-dewi'));
        repo.isiPeringkat(_pid, [_skor('u-dewi', 'Dewi K.', 77)]);
        await ketuk(tester, find.text('Batal'));
        expect(_diBaris('u-dewi', '77 poin'), findsNothing);

        await ketuk(tester, _koreksiUntuk('u-dewi'));
        await kirim(tester, delta: '10', alasan: 'Bonus');
        await ketuk(tester, find.text('Batal'));
        expect(_diBaris('u-dewi', '77 poin'), findsOneWidget);
      });
    });

    testWidgets('koreksi baru pada peserta lain memakai id baru', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'poin': 10}, aksi: Kontrak.aksiKelolaPresensiKoreksi);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      for (final uid in ['u-dewi', 'u-ani']) {
        await ketuk(tester, _koreksiUntuk(uid));
        await isi(tester, _kolom('Perubahan poin'), '5');
        await isi(tester, _kolom('Alasan'), 'Bonus');
        await ketuk(tester, find.text('Simpan koreksi'));
      }
      expect([for (var i = 0; i < 2; i++) _panggilanKoreksi(fungsi, i).data['idKoreksi']], ['id-tes-1', 'id-tes-2']);
    });

    testWidgets('server menjawab sudah: pesan koreksi sudah pernah diterapkan', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'poin': 45, 'sudah': true}, aksi: Kontrak.aksiKelolaPresensiKoreksi);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _koreksiUntuk('u-budi'));
      await isi(tester, _kolom('Perubahan poin'), '5');
      await isi(tester, _kolom('Alasan'), 'Bonus');
      await ketuk(tester, find.text('Simpan koreksi'));
      expect(find.text('Koreksi ini sudah pernah diterapkan. Poin Budi S. sekarang 45.'), findsOneWidget);
    });

    testWidgets('tombol dan kolom mati selama proses; Batal mati; tidak bisa ditutup', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiKoreksi);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _koreksiUntuk('u-budi'));
      await isi(tester, _kolom('Perubahan poin'), '5');
      await isi(tester, _kolom('Alasan'), 'Bonus');
      await tester.tap(find.text('Simpan koreksi'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Menyimpan...'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_tombol('Menyimpan...')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(_tombol('Batal')).onPressed, isNull);
      expect(tester.widget<TextField>(_kolom('Alasan')).enabled, isFalse);
      tahan.complete({'poin': 45});
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('Batal menutup dialog tanpa panggilan', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _koreksiUntuk('u-budi'));
      await ketuk(tester, find.text('Batal'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(fungsi.panggilan.where((p) => p.nama == Kontrak.callableKelolaPresensi), isEmpty);
    });
  });

  group('hitung ulang peringkat', () {
    testWidgets('berhalaman: mengulang sampai lanjut null dan menampilkan jumlah {diperiksa, diperbaiki}', (tester) async {
      var halaman = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableHitungUlangSkor, (data) {
          halaman++;
          return switch (halaman) {
            1 => {'diperiksa': 40, 'diperbaiki': 2, 'lanjut': 'uid-040'},
            2 => {'diperiksa': 40, 'diperbaiki': 0, 'lanjut': 'uid-080'},
            _ => {'diperiksa': 7, 'diperbaiki': 1, 'lanjut': null},
          };
        });
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _tombol('Hitung ulang peringkat'));
      expect(find.text('Hitung ulang peringkat?'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableHitungUlangSkor), isEmpty, reason: 'menunggu konfirmasi');
      await ketuk(tester, find.text('Hitung ulang'));
      final p = fungsi.panggilanUntuk(Kontrak.callableHitungUlangSkor);
      expect(p, hasLength(3));
      expect(p[0].data, {'programId': _pid});
      expect(p[1].data, {'programId': _pid, 'setelahUid': 'uid-040'});
      expect(p[2].data, {'programId': _pid, 'setelahUid': 'uid-080'});
      expect(fungsi.kunciPanggilan, List.filled(3, Kontrak.callableHitungUlangSkor), reason: 'hanya hitung ulang; tidak ada callable lain');
      expect(find.text('Hasil hitung ulang: 87 peserta diperiksa, 3 diperbaiki.'), findsOneWidget);
      expect(find.text('Selesai: 87 peserta diperiksa, 3 diperbaiki.'), findsOneWidget);
    });

    testWidgets('kemajuan per halaman tampil dan tombol mati selama berjalan', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableHitungUlangSkor);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _tombol('Hitung ulang peringkat'));
      await tester.tap(find.text('Hitung ulang'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Menghitung ulang: 0 peserta diperiksa (halaman 0).'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_tombol('Hitung ulang peringkat')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(_tombol('Segarkan')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(_tombol('Unduh CSV')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(find.ancestor(of: _koreksiUntuk('u-ani'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton))).onPressed, isNull);
      tahan.complete({'diperiksa': 4, 'diperbaiki': 0});
      await tester.pumpAndSettle();
      expect(find.textContaining('Menghitung ulang:'), findsNothing);
      expect(tester.widget<ButtonStyleButton>(_tombol('Hitung ulang peringkat')).onPressed, isNotNull);
    });

    testWidgets('galat di tengah jalan: pesan server tampil apa adanya dengan jumlah yang sudah diperiksa', (tester) async {
      var halaman = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableHitungUlangSkor, (data) {
          halaman++;
          if (halaman == 2) throw const GalatBimbel(kode: 'failed-precondition', pesan: 'Program ini sudah selesai.');
          return {'diperiksa': 40, 'diperbaiki': 1, 'lanjut': 'uid-040'};
        });
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _tombol('Hitung ulang peringkat'));
      await ketuk(tester, find.text('Hitung ulang'));
      expect(find.textContaining('Perhitungan berhenti setelah 40 peserta diperiksa. Program ini sudah selesai.'), findsOneWidget);
      expect(find.textContaining('Hasil hitung ulang:'), findsNothing);
      expect(tester.widget<ButtonStyleButton>(_tombol('Hitung ulang peringkat')).onPressed, isNotNull);
    });

    testWidgets('Batal pada konfirmasi tidak memanggil server', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _tombol('Hitung ulang peringkat'));
      await ketuk(tester, find.text('Batal'));
      expect(fungsi.kunciPanggilan, isEmpty, reason: 'batal: tidak ada callable apa pun yang terpanggil');
    });

    testWidgets('catatan hitung ulang selalu tampil, dan peringatan khusus bila nama tidak sesuai tampilNama', (tester) async {
      // Program singkat dengan nama lengkap di skor: perlu hitung ulang.
      await _pasang(tester, repo: _repo(skor: [_skor('u1', 'Siti Aminah', 10)]));
      expect(find.textContaining('Setelah mengganti pengaturan nama tampil'), findsOneWidget);
      expect(find.textContaining('Perlu hitung ulang'), findsOneWidget);
    });

    testWidgets('tanpa peringatan bila nama sudah sesuai', (tester) async {
      await _pasang(tester, repo: _repo());
      expect(find.textContaining('Perlu hitung ulang'), findsNothing);
    });
  });

  group('ekspor CSV', () {
    const kepala =
        'Peringkat;Nama lengkap;Email;Nama di papan;Kelas;Total poin;Jumlah hadir;Jumlah lintas kelas;'
        'Poin kehadiran;Poin bonus;Poin abstrak;Poin hadiah;Poin koreksi';

    testWidgets('mengunduh semua baris berurutan dengan identitas dan poin asli yang bisa dijumlahkan', (tester) async {
      final unduh = _Unduhan();
      final repo = _repo(
        skor: [..._papan(), _skor('u-x', '=SUM(1)', -15, hadir: 1, koreksi: -25)],
        pendaftar: [..._pendaftar(), buatPeserta('u-x', nama: '=SUM(1)', status: 'diterima', kelas: 'A')],
      );
      await _pasang(tester, repo: repo, unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV'));
      expect(unduh.berkas.single.nama, 'peringkat-Bimbel-UTBK-Angkatan-Contoh.csv');
      expect(unduh.berkas.single.mime, 'text/csv');
      expect(unduh.berkas.single.isi.split('\n'), [
        kepala,
        '1;Ani Pratiwi;u-ani@contoh.id;Ani P.;A;55;4;0;50;0;5;0;0',
        '2;Citra Rahma;u-citra@contoh.id;Citra R.;B;40;4;0;40;0;0;0;0',
        '2;Budi Santoso;u-budi@contoh.id;Budi S.;A;40;3;1;40;5;0;0;-5',
        '4;Dewi Kartika;u-dewi@contoh.id;Dewi K.;B;10;1;0;10;0;0;0;0',
        "5;'=SUM(1);u-x@contoh.id;'=SUM(1);A;-15;1;0;10;0;0;0;-25",
      ]);
      for (final b in petaCsv(unduh.berkas.single.isi)) {
        int angka(String kolom) => int.parse(b[kolom]!);
        final jumlah = ['Poin kehadiran', 'Poin bonus', 'Poin abstrak', 'Poin hadiah', 'Poin koreksi'].map(angka).reduce((x, y) => x + y);
        expect(angka('Total poin'), jumlah, reason: b['Nama lengkap']);
      }
      expect(find.textContaining('belum bisa dimuat'), findsNothing);
    });

    testWidgets('peserta yang belum pernah hadir ikut di bawah papan tanpa nomor peringkat, mengikuti filter kelas', (tester) async {
      final unduh = _Unduhan();
      final repo = _repo(
        perKelas: {'B': [_skor('u-citra', 'Citra R.', 40, kelas: 'B'), _skor('u-dewi', 'Dewi K.', 10, kelas: 'B')]},
        pendaftar: [
          ..._pendaftar(),
          buatPeserta('u-gita', nama: 'Gita Lestari', status: 'diterima', kelas: 'B'),
          buatPeserta('u-fajar', nama: 'Fajar Hidayat', status: 'diterima', kelas: 'A'),
          buatPeserta('u-tunggu', nama: 'Hana Menunggu'),
        ],
      );
      await _pasang(tester, repo: repo, unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV'));
      expect(unduh.berkas.single.isi.split('\n').skip(5), [
        ';Fajar Hidayat;u-fajar@contoh.id;;A;0;0;0;0;0;0;0;0',
        ';Gita Lestari;u-gita@contoh.id;;B;0;0;0;0;0;0;0;0',
      ]);
      await ketuk(tester, find.widgetWithText(ChoiceChip, 'Kelas B'));
      await ketuk(tester, _tombol('Unduh CSV'));
      expect([for (final b in petaCsv(unduh.berkas.last.isi)) b['Nama lengkap']], ['Citra Rahma', 'Dewi Kartika', 'Gita Lestari']);
    });

    testWidgets('300 skor terbaca: yang tidak ada di papan tidak disebut belum punya poin', (tester) async {
      final unduh = _Unduhan();
      final repo = _repo(
        skor: [for (var i = 0; i < 300; i++) _skor('u$i', 'Peserta $i', 300 - i)],
        pendaftar: [buatPeserta('u-301', nama: 'Peserta Terakhir', status: 'diterima', kelas: 'A')],
      );
      await _pasang(tester, repo: repo, unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV'));
      expect(unduh.berkas.single.isi.split('\n'), hasLength(301));
      expect(unduh.berkas.single.isi, isNot(contains('Peserta Terakhir')));
    });

    testWidgets('nama lengkap yang belum termuat: berkas tetap diunduh dengan nama papan, dan admin diberi tahu', (tester) async {
      final unduh = _Unduhan();
      await _pasang(tester, repo: _repo(), unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV'));
      expect(unduh.berkas.single.isi.split('\n')[1], '1;;;Ani P.;A;55;4;0;50;0;5;0;0');
      expect(find.text('Berkas diunduh, tetapi nama peserta belum bisa dimuat.'), findsOneWidget);
    });

    testWidgets('ekspor tidak terpengaruh pencarian', (tester) async {
      final unduh = _Unduhan();
      await _pasang(tester, repo: _repo(), unduhan: unduh);
      await isi(tester, _kolom(_labelCari), 'Ani');
      await ketuk(tester, _tombol('Unduh CSV'));
      expect(unduh.berkas.single.isi.split('\n'), hasLength(5));
    });
  });

  group('keadaan memuat, galat, dan kosong', () {
    testWidgets('memuat program', (tester) async {
      await _pasang(tester, repo: FakeRepoBimbel(), tunggu: false);
      expect(find.text('Memuat peringkat...'), findsOneWidget);
    });

    testWidgets('memuat skor', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram(_pid, programUbah());
      await _pasang(tester, repo: repo, tunggu: false);
      expect(find.text('Memuat peringkat...'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_tombol('Unduh CSV')).onPressed, isNull);
    });

    testWidgets('galat skor dengan Coba lagi yang memuat ulang', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram(_pid, programUbah());
      repo.gagal(KunciRepo.peringkat(_pid), GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await _pasang(tester, repo: repo);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      repo.isiPeringkat(_pid, _papan());
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.byType(BarisPeringkat), findsNWidgets(4));
    });

    testWidgets('galat program', (tester) async {
      final repo = FakeRepoBimbel();
      repo.gagal(KunciRepo.program(_pid), GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await _pasang(tester, repo: repo);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    });

    testWidgets('program tidak ada', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram(_pid, null);
      await _pasang(tester, repo: repo);
      expect(find.text('Program tidak ditemukan'), findsOneWidget);
    });

    testWidgets('Segarkan membaca ulang papan', (tester) async {
      final repo = _repo();
      await _pasang(tester, repo: repo);
      expect(find.byType(BarisPeringkat), findsNWidgets(4));
      repo.isiPeringkat(_pid, [_skor('u-baru', 'Fajar T.', 99)]);
      await ketuk(tester, _tombol('Segarkan'));
      expect(_urutanNama(tester), ['Fajar T.']);
    });
  });

  group('susunan murni', () {
    test('susunPapan: peringkat kompetisi standar dan urutan seri', () {
      final papan = susunPapan(_papan());
      expect([for (final b in papan) '${b.peringkat}:${b.skor.uid}'], ['1:u-ani', '2:u-citra', '2:u-budi', '4:u-dewi']);
    });

    test('namaPerluHitungUlang: mode singkat dan lengkap', () {
      expect(namaPerluHitungUlang(TampilNama.singkat, [_skor('1', 'Siti A.', 1), _skor('2', 'Budi', 1)]), isFalse);
      expect(namaPerluHitungUlang(TampilNama.singkat, [_skor('1', 'Siti Aminah', 1)]), isTrue);
      expect(namaPerluHitungUlang(TampilNama.singkat, [_skor('1', 'Muhammad R.', 1), _skor('2', 'Muhammad Rizky Pratama', 1)]), isTrue);
      expect(namaPerluHitungUlang(TampilNama.lengkap, [_skor('1', 'Siti Aminah', 1), _skor('2', 'Budi S.', 1)]), isFalse);
      expect(namaPerluHitungUlang(TampilNama.lengkap, [_skor('1', 'Siti A.', 1), _skor('2', 'Budi S.', 1)]), isTrue);
      expect(namaPerluHitungUlang(TampilNama.lengkap, [_skor('1', 'Budi', 1)]), isFalse);
      expect(namaPerluHitungUlang(TampilNama.singkat, const []), isFalse);
    });
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        final fungsi = FakeFungsiBimbel()
          ..atur(Kontrak.callableKelolaPresensi, {'poin': 45}, aksi: Kontrak.aksiKelolaPresensiKoreksi)
          ..atur(Kontrak.callableHitungUlangSkor, {'diperiksa': 4, 'diperbaiki': 1});
        final panjang = [
          _skor('u-panjang', 'Wolfeschlegelsteinhausenbergerdorff Muhammad Abdurrahman Panjang Sekali', -7, kelas: 'KelasSangatPanjang', hadir: 12, lintas: 3, bonus: 15, abstrak: 10, koreksi: -1000),
          ..._papan(),
        ];
        const namaPanjang = 'Wolfeschlegelsteinhausenbergerdorff Muhammad Abdurrahman Panjang Sekali bin Abdullah';
        final repo = _repo(
          skor: panjang,
          pendaftar: [
            buatPeserta('u-panjang', nama: namaPanjang, status: 'diterima', kelas: 'KelasSangatPanjang', email: 'wolfeschlegelsteinhausenbergerdorff.muhammad@sekolah-contoh.sch.id'),
            buatPeserta('u-baru', nama: 'Peserta Baru', status: 'diterima', kelas: 'A'),
          ],
        )
          ..isiPertemuan(_pid, const [])
          ..isiAbsenSaya(_pid, 'u-panjang', [absenUji('A_pu_1', 'u-panjang', bonus: 15)])
          ..isiAbstrakSaya(_pid, 'u-panjang', const [])
          ..isiHadiahSaya(_pid, 'u-panjang', const [])
          ..isiKoreksiSaya(_pid, 'u-panjang', [Koreksi(id: 'k1', uid: 'u-panjang', delta: -1000, alasan: 'Alasan yang cukup panjang supaya barisnya terlipat', olehUid: uidAdminContoh)]);
        await _pasang(tester, repo: repo, fungsi: fungsi, lebar: lebar, tinggi: tinggi, skala: skala);
        // Telusuri papan bertahap: peringkat pertama sampai baris terakhir yang namanya sangat panjang.
        final h = await telusuriSemua(tester);
        expect(h.teks, containsAll([
          'Peringkat peserta',
          'Hitung ulang peringkat',
          'Unduh CSV',
          'Menampilkan 5 dari 5 peserta.',
          'Ani P.',
          '55 poin',
          'Dewi K.',
          namaPanjang,
          'Kelas KelasSangatPanjang · di papan: Wolfeschlegelsteinhausenbergerdorff Muhammad Abdurrahman Panjang Sekali · '
              'wolfeschlegelsteinhausenbergerdorff.muhammad@sekolah-contoh.sch.id',
          '(asli -7)',
          'Koreksi -1.000',
          'Belum punya poin (1)',
          'Peserta Baru',
        ]));
        await gulirKeAwal(tester);
        await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('peringkat-u-panjang')), matching: find.text('Riwayat poin')));
        expect(_diDialog('Riwayat poin $namaPanjang'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await ketuk(tester, _diDialog('Tutup'));
        await ketuk(tester, _koreksiUntuk('u-panjang'));
        await isi(tester, _kolom('Perubahan poin'), '0');
        await ketuk(tester, find.text('Simpan koreksi'));
        expect(tester.takeException(), isNull);
        await ketuk(tester, find.text('Batal'));
        await ketuk(tester, _tombol('Hitung ulang peringkat'));
        expect(tester.takeException(), isNull);
        await ketuk(tester, find.text('Hitung ulang'));
        expect(find.textContaining('Hasil hitung ulang'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('sasaran sentuh tombol dan chip minimal 48 dp', (tester) async {
    await _pasang(tester, repo: _repo());
    for (final teks in ['Hitung ulang peringkat', 'Unduh CSV', 'Segarkan']) {
      expect(tester.getSize(_tombol(teks)).height, greaterThanOrEqualTo(48), reason: teks);
    }
    expect(tester.getSize(_koreksiUntuk('u-ani')).height, greaterThan(0));
    for (final teks in ['Koreksi poin', 'Riwayat poin']) {
      final tombol = find.ancestor(of: _diBaris('u-ani', teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
      expect(tester.getSize(tombol).height, greaterThanOrEqualTo(48), reason: teks);
    }
  });
}
