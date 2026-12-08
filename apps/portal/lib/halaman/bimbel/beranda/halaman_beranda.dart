import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart' show PeranProgram;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/bimbel/providers_sertifikat.dart' show sertifikatSayaProvider;
import '../../../data/providers.dart' show penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/umum.dart';
import '../daftar/bagian_seminar.dart';
import '../../kabar/kartu_kabar_terbaru.dart';
import '../fasilitator/beranda_fasilitator.dart';
import '../peserta/beranda_peserta.dart';
import '../sertifikat/halaman_sertifikat.dart' show SertifikatProgramSaya;
import '../tentor/beranda_tentor.dart';

/// Beranda anggota (`/beranda`): pengarah. Membaca [konteksSayaProvider] lalu menampilkan kartu penjelasan untuk keadaan
/// khusus (belum terdaftar, menunggu, program selesai, belum ditempatkan) atau beranda sesuai peran.
///
/// Tanpa Scaffold sendiri: bilah atas dan menu disediakan `AnggotaShell`.
class HalamanBeranda extends ConsumerWidget {
  const HalamanBeranda({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final konteks = ref.watch(konteksSayaProvider);
    return konteks.when(
      loading: () => const Memuat(pesan: 'Memuat berandamu'),
      error: (e, _) => PesanGalat(
        GalatBimbel.dari(e).pesan,
        ulangi: () {
          ref.invalidate(keanggotaanSayaProvider);
          ref.invalidate(programBimbelProvider);
        },
      ),
      data: (k) => k == null ? const _TanpaKonteks() : _DenganKonteks(konteks: k),
    );
  }
}

/// Satu kartu penjelasan di tengah halaman (mendatar dan tegak) dengan tombol aksi. [rincian] tampil di bawah pesan,
/// mis. nama program dan peran yang sedang ditinjau. Di bawahnya kartu kabar terbaru (kabar umum terlihat semua akun
/// berprofil), yang tidak tampil selama memuat atau bila belum ada kabar. Bisa digulir bila tidak muat (layar pendek atau
/// huruf besar).
class _KartuPengarah extends StatelessWidget {
  const _KartuPengarah({required this.ikon, required this.judul, this.pesan, this.rincian, this.aksi = const []});

  final IconData ikon;
  final String judul;
  final String? pesan;
  final Widget? rincian;
  final List<Widget> aksi;

  @override
  Widget build(BuildContext context) {
    final tepi = Jarak.tepi(context);
    final bawah = [
      ?rincian,
      if (rincian != null && aksi.isNotEmpty) const SizedBox(height: Jarak.s5),
      if (aksi.isNotEmpty) Wrap(spacing: Jarak.s2, runSpacing: Jarak.s2, alignment: WrapAlignment.center, children: aksi),
    ];
    return LayoutBuilder(
      builder: (context, batas) => SingleChildScrollView(
        padding: EdgeInsets.all(tepi),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: math.max(0, batas.maxHeight - tepi * 2)),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Kosong(
                    ikon: ikon,
                    judul: judul,
                    pesan: pesan,
                    aksi: bawah.isEmpty ? null : Column(mainAxisSize: MainAxisSize.min, children: bawah),
                  ),
                  const BagianSeminar(jarakAtas: Jarak.s5),
                  const KartuKabarTerbaru(jarakAtas: Jarak.s5),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nama program dan peran pendaftaran yang sedang ditinjau, dalam kotak tinta muda di dalam kartu pengarah.
class _RincianPendaftaran extends StatelessWidget {
  const _RincianPendaftaran({required this.program, required this.peran});

  final String program;
  final String peran;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.garis)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(program, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: Jarak.s2),
          Label('Peran: $peran', nada: Nada.info),
        ],
      ),
    ),
  );
}

class _TanpaKonteks extends ConsumerWidget {
  const _TanpaKonteks();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(penggunaProvider).value?.admin ?? false;
    if (admin) {
      return _KartuPengarah(
        ikon: Icons.admin_panel_settings_outlined,
        judul: 'Kamu masuk sebagai admin',
        pesan: 'Beranda anggota terisi bila akunmu terdaftar di sebuah program. Kelola program dan pendaftar lewat panel admin.',
        aksi: [FilledButton(onPressed: () => context.go(Rute.adminProgram), child: const Text('Buka panel admin'))],
      );
    }
    return _KartuPengarah(
      ikon: Icons.how_to_reg_outlined,
      judul: 'Belum terdaftar',
      pesan: 'Kamu belum terdaftar di program bimbel mana pun. Lihat program yang pendaftarannya dibuka.',
      aksi: [FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program'))],
    );
  }
}

