import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/kesiapan_ui.dart';
import '../../../widget/spanduk.dart';
import 'jadwal/kesiapan_provider.dart';

/// Panel kesiapan program di atas editor. `padaLangkah` dipanggil dengan nama langkah editor (`info`, `struktur`,
/// `pendaftaran`, `pendaftar`, `penempatan`, `jadwal`, `poin`) saat admin menekan tombol "perbaiki".
///
/// Memanggil `kelolaProgram.kesiapan`; dimuat ulang otomatis saat program atau jadwal pertemuan berubah, dan lewat
/// tombol "Segarkan". Jenjang yang belum dipilih tidak ada di `kesiapan`, jadi portal menambahkannya sendiri. Program
/// seminar tidak punya panel: hanya peringatan jenjang bila perlu. Galat memuat hanya pesan kecil: editor tetap bisa
/// dipakai.
class PanelKesiapan extends ConsumerStatefulWidget {
  const PanelKesiapan({super.key, required this.programId, required this.padaLangkah});

  final String programId;
  final void Function(String langkah) padaLangkah;

  @override
  ConsumerState<PanelKesiapan> createState() => _PanelKesiapanState();
}

class _PanelKesiapanState extends ConsumerState<PanelKesiapan> {
  bool? _terbuka;

  @override
  Widget build(BuildContext context) {
    final id = widget.programId;
    // Tunggu program dimuat dulu: seminar tidak punya panel dan tidak perlu memanggil server.
    final program = ref.watch(programBimbelProvider(id)).value;
    if (program == null) return const SizedBox.shrink();
    final tanpaJenjang = [for (final p in program.peranTanpaJenjang) p.nilai];
    if (!program.bimbel) {
      if (tanpaJenjang.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: Jarak.s3),
        child: Spanduk(
          key: const Key('peringatan-jenjang'),
          nada: Nada.peringatan,
          pesan: '${pesanJenjangKosong(tanpaJenjang.first)} Selama kosong, pendaftaran tertutup.',
          aksi: TextButton(
            key: const Key('perbaiki-jenjang'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => widget.padaLangkah('pendaftaran'),
            child: const Text('Perbaiki: Pendaftaran'),
          ),
        ),
      );
    }
    final kesiapan = ref.watch(kesiapanProgramProvider(id));
    void segarkan() => ref.invalidate(kesiapanProgramProvider(id));

    return kesiapan.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _KartuKecil(
        ikon: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        teks: 'Memeriksa kesiapan program...',
      ),
      error: (e, _) => _KartuKecil(
        ikon: Icon(Icons.error_outline, color: Nada.bahaya.ikon),
        teks: 'Kesiapan program belum bisa diperiksa. ${GalatBimbel.dari(e).pesan}',
        aksi: TextButton.icon(
          key: const Key('coba-lagi-kesiapan'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: segarkan,
          icon: const Icon(Icons.refresh),
          label: const Text('Coba lagi'),
        ),
      ),
      data: (hasil) {
        final t = tambahButirJenjang(hasil, tanpaJenjang);
        final terbuka = _terbuka ?? !t.siap;
        return _Panel(
          tampilan: t,
          terbuka: terbuka,
          memuatUlang: kesiapan.isLoading,
          padaLipat: () => setState(() => _terbuka = !terbuka),
          padaSegarkan: segarkan,
          padaLangkah: widget.padaLangkah,
        );
      },
    );
  }
}

class _KartuKecil extends StatelessWidget {
  const _KartuKecil({required this.ikon, required this.teks, this.aksi});

