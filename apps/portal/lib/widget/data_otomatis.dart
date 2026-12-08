import 'package:material_ui/material_ui.dart';

import '../data/bimbel/kontrak.dart';
import '../data/bimbel/model_program.dart' show PeranProgram;
import '../tema.dart';
import '../util/profil.dart';

// Data yang ikut otomatis ke pendaftaran, dalam kotak yang bisa dibuka-tutup: "Data profil" dan "Data status". Editor
// program menampilkan nama kolomnya ([DataOtomatisEditor]); formulir pendaftaran menampilkan nilai milik pendaftar.

const String judulDataProfil = 'Data profil';
const String judulDataStatus = 'Data status';

/// Kotak bergaris yang bisa dibuka-tutup. Isinya tetap hidup selama ditutup, jadi tidak dimuat ulang saat dibuka lagi.
class KotakLipat extends StatelessWidget {
  const KotakLipat({super.key, required this.judul, this.keterangan, this.terbukaAwal = false, required this.children});

  final String judul;
  final String? keterangan;
  final bool terbukaAwal;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Material(
      color: Warna.tinta50,
      shape: const RoundedRectangleBorder(borderRadius: Sudut.rSedang, side: BorderSide(color: Warna.garis)),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: terbukaAwal,
        maintainState: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: Jarak.s4),
        childrenPadding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s3),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: Text(judul, style: tema.titleSmall),
        subtitle: keterangan == null ? null : Text(keterangan!, style: tema.bodySmall),
        children: children,
      ),
    );
  }
}

/// Editor program: apa saja yang sudah terkumpul tanpa ditanyakan (nama kolom saja, tanpa nilai), supaya pertanyaan
/// tambahan hanya untuk yang belum ada. Tertutup di awal. Data status mengikuti [jenjang] yang sedang dicentang.
class DataOtomatisEditor extends StatelessWidget {
  const DataOtomatisEditor({super.key, required this.peran, required this.seminar, required this.jenjang});

  final PeranProgram peran;
  final bool seminar;

  /// Status yang dicentang, dalam urutan tetap.
  final List<String> jenjang;

  /// Seminar mewajibkan foto di profil tetapi tidak menyalinnya ke pendaftaran.
  String _label(KolomProfil k) => seminar && k.kunci == 'adaFoto' ? '${k.label} (wajib ada, tetapi tidak tersalin ke pendaftaran seminar)' : k.label;

  /// Isian yang selalu ada di formulir peran ini, di luar profil dan pertanyaan tambahan.
  List<String> get _bawaan => [
    if (peran.staf) ...[
      'Mapel yang ingin dipegang (${Kontrak.batasPilihanMapelMin} sampai ${Kontrak.batasPilihanMapelMaks})',
      'Pengalaman mengajar (tidak wajib)',
      'Kesanggupan mengikuti seluruh program',
      'Persetujuan data dan rekaman kelas, serta tampil di tim pengajar (tidak wajib)',
    ] else if (seminar)
      'Persetujuan penyimpanan data'
    else
      'Persetujuan data, rekaman kelas, dan kontrak belajar',
    'Izin orang tua atau wali (pendaftar di bawah ${Kontrak.batasUsiaDewasa} tahun)',
  ];

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    Widget sub(String judul) => Padding(
      padding: const EdgeInsets.only(top: Jarak.s3, bottom: Jarak.s1),
      child: Semantics(header: true, child: Text(judul, style: tema.titleSmall)),
    );
    Widget butir(String teks) => Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(child: Text('•  ')),
          Expanded(child: Text(teks, style: tema.bodyMedium)),
        ],
      ),
    );
    return KotakLipat(
      judul: 'Data otomatis',
      keterangan: 'Sudah ikut tanpa perlu ditanyakan. Buka untuk melihat daftarnya.',
      children: [
        Text('Semua di bawah ini sudah terkumpul otomatis, jadi tidak perlu ditanyakan lagi di pertanyaan tambahan.', style: tema.bodyMedium),
        sub(judulDataProfil),
        for (final k in kolomDataProfil) butir(_label(k)),
        sub(judulDataStatus),
        if (jenjang.isEmpty)
          Text('Centang status yang boleh mendaftar untuk melihat data status yang ikut.', style: tema.bodySmall)
        else
          for (final j in jenjang) ...[
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s1, bottom: 2),
              child: Text(labelJenjang[j]!, style: tema.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta900)),
            ),
            for (final k in kolomDataStatus[j]!) butir(k.label),
          ],
        sub('Isian bawaan formulir'),
        for (final b in _bawaan) butir(b),
      ],
    );
  }
}
