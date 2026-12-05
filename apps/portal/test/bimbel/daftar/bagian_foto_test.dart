import 'dart:async';
import 'dart:convert';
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
import 'bantu_daftar.dart' show fotoAkunAda, fotoAkunBisaAdopsi, fotoAkunKosong;

// Bagian "Foto formal" di halaman Profil (satu-satunya tempat mengunggah foto formal): unggah, ganti, dan pakai foto
// pendaftaran sebelumnya lewat `ambilFoto` aksi `akunSimpan` dan `akunAdopsi`; halaman yang ditinggalkan saat foto sedang
// diperkecil; berkas yang terlalu besar ditolak pemilih sebelum dibaca; dan foto berpiksel raksasa ditolak sebelum didekode.

final Uint8List _png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0, 0]);
final Uint8List _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4, 5, 6, 7, 8]);

FotoSiap _hasil() => (bytes: _jpeg, lebar: 1000, tinggi: 1000, tipe: 'image/jpeg');

Uint8List _u32(int n) => Uint8List.fromList([(n >> 24) & 0xff, (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff]);

/// PNG yang hanya berisi tanda tangan dan IHDR dengan ukuran [lebar] x [tinggi]: kecil dalam byte, raksasa dalam piksel.
Uint8List _pngRaksasa(int lebar, int tinggi) => Uint8List.fromList([..._png.sublist(0, 16), ..._u32(lebar), ..._u32(tinggi), 8, 2, 0, 0, 0]);

Finder get _tombol => find.byKey(const ValueKey('tombol-unggah-foto-akun'));
Finder get _pratinjau => find.byKey(const ValueKey('pratinjau-foto-akun'));
Finder get _galat => find.byKey(const ValueKey('galat-foto-akun-profil'));

List<PanggilanFungsi> _simpan(FakeFungsiBimbel f) => f.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunSimpan);

