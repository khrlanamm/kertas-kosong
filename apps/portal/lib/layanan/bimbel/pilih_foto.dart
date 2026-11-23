import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../util/bimbel/gambar.dart' show FotoSiap, siapkanFoto;
import 'pilih_foto_stub.dart' if (dart.library.js_interop) 'pilih_foto_web.dart' as platform;

/// Berkas yang dipilih pengguna: nama dan isi mentah (sebelum diperkecil).
typedef BerkasFoto = ({String nama, Uint8List bytes});

/// Membuka pemilih berkas dan mengembalikan berkas pilihan, atau null bila dibatalkan.
typedef PemilihFoto = Future<BerkasFoto?> Function();

/// Memperkecil foto (sisi 1000 px, JPEG) sebelum dikirim.
typedef PemerkecilFoto = Future<FotoSiap> Function(Uint8List bytes);

/// Pemilih foto. Diganti di tes dengan pemilih palsu.
final pilihFotoProvider = Provider<PemilihFoto>((ref) => platform.pilihFotoPlatform);

/// Pemerkecil foto. Di web memakai kanvas browser (`util/bimbel/gambar.dart`); diganti di tes.
final siapkanFotoProvider = Provider<PemerkecilFoto>((ref) => (bytes) => siapkanFoto(bytes));
