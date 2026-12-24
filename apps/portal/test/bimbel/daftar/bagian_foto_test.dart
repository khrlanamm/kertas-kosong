import 'dart:async';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/lapor_foto.dart';
import 'package:portal/layanan/bimbel/pilih_foto.dart';
import 'package:portal/util/bimbel/gambar.dart';
import 'package:portal/util/bimbel/potong_persegi.dart';
import 'package:portal/widget/bimbel/foto_akun.dart';
import 'package:portal/widget/bimbel/panduan_foto.dart';
import 'package:portal/widget/bimbel/potong_foto.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import 'bantu_daftar.dart' show fotoAkunAda, fotoAkunKosong;

// Kolom "Foto profil" di formulir profil (satu-satunya tempat memilih foto): foto dibuat pratinjau, dipotong persegi di
// dialog, diperkecil dari berkas asli, lalu diserahkan ke formulir (pengirimannya saat profil disimpan); panduan foto dan
// contohnya; halaman yang ditinggalkan saat foto sedang diolah; berkas yang terlalu besar ditolak pemilih sebelum dibaca;
// dan foto berpiksel raksasa ditolak sebelum didekode.

final Uint8List _png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0, 0]);
final Uint8List _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4, 5, 6, 7, 8]);

FotoSiap _hasil() => (bytes: _jpeg, lebar: 1080, tinggi: 1080, tipe: 'image/jpeg');

FotoSiap _hasilPratinjau() => (bytes: _jpeg, lebar: 400, tinggi: 300, tipe: 'image/jpeg');

const Potongan _penuh = (x: 0.125, y: 0, sisi: 1);

