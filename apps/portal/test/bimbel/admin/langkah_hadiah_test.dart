import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/model.dart' show Sesi, Ujian;
import 'package:portal/data/providers.dart' show semuaUjianProvider, sesiUjianProvider;
import 'package:portal/halaman/bimbel/admin/langkah_hadiah.dart';
import 'package:portal/halaman/bimbel/admin/pemantauan/penyedia.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show SaluranBerubah;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/widget/bilah_aksi.dart' show BilahAksi;

import '../bantu/bantu_telusur.dart' show tutupPesan;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_langkah.dart';

// Tes langkah Hadiah (kampanye poin): daftar kampanye, buat kampanye (payload kampanyeSimpan lalu hadiahAtur), ubah dan
// keluarkan penerima (hanya selisih yang dikirim), yang dilewati server, bantuan isi dari tryout, batalkan kampanye,
// validasi, dan tampilan pada empat ukuran dan dua skala teks.

const String _pid = idProgramContoh;
const String _idBaru = 'kam-tes-baru';

/// Peserta diterima program dengan [uid], [nama], dan [kelas].
PendaftarProgram _peserta(String uid, String nama, {String? kelas = 'A', String status = 'diterima', String peran = 'peserta'}) {
  final k = kasusSah('pendaftar').firstWhere((k) => k.nama == 'peserta dewasa gap year, diterima berkelas');
  final data = Map<String, dynamic>.from(k.data)
    ..['uid'] = uid
    ..['status'] = status
    ..['peran'] = peran
    ..['kelas'] = kelas
    ..['data'] = {...Map<String, dynamic>.from(k.data['data'] as Map), 'nama': nama};
  return PendaftarProgram.dariMap(uid, data, programIdInduk: _pid);
}

final List<PendaftarProgram> _pendaftar = [
  _peserta('u-ani', 'Ani Pratiwi'),
  _peserta('u-budi', 'Budi Santoso', kelas: 'B'),
  _peserta('u-citra', 'Citra Rahma'),
  _peserta('u-dodi', 'Dodi Menunggu', status: 'menunggu'),
];

Kampanye _kampanye(String id, String judul, {bool batal = false, int penerima = 2, int total = 80}) => Kampanye.dariMap(id, {
  'judul': judul,
  'keterangan': 'Catatan panitia',
  'status': batal ? 'dibatalkan' : 'aktif',
  'sumber': null,
  'jumlahPenerima': penerima,
  'totalPoin': total,
  'dibuat': ts(DateTime.utc(2027, 3, 1)),
});

Hadiah _hadiah(String kampanyeId, String uid, int poin, {String catatan = ''}) =>
    Hadiah.dariMap('${kampanyeId}_$uid', {'uid': uid, 'kampanyeId': kampanyeId, 'judul': 'Juara', 'catatan': catatan, 'poin': poin});

/// Repo yang menghitung berapa kali hadiah kampanye dilanggani: pendengar Firestore yang gagal tidak pulih sendiri, jadi "Coba
/// lagi" harus membuka langganan baru.
class _RepoHitung extends FakeRepoBimbel {
  int langgananHadiah = 0;

  @override
  Stream<List<Hadiah>> pantauHadiahKampanye(String pid, String idKampanye) {
    langgananHadiah++;
    return super.pantauHadiahKampanye(pid, idKampanye);
  }
}

_RepoHitung _repo({List<Kampanye>? kampanye, Map<String, List<Hadiah>> hadiah = const {}, List<PendaftarProgram>? pendaftar}) {
  final r = _RepoHitung()
    ..isiProgram(_pid, programUbah())
    ..isiPendaftarProgram(_pid, pendaftar ?? _pendaftar)
    ..isiKampanye(_pid, kampanye ?? const []);
  for (final e in hadiah.entries) {
    r.isiHadiahKampanye(_pid, e.key, e.value);
  }
  return r;
}

final Ujian _tryout = Ujian(
  id: 'ujian-akbar',
  judul: 'Tryout Akbar 1',
  terbit: true,
  buka: DateTime.utc(2027, 3, 1),
  tutup: DateTime.utc(2027, 3, 2),
  programId: _pid,
);

final List<Sesi> _sesi = [
  const Sesi(id: 's1', uid: 'u-luar', ujianId: 'ujian-akbar', nama: 'Orang Luar', skorRata: 900, totalBenar: 50),
  const Sesi(id: 's2', uid: 'u-budi', ujianId: 'ujian-akbar', nama: 'Budi Santoso', skorRata: 800, totalBenar: 40),
  const Sesi(id: 's3', uid: 'u-ani', ujianId: 'ujian-akbar', nama: 'Ani Pratiwi', skorRata: 700, totalBenar: 30),
  const Sesi(id: 's4', uid: 'u-citra', ujianId: 'ujian-akbar', nama: 'Citra Rahma', skorRata: 600, totalBenar: 20),
  const Sesi(id: 's5', uid: 'u-admin', ujianId: 'ujian-akbar', nama: 'Uji Admin', skorRata: 999, uji: true),
];

/// Aliran yang gagal pada langganan pertama dan berisi [data] pada langganan berikutnya.
Stream<T> Function() _gagalSekali<T>(T data) {
  var n = 0;
  return () => n++ == 0 ? Stream<T>.error(const GalatBimbel(kode: 'unavailable', pesan: 'Koneksi terputus.')) : Stream<T>.value(data);
}

