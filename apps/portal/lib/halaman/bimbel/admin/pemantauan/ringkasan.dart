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
        padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
        decoration: BoxDecoration(color: Colors.white, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.garis)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(nilai, style: tema.angka),
            const SizedBox(height: 2),
            Text(label, style: tema.bodySmall),
            if (catatan != null) Text(catatan!, style: tema.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// Hitungan kesiapan operasional: pertemuan terjadwal, ber-Meet, ber-rekaman, dan yang absennya pernah dibuka.
/// [meet] null berarti tautan Meet belum terbaca (memuat atau galat); tampil "-" supaya angka tidak menyesatkan.
/// Program yang sudah [berakhir] tidak menampilkan angka Meet: tautannya dihapus otomatis (kontrak bagian 8.9).
class RingkasanKesiapan extends StatelessWidget {
  const RingkasanKesiapan({super.key, required this.pertemuan, required this.meet, required this.sekarang, required this.berakhir});

  final List<Pertemuan> pertemuan;
  final List<Meet>? meet;
  final DateTime sekarang;
  final bool berakhir;

  @override
  Widget build(BuildContext context) {
    final total = pertemuan.length;
    final terjadwal = pertemuan.where((p) => p.terjadwal).length;
    final adaMeet = meet == null ? null : pertemuan.where((p) => meet!.any((m) => m.id == p.id && m.ada)).length;
    final adaRekaman = pertemuan.where((p) => p.adaRekaman).length;
    final dibuka = pertemuan.where(absenPernahDibuka).length;
    final terbukaSekarang = pertemuan.where((p) => p.absenTerbuka(sekarang)).length;
    return Wrap(
      spacing: Jarak.s3,
      runSpacing: Jarak.s3,
      children: [
        KotakAngka(label: 'Pertemuan terjadwal', nilai: '$terjadwal dari $total'),
        if (!berakhir) KotakAngka(label: 'Sudah ada tautan Meet', nilai: adaMeet == null ? '-' : '$adaMeet dari $total'),
        KotakAngka(label: 'Sudah ada rekaman', nilai: '$adaRekaman dari $total'),
        KotakAngka(label: 'Absen pernah dibuka', nilai: '$dibuka dari $total'),
        KotakAngka(label: 'Absen terbuka sekarang', nilai: '$terbukaSekarang'),
      ],
    );
  }
}
