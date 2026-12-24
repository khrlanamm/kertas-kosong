import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../layanan/batas_tulis.dart';
import 'umum.dart';

/// Memberi tahu hasil tulisan yang tadi tertunda karena koneksi terputus (`galatTulisTertunda`), di halaman mana pun pemakai berada:
/// formulirnya biasanya sudah ditutup, jadi tanpa ini penolakan server tidak pernah terlihat. Dipasang di
/// `MaterialApp.router(builder:)`.
///
/// Kabarnya menunggu sampai tidak ada lagi yang tertunda, supaya pesan berhasil tidak menimpa pesan gagal. Teksnya umum, karena isi
/// yang ditolak tidak bisa dikembalikan ke formulir yang sudah ditutup.
class PenjagaTulis extends StatefulWidget {
  const PenjagaTulis({super.key, required this.child});

  final Widget child;

  @override
  State<PenjagaTulis> createState() => _PenjagaTulisState();
}

class _PenjagaTulisState extends State<PenjagaTulis> {
  late final StreamSubscription<bool> _dengar;
  bool _adaDitolak = false;

  @override
  void initState() {
    super.initState();
    _dengar = hasilTulisTertunda.listen(_terima);
  }

  @override
  void dispose() {
    unawaited(_dengar.cancel());
    super.dispose();
  }

  void _terima(bool tersimpan) {
    if (!tersimpan) _adaDitolak = true;
    if (tulisanTertunda.value > 0) return;
    final ditolak = _adaDitolak;
    _adaDitolak = false;
    tampilkanPesan(
      context,
      ditolak ? 'Perubahan yang tadi tertunda ditolak server. Buka lagi, periksa, lalu simpan ulang.' : 'Perubahan yang tadi tertunda sudah tersimpan.',
      galat: ditolak,
      menetap: ditolak,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
