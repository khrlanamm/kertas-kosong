import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/model.dart' show JenisProgram, StatusPendaftar;
import '../../../../tema.dart';

/// Pendaftar yang ditolak tidak bisa mendaftar ulang di program yang sama (server: `GALAT_DITOLAK`), jadi pesannya menyebut aturan itu.
const String _sesudahDitolak = 'Kamu tidak bisa mendaftar lagi di program ini. Bila menurutmu ada kekeliruan, hubungi panitia.';

/// Kalimat status pendaftaran sendiri (menunggu, diterima, ditolak). Dipakai daftar program, halaman program, dan formulir.
String pesanStatusDaftar(PendaftarProgram saya, JenisProgram jenis) {
  if (jenis == JenisProgram.seminar) {
    return switch (saya.status) {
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
class KartuStatusDaftar extends StatelessWidget {
  const KartuStatusDaftar({super.key, required this.saya, required this.jenis, this.aksi});

  final PendaftarProgram saya;
  final JenisProgram jenis;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final (warna, ikon) = switch (saya.status) {
      StatusPendaftar.diterima => (Warna.benar, Icons.verified),
      StatusPendaftar.menunggu => (Warna.raguTeks, Icons.hourglass_top),
      StatusPendaftar.ditolak => (Warna.salah, Icons.cancel_outlined),
    };
    return Card(
      color: Color.alphaBlend(warna.withValues(alpha: 0.07), Colors.white),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(ikon, color: warna, size: 28, semanticLabel: saya.status.label),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    saya.status.label,
                    style: TextStyle(color: warna, fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Text(pesanStatusDaftar(saya, jenis)),
                  if (saya.catatanAdmin.isNotEmpty) ...[const SizedBox(height: 6), Text('Catatan panitia: ${saya.catatanAdmin}')],
                  if (aksi != null) ...[const SizedBox(height: 12), aksi!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
