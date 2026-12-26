import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/model.dart';
import '../../../data/olahan_skor.dart';
import '../../../tema.dart';
import '../../../util/peringkat_tryout.dart';
import '../../../util/saring.dart';
import '../../../util/waktu.dart';
import '../../../widget/saringan.dart';
import 'teks_olahan.dart';

/// Nomor tiap peserta di [skor], yang sudah diurutkan server: sama dengan kolom peringkat di tabel hasil.
List<int> _nomor(List<PesertaOlahan> skor) => nomorPeringkat(skor, (p) => (skorRata: p.rata, benar: p.benar));

/// Sepuluh peserta teratas dan terbawah di pratinjau, dengan tombol untuk melihat semuanya.
class PesertaTepi extends StatelessWidget {
  const PesertaTepi({super.key, required this.ujian, required this.olahan});

  static const int jumlah = 10;

  final Ujian ujian;
  final OlahanSkor olahan;

  @override
  Widget build(BuildContext context) {
    final semua = olahan.skor;
    final nomor = _nomor(semua);
    final n = semua.length;
    final atas = math.min(jumlah, n);
    // Daftar bawah tidak mengulang peserta yang sudah ada di daftar atas.
    final bawah = math.min(jumlah, n - atas);
    Widget daftar(String judul, int mulai, int banyak) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(judul, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Warna.tinta900)),
        for (var i = mulai; i < mulai + banyak; i++) BarisPesertaOlahan(urutan: nomor[i], peserta: semua[i]),
      ],
    );
    final daftarAtas = daftar('$atas teratas', 0, atas);
    final daftarBawah = bawah > 0 ? daftar('$bawah terbawah', n - bawah, bawah) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, batas) => batas.maxWidth >= 640 && daftarBawah != null
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: daftarAtas),
                    const SizedBox(width: Jarak.s8),
                    Expanded(child: daftarBawah),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    daftarAtas,
                    if (daftarBawah != null) ...[const SizedBox(height: Jarak.s4), daftarBawah],
                  ],
                ),
        ),
        const SizedBox(height: Jarak.s2),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('semua-peserta-olahan'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => _DialogPeserta(ujian: ujian, olahan: olahan),
            ),
            icon: const Icon(Icons.list),
            label: Text('Lihat semua $n peserta'),
          ),
        ),
      ],
    );
  }
}

/// Satu peserta di pratinjau: nomor peringkat, nama, sekolah, skor rata-rata, dan jumlah benar.
class BarisPesertaOlahan extends StatelessWidget {
  const BarisPesertaOlahan({super.key, required this.urutan, required this.peserta, this.rincian});

  final int urutan;
  final PesertaOlahan peserta;

  /// Baris tambahan di bawah sekolah (hasil tiap subtes).
  final String? rincian;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final p = peserta;
    // Teks besar: skor pindah ke bawah nama, karena keduanya tidak muat sebaris di ponsel.
    final bertumpuk = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final identitas = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$urutan. ${p.nama.isEmpty ? 'Tanpa nama' : p.nama}', style: tema.bodyMedium?.copyWith(color: Warna.tinta950)),
        if (p.sekolah.isNotEmpty) Text(p.sekolah, style: tema.bodySmall),
        if (rincian != null) Text(rincian!, style: tema.bodySmall),
      ],
    );
    final skor = Column(
      crossAxisAlignment: bertumpuk ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(teksSkorPeserta(p.rata), style: tema.bodyMedium?.copyWith(color: Warna.tinta950, fontWeight: FontWeight.w600)),
        Text('${p.benar} benar', style: tema.bodySmall),
      ],
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: bertumpuk
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [identitas, skor])
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Expanded(child: identitas), const SizedBox(width: Jarak.s3), skor],
              ),
      ),
    );
  }
}

/// Semua peserta di pratinjau, dengan pencarian nama, sekolah, atau kode.
class _DialogPeserta extends StatefulWidget {
  const _DialogPeserta({required this.ujian, required this.olahan});

  final Ujian ujian;
  final OlahanSkor olahan;

  @override
  State<_DialogPeserta> createState() => _DialogPesertaState();
}

class _DialogPesertaState extends State<_DialogPeserta> {
  final _cari = TextEditingController();

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  String _hasil(PesertaOlahan p, String subtesId) {
    final nama = namaPendekSubtes(widget.ujian, subtesId);
    final h = p.hasil[subtesId];
    if (h == null) return '$nama tidak dikerjakan';
    return h.skor == null ? '$nama ${h.benar} benar' : '$nama ${formatSkor(h.skor!)} (${h.benar} benar)';
  }

  @override
  Widget build(BuildContext context) {
    final semua = widget.olahan.skor;
    final nomor = _nomor(semua);
    final tampil = [
      for (final (i, p) in semua.indexed)
        if (cocokCari([p.nama, p.sekolah, p.kode], _cari.text)) (urutan: nomor[i], peserta: p),
    ];
    return AlertDialog(
      title: const Text('Semua peserta di pratinjau'),
      content: SizedBox(
        width: 560,
        height: 560,
        // Kolom cari ikut menggulir: di layar pendek dengan teks besar, daftarnya tetap terlihat.
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Ruang untuk label kolom yang mengapung di tepi atasnya.
                  const SizedBox(height: Jarak.s2),
                  KolomCari(
                    key: const ValueKey('cari-peserta-olahan'),
                    controller: _cari,
                    label: 'Cari nama, sekolah, atau kode',
                    padaUbah: () => setState(() {}),
                  ),
                  const SizedBox(height: Jarak.s2),
                  RingkasanSaring(tampil: tampil.length, total: semua.length, satuan: 'peserta'),
                  const SizedBox(height: Jarak.s2),
                  if (tampil.isEmpty) const Text('Tidak ada yang cocok. Coba kata lain.'),
                ],
              ),
            ),
            SliverList.separated(
              itemCount: tampil.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) => BarisPesertaOlahan(
                urutan: tampil[i].urutan,
                peserta: tampil[i].peserta,
                rincian: [
                  'Kode ${tampil[i].peserta.kode}',
                  for (final s in widget.olahan.subtes) _hasil(tampil[i].peserta, s.id),
                ].join(' · '),
              ),
            ),
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup'))],
    );
  }
}
