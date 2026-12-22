import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/fungsi.dart';
import '../../tema.dart';
import '../../widget/jawaban.dart';
import '../../widget/konten.dart';
import '../../widget/umum.dart';

final _pembahasanProvider = FutureProvider.autoDispose.family((ref, String ujianId) => ref.watch(fungsiProvider).pembahasan(ujianId));

class HalamanPembahasan extends ConsumerStatefulWidget {
  const HalamanPembahasan({super.key, required this.ujianId});

  final String ujianId;

  @override
  ConsumerState<HalamanPembahasan> createState() => _HalamanPembahasanState();
}

class _HalamanPembahasanState extends ConsumerState<HalamanPembahasan> {
  String? _subtes;
  bool _hanyaSalah = false;

  @override
  Widget build(BuildContext context) {
    final ujianAsync = ref.watch(ujianProvider(widget.ujianId));
    final ujian = ujianAsync.value;
    final data = ref.watch(_pembahasanProvider(widget.ujianId));
    final sesi = ref.watch(sesiProvider(widget.ujianId)).value;

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/ujian/${widget.ujianId}')),
        title: const Text('Pembahasan'),
      ),
      body: data.when(
        loading: () => const Memuat(pesan: 'Memuat pembahasan...'),
        error: (e, _) => PesanGalat(pesanGalat(e), ulangi: () => ref.invalidate(_pembahasanProvider(widget.ujianId))),
        data: (d) {
          // Daftar subtes berasal dari dokumen tryout; tanpanya halaman tampak kosong.
          if (ujian == null) {
            return ujianAsync.isLoading
                ? const Memuat(pesan: 'Memuat pembahasan...')
                : PesanGalat(
                    ujianAsync.hasError ? pesanGalat(ujianAsync.error!) : 'Tryout tidak ditemukan.',
                    ulangi: () => ref.invalidate(ujianProvider(widget.ujianId)),
                  );
          }
          final subtes = ujian.subtes;
          final pilihan = _subtes ?? (subtes.isNotEmpty ? subtes.first.id : null);
          final daftar = d.soal.where((s) => s.subtesId == pilihan && (!_hanyaSalah || !s.benar)).toList();
          final semuaDiSubtes = d.soal.where((s) => s.subtesId == pilihan).toList();
          final hasil = pilihan == null ? null : sesi?.hasil[pilihan];
          return ListView(
            children: [
              Lebar(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(ujian.judul, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: Jarak.s3),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final s in subtes)
                            Padding(
                              padding: const EdgeInsets.only(right: Jarak.s2),
                              child: ChoiceChip(
                                label: Text(s.singkatan.isEmpty ? s.nama : s.singkatan),
                                selected: s.id == pilihan,
                                onSelected: (_) => setState(() => _subtes = s.id),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Jarak.s3),
                    Wrap(
                      spacing: Jarak.s3,
                      runSpacing: Jarak.s2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (hasil != null)
                          Label(
                            '${hasil.benar} dari ${hasil.jumlah} benar${hasil.skor != null ? ' · skor ${hasil.skor!.toStringAsFixed(0)}' : ''}',
                            nada: Nada.info,
                          ),
                        FilterChip(
                          label: const Text('Hanya yang salah'),
                          selected: _hanyaSalah,
                          onSelected: (v) => setState(() => _hanyaSalah = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: Jarak.s4),
                    if (daftar.isEmpty) const Kosong(ikon: Icons.check_circle_outline, judul: 'Tidak ada soal untuk ditampilkan'),
                    for (final s in daftar)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Jarak.s4),
                        child: _KartuPembahasan(
                          nomor: semuaDiSubtes.indexOf(s) + 1,
                          data: s,
                          stimulus: s.soal.stimulusId == null ? null : d.stimulus[s.soal.stimulusId],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _KartuPembahasan extends StatelessWidget {
  const _KartuPembahasan({required this.nomor, required this.data, required this.stimulus});

  final int nomor;
  final SoalPembahasan data;
  final StimulusPeserta? stimulus;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      child: Padding(
        padding: EdgeInsets.all(MediaQuery.sizeOf(context).width >= 600 ? Jarak.s5 : Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: Jarak.s3,
              runSpacing: Jarak.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(header: true, child: Text('Soal $nomor', style: tema.textTheme.titleMedium)),
                _LabelHasil(benar: data.benar, dijawab: data.jawaban != null),
                Text(data.soal.tipe.label, style: tema.textTheme.bodySmall),
              ],
            ),
            if (stimulus != null) ...[
              const SizedBox(height: Jarak.s2),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                title: Text(stimulus!.judul.isEmpty ? 'Bacaan' : stimulus!.judul),
                children: [Konten(stimulus!.teks)],
              ),
            ],
            const SizedBox(height: Jarak.s3),
            Konten(data.soal.teks),
            const SizedBox(height: Jarak.s4),
            InputJawaban(soal: data.soal, jawaban: data.jawaban, kunci: data.kunci),
            if (data.pembahasan.trim().isNotEmpty) ...[
              const SizedBox(height: Jarak.s4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(Jarak.s4),
                decoration: BoxDecoration(color: Nada.info.latar, borderRadius: Sudut.rSedang, border: Border.all(color: Nada.info.garis)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lightbulb_outline, size: 18, color: Nada.info.ikon),
                        const SizedBox(width: Jarak.s2),
                        Expanded(child: Text('Pembahasan', style: tema.textTheme.titleSmall)),
                      ],
                    ),
                    const SizedBox(height: Jarak.s2),
                    Konten(data.pembahasan),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Hasil satu soal: benar (hijau, centang) atau salah dan tidak dijawab (merah, silang). Arti dibawa ikon dan kata, bukan
/// warna saja.
class _LabelHasil extends StatelessWidget {
  const _LabelHasil({required this.benar, required this.dijawab});

  final bool benar;
  final bool dijawab;

  @override
  Widget build(BuildContext context) {
    final nada = benar ? Nada.sukses : Nada.bahaya;
    final teks = benar ? 'Benar' : (dijawab ? 'Salah' : 'Tidak dijawab');
    final ikon = benar ? Icons.check_circle : (dijawab ? Icons.cancel : Icons.remove_circle_outline);
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 10, 3),
      decoration: BoxDecoration(color: nada.latar, borderRadius: Sudut.rPil, border: Border.all(color: nada.garis)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 16, color: nada.ikon),
          const SizedBox(width: Jarak.s1),
          Text(teks, style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: nada.teks)),
        ],
      ),
    );
  }
}
