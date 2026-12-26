import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart' show penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../umum.dart';
import 'komponen_umum.dart';
import 'provider_bersama.dart';

/// Pembangun isi layar untuk satu program yang sudah dimuat.
typedef PembangunProgram = Widget Function(BuildContext context, TampilProgram tampil);

/// Latar layar bersama di cangkang anggota (jadwal, perpustakaan, peringkat). Menentukan program yang ditampilkan:
/// program keanggotaan akun ini, atau, untuk admin tanpa keanggotaan, program yang dipilih lewat pemilih di atas layar
/// ("admin tanpa konteks melihat semua"). Menangani keadaan memuat, galat, belum terdaftar, dan program yang belum terbaca.
class LatarProgram extends ConsumerWidget {
  const LatarProgram({super.key, required this.pembangun, this.lebar = 960});

  final PembangunProgram pembangun;

  /// Lebar isi halaman ([Lebar.maks]); pemilih program admin di atasnya selebar itu juga.
  final double lebar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final konteks = ref.watch(konteksSayaProvider);
    final pengguna = ref.watch(penggunaProvider);
    return konteks.when(
      loading: () => const Memuat(pesan: 'Memuat programmu'),
      error: (e, _) => PesanGalat(
        GalatBimbel.dari(e).pesan,
        ulangi: () {
          ref.invalidate(keanggotaanSayaProvider);
          ref.invalidate(programBimbelProvider);
        },
      ),
      data: (k) {
        if (k == null || k.programId.isEmpty) {
          if (pengguna.isLoading && !pengguna.hasValue) return const Memuat(pesan: 'Memuat programmu');
          if (pengguna.value?.admin ?? false) return _PilihAdmin(pembangun: pembangun, lebar: lebar);
          return const _BelumTerdaftar();
        }
        return IsiProgram(key: ValueKey(k.programId), programId: k.programId, pembangun: pembangun);
      },
    );
  }
}

/// Memuat satu program menurut id dan menyerahkannya ke [pembangun]; juga dipakai layar pertemuan yang membawa id program.
class IsiProgram extends ConsumerWidget {
  const IsiProgram({super.key, required this.programId, required this.pembangun});

  final String programId;
  final PembangunProgram pembangun;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tampil = ref.watch(tampilProgramProvider(programId));
    return tampil.when(
      loading: () => const Memuat(pesan: 'Memuat program'),
      error: (e, _) => PesanGalat(
        GalatBimbel.dari(e).pesan,
        ulangi: () {
          ref.invalidate(programBimbelProvider(programId));
          ref.invalidate(keanggotaanSayaProvider);
        },
      ),
      data: (t) => t == null ? const ProgramTakTerbaca() : pembangun(context, t),
    );
  }
}

/// Program yang tidak bisa dibaca akun ini: masih draf, sedang dihapus, atau sudah tidak ada. Tanpa "Coba lagi", karena diulang pun
/// jawabannya sama.
class ProgramTakTerbaca extends StatelessWidget {
  const ProgramTakTerbaca({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    children: const [
      Lebar(
        maks: 640,
        child: Kosong(
          ikon: Icons.help_outline,
          judul: 'Program belum bisa dibuka',
          pesan: 'Program ini sedang disiapkan atau sudah dihapus panitia. Coba lagi nanti.',
        ),
      ),
    ],
  );
}

class _BelumTerdaftar extends StatelessWidget {
  const _BelumTerdaftar();

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      Lebar(
        maks: 640,
        child: Kosong(
          ikon: Icons.how_to_reg_outlined,
          judul: 'Belum terdaftar',
          pesan: 'Kamu belum terdaftar di program bimbel mana pun. Lihat program yang pendaftarannya dibuka.',
          aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program')),
        ),
      ),
    ],
  );
}

class _PilihAdmin extends ConsumerWidget {
  const _PilihAdmin({required this.pembangun, required this.lebar});

  final PembangunProgram pembangun;
  final double lebar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daftar = ref.watch(programAdminProvider);
    return daftar.when(
      loading: () => const Memuat(pesan: 'Memuat daftar program'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programAdminProvider)),
      data: (semua) {
        final program = [
          for (final p in semua)
            if (p.bimbel && p.status != StatusProgram.dihapus) p,
        ];
        if (program.isEmpty) {
          return ListView(
            children: const [
              Lebar(
                maks: 640,
                child: Kosong(ikon: Icons.event_note_outlined, judul: 'Belum ada program bimbel', pesan: 'Buat program lewat panel admin, lalu kembali ke sini.'),
              ),
            ],
          );
        }
        final pilihan = ref.watch(pilihanProgramAdminProvider);
        // Daftarnya terbaru dulu, jadi yang pertama sering sebuah draf kosong: dahulukan program asli yang terbit.
        final dipilih = program.any((p) => p.id == pilihan) ? pilihan! : (program.where((p) => p.terbit && !p.uji).firstOrNull ?? program.first).id;
        return Column(
          children: [
            // Pemilih sejajar dengan tepi isi halaman supaya tidak menggantung di layar lebar.
            Lebar(
              maks: lebar,
              padding: EdgeInsets.fromLTRB(Jarak.tepi(context), Jarak.s3, Jarak.tepi(context), 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: DropdownFilter<String>(
                    label: 'Program yang dilihat (admin)',
                    nilai: dipilih,
                    opsi: [for (final p in program) (p.id, judulDenganStatus(p))],
                    padaUbah: (v) => ref.read(pilihanProgramAdminProvider.notifier).pilih(v),
                  ),
                ),
              ),
            ),
            Expanded(
              child: IsiProgram(key: ValueKey(dipilih), programId: dipilih, pembangun: pembangun),
            ),
          ],
        );
      },
    );
  }
}