class _DenganKonteks extends ConsumerWidget {
  const _DenganKonteks({required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = konteks;
    final program = k.program;
    if (!k.diterima) return _Menunggu(konteks: k);
    if (program == null) {
      return _KartuPengarah(
        ikon: Icons.help_outline,
        judul: 'Program belum bisa dibuka',
        pesan: 'Program ini sedang disiapkan atau sudah dihapus panitia. Coba lagi nanti atau daftar program lain.',
        aksi: [FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Daftar program baru'))],
      );
    }
    if (program.sudahBerakhir(ref.watch(sekarangMenitProvider))) {
      return _KartuPengarah(
        ikon: Icons.flag_outlined,
        judul: 'Program sudah selesai',
        pesan: 'Terima kasih sudah ikut ${program.judul}. Peringkat akhir dan perpustakaan masih bisa kamu buka.',
        // Sertifikat program ini (bila sudah disiapkan panitia) tampil di atas tombol.
        rincian: (ref.watch(sertifikatSayaProvider).value ?? const []).any((s) => s.programId == program.id)
            ? SertifikatProgramSaya(programId: program.id)
            : null,
        aksi: [
          FilledButton(onPressed: () => context.go(Rute.peringkat), child: const Text('Lihat peringkat')),
          OutlinedButton(onPressed: () => context.go(Rute.perpustakaan), child: const Text('Buka perpustakaan')),
          if (program.konsultasiTerbuka) OutlinedButton(onPressed: () => context.go(Rute.konsultasi), child: const Text('Konsultasi jurusan')),
          TextButton(onPressed: () => context.go(Rute.daftar), child: const Text('Daftar program baru')),
        ],
      );
    }
    if (k.peran == PeranProgram.peserta) {
      if (k.kelas == null) {
        return const _KartuPengarah(
          ikon: Icons.groups_outlined,
          judul: 'Kelasmu belum ditentukan panitia',
          pesan: 'Pendaftaranmu sudah diterima. Panitia sedang membagi kelas, dan beranda lengkap muncul setelah kelasmu ditentukan.',
        );
      }
      return BerandaPeserta(konteks: k);
    }
    // Staf diterima: butuh slot (kelas dan mapel) untuk beranda.
    final slot = ref.watch(slotSayaProvider);
    return slot.when(
      loading: () => const Memuat(pesan: 'Memuat penempatanmu'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(slotProgramProvider(k.programId))),
      data: (daftar) {
        if (daftar.isEmpty) {
          return const _KartuPengarah(
            ikon: Icons.event_seat_outlined,
            judul: 'Penempatanmu belum ditentukan',
            pesan: 'Pendaftaranmu sudah diterima. Panitia sedang menempatkan tim pengajar ke kelas dan mapel. Kamu akan melihat jadwalmu di sini setelah ditempatkan.',
          );
        }
        return k.peran == PeranProgram.tentor ? BerandaTentor(konteks: k) : BerandaFasilitator(konteks: k);
      },
    );
  }
}

class _Menunggu extends ConsumerStatefulWidget {
  const _Menunggu({required this.konteks});

  final KonteksSaya konteks;

  @override
  ConsumerState<_Menunggu> createState() => _MenungguState();
}

class _MenungguState extends ConsumerState<_Menunggu> {
  bool _sibuk = false;

  Future<void> _batalkan() async {
    final ya = await konfirmasi(
      context,
      judul: 'Batalkan pendaftaran?',
      isi: 'Pendaftaranmu akan dibatalkan. Kamu bisa mendaftar lagi selama pendaftaran masih dibuka.',
      ya: 'Batalkan pendaftaran',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    setState(() => _sibuk = true);
    try {
      final berhasil = await ref.read(fungsiBimbelProvider).batalDaftarProgram(widget.konteks.programId);
      if (!mounted) return;
      if (berhasil) {
        tampilkanPesan(context, 'Pendaftaran dibatalkan.');
      } else {
        tampilkanPesan(context, 'Pendaftaranmu sudah diproses panitia, jadi tidak bisa dibatalkan lagi.', galat: true);
      }
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.konteks;
    final judulProgram = k.program?.judul.trim() ?? '';
    return _KartuPengarah(
      ikon: Icons.hourglass_top_outlined,
      judul: 'Pendaftaranmu sedang ditinjau panitia',
      pesan: 'Kamu akan melihat beranda lengkap setelah diterima.',
      rincian: _RincianPendaftaran(program: judulProgram.isEmpty ? 'Program bimbel' : judulProgram, peran: k.peran.label),
      aksi: [
        FilledButton(onPressed: _sibuk ? null : () => context.push(Rute.program(k.programId)), child: const Text('Lihat program')),
        OutlinedButton(onPressed: _sibuk ? null : _batalkan, child: Text(_sibuk ? 'Membatalkan...' : 'Batalkan pendaftaran')),
      ],
    );
  }
}
