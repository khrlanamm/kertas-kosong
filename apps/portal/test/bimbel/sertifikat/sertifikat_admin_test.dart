import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/model_sertifikat.dart';
import 'package:portal/data/bimbel/providers_sertifikat.dart' show daftarSertifikatProvider;
import 'package:portal/data/model.dart' show Pengguna, Peran;
import 'package:portal/data/providers.dart' show semuaPenggunaProvider;
import 'package:portal/halaman/bimbel/admin/kabar/hasil_kabar.dart' show pengunduhByteProvider;
import 'package:portal/halaman/bimbel/admin/langkah_sertifikat.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/providers_pendaftar.dart' show unduhTeksProvider;
import 'package:portal/halaman/bimbel/admin/sertifikat/daftar_sertifikat.dart' show akunTersambungProvider;
import 'package:portal/halaman/bimbel/admin/sertifikat/tambahan_sertifikat.dart' show pesanSetujuTampil, saringAkun;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/util/bimbel/sertifikat.dart';
import 'package:portal/util/waktu.dart' show formatTanggal;
import 'package:portal/widget/umum.dart' show LabelKolom;

import '../admin/bantu_langkah.dart';
import '../bantu/bantu_seminar.dart' show pendaftarSeminar;
import '../bantu/bantu_telusur.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

// Langkah Sertifikat di editor program: pengaturan (templat dan sakelar, juga untuk program selesai), calon dengan Minimal
// hadir, nomor dari templat, Siapkan bertahap, daftar sertifikat (CSV, QR ZIP, tempel tautan, ubah, cabut).

final Map<String, Object?> _calonBimbel = {
  'jenis': 'bimbel',
  'terpotong': false,
  'calon': [
    {'uid': 'p1', 'nama': 'Ani Lestari', 'peran': 'peserta', 'kelas': 'A', 'hadir': 12, 'layak': true, 'sertifikatKode': null},
    {'uid': 'p2', 'nama': 'Budi Hartono', 'peran': 'peserta', 'kelas': 'A', 'hadir': 5, 'layak': true, 'sertifikatKode': null},
    {'uid': 'p3', 'nama': 'Citra Dewi', 'peran': 'peserta', 'kelas': 'B', 'hadir': 11, 'layak': true, 'sertifikatKode': '7K3M9QX2HC5V'},
    {'uid': 't1', 'nama': 'Dodi Saputra', 'peran': 'tentor', 'kelas': null, 'hadir': null, 'layak': true, 'sertifikatKode': null},
  ],
};

final Map<String, Object?> _calonSeminar = {
  'jenis': 'seminar',
  'terpotong': false,
  'calon': [
    {'uid': 's1', 'nama': 'Eka Putri', 'peran': 'peserta', 'kelas': null, 'hadir': 1, 'layak': true, 'sertifikatKode': null},
    {'uid': 's2', 'nama': 'Fajar Nugroho', 'peran': 'peserta', 'kelas': null, 'hadir': 0, 'layak': false, 'sertifikatKode': null},
  ],
};

Map<String, Object?> _sert(String kode, String nomor, String nama, {String? url, bool dicabut = false, bool survei = false}) => {
  'kode': kode,
  'uid': 'u-$kode',
  'nama': nama,
  'nomor': nomor,
  'peran': 'peserta',
  'kelas': 'A',
  'peranLabel': 'Peserta',
  'keterangan': '',
  'periode': '1 Februari 2027 sampai 30 April 2027',
  'terbit': '2027-05-03',
  'status': dicabut ? 'dicabut' : 'aktif',
  'alasanCabut': dicabut ? 'Nama tertulis salah.' : null,
  'dicabutMs': dicabut ? 1809568800000 : null,
  'url': url,
  'syaratTerpenuhi': survei,
  'dibuatMs': 1809396000000,
};

final Map<String, Object?> _daftar = {
  'terpotong': false,
  'sertifikat': [
    _sert('7K3M9QX2HC5V', '001/KK/2027', 'Citra Dewi', url: 'https://drive.google.com/file/d/A/view', survei: true),
    _sert('0A1B2C3D4E5F', '002/KK/2027', 'Gita Sari'),
    _sert('Z9Y8X7W6V5T4', '003/KK/2027', 'Hadi Wijaya', dicabut: true),
  ],
};

ProgramBimbel _program({String status = 'terbit', bool seminar = false, Map<String, Object?>? sertifikat}) =>
    programUbah(nama: seminar ? 'seminar lama dengan kuota besar' : null, id: idProgramContoh, timpa: {'status': status, 'sertifikat': sertifikat});

FakeFungsiBimbel _fungsi({Map<String, Object?>? calon, Map<String, Object?>? daftar}) => FakeFungsiBimbel()
  ..atur(Kontrak.callableKelolaKabar, calon ?? _calonBimbel, aksi: Kontrak.aksiKelolaKabarSertifikatCalon)
  ..atur(Kontrak.callableKelolaKabar, daftar ?? _daftar, aksi: Kontrak.aksiKelolaKabarSertifikatDaftar);

typedef _Hasil = ({PerekamSimpan perekam, List<(String, String)> teks, List<(String, Uint8List)> byte});

/// Tombol pensil di pratinjau nomor; namanya memuat orang dan nomornya.
final _ubahBaris = RegExp('^Ubah baris ');

const _akunTamu = Pengguna(uid: 'uid-tamu', nama: 'Rahmat Hidayat', email: 'rahmat@contoh.id', peran: Peran.siswa);
const _akunLain = Pengguna(uid: 'uid-lain', nama: 'Sinta Ayu', email: 'sinta@contoh.id', peran: Peran.siswa);

/// Sertifikat tambahan di daftar admin (A-156): tanpa peran pendaftaran, [uid] null bila tidak tersambung.
Map<String, Object?> _tambahan(String kode, String nomor, String nama, {String? uid, String peranLabel = 'Pemateri'}) => {
  ..._sert(kode, nomor, nama),
  'uid': uid,
  'peran': null,
  'kelas': null,
  'peranLabel': peranLabel,
  'tambahan': true,
};

Future<_Hasil> _pasang(
  WidgetTester tester,
  ProgramBimbel p, {
  FakeFungsiBimbel? fungsi,
  FakeRepoBimbel? repo,
  DateTime? sekarang,
  double lebar = 1280,
  double tinggi = 1000,
  double skala = 1,
}) async {
  aturLayar(tester, lebar, tinggi);
  final perekam = PerekamSimpan();
  final teks = <(String, String)>[];
  final byte = <(String, Uint8List)>[];
  final isiRepo = repo ?? FakeRepoBimbel();
  addTearDown(isiRepo.tutup);
  final router = GoRouter(
    initialLocation: '/uji',
    routes: [GoRoute(path: '/uji', builder: (context, state) => Scaffold(body: LangkahSertifikat(konteks: perekam.konteks(p))))],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...overrideBimbel(repo: isiRepo, fungsi: fungsi ?? _fungsi(), uid: uidAdminContoh, sekarang: sekarang),
        unduhTeksProvider.overrideWithValue((nama, isi, {mime = 'text/plain'}) async => teks.add((nama, isi))),
        pengunduhByteProvider.overrideWithValue((nama, data, {mime = 'application/octet-stream'}) async => byte.add((nama, data))),
        semuaPenggunaProvider.overrideWith((ref) => Stream.value(const [_akunTamu, _akunLain])),
        akunTersambungProvider.overrideWith((ref, uid) => Stream.value({for (final a in const [_akunTamu, _akunLain]) a.uid: a}[uid])),
      ],
      child: MaterialApp.router(
        theme: temaUji,
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (perekam: perekam, teks: teks, byte: byte);
}

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.bySubtype<ButtonStyleButton>());
bool _aktif(WidgetTester tester, String teks) => tester.widget<ButtonStyleButton>(_tombol(teks).first).onPressed != null;
Finder _kolom(String label) => find.byWidgetPredicate((w) {
  if (w is! TextField) return false;
  final l = w.decoration?.label;
  return (l is LabelKolom ? l.teks : w.decoration?.labelText) == label;
});
bool _dicentang(WidgetTester tester, String uid) => tester.widget<CheckboxListTile>(find.byKey(ValueKey('calon-$uid'))).value ?? false;
bool _bisaDicentang(WidgetTester tester, String uid) => tester.widget<CheckboxListTile>(find.byKey(ValueKey('calon-$uid'))).onChanged != null;
Finder _tab(String id) => find.byKey(ValueKey('tab-sertifikat-$id'));

