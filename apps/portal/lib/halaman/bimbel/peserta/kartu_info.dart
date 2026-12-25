import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/waktu.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/konten.dart';
import '../../../widget/umum.dart' show UbinIkon;
import 'logika_peserta.dart';
import 'widget_peserta.dart';

// Bagian beranda peserta yang bersifat informasi: tim pengajar, rekaman terbaru, cara absen, dan panduan program.

String _namaTim(List<Orang> orang) {
  final nama = [
    for (final o in orang)
      if (o.nama.trim().isNotEmpty) o.nama.trim(),
  ];
  return nama.isEmpty ? 'belum ditentukan' : nama.join(', ');
}

/// (e) Tim pengajar kelas sendiri: tentor dan fasilitator tiap mapel.
class KartuTim extends ConsumerWidget {
  const KartuTim({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slot = ref.watch(slotProgramProvider(konteks.programId));
    final tema = Theme.of(context).textTheme;
    return KartuBagian(
      judul: 'Tim pengajar kelas ${konteks.kelas ?? ''}',
      ikon: Icons.groups_outlined,
      jarakBawah: Jarak.s4,
      child: tampilAsync(
        slot,
        pesanMemuat: 'Memuat tim pengajar',
        ulangi: () => ref.invalidate(slotProgramProvider(konteks.programId)),
        data: (daftar) {
          final milik = [
            for (final s in daftar)
              if (s.kelas == konteks.kelas) s,
          ];
          if (milik.isEmpty) return const TeksKosong(Icons.person_search_outlined, 'Tim pengajar kelasmu belum diumumkan.');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < milik.length; i++) ...[
                if (i > 0) const Divider(height: Jarak.s5),
                Text(program.namaMapel(milik[i].mapel), style: tema.titleSmall),
                const SizedBox(height: Jarak.s1),
                Text.rich(TextSpan(children: [TextSpan(text: 'Tentor: ', style: tema.bodyMedium?.copyWith(fontWeight: FontWeight.w600)), TextSpan(text: _namaTim(milik[i].tentor))])),
                Text.rich(TextSpan(children: [TextSpan(text: 'Fasilitator: ', style: tema.bodyMedium?.copyWith(fontWeight: FontWeight.w600)), TextSpan(text: _namaTim(milik[i].fasilitator))])),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// (f) Lima rekaman terbaru dari semua kelas.
class KartuRekaman extends ConsumerWidget {
  const KartuRekaman({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId));
    return KartuBagian(
      judul: 'Rekaman terbaru',
      ikon: Icons.video_library_outlined,
      jarakBawah: Jarak.s4,
      tautan: TextButton.icon(
        style: gayaTombolTeks,
        onPressed: () => context.go(Rute.perpustakaan),
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Lihat semua'),
      ),
      child: tampilAsync(
        pertemuan,
        pesanMemuat: 'Memuat rekaman',
        ulangi: () => ref.invalidate(pertemuanProgramProvider(konteks.programId)),
        data: (daftar) {
          final rekaman = rekamanTerbaru(daftar, sah: tautanRekamanValid);
          if (rekaman.isEmpty) return const TeksKosong(Icons.videocam_off_outlined, 'Belum ada rekaman. Rekaman muncul setelah fasilitator mengunggahnya.');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < rekaman.length; i++) ...[
                if (i > 0) const Divider(height: Jarak.s2),
                _BarisRekaman(pertemuan: rekaman[i], program: program, saya: konteks.kelas),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _BarisRekaman extends ConsumerWidget {
  const _BarisRekaman({required this.pertemuan, required this.program, required this.saya});

  final Pertemuan pertemuan;
  final ProgramBimbel program;
  final String? saya;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context).textTheme;
    final p = pertemuan;
    final tanggal = p.selesai ?? p.mulai;
    final judul = '${program.namaMapel(p.mapel)}, Fase ${p.fase}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Jarak.s1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(judul, style: tema.titleSmall),
                const SizedBox(height: 2),
                Text('Kelas ${p.kelas}${p.kelas == saya ? '' : ' (lintas kelas)'}${tanggal == null ? '' : ' · ${formatTanggal(tanggal)}'}', style: tema.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: Jarak.s2),
          TextButton.icon(
            style: gayaTombolTeks,
            onPressed: () => bukaTautanAman(context, ref, p.linkRekaman, sah: tautanRekamanValid, nama: 'Tautan rekaman'),
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('Tonton'),
          ),
        ],
      ),
    );
  }
}

/// Panel lipat dalam kartu, dengan ikon, judul, dan keterangan opsional. Kepalanya sama dengan `KartuBagian` (ikon dalam ubin tinta muda).
class _PanelLipat extends StatelessWidget {
  const _PanelLipat({required this.judul, required this.ikon, this.keterangan, required this.children});

  final String judul;
  final IconData ikon;
  final String? keterangan;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s4),
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: UbinIkon(ikon),
          title: Text(judul, style: Theme.of(context).textTheme.titleMedium),
          subtitle: keterangan == null ? null : Text(keterangan!, style: Theme.of(context).textTheme.bodySmall),
          childrenPadding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s4),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          expandedAlignment: Alignment.centerLeft,
          children: children,
        ),
      ),
    ),
  );
}

/// (h) Cara absen: panel lipat berisi langkah-langkah.
class PanelCaraAbsen extends StatelessWidget {
  const PanelCaraAbsen({super.key});

  static const List<String> langkah = [
    'Buka portal ini dan masuk ke akunmu sebelum kelas dimulai.',
    'Saat fasilitator membuka absen, kode QR tampil di layar Google Meet atau layar kelas.',
    'Pindai QR itu dengan kamera ponsel. Kamu langsung diarahkan ke halaman absen dan absenmu tercatat otomatis.',
    'Kalau Meet dibuka di ponsel yang sama atau QR sulit dipindai, tekan tombol Absen di beranda lalu ketik kode 6 digit yang tampil di layar fasilitator.',
    'Kode berganti tiap sebentar. Kalau gagal karena kedaluwarsa, pindai atau ketik kode yang terbaru.',
  ];

  @override
  Widget build(BuildContext context) => _PanelLipat(
    judul: 'Cara absen',
    ikon: Icons.qr_code_scanner,
    children: [
      for (var i = 0; i < langkah.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Jarak.s1),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Lebar minimal yang ikut melebar bersama teks supaya nomor tidak pecah pada skala teks besar.
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 28),
                child: Text('${i + 1}.', maxLines: 1, softWrap: false, style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.tinta700)),
              ),
              Expanded(child: Text(langkah[i])),
            ],
          ),
        ),
    ],
  );
}

/// (h) Panduan program untuk peserta (Markdown yang ditulis admin). [diAtas]: ditaruh di bagian atas beranda sebelum kelas pertama, dengan
/// ajakan membacanya. Tetap terlipat, karena panduan boleh panjang dan akan mendorong isi beranda beberapa layar ke bawah.
class PanelPanduan extends StatelessWidget {
  const PanelPanduan({super.key, required this.program, this.diAtas = false});

  final ProgramBimbel program;
  final bool diAtas;

  @override
  Widget build(BuildContext context) {
    final teks = program.panduan(PeranProgram.peserta).trim();
    return _PanelLipat(
      judul: 'Panduan program',
      ikon: Icons.menu_book_outlined,
      keterangan: diAtas ? 'Baca sebelum kelas pertamamu.' : null,
      children: [
        teks.isEmpty
            ? Text('Panitia belum menulis panduan untuk peserta.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup))
            : Konten(teks),
      ],
    );
  }
}