Uint8List _u32(int n) => Uint8List.fromList([(n >> 24) & 0xff, (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff]);

/// PNG yang hanya berisi tanda tangan dan IHDR dengan ukuran [lebar] x [tinggi]: kecil dalam byte, raksasa dalam piksel.
Uint8List _pngRaksasa(int lebar, int tinggi) => Uint8List.fromList([..._png.sublist(0, 16), ..._u32(lebar), ..._u32(tinggi), 8, 2, 0, 0, 0]);

Finder get _tombol => find.byKey(const ValueKey('tombol-unggah-foto-akun'));
Finder get _pratinjau => find.byKey(const ValueKey('pratinjau-foto-akun'));
Finder get _galat => find.byKey(const ValueKey('galat-foto-akun-profil'));
Finder get _belumDisimpan => find.byKey(const ValueKey('foto-akun-belum-disimpan'));

/// Pencatat laporan `tahap/kode/ukuran`.
class _PelaporPalsu implements PelaporFoto {
  final List<String> isi = [];

  @override
  void catat({required String tahap, required String kode, int ukuran = 0, int percobaan = 1, Duration lama = Duration.zero}) => isi.add('$tahap/$kode/$ukuran');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Hasil pemasangan: callable palsu dan foto yang diserahkan kolom ke formulir.
class _Pasang {
  _Pasang(this.fungsi);

  final FakeFungsiBimbel fungsi;
  final _PelaporPalsu pelapor = _PelaporPalsu();
  final List<FotoSiap> dipilih = [];
  final List<bool> memproses = [];

  /// Argumen dialog potong: pratinjau yang ditampilkan dan sisi terpendek berkas asli.
  final List<({FotoSiap pratinjau, int? sisiTerpendek})> dialog = [];

  /// Argumen pemotong akhir: berkas, potongan, dan batas byte.
  final List<({Uint8List bytes, Potongan potong, int maksByte})> dipotong = [];
}

/// Pasang [KolomFotoProfil] dengan pemilih, pembuat pratinjau, dialog potong, dan pemotong palsu. [potong] = jawaban
/// dialog potong (null = dibatalkan); [dialogAsli] memakai dialog sungguhan. [fotoAkun] = jawaban `ambilFoto` aksi `akun`.
/// [tampil] false membuang kolomnya (halaman ditinggalkan).
Future<_Pasang> _pasang(
  WidgetTester tester, {
  PemilihFoto? pilih,
  PemerkecilFotoBersisi? pratinjau,
  PemotongFotoPersegi? persegi,
  Potongan? potong = _penuh,
  bool dialogAsli = false,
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
        pelaporFotoProvider.overrideWithValue(hasil.pelapor),
        pilihFotoProvider.overrideWithValue(pilih ?? () async => (nama: 'saya.png', bytes: _png)),
        siapkanFotoBersisiProvider.overrideWithValue(pratinjau ?? (_, {required sisiMaks}) async => _hasilPratinjau()),
        if (!dialogAsli)
          potongFotoProvider.overrideWithValue((context, {required pratinjau, sisiTerpendek}) async {
            hasil.dialog.add((pratinjau: pratinjau, sisiTerpendek: sisiTerpendek));
            return potong;
          }),
        siapkanFotoPersegiProvider.overrideWithValue((bytes, p, {required maksByte}) {
          hasil.dipotong.add((bytes: bytes, potong: p, maksByte: maksByte));
          return (persegi ?? (_, _, {required maksByte}) async => _hasil())(bytes, p, maksByte: maksByte);
        }),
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
    testWidgets('pratinjau, dialog potong, potongan dari berkas asli, lalu diserahkan ke formulir; belum dikirim ke server', (tester) async {
      final p = await _pasang(tester);
      await _ketukPilih(tester);
      expect(p.dialog.single.pratinjau, _hasilPratinjau());
      expect(p.dipotong.single.bytes, _png, reason: 'potongan diambil dari berkas asli, bukan dari pratinjau');
      expect(p.dipotong.single.potong, _penuh);
      expect(p.dipotong.single.maksByte, Kontrak.batasFotoMaksByte);
      expect(p.dipilih.single.bytes, _jpeg);
      expect(p.memproses, [true, false, true, false], reason: 'tidak memproses selama dialog potong terbuka');
      expect(_pratinjau, findsOneWidget);
      expect(_belumDisimpan, findsOneWidget);
      expect(find.text('Ganti foto'), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunSimpan), isEmpty);
    });

    testWidgets('dibatalkan: tidak ada galat dan tidak ada yang diserahkan', (tester) async {
      final p = await _pasang(tester, pilih: () async => null);
      await _ketukPilih(tester);
      expect(p.dipilih, isEmpty);
      expect(p.dialog, isEmpty);
      expect(_galat, findsNothing);
    });

    testWidgets('batal di dialog potong: foto tidak dipotong dan tidak diserahkan, tombol kembali aktif', (tester) async {
      final p = await _pasang(tester, potong: null);
      await _ketukPilih(tester);
      expect(p.dialog, hasLength(1));
      expect(p.dipotong, isEmpty);
      expect(p.dipilih, isEmpty);
      expect(_galat, findsNothing);
      expect(p.memproses.last, isFalse);
      expect(tester.widget<OutlinedButton>(_tombol).onPressed, isNotNull);
    });

    testWidgets('dialog potong menerima sisi terpendek berkas asli dari header', (tester) async {
      final p = await _pasang(tester, pilih: () async => (nama: 'ponsel.png', bytes: _pngRaksasa(4032, 3024)));
      await _ketukPilih(tester);
      expect(p.dialog.single.sisiTerpendek, 3024);
    });

    testWidgets('dialog potong sungguhan: Pakai foto menyerahkan potongan awal (persegi terbesar)', (tester) async {
      final p = await _pasang(tester, dialogAsli: true);
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text('Potong foto'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pakai-potong-foto')));
      await tester.pumpAndSettle();
      // Pratinjau 400 x 300: persegi 300 di tengah.
      expect(p.dipotong.single.potong, (x: 0.125, y: 0.0, sisi: 1.0));
      expect(p.dipilih, hasLength(1));
    });

    testWidgets('berkas bukan gambar ditolak dengan pesan jelas', (tester) async {
      final p = await _pasang(tester, pilih: () async => (nama: 'a.txt', bytes: Uint8List.fromList([1, 2, 3])));
      await _ketukPilih(tester);
      expect(find.text('Berkas harus berupa gambar JPEG, PNG, atau WebP.'), findsOneWidget);
      expect(p.dipilih, isEmpty);
    });

    testWidgets('hasil di atas 1,5 MB tetap ditolak dengan pesan jelas', (tester) async {
      final besar = Uint8List(Kontrak.batasFotoMaksByte + 1);
      final p = await _pasang(tester, persegi: (_, _, {required maksByte}) async => (bytes: besar, lebar: 1080, tinggi: 1080, tipe: 'image/jpeg'));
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

  group('halaman ditinggalkan saat foto sedang diolah', () {
    testWidgets('saat pratinjau dibuat: tidak ada galat setState sesudah dispose, dialog tidak dibuka', (tester) async {
      final tunggu = Completer<FotoSiap>();
      final tampil = ValueNotifier(true);
      final p = await _pasang(tester, pratinjau: (_, {required sisiMaks}) => tunggu.future, tampil: tampil);
      await tester.tap(_tombol);
      await tester.pump();
      expect(find.text('Memproses foto'), findsOneWidget);
      tampil.value = false;
      await tester.pump();
      tunggu.complete(_hasilPratinjau());
      await tester.pumpAndSettle();
      expect(p.dialog, isEmpty);
      expect(p.dipilih, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('saat potongan diperkecil: tidak ada galat setState sesudah dispose, dan foto tidak diserahkan', (tester) async {
      final tunggu = Completer<FotoSiap>();
      final tampil = ValueNotifier(true);
      final p = await _pasang(tester, persegi: (_, _, {required maksByte}) => tunggu.future, tampil: tampil);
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
        pratinjau: (_, {required sisiMaks}) async {
          diperkecil++;
          return _hasilPratinjau();
        },
      );
      await _ketukPilih(tester);
      expect(find.text(pesan), findsOneWidget);
      expect(diperkecil, 0);
      expect(p.dipilih, isEmpty);
      expect(p.pelapor.isi, ['pilih/terlalu-besar/${masukanMaksByte + 1}']);
    });

    testWidgets('berkas yang sudah terbaca tetapi lebih dari 20 MB tetap ditolak dengan pesan yang sama', (tester) async {
      final besar = Uint8List(masukanMaksByte + 1)..setRange(0, _png.length, _png);
      await _pasang(tester, pilih: () async => (nama: 'a.png', bytes: besar));
      await _ketukPilih(tester);
      expect(find.text(pesan), findsOneWidget);
    });
  });

  group('panduan foto', () {
    testWidgets('poin panduan: gaya bebas, wajah jelas, tidak terlalu dekat; tidak lagi meminta foto formal', (tester) async {
      await _pasang(tester);
      expect(find.text('Gaya bebas, tidak harus formal. Latar tidak harus polos.'), findsOneWidget);
      expect(find.textContaining('Jangan terlalu dekat'), findsOneWidget);
      expect(find.textContaining('panitia minta izinmu dulu'), findsOneWidget);
      expect(find.textContaining('foto formal'), findsNothing);
      expect(find.textContaining('latar polos'), findsNothing);
    });

    testWidgets('Lihat contoh foto: empat contoh pas, empat kurang pas, kredit, lalu ditutup', (tester) async {
      await _pasang(tester);
      await tester.tap(find.byKey(const ValueKey('lihat-contoh-foto')));
      await tester.pumpAndSettle();
      expect(find.text('Contoh yang pas'), findsOneWidget);
      expect(find.text('Kurang pas'), findsOneWidget);
      for (final c in [...contohFotoPas, ...contohFotoKurang]) {
        expect(find.byKey(ValueKey('contoh-${c.aset.split('/').last}')), findsOneWidget);
        expect(find.text(c.keterangan), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('kredit-contoh-foto')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tutup-contoh-foto')));
      await tester.pumpAndSettle();
      expect(find.text('Contoh yang pas'), findsNothing);
    });

    testWidgets('Lihat contoh foto: fokus awal di Mengerti, jadi Escape dari papan ketik menutupnya', (tester) async {
      await _pasang(tester);
      await tester.tap(find.byKey(const ValueKey('lihat-contoh-foto')));
      await tester.pumpAndSettle();
      expect(Focus.of(tester.element(find.text('Mengerti'))).hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Contoh yang pas'), findsNothing);
    });

    test('setiap foto contoh ada di folder aset dan tercantum di SUMBER.txt', () {
      final sumber = File('assets/contoh-foto/SUMBER.txt').readAsStringSync();
      for (final c in [...contohFotoPas, ...contohFotoKurang]) {
        expect(File(c.aset).existsSync(), isTrue, reason: c.aset);
        expect(sumber, contains(c.aset.split('/').last));
      }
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
      final p = await _pasang(
        tester,
        pilih: () async => (nama: 'foto-sangat-besar.png', bytes: _pngRaksasa(30000, 30000)),
        pratinjau: (b, {required sisiMaks}) => siapkanFoto(b, sisiMaks: sisiMaks),
      );
      await _ketukPilih(tester);
      expect(find.text(pesanFotoTerlaluBanyakPiksel), findsOneWidget);
      expect(p.dipilih, isEmpty);
      expect(p.pelapor.isi.single, startsWith('potong/piksel/'));
    });

    testWidgets('foto ponsel biasa (4032 x 3024) dipakai', (tester) async {
      final p = await _pasang(
        tester,
        pilih: () async => (nama: 'ponsel.png', bytes: _pngRaksasa(4032, 3024)),
        pratinjau: (b, {required sisiMaks}) => siapkanFoto(b, sisiMaks: sisiMaks),
        persegi: (b, potong, {required maksByte}) => siapkanFoto(b, sisiMaks: sisiFotoPersegi, potong: potong, maksByte: maksByte),
      );
      await _ketukPilih(tester);
      expect(find.text(pesanFotoTerlaluBanyakPiksel), findsNothing);
      expect(p.dipilih, hasLength(1));
      expect(p.pelapor.isi, isEmpty);
    });
  });
}