/// Pasang [BagianFotoAkun] dengan pemilih dan pemerkecil palsu. [fotoAkun] = jawaban `ambilFoto` aksi `akun`; aksi
/// `akunSimpan` dan `akunAdopsi` menjawab `{disinkron: 1}` kecuali [fungsi] sudah memprogramnya. [tampil] false membuang
/// bagian foto (halaman ditinggalkan).
Future<FakeFungsiBimbel> _pasang(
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
  for (final aksi in [Kontrak.aksiAmbilFotoAkunSimpan, Kontrak.aksiAmbilFotoAkunAdopsi]) {
    if (!f.diprogram(Kontrak.callableAmbilFoto, aksi: aksi)) f.atur(Kontrak.callableAmbilFoto, {'disinkron': 1}, aksi: aksi);
  }
  final bolehTampil = tampil ?? ValueNotifier(true);
  await tester.pumpWidget(
    ProviderScope(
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
              builder: (context, ada, _) => ada ? const BagianFotoAkun() : const SizedBox(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return f;
}

void main() {
  group('keadaan foto di profil', () {
    testWidgets('belum ada: Unggah foto formal, tanpa pilihan foto pendaftaran sebelumnya', (tester) async {
      await _pasang(tester);
      expect(find.text('Unggah foto formal'), findsOneWidget);
      expect(find.text('Ganti foto formal'), findsNothing);
      expect(find.text('Pakai foto pendaftaran sebelumnya'), findsNothing);
      expect(_pratinjau, findsNothing);
      expect(find.textContaining('dipakai untuk setiap pendaftaran bimbel'), findsOneWidget);
      expect(find.textContaining('hanya bisa diganti di sini'), findsOneWidget);
    });

    testWidgets('sudah ada: pratinjau dan Ganti foto formal', (tester) async {
      await _pasang(tester, fotoAkun: fotoAkunAda);
      expect(_pratinjau, findsOneWidget);
      expect(find.text('Ganti foto formal'), findsOneWidget);
      expect(find.text('Unggah foto formal'), findsNothing);
      expect(find.text('Pakai foto pendaftaran sebelumnya'), findsNothing);
    });

    testWidgets('gagal dimuat: pesan dan Coba lagi memuat ulang', (tester) async {
      final f = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiAmbilFotoAkun);
      await _pasang(tester, fungsi: f);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      f.atur(Kontrak.callableAmbilFoto, fotoAkunAda, aksi: Kontrak.aksiAmbilFotoAkun);
      await tester.tap(find.byKey(const ValueKey('coba-lagi-foto-akun')));
      await tester.pumpAndSettle();
      expect(_pratinjau, findsOneWidget);
    });
  });

  group('unggah dan ganti', () {
    testWidgets('unggah: foto diperkecil lalu dikirim lewat akunSimpan, dimuat ulang, dan snackbar Foto formal tersimpan.', (tester) async {
      final selesai = Completer<FotoSiap>();
      final f = await _pasang(tester, perkecil: (_) => selesai.future);
      await tester.tap(_tombol);
      await tester.pump();
      expect(find.text('Memproses foto'), findsOneWidget);
      // Server sudah menyimpan: muatan ulang menjawab foto ada.
      f.atur(Kontrak.callableAmbilFoto, fotoAkunAda, aksi: Kontrak.aksiAmbilFotoAkun);
      selesai.complete(_hasil());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_simpan(f).single.data, {
        'aksi': Kontrak.aksiAmbilFotoAkunSimpan,
        'foto': {'tipe': 'image/jpeg', 'base64': base64Encode(_jpeg)},
      });
      expect(find.text('Foto formal tersimpan.'), findsOneWidget);
      expect(f.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun), hasLength(2));
      expect(_pratinjau, findsOneWidget);
      expect(find.text('Ganti foto formal'), findsOneWidget);
    });

    testWidgets('ganti: foto yang sudah ada diganti dengan aksi yang sama', (tester) async {
      final f = await _pasang(tester, fotoAkun: fotoAkunAda);
      await tester.tap(find.text('Ganti foto formal'));
      await tester.pumpAndSettle();
      expect(_simpan(f), hasLength(1));
      expect((_simpan(f).single.data['foto'] as Map)['base64'], base64Encode(_jpeg));
    });

    testWidgets('dibatalkan: tidak ada galat dan tidak ada yang dikirim', (tester) async {
      final f = await _pasang(tester, pilih: () async => null);
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(_galat, findsNothing);
      expect(_simpan(f), isEmpty);
    });

    testWidgets('galat server ditampilkan apa adanya', (tester) async {
      final f = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'invalid-argument', pesan: 'Foto formal tidak valid.'), aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _pasang(tester, fungsi: f);
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(_galat).data, 'Foto formal tidak valid.');
      expect(find.text('Foto formal tersimpan.'), findsNothing);
      expect(tester.widget<OutlinedButton>(_tombol).onPressed, isNotNull);
    });

    testWidgets('berkas bukan gambar ditolak dengan pesan jelas tanpa dikirim', (tester) async {
      final f = await _pasang(tester, pilih: () async => (nama: 'catatan.txt', bytes: Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])));
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text('Berkas harus berupa gambar JPEG, PNG, atau WebP.'), findsOneWidget);
      expect(_simpan(f), isEmpty);
    });

    testWidgets('hasil di atas 1,5 MB tetap ditolak dengan pesan jelas', (tester) async {
      final f = await _pasang(tester, perkecil: (_) async => (bytes: Uint8List(Kontrak.batasFotoMaksByte + 1), lebar: 1000, tinggi: 1000, tipe: 'image/jpeg'));
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.textContaining('Foto masih terlalu besar (maksimal 1,5 MB)'), findsOneWidget);
      expect(_simpan(f), isEmpty);
    });

    testWidgets('di luar web pemilih tidak tersedia: pesan ramah, bukan galat', (tester) async {
      await _pasang(tester, pilih: () async => throw UnsupportedError('bukan web'));
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.textContaining('Buka portal lewat browser'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('pakai foto pendaftaran sebelumnya', () {
    testWidgets('hanya tampil bila belum ada dan bisa diadopsi; memanggil akunAdopsi lalu memuat ulang', (tester) async {
      final f = await _pasang(tester, fotoAkun: fotoAkunBisaAdopsi);
      expect(find.text('Pakai foto pendaftaran sebelumnya'), findsOneWidget);
      expect(find.text('Unggah foto formal'), findsOneWidget);
      f.atur(Kontrak.callableAmbilFoto, fotoAkunAda, aksi: Kontrak.aksiAmbilFotoAkun);
      await tester.tap(find.text('Pakai foto pendaftaran sebelumnya'));
      await tester.pumpAndSettle();
      expect(f.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunAdopsi).single.data, {'aksi': Kontrak.aksiAmbilFotoAkunAdopsi});
      expect(find.text('Foto formal tersimpan.'), findsOneWidget);
      expect(_pratinjau, findsOneWidget);
      expect(find.text('Pakai foto pendaftaran sebelumnya'), findsNothing);
      expect(_simpan(f), isEmpty);
    });

    testWidgets('galat server (foto lama tidak ditemukan) ditampilkan', (tester) async {
      final f = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAmbilFoto, const GalatBimbel(kode: 'not-found', pesan: 'Foto lama tidak ditemukan.'), aksi: Kontrak.aksiAmbilFotoAkunAdopsi);
      await _pasang(tester, fungsi: f, fotoAkun: fotoAkunBisaAdopsi);
      await tester.tap(find.text('Pakai foto pendaftaran sebelumnya'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(_galat).data, 'Foto lama tidak ditemukan.');
    });
  });

  group('halaman ditinggalkan saat foto sedang diperkecil', () {
    testWidgets('tidak ada galat setState sesudah dispose, dan foto tidak dikirim', (tester) async {
      final selesai = Completer<FotoSiap>();
      final tampil = ValueNotifier(true);
      final f = await _pasang(tester, perkecil: (_) => selesai.future, tampil: tampil);

      await tester.tap(_tombol);
      await tester.pump();
      expect(find.text('Memproses foto'), findsOneWidget);

      tampil.value = false; // pengguna menekan Kembali selama foto diperkecil
      await tester.pump();
      expect(find.byType(BagianFotoAkun), findsNothing);

      selesai.complete(_hasil());
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(_simpan(f), isEmpty, reason: 'bagian foto sudah dibuang, jadi hasilnya tidak dikirim');
    });

    testWidgets('pemilih foto gagal sesudah halaman ditinggalkan: tetap tanpa galat', (tester) async {
      final dipilih = Completer<BerkasFoto?>();
      final tampil = ValueNotifier(true);
      await _pasang(tester, pilih: () => dipilih.future, tampil: tampil);
      await tester.tap(_tombol);
      await tester.pump();
      tampil.value = false;
      await tester.pump();
      dipilih.completeError(StateError('pemilih ditutup'));
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('berkas terlalu besar', () {
    testWidgets('pemilih menolak sebelum membaca: pesan Indonesia, tanpa memperkecil, tanpa dikirim', (tester) async {
      var diperkecil = 0;
      final f = await _pasang(
        tester,
        pilih: () async => throw const BerkasFotoTerlaluBesar(300 * 1024 * 1024),
        perkecil: (b) async {
          diperkecil++;
          return _hasil();
        },
      );
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text('Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.'), findsOneWidget);
      expect(diperkecil, 0);
      expect(_simpan(f), isEmpty);
      expect(tester.takeException(), isNull);
      // Tombol aktif lagi supaya pengguna bisa memilih foto lain.
      expect(tester.widget<OutlinedButton>(_tombol).onPressed, isNotNull);
    });

    testWidgets('berkas yang sudah terbaca tetapi lebih dari 20 MB tetap ditolak dengan pesan yang sama', (tester) async {
      await _pasang(tester, pilih: () async => (nama: 'besar.png', bytes: Uint8List(masukanMaksByte + 1)..setRange(0, 8, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])));
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text('Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.'), findsOneWidget);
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
        throwsA(isA<BerkasFotoTerlaluBesar>().having((e) => e.ukuran, 'ukuran', masukanMaksByte + 1)),
      );
      expect(dibaca, 0, reason: 'arrayBuffer tidak boleh dipanggil untuk berkas besar');
    });

    test('tepat di batas dan di bawahnya: dibaca', () async {
      var dibaca = 0;
      Future<Uint8List> baca() async {
        dibaca++;
        return _png;
      }

      final a = await bacaBerkasFoto(nama: 'a.png', ukuran: masukanMaksByte, baca: baca);
      final b = await bacaBerkasFoto(nama: 'b.png', ukuran: 1024, baca: baca);
      expect(a.nama, 'a.png');
      expect(b.bytes, _png);
      expect(dibaca, 2);
    });

    test('galat pembacaan diteruskan', () async {
      await expectLater(bacaBerkasFoto(nama: 'a.png', ukuran: 10, baca: () async => throw StateError('gagal baca')), throwsStateError);
    });
  });

  group('foto berpiksel raksasa', () {
    testWidgets('PNG 30000 x 30000 ditolak sebelum didekode dengan pesan yang jelas', (tester) async {
      // Pemerkecil sungguhan (di VM tanpa kanvas, jadi bila lolos ia mengembalikan berkas apa adanya).
      final f = await _pasang(tester, pilih: () async => (nama: 'foto-sangat-besar.png', bytes: _pngRaksasa(30000, 30000)), perkecil: siapkanFoto);
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text(pesanFotoTerlaluBanyakPiksel), findsOneWidget);
      expect(_simpan(f), isEmpty);
    });

    testWidgets('foto ponsel biasa (4032 x 3024) dipakai', (tester) async {
      final f = await _pasang(tester, pilih: () async => (nama: 'ponsel.png', bytes: _pngRaksasa(4032, 3024)), perkecil: siapkanFoto);
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text(pesanFotoTerlaluBanyakPiksel), findsNothing);
      expect(_simpan(f), hasLength(1));
    });
  });
}
