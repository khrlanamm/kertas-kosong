import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_program.dart';
import '../../../../tema.dart';
import '../../../../widget/umum.dart' show Label;
import 'penyedia_daftar.dart';

IconData ikonPeran(PeranProgram peran) => switch (peran) {
  PeranProgram.peserta => Icons.school_outlined,
  PeranProgram.tentor => Icons.menu_book_outlined,
  PeranProgram.fasilitator => Icons.groups_outlined,
};

/// Ubin ikon peran: kotak tinta muda berisi ikon, sama dengan ubin ikon kartu bagian tetapi sedikit lebih besar.
class UbinPeran extends StatelessWidget {
  const UbinPeran(this.peran, {super.key, this.ukuran = 40});

  final PeranProgram peran;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    // Ikut membesar bersama teks (paling banyak 1,5 kali) supaya tetap seimbang dengan nama peran.
    final sisi = ukuran * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    return ExcludeSemantics(
      child: Container(
        width: sisi,
        height: sisi,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: Warna.tinta100, borderRadius: Sudut.rSedang),
        child: Icon(ikonPeran(peran), size: sisi * 0.55, color: Warna.tinta700),
      ),
    );
  }
}

/// Label pendek keadaan pendaftaran satu peran (kata dan warna nada), atau null bila belum diatur panitia: kalimat
/// "Belum dibuka." di bawahnya sudah cukup.
(String, Nada)? labelKeadaan(KeadaanPeran keadaan) => switch (keadaan) {
  KeadaanPeran.dibuka => ('Dibuka', Nada.sukses),
  KeadaanPeran.belumBuka => ('Segera dibuka', Nada.peringatan),
  KeadaanPeran.penuh => ('Penuh', Nada.bahaya),
  KeadaanPeran.ditutup => ('Ditutup', Nada.info),
  KeadaanPeran.belumDiatur => null,
};

/// Nama peran dan label keadaannya; label turun ke bawah nama bila tidak muat.
class JudulPeran extends StatelessWidget {
  const JudulPeran({super.key, required this.peran, required this.keadaan});

  final PeranProgram peran;
  final KeadaanPeran keadaan;

  @override
  Widget build(BuildContext context) {
    final label = labelKeadaan(keadaan);
    return Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(peran.label, style: Theme.of(context).textTheme.titleMedium),
        if (label != null) Label(label.$1, nada: label.$2),
      ],
    );
  }
}

/// Satu ubin peran di kartu program: ubin ikon, nama peran dengan label keadaan, kalimat jendela pendaftaran, kuota, dan
/// tombol "Daftar sebagai ..." bila [padaDaftar] diberikan dan peran sedang dibuka. Ubin yang dibuka bisa diketuk di mana
/// saja (tombolnya tetap satu-satunya sasaran untuk pembaca layar dan keyboard).
class BarisPeranDaftar extends StatelessWidget {
  const BarisPeranDaftar({super.key, required this.program, required this.peran, required this.sekarang, this.padaDaftar, this.jenjang, this.keProfil});

  final ProgramBimbel program;
  final PeranProgram peran;
  final DateTime sekarang;
  final VoidCallback? padaDaftar;

  /// Status di profil; bila peran dibuka tetapi tidak menerimanya, tombol daftar diganti keterangan dan [keProfil].
  final String? jenjang;
  final VoidCallback? keProfil;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final keadaan = keadaanPeran(program, peran, sekarang);
    final kuota = teksKuota(program, peran);
    final untuk = teksUntukJenjang(program, peran);
    final alasan = keadaan == KeadaanPeran.dibuka && jenjang != null ? alasanJenjang(program, peran, jenjang!) : null;
    final daftar = padaDaftar != null && keadaan == KeadaanPeran.dibuka && alasan == null ? padaDaftar : null;
    final tombol = daftar == null ? null : FilledButton.tonal(onPressed: daftar, child: Text('Daftar sebagai ${peran.label}'));
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 2),
        JudulPeran(peran: peran, keadaan: keadaan),
        const SizedBox(height: Jarak.s1),
        Text(teksKeadaanPeran(program, peran, sekarang), style: tema.bodyMedium),
        if (kuota.isNotEmpty && keadaan != KeadaanPeran.penuh && keadaan != KeadaanPeran.ditutup) Text(kuota, style: tema.bodySmall),
        if (untuk.isNotEmpty) Text(untuk, style: tema.bodySmall),
        if (alasan != null) ...[
          Text('Status di profilmu belum termasuk.', style: tema.bodySmall?.copyWith(color: Nada.peringatan.teks, fontWeight: FontWeight.w700)),
          if (keProfil != null)
            TextButton(onPressed: keProfil, child: Text('Buka profil', semanticsLabel: 'Buka profil untuk daftar ${peran.label}')),
        ],
      ],
    );
    return Material(
      color: Warna.tinta50,
      shape: const RoundedRectangleBorder(borderRadius: Sudut.rSedang, side: BorderSide(color: Warna.tinta100)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: daftar,
        excludeFromSemantics: true,
        canRequestFocus: false,
        child: Padding(
          padding: const EdgeInsets.all(Jarak.s3),
          // Ubin lebar: tombol di kanan. Ubin sempit atau teks besar: tombol di bawah keterangan.
          child: LayoutBuilder(
            builder: (context, batas) {
              final sampingan = tombol != null && batas.maxWidth >= 560 * MediaQuery.textScalerOf(context).scale(1);
              return Row(
                crossAxisAlignment: sampingan ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                children: [
                  UbinPeran(peran),
                  const SizedBox(width: Jarak.s3),
                  Expanded(
                    child: sampingan || tombol == null
                        ? info
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [info, const SizedBox(height: Jarak.s3), tombol]),
                  ),
                  if (sampingan) ...[const SizedBox(width: Jarak.s3), tombol],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
