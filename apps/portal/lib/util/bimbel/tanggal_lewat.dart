// Tanggal yang sudah lewat di program draf: hampir selalu salah pilih tahun, dan server tidak menolaknya. Murni: tanpa jam sendiri.

import '../../data/bimbel/model_program.dart';
import '../waktu.dart';
import 'kesiapan_ui.dart' show ButirKesiapan;

/// Peringatan untuk draf [p] yang tanggalnya sudah lewat pada [sekarang]; kosong untuk status lain. Hanya sebab yang paling luas
/// yang disebut: program yang sudah berakhir tidak mengulang fase dan pendaftarannya.
List<ButirKesiapan> butirTanggalLewat(ProgramBimbel p, DateTime sekarang) {
  if (p.status != StatusProgram.draf) return const [];
  final berakhir = p.berakhir;
  if (berakhir != null && !sekarang.isBefore(berakhir)) {
    return [
      (
        kode: 'programBerakhir',
        pesan: 'Program sudah berakhir sejak ${formatTanggal(berakhir)}, jadi tidak ada yang bisa mendaftar atau absen. Periksa tahunnya.',
        langkah: 'info',
      ),
    ];
  }
  final akhirFase = p.fase.isEmpty ? null : p.fase.last.akhir;
  if (akhirFase != null && !sekarang.isBefore(akhirFase)) {
    return [(kode: 'faseLewat', pesan: 'Semua fase sudah lewat (${formatTanggal(akhirFase)}). Periksa tanggalnya.', langkah: 'struktur')];
  }
  return [
    for (final peran in PeranProgram.values)
      if (p.aturan(peran).status(sekarang) == StatusPendaftaran.ditutup)
        (
          kode: 'pendaftaranTutup_${peran.nilai}',
          pesan: 'Pendaftaran ${peran.nilai} sudah ditutup sejak ${formatTanggal(p.aturan(peran).tutup!)}.',
          langkah: 'pendaftaran',
        ),
  ];
}
