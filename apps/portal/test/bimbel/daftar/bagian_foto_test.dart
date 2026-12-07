import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/pilih_foto.dart';
import 'package:portal/util/bimbel/gambar.dart';
import 'package:portal/widget/bimbel/foto_akun.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import 'bantu_daftar.dart' show fotoAkunAda, fotoAkunKosong;

// Kolom "Foto profil" di formulir profil (satu-satunya tempat memilih foto): foto diperkecil di browser dan diserahkan ke
// formulir (pengirimannya saat profil disimpan); halaman yang ditinggalkan saat foto sedang diperkecil; berkas yang
// terlalu besar ditolak pemilih sebelum dibaca; dan foto berpiksel raksasa ditolak sebelum didekode.

final Uint8List _png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0, 0]);
final Uint8List _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4, 5, 6, 7, 8]);

FotoSiap _hasil() => (bytes: _jpeg, lebar: 1000, tinggi: 1000, tipe: 'image/jpeg');

Uint8List _u32(int n) => Uint8List.fromList([(n >> 24) & 0xff, (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff]);

/// PNG yang hanya berisi tanda tangan dan IHDR dengan ukuran [lebar] x [tinggi]: kecil dalam byte, raksasa dalam piksel.
Uint8List _pngRaksasa(int lebar, int tinggi) => Uint8List.fromList([..._png.sublist(0, 16), ..._u32(lebar), ..._u32(tinggi), 8, 2, 0, 0, 0]);

Finder get _tombol => find.byKey(const ValueKey('tombol-unggah-foto-akun'));
Finder get _pratinjau => find.byKey(const ValueKey('pratinjau-foto-akun'));
Finder get _galat => find.byKey(const ValueKey('galat-foto-akun-profil'));
Finder get _belumDisimpan => find.byKey(const ValueKey('foto-akun-belum-disimpan'));

/// Hasil pemasangan: callable palsu dan foto yang diserahkan kolom ke formulir.
class _Pasang {
  _Pasang(this.fungsi);

  final FakeFungsiBimbel fungsi;
  final List<FotoSiap> dipilih = [];
  final List<bool> memproses = [];
}

/// Pasang [KolomFotoProfil] dengan pemilih dan pemerkecil palsu. [fotoAkun] = jawaban `ambilFoto` aksi `akun`. [tampil]
/// false membuang kolomnya (halaman ditinggalkan).
Future<_Pasang> _pasang(
  WidgetTester tester, {
  PemilihFoto? pilih,
  PemerkecilFoto? perkecil,
  ValueNotifier<bool>? tampil,
  Map<String, Object?> fotoAkun = fotoAkunKosong,
  FakeFungsiBimbel? fungsi,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final f = fungsi ?? FakeFungsiBimbel();
  if (!f.diprogram(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun)) f.atur(Kontrak.callableAmbilFoto, fotoAkun, aksi: Kontrak.aksiAmbilFotoAkun);
  final hasil = _Pasang(f);
  final bolehTampil = tampil ?? ValueNotifier(true);
  FotoSiap? pilihan;
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        fungsiBimbelProvider.overrideWithValue(f),
        pilihFotoProvider.overrideWithValue(pilih ?? () async => (nama: 'saya.png', bytes: _png)),
        siapkanFotoProvider.overrideWithValue(perkecil ?? (_) async => _hasil()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ValueListenableBuilder<bool>(
              valueListenable: bolehTampil,
              builder: (context, ada, _) => ada
                  ? StatefulBuilder(
                      builder: (context, setState) => KolomFotoProfil(
                        pilihan: pilihan,
                        onPilih: (v) {
                          hasil.dipilih.add(v);
                          setState(() => pilihan = v);
                        },
                        onMemproses: hasil.memproses.add,
                      ),
                    )
                  : const SizedBox(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return hasil;
}

Future<void> _ketukPilih(WidgetTester tester) async {
  await tester.tap(_tombol);
  await tester.pumpAndSettle();
}

void main() {
  group('keadaan foto di profil', () {
    testWidgets('belum ada: Unggah foto', (tester) async {
      await _pasang(tester);
      expect(find.text('Unggah foto'), findsOneWidget);
      expect(find.byKey(const ValueKey('foto-akun-kosong')), findsOneWidget);
      expect(_pratinjau, findsNothing);
    });

    testWidgets('sudah ada: pratinjau dan Ganti foto', (tester) async {
      await _pasang(tester, fotoAkun: fotoAkunAda);
      expect(find.text('Ganti foto'), findsOneWidget);
      expect(_pratinjau, findsOneWidget);
    });

    testWidgets('gagal dimuat: pesan dan Coba lagi memuat ulang', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiAmbilFotoAkun);
      await _pasang(tester, fungsi: fungsi);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      fungsi.atur(Kontrak.callableAmbilFoto, fotoAkunAda, aksi: Kontrak.aksiAmbilFotoAkun);
      await tester.tap(find.byKey(const ValueKey('coba-lagi-foto-akun')));
      await tester.pumpAndSettle();
      expect(_pratinjau, findsOneWidget);
    });
  });

  group('memilih foto', () {
    testWidgets('foto diperkecil lalu diserahkan ke formulir; belum dikirim ke server', (tester) async {
      final p = await _pasang(tester);
      await _ketukPilih(tester);
      expect(p.dipilih.single.bytes, _jpeg);
      expect(p.memproses, [true, false]);
      expect(_pratinjau, findsOneWidget);
      expect(_belumDisimpan, findsOneWidget);
      expect(find.text('Ganti foto'), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunSimpan), isEmpty);
    });

    testWidgets('dibatalkan: tidak ada galat dan tidak ada yang diserahkan', (tester) async {
      final p = await _pasang(tester, pilih: () async => null);
      await _ketukPilih(tester);
      expect(p.dipilih, isEmpty);
      expect(_galat, findsNothing);
    });

    testWidgets('berkas bukan gambar ditolak dengan pesan jelas', (tester) async {
      final p = await _pasang(tester, pilih: () async => (nama: 'a.txt', bytes: Uint8List.fromList([1, 2, 3])));
      await _ketukPilih(tester);
      expect(find.text('Berkas harus berupa gambar JPEG, PNG, atau WebP.'), findsOneWidget);
      expect(p.dipilih, isEmpty);
    });

    testWidgets('hasil di atas 1,5 MB tetap ditolak dengan pesan jelas', (tester) async {
      final besar = Uint8List(Kontrak.batasFotoMaksByte + 1);
      final p = await _pasang(tester, perkecil: (_) async => (bytes: besar, lebar: 1000, tinggi: 1000, tipe: 'image/jpeg'));
      await _ketukPilih(tester);
      expect(find.text(pesanFotoProfilBesar), findsOneWidget);
      expect(p.dipilih, isEmpty);
    });

    testWidgets('di luar web pemilih tidak tersedia: pesan ramah, bukan galat', (tester) async {
      await _pasang(tester, pilih: () async => throw UnsupportedError('x'));
      await _ketukPilih(tester);
      expect(find.textContaining('Buka portal lewat browser.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('halaman ditinggalkan saat foto sedang diperkecil', () {
    testWidgets('tidak ada galat setState sesudah dispose, dan foto tidak diserahkan', (tester) async {
      final tunggu = Completer<FotoSiap>();
      final tampil = ValueNotifier(true);
      final p = await _pasang(tester, perkecil: (_) => tunggu.future, tampil: tampil);
      await tester.tap(_tombol);
      await tester.pump();
      expect(find.text('Memproses foto'), findsOneWidget);
      tampil.value = false;
      await tester.pump();
      tunggu.complete(_hasil());
      await tester.pumpAndSettle();
      expect(p.dipilih, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pemilih foto gagal sesudah halaman ditinggalkan: tetap tanpa galat', (tester) async {
      final tunggu = Completer<BerkasFoto?>();
      final tampil = ValueNotifier(true);
      await _pasang(tester, pilih: () => tunggu.future, tampil: tampil);
      await tester.tap(_tombol);
      await tester.pump();
      tampil.value = false;
      await tester.pump();
      tunggu.completeError(StateError('gagal'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('berkas terlalu besar', () {
    const pesan = 'Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.';

    testWidgets('pemilih menolak sebelum membaca: pesan Indonesia, tanpa memperkecil', (tester) async {
      var diperkecil = 0;
      final p = await _pasang(
        tester,
        pilih: () async => throw const BerkasFotoTerlaluBesar(masukanMaksByte + 1),
        perkecil: (_) async {
          diperkecil++;
          return _hasil();
        },
      );
      await _ketukPilih(tester);
      expect(find.text(pesan), findsOneWidget);
      expect(diperkecil, 0);
      expect(p.dipilih, isEmpty);
    });

    testWidgets('berkas yang sudah terbaca tetapi lebih dari 20 MB tetap ditolak dengan pesan yang sama', (tester) async {
      final besar = Uint8List(masukanMaksByte + 1)..setRange(0, _png.length, _png);
      await _pasang(tester, pilih: () async => (nama: 'a.png', bytes: besar));
      await _ketukPilih(tester);
      expect(find.text(pesan), findsOneWidget);
    });
  });

  group('bacaBerkasFoto (dipakai pemilih web)', () {
    test('lebih dari batas: ditolak tanpa memanggil pembaca isi', () async {
      var dibaca = 0;
      Future<Uint8List> baca() async {
        dibaca++;
        return _png;
      }

      await expectLater(
        bacaBerkasFoto(nama: 'video.mp4', ukuran: masukanMaksByte + 1, baca: baca),
        throwsA(isA<BerkasFotoTerlaluBesar>()),
      );
      expect(dibaca, 0);
    });

    test('tepat di batas dan di bawahnya: dibaca', () async {
      var dibaca = 0;
      Future<Uint8List> baca() async {
        dibaca++;
        return _png;
      }

      final a = await bacaBerkasFoto(nama: 'a.png', ukuran: masukanMaksByte, baca: baca);
      final b = await bacaBerkasFoto(nama: 'b.png', ukuran: 1024, baca: baca);
      expect(a.bytes, _png);
      expect(b.nama, 'b.png');
      expect(dibaca, 2);
    });

    test('galat pembacaan diteruskan', () async {
      await expectLater(bacaBerkasFoto(nama: 'a.png', ukuran: 10, baca: () async => throw StateError('gagal baca')), throwsStateError);
    });
  });

  group('foto berpiksel raksasa', () {
    testWidgets('PNG 30000 x 30000 ditolak sebelum didekode dengan pesan yang jelas', (tester) async {
      // Pemerkecil sungguhan (di VM tanpa kanvas, jadi bila lolos ia mengembalikan berkas apa adanya).
      final p = await _pasang(tester, pilih: () async => (nama: 'foto-sangat-besar.png', bytes: _pngRaksasa(30000, 30000)), perkecil: siapkanFoto);
      await _ketukPilih(tester);
      expect(find.text(pesanFotoTerlaluBanyakPiksel), findsOneWidget);
      expect(p.dipilih, isEmpty);
    });

    testWidgets('foto ponsel biasa (4032 x 3024) dipakai', (tester) async {
      final p = await _pasang(tester, pilih: () async => (nama: 'ponsel.png', bytes: _pngRaksasa(4032, 3024)), perkecil: siapkanFoto);
      await _ketukPilih(tester);
      expect(find.text(pesanFotoTerlaluBanyakPiksel), findsNothing);
      expect(p.dipilih, hasLength(1));
    });
  });
}
