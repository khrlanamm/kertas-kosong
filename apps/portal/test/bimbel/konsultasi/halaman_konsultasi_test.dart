import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_alumni.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show JenisProgram, Pendaftar, Pengguna, Peran, StatusPendaftar;
import 'package:portal/halaman/bimbel/konsultasi/halaman_konsultasi.dart';
import 'package:portal/halaman/bimbel/konsultasi/kartu_alumni.dart';
import 'package:portal/konfigurasi.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/tautan_wa.dart';

import '../bantu/bantu_telusur.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bersama/bantu_bersama.dart';

/// Repo yang mencatat berapa kali direktori alumni dibaca.
class _Repo extends RepoPengintai {
  int alumniDibaca = 0;

  @override
  Stream<List<Alumni>> pantauAlumni() {
    alumniDibaca++;
    return super.pantauAlumni();
  }
}

Alumni _orang(
  String id,
  String nama, {
  required String kampus,
  required String fakultas,
  required String jurusan,
  String prodi = '',
  String label = '',
  bool konselor = false,
  String noWa = '081234567890',
  String email = '',
  String instagram = '',
  String tiktok = '',
  String? fotoUrl,
}) => Alumni(
  id: id,
  isi: IsiAlumni(
    nama: nama,
    kampus: kampus,
    fakultas: fakultas,
    jurusan: jurusan,
    prodi: prodi,
    noWa: noWa,
    email: email,
    instagram: instagram,
    tiktok: tiktok,
    label: label,
    konselor: konselor,
  ),
  fotoPath: fotoUrl == null ? null : 'alumni/$id/foto.jpg',
  fotoUrl: fotoUrl,
);

const _ugm = 'Universitas Gadjah Mada';
const _ui = 'Universitas Indonesia';
const _itb = 'Institut Teknologi Bandung';

/// Dua konselor dan tiga alumni di tiga kampus. Dimas bernomor tidak sah. Eka juga punya email, Instagram, dan TikTok (A-180).
List<Alumni> _direktori() => [
  _orang('k1', 'Rina Kartika', kampus: _ugm, fakultas: 'Fakultas Teknik', jurusan: 'Teknik Sipil', label: 'Konselor angkatan 2023', konselor: true),
  _orang('k2', 'Bayu Pratama', kampus: _ui, fakultas: 'Fakultas Kedokteran', jurusan: 'Kedokteran', prodi: 'Pendidikan Dokter', konselor: true, noWa: '082211112222'),
  _orang('a1', 'Citra Lestari', kampus: _ugm, fakultas: 'Fakultas Kedokteran', jurusan: 'Kedokteran', label: 'Alumni Bimbel Ayo Kuliah 2024', noWa: '+62 856-7777-8888'),
  _orang('a2', 'Dimas Saputra', kampus: _ui, fakultas: 'Fakultas Ilmu Komputer', jurusan: 'Ilmu Komputer', prodi: 'Sistem Informasi', noWa: '12345'),
  _orang('a3', 'Eka Wulandari', kampus: _itb, fakultas: 'Sekolah Teknik Sipil dan Lingkungan', jurusan: 'Teknik Sipil', noWa: '081299990000', email: 'eka@contoh.id', instagram: 'eka.w', tiktok: 'ekaw'),
];

Future<Lingkungan> _pasang(
  WidgetTester tester, {
  Keanggotaan? anggota,
  bool tanpaAnggota = false,
  bool admin = false,
  ProgramBimbel? program,
  List<Alumni>? alumni,
  bool isiAlumni = true,
  _Repo? repo,
  double lebar = 390,
  double tinggi = 2400,
  double skala = 1.0,
  bool tunggu = true,
  List<ProgramBimbel> programTerbit = const [],
  List<Pendaftar> pendaftaranKabar = const [],
}) => pasangHalaman(
  tester,
  const HalamanKonsultasi(),
  anggota: tanpaAnggota || admin ? null : (anggota ?? anggotaUji(PeranProgram.peserta)),
  admin: admin,
  program: program ?? programUji(konsultasi: true),
  repoLain: repo,
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
  tunggu: tunggu,
  pendaftaranKabar: pendaftaranKabar,
  siapkan: (r) {
    r.isiProgramTerbit(programTerbit);
    if (isiAlumni) r.isiAlumni(alumni ?? _direktori());
  },
);

const _idSeminar = 'seminar-1';

/// Seminar terbit (A-179) dengan atau tanpa Konsultasi Jurusan.
ProgramBimbel _seminar({bool konsultasi = true, String id = _idSeminar, String judul = 'Seminar Ayo Kuliah'}) =>
    ProgramBimbel(id: id, jenis: JenisProgram.seminar, judul: judul, status: StatusProgram.terbit, konsultasi: konsultasi, dibuat: DateTime.utc(2026, 12, 1));

