import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_bank.dart';
import '../../../tema.dart';
import '../../../util/teks_soal.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart' show Label;

/// Potongan teks soal untuk daftar: gambar Markdown menjadi "[gambar]", tanda Markdown dan rumus dibuang, spasi dan baris baru
/// dirapatkan, lalu dipotong.
String potonganSoal(String teks, {int maks = 110}) {
  final rapi = polosSoal(teks);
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
  Widget build(BuildContext context) => Spanduk(nada: Nada.bahaya, ikon: Icons.rate_review_outlined, judul: 'Catatan dari panitia', pesan: catatan);
}

/// Isi AlertDialog selebar [lebar]: [isi] bergulir, [kaki] tetap terlihat di atas tombol. Kaki paling tinggi 40 persen layar dan
/// separuh ruang isi, selebihnya bergulir sendiri: dengan teks besar atau ponsel mendatar ia bisa lebih tinggi daripada itu.
class IsiDialogBerkaki extends StatelessWidget {
  const IsiDialogBerkaki({super.key, required this.lebar, required this.isi, this.kaki = const []});

  final double lebar;
  final Widget isi;
  final List<Widget> kaki;

  @override
  Widget build(BuildContext context) {
    final layar = MediaQuery.sizeOf(context).height;
    return SizedBox(
      width: lebar,
      child: LayoutBuilder(
        builder: (context, batas) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(child: SingleChildScrollView(child: isi)),
            if (kaki.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: math.min(layar * 0.4, batas.maxHeight / 2)),
                child: SingleChildScrollView(
                  primary: false,
                  padding: const EdgeInsets.only(top: Jarak.s3),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: kaki),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
