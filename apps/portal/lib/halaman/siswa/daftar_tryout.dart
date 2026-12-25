import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/bimbel/providers_bimbel.dart' show konteksSayaProvider;
import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../util/waktu.dart';
import '../../widget/kepala_halaman.dart';
import '../../widget/umum.dart';

/// Daftar tryout (`/ujian`), isi `AnggotaShell`. Tryout umum tampil untuk semua akun; tryout milik program hanya untuk anggota
/// program itu yang sudah diterima, dan untuk yang pernah mengerjakannya. Pendaftaran dan jadwal program ada di halaman bimbel.
class HalamanDaftarTryout extends ConsumerWidget {
  const HalamanDaftarTryout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ujian = ref.watch(ujianTerbitProvider);
    final sesiAsync = ref.watch(sesiSayaProvider);
    final sesi = sesiAsync.value ?? const [];
    final konteks = ref.watch(konteksSayaProvider).value;
    final sekarang = ref.watch(detakProvider).value ?? DateTime.now();

    final programDiterima = konteks != null && konteks.diterima ? konteks.programId : null;

    // Tanpa Scaffold sendiri: bilah atas (merek ke beranda, menu akun) dan menu disediakan `AnggotaShell`.
    return ListView(
      children: [
        Lebar(
          maks: 800,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KepalaHalaman(
                judul: 'Tryout',
                keterangan: konteks?.stafDiterima ?? false
                    ? 'Tryout yang sedang dan akan dikerjakan peserta.'
                    : 'Semangat, adik pejuang. Kerjakan tryout di sini.',
              ),
              ujian.when(
                loading: () => const Padding(padding: EdgeInsets.all(Jarak.s10), child: Memuat(pesan: 'Memuat tryout')),
                error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(ujianTerbitProvider)),
                data: (semua) {
                  // Tanpa sesi, tryout yang sudah selesai tampil seolah belum dikerjakan.
                  if (!sesiAsync.hasValue) {
                    return sesiAsync.hasError
                        ? PesanGalat(GalatBimbel.dari(sesiAsync.error!).pesan, ulangi: () => ref.invalidate(sesiSayaProvider))
                        : const Padding(padding: EdgeInsets.all(Jarak.s10), child: Memuat(pesan: 'Memuat tryout'));
                  }
                  final pernahIkut = {for (final s in sesi) s.ujianId};
                  final daftar = urutanTryoutSiswa([
                    for (final u in semua)
                      if (u.programId == null || u.programId == programDiterima || pernahIkut.contains(u.id)) u,
                  ], sekarang);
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
                                child: _KartuUjian(
                                  ujian: u,
                                  sesi: sesi.where((s) => s.ujianId == u.id).firstOrNull,
                                  sekarang: sekarang,
                                  hanyaMelihat: u.programId != null && (konteks?.stafDiterima ?? false),
                                ),
                              ),
                          ],
                        );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KartuUjian extends StatelessWidget {
  const _KartuUjian({required this.ujian, required this.sesi, required this.sekarang, required this.hanyaMelihat});

  final Ujian ujian;
  final Sesi? sesi;
  final DateTime sekarang;

  /// Tentor atau fasilitator tidak bisa mengerjakan tryout program.
  final bool hanyaMelihat;

  @override
  Widget build(BuildContext context) {
    final (label, nada) = statusUjianSiswa(ujian, sesi, sekarang, hanyaMelihat: hanyaMelihat);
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
                    Text(formatRentangSingkat(ujian.buka, ujian.tutup), style: tema.bodySmall),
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

/// [daftar] menurut yang paling dekat: yang sedang dibuka (paling cepat ditutup dulu), yang akan dibuka (paling cepat dibuka dulu),
/// lalu yang sudah ditutup (terakhir ditutup dulu).
List<Ujian> urutanTryoutSiswa(List<Ujian> daftar, DateTime sekarang) {
  (int, int) kunci(Ujian u) => u.sudahTutup(sekarang)
      ? (2, -u.tutup.millisecondsSinceEpoch)
      : u.belumDibuka(sekarang)
      ? (1, u.buka.millisecondsSinceEpoch)
      : (0, u.tutup.millisecondsSinceEpoch);
  return [...daftar]..sort((a, b) {
    final (golonganA, waktuA) = kunci(a);
    final (golonganB, waktuB) = kunci(b);
    if (golonganA != golonganB) return golonganA.compareTo(golonganB);
    return waktuA != waktuB ? waktuA.compareTo(waktuB) : a.judul.compareTo(b.judul);
  });
}

/// Label status tryout dari sudut pandang peserta beserta nadanya; nada null = status netral (belum atau sudah lewat).
/// [hanyaMelihat]: pembacanya tidak bisa mengerjakannya.
(String, Nada?) statusUjianSiswa(Ujian u, Sesi? s, DateTime sekarang, {bool hanyaMelihat = false}) {
  if (u.selesaiOleh(s)) return ('Selesai dikerjakan', Nada.sukses);
  if (u.belumDibuka(sekarang)) return ('Dibuka ${formatTanggalSingkat(u.buka)}', Nada.info);
  if (u.sudahTutup(sekarang)) return (s == null ? 'Ditutup' : 'Ditutup, sebagian dikerjakan', null);
  if (s != null) return ('Sedang dikerjakan', Nada.peringatan);
  if (hanyaMelihat) return ('Sedang berlangsung', Nada.sukses);
  return ('Bisa dikerjakan sekarang', Nada.sorot);
}
