import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_alumni.dart';
import 'package:portal/data/model.dart' show Pengguna, Peran;
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/konsultasi/avatar_alumni.dart';
import 'package:portal/halaman/bimbel/konsultasi/halaman_alumni_admin.dart';
import 'package:portal/layanan/batas_tulis.dart' show GalatTertunda;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/pilih_foto.dart';
import 'package:portal/layanan/bimbel/tulis_alumni.dart';
import 'package:portal/util/bimbel/gambar.dart' show FotoSiap;
import 'package:portal/util/bimbel/potong_persegi.dart';
import 'package:portal/widget/bimbel/potong_foto.dart' show potongFotoProvider;
import 'package:portal/util/waktu.dart' show formatTanggal;
import 'package:portal/widget/spanduk.dart' show Spanduk;

import '../admin/bantu_langkah.dart' show ketuk, isi;
import '../bantu/bantu_telusur.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bantu/tulis_alumni_palsu.dart';
import '../bersama/bantu_bersama.dart' show aturLayar, siapkanLokal, skalaTeks, ukuranLayar;

// Layar admin direktori Konsultasi Jurusan (/admin/alumni): daftar, cari dan saring, tambah dengan persetujuan, ubah, foto,
// hapus, peringatan berkas foto yang tertinggal, batas 300 orang, keadaan memuat, galat, kosong, dan tata letak di semua ukuran.

final DateTime _setujuCitra = DateTime(2026, 11, 2, 10);

Alumni _orang(
  String id,
  String nama, {
  String kampus = 'Universitas Brawijaya',
  String fakultas = 'Fakultas Teknik',
  String jurusan = 'Teknik Sipil',
  String prodi = 'S1 Teknik Sipil',
  String noWa = '081234567890',
  String label = '',
  bool konselor = false,
  bool foto = false,
  DateTime? setuju,
}) {
  final waktu = setuju ?? DateTime(2026, 10, 1, 8);
  return Alumni(
    id: id,
    isi: IsiAlumni(nama: nama, kampus: kampus, fakultas: fakultas, jurusan: jurusan, prodi: prodi, noWa: noWa, label: label, konselor: konselor),
    fotoPath: foto ? 'alumni/$id/foto-lama.jpg' : null,
    fotoUrl: foto ? 'https://firebasestorage.googleapis.com/v0/b/uji/o/alumni%2F$id%2Ffoto-lama.jpg?alt=media' : null,
    setuju: waktu,
    setujuOleh: uidAdminContoh,
    dibuat: waktu,
    diperbarui: waktu,
    diperbaruiOleh: uidAdminContoh,
  );
}

/// Tiga orang: satu konselor, satu alumni berfoto berlabel, satu alumni tanpa prodi.
List<Alumni> _awal() => [
  _orang('a1', 'Budi Santoso', konselor: true, label: 'Konselor Bimbel Ayo Kuliah'),
  _orang(
    'a2',
    'Citra Lestari',
    kampus: 'Institut Teknologi Bandung',
    fakultas: 'Fakultas Matematika dan IPA',
    jurusan: 'Matematika',
    prodi: 'S1 Matematika',
    noWa: '081298765432',
    label: 'Alumni Bimbel Ayo Kuliah 2024',
    foto: true,
    setuju: _setujuCitra,
  ),
  _orang('a3', 'Dewi Anggraini', kampus: 'Universitas Airlangga', fakultas: 'Fakultas Kedokteran', jurusan: 'Kedokteran', prodi: ''),
];

final Uint8List _png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0, 0]);
final Uint8List _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4, 5, 6, 7, 8]);

class _Uji {
  _Uji(this.repo, this.tulis);

  final FakeRepoBimbel repo;
  final TulisAlumniPalsu tulis;
}

/// Pasang halaman admin alumni. [awal] null = tiga orang contoh; [isiRepo] false membiarkan aliran tetap memuat. Layar bawaan
/// tinggi supaya semua baris contoh terbangun (daftar dibangun malas); ukuran ponsel diuji di kelompok tanpa overflow.
Future<_Uji> _pasang(
  WidgetTester tester, {
  List<Alumni>? awal,
  bool isiRepo = true,
  PemilihFoto? pilih,
  PemerkecilFotoBersisi? perkecil,
  PemotongFotoPersegi? persegi,
  double lebar = 390,
  double tinggi = 1600,
  double skala = 1.0,
  bool tunggu = true,
}) async {
  aturLayar(tester, lebar, tinggi);
  final repo = FakeRepoBimbel();
  addTearDown(repo.tutup);
  final tulis = TulisAlumniPalsu(repo: repo, awal: awal ?? _awal());
  if (isiRepo) repo.isiAlumni(tulis.data.values.toList());
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      // Sama dengan main.dart: provider tidak mengulang sendiri saat galat.
      retry: (_, _) => null,
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidAdminContoh),
        penggunaProvider.overrideWith(
          (ref) => Stream<Pengguna?>.value(const Pengguna(uid: uidAdminContoh, nama: 'Admin Contoh', email: 'admin@contoh.id', peran: Peran.admin)),
        ),
        tulisAlumniProvider.overrideWithValue(tulis),
        if (pilih != null) pilihFotoProvider.overrideWithValue(pilih),
        if (perkecil != null) siapkanFotoBersisiProvider.overrideWithValue(perkecil),
        // Dialog potong dilewati (punya tesnya sendiri): langsung "Pakai foto" dengan potongan penuh.
        potongFotoProvider.overrideWithValue((context, {required pratinjau, sisiTerpendek}) async => (x: 0.0, y: 0.0, sisi: 1.0)),
        siapkanFotoPersegiProvider.overrideWithValue(persegi ?? (bytes, potong, {required maksByte}) async => (bytes: _jpeg, lebar: 1080, tinggi: 1080, tipe: 'image/jpeg')),
      ],
      child: MaterialApp(
        theme: temaUji,
        home: const HalamanAlumniAdmin(),
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  if (tunggu) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return _Uji(repo, tulis);
}

