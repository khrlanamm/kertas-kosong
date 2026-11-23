import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_kelas.dart';
import '../../../../tema.dart';
import 'hitungan.dart';

/// Satu angka dengan keterangan, mis. "12" dan "Hadir". Dibaca pembaca layar sebagai satu kalimat.
class KotakAngka extends StatelessWidget {
  const KotakAngka({super.key, required this.label, required this.nilai, this.catatan});

  final String label;
  final String nilai;
  final String? catatan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: '$label: $nilai${catatan == null ? '' : ', $catatan'}',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 128, maxWidth: 220),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: Warna.tintaMuda, borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(nilai, style: tema.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: Warna.tintaTua)),
            Text(label, style: tema.bodySmall?.copyWith(color: Warna.tintaTua)),
            if (catatan != null) Text(catatan!, style: tema.bodySmall?.copyWith(color: Warna.tintaTua)),
          ],
        ),
      ),
    );
  }
}

/// Hitungan kesiapan operasional: pertemuan terjadwal, ber-Meet, ber-rekaman, dan yang absennya pernah dibuka.
/// [meet] null berarti tautan Meet belum terbaca (memuat atau galat); tampil "-" supaya angka tidak menyesatkan.
class RingkasanKesiapan extends StatelessWidget {
  const RingkasanKesiapan({super.key, required this.pertemuan, required this.meet, required this.sekarang});

  final List<Pertemuan> pertemuan;
  final List<Meet>? meet;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final total = pertemuan.length;
    final terjadwal = pertemuan.where((p) => p.terjadwal).length;
    final adaMeet = meet == null ? null : pertemuan.where((p) => meet!.any((m) => m.id == p.id && m.ada)).length;
    final adaRekaman = pertemuan.where((p) => p.adaRekaman).length;
    final dibuka = pertemuan.where(absenPernahDibuka).length;
    final terbukaSekarang = pertemuan.where((p) => p.absenTerbuka(sekarang)).length;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        KotakAngka(label: 'Pertemuan terjadwal', nilai: '$terjadwal dari $total'),
        KotakAngka(label: 'Sudah ada tautan Meet', nilai: adaMeet == null ? '-' : '$adaMeet dari $total'),
        KotakAngka(label: 'Sudah ada rekaman', nilai: '$adaRekaman dari $total'),
        KotakAngka(label: 'Absen pernah dibuka', nilai: '$dibuka dari $total'),
        KotakAngka(label: 'Absen terbuka sekarang', nilai: '$terbukaSekarang'),
      ],
    );
  }
}
