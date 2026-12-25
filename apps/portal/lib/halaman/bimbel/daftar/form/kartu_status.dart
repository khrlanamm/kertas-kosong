import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/model.dart' show JenisProgram, StatusPendaftar;
import '../../../../tema.dart';
import '../../../kabar/tombol_pesan_penerimaan.dart';

/// Pendaftar yang ditolak tidak bisa mendaftar ulang di program yang sama (server: `GALAT_DITOLAK`), jadi pesannya menyebut aturan itu.
const String _sesudahDitolak = 'Kamu tidak bisa mendaftar lagi di program ini. Bila menurutmu ada kekeliruan, hubungi panitia.';

/// Kalimat status pendaftaran sendiri (menunggu, diterima, ditolak). Dipakai daftar program, halaman program, dan formulir. [selesai]:
/// programnya sudah selesai.
String pesanStatusDaftar(PendaftarProgram saya, JenisProgram jenis, {bool selesai = false}) {
  if (selesai && saya.status == StatusPendaftar.menunggu) return 'Program ini selesai sebelum pendaftaranmu sempat diputuskan panitia.';
  if (jenis == JenisProgram.seminar) {
    return switch (saya.status) {
      StatusPendaftar.diterima when saya.hadir != null => 'Kamu sudah hadir. Terima kasih sudah datang.',
      StatusPendaftar.diterima when selesai => 'Seminar ini sudah selesai.',
      StatusPendaftar.diterima => 'Kamu sudah terdaftar. Sampai jumpa di acara!',
      StatusPendaftar.menunggu => 'Pendaftaranmu sudah masuk dan sedang diverifikasi panitia.',
      StatusPendaftar.ditolak => 'Mohon maaf, pendaftaranmu di program ini tidak diterima. $_sesudahDitolak',
    };
  }
  final peran = saya.peran;
  return switch (saya.status) {
    StatusPendaftar.diterima =>
      peran.staf
          ? 'Kamu diterima sebagai ${peran.label.toLowerCase()}. Penempatan kelas dan mapel diatur panitia.'
          : (saya.kelas == null ? 'Kamu diterima. Pembagian kelas akan diumumkan panitia.' : 'Kamu diterima di Kelas ${saya.kelas}.'),
    StatusPendaftar.menunggu => 'Pendaftaranmu sebagai ${peran.label.toLowerCase()} sudah masuk dan sedang ditinjau panitia.',
    StatusPendaftar.ditolak =>
      'Mohon maaf, pendaftaranmu sebagai ${peran.label.toLowerCase()} di program ini tidak diterima. $_sesudahDitolak',
  };
}

/// Kartu status pendaftaran sendiri. Status ditandai ikon dan teks (tidak mengandalkan warna saja); [aksi] opsional di bawah.
/// [selesai]: programnya sudah selesai.
class KartuStatusDaftar extends StatelessWidget {
  const KartuStatusDaftar({super.key, required this.saya, required this.jenis, this.selesai = false, this.aksi});

  final PendaftarProgram saya;
  final JenisProgram jenis;
  final bool selesai;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final (nada, ikon) = switch (saya.status) {
      StatusPendaftar.diterima => (Nada.sukses, Icons.verified),
      StatusPendaftar.menunggu => (Nada.peringatan, Icons.hourglass_top),
      StatusPendaftar.ditolak => (Nada.bahaya, Icons.cancel_outlined),
    };
    final tema = Theme.of(context).textTheme;
    return Card(
      color: nada.latar,
      shape: RoundedRectangleBorder(borderRadius: Sudut.rBesar, side: BorderSide(color: nada.garis)),
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(ikon, color: nada.ikon, size: 28, semanticLabel: saya.status.label),
            const SizedBox(width: Jarak.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(saya.status.label, style: tema.titleMedium?.copyWith(color: nada.teks)),
                  const SizedBox(height: Jarak.s1),
                  Text(pesanStatusDaftar(saya, jenis, selesai: selesai), style: tema.bodyMedium?.copyWith(color: nada.teks)),
                  if (saya.catatanAdmin.isNotEmpty) ...[
                    const SizedBox(height: Jarak.s2),
                    Text('Catatan panitia: ${saya.catatanAdmin}', style: tema.bodyMedium?.copyWith(color: nada.teks)),
                  ],
                  // Pesan penerimaan (A-183): tampil hanya bila program punya pesan aktif untuk peran ini. Pesan seminar berisi persiapan
                  // menjelang acara, jadi tidak ditawarkan lagi sesudah selesai.
                  if (saya.status == StatusPendaftar.diterima && !(selesai && jenis == JenisProgram.seminar))
                    TombolPesanPenerimaan(programId: saya.programId, jarakAtas: Jarak.s3),
                  if (aksi != null) ...[const SizedBox(height: Jarak.s3), aksi!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
