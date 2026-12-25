import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_presensi.dart' show Skor;
import '../../../../tema.dart';
import '../../../../util/waktu.dart' show formatAngka;
import '../pendaftar/saring.dart' show IdentitasPeserta;
import 'susunan_peringkat.dart';

/// Satu peserta di papan peringkat admin: peringkat, nama lengkap, kelas, nama di papan, email, poin, rincian, tombol riwayat, dan
/// tombol koreksi.
class BarisPeringkat extends StatelessWidget {
  const BarisPeringkat({super.key, required this.baris, required this.identitas, required this.padaRiwayat, required this.padaKoreksi});

  final BarisPapan baris;

  /// Null: yang tampil nama di papannya saja.
  final IdentitasPeserta? identitas;
  final VoidCallback padaRiwayat;

  /// Null menonaktifkan tombol (mis. perhitungan ulang sedang berjalan).
  final VoidCallback? padaKoreksi;

  @override
  Widget build(BuildContext context) {
    final skor = baris.skor;
    final tema = Theme.of(context).textTheme;
    final nama = namaPeserta(skor, identitas);
    final koreksi = '${skor.koreksi > 0 ? '+' : ''}${formatAngka(skor.koreksi)}';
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
                      Text(keteranganPeserta(skor, identitas), style: tema.bodySmall),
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
                Text('${formatAngka(skor.poinTampil)} poin', style: tema.titleMedium),
                if (skor.poin < 0) Text('(asli ${formatAngka(skor.poin)})', style: tema.bodySmall?.copyWith(color: Warna.raguTeks, fontWeight: FontWeight.w600)),
                Text('Hadir ${skor.hadir}', style: tema.bodySmall),
                Text('Lintas kelas ${skor.lintas}', style: tema.bodySmall),
                Text('Bonus ${formatAngka(skor.bonus)}', style: tema.bodySmall),
                Text('Abstrak ${formatAngka(skor.abstrak)}', style: tema.bodySmall),
                Text('Hadiah ${formatAngka(skor.hadiah)}', style: tema.bodySmall),
                Text('Koreksi $koreksi', style: tema.bodySmall),
              ],
            ),
            const SizedBox(height: Jarak.s1),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: Jarak.s2,
                runSpacing: Jarak.s1,
                children: [
                  TextButton.icon(onPressed: padaRiwayat, icon: const Icon(Icons.history), label: Text('Riwayat poin', semanticsLabel: 'Riwayat poin $nama')),
                  _TombolKoreksi(nama: nama, pada: padaKoreksi),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu peserta diterima yang belum punya skor: nama, kelas, email, dan tombol koreksi untuk memberi poin pertamanya.
class BarisTanpaPoin extends StatelessWidget {
  const BarisTanpaPoin({super.key, required this.skor, required this.identitas, required this.padaKoreksi});

  /// Skor kosong: hanya uid, nama, dan kelasnya terisi.
  final Skor skor;
  final IdentitasPeserta? identitas;

  /// Null menonaktifkan tombol (mis. perhitungan ulang sedang berjalan).
  final VoidCallback? padaKoreksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final nama = namaPeserta(skor, identitas);
    return Card(
      margin: const EdgeInsets.only(bottom: Jarak.s2),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s3, Jarak.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(nama, style: tema.titleSmall),
            Text(keteranganPeserta(skor, identitas), style: tema.bodySmall),
            const SizedBox(height: Jarak.s1),
            Align(alignment: Alignment.centerRight, child: _TombolKoreksi(nama: nama, pada: padaKoreksi)),
          ],
        ),
      ),
    );
  }
}

class _TombolKoreksi extends StatelessWidget {
  const _TombolKoreksi({required this.nama, required this.pada});

  final String nama;
  final VoidCallback? pada;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: pada,
    icon: const Icon(Icons.tune),
    label: Text('Koreksi poin', semanticsLabel: 'Koreksi poin $nama'),
  );
}
