import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Izin sekali pakai dari tombol Mulai ke halaman pengerjaan. Hanya di memori: tautan yang dibagikan, muat ulang, dan tombol Kembali
/// browser tidak pernah membawanya, jadi alamat pengerjaan saja tidak bisa memulai subtes.
class IzinMulai {
  String? _alamat;

  /// Izinkan halaman di [alamat] memulai subtesnya.
  void beri(String alamat) => _alamat = alamat;

  /// Pakai izin untuk [alamat]. Izin yang ada habis di sini, juga bila untuk alamat lain.
  bool pakai(String alamat) {
    final ada = _alamat == alamat;
    _alamat = null;
    return ada;
  }
}

final izinMulaiProvider = Provider<IzinMulai>((ref) => IzinMulai());
