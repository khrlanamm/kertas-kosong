import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/model.dart' show StatusPendaftar;
import '../../../data/providers.dart' show AkunIni, penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/latar_program.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart';
import '../../../widget/umum.dart';
import '../daftar/form/penyedia_daftar.dart' show pendaftarSayaProvider;
import 'halaman_peringkat.dart';
import 'halaman_perpustakaan.dart';

/// Isi arsip program, dengan judul halamannya.
enum IsiArsip {
  peringkat('Peringkat akhir'),
  perpustakaan('Perpustakaan');

  const IsiArsip(this.judul);

  final String judul;
}

/// Peringkat akhir (`/program/:id/peringkat`) atau perpustakaan (`/program/:id/perpustakaan`) satu program (A-03, A-199). Halaman
/// `/peringkat` dan `/perpustakaan` mengikuti keanggotaan, yang berpindah begitu orangnya mendaftar di program berikutnya; program
/// lamanya dibuka lewat sini. Hanya untuk admin dan orang yang pendaftarannya di program itu diterima. Peran dan kelasnya dibaca dari
/// pendaftaran itu, jadi barisnya sendiri di papan tetap ditandai.
class HalamanArsipProgram extends ConsumerWidget {
  const HalamanArsipProgram({super.key, required this.programId, required this.isi});

  final String programId;
  final IsiArsip isi;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(Rute.program(programId))),
      title: JudulBilah(isi.judul),
      actions: const [MenuAkun()],
    ),
    body: _isi(context, ref),
  );

  Widget _isi(BuildContext context, WidgetRef ref) {
    final pengguna = ref.watch(penggunaProvider);
    final pendaftaran = ref.watch(pendaftarSayaProvider(programId)).akunIni;
    final admin = pengguna.value?.admin ?? false;
    final saya = pendaftaran.value;
    if (!admin && saya?.status != StatusPendaftar.diterima) {
      if (pendaftaran.hasError) {
        return PesanGalat(GalatBimbel.dari(pendaftaran.error!).pesan, ulangi: () => ref.invalidate(pendaftarSayaProvider(programId)));
      }
      if (!pendaftaran.hasValue || (!pengguna.hasValue && !pengguna.hasError)) return const Memuat(pesan: 'Memuat program');
      return ListView(
        children: [
          Lebar(
            maks: 640,
            child: Kosong(
              ikon: Icons.lock_outline,
              judul: 'Khusus anggota program ini',
              pesan: 'Peringkat akhir dan perpustakaan hanya untuk yang diterima di program ini.',
              aksi: FilledButton(onPressed: () => context.go(Rute.program(programId)), child: const Text('Lihat program')),
            ),
          ),
        ],
      );
    }
    return IsiProgram(
      key: ValueKey(programId),
      programId: programId,
      pembangun: (context, tampil) {
        final anggota = saya == null
            ? null
            : Keanggotaan(uid: tampil.uid, programId: programId, peran: saya.peran, status: saya.status, kelas: saya.kelas);
        final arsip = TampilProgram(program: tampil.program, uid: tampil.uid, admin: tampil.admin, anggota: anggota);
        return switch (isi) {
          IsiArsip.peringkat => IsiPeringkat(tampil: arsip, arsip: true),
          IsiArsip.perpustakaan => IsiPerpustakaan(tampil: arsip, arsip: true),
        };
      },
    );
  }
}