/// Lewati animasi tutup atau buka dialog. `pumpAndSettle` tidak pernah selesai selama penanda sibuk berputar.
Future<void> jedaDialog(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Buka tab langkah Sertifikat: pengaturan, siapkan, tambahan, atau daftar.
Future<void> _bukaTab(WidgetTester tester, String id) async {
  final daftar = find.byType(Scrollable).first;
  await tester.drag(daftar, const Offset(0, 5000));
  await tester.pumpAndSettle();
  await ketuk(tester, _tab(id));
}

/// [n] calon bimbel: peserta, kecuali setiap calon kelima seorang tentor.
Map<String, Object?> _calonBanyak(int n) => {
  'jenis': 'bimbel',
  'terpotong': false,
  'calon': [
    for (var i = 1; i <= n; i++)
      {'uid': 'c$i', 'nama': 'Calon ${i.toString().padLeft(3, '0')}', 'peran': i % 5 == 0 ? 'tentor' : 'peserta', 'kelas': i % 5 == 0 ? null : 'A', 'hadir': i % 5 == 0 ? null : 10, 'layak': true, 'sertifikatKode': null},
  ],
};

void main() {
  setUpAll(siapkanLokal);

  group('pengaturan', () {
    testWidgets('templat salah ditolak sebelum dikirim; templat sah dan sakelar disimpan lewat kunci sertifikat', (tester) async {
      final h = await _pasang(tester, _program());
      await isi(tester, _kolom('Templat nomor'), 'KK/2027');
      await ketuk(tester, find.text('Simpan'));
      expect(h.perekam.panggilan, isEmpty);
      expect(find.text(pesanTemplatNomor), findsWidgets);

      await isi(tester, _kolom('Templat nomor'), '{n}/KK/UTBK/2027');
      expect(find.text('Nomor pertama: 001/KK/UTBK/2027'), findsOneWidget);
      await ketuk(tester, find.text('Sertifikat bisa dibuka'));
      await ketuk(tester, find.text('Simpan'));
      expect(h.perekam.panggilan.single.perubahan, {
        'sertifikat': {'templatNomor': '{n}/KK/UTBK/2027', 'terbuka': true},
      });
      expect(h.perekam.perubahanBerganti, [true, false]);
    });

    testWidgets('contoh templat memakai tahun selesainya fase terakhir, atau tahun ini bila tanpa fase (A-210)', (tester) async {
      String contoh() => tester.widget<TextField>(_kolom('Templat nomor')).decoration!.hintText!;
      // Sudah 1 Januari 2028 di WIB.
      final sekarang = DateTime.utc(2027, 12, 31, 17);
      await _pasang(tester, _program(), sekarang: sekarang);
      expect(contoh(), '{n}/KK/UTBK/2027');
      final angkatan2029 = programUbah(id: idProgramContoh, timpa: {
        'fase': [
          {'no': 1, 'nama': 'Fase 1', 'mulai': '2028-12-18', 'selesai': '2029-01-14'},
        ],
      });
      await _pasang(tester, angkatan2029, sekarang: sekarang);
      expect(contoh(), '{n}/KK/UTBK/2029');
      await _pasang(tester, _program(seminar: true), fungsi: _fungsi(calon: _calonSeminar), sekarang: sekarang);
      expect(contoh(), '{n}/KK/UTBK/2028');
    });

    testWidgets('kolom Templat nomor dibacakan terpisah dari keterangan kartunya', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, _program());
      expect(namaKolomTerbaca(tester, _kolom('Templat nomor')), startsWith('Templat nomor'));
      expect(find.semantics.byLabel(RegExp(r'^Nomor sertifikat dibuat dari templat\.')), findsOne);
      semantik.dispose();
    });

    testWidgets('program selesai tetap bisa mengatur sertifikat; program dihapus hanya baca; draf belum bisa menyiapkan', (tester) async {
      final pengaturan = {'templatNomor': '{n}/KK/2027', 'terbuka': false};
      await _pasang(tester, _program(status: 'selesai', sertifikat: pengaturan));
      expect(tester.widget<TextField>(_kolom('Templat nomor')).enabled, isTrue);
      expect(find.text('{n}/KK/2027'), findsOneWidget);
      expect(_tab('siapkan'), findsOneWidget);
      await _bukaTab(tester, 'siapkan');
      expect(find.text('Siapkan sertifikat'), findsOneWidget);

      await _pasang(tester, _program(status: 'dihapus', sertifikat: pengaturan), fungsi: FakeFungsiBimbel());
      expect(tester.widget<TextField>(_kolom('Templat nomor')).enabled, isFalse);
      expect(_tab('siapkan'), findsNothing);
      expect(find.text('Siapkan sertifikat', skipOffstage: false), findsNothing);

      // Fungsi palsu ketat tanpa program: draf tidak boleh memanggil sertifikatCalon atau sertifikatDaftar.
      await _pasang(tester, _program(status: 'draf'), fungsi: FakeFungsiBimbel());
      expect(find.text('Sertifikat bisa disiapkan setelah program terbit.'), findsOneWidget);
      expect(_tab('siapkan'), findsNothing);
      expect(find.text('Siapkan sertifikat', skipOffstage: false), findsNothing);
    });

    testWidgets('catatan survei menyebut sakelar formulir kabar', (tester) async {
      await _pasang(tester, _program());
      expect(find.textContaining('"Wajib diisi sebelum sertifikat dibuka"'), findsOneWidget);
    });
  });

  group('siapkan', () {
    testWidgets('bimbel: Minimal hadir mencentang peserta yang memenuhi dan staf; yang sudah punya tidak bisa dipilih', (tester) async {
      await _pasang(tester, _program());
      await _bukaTab(tester, 'siapkan');
      expect(_dicentang(tester, 'p1'), isFalse, reason: 'bimbel tidak mencentang apa pun sebelum Minimal hadir diisi');
      await isi(tester, _kolom('Minimal hadir'), '10');
      expect(_dicentang(tester, 'p1'), isTrue);
      expect(_dicentang(tester, 'p2'), isFalse);
      expect(_dicentang(tester, 't1'), isTrue);
      expect(_dicentang(tester, 'p3'), isFalse);
      expect(_bisaDicentang(tester, 'p3'), isFalse);
      expect(find.text('Dipilih 2 dari 3 calon yang bisa dipilih.'), findsOneWidget);
      await ketuk(tester, find.byKey(const ValueKey('calon-p2')));
      expect(find.text('Dipilih 3 dari 3 calon yang bisa dipilih.'), findsOneWidget);
      await ketuk(tester, find.text('Kosongkan'));
      expect(find.text('Dipilih 0 dari 3 calon yang bisa dipilih.'), findsOneWidget);
      expect(_aktif(tester, 'Periksa nomor'), isFalse);
    });

    testWidgets('seminar: yang hadir langsung dicentang, yang belum hadir tidak bisa dipilih, tanpa Minimal hadir', (tester) async {
      await _pasang(tester, _program(seminar: true), fungsi: _fungsi(calon: _calonSeminar, daftar: {'terpotong': false, 'sertifikat': <Object?>[]}));
      await _bukaTab(tester, 'siapkan');
      expect(_kolom('Minimal hadir'), findsNothing);
      expect(_dicentang(tester, 's1'), isTrue);
      expect(_bisaDicentang(tester, 's2'), isFalse);
      expect(find.text('Peserta, belum hadir'), findsOneWidget);
    });

    group('dua calon bernama sama (A-214)', () {
      FakeFungsiBimbel kembar() => _fungsi(
        calon: {
          'jenis': 'seminar',
          'terpotong': false,
          'calon': [
            for (final uid in ['g1', 'g2'])
              {'uid': uid, 'nama': 'Gilang Prakoso', 'peran': 'peserta', 'kelas': null, 'hadir': 1, 'layak': true, 'sertifikatKode': null},
          ],
        },
        daftar: {'terpotong': false, 'sertifikat': <Object?>[]},
      );
      final program = _program(seminar: true, sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false});

      testWidgets('dibedakan lewat sekolahnya di daftar, pencarian, dan Periksa nomor', (tester) async {
        final repo = FakeRepoBimbel()
          ..isiPendaftarProgram(idProgramContoh, [
            pendaftarSeminar(uid: 'g1', nama: 'Gilang Prakoso', sekolah: 'SMA Contoh 1'),
            pendaftarSeminar(uid: 'g2', nama: 'Gilang Prakoso', sekolah: 'MA Contoh 2'),
          ]);
        await _pasang(tester, program, fungsi: kembar(), repo: repo);
        await _bukaTab(tester, 'siapkan');
        expect(find.descendant(of: find.byKey(const ValueKey('calon-g1')), matching: find.text('SMA Contoh 1, Peserta, hadir')), findsOneWidget);
        expect(find.descendant(of: find.byKey(const ValueKey('calon-g2')), matching: find.text('MA Contoh 2, Peserta, hadir')), findsOneWidget);

        await isi(tester, _kolom('Cari nama atau sekolah'), 'gilang contoh 2');
        expect(find.byKey(const ValueKey('calon-g1')), findsNothing);
        expect(find.byKey(const ValueKey('calon-g2')), findsOneWidget);
        await isi(tester, _kolom('Cari nama atau sekolah'), '');

        await ketuk(tester, _tombol('Periksa nomor'));
        expect(find.text('001/KK/2027 · Peserta · SMA Contoh 1'), findsOneWidget);
        expect(find.text('002/KK/2027 · Peserta · MA Contoh 2'), findsOneWidget);
        await ketuk(tester, find.byTooltip(_ubahBaris).last);
        await isi(tester, find.descendant(of: find.byType(AlertDialog), matching: _kolom('Keterangan (boleh kosong)')), 'Penanya terbaik');
        await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Simpan')));
        expect(find.text('002/KK/2027 · Peserta · MA Contoh 2 · Penanya terbaik'), findsOneWidget);
      });

      testWidgets('pendaftar gagal dimuat: daftarnya tetap tampil dengan nama saja', (tester) async {
        final repo = FakeRepoBimbel()..gagal(KunciRepo.pendaftarProgram(idProgramContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
        await _pasang(tester, program, fungsi: kembar(), repo: repo);
        await _bukaTab(tester, 'siapkan');
        expect(find.text('Peserta, hadir'), findsNWidgets(2));
        expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
        await ketuk(tester, _tombol('Periksa nomor'));
        expect(find.text('001/KK/2027 · Peserta'), findsOneWidget);
      });
    });

    testWidgets('nomor dari templat melewati nomor terpakai; baris bisa diubah; Siapkan mengirim isian dan tanggal terbit', (tester) async {
      final f = _fungsi()
        ..atur(Kontrak.callableKelolaKabar, {
          'dibuat': 2,
          'sertifikat': [
            {'uid': 'p1', 'kode': '1A1A1A1A1A1A', 'nomor': '004/KK/2027'},
            {'uid': 't1', 'kode': '2B2B2B2B2B2B', 'nomor': '005/KK/2027'},
          ],
          'dilewati': <Object?>[],
        }, aksi: Kontrak.aksiKelolaKabarSertifikatSiapkan);
      await _pasang(tester, _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false}), fungsi: f);
      await _bukaTab(tester, 'siapkan');
      await isi(tester, _kolom('Minimal hadir'), '10');
      await ketuk(tester, _tombol('Periksa nomor'));
      // 001 sampai 003 sudah dipakai (termasuk yang dicabut).
      expect(find.textContaining('004/KK/2027 · '), findsOneWidget);
      expect(find.text('005/KK/2027 · Tentor'), findsOneWidget);

      await ketuk(tester, find.byTooltip(_ubahBaris).last);
      await isi(tester, find.descendant(of: find.byType(AlertDialog), matching: _kolom('Peran di sertifikat')), 'Tentor Penalaran Umum');
      await isi(tester, find.descendant(of: find.byType(AlertDialog), matching: _kolom('Keterangan (boleh kosong)')), 'Mengajar 8 pertemuan');
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Simpan')));
      expect(find.text('005/KK/2027 · Tentor Penalaran Umum · Mengajar 8 pertemuan'), findsOneWidget);

      await ketuk(tester, _tombol('Siapkan'));
      final p = f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatSiapkan).single.data;
      expect(p['programId'], idProgramContoh);
      expect(p['terbit'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      expect(p['daftar'], [
        {'uid': 'p1', 'nomor': '004/KK/2027', 'nama': 'Ani Lestari', 'peranLabel': 'Peserta', 'keterangan': ''},
        {'uid': 't1', 'nomor': '005/KK/2027', 'nama': 'Dodi Saputra', 'peranLabel': 'Tentor Penalaran Umum', 'keterangan': 'Mengajar 8 pertemuan'},
      ]);
      expect(find.text('2 sertifikat disiapkan.'), findsOneWidget);
      expect(find.text('Periksa nomor'), findsOneWidget, reason: 'kembali ke pilihan penerima');
    });

    testWidgets('selama Siapkan berjalan, Ubah baris nonaktif dan warnanya ikut pudar', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      final f = _fungsi();
      final jawaban = f.tahan(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatSiapkan);
      await _pasang(tester, _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false}), fungsi: f);
      await _bukaTab(tester, 'siapkan');
      await isi(tester, _kolom('Minimal hadir'), '10');
      await ketuk(tester, _tombol('Periksa nomor'));
      final ubah = find.widgetWithIcon(IconButton, Icons.edit_outlined).last;
      Color warna() => IconTheme.of(tester.element(find.descendant(of: ubah, matching: find.byType(Icon)))).color!;
      expect(tester.widget<IconButton>(ubah).onPressed, isNotNull);
      final aktif = warna();
      await tester.tap(_tombol('Siapkan'));
      await tester.pump();
      // Warna tombol berganti dengan animasi singkat.
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<IconButton>(ubah).onPressed, isNull);
      expect(warna().a, lessThan(aktif.a), reason: 'tombol yang tidak bisa ditekan harus terlihat nonaktif');
      jawaban.complete({'dibuat': 0, 'sertifikat': <Object?>[], 'dilewati': <Object?>[]});
      await tester.pumpAndSettle();
    });

    testWidgets('nomor ganda dan templat belum diisi ditolak sebelum dikirim', (tester) async {
      await _pasang(tester, _program());
      await _bukaTab(tester, 'siapkan');
      await isi(tester, _kolom('Minimal hadir'), '0');
      await ketuk(tester, _tombol('Periksa nomor'));
      expect(find.textContaining('Isi templat nomor yang sah'), findsOneWidget);
      expect(_kolom('Templat nomor'), findsOneWidget, reason: 'tab Pengaturan dibuka');

      await isi(tester, _kolom('Templat nomor'), '{n}/KK/2027');
      await _bukaTab(tester, 'siapkan');
      expect(tester.widget<TextField>(_kolom('Minimal hadir')).controller!.text, '0', reason: 'isian tab lain tidak hilang');
      await ketuk(tester, _tombol('Periksa nomor'));
      await ketuk(tester, find.byTooltip(_ubahBaris).last);
      await isi(tester, find.descendant(of: find.byType(AlertDialog), matching: _kolom('Nomor')), '004/KK/2027');
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Simpan')));
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Nomor ini sudah dipakai sertifikat lain di program ini.')), findsOneWidget);
      expect(find.text('006/KK/2027 · Tentor'), findsOneWidget, reason: 'nomor gandanya tidak pernah masuk ke daftar');
    });
  });

  group('daftar sertifikat', () {
    testWidgets('ringkasan dan Unduh CSV (berpemisah koma, tanpa yang dicabut)', (tester) async {
      final h = await _pasang(tester, _program());
      await _bukaTab(tester, 'daftar');
      expect(find.text('2 sah, 1 dicabut. 1 belum punya tautan berkas. 1 sudah dibuka pemiliknya.'), findsOneWidget);
      await ketuk(tester, _tombol('Unduh CSV'));
      final (nama, isiCsv) = h.teks.single;
      expect(nama, endsWith('.csv'));
      final baris = isiCsv.split('\n');
      expect(baris.first, kolomCsvSertifikat.join(','));
      expect(baris, hasLength(3));
      expect(baris[1], startsWith('001/KK/2027,Citra Dewi,Peserta,'));
      expect(isiCsv, isNot(contains('003/KK/2027')));
    });

    testWidgets('Unduh QR (ZIP): satu PNG per sertifikat sah, dinamai dari nomornya', (tester) async {
      final h = await _pasang(tester, _program());
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, _tombol('Unduh QR (ZIP)'));
      final (nama, data) = h.byte.single;
      expect(nama, endsWith('.zip'));
      final arsip = ZipDecoder().decodeBytes(data);
      expect([for (final f in arsip.files) f.name], ['001_KK_2027.png', '002_KK_2027.png']);
    });

    testWidgets('Tempel tautan: pratinjau cocok dan tidak cocok, lalu sertifikatTautan hanya untuk yang cocok', (tester) async {
      final f = _fungsi()..atur(Kontrak.callableKelolaKabar, {'disimpan': 1, 'dilewati': <Object?>[]}, aksi: Kontrak.aksiKelolaKabarSertifikatTautan);
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, _tombol('Tempel tautan'));
      await tester.enterText(
        find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
        '0a1b-2c3d-4e5f,https://drive.google.com/file/d/B/view\n003/KK/2027,https://drive.google.com/file/d/C/view',
      );
      await tester.pumpAndSettle();
      expect(find.text('Cocok: 1. Tidak cocok: 1.'), findsOneWidget);
      expect(find.text('Baris 2: $pesanSertifikatDicabut'), findsOneWidget);
      await ketuk(tester, find.text('Simpan 1 tautan'));
      expect(f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatTautan).single.data['daftar'], [
        {'kode': '0A1B2C3D4E5F', 'url': 'https://drive.google.com/file/d/B/view'},
      ]);
      expect(find.text('1 tautan disimpan. 1 baris di bawah ini belum masuk.'), findsOneWidget);
    });

    testWidgets('Ubah: isian dan tautan dikirim lewat sertifikatUbah dan sertifikatTautan', (tester) async {
      final f = _fungsi()
        ..atur(Kontrak.callableKelolaKabar, {'diubah': true}, aksi: Kontrak.aksiKelolaKabarSertifikatUbah)
        ..atur(Kontrak.callableKelolaKabar, {'disimpan': 1, 'dilewati': <Object?>[]}, aksi: Kontrak.aksiKelolaKabarSertifikatTautan);
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, find.byTooltip(RegExp('^Ubah sertifikat')).first);
      final dialog = find.byType(AlertDialog);
      await isi(tester, find.descendant(of: dialog, matching: _kolom('Nama di sertifikat')), 'Citra Dewi Lestari');
      await isi(tester, find.descendant(of: dialog, matching: _kolom('Tautan berkas sertifikat')), '');
      await ketuk(tester, find.descendant(of: dialog, matching: find.text('Simpan')));
      final ubah = f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatUbah).single.data;
      expect(ubah, {
        'aksi': Kontrak.aksiKelolaKabarSertifikatUbah,
        'kode': '7K3M9QX2HC5V',
        'nomor': '001/KK/2027',
        'nama': 'Citra Dewi Lestari',
        'peranLabel': 'Peserta',
        'keterangan': '',
        'terbit': '2027-05-03',
      });
      expect(f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatTautan).single.data['daftar'], [
        {'kode': '7K3M9QX2HC5V', 'url': null},
      ]);
    });

    testWidgets('Cabut: alasan wajib 5 karakter, lalu sertifikatCabut', (tester) async {
      final f = _fungsi()..atur(Kontrak.callableKelolaKabar, {'status': 'dicabut'}, aksi: Kontrak.aksiKelolaKabarSertifikatCabut);
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      expect(find.byTooltip(RegExp('^Cabut sertifikat')), findsNWidgets(2), reason: 'sertifikat yang sudah dicabut tidak bisa dicabut lagi');
      await ketuk(tester, find.byTooltip(RegExp('^Cabut sertifikat')).last);
      final dialog = find.byType(AlertDialog);
      await isi(tester, find.descendant(of: dialog, matching: _kolom('Alasan pencabutan')), 'salah');
      await ketuk(tester, find.descendant(of: dialog, matching: find.text('Cabut sertifikat')));
      expect(f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatCabut).single.data, {
        'aksi': Kontrak.aksiKelolaKabarSertifikatCabut,
        'kode': '0A1B2C3D4E5F',
        'alasan': 'salah',
      });

      await _pasang(tester, _program(), fungsi: f);

      await _bukaTab(tester, 'daftar');
      await ketuk(tester, find.byTooltip(RegExp('^Cabut sertifikat')).last);
      await isi(tester, find.descendant(of: find.byType(AlertDialog), matching: _kolom('Alasan pencabutan')), 'abc');
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Cabut sertifikat')));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('Tulis alasan 5 sampai 200 karakter'), findsOneWidget);
    });

    group('dua penerima bernama sama (A-214)', () {
      Map<String, Object?> gilang(String kode, String nomor, String uid) => {..._sert(kode, nomor, 'Gilang Prakoso'), 'uid': uid, 'kelas': null};
      FakeFungsiBimbel kembar() => _fungsi(
        daftar: {
          'terpotong': false,
          'sertifikat': [
            gilang('7K3M9QX2HC5V', '001/KK/2027', 'g1'),
            gilang('0A1B2C3D4E5F', '002/KK/2027', 'g2'),
            _tambahan('Z9Y8X7W6V5T4', '003/KK/2027', 'Rahmat Hidayat'),
          ],
        },
      );
      Finder diBaris(String kode, String teks) => find.descendant(of: find.byKey(ValueKey('sertifikat-$kode')), matching: find.text(teks));

      testWidgets('dibedakan lewat sekolahnya di daftar dan di dialog Cabut', (tester) async {
        final repo = FakeRepoBimbel()
          ..isiPendaftarProgram(idProgramContoh, [
            pendaftarSeminar(uid: 'g1', nama: 'Gilang Prakoso', sekolah: 'SMA Contoh 1'),
            pendaftarSeminar(uid: 'g2', nama: 'Gilang Prakoso', sekolah: 'MA Contoh 2'),
          ]);
        await _pasang(tester, _program(seminar: true), fungsi: kembar(), repo: repo);
        await _bukaTab(tester, 'daftar');
        expect(diBaris('7K3M9QX2HC5V', 'SMA Contoh 1, Peserta, ${formatKodeSertifikat('7K3M9QX2HC5V')}'), findsOneWidget);
        expect(diBaris('0A1B2C3D4E5F', 'MA Contoh 2, Peserta, ${formatKodeSertifikat('0A1B2C3D4E5F')}'), findsOneWidget);
        expect(diBaris('Z9Y8X7W6V5T4', 'Pemateri, ${formatKodeSertifikat('Z9Y8X7W6V5T4')}'), findsOneWidget, reason: 'tambahan tanpa akun tidak punya sekolah');

        await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('sertifikat-0A1B2C3D4E5F')), matching: find.byTooltip(RegExp('^Cabut sertifikat'))));
        expect(
          find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('Sertifikat 002/KK/2027 atas nama Gilang Prakoso (MA Contoh 2) akan tampil')),
          findsOneWidget,
        );
      });

      testWidgets('pendaftar gagal dimuat: daftar dan dialog Cabut memakai nama saja', (tester) async {
        final repo = FakeRepoBimbel()..gagal(KunciRepo.pendaftarProgram(idProgramContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
        await _pasang(tester, _program(seminar: true), fungsi: kembar(), repo: repo);
        await _bukaTab(tester, 'daftar');
        expect(diBaris('0A1B2C3D4E5F', 'Peserta, ${formatKodeSertifikat('0A1B2C3D4E5F')}'), findsOneWidget);
        expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
        await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('sertifikat-0A1B2C3D4E5F')), matching: find.byTooltip(RegExp('^Cabut sertifikat'))));
        expect(find.textContaining('Sertifikat 002/KK/2027 atas nama Gilang Prakoso akan tampil'), findsOneWidget);
      });
    });
  });

  group('tab dan saringan', () {
    testWidgets('tab Pengaturan terbuka dulu; Daftar (n) menghitung sertifikat; pilihan penerima bertahan saat berganti tab', (tester) async {
      await _pasang(tester, _program());
      for (final id in ['pengaturan', 'siapkan', 'tambahan', 'daftar']) {
        expect(_tab(id), findsOneWidget, reason: id);
      }
      expect(find.text('Daftar (3)'), findsOneWidget);
      expect(_kolom('Templat nomor'), findsOneWidget);
      expect(find.text('Dipilih 0 dari 3 calon yang bisa dipilih.'), findsNothing, reason: 'tab Siapkan di belakang layar');

      await _bukaTab(tester, 'siapkan');
      expect(_kolom('Templat nomor'), findsNothing);
      await ketuk(tester, find.byKey(const ValueKey('calon-p2')));
      await _bukaTab(tester, 'daftar');
      expect(find.text('2 sah, 1 dicabut. 1 belum punya tautan berkas. 1 sudah dibuka pemiliknya.'), findsOneWidget);
      await _bukaTab(tester, 'siapkan');
      expect(_dicentang(tester, 'p2'), isTrue);
      expect(find.text('Dipilih 1 dari 3 calon yang bisa dipilih.'), findsOneWidget);
    });

    testWidgets('Siapkan: saring peran dan cari nama; Pilih semua dan Kosongkan hanya untuk yang tampil', (tester) async {
      await _pasang(tester, _program());
      await _bukaTab(tester, 'siapkan');
      expect(find.byKey(const ValueKey('saring-calon-semua')), findsOneWidget);
      expect(find.text('Peserta (3)'), findsOneWidget);
      expect(find.text('Tentor (1)'), findsOneWidget);
      await ketuk(tester, find.byKey(const ValueKey('saring-calon-tentor')));
      expect(find.byKey(const ValueKey('calon-p1')), findsNothing);
      expect(find.byKey(const ValueKey('calon-t1')), findsOneWidget);
      expect(find.text('Menampilkan 1 dari 4 calon.'), findsOneWidget);
      await ketuk(tester, find.text('Pilih semua'));
      expect(find.text('Dipilih 1 dari 3 calon yang bisa dipilih.'), findsOneWidget);

      await ketuk(tester, find.byKey(const ValueKey('saring-calon-semua')));
      await isi(tester, _kolom('Cari nama atau sekolah'), 'ani');
      expect(find.byKey(const ValueKey('calon-p1')), findsOneWidget);
      expect(find.byKey(const ValueKey('calon-p2')), findsNothing);
      await isi(tester, _kolom('Cari nama atau sekolah'), 'tidak ada');
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      await ketuk(tester, find.text('Tampilkan semua'));
      expect(tester.widget<TextField>(_kolom('Cari nama atau sekolah')).controller!.text, isEmpty);
      expect(find.byKey(const ValueKey('calon-p1')), findsOneWidget);
      await ketuk(tester, find.text('Pilih semua'));
      expect(find.text('Dipilih 3 dari 3 calon yang bisa dipilih.'), findsOneWidget);
      await ketuk(tester, find.byKey(const ValueKey('saring-calon-tentor')));
      await ketuk(tester, find.text('Kosongkan'));
      expect(find.text('Dipilih 2 dari 3 calon yang bisa dipilih.'), findsOneWidget, reason: 'hanya tentor yang dilepas');
    });

    testWidgets('Siapkan: calon banyak tampil 50 dulu, lalu Tampilkan lagi', (tester) async {
      await _pasang(tester, _program(), fungsi: _fungsi(calon: _calonBanyak(120)));
      await _bukaTab(tester, 'siapkan');
      final baris = find.byType(CheckboxListTile, skipOffstage: false);
      expect(baris, findsNWidgets(50));
      await ketuk(tester, find.text('Tampilkan 50 lagi'));
      expect(baris, findsNWidgets(100));
      await ketuk(tester, find.text('Tampilkan 20 lagi'));
      expect(baris, findsNWidgets(120));
      expect(find.byKey(const ValueKey('tampilkan-lagi-calon')), findsNothing);
      // Saringan baru mulai lagi dari 50 baris.
      await ketuk(tester, find.byKey(const ValueKey('saring-calon-peserta')));
      expect(baris, findsNWidgets(50));
    });

    testWidgets('Daftar: saring keadaan berkas, tambahan, dan dicabut', (tester) async {
      await _pasang(tester, _program());
      await _bukaTab(tester, 'daftar');
      expect(find.text('Semua (3)'), findsOneWidget);
      expect(find.text('Belum ada berkas (1)'), findsOneWidget);
      expect(find.text('Berkas ada (1)'), findsOneWidget);
      expect(find.text('Dicabut (1)'), findsOneWidget);
      expect(find.byKey(const ValueKey('saring-sertifikat-tambahan')), findsNothing, reason: 'tanpa sertifikat tambahan');
      await ketuk(tester, find.byKey(const ValueKey('saring-sertifikat-tanpaBerkas')));
      expect(find.byKey(const ValueKey('sertifikat-0A1B2C3D4E5F')), findsOneWidget);
      expect(find.byKey(const ValueKey('sertifikat-7K3M9QX2HC5V')), findsNothing);
      expect(find.byKey(const ValueKey('sertifikat-Z9Y8X7W6V5T4')), findsNothing);
      await ketuk(tester, find.byKey(const ValueKey('saring-sertifikat-dicabut')));
      expect(find.byKey(const ValueKey('sertifikat-Z9Y8X7W6V5T4')), findsOneWidget);
      expect(find.byKey(const ValueKey('sertifikat-0A1B2C3D4E5F')), findsNothing);
    });

    testWidgets('Daftar: sertifikat banyak tampil 50 dulu, lalu Tampilkan lagi', (tester) async {
      final banyak = {
        'terpotong': false,
        'sertifikat': [for (var i = 1; i <= 75; i++) _sert('K${i.toString().padLeft(11, '0')}', '${i.toString().padLeft(3, '0')}/KK/2027', 'Pemegang $i')],
      };
      await _pasang(tester, _program(), fungsi: _fungsi(daftar: banyak));
      expect(find.text('Daftar (75)'), findsOneWidget);
      await _bukaTab(tester, 'daftar');
      final baris = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('sertifikat-'), skipOffstage: false);
      expect(baris, findsNWidgets(50));
      await ketuk(tester, find.text('Tampilkan 25 lagi'));
      expect(baris, findsNWidgets(75));
      expect(find.byKey(const ValueKey('tampilkan-lagi-sertifikat')), findsNothing);
    });
  });

  group('kirim bertahap', () {
    test('Siapkan lebih dari 100 dikirim per 100; tautan lebih dari 300 per 300', () async {
      final f = FakeFungsiBimbel(longgar: true);
      await f.sertifikatSiapkanSemua(
        programId: idProgramContoh,
        terbit: '2027-05-03',
        daftar: [for (var i = 1; i <= 150; i++) IsiSertifikat(uid: 'u$i', nomor: isiTemplatNomor('{n}/KK', i), nama: 'Nama $i', peranLabel: 'Peserta')],
      );
      final siapkan = f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatSiapkan);
      expect([for (final p in siapkan) (p.data['daftar'] as List).length], [100, 50]);

      await f.sertifikatTautanSemua([for (var i = 0; i < 301; i++) (kode: '7K3M9QX2HC5V', url: null)]);
      final tautan = f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatTautan);
      expect([for (final p in tautan) (p.data['daftar'] as List).length], [300, 1]);
    });
  });

  group('sertifikat tambahan (A-157)', () {
    final daftarTambahan = {
      'terpotong': false,
      'sertifikat': [
        ..._daftar['sertifikat']! as List,
        _tambahan('4P5Q6R7S8T9V', '004/KK/2027', 'Dr. Andi Pratama', uid: 'uid-tamu'),
        _tambahan('4P5Q6R7S8T9W', '005/KK/2027', 'Nadia Putri', peranLabel: 'MC'),
      ],
    };
    final dialog = find.byType(AlertDialog);
    Finder diDialog(Finder f) => find.descendant(of: dialog, matching: f);

    testWidgets('dialog: nomor berikutnya dari templat, persetujuan wajib, akun dipilih lewat cari, lalu sertifikatTambahan', (tester) async {
      final f = _fungsi()..atur(Kontrak.callableKelolaKabar, {'kode': '4P5Q6R7S8T9V', 'nomor': '004/KK/2027'}, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan);
      await _pasang(tester, _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false}), fungsi: f);
      await _bukaTab(tester, 'tambahan');
      await ketuk(tester, _tombol('Tambah sertifikat tambahan'));
      // Nomor 001..003 sudah dipakai (termasuk yang dicabut).
      expect(tester.widget<TextField>(find.byKey(const ValueKey('tambahan-nomor'))).controller!.text, '004/KK/2027');
      await isi(tester, find.byKey(const ValueKey('tambahan-nama')), 'Dr. Andi Pratama');
      await ketuk(tester, diDialog(find.text('Pemateri')));
      expect(tester.widget<TextField>(find.byKey(const ValueKey('tambahan-peran'))).controller!.text, 'Pemateri');
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(dialog, findsOneWidget, reason: 'persetujuan nama tampil belum dicentang');
      expect(find.text(pesanSetujuTampil), findsOneWidget);
      expect(f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan), isEmpty);

      await ketuk(tester, diDialog(find.text('Sambungkan ke akun')));
      await isi(tester, find.byKey(const ValueKey('cari-akun')), 'rahmat');
      expect(find.byKey(const ValueKey('akun-uid-lain')), findsNothing);
      await ketuk(tester, find.byKey(const ValueKey('akun-uid-tamu')));
      expect(find.text('Rahmat Hidayat (rahmat@contoh.id)'), findsOneWidget);
      await ketuk(tester, find.byKey(const ValueKey('tambahan-setuju')));
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(dialog, findsNothing);
      final kirim = f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan).single.data as Map;
      expect(kirim, {
        'aksi': Kontrak.aksiKelolaKabarSertifikatTambahan,
        'programId': idProgramContoh,
        'terbit': kirim['terbit'],
        'nomor': '004/KK/2027',
        'nama': 'Dr. Andi Pratama',
        'peranLabel': 'Pemateri',
        'keterangan': '',
        'uid': 'uid-tamu',
        'setujuTampil': true,
      });
      expect(RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(kirim['terbit'] as String), isTrue);
      expect(find.textContaining('Sertifikat 004/KK/2027 untuk Dr. Andi Pratama dibuat.'), findsOneWidget);
    });

    testWidgets('Simpan dan tambah lagi membuka dialog berikutnya; tanpa akun mengirim uid null', (tester) async {
      final f = _fungsi()..atur(Kontrak.callableKelolaKabar, {'kode': '4P5Q6R7S8T9V', 'nomor': '004/KK/2027'}, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan);
      await _pasang(tester, _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false}), fungsi: f);
      await _bukaTab(tester, 'tambahan');
      await ketuk(tester, _tombol('Tambah sertifikat tambahan'));
      await isi(tester, find.byKey(const ValueKey('tambahan-nama')), 'Nadia Putri');
      await isi(tester, find.byKey(const ValueKey('tambahan-peran')), 'Pembawa acara');
      await ketuk(tester, find.byKey(const ValueKey('tambahan-setuju')));
      await ketuk(tester, diDialog(find.text('Simpan dan tambah lagi')));
      expect(dialog, findsOneWidget, reason: 'dialog berikutnya terbuka');
      expect(tester.widget<TextField>(find.byKey(const ValueKey('tambahan-nama'))).controller!.text, isEmpty);
      final kirim = f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan).single.data as Map;
      expect([kirim['uid'], kirim['peranLabel'], kirim['setujuTampil']], [null, 'Pembawa acara', true]);
      await ketuk(tester, diDialog(find.text('Batal')));
      expect(dialog, findsNothing);
    });

    testWidgets('isian yang belum disimpan tidak dibuang tanpa bertanya, lewat Batal maupun tombol mundur (A-194)', (tester) async {
      final f = _fungsi()..aturGalat(Kontrak.callableKelolaKabar, const GalatBimbel(kode: 'already-exists', pesan: 'Nomor sertifikat sudah dipakai.'), aksi: Kontrak.aksiKelolaKabarSertifikatTambahan);
      await _pasang(tester, _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false}), fungsi: f);
      await _bukaTab(tester, 'tambahan');
      final tanya = find.text('Buang perubahan?');
      final batal = find.widgetWithText(TextButton, 'Batal');
      Future<void> buka() => ketuk(tester, _tombol('Tambah sertifikat tambahan'));

      // Nomor dan tanggal yang terisi sendiri bukan ketikan.
      await buka();
      await ketuk(tester, batal);
      expect(tanya, findsNothing);
      expect(dialog, findsNothing);

      await buka();
      await isi(tester, find.byKey(const ValueKey('tambahan-nama')), 'Nadia Putri');
      await ketuk(tester, batal);
      expect(tanya, findsOneWidget);
      await tester.tap(batal.last);
      await tester.pumpAndSettle();
      expect(find.text('Nadia Putri'), findsOneWidget, reason: 'isiannya tetap ada');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tanya, findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan), isEmpty);

      // Ditolak server: isian yang dikembalikan ke dialog juga belum tersimpan.
      await buka();
      await isi(tester, find.byKey(const ValueKey('tambahan-nama')), 'Nadia Putri');
      await isi(tester, find.byKey(const ValueKey('tambahan-peran')), 'Pembawa acara');
      await ketuk(tester, find.byKey(const ValueKey('tambahan-setuju')));
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(find.text('Nadia Putri'), findsOneWidget);
      await ketuk(tester, batal);
      expect(tanya, findsOneWidget);
    });

    testWidgets('daftar: lencana Tambahan, akun tersambung, Hapus hanya untuk tambahan dengan konfirmasi', (tester) async {
      final f = _fungsi(daftar: daftarTambahan)..atur(Kontrak.callableKelolaKabar, {'dihapus': true}, aksi: Kontrak.aksiKelolaKabarSertifikatHapus);
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      for (final kode in ['4P5Q6R7S8T9V', '4P5Q6R7S8T9W']) {
        expect(find.descendant(of: find.byKey(ValueKey('sertifikat-$kode')), matching: find.text('Tambahan')), findsOneWidget, reason: kode);
      }
      expect(find.text('Tersambung ke akun Rahmat Hidayat (rahmat@contoh.id)'), findsOneWidget);
      expect(find.text('Tanpa akun portal'), findsOneWidget);
      expect(find.byTooltip(RegExp('^Hapus sertifikat')), findsNWidgets(2));
      await ketuk(tester, find.byTooltip(RegExp('^Hapus sertifikat')).last);
      expect(find.text('Hapus sertifikat 005/KK/2027?'), findsOneWidget);
      await ketuk(tester, diDialog(find.text('Hapus sertifikat')));
      expect(f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatHapus).single.data, {
        'aksi': Kontrak.aksiKelolaKabarSertifikatHapus,
        'kode': '4P5Q6R7S8T9W',
      });
    });

    testWidgets('sambung dan putus lewat sertifikatSambung', (tester) async {
      final f = _fungsi(daftar: daftarTambahan)..atur(Kontrak.callableKelolaKabar, {'diubah': true}, aksi: Kontrak.aksiKelolaKabarSertifikatSambung);
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, find.byTooltip(RegExp('^Sambungkan sertifikat')));
      final cari = find.byKey(const ValueKey('cari-akun'));
      expect(namaKolomTerbaca(tester, cari), 'Cari nama atau email');
      await isi(tester, cari, 'sinta');
      expect(namaKolomTerbaca(tester, cari), 'Cari nama atau email', reason: 'nama kolom tetap ada sesudah terisi (A-204)');
      await ketuk(tester, find.byKey(const ValueKey('akun-uid-lain')));
      await ketuk(tester, find.byTooltip(RegExp('^Ganti atau putuskan akun')));
      await ketuk(tester, diDialog(find.text('Putuskan sambungan')));
      expect([for (final p in f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatSambung)) p.data], [
        {'aksi': Kontrak.aksiKelolaKabarSertifikatSambung, 'kode': '4P5Q6R7S8T9W', 'uid': 'uid-lain'},
        {'aksi': Kontrak.aksiKelolaKabarSertifikatSambung, 'kode': '4P5Q6R7S8T9V', 'uid': null},
      ]);
    });

    test('saringAkun: nama atau email tanpa beda huruf besar-kecil; kosong tanpa hasil', () {
      expect(saringAkun(const [_akunTamu, _akunLain], ''), isEmpty);
      expect(saringAkun(const [_akunTamu, _akunLain], 'SINTA@'), [_akunLain]);
      expect(saringAkun(const [_akunTamu, _akunLain], 'hidayat'), [_akunTamu]);
    });
  });

  group('ditolak server: isian tidak hilang (A-203)', () {
    final dialog = find.byType(AlertDialog);
    Finder diDialog(Finder f) => find.descendant(of: dialog, matching: f);
    String teksKolom(WidgetTester tester, String label) => tester.widget<TextField>(diDialog(_kolom(label))).controller!.text;
    List<Object?> panggilan(FakeFungsiBimbel f, String aksi) => [for (final p in f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: aksi)) p.data];
    const putus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);

    /// Jawab galat [galat] pada panggilan pertama, lalu [jawaban].
    void gagalSekali(FakeFungsiBimbel f, String aksi, Object galat, Map<String, Object?> jawaban) {
      var ke = 0;
      f.aturDengan(Kontrak.callableKelolaKabar, (_) => ke++ == 0 ? throw galat : jawaban, aksi: aksi);
    }

    testWidgets('Cabut: dialog terbuka lagi dengan alasannya dan pesan galatnya, lalu bisa dikirim ulang', (tester) async {
      final f = _fungsi();
      gagalSekali(f, Kontrak.aksiKelolaKabarSertifikatCabut, putus, {'status': 'dicabut'});
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, find.byTooltip(RegExp('^Cabut sertifikat')).last);
      await isi(tester, diDialog(_kolom('Alasan pencabutan')), 'Tidak memenuhi syarat hadir');
      await ketuk(tester, diDialog(find.text('Cabut sertifikat')));
      expect(diDialog(find.text(GalatBimbel.pesanTakTerjangkau)), findsOneWidget);
      expect(teksKolom(tester, 'Alasan pencabutan'), 'Tidak memenuhi syarat hadir');
      expect(find.byType(SnackBar), findsNothing, reason: 'pesan bawah layar tertutup dialog');
      await ketuk(tester, diDialog(find.text('Cabut sertifikat')));
      expect(dialog, findsNothing);
      expect(panggilan(f, Kontrak.aksiKelolaKabarSertifikatCabut), hasLength(2));
      expect(find.text('Sertifikat 002/KK/2027 dicabut.'), findsOneWidget);
    });

    testWidgets('Cabut: ketukan di luar dialog tidak membuang alasannya', (tester) async {
      await _pasang(tester, _program());
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, find.byTooltip(RegExp('^Cabut sertifikat')).last);
      await isi(tester, diDialog(_kolom('Alasan pencabutan')), 'Salah orang');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(teksKolom(tester, 'Alasan pencabutan'), 'Salah orang');
    });

    testWidgets('Tempel tautan: teks tempelannya masih ada beserta pesan galatnya', (tester) async {
      final f = _fungsi();
      gagalSekali(f, Kontrak.aksiKelolaKabarSertifikatTautan, putus, {'disimpan': 1, 'dilewati': <Object?>[]});
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, _tombol('Tempel tautan'));
      await isi(tester, diDialog(_kolom('Daftar tautan')), '002/KK/2027,https://drive.google.com/file/d/B/view');
      await ketuk(tester, find.text('Simpan 1 tautan'));
      expect(diDialog(find.text(GalatBimbel.pesanTakTerjangkau)), findsOneWidget);
      expect(teksKolom(tester, 'Daftar tautan'), '002/KK/2027,https://drive.google.com/file/d/B/view');
      expect(find.text('Cocok: 1. Tidak cocok: 0.'), findsOneWidget);
      await ketuk(tester, find.text('Simpan 1 tautan'));
      expect(dialog, findsNothing);
      expect(find.text('1 tautan disimpan.'), findsOneWidget);
    });

    testWidgets('Ubah: tautan gagal sesudah isiannya tersimpan: daftar dimuat ulang dan percobaan kedua hanya mengirim tautan', (tester) async {
      final f = _fungsi();
      final data = {
        'terpotong': false,
        'sertifikat': [_sert('0A1B2C3D4E5F', '002/KK/2027', 'Gita Sari')],
      };
      f
        ..aturDengan(Kontrak.callableKelolaKabar, (_) => data, aksi: Kontrak.aksiKelolaKabarSertifikatDaftar)
        ..aturDengan(Kontrak.callableKelolaKabar, (d) {
          data['sertifikat'] = [
            {..._sert('0A1B2C3D4E5F', '002/KK/2027', d['nama']! as String), 'peranLabel': d['peranLabel']},
          ];
          return {'diubah': true};
        }, aksi: Kontrak.aksiKelolaKabarSertifikatUbah);
      gagalSekali(f, Kontrak.aksiKelolaKabarSertifikatTautan, putus, {'disimpan': 1, 'dilewati': <Object?>[]});
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, find.byTooltip(RegExp('^Ubah sertifikat')).first);
      await isi(tester, diDialog(_kolom('Nama di sertifikat')), 'Gita Sari Dewi');
      await isi(tester, diDialog(_kolom('Tautan berkas sertifikat')), 'https://drive.google.com/file/d/B/view');
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(diDialog(find.text(GalatBimbel.pesanTakTerjangkau)), findsOneWidget);
      expect(teksKolom(tester, 'Nama di sertifikat'), 'Gita Sari Dewi');
      expect(teksKolom(tester, 'Tautan berkas sertifikat'), 'https://drive.google.com/file/d/B/view');
      expect(find.text('002/KK/2027  Gita Sari Dewi'), findsOneWidget, reason: 'nama yang sudah tersimpan tampil di daftar');
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(dialog, findsNothing);
      expect(panggilan(f, Kontrak.aksiKelolaKabarSertifikatUbah), hasLength(1), reason: 'isiannya sudah tersimpan pada percobaan pertama');
      expect(panggilan(f, Kontrak.aksiKelolaKabarSertifikatTautan), hasLength(2));
      expect(find.text('Sertifikat 002/KK/2027 diperbarui.'), findsOneWidget);
    });

    testWidgets('Ubah: selama daftar terbaru dimuat sebelum percobaan kedua, tombolnya mati dan penanda sibuk tampil', (tester) async {
      final f = _fungsi();
      gagalSekali(f, Kontrak.aksiKelolaKabarSertifikatUbah, putus, {'diubah': true});
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, find.byTooltip(RegExp('^Ubah sertifikat')).last);
      await isi(tester, diDialog(_kolom('Nama di sertifikat')), 'Gita Sari Dewi');
      final tahan = f.tahan(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatDaftar);
      await tester.tap(diDialog(find.text('Simpan')));
      await jedaDialog(tester);
      expect(diDialog(find.text(GalatBimbel.pesanTakTerjangkau)), findsOneWidget);
      await tester.tap(diDialog(find.text('Simpan')));
      await jedaDialog(tester);
      expect(dialog, findsNothing);
      expect(panggilan(f, Kontrak.aksiKelolaKabarSertifikatUbah), hasLength(1), reason: 'masih menunggu daftar terbaru');
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(_aktif(tester, 'Tempel tautan'), isFalse);
      tahan.complete(_daftar);
      await tester.pumpAndSettle();
      expect(panggilan(f, Kontrak.aksiKelolaKabarSertifikatUbah), hasLength(2));
      expect(_aktif(tester, 'Tempel tautan'), isTrue);
    });

    testWidgets('Ubah: nomor milik sertifikat lain ditandai di dialog tanpa memanggil server, juga yang dicabut dan yang beda huruf', (tester) async {
      final f = _fungsi()..atur(Kontrak.callableKelolaKabar, {'diubah': true}, aksi: Kontrak.aksiKelolaKabarSertifikatUbah);
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, find.byTooltip(RegExp('^Ubah sertifikat')).last);
      for (final nomor in ['001/KK/2027', '003/KK/2027', '001 /kk/2027']) {
        await isi(tester, diDialog(_kolom('Nomor')), nomor);
        expect(diDialog(find.text('Nomor ini sudah dipakai sertifikat lain di program ini.')), findsOneWidget, reason: nomor);
        await ketuk(tester, diDialog(find.text('Simpan')));
        expect(dialog, findsOneWidget, reason: nomor);
      }
      expect(panggilan(f, Kontrak.aksiKelolaKabarSertifikatUbah), isEmpty);
      // Merapikan huruf nomornya sendiri tetap bisa.
      await isi(tester, diDialog(_kolom('Nomor')), '002/kk/2027');
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(dialog, findsNothing);
      expect((panggilan(f, Kontrak.aksiKelolaKabarSertifikatUbah).single! as Map)['nomor'], '002/kk/2027');
    });

    testWidgets('Ubah baris di Siapkan: nomor sertifikat yang ada dan nomor baris lain ditolak di dialognya', (tester) async {
      await _pasang(tester, _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false}));
      await _bukaTab(tester, 'siapkan');
      await isi(tester, _kolom('Minimal hadir'), '10');
      await ketuk(tester, _tombol('Periksa nomor'));
      await ketuk(tester, find.byTooltip(_ubahBaris).last);
      for (final nomor in ['002/KK/2027', '004/kk/2027']) {
        await isi(tester, diDialog(_kolom('Nomor')), nomor);
        await ketuk(tester, diDialog(find.text('Simpan')));
        expect(diDialog(find.text('Nomor ini sudah dipakai sertifikat lain di program ini.')), findsOneWidget, reason: nomor);
      }
      await isi(tester, diDialog(_kolom('Nomor')), '010/KK/2027');
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(dialog, findsNothing);
      expect(find.text('010/KK/2027 · Tentor'), findsOneWidget);
    });
  });

  group('Tempel tautan yang sebagian belum masuk (A-203)', () {
    final dialog = find.byType(AlertDialog);
    Finder diDialog(Finder f) => find.descendant(of: dialog, matching: f);
    final kolom = diDialog(_kolom('Daftar tautan'));
    String teks(WidgetTester tester) => tester.widget<TextField>(kolom).controller!.text;
    const url = 'https://drive.google.com/file/d';

    testWidgets('baris yang tidak cocok tetap di kotak, dan bisa dibetulkan lalu disimpan', (tester) async {
      final f = _fungsi()
        ..aturDengan(
          Kontrak.callableKelolaKabar,
          (d) => {'disimpan': (d['daftar']! as List).length, 'dilewati': <Object?>[]},
          aksi: Kontrak.aksiKelolaKabarSertifikatTautan,
        );
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, _tombol('Tempel tautan'));
      expect(diDialog(find.text('Batal')), findsOneWidget);
      await isi(tester, kolom, 'nomor,tautan\n002/KK/2027,drive.google.com/b\n0O1/KK/2027,$url/A/view\n001/KK/2027,$url/A/view');
      await ketuk(tester, find.text('Simpan 1 tautan'));
      expect(diDialog(find.text('1 tautan disimpan. 2 baris di bawah ini belum masuk.')), findsOneWidget);
      expect(teks(tester), '002/KK/2027,drive.google.com/b\n0O1/KK/2027,$url/A/view');
      expect(diDialog(find.text('Batal')), findsNothing, reason: 'yang sudah disimpan tidak dibatalkan');
      expect(diDialog(find.text('Tutup')), findsOneWidget);
      // Baris pertama kotak lanjutan bukan judul kolom.
      expect(find.text('Cocok: 0. Tidak cocok: 2.'), findsOneWidget);

      await isi(tester, kolom, '002/KK/2027,$url/B/view\n001/KK/2027,$url/A2/view');
      await ketuk(tester, find.text('Simpan 2 tautan'));
      expect(dialog, findsNothing);
      expect(find.text('2 tautan disimpan.'), findsOneWidget);
    });

    testWidgets('sertifikat yang dilewati server kembali ke kotak dengan sebabnya', (tester) async {
      final data = {
        'terpotong': false,
        'sertifikat': [_sert('7K3M9QX2HC5V', '001/KK/2027', 'Citra Dewi'), _sert('0A1B2C3D4E5F', '002/KK/2027', 'Gita Sari')],
      };
      final f = _fungsi()
        ..aturDengan(Kontrak.callableKelolaKabar, (_) => data, aksi: Kontrak.aksiKelolaKabarSertifikatDaftar)
        ..aturDengan(Kontrak.callableKelolaKabar, (_) {
          // Admin lain mencabutnya sementara dialog terbuka.
          data['sertifikat'] = [_sert('7K3M9QX2HC5V', '001/KK/2027', 'Citra Dewi'), _sert('0A1B2C3D4E5F', '002/KK/2027', 'Gita Sari', dicabut: true)];
          return {
            'disimpan': 1,
            'dilewati': [
              {'kode': '0A1B2C3D4E5F', 'alasan': Kontrak.alasanLewatSertifikatDicabut},
            ],
          };
        }, aksi: Kontrak.aksiKelolaKabarSertifikatTautan);
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, _tombol('Tempel tautan'));
      await isi(tester, kolom, '001/KK/2027,$url/A/view\n0a1b-2c3d-4e5f,$url/B/view');
      await ketuk(tester, find.text('Simpan 2 tautan'));
      expect(diDialog(find.text('1 tautan disimpan. 1 baris di bawah ini belum masuk.')), findsOneWidget);
      expect(teks(tester), '002/KK/2027,$url/B/view');
      expect(diDialog(find.text('Baris 1: $pesanSertifikatDicabut')), findsOneWidget);
      await ketuk(tester, diDialog(find.text('Tutup')));
      expect(dialog, findsNothing);
    });

    testWidgets('baris kembar tetap ditolak sesudah pasangannya tersimpan, sampai barisnya dibetulkan', (tester) async {
      final f = _fungsi()
        ..aturDengan(
          Kontrak.callableKelolaKabar,
          (d) => {'disimpan': (d['daftar']! as List).length, 'dilewati': <Object?>[]},
          aksi: Kontrak.aksiKelolaKabarSertifikatTautan,
        );
      List<Object?> terkirim() => [for (final p in f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatTautan)) p.data['daftar']];
      await _pasang(tester, _program(), fungsi: f);
      await _bukaTab(tester, 'daftar');
      await ketuk(tester, _tombol('Tempel tautan'));
      // Baris kedua dan ketiga salah nomor: seharusnya milik orang lain.
      await isi(tester, kolom, '002/KK/2027,$url/B/view\n002/kk/2027,$url/C/view\n009/KK/2027,$url/D/view');
      await ketuk(tester, find.text('Simpan 1 tautan'));
      const alasan = 'Tautan sertifikat ini baru saja disimpan dari baris lain. Periksa nomornya.';
      expect(teks(tester), '002/kk/2027,$url/C/view\n009/KK/2027,$url/D/view');
      expect(diDialog(find.text('Cocok: 0. Tidak cocok: 2.')), findsOneWidget);
      expect(diDialog(find.text('Baris 1: $alasan')), findsOneWidget);
      expect(_aktif(tester, 'Simpan 0 tautan'), isFalse);

      // Tetap ditolak sesudah baris lain dibetulkan dan disimpan.
      await isi(tester, kolom, '002/kk/2027,$url/C/view\n001/KK/2027,$url/D/view');
      await ketuk(tester, find.text('Simpan 1 tautan'));
      expect(teks(tester), '002/kk/2027,$url/C/view');
      expect(diDialog(find.text('Baris 1: $alasan')), findsOneWidget);
      expect(terkirim(), [
        [{'kode': '0A1B2C3D4E5F', 'url': '$url/B/view'}],
        [{'kode': '7K3M9QX2HC5V', 'url': '$url/D/view'}],
      ]);

      // Tautan lain untuk sertifikat yang sama adalah pembetulan admin sendiri.
      await isi(tester, kolom, '002/KK/2027,$url/B2/view');
      await ketuk(tester, find.text('Simpan 1 tautan'));
      expect(dialog, findsNothing);
      expect(terkirim().last, [{'kode': '0A1B2C3D4E5F', 'url': '$url/B2/view'}]);
    });
  });

  group('nomor sertifikat tambahan yang sudah dipakai (A-203)', () {
    final dialog = find.byType(AlertDialog);
    Finder diDialog(Finder f) => find.descendant(of: dialog, matching: f);
    final nomor = find.byKey(const ValueKey('tambahan-nomor'));
    final program = _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false});
    const dipakai = 'Nomor ini sudah dipakai sertifikat lain di program ini.';
    String teks(WidgetTester tester, String kunci) => tester.widget<TextField>(find.byKey(ValueKey('tambahan-$kunci'))).controller!.text;
    int kiriman(FakeFungsiBimbel f) => f.panggilanUntuk(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan).length;

    Future<void> buka(WidgetTester tester, FakeFungsiBimbel f, {ProgramBimbel? p, double lebar = 1280, double tinggi = 1000}) async {
      await _pasang(tester, p ?? program, fungsi: f, lebar: lebar, tinggi: tinggi);
      await _bukaTab(tester, 'tambahan');
      await ketuk(tester, _tombol('Tambah sertifikat tambahan'));
      await isi(tester, find.byKey(const ValueKey('tambahan-nama')), 'Nadia Putri');
      await isi(tester, find.byKey(const ValueKey('tambahan-peran')), 'Pembawa acara');
      await ketuk(tester, find.byKey(const ValueKey('tambahan-setuju')));
    }

    testWidgets('ditandai di kolomnya sebelum dikirim, dan nomor berikutnya ditawarkan', (tester) async {
      final f = _fungsi()..atur(Kontrak.callableKelolaKabar, {'kode': '4P5Q6R7S8T9V', 'nomor': '004/KK/2027'}, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan);
      await buka(tester, f);
      expect(find.text('Nomor berikutnya dari templat.'), findsOneWidget);
      expect(find.text('Pakai 004/KK/2027'), findsNothing);
      for (final n in ['001/KK/2027', '003 /kk/2027']) {
        await isi(tester, nomor, n);
        expect(diDialog(find.text(dipakai)), findsOneWidget, reason: n);
        expect(find.text('Nomor berikutnya dari templat.'), findsNothing);
        await ketuk(tester, diDialog(find.text('Simpan')));
        expect(dialog, findsOneWidget, reason: n);
      }
      expect(kiriman(f), 0);
      await ketuk(tester, find.text('Pakai 004/KK/2027'));
      expect(teks(tester, 'nomor'), '004/KK/2027');
      expect(find.text(dipakai), findsNothing);
      expect(find.text('Pakai 004/KK/2027'), findsNothing);
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(dialog, findsNothing);
      expect(kiriman(f), 1);
    });

    testWidgets('templat belum diisi: nomor yang sudah dipakai tetap ditandai', (tester) async {
      final f = _fungsi();
      await buka(tester, f, p: _program());
      await isi(tester, nomor, '002/KK/2027');
      expect(diDialog(find.text(dipakai)), findsOneWidget);
      expect(find.textContaining('Pakai 0'), findsNothing);
    });

    testWidgets('penolakan server terbaca di dalam dialog, juga di ponsel, dan semua isiannya tetap ada', (tester) async {
      final f = _fungsi()..aturGalat(Kontrak.callableKelolaKabar, const GalatBimbel(kode: 'failed-precondition', pesan: 'Akun itu sudah punya sertifikat di program ini.'), aksi: Kontrak.aksiKelolaKabarSertifikatTambahan);
      await buka(tester, f, lebar: 390, tinggi: 844);
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(diDialog(find.text('Akun itu sudah punya sertifikat di program ini.')).hitTestable(), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect([teks(tester, 'nama'), teks(tester, 'peran'), teks(tester, 'nomor')], ['Nadia Putri', 'Pembawa acara', '004/KK/2027']);
    });

    testWidgets('jawaban server tidak sampai: diminta memeriksa daftar dulu, supaya tidak dibuat dua kali', (tester) async {
      final f = _fungsi()..aturGalat(Kontrak.callableKelolaKabar, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaKabarSertifikatTambahan);
      await buka(tester, f);
      await ketuk(tester, diDialog(find.text('Simpan')));
      expect(diDialog(find.textContaining('Sertifikat ini mungkin sudah dibuat. Periksa tab Daftar sebelum menyimpan lagi.')), findsOneWidget);
    });

    testWidgets('Simpan dan tambah lagi: dialog berikutnya menyebut sertifikat yang baru dibuat', (tester) async {
      final f = _fungsi()..atur(Kontrak.callableKelolaKabar, {'kode': '4P5Q6R7S8T9V', 'nomor': '004/KK/2027'}, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan);
      await buka(tester, f);
      await ketuk(tester, diDialog(find.text('Simpan dan tambah lagi')));
      expect(diDialog(find.text('Sertifikat 004/KK/2027 untuk Nadia Putri dibuat.')), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(teks(tester, 'nama'), isEmpty);
    });

    for (final (kasus, tombol, jawab, pesan) in <(String, String, void Function(FakeFungsiBimbel), String)>[
      (
        'jawaban hilang',
        'Simpan',
        (f) => f.aturGalat(Kontrak.callableKelolaKabar, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaKabarSertifikatTambahan),
        'Sertifikat ini mungkin sudah dibuat.',
      ),
      (
        'Simpan dan tambah lagi',
        'Simpan dan tambah lagi',
        (f) => f.atur(Kontrak.callableKelolaKabar, {'kode': '4P5Q6R7S8T9V', 'nomor': '004/KK/2027'}, aksi: Kontrak.aksiKelolaKabarSertifikatTambahan),
        'Sertifikat 004/KK/2027 untuk Nadia Putri dibuat.',
      ),
    ]) {
      testWidgets('$kasus: selama daftarnya dimuat ulang, tombol Tambah mati dan penanda sibuk tampil', (tester) async {
        final f = _fungsi();
        jawab(f);
        await buka(tester, f);
        final tahan = f.tahan(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarSertifikatDaftar);
        await tester.tap(diDialog(find.text(tombol)));
        await jedaDialog(tester);
        expect(dialog, findsNothing);
        expect(_aktif(tester, 'Tambah sertifikat tambahan'), isFalse);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        tahan.complete(_daftar);
        await tester.pumpAndSettle();
        expect(dialog, findsOneWidget);
        expect(diDialog(find.textContaining(pesan)), findsOneWidget);
        // Selama dialog terbuka tidak ada yang ditunggu.
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(_aktif(tester, 'Tambah sertifikat tambahan'), isTrue);
      });
    }
  });

  group('nomor yang sudah dipakai di Periksa nomor (A-203)', () {
    final dialog = find.byType(AlertDialog);
    Finder diDialog(Finder f) => find.descendant(of: dialog, matching: f);
    final program = _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false});

    /// Daftar sertifikat yang isinya bisa berganti: admin lain menyiapkan sertifikat selagi pemeriksaan terbuka.
    (FakeFungsiBimbel, void Function(List<Map<String, Object?>>)) berganti() {
      final data = {..._daftar};
      final f = _fungsi()..aturDengan(Kontrak.callableKelolaKabar, (_) => data, aksi: Kontrak.aksiKelolaKabarSertifikatDaftar);
      return (f, (tambahan) => data['sertifikat'] = [..._daftar['sertifikat']! as List, ...tambahan]);
    }

    Future<void> periksa(WidgetTester tester, FakeFungsiBimbel f) async {
      await _pasang(tester, program, fungsi: f);
      await _bukaTab(tester, 'siapkan');
      await isi(tester, _kolom('Minimal hadir'), '0');
      await ketuk(tester, _tombol('Periksa nomor'));
    }

    void segarkan(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(LangkahSertifikat))).invalidate(daftarSertifikatProvider(idProgramContoh));

    testWidgets('baris bernomor milik sertifikat lain menyebut pemegangnya dan mematikan Siapkan; milik orang yang sama tidak', (tester) async {
      final (f, ganti) = berganti();
      await periksa(tester, f);
      // Ani 004, Budi 005, Dodi 006.
      expect(_aktif(tester, 'Siapkan'), isTrue);
      ganti([
        {..._sert('1A1A1A1A1A1A', '004/KK/2027', 'Ani Lestari'), 'uid': 'p1'},
        _sert('2B2B2B2B2B2B', '005/kk/2027', 'Kiki Amelia'),
        _sert('3C3C3C3C3C3C', '006 /KK/2027', 'Lala Safira', dicabut: true),
      ]);
      segarkan(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Nomor 004/KK/2027'), findsNothing, reason: 'sisa kiriman bertahap: server melewatinya sendiri');
      expect(find.text('• Nomor 005/KK/2027 sudah dipakai Kiki Amelia.'), findsOneWidget);
      expect(find.text('• Nomor 006/KK/2027 sudah dipakai Lala Safira (dicabut).'), findsOneWidget);
      expect(_aktif(tester, 'Siapkan'), isFalse);
    });

    testWidgets('yang dilewati karena nomornya tetap di layar beserta isiannya; yang lain disebut namanya', (tester) async {
      final (f, ganti) = berganti();
      f.aturDengan(Kontrak.callableKelolaKabar, (_) {
        ganti([_sert('2B2B2B2B2B2B', '005/KK/2027', 'Kiki Amelia')]);
        return {
          'dibuat': 1,
          'sertifikat': [
            {'uid': 't1', 'kode': '1A1A1A1A1A1A', 'nomor': '006/KK/2027'},
          ],
          'dilewati': [
            {'uid': 'p1', 'alasan': Kontrak.alasanLewatSertifikatSudahAda},
            {'uid': 'p2', 'alasan': Kontrak.alasanLewatSertifikatNomorDipakai},
          ],
        };
      }, aksi: Kontrak.aksiKelolaKabarSertifikatSiapkan);
      await periksa(tester, f);
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('isian-p2')), matching: find.byTooltip(_ubahBaris)));
      await isi(tester, diDialog(_kolom('Nama di sertifikat')), 'Budi Hartono, S.Pd.');
      await ketuk(tester, diDialog(find.text('Simpan')));
      await ketuk(tester, _tombol('Siapkan'));

      expect(find.text('1 sertifikat disiapkan. 2 orang dilewati, lihat keterangannya di kartu Siapkan sertifikat.'), findsOneWidget);
      expect(find.byKey(const ValueKey('isian-p1')), findsNothing);
      expect(find.byKey(const ValueKey('isian-t1')), findsNothing);
      expect(find.descendant(of: find.byKey(const ValueKey('isian-p2')), matching: find.text('Budi Hartono, S.Pd.')), findsOneWidget);
      expect(find.text('• Nomor 005/KK/2027 sudah dipakai Kiki Amelia.'), findsOneWidget);
      final dilewati = find.byKey(const ValueKey('dilewati'));
      expect(find.descendant(of: dilewati, matching: find.text('1 orang dilewati')), findsOneWidget);
      expect(find.descendant(of: dilewati, matching: find.text('Ani Lestari: sudah punya sertifikat')), findsOneWidget);

      // Kembali ke pilihan: hanya yang belum bersertifikat yang masih dicentang, dan keterangannya hilang saat memeriksa lagi.
      await ketuk(tester, find.text('Kembali ke pilihan'));
      expect([for (final u in ['p1', 'p2', 't1']) _dicentang(tester, u)], [false, true, false]);
      expect(dilewati, findsOneWidget);
      await ketuk(tester, _tombol('Periksa nomor'));
      expect(dilewati, findsNothing);
    });

    testWidgets('tidak ada yang disiapkan: pesannya galat; lebih dari lima orang dilewati ditampilkan bertahap', (tester) async {
      final f = _fungsi(calon: _calonBanyak(7))
        ..atur(Kontrak.callableKelolaKabar, {
          'dibuat': 0,
          'sertifikat': <Object?>[],
          'dilewati': [for (var i = 1; i <= 7; i++) {'uid': 'c$i', 'alasan': Kontrak.alasanLewatSertifikatBukanAnggota}],
        }, aksi: Kontrak.aksiKelolaKabarSertifikatSiapkan);
      await periksa(tester, f);
      await ketuk(tester, _tombol('Siapkan'));
      expect(find.text('0 sertifikat disiapkan. 7 orang dilewati, lihat keterangannya di kartu Siapkan sertifikat.'), findsOneWidget);
      expect(find.text('Periksa nomor'), findsOneWidget, reason: 'tidak ada nomor yang perlu diganti');
      expect(find.textContaining('bukan pendaftar diterima'), findsNWidgets(5));
      await ketuk(tester, find.text('Lihat semua (7)'));
      expect(find.textContaining('bukan pendaftar diterima'), findsNWidgets(7));
    });
  });

  group('calon yang sertifikatnya pernah dicabut (A-203)', () {
    Map<String, Object?> dicabut(String uid, {String kode = 'Z9Y8X7W6V5T4', bool tambahan = false}) => {
      ..._sert(kode, '003/KK/2027', 'Ani Lestari', dicabut: true),
      'uid': uid,
      if (tambahan) 'tambahan': true,
    };
    String keterangan() => 'pernah dicabut ${formatTanggal(DateTime.fromMillisecondsSinceEpoch(1809568800000))}: Nama tertulis salah.';

    testWidgets('bimbel: ditandai, tidak ikut dicentang otomatis, tetapi bisa dicentang sendiri dan disiapkan', (tester) async {
      await _pasang(
        tester,
        _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': false}),
        fungsi: _fungsi(daftar: {'terpotong': false, 'sertifikat': [dicabut('p1')]}),
      );
      await _bukaTab(tester, 'siapkan');
      expect(find.text('Peserta, kelas A, hadir 12 kali, ${keterangan()}'), findsOneWidget);
      expect(find.text('1 orang pernah dicabut sertifikatnya dan tidak ikut dicentang otomatis.'), findsOneWidget);
      await isi(tester, _kolom('Minimal hadir'), '1');
      expect([_dicentang(tester, 'p1'), _dicentang(tester, 'p2'), _dicentang(tester, 't1')], [false, true, true]);
      await ketuk(tester, find.text('Kosongkan'));
      await ketuk(tester, find.text('Pilih semua'));
      expect([_dicentang(tester, 'p1'), _dicentang(tester, 'p2'), _dicentang(tester, 't1')], [false, true, true]);
      await ketuk(tester, find.byKey(const ValueKey('calon-p1')));
      await ketuk(tester, find.text('Pilih semua'));
      expect(_dicentang(tester, 'p1'), isTrue, reason: 'centang yang dipasang sendiri tidak dilepas');
      await ketuk(tester, _tombol('Periksa nomor'));
      expect(find.byKey(const ValueKey('isian-p1')), findsOneWidget);
    });

    testWidgets('seminar: tidak ikut centang bawaan', (tester) async {
      await _pasang(tester, _program(seminar: true), fungsi: _fungsi(calon: _calonSeminar, daftar: {'terpotong': false, 'sertifikat': [dicabut('s1')]}));
      await _bukaTab(tester, 'siapkan');
      expect(_dicentang(tester, 's1'), isFalse);
      expect(_bisaDicentang(tester, 's1'), isTrue);
    });

    testWidgets('sertifikat tambahan yang dicabut, dan orang yang sudah punya sertifikat baru, tidak ditandai', (tester) async {
      await _pasang(
        tester,
        _program(),
        fungsi: _fungsi(daftar: {
          'terpotong': false,
          'sertifikat': [dicabut('p1', tambahan: true), dicabut('p3', kode: '7K3M9QX2HC5W')],
        }),
      );
      await _bukaTab(tester, 'siapkan');
      expect(find.textContaining('pernah dicabut'), findsNothing);
      await isi(tester, _kolom('Minimal hadir'), '1');
      expect(_dicentang(tester, 'p1'), isTrue);
    });
  });

  group('cari dan baca daftar (A-203)', () {
    Finder baris(String kode) => find.byKey(ValueKey('sertifikat-$kode'));

    testWidgets('cari nama, nomor, atau kode; unduhan tetap memuat semua', (tester) async {
      final h = await _pasang(tester, _program());
      await _bukaTab(tester, 'daftar');
      final cari = _kolom('Cari nama, nomor, atau kode');
      for (final (kata, kode) in [('gita', '0A1B2C3D4E5F'), ('002/kk', '0A1B2C3D4E5F'), ('0a1b-2c3d', '0A1B2C3D4E5F'), ('7K3M9QX2HC5V', '7K3M9QX2HC5V')]) {
        await isi(tester, cari, kata);
        expect(baris(kode), findsOneWidget, reason: kata);
        expect(find.text('Menampilkan 1 dari 3 sertifikat.'), findsOneWidget, reason: kata);
      }
      await ketuk(tester, _tombol('Unduh CSV'));
      expect(h.teks.single.$2.split('\n'), hasLength(3), reason: 'judul dan dua sertifikat sah');

      await ketuk(tester, find.byKey(const ValueKey('saring-sertifikat-dicabut')));
      expect(find.text('Coba kata lain atau pilih Semua.'), findsOneWidget);
      await ketuk(tester, find.text('Tampilkan semua'));
      expect(tester.widget<TextField>(cari).controller!.text, isEmpty);
      for (final kode in ['7K3M9QX2HC5V', '0A1B2C3D4E5F', 'Z9Y8X7W6V5T4']) {
        expect(baris(kode), findsOneWidget, reason: kode);
      }
    });

    testWidgets('kata cari baru mulai lagi dari 50 baris', (tester) async {
      final banyak = {
        'terpotong': false,
        'sertifikat': [for (var i = 1; i <= 75; i++) _sert('K${i.toString().padLeft(11, '0')}', '${i.toString().padLeft(3, '0')}/KK/2027', 'Pemegang $i')],
      };
      await _pasang(tester, _program(), fungsi: _fungsi(daftar: banyak));
      await _bukaTab(tester, 'daftar');
      final semua = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('sertifikat-'), skipOffstage: false);
      await ketuk(tester, find.text('Tampilkan 25 lagi'));
      expect(semua, findsNWidgets(75));
      await isi(tester, _kolom('Cari nama, nomor, atau kode'), 'pemegang');
      expect(semua, findsNWidgets(50));
    });

    testWidgets('tiap baris dibacakan sendiri, dan nama tombolnya menyebut sertifikatnya', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(
        tester,
        _program(),
        fungsi: _fungsi(daftar: {
          'terpotong': false,
          'sertifikat': [_sert('0A1B2C3D4E5F', '002/KK/2027', 'Gita Sari'), _tambahan('4P5Q6R7S8T9V', '004/KK/2027', 'Dr. Andi Pratama', uid: 'uid-tamu'), _tambahan('4P5Q6R7S8T9W', '005/KK/2027', 'Nadia Putri')],
        }),
      );
      await _bukaTab(tester, 'daftar');
      for (final nama in [
        'Salin tautan verifikasi 002/KK/2027, Gita Sari',
        'Ubah sertifikat 002/KK/2027, Gita Sari',
        'Cabut sertifikat 002/KK/2027, Gita Sari',
        'Ganti atau putuskan akun sertifikat 004/KK/2027, Dr. Andi Pratama',
        'Sambungkan sertifikat 005/KK/2027, Nadia Putri ke akun',
        'Hapus sertifikat 005/KK/2027, Nadia Putri',
      ]) {
        expect(find.byTooltip(nama), findsOneWidget, reason: nama);
      }
      // Teks baris satu simpul per sertifikat: tidak menyatu dengan baris di sebelahnya.
      final simpul = find.semantics.byPredicate((n) => n.label.contains('002/KK/2027  Gita Sari')).evaluate();
      expect(simpul, hasLength(1));
      expect(simpul.single.label, isNot(contains('Andi Pratama')));
      semantik.dispose();
    });

    testWidgets('yang pernah dibuka pemiliknya diberi label Sudah dibuka', (tester) async {
      await _pasang(tester, _program());
      await _bukaTab(tester, 'daftar');
      expect(find.text('2 sah, 1 dicabut. 1 belum punya tautan berkas. 1 sudah dibuka pemiliknya.'), findsOneWidget);
      expect(find.descendant(of: baris('7K3M9QX2HC5V'), matching: find.text('Sudah dibuka')), findsOneWidget);
      expect(find.textContaining('Survei lolos'), findsNothing);
    });

    testWidgets('Pengaturan meminta surveinya diterbitkan sebelum sertifikat bisa dibuka', (tester) async {
      await _pasang(tester, _program());
      expect(
        find.textContaining(
          'Terbitkan surveinya sebelum menyalakan sakelar di atas: orang yang sudah pernah membuka sertifikatnya tidak diminta mengisi survei yang terbit sesudahnya.',
        ),
        findsOneWidget,
      );
    });
  });

  group('tanpa luapan', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          final repo = FakeRepoBimbel()
            ..isiPendaftarProgram(idProgramContoh, [pendaftarSeminar(uid: 'p1', nama: 'Ani Lestari', sekolah: 'Madrasah Aliyah Contoh Nahdlatul Pendidikan Nusantara 12')]);
          await _pasang(tester, _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': true}), repo: repo, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          await _bukaTab(tester, 'siapkan');
          expect(find.textContaining('Madrasah Aliyah Contoh'), findsOneWidget);
          await isi(tester, _kolom('Minimal hadir'), '10');
          await ketuk(tester, _tombol('Periksa nomor'));
          expect(tester.takeException(), isNull);
        });
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala dengan sertifikat tambahan dan dialognya', (tester) async {
          final daftar = {
            'terpotong': false,
            'sertifikat': [
              _tambahan('4P5Q6R7S8T9V', '045/KK/2027', 'Dr. Andi Pratama, M.Pd.', uid: 'uid-tamu'),
              _tambahan('4P5Q6R7S8T9W', '046/KK/2027', 'Rahmat Hidayat', peranLabel: 'Moderator'),
            ],
          };
          await _pasang(tester, _program(sertifikat: {'templatNomor': '{n}/KK/2027', 'terbuka': true}), fungsi: _fungsi(daftar: daftar), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          await _bukaTab(tester, 'daftar');
          expect(tester.takeException(), isNull);
          await _bukaTab(tester, 'tambahan');
          await ketuk(tester, _tombol('Tambah sertifikat tambahan'));
          expect(tester.takeException(), isNull);
          await ketuk(tester, find.text('Simpan').last);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
