import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/waktu.dart' show formatTanggalJam;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/konten.dart';
import '../../../widget/umum.dart';
import 'halaman_kelola_materi.dart';
import 'providers_tentor.dart';

/// Beranda tentor: kartu per slot (kelas dan mapel) milik tentor dengan tiga pertemuan (satu per fase): jadwal, jumlah materi,
/// rekaman, dan jumlah hadir; tombol kelola materi; ringkasan soal bank; panduan tentor dari panitia.
/// Program yang sudah selesai ditampilkan baca saja.
///
/// Tanpa Scaffold sendiri: bilah atas dan menu disediakan `AnggotaShell`.
class BerandaTentor extends ConsumerWidget {
  const BerandaTentor({super.key, required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = konteks.program;
    final uid = konteks.keanggotaan.uid;
    final sekarang = ref.watch(sekarangMenitProvider);
    final bacaSaja = program == null || program.sudahBerakhir(sekarang);
    final slot = ref.watch(slotSayaProvider);
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId));

    return ListView(
      children: [
        Lebar(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  program == null || program.judul.trim().isEmpty ? 'Beranda tentor' : program.judul,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 4),
              Text('Beranda tentor', style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 16),
              if (bacaSaja) ...[
                const _Spanduk(
                  ikon: Icons.flag_outlined,
                  pesan: 'Program ini sudah selesai. Kamu masih bisa melihat dan mengunduh materi, tetapi tidak bisa mengubahnya lagi.',
                ),
                const SizedBox(height: 16),
              ],
              _Bagian(
                judul: 'Slot mengajarmu',
                anak: slot.when(
                  loading: () => const Padding(padding: EdgeInsets.all(24), child: Memuat(pesan: 'Memuat jadwal mengajarmu')),
                  error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(slotProgramProvider(konteks.programId))),
                  data: (semua) {
                    final milikku = [for (final s in semua) if (s.tentornya(uid)) s];
                    if (milikku.isEmpty) {
                      return const Kosong(
                        ikon: Icons.event_seat_outlined,
                        judul: 'Belum ada slot untukmu',
                        pesan: 'Panitia belum menempatkanmu di kelas dan mapel. Jadwal mengajarmu muncul di sini setelah ditempatkan.',
                      );
                    }
                    if (pertemuan.hasError && !pertemuan.hasValue) {
                      return PesanGalat(
                        GalatBimbel.dari(pertemuan.error!).pesan,
                        ulangi: () => ref.invalidate(pertemuanProgramProvider(konteks.programId)),
                      );
                    }
                    // Selama pertemuan belum tiba, kartu slot tetap tampil dengan keterangan "memuat" (tanpa animasi).
                    final peta = pertemuan.hasValue ? {for (final p in pertemuan.requireValue) p.id: p} : null;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final s in milikku) _KartuSlot(konteks: konteks, program: program, slot: s, pertemuan: peta, bacaSaja: bacaSaja, sekarang: sekarang),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              _KartuSoalSaya(uid: uid),
              const SizedBox(height: 16),
              _KartuPanduan(program: program),
              const SizedBox(height: 16),
              const _KartuPenjelasan(),
            ],
          ),
        ),
      ],
    );
  }
}

class _Bagian extends StatelessWidget {
  const _Bagian({required this.judul, required this.anak});

  final String judul;
  final Widget anak;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(judul, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      ),
      const SizedBox(height: 8),
      anak,
    ],
  );
}

class _Spanduk extends StatelessWidget {
  const _Spanduk({required this.ikon, required this.pesan});

  final IconData ikon;
  final String pesan;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Warna.tintaMuda,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Warna.tinta.withValues(alpha: 0.4)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(ikon, color: Warna.tintaTua)),
        const SizedBox(width: 10),
        Expanded(child: Text(pesan, style: const TextStyle(color: Warna.tintaTua))),
      ],
    ),
  );
}

