import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../layanan/batas_tulis.dart';
import '../util/tahan_tutup.dart';
import 'umum.dart';

/// Memberi tahu hasil tulisan yang tadi tertunda karena koneksi terputus (`galatTulisTertunda`), di halaman mana pun pemakai berada:
/// formulirnya biasanya sudah ditutup, jadi tanpa ini penolakan server tidak pernah terlihat. Dipasang di
/// `MaterialApp.router(builder:)`.
///
/// Kabarnya menunggu sampai tidak ada lagi yang tertunda, supaya pesan berhasil tidak menimpa pesan gagal. Teksnya umum, karena isi
/// yang ditolak tidak bisa dikembalikan ke formulir yang sudah ditutup. Formulir yang masih terbuka mengabarkan hasilnya sendiri
/// (`tungguTulis(disampaikan:)`).
///
/// Selama masih ada yang tertunda, browser juga bertanya sebelum tab ditutup ([tahanTutup]): tulisannya baru terkirim bila tab ini
/// tetap terbuka sampai tersambung lagi.
class PenjagaTulis extends StatefulWidget {
  const PenjagaTulis({super.key, required this.child});

  final Widget child;

  @override
  State<PenjagaTulis> createState() => _PenjagaTulisState();
}

class _PenjagaTulisState extends State<PenjagaTulis> {
  late final StreamSubscription<HasilTertunda> _dengar;

  /// Hasil yang menunggu dikabarkan. Yang tersimpan hanya disebut bila tidak ada yang ditolak.
  final Set<HasilTertunda> _kabar = {};

  @override
  void initState() {
    super.initState();
    _dengar = hasilTulisTertunda.listen(_terima);
    tulisanTertunda.addListener(_tahanTab);
    _tahanTab();
  }

  @override
  void dispose() {
    unawaited(_dengar.cancel());
    tulisanTertunda.removeListener(_tahanTab);
    tahanTutup(this, false);
    super.dispose();
  }

  void _tahanTab() => tahanTutup(this, tulisanTertunda.value > 0);

  void _terima(HasilTertunda hasil) {
    if (hasil != HasilTertunda.disampaikan) _kabar.add(hasil);
    if (tulisanTertunda.value > 0 || _kabar.isEmpty) return;
    final ditolak = [
      if (_kabar.contains(HasilTertunda.jawabanDitolak)) 'Jawaban tryout yang terakhir tidak sempat terkirim karena koneksi terputus.',
      if (_kabar.contains(HasilTertunda.ditolak)) 'Perubahan yang tadi tertunda ditolak server. Buka lagi, periksa, lalu simpan ulang.',
    ];
    _kabar.clear();
    tampilkanPesan(
      context,
      ditolak.isEmpty ? 'Perubahan yang tadi tertunda sudah tersimpan.' : ditolak.join(' '),
      galat: ditolak.isNotEmpty,
      menetap: ditolak.isNotEmpty,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
