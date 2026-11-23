import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_bank.dart';
import '../../../tema.dart';

/// Potongan teks soal untuk daftar: gambar Markdown menjadi "[gambar]", spasi dan baris baru dirapatkan, lalu dipotong.
String potonganSoal(String teks, {int maks = 110}) {
  final rapi = teks.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '[gambar]').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (rapi.isEmpty) return '(teks kosong)';
  return rapi.length <= maks ? rapi : '${rapi.substring(0, maks).trimRight()}…';
}

Color warnaStatusBank(StatusBank s) => switch (s) {
  StatusBank.draf => Warna.tinta,
  StatusBank.diajukan => Warna.raguTeks,
  StatusBank.perluRevisi => Warna.salah,
  StatusBank.disetujui => Warna.benar,
};

IconData ikonStatusBank(StatusBank s) => switch (s) {
  StatusBank.draf => Icons.edit_outlined,
  StatusBank.diajukan => Icons.hourglass_top,
  StatusBank.perluRevisi => Icons.rate_review_outlined,
  StatusBank.disetujui => Icons.check_circle_outline,
};

/// Label status: ikon, teks, dan warna (jadi tidak mengandalkan warna saja).
class LabelStatusBank extends StatelessWidget {
  const LabelStatusBank(this.status, {super.key});

  final StatusBank status;

  @override
  Widget build(BuildContext context) {
    final warna = warnaStatusBank(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: warna.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikonStatusBank(status), size: 14, color: warna),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              status.label,
              style: TextStyle(color: warna, fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kotak catatan admin (alasan revisi) untuk penulis dan peninjau.
class KotakCatatanAdmin extends StatelessWidget {
  const KotakCatatanAdmin(this.catatan, {super.key});

  final String catatan;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Warna.salah.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Warna.salah.withValues(alpha: 0.4)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.rate_review_outlined, color: Warna.salah, size: 20, semanticLabel: 'Catatan dari admin'),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Catatan dari admin', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(catatan),
            ],
          ),
        ),
      ],
    ),
  );
}
