import 'dart:async';

import 'package:flutter/foundation.dart';

/// Sesudah sekian lama tanpa jawaban server, pemakai diberi tahu bahwa portal masih menunggu.
const Duration batasPanggilanLambat = Duration(seconds: 15);

/// Banyaknya panggilan fungsi yang sudah lewat [batasPanggilanLambat] dan belum dijawab. Ditampilkan `PenandaLambat`.
final ValueNotifier<int> panggilanLambat = ValueNotifier<int>(0);

/// Jalankan [kerja], satu panggilan fungsi, dan hitung di [panggilanLambat] sejak [batasPanggilanLambat] lewat sampai jawaban atau
/// galatnya datang. [diam] untuk panggilan latar dan panggilan yang layarnya sudah punya kalimat menunggu sendiri.
Future<T> pantauPanggilan<T>(Future<T> Function() kerja, {bool diam = false}) async {
  if (diam) return kerja();
  final penanda = Timer(batasPanggilanLambat, () => panggilanLambat.value++);
  try {
    return await kerja();
  } finally {
    // Pewaktu yang sudah tidak aktif berarti panggilan ini terhitung.
    if (penanda.isActive) {
      penanda.cancel();
    } else {
      panggilanLambat.value--;
    }
  }
}
