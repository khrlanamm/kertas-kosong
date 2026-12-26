import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'konten.dart';

/// Bacaan sebuah soal dalam kartu yang terbuka dan bisa dilipat. Dipakai layar pengerjaan di ponsel dan pratinjau soal, supaya admin
/// melihat bacaannya di tempat yang sama dengan peserta.
class KartuBacaan extends StatelessWidget {
  const KartuBacaan({super.key, required this.judul, required this.teks, this.tautanAktif = true});

  final String judul;
  final String teks;

  /// Lihat [Konten.tautanAktif].
  final bool tautanAktif;

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      // Bacaan pendek rata kiri; bawaannya di tengah.
      expandedAlignment: Alignment.centerLeft,
      initiallyExpanded: true,
      shape: const Border(),
      title: Text(judul.isEmpty ? 'Bacaan' : judul),
      childrenPadding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s4),
      children: [Konten(teks, soal: true, tautanAktif: tautanAktif)],
    ),
  );
}
