import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart' show formatAngka, formatTanggalSingkat;
import '../../../widget/umum.dart';
import 'hadiah/editor_kampanye.dart';
import 'pemantauan/penyedia.dart' show pembuatIdKampanyeProvider;
import 'widget_program.dart' show KepalaLangkah;

/// Langkah "Hadiah" editor program bimbel: daftar kampanye poin dan editor satu kampanye. Poin hadiah masuk kolom
/// `hadiah` di skor peserta dan terlihat oleh penerimanya di riwayat poin.
class LangkahHadiah extends ConsumerStatefulWidget {
  const LangkahHadiah({super.key, required this.programId});

  final String programId;

  @override
  ConsumerState<LangkahHadiah> createState() => _LangkahHadiahState();
}

class _LangkahHadiahState extends ConsumerState<LangkahHadiah> {
  /// Kampanye yang sedang disunting: id dan data tersimpannya (null = kampanye baru). Null = tampilkan daftar.
  ({String id, Kampanye? kampanye})? _buka;

  void _bukaBaru() => setState(() => _buka = (id: ref.read(pembuatIdKampanyeProvider)(), kampanye: null));

  Widget _bungkus(Widget isi) => ListView(children: [Lebar(maks: 900, child: isi)]);

  Widget _kartu(Kampanye k) {
    final tema = Theme.of(context).textTheme;
    final rincian = [
      '${k.jumlahPenerima} penerima',
      '${formatAngka(k.totalPoin)} poin',
      if (k.sumber != null) 'Dari ${k.sumber!.judulUjian}',
      if (k.dibuat != null) 'Dibuat ${formatTanggalSingkat(k.dibuat!)}',
    ].join(' · ');
    // Server menandai kampanye dibatalkan lebih dulu, lalu menarik hadiahnya: selama masih ada penerima, poinnya masih dihitung.
    final belumTuntas = k.dibatalkan && k.jumlahPenerima > 0;
    final redup = k.dibatalkan && !belumTuntas;
    return Card(
      key: ValueKey('kampanye-${k.id}'),
      margin: const EdgeInsets.only(bottom: Jarak.s2),
      child: ListTile(
        leading: Icon(k.dibatalkan ? Icons.block : Icons.redeem_outlined, color: redup ? Warna.teksRedup : null),
        title: Text(k.judul.isEmpty ? 'Tanpa judul' : k.judul, style: redup ? tema.titleSmall?.copyWith(color: Warna.teksRedup) : tema.titleSmall),
        subtitle: Text(belumTuntas ? 'Pembatalan belum selesai · $rincian' : (k.dibatalkan ? 'Dibatalkan · $rincian' : rincian)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => setState(() => _buka = (id: k.id, kampanye: k)),
      ),
    );
  }

  Widget _daftar(List<Kampanye> semua) {
    final urut = [...semua]..sort((a, b) {
      if (a.dibatalkan != b.dibatalkan) return a.dibatalkan ? 1 : -1;
      return (b.dibuat ?? DateTime(0)).compareTo(a.dibuat ?? DateTime(0));
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KepalaLangkah(
          judul: 'Kampanye poin',
          keterangan:
              'Beri poin hadiah ke beberapa peserta sekaligus, misalnya untuk nilai tryout tertinggi. Poin masuk ke peringkat '
              'sebagai Hadiah, dan penerima melihat judul kampanye di riwayat poinnya. Untuk memotong poin, pakai Koreksi poin '
              'di langkah Peringkat.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(onPressed: _bukaBaru, icon: const Icon(Icons.add), label: const Text('Buat kampanye')),
        ),
        const SizedBox(height: Jarak.s4),
        if (urut.isEmpty)
          const Kosong(ikon: Icons.redeem_outlined, judul: 'Belum ada kampanye', pesan: 'Kampanye yang dibuat tampil di sini.')
        else
          for (final k in urut) _kartu(k),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final buka = _buka;
    if (buka != null) {
      // Data kampanye terbaru (status dan judul) dari daftar, bila sudah ada di sana.
      final terbaru = ref.watch(kampanyeProgramProvider(widget.programId)).value?.where((k) => k.id == buka.id).firstOrNull ?? buka.kampanye;
      // Editor mengatur guliran sendiri: bilah aksinya menempel di atas.
      return EditorKampanye(
        // Kunci hanya id: status yang berubah di tengah pembatalan tidak boleh memasang ulang editor (pesan dan
        // kembali ke daftar sesudah pembatalan selesai akan hilang).
        key: ValueKey('editor-${buka.id}'),
        programId: widget.programId,
        idKampanye: buka.id,
        kampanye: terbaru,
        padaSelesai: () => setState(() => _buka = null),
      );
    }
    final kampanye = ref.watch(kampanyeProgramProvider(widget.programId));
    return kampanye.when(
      loading: () => const Memuat(pesan: 'Memuat kampanye...'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(kampanyeProgramProvider(widget.programId))),
      data: (semua) => _bungkus(_daftar(semua)),
    );
  }
}