Finder _baris(String id) => find.byKey(ValueKey('alumni-$id'));
Finder _diBaris(String id, String teks) => find.descendant(of: _baris(id), matching: find.text(teks));
Finder _kolom(String label) => find.widgetWithText(TextField, label);
Finder get _dialog => find.byType(Dialog);
Finder _diDialog(Finder f) => find.descendant(of: _dialog, matching: f);
Finder get _simpan => _diDialog(find.widgetWithText(FilledButton, 'Simpan'));
Finder get _centangSetuju => find.widgetWithText(CheckboxListTile, 'Orang ini sudah setuju foto, data, dan kontaknya ditampilkan ke anggota bimbel dan peserta seminar.');

/// Gulir daftar sampai tombol [teks] di baris [id] terbangun, lalu ketuk.
Future<void> _ketukDiBaris(WidgetTester tester, String id, String teks) async {
  await tester.scrollUntilVisible(_diBaris(id, teks), 120, scrollable: find.byType(Scrollable).first);
  await ketuk(tester, _diBaris(id, teks));
}

/// Tombol Tambah alumni di kepala halaman.
Future<void> _bukaTambah(WidgetTester tester) => ketuk(tester, find.text('Tambah alumni').first);

/// Isi kolom wajib form tambah dengan data sah (tanpa centang persetujuan).
Future<void> _isiWajib(WidgetTester tester, {String nama = 'Eka Putri'}) async {
  await isi(tester, _kolom('Nama'), nama);
  await isi(tester, _kolom('Kampus'), 'Universitas Gadjah Mada');
  await isi(tester, _kolom('Jurusan'), 'Arsitektur');
  await isi(tester, _kolom('Nomor WhatsApp'), '081311112222');
}