/// Pendaftaran seminar milik peserta contoh.
Pendaftar _daftarSeminar({StatusPendaftar status = StatusPendaftar.diterima, String programId = _idSeminar}) => Pendaftar(
  uid: uidPesertaContoh,
  programId: programId,
  email: 'rani@contoh.id',
  status: status,
  data: const Pengguna(uid: uidPesertaContoh, nama: 'Rani Contoh', email: 'rani@contoh.id', peran: Peran.siswa),
);

/// Kartu bagian yang judulnya diawali [awalan] ("Konselor jurusan (" atau "Alumni (").
Finder _bagian(String awalan) => find.ancestor(of: find.textContaining(awalan), matching: find.byType(DecoratedSliver));

/// Kotak bagian [awalan] yang terlihat di layar.
Rect _kotakBagian(WidgetTester tester, String awalan) {
  final sliver = tester.renderObject<RenderSliver>(_bagian(awalan));
  return MatrixUtils.transformRect(sliver.getTransformTo(null), sliver.paintBounds);
}

/// Kartu alumni yang memuat nama [nama].
Finder _kartu(String nama) => find.ancestor(of: find.text(nama), matching: find.byType(KartuAlumni));

Finder _dropdown(String label) => find.descendant(of: find.widgetWithText(DropdownButtonFormField<String>, label), matching: find.byType(DropdownButton<String>));

List<String> _opsi(WidgetTester tester, String label) => [for (final i in tester.widget<DropdownButton<String>>(_dropdown(label)).items!) i.value!];

String? _nilai(WidgetTester tester, String label) => tester.widget<DropdownButton<String>>(_dropdown(label)).value;

Future<void> _pilih(WidgetTester tester, String label, String teks) async {
  await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, label));
  await tester.pumpAndSettle();
  await tester.tap(find.text(teks).last);
  await tester.pumpAndSettle();
}

Future<void> _cari(WidgetTester tester, String kueri) async {
  await tester.enterText(find.byType(TextField), kueri);
  await tester.pumpAndSettle();
}

const _semuaNama = ['Rina Kartika', 'Bayu Pratama', 'Citra Lestari', 'Dimas Saputra', 'Eka Wulandari'];

void _hanya(List<String> nama) {
  for (final n in _semuaNama) {
    expect(find.text(n), nama.contains(n) ? findsOneWidget : findsNothing, reason: n);
  }
}