/// [lapor]: pasang di dalam [SaluranBerubah] seperti di editor program, dan catat laporannya. [ujian] dan [sesi]: sumber daftar
/// tryout dan hasilnya. [unduhan]: berkas yang diunduh.
Future<void> _pasang(
  WidgetTester tester, {
  required FakeRepoBimbel repo,
  FakeFungsiBimbel? fungsi,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1,
  List<bool>? lapor,
  Stream<List<Ujian>> Function()? ujian,
  Stream<List<Sesi>> Function()? sesi,
  List<({String nama, String isi})>? unduhan,
}) async {
  aturLayar(tester, lebar, tinggi);
  addTearDown(repo.tutup);
  final router = GoRouter(
    initialLocation: '/uji',
    routes: [
      GoRoute(
        path: '/uji',
        builder: (context, state) => Scaffold(
          body: lapor == null ? const LangkahHadiah(programId: _pid) : SaluranBerubah(padaBerubah: lapor.add, child: const LangkahHadiah(programId: _pid)),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uidAdminContoh),
        pembuatIdKampanyeProvider.overrideWithValue(() => _idBaru),
        semuaUjianProvider.overrideWith(
          (ref) => ujian != null
              ? ujian()
              : Stream.value([_tryout, Ujian(id: 'lain', judul: 'Tryout lain', terbit: true, buka: DateTime.utc(2027), tutup: DateTime.utc(2027), programId: 'prog-lain')]),
        ),
        sesiUjianProvider.overrideWith((ref, id) => sesi != null ? sesi() : Stream.value(id == _tryout.id ? _sesi : const <Sesi>[])),
        if (unduhan != null) pengunduhProvider.overrideWithValue((nama, isi, {String mime = 'text/plain'}) async => unduhan.add((nama: nama, isi: isi))),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
Finder _kolom(String label) => find.widgetWithText(TextField, label);
Finder _kolomPenerima(String uid, String label) => find.descendant(of: find.byKey(ValueKey('penerima-$uid')), matching: _kolom(label));

String _isiKolom(WidgetTester tester, Finder f) => tester.widget<TextField>(f).controller!.text;

/// Bagian layar yang terlihat memuat [f] seluruhnya, di bawah bilah atas.
void _terlihat(WidgetTester tester, Finder f, {String? reason}) {
  final kotak = tester.getRect(f);
  expect(kotak.top, greaterThanOrEqualTo(tester.getRect(find.byType(BilahAksi)).bottom - 1), reason: reason);
  expect(kotak.bottom, lessThanOrEqualTo(tester.view.physicalSize.height), reason: reason);
}

Future<void> _gulirKeBawah(WidgetTester tester) async {
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -9000));
  await tester.pumpAndSettle();
}

/// Pilih tryout contoh di dialog yang terbuka.
Future<void> _pilihTryout(WidgetTester tester) async {
  await ketuk(tester, find.byType(DropdownButtonFormField<String>));
  await ketuk(tester, find.text('Tryout Akbar 1').last);
}

List<Map<String, Object?>> _daftarDikirim(FakeFungsiBimbel f, [int i = 0]) => [
  for (final h in f.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiHadiahAtur)[i].data['daftar']! as List) Map<String, Object?>.from(h as Map),
];

FakeFungsiBimbel _fungsiSimpan({Map<String, Object?> hasilAtur = const {'diperbarui': 2, 'dilewati': <Object?>[]}}) => FakeFungsiBimbel()
  ..atur(Kontrak.callableKelolaPresensi, {'dibuat': true}, aksi: Kontrak.aksiKelolaPresensiKampanyeSimpan)
  ..atur(Kontrak.callableKelolaPresensi, hasilAtur, aksi: Kontrak.aksiKelolaPresensiHadiahAtur);

void main() {
  setUpAll(siapkanLokal);

  testWidgets('daftar: kampanye aktif dulu (terbaru di atas), yang dibatalkan di bawah; kosong menampilkan ajakan', (tester) async {
    await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-b', 'Hadiah lama', batal: true, penerima: 0, total: 0), _kampanye('kam-a', 'Juara Tryout Akbar 1')]));
    expect(find.text('Juara Tryout Akbar 1'), findsOneWidget);
    expect(find.textContaining('2 penerima · 80 poin'), findsOneWidget);
    expect(find.textContaining('Dibatalkan · 0 penerima'), findsOneWidget);
    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(y('Juara Tryout Akbar 1'), lessThan(y('Hadiah lama')));

    await _pasang(tester, repo: _repo());
    expect(find.text('Belum ada kampanye'), findsOneWidget);
    expect(_tombol('Buat kampanye'), findsOneWidget);
  });

  testWidgets('poin ribuan ditulis dengan titik; kolom isiannya tetap tanpa titik (A-216)', (tester) async {
    final hadiah = [_hadiah('kam-a', 'u-ani', 1000), _hadiah('kam-a', 'u-budi', 1000), _hadiah('kam-a', 'u-citra', 30)];
    await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-a', 'Juara', penerima: 3, total: 2030)], hadiah: {'kam-a': hadiah}));
    expect(find.textContaining('3 penerima · 2.030 poin'), findsOneWidget);
    await ketuk(tester, find.text('Juara'));
    expect(find.textContaining('Total 2.030 poin.'), findsOneWidget);
    expect(_isiKolom(tester, _kolomPenerima('u-ani', 'Poin')), '1000');

    await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-a', 'Juara', batal: true, penerima: 3, total: 2030)], hadiah: {'kam-a': hadiah}));
    await ketuk(tester, find.text('Juara'));
    expect(find.text('Pembatalan belum selesai. 3 penerima (2.030 poin) masih dihitung di peringkat. Tekan Lanjutkan pembatalan.'), findsOneWidget);
  });

  testWidgets('buat kampanye: judul, tambah dua peserta, isi poin, simpan mengirim kampanyeSimpan lalu hadiahAtur', (tester) async {
    final fungsi = _fungsiSimpan();
    await _pasang(tester, repo: _repo(), fungsi: fungsi);
    await ketuk(tester, _tombol('Buat kampanye'));
    await isi(tester, _kolom('Judul kampanye'), '  Juara Kuis Pekan 3 ');
    await ketuk(tester, _tombol('Tambah peserta'));
    // Hanya peserta diterima yang bisa dipilih (Dodi masih menunggu).
    expect(find.text('Dodi Menunggu'), findsNothing);
    await ketuk(tester, find.byKey(const ValueKey('pilih-u-ani')));
    await ketuk(tester, find.byKey(const ValueKey('pilih-u-budi')));
    await ketuk(tester, _tombol('Tambah 2'));
    expect(find.text('Penerima (2)'), findsOneWidget);

    // Poin belum diisi: simpan ditolak di klien.
    await ketuk(tester, _tombol('Simpan kampanye'));
    expect(find.text('Isi poin.'), findsNWidgets(2));
    expect(fungsi.panggilan, isEmpty);

    await isi(tester, _kolomPenerima('u-ani', 'Poin'), '50');
    await isi(tester, _kolomPenerima('u-budi', 'Poin'), '30');
    await isi(tester, _kolomPenerima('u-ani', 'Catatan (opsional)'), 'Juara 1');
    await ketuk(tester, _tombol('Simpan kampanye'));

    final simpan = fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiKampanyeSimpan).single;
    expect(simpan.data, {
      'aksi': Kontrak.aksiKelolaPresensiKampanyeSimpan,
      'programId': _pid,
      'idKampanye': _idBaru,
      'judul': 'Juara Kuis Pekan 3',
      'keterangan': '',
    });
    expect(_daftarDikirim(fungsi), [
      {'uid': 'u-ani', 'poin': 50, 'catatan': 'Juara 1'},
      {'uid': 'u-budi', 'poin': 30, 'catatan': ''},
    ]);
    expect(find.text('Kampanye disimpan. 2 penerima diperbarui.'), findsOneWidget);
  });

  testWidgets('ubah kampanye: hanya selisih dikirim (nilai berubah, penerima dikeluarkan = poin 0); judul tetap tidak memanggil kampanyeSimpan', (tester) async {
    final fungsi = _fungsiSimpan();
    await _pasang(
      tester,
      repo: _repo(kampanye: [_kampanye('kam-a', 'Juara')], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50, catatan: 'Juara 1'), _hadiah('kam-a', 'u-budi', 30), _hadiah('kam-a', 'u-citra', 10)]}),
      fungsi: fungsi,
    );
    await ketuk(tester, find.text('Juara'));
    expect(find.text('Penerima (3)'), findsOneWidget);
    await isi(tester, _kolomPenerima('u-budi', 'Poin'), '35');
    await ketuk(tester, find.byTooltip('Keluarkan Citra Rahma'));
    await ketuk(tester, _tombol('Simpan kampanye'));
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiKampanyeSimpan), isEmpty);
    expect(_daftarDikirim(fungsi), [
      {'uid': 'u-budi', 'poin': 35, 'catatan': ''},
      {'uid': 'u-citra', 'poin': 0, 'catatan': ''},
    ]);
  });

  group('poin dengan koma atau minus tampil seperti yang diketik lalu ditolak (A-216)', () {
    testWidgets('di baris penerima: Simpan tertahan, dan ketikannya tidak hilang saat daftar bertambah', (tester) async {
      final fungsi = _fungsiSimpan();
      await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-a', 'Juara', penerima: 1, total: 50)], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50)]}), fungsi: fungsi);
      await ketuk(tester, find.text('Juara'));
      final kolom = _kolomPenerima('u-ani', 'Poin');
      for (final (teks, galat) in [('-3', 'Minimal 1.'), ('2,5', 'Isi bilangan bulat.')]) {
        await isi(tester, kolom, teks);
        expect(_isiKolom(tester, kolom), teks);
        await ketuk(tester, _tombol('Simpan kampanye'));
        expect(find.descendant(of: find.byKey(const ValueKey('penerima-u-ani')), matching: find.text(galat)), findsOneWidget, reason: teks);
        expect(fungsi.panggilan, isEmpty, reason: teks);
        await tutupPesan(tester);
      }
      await ketuk(tester, _tombol('Tambah peserta'));
      await ketuk(tester, find.byKey(const ValueKey('pilih-u-budi')));
      await ketuk(tester, _tombol('Tambah 1'));
      expect(find.text('Penerima (2)'), findsOneWidget);
      expect(_isiKolom(tester, kolom), '2,5');
    });

    testWidgets('di dialog Isi poin sama dan Ambil dari tryout: dialognya tetap terbuka', (tester) async {
      await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-a', 'Juara', penerima: 1, total: 50)], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50)]}));
      await ketuk(tester, find.text('Juara'));
      await ketuk(tester, _tombol('Isi poin sama'));
      await isi(tester, _kolom('Poin untuk semua penerima'), '2,5');
      await ketuk(tester, _tombol('Isi'));
      expect(find.text('Isi bilangan bulat.'), findsOneWidget);
      await isi(tester, _kolom('Poin untuk semua penerima'), '20');
      await ketuk(tester, _tombol('Isi'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(_isiKolom(tester, _kolomPenerima('u-ani', 'Poin')), '20');

      await ketuk(tester, _tombol('Ambil dari tryout'));
      await _pilihTryout(tester);
      await isi(tester, _kolom('Poin untuk tiap yang dipilih'), '2,5');
      await ketuk(tester, _tombol('Pakai'));
      expect(find.text('Isi bilangan bulat.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  testWidgets('yang dilewati server ditampilkan dengan alasannya dan dikeluarkan dari daftar bila belum pernah tersimpan', (tester) async {
    final fungsi = _fungsiSimpan(
      hasilAtur: {
        'diperbarui': 1,
        'dilewati': [
          {'uid': 'u-budi', 'alasan': 'Bukan peserta yang diterima di program ini.'},
        ],
      },
    );
    await _pasang(tester, repo: _repo(), fungsi: fungsi);
    await ketuk(tester, _tombol('Buat kampanye'));
    await isi(tester, _kolom('Judul kampanye'), 'Hadiah keaktifan');
    await ketuk(tester, _tombol('Tambah peserta'));
    await ketuk(tester, find.byKey(const ValueKey('pilih-u-ani')));
    await ketuk(tester, find.byKey(const ValueKey('pilih-u-budi')));
    await ketuk(tester, _tombol('Tambah 2'));
    await ketuk(tester, _tombol('Isi poin sama'));
    await isi(tester, _kolom('Poin untuk semua penerima'), '15');
    await ketuk(tester, _tombol('Isi'));
    await ketuk(tester, _tombol('Simpan kampanye'));
    expect(_daftarDikirim(fungsi), [
      {'uid': 'u-ani', 'poin': 15, 'catatan': ''},
      {'uid': 'u-budi', 'poin': 15, 'catatan': ''},
    ]);
    expect(find.text('1 orang dilewati'), findsOneWidget);
    expect(find.text('Budi Santoso: Bukan peserta yang diterima di program ini.'), findsOneWidget);
    expect(find.text('Penerima (1)'), findsOneWidget);
  });

  testWidgets('banyak yang dilewati: lima dulu, lalu Lihat semua; bilah Simpan tetap di atas', (tester) async {
    final fungsi = _fungsiSimpan(
      hasilAtur: {
        'diperbarui': 0,
        'dilewati': [for (var i = 1; i <= 7; i++) {'uid': 'x$i', 'alasan': 'Bukan peserta.'}],
      },
    );
    await _pasang(tester, repo: _repo(), fungsi: fungsi);
    await ketuk(tester, _tombol('Buat kampanye'));
    await isi(tester, _kolom('Judul kampanye'), 'Hadiah keaktifan');
    await ketuk(tester, _tombol('Tambah peserta'));
    await ketuk(tester, find.byKey(const ValueKey('pilih-u-ani')));
    await ketuk(tester, _tombol('Tambah 1'));
    await isi(tester, _kolomPenerima('u-ani', 'Poin'), '10');
    // Gulir isian ke bawah: tombol Simpan tetap di bilah atas.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(_tombol('Simpan kampanye')).dy, lessThan(150));
    await tester.tap(_tombol('Simpan kampanye'));
    await tester.pumpAndSettle();
    expect(find.text('7 orang dilewati'), findsOneWidget);
    expect(find.textContaining(': Bukan peserta.'), findsNWidgets(5));
    await ketuk(tester, find.text('Lihat semua (7)'));
    expect(find.textContaining(': Bukan peserta.'), findsNWidgets(7));
    await ketuk(tester, find.text('Tampilkan lebih sedikit'));
    expect(find.textContaining(': Bukan peserta.'), findsNWidgets(5));
  });

  testWidgets('ambil dari tryout: hanya tryout program ini, sesi uji diabaikan, bukan peserta tidak bisa dipilih, tiga teratas dicentang', (tester) async {
    final fungsi = _fungsiSimpan(hasilAtur: {'diperbarui': 3, 'dilewati': <Object?>[]});
    await _pasang(tester, repo: _repo(), fungsi: fungsi);
    await ketuk(tester, _tombol('Buat kampanye'));
    await ketuk(tester, _tombol('Ambil dari tryout'));
    await ketuk(tester, find.byType(DropdownButtonFormField<String>));
    expect(find.text('Tryout lain'), findsNothing);
    await ketuk(tester, find.text('Tryout Akbar 1').last);
    expect(find.text('Uji Admin'), findsNothing, reason: 'sesi uji tidak ikut peringkat');
    expect(find.textContaining('Bukan peserta program'), findsOneWidget);
    final luar = tester.widget<CheckboxListTile>(find.byKey(const ValueKey('calon-u-luar')));
    expect(luar.onChanged, isNull);
    expect(find.text('3 dipilih. Peringkat menurut skor tryout; akun yang bukan peserta program tidak bisa dipilih.'), findsOneWidget);
    await isi(tester, _kolom('Poin untuk tiap yang dipilih'), '25');
    await ketuk(tester, _tombol('Pakai'));
    expect(find.text('Penerima (3)'), findsOneWidget);
    expect(find.text('Dari tryout: Tryout Akbar 1'), findsOneWidget);
    await ketuk(tester, _tombol('Simpan kampanye'));
    final simpan = fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiKampanyeSimpan).single;
    expect(simpan.data['judul'], 'Juara Tryout Akbar 1');
    expect(simpan.data['sumber'], {'ujianId': 'ujian-akbar', 'judulUjian': 'Tryout Akbar 1'});
    expect(_daftarDikirim(fungsi), [
      {'uid': 'u-budi', 'poin': 25, 'catatan': 'Peringkat 2 Tryout Akbar 1'},
      {'uid': 'u-ani', 'poin': 25, 'catatan': 'Peringkat 3 Tryout Akbar 1'},
      {'uid': 'u-citra', 'poin': 25, 'catatan': 'Peringkat 4 Tryout Akbar 1'},
    ]);
  });

  testWidgets('batalkan kampanye: konfirmasi, kampanyeBatal diulang sampai selesai, kembali ke daftar', (tester) async {
    var panggilan = 0;
    final repo = _repo(kampanye: [_kampanye('kam-a', 'Juara')], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50)]});
    // Seperti server: status dibatalkan tertulis (dan terpantau) sebelum panggilan selesai.
    final fungsi = FakeFungsiBimbel()
      ..aturDengan(Kontrak.callableKelolaPresensi, (_) async {
        repo.isiKampanye(_pid, [_kampanye('kam-a', 'Juara', batal: true)]);
        // Panggilan jaringan memakan waktu: bingkai berjalan dan perubahan status sempat tampil.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return ++panggilan == 1 ? {'ditarik': 20, 'selesai': false} : {'ditarik': 5, 'selesai': true};
      }, aksi: Kontrak.aksiKelolaPresensiKampanyeBatal);
    await _pasang(tester, repo: repo, fungsi: fungsi);
    await ketuk(tester, find.text('Juara'));
    await ketuk(tester, _tombol('Batalkan kampanye'));
    expect(find.text('Batalkan kampanye?'), findsOneWidget);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Batalkan kampanye'));
    // Biarkan dua panggilan (masing-masing 300 ms) selesai.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiKampanyeBatal), hasLength(2));
    expect(find.text('Kampanye dibatalkan. 25 hadiah ditarik.'), findsOneWidget);
    expect(_tombol('Buat kampanye'), findsOneWidget);
  });

  testWidgets('kampanye dibatalkan hanya baca; galat server tampil di editor', (tester) async {
    await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-b', 'Hadiah lama', batal: true, penerima: 0, total: 0)], hadiah: {'kam-b': []}));
    await ketuk(tester, find.text('Hadiah lama'));
    expect(find.textContaining('sudah dibatalkan'), findsOneWidget);
    expect(_tombol('Simpan kampanye'), findsNothing);
    expect(_tombol('Tambah peserta'), findsNothing);

    final fungsi = FakeFungsiBimbel()
      ..aturGalat(Kontrak.callableKelolaPresensi, const GalatBimbel(kode: 'failed-precondition', pesan: 'Kampanye ini sudah dibatalkan.'), aksi: Kontrak.aksiKelolaPresensiKampanyeSimpan);
    await _pasang(tester, repo: _repo(), fungsi: fungsi);
    await ketuk(tester, _tombol('Buat kampanye'));
    await isi(tester, _kolom('Judul kampanye'), 'ab');
    await ketuk(tester, _tombol('Simpan kampanye'));
    expect(find.text('Judul kampanye minimal 3 karakter.'), findsNWidgets(2), reason: 'di kolomnya dan di pesan bawah');
    expect(fungsi.panggilan, isEmpty);
    await isi(tester, _kolom('Judul kampanye'), 'Juara');
    await ketuk(tester, _tombol('Simpan kampanye'));
    expect(find.text('Kampanye ini sudah dibatalkan.'), findsOneWidget);
  });

  testWidgets('melapor ke editor program: kampanye baru begitu diisi, lalu tersimpan', (tester) async {
    final lapor = <bool>[];
    await _pasang(tester, repo: _repo(), fungsi: _fungsiSimpan(), lapor: lapor);
    await ketuk(tester, _tombol('Buat kampanye'));
    expect(lapor, isEmpty, reason: 'kampanye baru yang masih kosong tidak perlu disimpan');
    await isi(tester, _kolom('Judul kampanye'), 'Juara Kuis');
    expect(lapor, [true]);
    await ketuk(tester, _tombol('Simpan kampanye'));
    expect(lapor, [true, false]);
  });

  testWidgets('melapor ke editor program: kembali dengan Buang melepas laporan', (tester) async {
    final lapor = <bool>[];
    await _pasang(tester, repo: _repo(), lapor: lapor);
    await ketuk(tester, _tombol('Buat kampanye'));
    await isi(tester, _kolom('Judul kampanye'), 'Juara');
    await ketuk(tester, _tombol('Semua kampanye'));
    await ketuk(tester, find.widgetWithText(FilledButton, 'Buang'));
    expect(lapor, [true, false]);
  });

  testWidgets('kembali dengan perubahan belum disimpan meminta konfirmasi', (tester) async {
    await _pasang(tester, repo: _repo());
    await ketuk(tester, _tombol('Buat kampanye'));
    await isi(tester, _kolom('Judul kampanye'), 'Juara');
    await ketuk(tester, _tombol('Semua kampanye'));
    expect(find.text('Buang perubahan?'), findsOneWidget);
    await ketuk(tester, find.widgetWithText(FilledButton, 'Buang'));
    expect(find.text('Belum ada kampanye'), findsOneWidget);
  });

  testWidgets('kampanye baru yang belum diisi ditutup tanpa bertanya (A-216)', (tester) async {
    await _pasang(tester, repo: _repo());
    await ketuk(tester, _tombol('Buat kampanye'));
    await ketuk(tester, _tombol('Semua kampanye'));
    expect(find.text('Buang perubahan?'), findsNothing);
    expect(find.text('Belum ada kampanye'), findsOneWidget);
  });

  group('kampanye yang sama terbuka di dua perangkat (A-225)', () {
    testWidgets('baris mengikuti server tanpa tanda belum disimpan, dan Simpan hanya mengirim yang diubah di layar ini', (tester) async {
      final fungsi = _fungsiSimpan(hasilAtur: {'diperbarui': 1, 'dilewati': <Object?>[]});
      final lapor = <bool>[];
      final repo = _repo(kampanye: [_kampanye('kam-a', 'Juara')], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50)]});
      await _pasang(tester, repo: repo, fungsi: fungsi, lapor: lapor);
      await ketuk(tester, find.text('Juara'));

      repo.isiHadiahKampanye(_pid, 'kam-a', [_hadiah('kam-a', 'u-ani', 70, catatan: 'Juara 1'), _hadiah('kam-a', 'u-budi', 30)]);
      await tester.pumpAndSettle();
      expect(find.text('Penerima (2)'), findsOneWidget);
      expect(_isiKolom(tester, _kolomPenerima('u-ani', 'Poin')), '70');
      expect(_isiKolom(tester, _kolomPenerima('u-ani', 'Catatan (opsional)')), 'Juara 1');
      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(lapor, isEmpty, reason: 'belum ada yang diubah di layar ini');

      await ketuk(tester, _tombol('Tambah peserta'));
      await ketuk(tester, find.byKey(const ValueKey('pilih-u-citra')));
      await ketuk(tester, _tombol('Tambah 1'));
      await isi(tester, _kolomPenerima('u-citra', 'Poin'), '10');
      await ketuk(tester, _tombol('Simpan kampanye'));
      expect(_daftarDikirim(fungsi), [
        {'uid': 'u-citra', 'poin': 10, 'catatan': ''},
      ]);
    });

    testWidgets('yang sedang diubah di layar ini tidak tertimpa', (tester) async {
      final fungsi = _fungsiSimpan(hasilAtur: {'diperbarui': 2, 'dilewati': <Object?>[]});
      final repo = _repo(
        kampanye: [_kampanye('kam-a', 'Juara')],
        hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50), _hadiah('kam-a', 'u-budi', 30)]},
      );
      await _pasang(tester, repo: repo, fungsi: fungsi);
      await ketuk(tester, find.text('Juara'));
      await isi(tester, _kolomPenerima('u-ani', 'Poin'), '60');
      await ketuk(tester, find.byTooltip('Keluarkan Budi Santoso'));

      repo.isiHadiahKampanye(_pid, 'kam-a', [_hadiah('kam-a', 'u-ani', 70), _hadiah('kam-a', 'u-budi', 35), _hadiah('kam-a', 'u-citra', 5)]);
      await tester.pumpAndSettle();
      expect(_isiKolom(tester, _kolomPenerima('u-ani', 'Poin')), '60');
      expect(find.text('Budi Santoso'), findsNothing);
      expect(find.text('Citra Rahma'), findsOneWidget);
      await ketuk(tester, _tombol('Simpan kampanye'));
      expect(_daftarDikirim(fungsi), [
        {'uid': 'u-ani', 'poin': 60, 'catatan': ''},
        {'uid': 'u-budi', 'poin': 0, 'catatan': ''},
      ]);
    });

    testWidgets('catatan yang diketik di sini terkirim bersama poin terbaru dari perangkat lain (A-226)', (tester) async {
      final fungsi = _fungsiSimpan(hasilAtur: {'diperbarui': 1, 'dilewati': <Object?>[]});
      final repo = _repo(kampanye: [_kampanye('kam-a', 'Juara')], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50), _hadiah('kam-a', 'u-budi', 30)]});
      await _pasang(tester, repo: repo, fungsi: fungsi);
      await ketuk(tester, find.text('Juara'));
      await isi(tester, _kolomPenerima('u-ani', 'Catatan (opsional)'), 'Juara 1');
      await isi(tester, _kolomPenerima('u-budi', 'Poin'), '40');

      repo.isiHadiahKampanye(_pid, 'kam-a', [_hadiah('kam-a', 'u-ani', 70), _hadiah('kam-a', 'u-budi', 30, catatan: 'Juara 2')]);
      await tester.pumpAndSettle();
      expect(_isiKolom(tester, _kolomPenerima('u-ani', 'Poin')), '70');
      expect(_isiKolom(tester, _kolomPenerima('u-budi', 'Catatan (opsional)')), 'Juara 2');
      await ketuk(tester, _tombol('Simpan kampanye'));
      expect(_daftarDikirim(fungsi), [
        {'uid': 'u-ani', 'poin': 70, 'catatan': 'Juara 1'},
        {'uid': 'u-budi', 'poin': 40, 'catatan': 'Juara 2'},
      ]);
    });

    testWidgets('judul, keterangan, dan tryout yang tidak diubah di sini mengikuti perangkat lain (A-226)', (tester) async {
      Kampanye kampanye(String judul, String keterangan, String ujian) => Kampanye.dariMap('kam-a', {
        'judul': judul,
        'keterangan': keterangan,
        'status': 'aktif',
        'sumber': {'ujianId': ujian, 'judulUjian': 'Tryout $ujian'},
        'jumlahPenerima': 1,
        'totalPoin': 50,
        'dibuat': ts(DateTime.utc(2027, 3, 1)),
      });
      final fungsi = _fungsiSimpan();
      final lapor = <bool>[];
      final repo = _repo(kampanye: [kampanye('Juara Tryot 1', 'Lama', 'satu')], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50)]});
      await _pasang(tester, repo: repo, fungsi: fungsi, lapor: lapor);
      await ketuk(tester, find.text('Juara Tryot 1'));

      repo.isiKampanye(_pid, [kampanye('Juara Tryout 1', 'Lama', 'dua')]);
      await tester.pumpAndSettle();
      expect(_isiKolom(tester, _kolom('Judul kampanye')), 'Juara Tryout 1');
      expect(find.text('Dari tryout: Tryout dua'), findsOneWidget);
      expect(lapor, isEmpty, reason: 'belum ada yang diubah di layar ini');

      await isi(tester, _kolom('Keterangan untuk panitia (opsional)'), 'Diumumkan hari Senin');
      repo.isiKampanye(_pid, [kampanye('Juara Tryout Satu', 'Dari panitia lain', 'dua')]);
      await tester.pumpAndSettle();
      expect(_isiKolom(tester, _kolom('Judul kampanye')), 'Juara Tryout Satu');
      expect(_isiKolom(tester, _kolom('Keterangan untuk panitia (opsional)')), 'Diumumkan hari Senin', reason: 'sedang diubah di sini');
      await ketuk(tester, _tombol('Simpan kampanye'));
      final data = fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiKampanyeSimpan).single.data;
      expect(data['judul'], 'Juara Tryout Satu');
      expect(data['keterangan'], 'Diumumkan hari Senin');
      expect(data['sumber'], {'ujianId': 'dua', 'judulUjian': 'Tryout dua'});
    });

    testWidgets('penerima yang ditambahkan perangkat lain selama Simpan berjalan tetap tersimpan', (tester) async {
      final lapor = <bool>[];
      final repo = _repo(kampanye: [_kampanye('kam-a', 'Juara')], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50)]});
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableKelolaPresensi, (_) async {
          repo.isiHadiahKampanye(_pid, 'kam-a', [_hadiah('kam-a', 'u-ani', 60), _hadiah('kam-a', 'u-budi', 30)]);
          await Future<void>.delayed(const Duration(milliseconds: 300));
          return {'diperbarui': 1, 'dilewati': <Object?>[]};
        }, aksi: Kontrak.aksiKelolaPresensiHadiahAtur);
      await _pasang(tester, repo: repo, fungsi: fungsi, lapor: lapor);
      await ketuk(tester, find.text('Juara'));
      await isi(tester, _kolomPenerima('u-ani', 'Poin'), '60');
      await ketuk(tester, _tombol('Simpan kampanye'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Penerima (2)'), findsOneWidget);
      expect(lapor.last, isFalse, reason: 'Budi tidak terbaca sebagai penerima yang dikeluarkan');
    });
  });

  group('galat memuat punya Coba lagi (A-225)', () {
    testWidgets('editor: Coba lagi membuka langganan baru, dan Semua kampanye kembali ke daftar', (tester) async {
      final repo = _repo(kampanye: [_kampanye('kam-a', 'Juara')])..gagal(KunciRepo.hadiahKampanye(_pid, 'kam-a'), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya akses.'));
      await _pasang(tester, repo: repo);
      await ketuk(tester, find.text('Juara'));
      expect(find.text('Kamu tidak punya akses.'), findsOneWidget);
      await ketuk(tester, find.text('Semua kampanye'));
      expect(_tombol('Buat kampanye'), findsOneWidget);

      await ketuk(tester, find.text('Juara'));
      final awal = repo.langgananHadiah;
      await ketuk(tester, find.text('Coba lagi'));
      expect(repo.langgananHadiah, greaterThan(awal), reason: 'Coba lagi harus membuka langganan baru ke sumber');
      repo.isiHadiahKampanye(_pid, 'kam-a', [_hadiah('kam-a', 'u-ani', 50)]);
      await tester.pumpAndSettle();
      expect(find.text('Penerima (1)'), findsOneWidget);
    });

    testWidgets('Ambil dari tryout: daftar tryout dan hasilnya bisa dimuat ulang', (tester) async {
      await _pasang(tester, repo: _repo(), ujian: _gagalSekali([_tryout]), sesi: _gagalSekali(_sesi));
      await ketuk(tester, _tombol('Buat kampanye'));
      await ketuk(tester, _tombol('Ambil dari tryout'));
      expect(find.text('Koneksi terputus.'), findsOneWidget);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.text('Koneksi terputus.'), findsNothing);
      await _pilihTryout(tester);
      expect(find.text('Koneksi terputus.'), findsOneWidget);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.byKey(const ValueKey('calon-u-budi')), findsOneWidget);
    });
  });

  group('Simpan selalu memberi tahu yang salah (A-225)', () {
    final banyak = [for (var i = 1; i <= 30; i++) _peserta('u-$i', 'Peserta ${'$i'.padLeft(2, '0')}')];
    _RepoHitung repo30() => _repo(
      pendaftar: banyak,
      kampanye: [_kampanye('kam-a', 'Juara', penerima: 30, total: 300)],
      hadiah: {'kam-a': [for (final p in banyak) _hadiah('kam-a', p.uid, 10)]},
    );

    testWidgets('penerima tanpa poin di luar layar: pesannya menyebut nama, dan barisnya digulirkan ke layar', (tester) async {
      final fungsi = _fungsiSimpan();
      await _pasang(tester, repo: repo30(), fungsi: fungsi);
      await ketuk(tester, find.text('Juara'));
      await isi(tester, _kolomPenerima('u-25', 'Poin'), '');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 9000));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(const ValueKey('penerima-u-25'))).top, greaterThan(844), reason: 'prasyarat: di luar layar');
      await tester.tap(_tombol('Simpan kampanye'));
      await tester.pumpAndSettle();
      expect(find.text('Poin 1 penerima belum benar: Peserta 25. Isi 1 sampai 1000.'), findsOneWidget);
      _terlihat(tester, find.byKey(const ValueKey('penerima-u-25')));
      expect(fungsi.panggilan, isEmpty);
    });

    testWidgets('catatan yang terlalu panjang karena emoji disebut catatannya, bukan poinnya (A-226)', (tester) async {
      final fungsi = _fungsiSimpan();
      await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-a', 'Juara')], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50)]}), fungsi: fungsi);
      await ketuk(tester, find.text('Juara'));
      // Kolomnya menghitung satu emoji sebagai satu karakter, server dua.
      await isi(tester, _kolomPenerima('u-ani', 'Catatan (opsional)'), '${'x' * 98}\u{1F389}\u{1F389}');
      await ketuk(tester, _tombol('Simpan kampanye'));
      expect(find.textContaining('Catatan 1 penerima terlalu panjang: Ani Pratiwi.'), findsOneWidget);
      expect(find.textContaining('Poin 1 penerima'), findsNothing);
      expect(fungsi.panggilan, isEmpty);
    });

    testWidgets('judul salah sesudah menggulir ke bawah: pesannya tampil dan kolomnya terlihat lagi', (tester) async {
      final fungsi = _fungsiSimpan();
      await _pasang(tester, repo: repo30(), fungsi: fungsi);
      await ketuk(tester, find.text('Juara'));
      await isi(tester, _kolom('Judul kampanye'), 'ab');
      await _gulirKeBawah(tester);
      await tester.tap(_tombol('Simpan kampanye'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(SnackBar, 'Judul kampanye minimal 3 karakter.'), findsOneWidget);
      _terlihat(tester, _kolom('Judul kampanye'));
      expect(fungsi.panggilan, isEmpty);
    });

    testWidgets('galat server dan orang yang dilewati terlihat walau daftarnya sudah digulir', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableKelolaPresensi, const GalatBimbel(kode: 'aborted', pesan: 'Sebagian hadiah belum tersimpan. Kirim ulang.'), aksi: Kontrak.aksiKelolaPresensiHadiahAtur);
      await _pasang(tester, repo: repo30(), fungsi: fungsi);
      await ketuk(tester, find.text('Juara'));
      await isi(tester, _kolomPenerima('u-30', 'Poin'), '20');
      await _gulirKeBawah(tester);
      await tester.tap(_tombol('Simpan kampanye'));
      await tester.pumpAndSettle();
      _terlihat(tester, find.text('Sebagian hadiah belum tersimpan. Kirim ulang.'));

      fungsi.atur(Kontrak.callableKelolaPresensi, {
        'diperbarui': 0,
        'dilewati': [
          {'uid': 'u-30', 'alasan': 'Bukan peserta yang diterima di program ini.'},
        ],
      }, aksi: Kontrak.aksiKelolaPresensiHadiahAtur);
      await _gulirKeBawah(tester);
      await tester.tap(_tombol('Simpan kampanye'));
      await tester.pumpAndSettle();
      _terlihat(tester, find.text('1 orang dilewati'));
    });
  });

  group('pembatalan kampanye (A-225)', () {
    final tiga = {'kam-a': [_hadiah('kam-a', 'u-ani', 20), _hadiah('kam-a', 'u-budi', 10), _hadiah('kam-a', 'u-citra', 5)]};

    testWidgets('dialognya: tombol mundur "Tidak", menyuruh mengunduh dulu, dan "Tidak" tidak memanggil server', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-a', 'Juara', penerima: 3, total: 35)], hadiah: tiga), fungsi: fungsi);
      await ketuk(tester, find.text('Juara'));
      await ketuk(tester, _tombol('Batalkan kampanye'));
      final dialog = find.byType(AlertDialog);
      expect(find.descendant(of: dialog, matching: find.text('Batal')), findsNothing);
      expect(find.descendant(of: dialog, matching: find.textContaining('ditarik dari 3 penerima')), findsOneWidget);
      expect(find.descendant(of: dialog, matching: find.textContaining('unduh dulu')), findsOneWidget);
      expect(find.descendant(of: dialog, matching: find.textContaining('di bawah 0')), findsOneWidget);
      await ketuk(tester, find.descendant(of: dialog, matching: find.text('Tidak')));
      expect(find.byType(AlertDialog), findsNothing);
      expect(fungsi.panggilan, isEmpty);
    });

    testWidgets('yang terputus: daftar dan spanduknya menyebut sisa poin yang masih dihitung, lalu bisa dilanjutkan', (tester) async {
      final repo = _repo(kampanye: [_kampanye('kam-a', 'Juara', batal: true, penerima: 3, total: 35)], hadiah: tiga);
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableKelolaPresensi, (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          return {'ditarik': 3, 'selesai': true};
        }, aksi: Kontrak.aksiKelolaPresensiKampanyeBatal);
      await _pasang(tester, repo: repo, fungsi: fungsi);
      expect(find.textContaining('Pembatalan belum selesai · 3 penerima · 35 poin'), findsOneWidget);
      await ketuk(tester, find.text('Juara'));
      expect(find.text('Pembatalan belum selesai. 3 penerima (35 poin) masih dihitung di peringkat. Tekan Lanjutkan pembatalan.'), findsOneWidget);
      expect(find.textContaining('tidak lagi dihitung'), findsNothing);

      await ketuk(tester, _tombol('Lanjutkan pembatalan'));
      expect(find.text('Lanjutkan pembatalan?'), findsOneWidget);
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Nanti')), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Lanjutkan'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Sedang menarik hadiah dari peringkat...'), findsOneWidget);
      expect(find.textContaining('belum selesai'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(_tombol('Buat kampanye'), findsOneWidget);
    });

    testWidgets('penghitung lama masih berisi walau hadiahnya habis: pembatalan bisa dituntaskan', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'ditarik': 0, 'selesai': true}, aksi: Kontrak.aksiKelolaPresensiKampanyeBatal);
      await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-a', 'Juara', batal: true, penerima: 1, total: 30)], hadiah: {'kam-a': []}), fungsi: fungsi);
      await ketuk(tester, find.text('Juara'));
      expect(find.text('Pembatalan belum selesai. Tekan Lanjutkan pembatalan untuk menuntaskannya.'), findsOneWidget);
      await ketuk(tester, _tombol('Lanjutkan pembatalan'));
      await ketuk(tester, find.widgetWithText(FilledButton, 'Lanjutkan'));
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiKampanyeBatal), hasLength(1));
      expect(_tombol('Buat kampanye'), findsOneWidget);
    });

    testWidgets('yang tuntas: kalimat lama, tanpa tombol, dan daftarnya menulis tidak ada penerima lagi', (tester) async {
      await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-a', 'Juara', batal: true, penerima: 0, total: 0)], hadiah: {'kam-a': []}));
      expect(find.textContaining('Dibatalkan · 0 penerima'), findsOneWidget);
      await ketuk(tester, find.text('Juara'));
      expect(find.text('Kampanye ini sudah dibatalkan. Hadiahnya tidak lagi dihitung di peringkat.'), findsOneWidget);
      expect(_tombol('Lanjutkan pembatalan'), findsNothing);
      expect(_tombol('Unduh daftar penerima'), findsNothing);
      expect(find.text('Tidak ada penerima lagi'), findsOneWidget);
      expect(find.text('Belum ada penerima'), findsNothing);
      expect(find.textContaining('poin akhir tiap penerima'), findsNothing);
    });

    testWidgets('Unduh daftar penerima berisi nilai yang tersimpan, bukan isian yang belum disimpan', (tester) async {
      final unduhan = <({String nama, String isi})>[];
      await _pasang(tester, repo: _repo(kampanye: [_kampanye('kam-a', 'Juara Kuis 1', penerima: 3, total: 35)], hadiah: tiga), unduhan: unduhan);
      await ketuk(tester, find.text('Juara Kuis 1'));
      await isi(tester, _kolomPenerima('u-ani', 'Poin'), '999');
      await ketuk(tester, _tombol('Unduh daftar penerima'));
      expect(unduhan.single.nama, 'hadiah-Juara-Kuis-1.csv');
      final baris = unduhan.single.isi.split('\n');
      expect(baris, hasLength(4));
      expect(baris[1], startsWith('Ani Pratiwi;'));
      expect(baris[1], endsWith(';A;20;'));

      await _pasang(tester, repo: _repo());
      await ketuk(tester, _tombol('Buat kampanye'));
      expect(_tombol('Unduh daftar penerima'), findsNothing);
    });
  });

  testWidgets('ambil dari tryout: peserta dengan skor yang sama persis ikut tercentang, berbagi peringkat, dan diberi tahu (A-225)', (tester) async {
    final fungsi = _fungsiSimpan(hasilAtur: {'diperbarui': 2, 'dilewati': <Object?>[]});
    const seri = [
      Sesi(id: 's1', uid: 'u-ani', ujianId: 'ujian-akbar', nama: 'Ani Pratiwi', skorRata: 700, totalBenar: 30),
      Sesi(id: 's2', uid: 'u-budi', ujianId: 'ujian-akbar', nama: 'Budi Santoso', skorRata: 700, totalBenar: 30),
      Sesi(id: 's3', uid: 'u-citra', ujianId: 'ujian-akbar', nama: 'Citra Rahma', skorRata: 600, totalBenar: 20),
    ];
    await _pasang(tester, repo: _repo(), fungsi: fungsi, sesi: () => Stream.value(seri));
    await ketuk(tester, _tombol('Buat kampanye'));
    await ketuk(tester, _tombol('Ambil dari tryout'));
    await _pilihTryout(tester);
    expect(find.textContaining('Termasuk peserta lain yang skornya sama.'), findsNothing, reason: 'tiga teratas tepat tiga orang');
    await isi(tester, _kolom('Jumlah teratas'), '1');
    await ketuk(tester, _tombol('Centang teratas'));
    expect(find.textContaining('2 dipilih.'), findsOneWidget);
    expect(find.textContaining('Termasuk peserta lain yang skornya sama.'), findsOneWidget);
    expect(find.text('1. Budi Santoso'), findsOneWidget);
    expect(find.text('3. Citra Rahma'), findsOneWidget);
    await ketuk(tester, _tombol('Pakai'));
    await ketuk(tester, _tombol('Simpan kampanye'));
    expect([for (final d in _daftarDikirim(fungsi)) d['catatan']], ['Peringkat 1 Tryout Akbar 1', 'Peringkat 1 Tryout Akbar 1']);
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(
          tester,
          repo: _repo(kampanye: [_kampanye('kam-a', 'Juara Tryout Akbar 1 dengan judul yang cukup panjang')], hadiah: {'kam-a': [_hadiah('kam-a', 'u-ani', 50, catatan: 'Peringkat 1 Tryout Akbar 1')]}),
          lebar: lebar,
          tinggi: tinggi,
          skala: skala,
        );
        expect(tester.takeException(), isNull);
        await ketuk(tester, find.textContaining('Juara Tryout Akbar 1'));
        expect(tester.takeException(), isNull);
        expect(find.text('Penerima (1)'), findsOneWidget);
      });
    }
  }
}
