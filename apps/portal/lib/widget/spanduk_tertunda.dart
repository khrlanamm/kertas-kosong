import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'spanduk.dart';
import 'umum.dart' show tanpaGerak;

/// Pengganti pesan bawah di formulir yang simpanannya tertunda (`tungguTulis`): tetap tampil sampai server menjawab, selagi tombol
/// simpannya mati. Di dalam isi yang bergulir, layarnya digulir sampai spanduk ini terlihat.
class SpandukTertunda extends StatefulWidget {
  const SpandukTertunda(this.isian, {super.key});

  /// Yang sedang dikirim, di awal kalimat: "Soal ini", "Bacaan ini", "Materi ini", atau "Data ini".
  final String isian;

  @override
  State<SpandukTertunda> createState() => _SpandukTertundaState();
}

/// [child] sebagai isi halaman, dengan [SpandukTertunda] yang menetap di atasnya selama [tertunda].
class HalamanTertunda extends StatelessWidget {
  const HalamanTertunda({super.key, required this.tertunda, required this.isian, required this.child});

  final bool tertunda;
  final String isian;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (tertunda) Padding(padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s4, 0), child: SpandukTertunda(isian)),
      Expanded(child: child),
    ],
  );
}

/// Isian yang sedang dikirim: tampil seperti biasa dan tetap bisa digulir, tetapi tidak bisa diubah.
class IsianTerkunci extends StatelessWidget {
  const IsianTerkunci({super.key, required this.terkunci, required this.child});

  final bool terkunci;
  final Widget child;

  @override
  Widget build(BuildContext context) => AbsorbPointer(
    absorbing: terkunci,
    child: ExcludeFocus(excluding: terkunci, child: child),
  );
}

class _SpandukTertundaState extends State<SpandukTertunda> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || Scrollable.maybeOf(context) == null) return;
      Scrollable.ensureVisible(
        context,
        duration: tanpaGerak(context) ? Duration.zero : const Duration(milliseconds: 250),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) => Spanduk(
    nada: Nada.peringatan,
    pesan: 'Koneksi terputus. ${widget.isian} terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini.',
    umumkan: true,
  );
}