void main() {
  setUpAll(siapkanLokal);

  group('dua bagian', () {
    testWidgets('konselor di atas, alumni di bawah, konselor tidak diulang, dengan jumlah', (tester) async {
      await _pasang(tester);
      expect(find.text('Konsultasi Jurusan'), findsOneWidget);
      expect(find.text('Tanya langsung ke kakak alumni tentang kampus dan jurusan incaranmu.'), findsOneWidget);
      expect(find.text('Konselor jurusan (2)'), findsOneWidget);
      expect(find.text('Alumni (3)'), findsOneWidget);
      final konselor = _bagian('Konselor jurusan (');
      final alumni = _bagian('Alumni (');
      for (final n in ['Rina Kartika', 'Bayu Pratama']) {
        expect(find.descendant(of: konselor, matching: find.text(n)), findsOneWidget, reason: n);
        expect(find.descendant(of: alumni, matching: find.text(n)), findsNothing, reason: n);
      }
      for (final n in ['Citra Lestari', 'Dimas Saputra', 'Eka Wulandari']) {
        expect(find.descendant(of: alumni, matching: find.text(n)), findsOneWidget, reason: n);
        expect(find.descendant(of: konselor, matching: find.text(n)), findsNothing, reason: n);
      }
      _hanya(_semuaNama);
      expect(_kotakBagian(tester, 'Konselor jurusan (').bottom, lessThan(_kotakBagian(tester, 'Alumni (').top));
      // Label "Konselor jurusan" hanya di kartu konselor.
      expect(find.text('Konselor jurusan'), findsNWidgets(2));
      expect(find.descendant(of: _kartu('Citra Lestari'), matching: find.text('Konselor jurusan')), findsNothing);
    });

    testWidgets('kartu: label bebas, Jurusan · Prodi, Fakultas, Kampus; nomor WhatsApp tidak tampil', (tester) async {
      await _pasang(tester);
      expect(find.descendant(of: _kartu('Rina Kartika'), matching: find.text('Konselor angkatan 2023')), findsOneWidget);
      expect(find.descendant(of: _kartu('Rina Kartika'), matching: find.text('Teknik Sipil')), findsOneWidget);
      expect(find.descendant(of: _kartu('Rina Kartika'), matching: find.text('Fakultas Teknik, $_ugm')), findsOneWidget);
      expect(find.descendant(of: _kartu('Bayu Pratama'), matching: find.text('Kedokteran · Pendidikan Dokter')), findsOneWidget);
      expect(find.descendant(of: _kartu('Citra Lestari'), matching: find.text('Alumni Bimbel Ayo Kuliah 2024')), findsOneWidget);
      expect(find.text('Ilmu Komputer · Sistem Informasi'), findsOneWidget);
      expect(find.text('Sekolah Teknik Sipil dan Lingkungan, $_itb'), findsOneWidget);
      for (final nomor in ['0812', '62812', '0822', '856', '12345', '0812 9999']) {
        expect(find.textContaining(nomor), findsNothing, reason: nomor);
      }
    });

    testWidgets('bagian yang kosong setelah disaring disembunyikan bila bagian lain berisi', (tester) async {
      await _pasang(tester);
      await _cari(tester, 'bandung');
      expect(find.textContaining('Konselor jurusan ('), findsNothing);
      expect(find.text('Alumni (1)'), findsOneWidget);
      _hanya(['Eka Wulandari']);

      await _cari(tester, 'pratama');
      expect(find.text('Konselor jurusan (1)'), findsOneWidget);
      expect(find.textContaining('Alumni ('), findsNothing);
      _hanya(['Bayu Pratama']);
    });

    testWidgets('hanya alumni tanpa konselor: bagian konselor tidak tampil', (tester) async {
      await _pasang(tester, alumni: [for (final a in _direktori()) if (!a.konselor) a]);
      expect(find.textContaining('Konselor jurusan'), findsNothing);
      expect(find.text('Alumni (3)'), findsOneWidget);
    });
  });

  group('pencarian dan saringan', () {
    testWidgets('pencarian mencocokkan nama, kampus, fakultas, jurusan, prodi, dan label', (tester) async {
      await _pasang(tester);
      await _cari(tester, 'kedokteran');
      expect(find.text('Konselor jurusan (1)'), findsOneWidget);
      expect(find.text('Alumni (1)'), findsOneWidget);
      _hanya(['Bayu Pratama', 'Citra Lestari']);

      await _cari(tester, 'sistem informasi');
      _hanya(['Dimas Saputra']);

      await _cari(tester, 'ayo kuliah');
      _hanya(['Citra Lestari']);

      // Tombol hapus pencarian mengembalikan semuanya.
      await tester.tap(find.byTooltip('Hapus pencarian'));
      await tester.pumpAndSettle();
      _hanya(_semuaNama);
    });

    testWidgets('tidak ada yang cocok: KosongFilter, lalu Hapus filter mengosongkan pencarian dan saringan', (tester) async {
      await _pasang(tester);
      await _pilih(tester, 'Kampus', _ui);
      await _cari(tester, 'arsitektur');
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      expect(find.textContaining('Konselor jurusan ('), findsNothing);
      expect(find.textContaining('Alumni ('), findsNothing);
      await tester.tap(find.text('Hapus filter'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada yang cocok'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      expect(_nilai(tester, 'Kampus'), '');
      expect(_nilai(tester, 'Jurusan'), '');
      _hanya(_semuaNama);
    });

    testWidgets('pilihan kampus dan jurusan; jurusan dipersempit ke kampus terpilih', (tester) async {
      await _pasang(tester);
      expect(_opsi(tester, 'Kampus'), ['', _itb, _ugm, _ui]);
      expect(_opsi(tester, 'Jurusan'), ['', 'Ilmu Komputer', 'Kedokteran', 'Teknik Sipil']);
      expect(find.text('Semua kampus'), findsWidgets);
      expect(find.text('Semua jurusan'), findsWidgets);

      await _pilih(tester, 'Kampus', _ui);
      expect(_opsi(tester, 'Jurusan'), ['', 'Ilmu Komputer', 'Kedokteran']);
      _hanya(['Bayu Pratama', 'Dimas Saputra']);

      await _pilih(tester, 'Jurusan', 'Kedokteran');
      _hanya(['Bayu Pratama']);
      expect(find.text('Konselor jurusan (1)'), findsOneWidget);
      expect(find.textContaining('Alumni ('), findsNothing);
    });

    testWidgets('ganti kampus: jurusan yang tidak ada di kampus baru dikosongkan, yang ada dipertahankan', (tester) async {
      await _pasang(tester);
      await _pilih(tester, 'Kampus', _ui);
      await _pilih(tester, 'Jurusan', 'Kedokteran');
      expect(_nilai(tester, 'Jurusan'), 'Kedokteran');

      // ITB tidak punya Kedokteran: jurusan kembali ke semua.
      await _pilih(tester, 'Kampus', _itb);
      expect(_nilai(tester, 'Jurusan'), '');
      expect(_opsi(tester, 'Jurusan'), ['', 'Teknik Sipil']);
      _hanya(['Eka Wulandari']);

      // Teknik Sipil ada di UGM dan ITB: tetap terpilih saat kampus berganti.
      await _pilih(tester, 'Jurusan', 'Teknik Sipil');
      await _pilih(tester, 'Kampus', _ugm);
      expect(_nilai(tester, 'Jurusan'), 'Teknik Sipil');
      _hanya(['Rina Kartika']);

      // Kembali ke semua kampus: jurusan tetap, kedua kampus Teknik Sipil tampil.
      await _pilih(tester, 'Kampus', 'Semua kampus');
      expect(_nilai(tester, 'Jurusan'), 'Teknik Sipil');
      _hanya(['Rina Kartika', 'Eka Wulandari']);
    });
  });

  group('kolom cari (A-204)', () {
    testWidgets('namanya tetap terbaca sesudah terisi', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester);
      final kolom = find.byType(TextField);
      expect(namaKolomTerbaca(tester, kolom), 'Cari nama, kampus, jurusan');
      await _cari(tester, 'teknik sipil');
      expect(namaKolomTerbaca(tester, kolom), 'Cari nama, kampus, jurusan');
      semantik.dispose();
    });

    testWidgets('singkatan kampus menemukan alumninya', (tester) async {
      await _pasang(tester);
      await _cari(tester, 'ITB');
      _hanya(['Eka Wulandari']);
    });
  });

  group('daftar panjang (A-204)', () {
    List<Alumni> banyak(int n) => [
      for (var i = 1; i <= n; i++)
        _orang(
          'x${'$i'.padLeft(3, '0')}',
          'Orang ${'$i'.padLeft(3, '0')}',
          kampus: _ugm,
          fakultas: 'Fakultas Teknik',
          jurusan: 'Teknik Sipil',
          konselor: i <= 5,
          fotoUrl: '${Konfigurasi.urlWebsite}/alumni/$i.jpg',
        ),
    ];

    testWidgets('hanya kartu di dekat layar yang dibangun, dan semuanya sampai saat digulir', (tester) async {
      for (final (lebar, tinggi) in [(390.0, 800.0), (1280.0, 800.0)]) {
        await _pasang(tester, alumni: banyak(60), lebar: lebar, tinggi: tinggi);
        expect(find.text('Konselor jurusan (5)'), findsOneWidget);
        var terbanyak = 0;
        void hitung() {
          final n = find.byType(KartuAlumni).evaluate().length;
          if (n > terbanyak) terbanyak = n;
        }

        final h = await telusuriSemua(tester, tiapLangkah: hitung);
        expect(h.teks, containsAll([for (final a in banyak(60)) a.nama, 'Alumni (55)']));
        expect(terbanyak, lessThan(30), reason: '$lebar');
      }
    });

    testWidgets('foto didekode sebesar avatarnya, bukan sebesar berkasnya', (tester) async {
      await _pasang(tester, alumni: banyak(1));
      tester.view
        ..devicePixelRatio = 3
        ..physicalSize = const Size(390 * 3, 2400 * 3);
      await tester.pumpAndSettle();
      final gambar = tester.widget<Image>(find.byType(Image)).image;
      expect(gambar, isA<ResizeImage>().having((g) => g.width, 'width', 56 * 3).having((g) => g.height, 'height', 56 * 3));
    });
  });

  group('kontak lain (A-180)', () {
    testWidgets('email, Instagram, dan TikTok tampil hanya bila terisi dan membuka tautannya', (tester) async {
      final ling = await _pasang(tester);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Instagram'), findsOneWidget);
      expect(find.text('TikTok'), findsOneWidget);
      expect(find.descendant(of: _kartu('Rina Kartika'), matching: find.text('Instagram')), findsNothing);
      await tester.ensureVisible(find.descendant(of: _kartu('Eka Wulandari'), matching: find.text('Instagram')));
      await tester.tap(find.descendant(of: _kartu('Eka Wulandari'), matching: find.text('Instagram')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: _kartu('Eka Wulandari'), matching: find.text('TikTok')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: _kartu('Eka Wulandari'), matching: find.text('Email')));
      await tester.pumpAndSettle();
      expect(ling.dibuka[0], 'https://www.instagram.com/eka.w/');
      expect(ling.dibuka[1], 'https://www.tiktok.com/@ekaw');
      expect(ling.dibuka[2], startsWith('mailto:eka@contoh.id?subject=Konsultasi%20Jurusan&body=Halo%20Kak%20Eka'));
    });
  });

  group('Chat WhatsApp', () {
    testWidgets('pembaca layar: tiap tombol kontak menyebut orangnya (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, lebar: 1280);
      periksaNamaTombol([
        for (final nama in ['Rina Kartika', 'Bayu Pratama', 'Citra Lestari', 'Eka Wulandari']) 'Chat WhatsApp $nama',
        for (final aplikasi in ['Email', 'Instagram', 'TikTok']) '$aplikasi Eka Wulandari',
      ]);
      semantik.dispose();
    });

    testWidgets('membuka wa.me dengan pesan pembuka yang menyebut nama, peran, program, jurusan, dan kampus', (tester) async {
      final ling = await _pasang(tester);
      await tester.tap(find.descendant(of: _kartu('Rina Kartika'), matching: find.text('Chat WhatsApp')));
      await tester.pumpAndSettle();
      expect(ling.dibuka, [
        'https://wa.me/6281234567890?text=Halo%20Kak%20Rina%2C%20saya%20Rani%2C%20peserta%20Bimbel%20UTBK%20Uji.%20'
            'Saya%20ingin%20bertanya%20tentang%20jurusan%20Teknik%20Sipil%20di%20Universitas%20Gadjah%20Mada.',
      ]);
      // Tidak ada dialog konfirmasi.
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('nomor berawalan +62 dinormalkan; pesan memakai jurusan dan kampus orang itu', (tester) async {
      final ling = await _pasang(tester);
      await tester.tap(find.descendant(of: _kartu('Citra Lestari'), matching: find.text('Chat WhatsApp')));
      await tester.pumpAndSettle();
      final pesan = pesanPembukaWa(namaAlumni: 'Citra Lestari', namaSaya: 'Rani Contoh', peran: 'peserta', judulProgram: 'Bimbel UTBK Uji', jurusan: 'Kedokteran', kampus: _ugm);
      expect(ling.dibuka, [tautanWa('085677778888', pesan: pesan).toString()]);
      expect(ling.dibuka.single, startsWith('https://wa.me/6285677778888?text='));
    });

    testWidgets('tentor memperkenalkan diri sebagai tentor', (tester) async {
      final ling = await _pasang(tester, anggota: anggotaUji(PeranProgram.tentor, uid: uidTentorContoh));
      await tester.tap(find.descendant(of: _kartu('Bayu Pratama'), matching: find.text('Chat WhatsApp')));
      await tester.pumpAndSettle();
      expect(Uri.parse(ling.dibuka.single).queryParameters['text'],
          'Halo Kak Bayu, saya Rani, tentor Bimbel UTBK Uji. Saya ingin bertanya tentang jurusan Kedokteran di Universitas Indonesia.');
    });

    testWidgets('nomor tidak sah: tombol tidak ada, diganti keterangan', (tester) async {
      await _pasang(tester);
      expect(find.descendant(of: _kartu('Dimas Saputra'), matching: find.text('Chat WhatsApp')), findsNothing);
      expect(find.descendant(of: _kartu('Dimas Saputra'), matching: find.text('Kontak belum tersedia.')), findsOneWidget);
      expect(find.text('Chat WhatsApp'), findsNWidgets(4));
    });

    testWidgets('tombol punya tooltip dan sasaran sentuh minimal 48 dp', (tester) async {
      await _pasang(tester);
      expect(find.byTooltip('Buka WhatsApp untuk chat dengan Kak Rina'), findsOneWidget);
      for (final e in find.ancestor(of: find.text('Chat WhatsApp'), matching: find.bySubtype<ButtonStyleButton>()).evaluate()) {
        final ukuran = tester.getSize(find.byWidget(e.widget));
        expect(ukuran.height, greaterThanOrEqualTo(47.9));
      }
    });
  });

  group('foto', () {
    testWidgets('tanpa foto atau foto dari luar bucket proyek: inisial, tanpa gambar jaringan', (tester) async {
      await _pasang(tester, alumni: [
        _orang('k1', 'Rina Kartika', kampus: _ugm, fakultas: 'Fakultas Teknik', jurusan: 'Teknik Sipil', konselor: true, fotoUrl: 'https://pelacak.contoh.id/f.jpg'),
        _orang('a1', 'citra', kampus: _ugm, fakultas: 'Fakultas Kedokteran', jurusan: 'Kedokteran'),
      ]);
      expect(find.byType(Image), findsNothing);
      expect(find.text('RK'), findsOneWidget);
      expect(find.text('C'), findsOneWidget);
    });

    testWidgets('foto dari tempat sendiri dimuat; bila gagal dimuat tampil inisial', (tester) async {
      // Situs portal sendiri termasuk tempat tepercaya (KebijakanKonten.gambarTepercaya), juga di tes tanpa bucket.
      await _pasang(tester, alumni: [
        _orang('k1', 'Rina Kartika', kampus: _ugm, fakultas: 'Fakultas Teknik', jurusan: 'Teknik Sipil', konselor: true, fotoUrl: '${Konfigurasi.urlWebsite}/alumni/k1.jpg'),
      ]);
      expect(find.byType(Image), findsOneWidget);
      // Jaringan di tes selalu gagal (HTTP 400): pembangun galat menampilkan inisial.
      await tester.pumpAndSettle();
      expect(find.text('RK'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('URL foto tanpa jalur Storage dianggap tanpa foto', (tester) async {
      await _pasang(tester, alumni: [
        Alumni(
          id: 'k1',
          isi: const IsiAlumni(nama: 'Rina Kartika', kampus: _ugm, jurusan: 'Teknik Sipil', noWa: '081234567890'),
          fotoUrl: '${Konfigurasi.urlWebsite}/alumni/k1.jpg',
        ),
      ]);
      expect(find.byType(Image), findsNothing);
      expect(find.text('RK'), findsOneWidget);
    });
  });

  group('keadaan data', () {
    testWidgets('direktori kosong', (tester) async {
      await _pasang(tester, alumni: const []);
      expect(find.text('Daftar alumni belum diisi panitia'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(KartuAlumni), findsNothing);
    });

    testWidgets('memuat', (tester) async {
      await _pasang(tester, isiAlumni: false, tunggu: false);
      // Keanggotaan dan program datang dulu (beberapa bingkai); direktori tidak pernah datang.
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Memuat daftar alumni'), findsOneWidget);
    });

    testWidgets('galat izin: pesan Indonesia, lalu Coba lagi membaca ulang', (tester) async {
      final repo = _Repo()..gagal(KunciRepo.alumni, const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await _pasang(tester, repo: repo, isiAlumni: false);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      repo.isiAlumni(_direktori());
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsNothing);
      expect(find.text('Konselor jurusan (2)'), findsOneWidget);
    });
  });

  group('gerbang', () {
    testWidgets('anggota yang masih menunggu: penjelasan, direktori tidak dibaca', (tester) async {
      final repo = _Repo();
      final ling = await _pasang(tester, repo: repo, anggota: anggotaUji(PeranProgram.peserta, diterima: false));
      expect(find.text('Konsultasi Jurusan belum bisa dibuka'), findsOneWidget);
      expect(find.byType(KartuAlumni), findsNothing);
      expect(repo.alumniDibaca, 0);
      await tester.tap(find.text('Kembali ke beranda'));
      await tester.pumpAndSettle();
      expect(ling.lokasi, '/beranda');
    });

    testWidgets('fitur belum dibuka untuk program: penjelasan, direktori tidak dibaca', (tester) async {
      final repo = _Repo();
      await _pasang(tester, repo: repo, program: programUji());
      expect(find.text('Konsultasi Jurusan belum dibuka untuk program ini'), findsOneWidget);
      expect(find.textContaining('Panitia belum membuka'), findsOneWidget);
      expect(find.byType(KartuAlumni), findsNothing);
      expect(repo.alumniDibaca, 0);
    });

    testWidgets('fitur ditutup sesudah programnya selesai: tidak disuruh mengecek lagi nanti (A-203)', (tester) async {
      final repo = _Repo();
      await _pasang(tester, repo: repo, program: programUji(status: StatusProgram.selesai));
      expect(find.text('Konsultasi Jurusan sudah ditutup'), findsOneWidget);
      expect(find.text('Program ini sudah selesai, dan halaman ini tidak dibuka lagi untuk anggotanya.'), findsOneWidget);
      expect(find.textContaining('Cek lagi nanti'), findsNothing);
      expect(repo.alumniDibaca, 0);
    });

    testWidgets('seminar diterima tanpa keanggotaan: penunjuk ditulis dulu, lalu direktori dan pesan pembuka seminar', (tester) async {
      final repo = _Repo();
      final ling = await _pasang(tester, repo: repo, tanpaAnggota: true, programTerbit: [_seminar()], pendaftaranKabar: [_daftarSeminar()]);
      expect(repo.tunjukKonsultasiDitulis, [(uid: uidPesertaContoh, programId: _idSeminar)]);
      expect(find.text('Konselor jurusan (2)'), findsOneWidget);
      expect(find.text('Alumni (3)'), findsOneWidget);
      await tester.tap(find.descendant(of: _kartu('Rina Kartika'), matching: find.text('Chat WhatsApp')));
      await tester.pumpAndSettle();
      expect(Uri.parse(ling.dibuka.single).queryParameters['text'], startsWith('Halo Kak Rina, saya Rani, peserta Seminar Ayo Kuliah.'));
    });

    testWidgets('seminar diterima: seminar terbaru yang membuka Konsultasi Jurusan yang ditunjuk', (tester) async {
      final repo = _Repo();
      final lama = ProgramBimbel(id: 'seminar-lama', jenis: JenisProgram.seminar, judul: 'Seminar Lama', status: StatusProgram.selesai, konsultasi: true, dibuat: DateTime.utc(2025, 12, 1));
      final tutup = ProgramBimbel(id: 'seminar-tutup', jenis: JenisProgram.seminar, judul: 'Seminar Tutup', status: StatusProgram.terbit, dibuat: DateTime.utc(2027, 1, 1));
      await _pasang(
        tester,
        repo: repo,
        tanpaAnggota: true,
        programTerbit: [lama, _seminar(), tutup],
        pendaftaranKabar: [_daftarSeminar(programId: 'seminar-lama'), _daftarSeminar(), _daftarSeminar(programId: 'seminar-tutup')],
      );
      expect(repo.tunjukKonsultasiDitulis, [(uid: uidPesertaContoh, programId: _idSeminar)]);
      expect(find.text('Konselor jurusan (2)'), findsOneWidget);
    });

    for (final (nama, seminar, daftar) in [
      ('menunggu di seminar yang belum membuka Konsultasi Jurusan', _seminar(konsultasi: false), _daftarSeminar(status: StatusPendaftar.menunggu)),
      ('pendaftaran seminar ditolak', _seminar(), _daftarSeminar(status: StatusPendaftar.ditolak)),
      ('seminar belum membuka Konsultasi Jurusan', _seminar(konsultasi: false), _daftarSeminar()),
      ('mendaftar di seminar lain', _seminar(), _daftarSeminar(programId: 'seminar-lain')),
    ]) {
      testWidgets('$nama: Belum terdaftar, tanpa penunjuk dan tanpa membaca direktori', (tester) async {
        final repo = _Repo();
        await _pasang(tester, repo: repo, tanpaAnggota: true, programTerbit: [seminar], pendaftaranKabar: [daftar]);
        expect(find.text('Belum terdaftar'), findsOneWidget);
        expect(repo.tunjukKonsultasiDitulis, isEmpty);
        expect(repo.alumniDibaca, 0);
      });
    }

    testWidgets('pendaftaran seminar masih menunggu: disebut menunggu di seminar mana, dengan jalan ke halamannya (A-200)', (tester) async {
      final repo = _Repo();
      final ling = await _pasang(tester, repo: repo, tanpaAnggota: true, programTerbit: [_seminar()], pendaftaranKabar: [_daftarSeminar(status: StatusPendaftar.menunggu)]);
      expect(find.text('Konsultasi Jurusan belum bisa dibuka'), findsOneWidget);
      expect(find.text('Pendaftaranmu di Seminar Ayo Kuliah masih ditinjau panitia. Halaman ini terbuka setelah kamu diterima.'), findsOneWidget);
      expect(find.text('Belum terdaftar'), findsNothing);
      expect(repo.tunjukKonsultasiDitulis, isEmpty);
      expect(repo.alumniDibaca, 0);
      await tester.tap(find.text('Lihat seminar'));
      await tester.pumpAndSettle();
      expect(ling.router.state.uri.path, '/program/$_idSeminar');
    });

    testWidgets('anggota bimbel yang menunggu tetapi diterima di seminar yang membukanya: direktori lewat seminar', (tester) async {
      final repo = _Repo();
      await _pasang(
        tester,
        repo: repo,
        anggota: anggotaUji(PeranProgram.peserta, diterima: false),
        programTerbit: [_seminar()],
        pendaftaranKabar: [_daftarSeminar()],
      );
      expect(repo.tunjukKonsultasiDitulis, [(uid: uidPesertaContoh, programId: _idSeminar)]);
      expect(find.text('Konselor jurusan (2)'), findsOneWidget);
    });

    testWidgets('penunjuk gagal ditulis: pesan galat tanpa membaca direktori, lalu Coba lagi', (tester) async {
      final repo = _Repo()..galatTulis = const GalatBimbel(kode: 'unavailable', pesan: 'Koneksi terputus. Coba lagi.');
      await _pasang(tester, repo: repo, tanpaAnggota: true, programTerbit: [_seminar()], pendaftaranKabar: [_daftarSeminar()]);
      expect(find.text('Koneksi terputus. Coba lagi.'), findsOneWidget);
      expect(repo.alumniDibaca, 0);
      repo.galatTulis = null;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(repo.tunjukKonsultasiDitulis, [(uid: uidPesertaContoh, programId: _idSeminar)]);
      expect(find.text('Konselor jurusan (2)'), findsOneWidget);
    });

    testWidgets('bukan anggota dan bukan admin: Belum terdaftar', (tester) async {
      final repo = _Repo();
      await _pasang(tester, repo: repo, tanpaAnggota: true);
      expect(find.text('Belum terdaftar'), findsOneWidget);
      expect(repo.alumniDibaca, 0);
    });

    for (final peran in [PeranProgram.tentor, PeranProgram.fasilitator]) {
      testWidgets('${peran.label} diterima melihat direktori', (tester) async {
        await _pasang(tester, anggota: anggotaUji(peran, uid: peran == PeranProgram.tentor ? uidTentorContoh : uidFasilitatorContoh));
        expect(find.text('Konselor jurusan (2)'), findsOneWidget);
        expect(find.text('Alumni (3)'), findsOneWidget);
      });
    }

    testWidgets('admin tanpa keanggotaan: memilih program, melihat direktori, dan memperkenalkan diri sebagai panitia', (tester) async {
      final ling = await _pasang(tester, admin: true);
      expect(find.text('Program yang dilihat (admin)'), findsOneWidget);
      expect(find.text('Konselor jurusan (2)'), findsOneWidget);
      await tester.tap(find.descendant(of: _kartu('Rina Kartika'), matching: find.text('Chat WhatsApp')));
      await tester.pumpAndSettle();
      expect(Uri.parse(ling.dibuka.single).queryParameters['text'], startsWith('Halo Kak Rina, saya Rani, panitia Bimbel UTBK Uji.'));
    });

    testWidgets('admin pada program yang belum membuka fitur: petunjuk ke pengaturan program', (tester) async {
      await _pasang(tester, admin: true, program: programUji());
      expect(find.text('Konsultasi Jurusan belum dibuka untuk program ini'), findsOneWidget);
      expect(find.textContaining('pengaturan program'), findsOneWidget);
    });
  });

  group('kisi menurut lebar', () {
    for (final (lebar, kolom) in [(390.0, 1), (768.0, 2), (1280.0, 3)]) {
      testWidgets('$lebar dp: $kolom kolom', (tester) async {
        await _pasang(tester, lebar: lebar);
        final atas = [for (final n in ['Citra Lestari', 'Dimas Saputra', 'Eka Wulandari']) tester.getTopLeft(_kartu(n))];
        final sebaris = [for (final p in atas) if ((p.dy - atas.first.dy).abs() < 0.5) p].length;
        expect(sebaris, kolom);
      });
    }

    testWidgets('kartu bagian selebar kolom cari, berjarak sama, dan isinya berjarak dari tepinya', (tester) async {
      for (final (lebar, isi) in [(390.0, 16.0), (768.0, 20.0), (1280.0, 20.0)]) {
        await _pasang(tester, lebar: lebar);
        final cari = tester.getRect(find.byType(TextField));
        final konselor = _kotakBagian(tester, 'Konselor jurusan (');
        final alumni = _kotakBagian(tester, 'Alumni (');
        for (final k in [konselor, alumni]) {
          expect((k.left, k.right), (cari.left, cari.right), reason: '$lebar');
        }
        expect(alumni.top - konselor.bottom, 16);
        final pertama = tester.getRect(_kartu('Citra Lestari'));
        final terakhir = tester.getRect(_kartu('Eka Wulandari'));
        expect(pertama.left - alumni.left, isi, reason: '$lebar');
        expect(alumni.bottom - terakhir.bottom, isi, reason: '$lebar');
      }
    });

    testWidgets('pemilih program admin sejajar dengan isi halaman (A-204)', (tester) async {
      for (final lebar in [390.0, 768.0, 1440.0]) {
        await _pasang(tester, admin: true, lebar: lebar, tinggi: 900);
        final pemilih = tester.getTopLeft(find.widgetWithText(DropdownButtonFormField<String>, 'Program yang dilihat (admin)'));
        expect(pemilih.dx, tester.getTopLeft(find.byType(TextField)).dx, reason: '$lebar');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('kartu satu baris sama tinggi', (tester) async {
      await _pasang(tester, lebar: 1280);
      expect(tester.getSize(_kartu('Citra Lestari')).height, tester.getSize(_kartu('Dimas Saputra')).height);
    });
  });

  group('tanpa overflow', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('$lebar x $tinggi, skala teks $skala', (tester) async {
          await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(['Konsultasi Jurusan', 'Konselor jurusan (2)', 'Alumni (3)', ..._semuaNama, 'Chat WhatsApp', 'Kontak belum tersedia.']));

          await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala, anggota: anggotaUji(PeranProgram.peserta, diterima: false));
          final g = await telusuriSemua(tester);
          expect(g.teks, containsAll(['Konsultasi Jurusan belum bisa dibuka', 'Kembali ke beranda']));

          await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          await _cari(tester, 'tidak ada yang begini');
          final k = await telusuriSemua(tester);
          expect(k.teks, containsAll(['Tidak ada yang cocok', 'Hapus filter']));
        });
      }
    }
  });
}
