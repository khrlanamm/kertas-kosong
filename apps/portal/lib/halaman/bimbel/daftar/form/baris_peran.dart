import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_program.dart';
import '../../../../tema.dart';
import 'penyedia_daftar.dart';

IconData ikonPeran(PeranProgram peran) => switch (peran) {
  PeranProgram.peserta => Icons.school_outlined,
  PeranProgram.tentor => Icons.menu_book_outlined,
  PeranProgram.fasilitator => Icons.groups_outlined,
};

/// Satu baris peran: nama peran, keadaan jendela pendaftarannya (belum dibuka, buka sampai, ditutup, penuh), dan tombol
/// "Daftar sebagai ..." bila [padaDaftar] diberikan dan peran sedang dibuka.
class BarisPeranDaftar extends StatelessWidget {
  const BarisPeranDaftar({super.key, required this.program, required this.peran, required this.sekarang, this.padaDaftar});

  final ProgramBimbel program;
  final PeranProgram peran;
  final DateTime sekarang;
  final VoidCallback? padaDaftar;

  @override
  Widget build(BuildContext context) {
    final keadaan = keadaanPeran(program, peran, sekarang);
    final warna = switch (keadaan) {
      KeadaanPeran.dibuka => Warna.benar,
      KeadaanPeran.penuh => Warna.salah,
      _ => Warna.tintaTua,
    };
    final kuota = teksKuota(program, peran);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: Icon(ikonPeran(peran), size: 22, color: Warna.tinta)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(peran.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(teksKeadaanPeran(program, peran, sekarang), style: TextStyle(color: warna, fontWeight: FontWeight.w600)),
                    if (kuota.isNotEmpty && keadaan != KeadaanPeran.penuh && keadaan != KeadaanPeran.ditutup) Text(kuota),
                  ],
                ),
              ),
            ],
          ),
          if (padaDaftar != null && keadaan == KeadaanPeran.dibuka) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(onPressed: padaDaftar, child: Text('Daftar sebagai ${peran.label}')),
            ),
          ],
        ],
      ),
    );
  }
}
