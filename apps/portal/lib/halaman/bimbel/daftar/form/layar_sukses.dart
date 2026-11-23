import 'package:material_ui/material_ui.dart';

import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../tema.dart';
import '../../../../widget/umum.dart';

/// Layar konfirmasi setelah pendaftaran terkirim (atau perubahan tersimpan).
class LayarSukses extends StatelessWidget {
  const LayarSukses({super.key, required this.status, required this.ubah, required this.seminar, required this.padaLanjut});

  final StatusPendaftar status;

  /// Mode ubah: data diperbarui, bukan pendaftaran baru.
  final bool ubah;
  final bool seminar;

  /// Lanjut ke beranda (bimbel) atau halaman program (seminar).
  final VoidCallback padaLanjut;

  @override
  Widget build(BuildContext context) {
    final diterima = status == StatusPendaftar.diterima;
    final judul = ubah ? 'Perubahan tersimpan' : 'Pendaftaranmu terkirim';
    final pesan = ubah
        ? 'Datamu sudah diperbarui. Status pendaftaranmu: ${status.label.toLowerCase()}.'
        : diterima
        ? (seminar ? 'Kamu langsung terdaftar. Sampai jumpa di acara!' : 'Selamat, kamu langsung diterima. Buka beranda untuk melihat langkah berikutnya.')
        : 'Pendaftaranmu sudah masuk dan menunggu ditinjau panitia. Kamu bisa memantau statusnya di ${seminar ? 'halaman program' : 'beranda'}.';
    return Lebar(
      maks: 560,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Column(
            children: [
              Icon(diterima ? Icons.verified : Icons.check_circle_outline, size: 56, color: diterima ? Warna.benar : Warna.tinta, semanticLabel: 'Berhasil'),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(judul, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 8),
              Text(pesan, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(key: const ValueKey('tombol-lanjut'), onPressed: padaLanjut, child: Text(seminar ? 'Lihat program' : 'Ke beranda')),
            ],
          ),
        ),
      ),
    );
  }
}