  final Widget ikon;
  final String teks;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
      child: Wrap(
        spacing: Jarak.s3,
        runSpacing: Jarak.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ikon,
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Text(teks, key: const Key('teks-kesiapan-kecil'))),
          ?aksi,
        ],
      ),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.tampilan,
    required this.terbuka,
    required this.memuatUlang,
    required this.padaLipat,
    required this.padaSegarkan,
    required this.padaLangkah,
  });

  final TampilanKesiapan tampilan;
  final bool terbuka;
  final bool memuatUlang;
  final VoidCallback padaLipat;
  final VoidCallback padaSegarkan;
  final void Function(String langkah) padaLangkah;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final t = tampilan;
    final (ikon, nada, status) = t.siap
        ? (Icons.check_circle, Nada.sukses, 'Siap terbit')
        : t.adaBlokir
        ? (Icons.block, Nada.bahaya, 'Ada yang perlu diperbaiki')
        : (Icons.warning_amber_rounded, Nada.peringatan, 'Siap terbit, ada peringatan');
    final hitungan = <String>[
      if (t.jumlahBlokir > 0) '${t.jumlahBlokir} penghalang',
      if (t.jumlahPeringatan > 0) '${t.jumlahPeringatan} peringatan',
    ].join(', ');
    return Card(
      key: const Key('panel-kesiapan'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const Key('lipat-kesiapan'),
            borderRadius: terbuka ? const BorderRadius.vertical(top: Radius.circular(Sudut.besar)) : Sudut.rBesar,
            onTap: padaLipat,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s2, Jarak.s1, Jarak.s2),
                child: Semantics(
                  button: true,
                  expanded: terbuka,
                  label: 'Kesiapan program. $status. ${hitungan.isEmpty ? 'Tidak ada butir.' : hitungan}. ${terbuka ? 'Tekan untuk melipat.' : 'Tekan untuk membuka.'}',
                  excludeSemantics: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: nada.latar, shape: BoxShape.circle, border: Border.all(color: nada.garis)),
                        child: Icon(ikon, size: 20, color: nada.ikon),
                      ),
                      const SizedBox(width: Jarak.s3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Kesiapan program', style: tema.titleSmall),
                            Text(status, key: const Key('status-kesiapan'), style: tema.bodyMedium?.copyWith(color: nada.teks, fontWeight: FontWeight.w700)),
                            if (hitungan.isNotEmpty) Text(hitungan, key: const Key('hitungan-kesiapan'), style: tema.bodySmall),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: Jarak.s2, right: Jarak.s2),
                        child: Icon(terbuka ? Icons.expand_less : Icons.expand_more, color: Warna.teksRedup),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (terbuka) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s1, Jarak.s3, Jarak.s2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (t.siap)
                    const Padding(
                      padding: EdgeInsets.only(top: Jarak.s3, bottom: Jarak.s1),
                      child: Text('Semua pemeriksaan sudah terpenuhi. Program siap diterbitkan.', key: Key('kesiapan-siap')),
                    )
                  else ...[
                    for (final b in t.tombol) _Butir(butir: b, padaLangkah: padaLangkah),
                  ],
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      key: const Key('segarkan-kesiapan'),
                      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                      onPressed: memuatUlang ? null : padaSegarkan,
                      icon: memuatUlang
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh),
                      label: Text(memuatUlang ? 'Memuat...' : 'Segarkan'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Butir extends StatelessWidget {
  const _Butir({required this.butir, required this.padaLangkah});

  final TombolPerbaiki butir;
  final void Function(String langkah) padaLangkah;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final blokir = butir.blokir;
    final nada = blokir ? Nada.bahaya : Nada.peringatan;
    return Container(
      margin: const EdgeInsets.only(top: Jarak.s2),
      padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s3, Jarak.s2, Jarak.s1),
      decoration: BoxDecoration(color: nada.latar, borderRadius: Sudut.rSedang, border: Border.all(color: nada.garis)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(blokir ? Icons.block : Icons.warning_amber_rounded, size: 20, color: nada.ikon),
              ),
              const SizedBox(width: Jarak.s2),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: blokir ? 'Harus diperbaiki: ' : 'Sebaiknya diperbaiki: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                      TextSpan(text: butir.pesan),
                    ],
                  ),
                  style: tema.bodyMedium?.copyWith(color: nada.teks),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: Key('perbaiki-${butir.kode}-${butir.langkah}'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => padaLangkah(butir.langkah),
              child: Text(butir.label),
            ),
          ),
        ],
      ),
    );
  }
}
