import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../tema.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../widget/umum.dart';
import 'pemantauan/penyedia.dart';
import 'pemantauan/ringkasan.dart';
import 'pemantauan/tabel_kehadiran.dart';
import 'widget_program.dart' show KepalaLangkah;

/// Langkah "Pemantauan" editor program: hitungan kesiapan operasional dan tabel kehadiran per pertemuan.
/// Tautan kesiapan lengkap ada di panel di atas editor; di sini hanya hitungannya.
class LangkahPemantauan extends ConsumerWidget {
  const LangkahPemantauan({super.key, required this.programId});

  final String programId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Menit berganti: hitung ulang status pertemuan (absen terbuka atau sudah tertutup) tanpa membangun tiap detik.
    ref.watch(menitServerProvider);
    final program = ref.watch(programBimbelProvider(programId));
    final pertemuan = ref.watch(pertemuanProgramProvider(programId));
    // Tautan Meet hanya pelengkap hitungan: galat atau memuat tidak menghalangi layar.
    final meet = ref.watch(meetProgramProvider(programId)).value;

    Widget bungkus(Widget isi) => ListView(children: [Lebar(maks: 900, child: isi)]);

    return program.when(
      loading: () => const Memuat(pesan: 'Memuat pemantauan...'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(programId))),
      data: (p) {
        if (p == null) return bungkus(const Kosong(ikon: Icons.search_off, judul: 'Program tidak ditemukan', pesan: 'Program ini mungkin sudah dihapus.'));
        return pertemuan.when(
          loading: () => const Memuat(pesan: 'Memuat pertemuan...'),
          error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(pertemuanProgramProvider(programId))),
          data: (daftar) {
            if (daftar.isEmpty) {
              return bungkus(
                const Kosong(
                  ikon: Icons.event_busy,
                  judul: 'Belum ada pertemuan',
                  pesan: 'Pertemuan dibuat dari langkah Struktur. Setelah itu hitungan kehadiran muncul di sini.',
                ),
              );
            }
            final sekarang = ref.read(jamServerProvider).sekarang();
            final berakhir = p.sudahBerakhir(sekarang);
            return bungkus(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const KepalaLangkah(),
                  Semantics(header: true, child: Text('Kesiapan operasional', style: Theme.of(context).textTheme.titleMedium)),
                  const SizedBox(height: Jarak.s3),
                  RingkasanKesiapan(pertemuan: daftar, meet: meet, sekarang: sekarang, berakhir: berakhir),
                  const SizedBox(height: Jarak.s6),
                  TabelKehadiran(
                    program: p,
                    pertemuan: daftar,
                    sekarang: sekarang,
                    adaMeet: meet == null || berakhir ? null : {for (final m in meet) if (m.ada) m.id},
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
