import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../tema.dart';
import '../../util/waktu.dart';
import '../../widget/umum.dart';

/// Rilis kunci dan pembahasan satu tryout. Hanya admin yang membukanya, dan hanya setelah tryout ditutup; server
/// (`pembahasan`) memeriksa keduanya lagi. Tombolnya langsung menyimpan, tidak lewat Simpan di tab Pengaturan.
class KartuPembahasan extends ConsumerStatefulWidget {
  const KartuPembahasan({super.key, required this.ujian, required this.tutup, this.mengerjakan = 0});

  final Ujian ujian;

  /// Tryout sudah ditutup menurut jam yang dipakai halaman.
  final bool tutup;

  /// Peserta yang sesinya masih mencatat subtes berjalan. Bisa lebih dari nol sesudah tutup: waktu tutup yang dimajukan tidak
  /// memotong subtes yang sudah berjalan (A-220).
  final int mengerjakan;

  @override
  ConsumerState<KartuPembahasan> createState() => _KartuPembahasanState();
}

class _KartuPembahasanState extends ConsumerState<KartuPembahasan> {
  bool _sibuk = false;

  Future<void> _atur(bool rilis) async {
    final ya = await konfirmasi(
      context,
      judul: rilis ? 'Rilis pembahasan?' : 'Tarik pembahasan?',
      isi: rilis
          ? 'Peserta yang mengikuti tryout ini langsung bisa melihat kunci, jawabannya sendiri, dan pembahasan. '
                'Pastikan tidak ada peserta yang masih perlu mengerjakan.'
                '${widget.mengerjakan == 0 ? '' : '\n\n${widget.mengerjakan} peserta masih tercatat mengerjakan. Bila waktunya belum habis, '
                          'kuncinya bisa sampai kepada mereka. Hitung skor dulu: portal menolak selama masih ada yang mengerjakan.'}'
          : 'Peserta tidak bisa lagi membuka kunci dan pembahasan. Yang sudah telanjur melihat tetap mengetahuinya.',
      ya: rilis ? 'Rilis' : 'Tarik',
      bahaya: !rilis,
    );
    if (!ya || !mounted) return;
    setState(() => _sibuk = true);
    try {
      // Satu kolom saja: pengaturan lain yang sedang disunting di tab Pengaturan tidak ikut tertulis.
      await ref.read(repoProvider).perbaruiUjian(widget.ujian.id, {'pengaturan.tampilkanPembahasan': rilis});
      if (mounted) tampilkanPesan(context, rilis ? 'Pembahasan dirilis.' : 'Pembahasan ditarik.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Gagal menyimpan: ${GalatBimbel.dari(e).pesan}', galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final dirilis = widget.ujian.pengaturan.tampilkanPembahasan;
    final waktuTutup = formatTanggalJam(widget.ujian.tutup);
    final (label, nada, keterangan) = switch ((dirilis, widget.tutup)) {
      (true, true) => ('Sudah dirilis', Nada.sukses, 'Peserta tryout ini bisa melihat kunci, jawabannya sendiri, dan pembahasan.'),
      (true, false) => ('Terbuka otomatis', Nada.peringatan, 'Kunci dan pembahasan akan terbuka sendiri saat tryout ditutup, $waktuTutup. Tarik bila ingin merilisnya sendiri.'),
      (false, true) => ('Belum dirilis', null, 'Peserta belum bisa melihat kunci dan pembahasan.'),
      (false, false) => ('Belum dirilis', null, 'Peserta belum bisa melihat kunci dan pembahasan. Bisa dirilis setelah tryout ditutup, $waktuTutup.'),
    };
    final ikon = _sibuk
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : Icon(dirilis ? Icons.visibility_off_outlined : Icons.menu_book_outlined);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(header: true, child: Text('Kunci dan pembahasan', style: tema.titleSmall)),
                Label(label, nada: nada),
              ],
            ),
            const SizedBox(height: Jarak.s1),
            Text(keterangan, style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
            const SizedBox(height: Jarak.s3),
            if (dirilis)
              OutlinedButton.icon(
                key: const ValueKey('tarik-pembahasan'),
                onPressed: _sibuk ? null : () => _atur(false),
                icon: ikon,
                label: const Text('Tarik pembahasan'),
              )
            else
              FilledButton.tonalIcon(
                key: const ValueKey('rilis-pembahasan'),
                onPressed: _sibuk || !widget.tutup ? null : () => _atur(true),
                icon: ikon,
                label: const Text('Rilis pembahasan'),
              ),
          ],
        ),
      ),
    );
  }
}
