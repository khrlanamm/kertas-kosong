import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart' show PeranProgram;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/bimbel/providers_sertifikat.dart' show sertifikatSayaProvider;
import '../../../data/providers.dart' show AkunIni;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../../kabar/kartu_kabar_terbaru.dart';
import '../../kabar/tombol_pesan_penerimaan.dart';
import '../daftar/bagian_seminar.dart';
import '../daftar/form/batal_daftar.dart';
import '../daftar/form/penyedia_daftar.dart';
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
                  // Absen seminar yang sedang dibuka selalu paling atas.
                  const BagianSeminar.spanduk(jarakBawah: Jarak.s5),
                  Kosong(
                    ikon: ikon,
                    judul: judul,
                    pesan: pesan,
                    aksi: bawah.isEmpty ? null : Column(mainAxisSize: MainAxisSize.min, children: bawah),
                  ),
                  const BagianSeminar(jarakAtas: Jarak.s5, spanduk: false),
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

/// Nama program dan peran pendaftaran sendiri, dalam kotak tinta muda di dalam kartu pengarah.
class _RincianPendaftaran extends StatelessWidget {
  const _RincianPendaftaran({required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context) {
    final judul = konteks.program?.judul.trim() ?? '';
    return DecoratedBox(
      decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.garis)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(judul.isEmpty ? 'Program bimbel' : judul, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: Jarak.s2),
            Label('Peran: ${konteks.peran.label}', nada: Nada.info),
          ],
        ),
      ),
    );
  }
}

/// Catatan panitia untuk pendaftar (mis. berkas yang kurang); kosong bila belum ditulis, belum termuat, atau gagal dimuat.
String _catatanPanitia(WidgetRef ref, String programId) =>
    ref.watch(pendaftarSayaProvider(programId).select((a) => a.akunIni.value?.catatanAdmin.trim() ?? ''));

/// Catatan panitia di beranda pendaftar yang menunggu atau belum ditempatkan. Portal tidak mengirim pemberitahuan, jadi catatannya harus
/// ada di halaman pertama yang dibuka orangnya. Tanpa catatan tidak tampil apa pun.
class _CatatanPanitia extends ConsumerWidget {
  const _CatatanPanitia({required this.programId});

  final String programId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catatan = _catatanPanitia(ref, programId);
    if (catatan.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Jarak.s3),
      child: Spanduk(nada: Nada.peringatan, judul: 'Catatan panitia', pesan: catatan),
    );
  }
}

class _TanpaKonteks extends StatelessWidget {
  const _TanpaKonteks();

