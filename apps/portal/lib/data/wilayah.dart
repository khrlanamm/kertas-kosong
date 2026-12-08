import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Pilihan domisili, dibundel di aplikasi (tanpa panggilan jaringan ke layanan luar). Sumber dan lisensinya ada di
/// `assets/wilayah-LICENSE.txt`.
class Wilayah {
  const Wilayah({required this.provinsi, required this.negara});

  /// Nama provinsi ke daftar nama kabupaten/kota, keduanya terurut.
  final Map<String, List<String>> provinsi;

  /// Negara untuk domisili luar negeri (tanpa Indonesia).
  final List<String> negara;

  static Wilayah urai(String wilayah, String negara) => Wilayah(
    provinsi: {
      for (final e in (jsonDecode(wilayah) as Map<String, dynamic>).entries) e.key: List<String>.from(e.value as List),
    },
    negara: List<String>.from(jsonDecode(negara) as List),
  );
}

/// Dimuat saat formulir domisili pertama kali dibuka, lalu disimpan selama aplikasi hidup. Tanpa cache aset: cache itu
/// juga menyimpan pemuatan yang gagal, sehingga "Coba lagi" tidak pernah berhasil.
final wilayahProvider = FutureProvider<Wilayah>(
  (ref) async => Wilayah.urai(
    await rootBundle.loadString('assets/wilayah.json', cache: false),
    await rootBundle.loadString('assets/negara.json', cache: false),
  ),
);
