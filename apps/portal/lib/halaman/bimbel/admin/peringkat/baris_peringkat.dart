import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../util/bimbel/peringkat.dart' show labelKelas, labelNama;
import 'susunan_peringkat.dart';

/// Satu peserta di papan peringkat admin: peringkat, nama tampil, kelas, poin, rincian, dan tombol koreksi.
class BarisPeringkat extends StatelessWidget {
  const BarisPeringkat({super.key, required this.baris, required this.padaKoreksi});

  final BarisPapan baris;

  /// Null menonaktifkan tombol (mis. perhitungan ulang sedang berjalan).
  final VoidCallback? padaKoreksi;

  @override
  Widget build(BuildContext context) {
    final skor = baris.skor;
    final tema = Theme.of(context).textTheme;
    final nama = labelNama(skor.nama);
    final koreksi = skor.koreksi > 0 ? '+${skor.koreksi}' : '${skor.koreksi}';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: 'Peringkat ${baris.peringkat}',
                  excludeSemantics: true,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 40),
                    child: Text('${baris.peringkat}', style: tema.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: Warna.tintaTua)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nama, style: tema.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text('Kelas ${labelKelas(skor.kelas ?? '')}'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${skor.poinTampil} poin', style: tema.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: Warna.tintaTua)),
                if (skor.poin < 0) Text('(asli ${skor.poin})', style: const TextStyle(color: Warna.raguTeks)),
                Text('Hadir ${skor.hadir}'),
                Text('Lintas kelas ${skor.lintas}'),
                Text('Bonus ${skor.bonus}'),
                Text('Abstrak ${skor.abstrak}'),
                Text('Koreksi $koreksi'),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Semantics(
                button: true,
                label: 'Koreksi poin $nama',
                excludeSemantics: true,
                enabled: padaKoreksi != null,
                onTap: padaKoreksi,
                child: OutlinedButton.icon(onPressed: padaKoreksi, icon: const Icon(Icons.tune), label: const Text('Koreksi poin')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