  @override
  Widget build(BuildContext context) {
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
    if (program == null) {
      return _KartuPengarah(
        ikon: Icons.help_outline,
        judul: 'Program belum bisa dibuka',
        pesan: 'Program ini sedang disiapkan atau sudah dihapus panitia. Coba lagi nanti atau daftar program lain.',
        aksi: [FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Daftar program baru'))],
      );
    }
    if (program.sudahBerakhir(ref.watch(sekarangMenitProvider))) {
      // Diperiksa sebelum "sedang ditinjau": panitia tidak bisa lagi memutuskannya, dan server menolak pembatalannya.
      if (!k.diterima) {
        return _KartuPengarah(
          ikon: Icons.flag_outlined,
          judul: 'Program sudah selesai',
          pesan:
              'Pendaftaranmu di ${program.judul} belum sempat diputuskan panitia sampai program berakhir. '
              'Kamu bisa mendaftar di program berikutnya.',
          aksi: [FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Daftar program baru'))],
        );
      }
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
    if (!k.diterima) return _Menunggu(konteks: k);
    if (k.peran == PeranProgram.peserta) return k.kelas == null ? _BaruDiterima(konteks: k) : BerandaPeserta(konteks: k);
    // Staf diterima: butuh slot (kelas dan mapel) untuk beranda.
    final slot = ref.watch(slotSayaProvider);
    return slot.when(
      loading: () => const Memuat(pesan: 'Memuat penempatanmu'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(slotProgramProvider(k.programId))),
      data: (daftar) {
        if (daftar.isEmpty) return _BaruDiterima(konteks: k);
        return k.peran == PeranProgram.tentor ? BerandaTentor(konteks: k) : BerandaFasilitator(konteks: k);
      },
    );
  }
}

/// Diterima, tetapi kelas (peserta) atau penempatannya (tentor, fasilitator) belum ditentukan: kabar baiknya dulu, lalu apa yang sedang
/// ditunggu dan jalan ke panduan di halaman program.
class _BaruDiterima extends StatelessWidget {
  const _BaruDiterima({required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context) {
    final k = konteks;
    final staf = k.peran.staf;
    final adaPanduan = k.program?.panduan(k.peran).trim().isNotEmpty ?? false;
    return _KartuPengarah(
      ikon: Icons.celebration_outlined,
      judul: staf ? 'Kamu diterima sebagai ${k.peran.label.toLowerCase()}' : 'Kamu diterima!',
      pesan: staf
          ? 'Panitia sedang mengatur penempatan kelas dan mapel. Jadwalmu muncul di sini setelah ditempatkan.'
          : 'Panitia sedang membagi kelas. Kelasmu muncul di sini.',
      rincian: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _RincianPendaftaran(konteks: k),
          _CatatanPanitia(programId: k.programId),
          TombolPesanPenerimaan(programId: k.programId, jarakAtas: Jarak.s3, rata: Alignment.center),
        ],
      ),
      aksi: [
        FilledButton(
          onPressed: () => context.push(Rute.program(k.programId)),
          child: Text(adaPanduan ? 'Lihat program dan panduan' : 'Lihat program'),
        ),
      ],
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
    final k = widget.konteks;
    final ya = await konfirmasiBatalDaftar(context, program: k.program, peran: k.peran, sekarang: ref.read(jamServerProvider).sekarang());
    if (!ya || !mounted) return;
    // Diambil sebelum menunggu: server menghapus keanggotaan lebih dulu, baru membersihkan berkas dan menjawab. Saat jawabannya tiba,
    // router biasanya sudah memindahkan orangnya ke halaman daftar; pesannya tetap harus sampai.
    final penyampai = ScaffoldMessenger.of(context);
    void sampaikan(String pesan, {bool galat = false}) {
      if (penyampai.mounted) tampilkanPesanDi(penyampai, pesan, galat: galat);
    }

    setState(() => _sibuk = true);
    try {
      if (await ref.read(fungsiBimbelProvider).batalDaftarProgram(k.programId)) {
        sampaikan('Pendaftaran dibatalkan.');
      } else {
        sampaikan('Pendaftaranmu sudah diproses panitia, jadi tidak bisa dibatalkan lagi.', galat: true);
      }
    } catch (e) {
      sampaikan(GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.konteks;
    final program = k.program;
    final sekarang = ref.watch(sekarangMenitProvider);
    // Catatan panitia biasanya meminta kelengkapan, jadi mengubah data menjadi tombol utamanya selama pendaftaran masih dibuka.
    final ubahData =
        _catatanPanitia(ref, k.programId).isNotEmpty &&
        program != null &&
        program.terbit &&
        program.aktif(sekarang) &&
        keadaanPeran(program, k.peran, sekarang, baru: false) == KeadaanPeran.dibuka;
    final keProgram = _sibuk ? null : () => context.push(Rute.program(k.programId));
    return _KartuPengarah(
      ikon: Icons.hourglass_top_outlined,
      judul: 'Pendaftaranmu sedang ditinjau panitia',
      pesan: 'Kamu akan melihat beranda lengkap setelah diterima.',
      rincian: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _RincianPendaftaran(konteks: k),
          _CatatanPanitia(programId: k.programId),
        ],
      ),
      aksi: [
        if (ubahData) ...[
          FilledButton(onPressed: _sibuk ? null : () => context.push(Rute.formDaftar(k.programId, k.peran)), child: const Text('Ubah data')),
          OutlinedButton(onPressed: keProgram, child: const Text('Lihat program')),
        ] else
          FilledButton(onPressed: keProgram, child: const Text('Lihat program')),
        OutlinedButton(onPressed: _sibuk ? null : _batalkan, child: Text(_sibuk ? 'Membatalkan...' : 'Batalkan pendaftaran')),
      ],
    );
  }
}
