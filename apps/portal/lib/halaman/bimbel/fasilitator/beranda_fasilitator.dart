import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../data/bimbel/model_kelas.dart' show Meet, Pertemuan, StatusPertemuan;
import '../../../data/bimbel/model_program.dart' show PeranProgram, ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/konten.dart';
import '../../../widget/umum.dart';
import 'kartu_pertemuan.dart';
import 'penyedia_fasilitator.dart' show slotDari;

/// Lebar mulai dari mana kartu pertemuan tampil dua kolom.
const double lebarDuaKolomBeranda = 760;

/// Beranda fasilitator: daftar periksa per pertemuan untuk slot milik fasilitator (satu mapel untuk semua kelas), difilter
/// per fase, dengan panduan fasilitator program di atasnya. Program selesai: hanya dibaca.
class BerandaFasilitator extends ConsumerStatefulWidget {
  const BerandaFasilitator({super.key, required this.konteks});

  final KonteksSaya konteks;

  @override
  ConsumerState<BerandaFasilitator> createState() => _BerandaFasilitatorState();
}

class _BerandaFasilitatorState extends ConsumerState<BerandaFasilitator> {
  /// Fase yang dipilih pengguna; null = fase awal pilihan otomatis.
  int? _fasePilihan;

  /// Fase awal: fase yang sedang berjalan, selain itu fase pertama yang masih punya pertemuan belum selesai, selain itu terakhir.
  /// [daftar] tidak boleh kosong.
  static int _faseAwal(ProgramBimbel program, List<Pertemuan> daftar, DateTime sekarang) {
    final ada = {for (final p in daftar) p.fase};
    final berjalan = program.faseBerjalan(sekarang)?.no;
    if (berjalan != null && ada.contains(berjalan)) return berjalan;
    final urut = ada.toList()..sort();
    for (final f in urut) {
      if (daftar.any((p) => p.fase == f && p.status(sekarang) != StatusPertemuan.selesai)) return f;
    }
    return urut.last;
  }

  @override
  Widget build(BuildContext context) {
    final konteks = widget.konteks;
    final program = konteks.program;
    final pid = konteks.programId;
    if (program == null) {
      return const SingleChildScrollView(
        child: Lebar(
          maks: 760,
          child: Kosong(ikon: Icons.event_busy_outlined, judul: 'Program belum bisa dibaca', pesan: 'Program mungkin belum diterbitkan atau sedang dihapus. Hubungi panitia.'),
        ),
      );
    }

    final slotSaya = ref.watch(slotSayaProvider);
    final pertemuan = ref.watch(pertemuanProgramProvider(pid));
    final meet = ref.watch(meetProgramProvider(pid));
    // Jam menit: status pertemuan, fase berjalan, dan program berakhir tidak butuh detik. Detak per detik membangun ulang
    // semua kartu (masing-masing dengan dua pendengar) tiap detik.
    final sekarang = ref.watch(sekarangMenitProvider);

    if (slotSaya.hasError || pertemuan.hasError) {
      final e = slotSaya.error ?? pertemuan.error!;
      return PesanGalat(
        GalatBimbel.dari(e).pesan,
        ulangi: () {
          ref.invalidate(slotProgramProvider(pid));
          ref.invalidate(pertemuanProgramProvider(pid));
        },
      );
    }
    if (!slotSaya.hasValue || !pertemuan.hasValue) return const Memuat(pesan: 'Memuat pertemuan...');

    // Bukan ListView lazy: kartu paling banyak beberapa belas, dan semuanya harus selalu terbangun.
    return SingleChildScrollView(
      child: Lebar(
        maks: 960,
        child: _isi(context, program, slotSaya.requireValue, pertemuan.requireValue, meet, sekarang),
      ),
    );
  }

