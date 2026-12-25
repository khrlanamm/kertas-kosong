import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../../tema.dart';
import '../../../../util/bimbel/jadwal_grid.dart' show PeringatanBentrok;
import '../../../../widget/umum.dart' show NamaDialog;
import 'model_jadwal.dart' show teksBentrok;

/// Kerangka dialog yang aman di ponsel dan pada skala teks besar: judul dan isi bisa digulir bersama, tombol aksi tetap
/// di bawah dan turun baris bila sempit.
class KerangkaDialog extends StatelessWidget {
  const KerangkaDialog({super.key, required this.judul, this.subjudul, required this.isi, required this.aksi});

  final String judul;
  final String? subjudul;
  final Widget isi;
  final List<Widget> aksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(Jarak.s3),
      child: NamaDialog(
        judul: judul,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Jarak.s5, Jarak.s5, Jarak.s5, Jarak.s3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(header: true, child: Text(judul, style: tema.titleLarge)),
                        if (subjudul != null) ...[const SizedBox(height: Jarak.s1), Text(subjudul!, style: tema.bodySmall)],
                        const SizedBox(height: Jarak.s3),
                        isi,
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Jarak.s3),
                Wrap(alignment: WrapAlignment.end, spacing: Jarak.s2, runSpacing: Jarak.s2, children: aksi),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kalimat tiap bentrok (paling banyak [maks] bila diisi), lalu [penutup]. Isi spanduk peringatan di dialog jadwal.
class DaftarBentrok extends StatelessWidget {
  const DaftarBentrok(this.bentrok, {super.key, required this.program, required this.slot, this.maks, this.penutup});

  final List<PeringatanBentrok> bentrok;
  final ProgramBimbel program;
  final List<Slot> slot;
  final int? maks;
  final String? penutup;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final b in bentrok.take(maks ?? bentrok.length))
        Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: Text(teksBentrok(b, program, slot))),
      if (penutup != null) ...[const SizedBox(height: Jarak.s2), Text(penutup!)],
    ],
  );
}

/// Tombol isian dengan nilai di dalamnya (tanggal atau jam), tinggi minimal 48 dp.
class TombolIsian extends StatelessWidget {
  const TombolIsian({super.key, required this.label, required this.nilai, required this.ikon, required this.padaTekan});

  final String label;
  final String? nilai;
  final IconData ikon;
  final VoidCallback? padaTekan;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: '$label: ${nilai ?? 'belum dipilih'}',
    excludeSemantics: true,
    // excludeSemantics membuang aksi tap dan status aktif milik tombol, jadi keduanya dipasang lagi di sini.
    enabled: padaTekan != null,
    onTap: padaTekan,
    child: OutlinedButton(
      onPressed: padaTekan,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        alignment: Alignment.centerLeft,
        shape: RoundedRectangleBorder(borderRadius: Sudut.rSedang),
      ),
      child: Row(
        children: [
          Icon(ikon, size: 20),
          const SizedBox(width: Jarak.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                Text(nilai ?? 'Pilih', style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
