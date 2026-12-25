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
      margin: const EdgeInsets.only(bottom: Jarak.s2),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s3, Jarak.s2),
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
                    child: Text('${baris.peringkat}', style: tema.angka.copyWith(color: baris.peringkat <= 3 ? Warna.tinta900 : Warna.teksRedup)),
                  ),
                ),
                const SizedBox(width: Jarak.s2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nama, style: tema.titleSmall),
                      Text('Kelas ${labelKelas(skor.kelas ?? '')}', style: tema.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Jarak.s2),
            Wrap(
              spacing: Jarak.s3,
              runSpacing: Jarak.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${skor.poinTampil} poin', style: tema.titleMedium),
                if (skor.poin < 0) Text('(asli ${skor.poin})', style: tema.bodySmall?.copyWith(color: Warna.raguTeks, fontWeight: FontWeight.w600)),
                Text('Hadir ${skor.hadir}', style: tema.bodySmall),
                Text('Lintas kelas ${skor.lintas}', style: tema.bodySmall),
                Text('Bonus ${skor.bonus}', style: tema.bodySmall),
                Text('Abstrak ${skor.abstrak}', style: tema.bodySmall),
                Text('Hadiah ${skor.hadiah}', style: tema.bodySmall),
                Text('Koreksi $koreksi', style: tema.bodySmall),
              ],
            ),
            const SizedBox(height: Jarak.s1),
            Align(
              alignment: Alignment.centerRight,
              child: Semantics(
                container: true,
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