  Widget _isi(BuildContext context, ProgramBimbel program, List<Slot> slot, List<Pertemuan> semua, AsyncValue<List<Meet>> meet, DateTime sekarang) {
    final tema = Theme.of(context);
    final berakhir = program.sudahBerakhir(sekarang);
    final idSlot = {for (final s in slot) s.id};
    final saya = [for (final p in semua) if (idSlot.contains(slotDari(p))) p];
    final panduan = program.panduan(PeranProgram.fasilitator).trim();
    final peta = {for (final m in meet.value ?? const <Meet>[]) m.id: m};

    final judul = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Beranda fasilitator', style: tema.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        if (slot.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(_ringkasSlot(program, slot), style: tema.textTheme.bodyMedium),
        ],
      ],
    );

    final depan = <Widget>[
      judul,
      const SizedBox(height: 16),
      if (berakhir) ...[
        const _Pengumuman(ikon: Icons.lock_outline, pesan: 'Program ini sudah selesai. Kamu hanya bisa melihat datanya.'),
        const SizedBox(height: 12),
      ],
      if (meet.hasError) ...[
        _Pengumuman(
          ikon: Icons.link_off,
          pesan: 'Tautan Meet belum bisa dimuat, jadi statusnya mungkin tampil "belum dipasang".',
          aksi: TextButton(
            onPressed: () => ref.invalidate(meetProgramProvider(program.id)),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Coba lagi'),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (panduan.isNotEmpty) ...[
        Card(
          child: ExpansionTile(
            title: const Text('Panduan fasilitator', style: TextStyle(fontWeight: FontWeight.w700)),
            shape: const Border(),
            collapsedShape: const Border(),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [Konten(panduan)],
          ),
        ),
        const SizedBox(height: 16),
      ],
    ];

    if (saya.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...depan,
          Kosong(
            ikon: Icons.groups_outlined,
            judul: slot.isEmpty ? 'Kamu belum ditempatkan di kelas' : 'Belum ada pertemuan',
            pesan: slot.isEmpty
                ? 'Panitia akan menempatkanmu di kelas dan mapel tertentu. Setelah itu pertemuannya tampil di sini.'
                : 'Pertemuan kelasmu belum dibuat oleh panitia. Coba lagi nanti.',
          ),
        ],
      );
    }

    final fase = {for (final p in saya) p.fase}.toList()..sort();
    final terpilih = fase.contains(_fasePilihan) ? _fasePilihan! : _faseAwal(program, saya, sekarang);
    final tampil = [for (final p in saya) if (p.fase == terpilih) p];
    final uid = widget.konteks.keanggotaan.uid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...depan,
        Text('Fase', style: tema.textTheme.titleSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in fase)
              ChoiceChip(
                label: Text(_labelFase(program, f)),
                selected: f == terpilih,
                onSelected: (_) => setState(() => _fasePilihan = f),
              ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) {
            final dua = box.maxWidth >= lebarDuaKolomBeranda;
            final lebar = dua ? (box.maxWidth - 16) / 2 : box.maxWidth;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final p in tampil)
                  SizedBox(
                    key: ValueKey(p.id),
                    width: lebar,
                    child: KartuPertemuan(program: program, pertemuan: p, meet: peta[p.id], uid: uid, sekarang: sekarang, bacaSaja: berakhir),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  static String _labelFase(ProgramBimbel program, int no) {
    final nama = program.faseNomor(no)?.nama.trim() ?? '';
    return nama.isEmpty ? 'Fase $no' : 'Fase $no: $nama';
  }

  /// "Kamu memegang Matematika di kelas A dan B."
  static String _ringkasSlot(ProgramBimbel program, List<Slot> slot) {
    final mapel = {for (final s in slot) program.namaMapel(s.mapel)}.toList();
    final kelas = {for (final s in slot) s.kelas}.toList()..sort();
    return 'Kamu memegang ${_gabung(mapel)} di kelas ${_gabung(kelas)}.';
  }

  static String _gabung(List<String> isi) => switch (isi.length) {
    0 => '-',
    1 => isi.first,
    _ => '${isi.sublist(0, isi.length - 1).join(', ')} dan ${isi.last}',
  };
}

class _Pengumuman extends StatelessWidget {
  const _Pengumuman({required this.ikon, required this.pesan, this.aksi});

  final IconData ikon;
  final String pesan;

  /// Tombol opsional di bawah pesan (mis. "Coba lagi").
  final Widget? aksi;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: Warna.tintaMuda, borderRadius: BorderRadius.circular(12)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(ikon, color: Warna.tintaTua, semanticLabel: 'Pemberitahuan'),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(pesan, style: const TextStyle(color: Warna.tintaTua)),
              ?aksi,
            ],
          ),
        ),
      ],
    ),
  );
}
