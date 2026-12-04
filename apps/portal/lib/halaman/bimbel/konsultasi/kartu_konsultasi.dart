import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../rute_bimbel/rute_path.dart';
import '../../../widget/kartu_bagian.dart';

/// Kartu beranda (peserta, tentor, fasilitator) menuju halaman Konsultasi Jurusan. Pemanggil hanya memasangnya bila program
/// membuka Konsultasi Jurusan (`ProgramBimbel.konsultasiTerbuka`). Di ponsel kartu ini satu-satunya jalan masuk karena bilah
/// bawah tetap lima item; di layar lebar rel cangkang anggota juga punya item "Konsultasi".
class KartuKonsultasi extends StatelessWidget {
  const KartuKonsultasi({super.key, this.jarakBawah = 0});

  final double jarakBawah;

  @override
  Widget build(BuildContext context) => KartuBagian(
    judul: 'Konsultasi Jurusan',
    ikon: Icons.school_outlined,
    jarakBawah: jarakBawah,
    tautan: TextButton.icon(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      onPressed: () => context.go(Rute.konsultasi),
      icon: const Icon(Icons.arrow_forward),
      label: const Text('Buka'),
    ),
    child: const Text(
      'Tanya kakak alumni dan konselor jurusan tentang kampus dan jurusan incaranmu.',
    ),
  );
}