class _KartuSlot extends StatelessWidget {
  const _KartuSlot({required this.konteks, required this.program, required this.slot, required this.pertemuan, required this.bacaSaja, required this.sekarang});

  final KonteksSaya konteks;
  final ProgramBimbel? program;
  final Slot slot;
  /// Null selama daftar pertemuan belum tiba.
  final Map<String, Pertemuan>? pertemuan;
  final bool bacaSaja;
  final DateTime sekarang;

  String get _namaMapel {
    for (final m in program?.mapel ?? const <Mapel>[]) {
      if (m.id == slot.mapel) return m.nama.isEmpty ? slot.mapel : m.nama;
    }
    return slot.mapel;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final fase = [...?program?.fase]..sort((a, b) => a.no.compareTo(b.no));
    final fasilitator = [for (final o in slot.fasilitator) if (o.nama.isNotEmpty) o.nama];
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Kelas ${slot.kelas} · $_namaMapel', style: tema.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 4),
            Text(fasilitator.isEmpty ? 'Fasilitator belum ditentukan.' : 'Fasilitator: ${fasilitator.join(', ')}', style: tema.bodyMedium),
            const SizedBox(height: 12),
            if (fase.isEmpty)
              const Text('Panitia belum menyusun fase untuk program ini.')
            else
              for (final f in fase)
                _BarisPertemuan(
                  konteks: konteks,
                  slot: slot,
                  judulSlot: 'Kelas ${slot.kelas} · $_namaMapel',
                  fase: f,
                  pertemuan: pertemuan?[Pertemuan.buatId(slot.kelas, slot.mapel, f.no)],
                  memuat: pertemuan == null,
                  bacaSaja: bacaSaja,
                  sekarang: sekarang,
                ),
          ],
        ),
      ),
    );
  }
}

class _BarisPertemuan extends ConsumerWidget {
  const _BarisPertemuan({
    required this.konteks,
    required this.slot,
    required this.judulSlot,
    required this.fase,
    required this.pertemuan,
    required this.memuat,
    required this.bacaSaja,
    required this.sekarang,
  });

  final KonteksSaya konteks;
  final Slot slot;
  final String judulSlot;
  final Fase fase;
  final Pertemuan? pertemuan;

  /// Daftar pertemuan belum tiba.
  final bool memuat;
  final bool bacaSaja;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context).textTheme;
    final p = pertemuan;
    final id = Pertemuan.buatId(slot.kelas, slot.mapel, fase.no);
    final kunci = (programId: konteks.programId, pertemuanId: id);
    final namaFase = fase.nama.trim().isEmpty ? 'Fase ${fase.no}' : 'Fase ${fase.no}: ${fase.nama.trim()}';
    final mulai = p?.mulai;
    final sudahMulai = mulai != null && !sekarang.isBefore(mulai);
    final materi = p == null ? null : ref.watch(materiTentorProvider(kunci));
    final hadir = p != null && sudahMulai ? ref.watch(hadirTentorProvider(kunci)) : null;
    final hostRekaman = p == null ? null : hostDari(p.linkRekaman);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Warna.kertas, borderRadius: BorderRadius.circular(12), border: Border.all(color: Warna.tintaMuda)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(namaFase, style: tema.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              if (p != null) Label(p.status(sekarang).label),
            ],
          ),
          const SizedBox(height: 8),
          _Info(ikon: Icons.event_outlined, teks: memuat ? 'Jadwal: memuat...' : (mulai == null ? 'Belum dijadwalkan' : formatTanggalJam(mulai))),
          if (memuat)
            const SizedBox.shrink()
          else if (p == null)
            const _Info(ikon: Icons.info_outline, teks: 'Pertemuan ini belum disiapkan panitia.')
          else ...[
            _Info(
              ikon: Icons.folder_open_outlined,
              teks: materi!.when(
                loading: () => 'Materi: memuat...',
                error: (_, _) => 'Materi: tidak bisa dimuat',
                data: (d) => d.isEmpty ? 'Belum ada materi' : '${d.length} materi',
              ),
            ),
            _Info(
              ikon: Icons.videocam_outlined,
              teks: p.adaRekaman ? (hostRekaman == null ? 'Rekaman sudah ada' : 'Rekaman sudah ada ($hostRekaman)') : 'Rekaman belum ada',
            ),
            if (hadir != null)
              _Info(
                ikon: Icons.how_to_reg_outlined,
                teks: hadir.when(loading: () => 'Hadir: memuat...', error: (_, _) => 'Jumlah hadir belum tersedia', data: (d) => 'Hadir: ${d.length} peserta'),
              ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonalIcon(
              onPressed: p == null
                  ? null
                  : () => bukaKelolaMateri(
                      context,
                      programId: konteks.programId,
                      pertemuanId: id,
                      judulPertemuan: '$judulSlot · $namaFase',
                      uid: konteks.keanggotaan.uid,
                      penulis: penulisDariSlot(slot),
                      bacaSaja: bacaSaja,
                    ),
              icon: const Icon(Icons.folder_copy_outlined),
              label: Text(bacaSaja ? 'Lihat materi' : 'Kelola materi'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(ikon, size: 18, color: Warna.tinta)),
        const SizedBox(width: 8),
        Expanded(child: Text(teks)),
      ],
    ),
  );
}

