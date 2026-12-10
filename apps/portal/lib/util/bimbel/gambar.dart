import 'dart:math' as math;
import 'dart:typed_data';

import '../../data/bimbel/kontrak.dart';
import 'dimensi_gambar.dart';
import 'gambar_stub.dart' if (dart.library.js_interop) 'gambar_web.dart' as platform;
import 'potong_persegi.dart';

/// Pembantu Foto Profil dan gambar unggahan lain (kontrak bagian 3 dan 10): foto diperkecil di browser sebelum diunggah.
/// Bagian murni ada di sini; pengolahan piksel ada di `gambar_web.dart` (web) dan `gambar_stub.dart` (lainnya).

/// Hasil [siapkanFoto]. [lebar] dan [tinggi] bernilai 0 bila tidak diketahui (platform tanpa pengolah gambar).
typedef FotoSiap = ({Uint8List bytes, int lebar, int tinggi, String tipe});

/// Sisi terpanjang foto bawaan (piksel).
const int sisiMaksBawaan = 1000;

/// Mutu JPEG bawaan (0..1).
const double mutuBawaan = 0.85;

/// Batas masukan mentah (byte) yang mau diolah; berkas lebih besar ditolak sebelum didekode.
const int masukanMaksByte = 20 * 1024 * 1024;

/// Ukuran akhir gambar: sisi terpanjang paling banyak [sisiMaks], rasio terjaga (dibulatkan, minimal 1 piksel
/// per sisi), dan gambar yang sudah lebih kecil TIDAK dibesarkan. Melempar [ArgumentError] bila ukuran atau
/// [sisiMaks] tidak positif.
({int lebar, int tinggi}) ukuranTarget(int lebar, int tinggi, int sisiMaks) {
  if (lebar <= 0 || tinggi <= 0) throw ArgumentError('Ukuran gambar harus positif.');
  if (sisiMaks <= 0) throw ArgumentError.value(sisiMaks, 'sisiMaks', 'Harus positif.');
  final terpanjang = math.max(lebar, tinggi);
  if (terpanjang <= sisiMaks) return (lebar: lebar, tinggi: tinggi);
  final skala = sisiMaks / terpanjang;
  return (
    lebar: math.max(1, math.min(sisiMaks, (lebar * skala).round())),
    tinggi: math.max(1, math.min(sisiMaks, (tinggi * skala).round())),
  );
}

/// Tipe gambar dari tanda tangan berkas (`image/jpeg`, `image/png`, `image/webp`), atau null bila tidak dikenal.
/// Hanya petunjuk untuk klien; server memeriksa ulang tanda tangan berkas.
String? tipeDariBytes(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff) return 'image/jpeg';
  if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e && b[3] == 0x47 && b[4] == 0x0d && b[5] == 0x0a && b[6] == 0x1a && b[7] == 0x0a) {
    return 'image/png';
  }
  if (b.length >= 12 && _ascii(b, 0, 'RIFF') && _ascii(b, 8, 'WEBP')) return 'image/webp';
  return null;
}

bool _ascii(Uint8List b, int dari, String s) {
  for (var i = 0; i < s.length; i++) {
    if (b[dari + i] != s.codeUnitAt(i)) return false;
  }
  return true;
}

/// Pesan bila ukuran piksel gambar masukan melewati [batasPikselMasukan].
const String pesanFotoTerlaluBanyakPiksel = 'Resolusi foto terlalu tinggi. Pilih foto lain atau kecilkan ukurannya dulu.';

/// Perkecil foto: sisi terpanjang <= [sisiMaks], latar putih (menghilangkan transparansi), keluaran `image/jpeg`
/// dengan mutu [mutu]. Bila [potong] ada, hasilnya persegi: potongan itu dari gambar asli, sisinya paling besar [sisiMaks]
/// dan tidak pernah diperbesar. Bila hasil melewati [maksByte], mutu diturunkan bertahap. Di web memakai kanvas browser;
/// di platform lain mengembalikan [bytes] apa adanya.
/// Melempar [FormatException] bila berkas bukan gambar yang bisa dibaca atau ukuran pikselnya (dibaca dari header,
/// sebelum didekode) lebih dari [batasPikselMasukan], atau [ArgumentError] bila masukan kosong atau lebih dari
/// [masukanMaksByte].
Future<FotoSiap> siapkanFoto(
  Uint8List bytes, {
  int sisiMaks = sisiMaksBawaan,
  double mutu = mutuBawaan,
  Potongan? potong,
  int maksByte = Kontrak.batasFotoMaksByte,
}) async {
  if (bytes.isEmpty) throw ArgumentError('Berkas kosong.');
  if (bytes.length > masukanMaksByte) throw ArgumentError('Berkas terlalu besar.');
  if (sisiMaks <= 0) throw ArgumentError.value(sisiMaks, 'sisiMaks', 'Harus positif.');
  // Dekode mengalokasikan semua piksel sekaligus; gambar yang kecil dalam byte tetapi raksasa dalam piksel menjatuhkan tab.
  final dimensi = bacaDimensiGambar(bytes);
  if (dimensi != null && melebihiBatasPiksel(dimensi.lebar, dimensi.tinggi)) throw const FormatException(pesanFotoTerlaluBanyakPiksel);
  return platform.siapkanFotoPlatform(bytes, sisiMaks, mutu.clamp(0.1, 1.0).toDouble(), potong: potong, maksByte: maksByte);
}