void main() {
  setUpAll(siapkanLokal);

  group('daftar', () {
    testWidgets('baris menampilkan nama, penanda konselor, studi, kampus, label, WhatsApp, dan hitungan saringan', (tester) async {
      await _pasang(tester);
      expect(find.text('Alumni'), findsWidgets);
      expect(find.text('Konsultasi Jurusan'), findsOneWidget);
      expect(find.text('Daftar alumni dan konselor jurusan yang tampil di bimbel dan seminar yang membuka Konsultasi Jurusan.'), findsOneWidget);
      for (final nama in ['Budi Santoso', 'Citra Lestari', 'Dewi Anggraini']) {
        expect(find.text(nama), findsOneWidget);
      }
      // Penanda konselor hanya di baris konselor.
      expect(_diBaris('a1', 'Konselor jurusan'), findsOneWidget);
      expect(find.text('Konselor jurusan'), findsOneWidget);
      expect(_diBaris('a1', 'Teknik Sipil · S1 Teknik Sipil'), findsOneWidget);
      expect(_diBaris('a1', 'Fakultas Teknik, Universitas Brawijaya'), findsOneWidget);
      expect(_diBaris('a2', 'Alumni Bimbel Ayo Kuliah 2024'), findsOneWidget);
      expect(_diBaris('a2', 'WhatsApp 081298765432'), findsOneWidget);
      // Prodi kosong tidak meninggalkan pemisah.
      expect(_diBaris('a3', 'Kedokteran'), findsOneWidget);
      expect(find.text('Semua (3)'), findsOneWidget);
      expect(find.text('Konselor (1)'), findsOneWidget);
      expect(find.text('Alumni (2)'), findsOneWidget);
      expect(find.text('Menampilkan 3 dari 3 orang.'), findsOneWidget);
      // Urutan nama.
      expect(tester.getTopLeft(find.text('Budi Santoso')).dy, lessThan(tester.getTopLeft(find.text('Dewi Anggraini')).dy));
    });

    testWidgets('avatar: inisial nama bila tanpa foto atau foto dari luar bucket proyek', (tester) async {
      await _pasang(tester);
      expect(find.descendant(of: find.byType(AvatarAlumni), matching: find.text('BS')), findsOneWidget);
      // Bucket tes "uji" bukan bucket proyek, jadi foto Citra tidak dimuat dan inisialnya yang tampil.
      expect(find.descendant(of: find.byType(AvatarAlumni), matching: find.text('CL')), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(inisialAlumni('  siti   aminah rahma '), 'SA');
      expect(inisialAlumni(''), '?');
    });

    testWidgets('kolom cari dibacakan dengan namanya saja', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester);
      expect(namaKolomTerbaca(tester, find.byType(TextField)), 'Cari nama, kampus, jurusan, atau label');
      semantik.dispose();
    });

    testWidgets('pembaca layar: Ubah dan Hapus menyebut orangnya (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester);
      periksaNamaTombol([
        for (final nama in ['Budi Santoso', 'Citra Lestari', 'Dewi Anggraini']) ...['Ubah $nama', 'Hapus $nama'],
      ]);
      semantik.dispose();
    });

    testWidgets('cari dan saringan konselor atau alumni', (tester) async {
      await _pasang(tester);
      await isi(tester, find.widgetWithText(TextField, 'Cari nama, kampus, jurusan, atau label'), 'kedokteran');
      expect(find.text('Dewi Anggraini'), findsOneWidget);
      expect(find.text('Budi Santoso'), findsNothing);
      expect(find.text('Semua (1)'), findsOneWidget);
      expect(find.text('Konselor (0)'), findsOneWidget);
      expect(find.text('Menampilkan 1 dari 3 orang.'), findsOneWidget);

      await ketuk(tester, find.byTooltip('Hapus pencarian'));
      expect(find.text('Menampilkan 3 dari 3 orang.'), findsOneWidget);

      await ketuk(tester, find.text('Konselor (1)'));
      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('Citra Lestari'), findsNothing);
      await ketuk(tester, find.text('Alumni (2)'));
      expect(find.text('Budi Santoso'), findsNothing);
      expect(find.text('Citra Lestari'), findsOneWidget);
      expect(find.text('Dewi Anggraini'), findsOneWidget);

      // Label ikut dicari; tanpa hasil ada keadaan kosong yang bisa dikembalikan.
      await isi(tester, find.widgetWithText(TextField, 'Cari nama, kampus, jurusan, atau label'), 'ayo kuliah 2024');
      expect(find.text('Citra Lestari'), findsOneWidget);
      await isi(tester, find.widgetWithText(TextField, 'Cari nama, kampus, jurusan, atau label'), 'zzz');
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      await ketuk(tester, find.text('Tampilkan semua'));
      expect(find.text('Semua (3)'), findsOneWidget);
      expect(find.text('Menampilkan 3 dari 3 orang.'), findsOneWidget);
    });
  });

  group('tambah', () {
    testWidgets('kolom wajib dan persetujuan harus diisi; lalu tersimpan dan daftar bertambah', (tester) async {
      final u = await _pasang(tester);
      await _bukaTambah(tester);
      expect(_diDialog(find.text('Tambah alumni')), findsOneWidget);
      expect(_centangSetuju, findsOneWidget);
      expect(find.textContaining('Persetujuan dicatat'), findsNothing);

      await ketuk(tester, _simpan);
      for (final pesan in [
        'Nama wajib diisi.',
        'Kampus wajib diisi.',
        'Jurusan wajib diisi.',
        'Centang persetujuan ini sebelum menyimpan.',
        'Periksa lagi isian yang ditandai.',
      ]) {
        expect(find.text(pesan), findsOneWidget, reason: pesan);
      }
      expect(u.tulis.log, isEmpty);

      await isi(tester, _kolom('Nama'), '  Eka Putri  ');
      // Saran ejaan dari direktori: "brawi" menawarkan Universitas Brawijaya.
      await isi(tester, _kolom('Kampus'), 'brawi');
      await ketuk(tester, find.text('Universitas Brawijaya'));
      expect(tester.widget<TextField>(_kolom('Kampus')).controller!.text, 'Universitas Brawijaya');
      await isi(tester, _kolom('Jurusan'), 'Arsitektur');
      await isi(tester, _kolom('Nomor WhatsApp'), '+62 813-1111-2222');
      await isi(tester, _kolom('Label (tidak wajib)'), 'Alumni Bimbel Ayo Kuliah 2025');
      expect(find.text('Contoh: Alumni Bimbel Ayo Kuliah 2024'), findsOneWidget);

      // Semua kolom sah, tetapi persetujuan belum dicentang: tetap tidak tersimpan.
      await ketuk(tester, _simpan);
      expect(find.text('Centang persetujuan ini sebelum menyimpan.'), findsOneWidget);
      expect(find.text('Nama wajib diisi.'), findsNothing);
      expect(u.tulis.log, isEmpty);

      await ketuk(tester, _centangSetuju);
      await ketuk(tester, _simpan);
      expect(_dialog, findsNothing);
      expect(u.tulis.log, ['buat:alumniBaru1']);
      final baru = u.tulis.data['alumniBaru1']!;
      expect(
        baru.isi,
        const IsiAlumni(
          nama: 'Eka Putri',
          kampus: 'Universitas Brawijaya',
          jurusan: 'Arsitektur',
          noWa: '081311112222',
          label: 'Alumni Bimbel Ayo Kuliah 2025',
        ),
      );
      expect(baru.setujuOleh, uidAdminContoh);
      expect(baru.fotoPath, isNull);
      expect(find.text('Alumni ditambahkan.'), findsOneWidget);
      expect(find.text('Eka Putri'), findsOneWidget);
      expect(find.text('Menampilkan 4 dari 4 orang.'), findsOneWidget);
      // Saran ejaan hanya ada selama pembaca layar mati (tes berikutnya).
    }, semanticsEnabled: false);

    testWidgets('pembaca layar menyala: kolom bersaran tidak membuka saran, supaya fokusnya tidak lepas (A-204)', (tester) async {
      await _pasang(tester);
      await _bukaTambah(tester);
      for (final (label, ketikan, saran) in [
        ('Kampus', 'brawi', 'Universitas Brawijaya'),
        ('Jurusan', 'sipi', 'Teknik Sipil'),
        ('Label (tidak wajib)', 'konselor b', 'Konselor Bimbel Ayo Kuliah'),
      ]) {
        final sebelum = find.text(saran).evaluate().length;
        await isi(tester, _kolom(label), ketikan);
        expect(find.text(saran), findsNWidgets(sebelum), reason: label);
        expect(tester.widget<TextField>(_kolom(label)).controller!.text, ketikan);
      }
    });

    testWidgets('kolom Kampus meminta nama lengkap (A-204)', (tester) async {
      await _pasang(tester);
      await _bukaTambah(tester);
      expect(find.text('Tulis nama lengkapnya, misalnya Institut Teknologi Bandung.'), findsOneWidget);
    });

    for (final (lebar, tinggi) in [(390.0, 844.0), (1440.0, 900.0)]) {
      testWidgets('$lebar x $tinggi: yang salah dan pesan server terlihat sesudah menekan Simpan, di mana pun gulirnya (A-204)', (tester) async {
        final u = await _pasang(tester, lebar: lebar, tinggi: tinggi);
        await _bukaTambah(tester);
        await _isiWajib(tester);
        final gulir = tester.state<ScrollableState>(find.descendant(of: _dialog, matching: find.byType(Scrollable)).first).position;
        Future<void> simpanDari(double posisi) async {
          gulir.jumpTo(posisi);
          await tester.pumpAndSettle();
          await tester.tap(_simpan);
          await tester.pumpAndSettle();
        }

        void pesanDiAtasTombol(String pesan) {
          final kotak = find.widgetWithText(Spanduk, pesan);
          expect(find.descendant(of: kotak, matching: find.text(pesan)).hitTestable(), findsOneWidget);
          final jarak = tester.getTopLeft(_simpan).dy - tester.getBottomLeft(kotak).dy;
          expect(jarak, inInclusiveRange(0, 40), reason: 'tepat di atas tombol, bukan di ujung isian');
        }

        // Persetujuan ada di ujung bawah; menekan Simpan dari atas menggulir ke sana.
        await simpanDari(0);
        expect(find.text('Centang persetujuan ini sebelum menyimpan.').hitTestable(), findsOneWidget);
        expect(find.descendant(of: _centangSetuju, matching: find.byType(Checkbox)).hitTestable(), findsOneWidget);
        pesanDiAtasTombol('Periksa lagi isian yang ditandai.');

        // Yang pertama salah menurut urutan di layar yang ditunjukkan, bukan yang terakhir.
        await isi(tester, _kolom('Nama'), '');
        await isi(tester, _kolom('Nomor WhatsApp'), '12345');
        await simpanDari(gulir.maxScrollExtent);
        expect(find.text('Nama wajib diisi.').hitTestable(), findsOneWidget);
        expect(_kolom('Nama').hitTestable(), findsOneWidget);

        await isi(tester, _kolom('Nama'), 'Eka Putri');
        await simpanDari(gulir.maxScrollExtent);
        expect(find.text('Nomor WhatsApp tidak valid. Contoh: 081234567890.').hitTestable(), findsOneWidget);

        // Ditolak server: pesannya terlihat tanpa menggulir ke mana pun.
        await isi(tester, _kolom('Nomor WhatsApp'), '081311112222');
        await ketuk(tester, _centangSetuju);
        expect(find.text('Periksa lagi isian yang ditandai.'), findsNothing);
        u.tulis.galat['buat'] = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
        await simpanDari(0);
        pesanDiAtasTombol('Kamu tidak punya izin untuk melakukan ini.');
        expect(gulir.pixels, 0);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('konselor jurusan ikut disimpan', (tester) async {
      final u = await _pasang(tester);
      await _bukaTambah(tester);
      await _isiWajib(tester);
      expect(find.text('Tampil di bagian atas halaman Konsultasi Jurusan.'), findsOneWidget);
      await ketuk(tester, find.byType(SwitchListTile));
      await ketuk(tester, _centangSetuju);
      await ketuk(tester, _simpan);
      expect(u.tulis.data['alumniBaru1']!.konselor, isTrue);
      expect(find.text('Konselor (2)'), findsOneWidget);
    });

    testWidgets('nomor WhatsApp tidak sah ditolak', (tester) async {
      final u = await _pasang(tester);
      await _bukaTambah(tester);
      await _isiWajib(tester);
      await isi(tester, _kolom('Nomor WhatsApp'), '12345');
      await ketuk(tester, _centangSetuju);
      await ketuk(tester, _simpan);
      expect(find.text('Nomor WhatsApp tidak valid. Contoh: 081234567890.'), findsOneWidget);
      expect(u.tulis.log, isEmpty);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('galat simpan tampil di dalam dialog dan dialog tetap terbuka', (tester) async {
      final u = await _pasang(tester);
      u.tulis.galat['buat'] = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      await _bukaTambah(tester);
      await _isiWajib(tester);
      await ketuk(tester, _centangSetuju);
      await ketuk(tester, _simpan);
      expect(_diDialog(find.text('Kamu tidak punya izin untuk melakukan ini.')), findsOneWidget);
      expect(_simpan, findsOneWidget);
      expect(u.tulis.data.containsKey('alumniBaru1'), isFalse);
    });

    testWidgets('koneksi terputus: formulir terkunci sampai server menjawab, boleh ditutup, dan tidak tersimpan dua kali (A-227)', (tester) async {
      const pesan = 'Koneksi terputus. Data ini terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini.';
      FilledButton tombol() => tester.widget<FilledButton>(_diDialog(find.byType(FilledButton)));
      for (final akhir in ['tersimpan', 'ditolak', 'ditutup']) {
        final server = Completer<void>();
        final u = await _pasang(tester);
        u.tulis.galat['buat'] = GalatTertunda(server.future);
        await _bukaTambah(tester);
        await _isiWajib(tester);
        await ketuk(tester, _centangSetuju);
        await ketuk(tester, _simpan);
        await tester.pump(const Duration(seconds: 10));
        expect(_diDialog(find.text(pesan)).hitTestable(), findsOneWidget, reason: 'masih tampil');
        expect(tombol().enabled, isFalse);
        expect(tester.widget<TextField>(_kolom('Nama')).enabled, isFalse);
        switch (akhir) {
          case 'tersimpan':
            server.complete();
            await tester.pumpAndSettle();
            expect(_dialog, findsNothing);
            expect(find.text('Alumni ditambahkan.'), findsOneWidget);
          case 'ditolak':
            server.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
            await tester.pumpAndSettle();
            expect(_diDialog(find.text(pesan)), findsNothing);
            expect(_diDialog(find.text('Kamu tidak punya izin untuk melakukan ini.')), findsOneWidget);
            expect(tombol().enabled, isTrue);
            await ketuk(tester, find.widgetWithText(TextButton, 'Batal'));
            expect(find.text('Buang perubahan?'), findsOneWidget, reason: 'belum tersimpan lagi');
          case 'ditutup':
            await ketuk(tester, find.widgetWithText(TextButton, 'Tutup'));
            expect(find.text('Buang perubahan?'), findsNothing);
            expect(_dialog, findsNothing);
            server.complete();
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
        }
        expect(u.tulis.log.where((l) => l.startsWith('buat')), hasLength(1));
      }
    });

    testWidgets('isian yang belum disimpan tidak dibuang tanpa bertanya, lewat Batal maupun tombol mundur (A-194)', (tester) async {
      final u = await _pasang(tester, pilih: () async => (nama: 'saya.png', bytes: _png));
      final tanya = find.text('Buang perubahan?');
      final batal = find.widgetWithText(TextButton, 'Batal');
      final buang = find.widgetWithText(FilledButton, 'Buang');

      await _bukaTambah(tester);
      await ketuk(tester, batal);
      expect(tanya, findsNothing);
      expect(_dialog, findsNothing);

      await _bukaTambah(tester);
      await isi(tester, _kolom('Nama'), 'Batal Saja');
      await ketuk(tester, batal);
      expect(tanya, findsOneWidget);
      await tester.tap(batal.last);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_kolom('Nama')).controller!.text, 'Batal Saja');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tanya, findsOneWidget);
      await ketuk(tester, buang);
      expect(_dialog, findsNothing);

      // Tanpa ketikan pun foto, penanda konselor, dan persetujuan ikut dihitung.
      for (final (nama, ubah) in <(String, Future<void> Function())>[
        ('foto', () => ketuk(tester, find.text('Pilih foto'))),
        ('konselor', () => ketuk(tester, find.byType(SwitchListTile))),
        ('persetujuan', () => ketuk(tester, _centangSetuju)),
      ]) {
        await _bukaTambah(tester);
        await ubah();
        await ketuk(tester, batal);
        expect(tanya, findsOneWidget, reason: nama);
        await ketuk(tester, buang);
        expect(_dialog, findsNothing, reason: nama);
      }
      expect(u.tulis.log, isEmpty);
    });

    testWidgets('mengubah: kembali ke isi yang tersimpan tidak dianggap perubahan (A-194)', (tester) async {
      await _pasang(tester);
      await _ketukDiBaris(tester, 'a2', 'Ubah');
      await isi(tester, _kolom('Jurusan'), 'Statistika');
      await isi(tester, _kolom('Jurusan'), 'Matematika ');
      await ketuk(tester, find.widgetWithText(TextButton, 'Batal'));
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(_dialog, findsNothing);

      await _ketukDiBaris(tester, 'a2', 'Ubah');
      await ketuk(tester, find.text('Hapus foto'));
      await ketuk(tester, find.widgetWithText(TextButton, 'Batal'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
    });
  });

  group('ubah', () {
    testWidgets('isian terisi, persetujuan tetap dan tanggalnya tampil, perubahan tersimpan', (tester) async {
      final u = await _pasang(tester);
      await _ketukDiBaris(tester, 'a2', 'Ubah');
      expect(_diDialog(find.text('Ubah data alumni')), findsOneWidget);
      expect(tester.widget<TextField>(_kolom('Nama')).controller!.text, 'Citra Lestari');
      expect(tester.widget<TextField>(_kolom('Nomor WhatsApp')).controller!.text, '081298765432');
      expect(find.text('Persetujuan dicatat ${formatTanggal(_setujuCitra)}.'), findsOneWidget);
      expect(_centangSetuju, findsNothing);
      expect(find.text('Foto tersimpan.'), findsOneWidget);
      expect(find.text('Ganti foto'), findsOneWidget);

      await isi(tester, _kolom('Jurusan'), 'Statistika');
      await ketuk(tester, find.byType(SwitchListTile));
      await ketuk(tester, _diDialog(find.widgetWithText(FilledButton, 'Simpan perubahan')));
      expect(_dialog, findsNothing);
      expect(u.tulis.log, ['ubah:a2'], reason: 'foto tetap: tidak ada unggah atau hapus berkas');
      final a2 = u.tulis.data['a2']!;
      expect(a2.jurusan, 'Statistika');
      expect(a2.konselor, isTrue);
      expect(a2.setuju, _setujuCitra);
      expect(a2.fotoPath, 'alumni/a2/foto-lama.jpg');
      expect(find.text('Perubahan disimpan.'), findsOneWidget);
      expect(_diBaris('a2', 'Konselor jurusan'), findsOneWidget);
    });

    testWidgets('hapus foto lama: berkas gagal dibersihkan menjadi peringatan, data tetap tersimpan', (tester) async {
      final u = await _pasang(tester);
      u.tulis.galat['hapusFoto'] = Exception('storage');
      await _ketukDiBaris(tester, 'a2', 'Ubah');
      await ketuk(tester, _diDialog(find.text('Hapus foto')));
      expect(find.text('Foto akan dihapus saat disimpan.'), findsOneWidget);
      expect(find.text('Pilih foto'), findsOneWidget);
      await ketuk(tester, _diDialog(find.widgetWithText(FilledButton, 'Simpan perubahan')));
      expect(u.tulis.log, ['ubah:a2', 'hapusFoto:alumni/a2/foto-lama.jpg']);
      expect(u.tulis.data['a2']!.fotoPath, isNull);
      expect(find.text(pesanFotoLamaTertinggal), findsOneWidget);
    });
  });

  group('foto', () {
    testWidgets('pilih foto: pratinjau, dipotong persegi dari berkas asli, lalu diunggah sebagai foto baru', (tester) async {
      final sisi = <int>[];
      final dipotong = <({Uint8List bytes, Potongan potong, int maksByte})>[];
      final u = await _pasang(
        tester,
        pilih: () async => (nama: 'saya.png', bytes: _png),
        perkecil: (bytes, {required sisiMaks}) async {
          sisi.add(sisiMaks);
          return (bytes: _jpeg, lebar: 400, tinggi: 300, tipe: 'image/jpeg');
        },
        persegi: (bytes, potong, {required maksByte}) async {
          dipotong.add((bytes: bytes, potong: potong, maksByte: maksByte));
          return (bytes: _jpeg, lebar: 1080, tinggi: 1080, tipe: 'image/jpeg');
        },
      );
      await _bukaTambah(tester);
      expect(find.text('Belum ada foto. Tanpa foto, inisial nama yang tampil.'), findsOneWidget);
      expect(find.byKey(const ValueKey('lihat-contoh-foto')), findsOneWidget);
      await ketuk(tester, find.byKey(const ValueKey('tombol-pilih-foto-alumni')));
      expect(sisi, [sisiPratinjauPotong], reason: 'pratinjau dialog potong');
      expect(dipotong.single.bytes, _png, reason: 'potongan diambil dari berkas asli, bukan pratinjau');
      expect(dipotong.single.potong, (x: 0.0, y: 0.0, sisi: 1.0));
      expect(dipotong.single.maksByte, Kontrak.batasAlumniFotoMaksByte - 1, reason: 'Storage menolak 1 MiB ke atas');
      expect(find.byKey(const ValueKey('pratinjau-foto-alumni')), findsOneWidget);
      expect(find.text('Ganti foto'), findsOneWidget);
      expect(find.text('Hapus foto'), findsOneWidget);
      expect(find.textContaining('Foto baru siap diunggah'), findsOneWidget);
      await _isiWajib(tester);
      await ketuk(tester, _centangSetuju);
      await ketuk(tester, _simpan);
      expect(u.tulis.log, ['unggahFoto:alumniBaru1', 'buat:alumniBaru1']);
      expect(u.tulis.data['alumniBaru1']!.fotoPath, 'alumni/alumniBaru1/foto-1.jpg');
    });

    testWidgets('ganti foto lama: unggah baru, simpan, lalu berkas lama dihapus', (tester) async {
      final u = await _pasang(
        tester,
        pilih: () async => (nama: 'baru.png', bytes: _png),
        perkecil: (bytes, {required sisiMaks}) async => (bytes: _jpeg, lebar: 400, tinggi: 300, tipe: 'image/jpeg'),
      );
      await _ketukDiBaris(tester, 'a2', 'Ubah');
      await ketuk(tester, _diDialog(find.text('Ganti foto')));
      await ketuk(tester, _diDialog(find.widgetWithText(FilledButton, 'Simpan perubahan')));
      expect(u.tulis.log, ['unggahFoto:a2', 'ubah:a2', 'hapusFoto:alumni/a2/foto-lama.jpg']);
      expect(u.tulis.data['a2']!.fotoPath, 'alumni/a2/foto-1.jpg', reason: 'berkas baru dari penyimpan palsu, bukan yang lama');
      expect(find.text('Perubahan disimpan.'), findsOneWidget);
    });

    testWidgets('foto ditolak: terlalu besar, bukan gambar, resolusi raksasa, atau masih di atas 1 MB', (tester) async {
      Object? lempar;
      Uint8List bytesPilihan = _png;
      FotoSiap hasil = (bytes: _jpeg, lebar: 1080, tinggi: 1080, tipe: 'image/jpeg');
      Object? galatPerkecil;
      final u = await _pasang(
        tester,
        pilih: () async {
          final g = lempar;
          if (g != null) throw g;
          return (nama: 'x', bytes: bytesPilihan);
        },
        perkecil: (bytes, {required sisiMaks}) async {
          final g = galatPerkecil;
          if (g != null) throw g;
          return (bytes: _jpeg, lebar: 400, tinggi: 300, tipe: 'image/jpeg');
        },
        persegi: (bytes, potong, {required maksByte}) async => hasil,
      );
      await _bukaTambah(tester);
      Future<String> coba() async {
        await ketuk(tester, find.byKey(const ValueKey('tombol-pilih-foto-alumni')));
        return tester.widget<Text>(find.byKey(const ValueKey('galat-foto-alumni'))).data!;
      }

      lempar = const BerkasFotoTerlaluBesar(30 * 1024 * 1024);
      expect(await coba(), 'Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.');
      lempar = null;
      bytesPilihan = Uint8List.fromList([1, 2, 3, 4]);
      expect(await coba(), 'Berkas harus berupa gambar JPEG, PNG, atau WebP.');
      bytesPilihan = _png;
      galatPerkecil = const FormatException('Resolusi foto terlalu tinggi. Pilih foto lain atau kecilkan ukurannya dulu.');
      expect(await coba(), 'Resolusi foto terlalu tinggi. Pilih foto lain atau kecilkan ukurannya dulu.');
      galatPerkecil = null;
      hasil = (bytes: Uint8List.fromList([..._jpeg, ...List.filled(Kontrak.batasAlumniFotoMaksByte - _jpeg.length, 0)]), lebar: 1080, tinggi: 1080, tipe: 'image/jpeg');
      expect(await coba(), 'Foto masih terlalu besar (maksimal 1 MB) meski sudah diperkecil. Coba foto lain.');
      expect(find.byKey(const ValueKey('pratinjau-foto-alumni')), findsNothing);
      expect(u.tulis.log, isEmpty);
    });

    testWidgets('selama foto diproses, isian dan tombol simpan nonaktif', (tester) async {
      final selesai = Completer<FotoSiap>();
      await _pasang(tester, pilih: () async => (nama: 'saya.png', bytes: _png), perkecil: (bytes, {required sisiMaks}) => selesai.future);
      await _bukaTambah(tester);
      await tester.tap(find.byKey(const ValueKey('tombol-pilih-foto-alumni')));
      await tester.pump();
      expect(find.text('Memproses foto'), findsOneWidget);
      expect(tester.widget<TextField>(_kolom('Nama')).enabled, isFalse);
      expect(tester.widget<FilledButton>(_simpan).onPressed, isNull);
      selesai.complete((bytes: _jpeg, lebar: 400, tinggi: 300, tipe: 'image/jpeg'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_kolom('Nama')).enabled, isTrue);
      expect(find.byKey(const ValueKey('pratinjau-foto-alumni')), findsOneWidget);
    });
  });

  group('hapus', () {
    testWidgets('konfirmasi menyebut nama; Batal tidak menghapus; Hapus menghapus dokumen', (tester) async {
      final u = await _pasang(tester);
      await _ketukDiBaris(tester, 'a3', 'Hapus');
      expect(find.text('Hapus dari daftar?'), findsOneWidget);
      expect(find.text('Dewi Anggraini akan dihapus dari daftar Konsultasi Jurusan dan tidak bisa dikembalikan.'), findsOneWidget);
      await ketuk(tester, find.widgetWithText(TextButton, 'Batal'));
      expect(u.tulis.log, isEmpty);
      expect(find.text('Dewi Anggraini'), findsOneWidget);

      await _ketukDiBaris(tester, 'a3', 'Hapus');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Hapus'));
      expect(u.tulis.log, ['hapus:a3'], reason: 'tanpa foto, tidak ada berkas yang dihapus');
      expect(find.text('Data dihapus.'), findsOneWidget);
      expect(find.text('Dewi Anggraini'), findsNothing);
      expect(find.text('Menampilkan 2 dari 2 orang.'), findsOneWidget);
    });

    testWidgets('berkas foto belum bisa dihapus: datanya tetap ada supaya bisa dihapus lagi (r8-31)', (tester) async {
      final u = await _pasang(tester);
      u.tulis.galat['hapusFoto'] = Exception('storage');
      await _ketukDiBaris(tester, 'a2', 'Hapus');
      expect(find.textContaining('beserta fotonya'), findsOneWidget);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Hapus'));
      expect(u.tulis.log, ['hapusFoto:alumni/a2/foto-lama.jpg']);
      expect(find.text('Penghapusan foto belum selesai. Periksa koneksi, lalu tekan Hapus lagi.'), findsOneWidget);
      expect(find.text('Citra Lestari'), findsOneWidget);
      u.tulis.galat.clear();
      await _ketukDiBaris(tester, 'a2', 'Hapus');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Hapus'));
      expect(find.text('Data dihapus.'), findsOneWidget);
      expect(find.text('Citra Lestari'), findsNothing);
    });

    testWidgets('galat hapus tampil sebagai pesan dan baris tetap ada', (tester) async {
      final u = await _pasang(tester);
      u.tulis.galat['hapus'] = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      await _ketukDiBaris(tester, 'a1', 'Hapus');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Hapus'));
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Budi Santoso'), findsOneWidget);
    });
  });

  group('keadaan', () {
    testWidgets('memuat', (tester) async {
      await _pasang(tester, isiRepo: false, tunggu: false);
      expect(find.text('Memuat daftar alumni'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('galat: pesan Indonesia dan Coba lagi memuat ulang', (tester) async {
      final u = await _pasang(tester, isiRepo: false, tunggu: false);
      u.repo.gagal(KunciRepo.alumni, const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      u.repo.isiAlumni(_awal());
      await tester.pumpAndSettle();
      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
    });

    testWidgets('kosong: penjelasan dan tombol tambah membuka form', (tester) async {
      await _pasang(tester, awal: const []);
      expect(find.text('Belum ada alumni'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Cari nama, kampus, jurusan, atau label'), findsNothing);
      expect(find.text('Tambah alumni'), findsNWidgets(2));
      await ketuk(tester, find.text('Tambah alumni').last);
      expect(_centangSetuju, findsOneWidget);
    });

    testWidgets('batas 300 orang: spanduk dan tombol tambah nonaktif', (tester) async {
      final banyak = [for (var i = 0; i < Kontrak.batasLimitAlumni; i++) _orang('x${i.toString().padLeft(3, '0')}', 'Orang ${i.toString().padLeft(3, '0')}')];
      await _pasang(tester, awal: banyak);
      expect(
        find.text('Daftar sudah mencapai 300 orang; data di atas batas ini tidak dimuat. Hapus data yang tidak dipakai sebelum menambah orang baru.'),
        findsOneWidget,
      );
      final tombol = find.ancestor(of: find.text('Tambah alumni'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
      expect(tester.widget<ButtonStyleButton>(tombol).onPressed, isNull);
      expect(find.text('Semua (300)'), findsOneWidget);
    });

    testWidgets('di bawah batas tidak ada spanduk', (tester) async {
      await _pasang(tester);
      expect(find.byKey(const ValueKey('alumni-penuh')), findsNothing);
    });
  });

  group('tanpa overflow', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('$lebar x $tinggi, skala teks $skala: daftar, form tambah bergalat, dan form ubah', (tester) async {
          await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          final h = await telusuriSemua(tester);
          expect(
            h.teks,
            containsAll([
              'Konsultasi Jurusan',
              'Tambah alumni',
              'Semua (3)',
              'Budi Santoso',
              'Konselor jurusan',
              'Citra Lestari',
              'Alumni Bimbel Ayo Kuliah 2024',
              'Dewi Anggraini',
              'Menampilkan 3 dari 3 orang.',
            ]),
          );

          await gulirKeAwal(tester);
          await _bukaTambah(tester);
          await ketuk(tester, _simpan);
          final t = await telusuriSemua(tester, gulir: _dialog);
          expect(
            t.teks,
            containsAll([
              'Tambah alumni',
              'Pilih foto',
              'Nama wajib diisi.',
              'Kontak (tidak wajib)',
              'Konselor jurusan',
              'Centang persetujuan ini sebelum menyimpan.',
              'Periksa lagi isian yang ditandai.',
              'Simpan',
            ]),
          );
          await ketuk(tester, _diDialog(find.text('Batal')));

          await _ketukDiBaris(tester, 'a2', 'Ubah');
          final ubah = await telusuriSemua(tester, gulir: _dialog);
          expect(ubah.teks, containsAll(['Ubah data alumni', 'Ganti foto', 'Persetujuan dicatat ${formatTanggal(_setujuCitra)}.', 'Simpan perubahan']));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
