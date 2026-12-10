import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../util/bimbel/gambar.dart' show FotoSiap, masukanMaksByte, siapkanFoto;
import '../../util/bimbel/potong_persegi.dart';
import 'pilih_foto_stub.dart' if (dart.library.js_interop) 'pilih_foto_web.dart' as platform;

/// Berkas yang dipilih pengguna: nama dan isi mentah (sebelum diperkecil).
typedef BerkasFoto = ({String nama, Uint8List bytes});

/// Membuka pemilih berkas dan mengembalikan berkas pilihan, atau null bila dibatalkan. Melempar [BerkasFotoTerlaluBesar]
/// bila berkas melewati batas ukuran (isinya tidak dibaca).
typedef PemilihFoto = Future<BerkasFoto?> Function();

/// Berkas pilihan lebih besar dari [masukanMaksByte]. Ditolak sebelum isinya dibaca ke memori: atribut `accept` pada input
/// berkas hanyalah petunjuk, jadi pengguna bisa saja memilih video atau berkas RAW ratusan MB.
class BerkasFotoTerlaluBesar implements Exception {
  const BerkasFotoTerlaluBesar(this.ukuran);

  /// Ukuran berkas (byte) menurut peramban.
  final int ukuran;

  @override
  String toString() => 'BerkasFotoTerlaluBesar($ukuran byte)';
}

/// Berkas pilihan dengan [nama] dan [ukuran] (byte). [baca] membaca seluruh isinya ke memori dan HANYA dipanggil bila
/// [ukuran] tidak melewati [masukanMaksByte]; selain itu melempar [BerkasFotoTerlaluBesar] tanpa membaca apa pun.
/// Dipisah dari `pilih_foto_web.dart` supaya teruji di VM.
Future<BerkasFoto> bacaBerkasFoto({required String nama, required int ukuran, required Future<Uint8List> Function() baca}) async {
  if (ukuran > masukanMaksByte) throw BerkasFotoTerlaluBesar(ukuran);
  return (nama: nama, bytes: await baca());
}

/// Pemilih foto. Diganti di tes dengan pemilih palsu.
final pilihFotoProvider = Provider<PemilihFoto>((ref) => platform.pilihFotoPlatform);

/// Memperkecil foto (JPEG) dengan sisi terpanjang [sisiMaks] piksel, tanpa memotong: gambar ilustrasi pertanyaan, gambar
/// jawaban, dan pratinjau dialog "Potong foto".
typedef PemerkecilFotoBersisi = Future<FotoSiap> Function(Uint8List bytes, {required int sisiMaks});

/// Pemerkecil foto dengan sisi terpanjang pilihan pemanggil. Di web memakai kanvas browser; diganti di tes.
final siapkanFotoBersisiProvider = Provider<PemerkecilFotoBersisi>((ref) => (bytes, {required sisiMaks}) => siapkanFoto(bytes, sisiMaks: sisiMaks));

/// Memotong persegi [potong] dari foto asli [bytes] lalu memperkecilnya (sisi paling besar [sisiFotoPersegi], JPEG mutu
/// [mutuFotoPersegi]); mutu diturunkan bila hasil melewati [maksByte]. Untuk Foto Profil dan foto alumni.
typedef PemotongFotoPersegi = Future<FotoSiap> Function(Uint8List bytes, Potongan potong, {required int maksByte});

/// Pemotong foto persegi. Di web memakai kanvas browser; diganti di tes.
final siapkanFotoPersegiProvider = Provider<PemotongFotoPersegi>(
  (ref) => (bytes, potong, {required maksByte}) => siapkanFoto(bytes, sisiMaks: sisiFotoPersegi, mutu: mutuFotoPersegi, potong: potong, maksByte: maksByte),
);
