import 'package:material_ui/material_ui.dart';

import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../tema.dart';

/// Nada status pendaftar: latar, garis, ikon, dan teks dengan kontras AA.
Nada nadaStatusPendaftar(StatusPendaftar s) => switch (s) {
  StatusPendaftar.menunggu => Nada.peringatan,
  StatusPendaftar.diterima => Nada.sukses,
  StatusPendaftar.ditolak => Nada.bahaya,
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
    final nada = nadaStatusPendaftar(status);
    return Container(
      padding: const EdgeInsets.fromLTRB(Jarak.s2, Jarak.s1, Jarak.s3, Jarak.s1),
      decoration: BoxDecoration(color: nada.latar, border: Border.all(color: nada.garis), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikonStatusPendaftar(status), size: 16, color: nada.ikon),
          const SizedBox(width: Jarak.s1),
          Flexible(
            child: Text(
              teksStatusPendaftar(status),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: nada.teks, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
