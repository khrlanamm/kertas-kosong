import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/bimbel/providers_bimbel.dart' show konteksSayaProvider;
import '../../data/model.dart';
import '../../data/providers.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../util/waktu.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/kepala_halaman.dart';
import '../../widget/umum.dart';

/// Daftar tryout (`/ujian`). Tryout umum tampil untuk semua akun; tryout milik program hanya untuk anggota program itu yang
/// sudah diterima. Pendaftaran dan jadwal program ada di halaman bimbel.
class HalamanDaftarTryout extends ConsumerWidget {
  const HalamanDaftarTryout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pengguna = ref.watch(penggunaProvider).value;
    final ujian = ref.watch(ujianTerbitProvider);
    final sesi = ref.watch(sesiSayaProvider).value ?? const [];
    final konteks = ref.watch(konteksSayaProvider).value;
    final sekarang = ref.watch(detakProvider).value ?? DateTime.now();

    final programDiterima = konteks != null && konteks.diterima ? konteks.programId : null;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(tooltip: 'Beranda', icon: const Icon(Icons.home_outlined), onPressed: () => context.go(Rute.akar)),
        title: const Text('Tryout', overflow: TextOverflow.ellipsis),
        actions: const [MenuAkun()],
      ),
      body: ListView(
        children: [
          Lebar(
            maks: 800,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KepalaHalaman(
                  judul: 'Halo, ${pengguna?.nama.split(' ').first ?? ''}!',
                  keterangan: 'Semangat, adik pejuang. Kerjakan tryout di sini.',
                ),
                ujian.when(
                  loading: () => const Padding(padding: EdgeInsets.all(Jarak.s10), child: Memuat()),
                  error: (e, _) => PesanGalat('Gagal memuat daftar tryout: $e'),
                  data: (semua) {
                    final daftar = semua.where((u) => u.programId == null || u.programId == programDiterima).toList();
                    return daftar.isEmpty
                        ? const Kosong(
                            ikon: Icons.event_note_outlined,
                            judul: 'Belum ada tryout',
                            pesan: 'Tryout akan muncul di sini setelah diumumkan panitia. Tryout bimbel hanya untuk peserta yang diterima.',
                          )
                        : Column(
                            children: [
                              for (final u in daftar)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: Jarak.s3),
                                  child: _KartuUjian(ujian: u, sesi: sesi.where((s) => s.ujianId == u.id).firstOrNull, sekarang: sekarang),
                                ),
                            ],
                          );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuUjian extends StatelessWidget {
  const _KartuUjian({required this.ujian, required this.sesi, required this.sekarang});

  final Ujian ujian;
  final Sesi? sesi;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final (label, nada) = statusUjianSiswa(ujian, sesi, sekarang);
    final tema = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Rute.ujianDetail(ujian.id)),
        child: Padding(
          padding: const EdgeInsets.all(Jarak.s4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(color: Warna.tinta100, borderRadius: Sudut.rSedang),
                child: const Icon(Icons.edit_note, color: Warna.tinta700),
              ),
              const SizedBox(width: Jarak.s4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ujian.judul, style: tema.titleMedium),
                    const SizedBox(height: Jarak.s1),
                    Text('${formatTanggalSingkat(ujian.buka)} - ${formatTanggalSingkat(ujian.tutup)}', style: tema.bodySmall),
                    Text('${ujian.subtes.length} subtes · ${ujian.totalSoal} soal · ${formatDurasi(ujian.totalDetik)}', style: tema.bodySmall),
                    const SizedBox(height: Jarak.s2),
                    nada == null ? Label(label, warna: Warna.teksRedup) : Label(label, nada: nada),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: Jarak.s3),
                child: Icon(Icons.chevron_right, color: Warna.teksRedup),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Label status tryout dari sudut pandang peserta beserta nadanya; nada null = status netral (belum atau sudah lewat).
(String, Nada?) statusUjianSiswa(Ujian u, Sesi? s, DateTime sekarang) {
  if (s?.selesai ?? false) return ('Selesai dikerjakan', Nada.sukses);
  if (u.belumDibuka(sekarang)) return ('Dibuka ${formatTanggalSingkat(u.buka)}', Nada.info);
  if (u.sudahTutup(sekarang)) return (s == null ? 'Ditutup' : 'Ditutup, sebagian dikerjakan', null);
  if (s != null) return ('Sedang dikerjakan', Nada.peringatan);
  return ('Bisa dikerjakan sekarang', Nada.sorot);
}
