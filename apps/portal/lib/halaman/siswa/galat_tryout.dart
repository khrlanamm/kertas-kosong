import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../layanan/bimbel/galat_bimbel.dart';
import '../../widget/umum.dart';

/// Galat halaman pengerjaan dan pembahasan. Penolakan server (belum dibuka, sudah ditutup, belum dirilis, tidak ada) tetap
/// sama bila diulang, jadi tombolnya menuju halaman tryout yang menjelaskan keadaannya. Galat lain bisa dicoba lagi.
class GalatTryout extends StatelessWidget {
  const GalatTryout(this.galat, {super.key, required this.ujianId, required this.ulangi});

  final Object galat;
  final String ujianId;
  final VoidCallback ulangi;

  static const Set<String> _kodeDitolak = {'failed-precondition', 'permission-denied', 'not-found'};

  @override
  Widget build(BuildContext context) {
    final g = GalatBimbel.dari(galat);
    if (!_kodeDitolak.contains(g.kode)) return PesanGalat(g.pesan, ulangi: ulangi);
    return PesanGalat(g.pesan, labelUlangi: 'Ke halaman tryout', ulangi: () => context.go('/ujian/$ujianId'));
  }
}
