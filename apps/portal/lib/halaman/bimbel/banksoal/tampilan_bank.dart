import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_bank.dart';
import '../../../tema.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart' show Label;

/// Potongan teks soal untuk daftar: gambar Markdown menjadi "[gambar]", spasi dan baris baru dirapatkan, lalu dipotong.
String potonganSoal(String teks, {int maks = 110}) {
  final rapi = teks.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '[gambar]').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (rapi.isEmpty) return '(teks kosong)';
  return rapi.length <= maks ? rapi : '${rapi.substring(0, maks).trimRight()}…';
}


/// Nada status soal bank: draf netral, diajukan menunggu, perlu revisi bahaya, disetujui sukses.
Nada nadaStatusBank(StatusBank s) => switch (s) {
  StatusBank.draf => Nada.info,
  StatusBank.diajukan => Nada.peringatan,
  StatusBank.perluRevisi => Nada.bahaya,
  StatusBank.disetujui => Nada.sukses,
};

/// Warna utama status (ikon), untuk pemanggil yang butuh satu warna saja.
Color warnaStatusBank(StatusBank s) => nadaStatusBank(s).ikon;

IconData ikonStatusBank(StatusBank s) => switch (s) {
  StatusBank.draf => Icons.edit_outlined,
  StatusBank.diajukan => Icons.hourglass_top,
  StatusBank.perluRevisi => Icons.rate_review_outlined,
  StatusBank.disetujui => Icons.check_circle_outline,
};

/// Label status: ikon, teks, dan nada warna (jadi tidak mengandalkan warna saja).
class LabelStatusBank extends StatelessWidget {
  const LabelStatusBank(this.status, {super.key});

  final StatusBank status;

  @override
  Widget build(BuildContext context) => Label(status.label, nada: nadaStatusBank(status), ikon: ikonStatusBank(status));
}

/// Kotak catatan admin (alasan revisi) untuk penulis dan peninjau.
class KotakCatatanAdmin extends StatelessWidget {
  const KotakCatatanAdmin(this.catatan, {super.key});

  final String catatan;

  @override
  Widget build(BuildContext context) =>
      Spanduk(nada: Nada.bahaya, ikon: Icons.rate_review_outlined, judul: 'Catatan dari admin', pesan: catatan);
}
