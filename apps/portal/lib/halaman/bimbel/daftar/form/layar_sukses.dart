import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/teks_persetujuan.dart';
import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../tema.dart';
import '../../../../widget/umum.dart';
import '../../../kabar/tombol_pesan_penerimaan.dart';

/// Layar konfirmasi setelah pendaftaran terkirim (atau perubahan tersimpan). Yang langsung diterima bisa membuka pesan
/// penerimaannya dari sini: popupnya tidak muncul di halaman formulir (`ruteBolehPopup`).
class LayarSukses extends StatelessWidget {
  const LayarSukses({
    super.key,
    required this.programId,
    required this.status,
    required this.ubah,
    required this.seminar,
    required this.padaLanjut,
    this.namaTim,
  });

  final String programId;
  final StatusPendaftar status;

  /// Mode ubah: data diperbarui, bukan pendaftaran baru.
  final bool ubah;
  final bool seminar;

  /// Tentor atau fasilitator yang izin tampil namanya berubah: true bila sekarang nama lengkap. Null bila tidak berubah.
  final bool? namaTim;

  /// Lanjut ke beranda (bimbel) atau halaman program (seminar).
  final VoidCallback padaLanjut;

  @override
  Widget build(BuildContext context) {
    final diterima = status == StatusPendaftar.diterima;
    final judul = ubah ? 'Perubahan tersimpan' : 'Pendaftaranmu terkirim';
    final pesan = ubah
        ? [
            'Datamu sudah diperbarui. Status pendaftaranmu: ${status.label.toLowerCase()}.',
            if (namaTim case final lengkap?) TeksPersetujuan.stafTampilTimBerubah(lengkap: lengkap),
          ].join(' ')
        : diterima
        ? (seminar ? 'Kamu langsung terdaftar. Sampai jumpa di acara!' : 'Selamat, kamu langsung diterima. Buka beranda untuk melihat langkah berikutnya.')
        : 'Pendaftaranmu sudah masuk dan menunggu ditinjau panitia. Kamu bisa memantau statusnya di ${seminar ? 'halaman program' : 'beranda'}.';
    final tema = Theme.of(context).textTheme;
    return Lebar(
      maks: 560,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Jarak.s6, vertical: Jarak.s10),
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: diterima ? Nada.sukses.latar : Warna.tinta100, shape: BoxShape.circle),
                child: Icon(
                  diterima ? Icons.verified : Icons.check_circle_outline,
                  size: 44,
                  color: diterima ? Nada.sukses.ikon : Warna.tinta700,
                  semanticLabel: 'Berhasil',
                ),
              ),
              const SizedBox(height: Jarak.s5),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(judul, textAlign: TextAlign.center, style: tema.headlineSmall),
              ),
              const SizedBox(height: Jarak.s2),
              Text(pesan, textAlign: TextAlign.center, style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
              if (diterima) TombolPesanPenerimaan(programId: programId, jarakAtas: Jarak.s4, rata: Alignment.center),
              const SizedBox(height: Jarak.s6),
              FilledButton(key: const ValueKey('tombol-lanjut'), onPressed: padaLanjut, child: Text(seminar ? 'Lihat program' : 'Ke beranda')),
            ],
          ),
        ),
      ),
    );
  }
}
