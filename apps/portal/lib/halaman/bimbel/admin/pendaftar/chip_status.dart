import 'package:material_ui/material_ui.dart';

import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../tema.dart';

/// Warna teks status pendaftar (kontras AA di atas latar putih).
Color warnaStatusPendaftar(StatusPendaftar s) => switch (s) {
  StatusPendaftar.menunggu => Warna.raguTeks,
  StatusPendaftar.diterima => Warna.benar,
  StatusPendaftar.ditolak => Warna.salah,
};

IconData ikonStatusPendaftar(StatusPendaftar s) => switch (s) {
  StatusPendaftar.menunggu => Icons.hourglass_empty,
  StatusPendaftar.diterima => Icons.check_circle_outline,
  StatusPendaftar.ditolak => Icons.cancel_outlined,
};

/// Teks status yang ringkas.
String teksStatusPendaftar(StatusPendaftar s) => switch (s) {
  StatusPendaftar.menunggu => 'Menunggu',
  StatusPendaftar.diterima => 'Diterima',
  StatusPendaftar.ditolak => 'Tidak diterima',
};

/// Chip status: ikon dan teks, jadi artinya tidak bergantung pada warna saja.
class ChipStatusPendaftar extends StatelessWidget {
  const ChipStatusPendaftar(this.status, {super.key});

  final StatusPendaftar status;

  @override
  Widget build(BuildContext context) {
    final warna = warnaStatusPendaftar(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: warna.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikonStatusPendaftar(status), size: 16, color: warna),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              teksStatusPendaftar(status),
              style: TextStyle(color: warna, fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