class _KartuSoalSaya extends ConsumerWidget {
  const _KartuSoalSaya({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context).textTheme;
    final ringkasan = ref.watch(soalSayaTentorProvider(uid));
    final teks = ringkasan.when(
      loading: () => 'Memuat ringkasan soalmu...',
      error: (_, _) => 'Ringkasan soal belum bisa dimuat.',
      data: (h) {
        final total = h.values.fold<int>(0, (a, b) => a + b);
        if (total == 0) return 'Kamu belum menulis soal. Soal yang kamu ajukan ditinjau panitia sebelum masuk ke bank soal.';
        return [for (final s in StatusBank.values) '${h[s] ?? 0} ${s.label.toLowerCase()}'].join(' · ');
      },
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Soal saya', style: tema.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 6),
            Text(teks),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(onPressed: () => context.go(Rute.soalSaya), icon: const Icon(Icons.quiz_outlined), label: const Text('Buka Soal saya')),
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuPanduan extends StatelessWidget {
  const _KartuPanduan({required this.program});

  final ProgramBimbel? program;

  @override
  Widget build(BuildContext context) {
    final panduan = program?.panduan(PeranProgram.tentor).trim() ?? '';
    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        leading: const ExcludeSemantics(child: Icon(Icons.menu_book_outlined, color: Warna.tinta)),
        title: const Text('Panduan tentor', style: TextStyle(fontWeight: FontWeight.w700)),
        children: [panduan.isEmpty ? const Text('Panitia belum menulis panduan tentor untuk program ini.') : Konten(panduan)],
      ),
    );
  }
}

class _KartuPenjelasan extends StatelessWidget {
  const _KartuPenjelasan();

  static const _butir = <String>[
    'Tambahkan materi untuk tiap pertemuan: tautan, catatan, atau berkas (PDF, gambar, Word, PowerPoint, Excel; maksimal 20 MB).',
    'Ubah atau hapus materi yang kamu buat sendiri. Materi tentor lain hanya bisa kamu lihat.',
    'Tulis soal untuk bank soal lewat menu Soal saya, lalu ajukan agar ditinjau panitia.',
    'Jadwal, tautan rapat, dan rekaman diatur oleh panitia dan fasilitator.',
  ];

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Yang bisa kamu lakukan sebagai tentor', style: tema.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 8),
            for (final b in _butir)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ExcludeSemantics(child: Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.check_circle_outline, size: 18, color: Warna.benar))),
                    const SizedBox(width: 8),
                    Expanded(child: Text(b)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
