import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../tema.dart';
import '../../util/waktu.dart';
import '../../widget/jawaban.dart';
import '../../widget/konten.dart';
import '../../widget/kotak_nomor.dart';
import '../../widget/umum.dart';
import 'galat_tryout.dart';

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
  final _gulir = ScrollController();

  /// Kunci kartu per id soal, tujuan gulir saat nomornya diketuk.
  final Map<String, GlobalKey> _kunciKartu = {};

  /// Soal yang nomornya terakhir diketuk. Fokus pindah ke judulnya, supaya pembaca layar melanjutkan dari soal itu.
  String? _tujuan;
  final _fokusJudul = FocusNode(debugLabel: 'judul soal tujuan');

  @override
  void dispose() {
    _gulir.dispose();
    _fokusJudul.dispose();
    super.dispose();
  }

  /// Gulir ke pembahasan [s]. Soal benar yang sedang disembunyikan "Hanya yang salah" ditampilkan lagi dulu.
  ///
  /// setState selalu dipanggil: ketukan pembaca layar tidak meminta frame, dan tanpa frame baru gulirannya tidak pernah mulai.
  void _keSoal(SoalPembahasan s) {
    setState(() {
      _tujuan = s.soal.id;
      if (s.benar) _hanyaSalah = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => tunjukkanDiLayar(_kunciKartu[s.soal.id]?.currentContext, posisi: 0, fokus: _fokusJudul));
  }

  void _keDaftarNomor() => tanpaGerak(context) ? _gulir.jumpTo(0) : _gulir.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final ujianAsync = ref.watch(ujianProvider(widget.ujianId));
    final ujian = ujianAsync.value;
    final data = ref.watch(_pembahasanProvider(widget.ujianId));
    final sesi = ref.watch(sesiProvider(widget.ujianId)).value;
    final sekarang = ref.watch(detakProvider).value ?? DateTime.now();

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/ujian/${widget.ujianId}')),
        title: const Text('Pembahasan'),
      ),
      floatingActionButton: ListenableBuilder(
        listenable: _gulir,
        builder: (context, _) => _gulir.hasClients && _gulir.offset > 600
            ? FloatingActionButton.small(
                shape: bentukMengambang(Sudut.rSedang),
                tooltip: 'Ke daftar nomor',
                onPressed: _keDaftarNomor,
                child: const Icon(Icons.arrow_upward),
              )
            : const SizedBox.shrink(),
      ),
      body: data.when(
        loading: () => const Memuat(pesan: 'Memuat pembahasan...', lambat: false),
        error: (e, _) => GalatTryout(e, ujianId: widget.ujianId, ulangi: () => ref.invalidate(_pembahasanProvider(widget.ujianId))),
        data: (d) {
          // Daftar subtes berasal dari dokumen tryout; tanpanya halaman tampak kosong.
          if (ujian == null) {
            return ujianAsync.isLoading
                ? const Memuat(pesan: 'Memuat pembahasan...')
                : GalatTryout(
                    ujianAsync.error ?? const GalatBimbel(kode: 'not-found', pesan: 'Tryout tidak ditemukan.'),
                    ujianId: widget.ujianId,
                    ulangi: () => ref.invalidate(ujianProvider(widget.ujianId)),
                  );
          }
          final subtes = ujian.subtes;
          final pilihan = _subtes ?? (subtes.isNotEmpty ? subtes.first.id : null);
          final daftar = d.soal.where((s) => s.subtesId == pilihan && (!_hanyaSalah || !s.benar)).toList();
          final semuaDiSubtes = d.soal.where((s) => s.subtesId == pilihan).toList();
          final hasil = pilihan == null ? null : sesi?.hasil[pilihan];
          final skor = ujian.skorTampil(sekarang) ? hasil?.skor : null;
          return ListView(
            controller: _gulir,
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
                            '${hasil.rincian}${skor == null ? '' : ' · skor ${formatSkor(skor)}'}',
                            nada: Nada.info,
                          ),
                        FilterChip(
                          label: const Text('Hanya yang salah'),
                          selected: _hanyaSalah,
                          onSelected: (v) => setState(() => _hanyaSalah = v),
                        ),
                      ],
                    ),
                    if (semuaDiSubtes.isNotEmpty) ...[
                      const SizedBox(height: Jarak.s4),
                      KisiNomor(
                        anak: [
                          for (final (i, s) in semuaDiSubtes.indexed)
                            KotakNomor(
                              key: ValueKey('nomor-${s.soal.id}'),
                              nomor: i + 1,
                              keterangan: _HasilSoal.dari(s).teks.toLowerCase(),
                              nada: _HasilSoal.dari(s).nada,
                              ikon: _HasilSoal.dari(s).ikon,
                              redup: _hanyaSalah && s.benar,
                              onTap: () => _keSoal(s),
                            ),
                        ],
                      ),
                      const SizedBox(height: Jarak.s2),
                      Wrap(
                        spacing: Jarak.s4,
                        runSpacing: 6,
                        children: [
                          for (final h in _HasilSoal.values)
                            if (semuaDiSubtes.any((s) => _HasilSoal.dari(s) == h)) KeteranganNomor(teks: h.teks, tanda: Icon(h.ikon, size: 16, color: h.nada.ikon)),
                        ],
                      ),
                    ],
                    const SizedBox(height: Jarak.s4),
                    if (daftar.isEmpty) const Kosong(ikon: Icons.check_circle_outline, judul: 'Tidak ada soal untuk ditampilkan'),
                    for (final s in daftar)
                      Padding(
                        key: _kunciKartu[s.soal.id] ??= GlobalKey(),
                        padding: const EdgeInsets.only(bottom: Jarak.s4),
                        child: _KartuPembahasan(
                          nomor: semuaDiSubtes.indexOf(s) + 1,
                          data: s,
                          stimulus: s.soal.stimulusId == null ? null : d.stimulus[s.soal.stimulusId],
                          fokusJudul: s.soal.id == _tujuan ? _fokusJudul : null,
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
  const _KartuPembahasan({required this.nomor, required this.data, required this.stimulus, this.fokusJudul});

  final int nomor;
  final SoalPembahasan data;
  final StimulusPeserta? stimulus;

  /// Terpasang di judul soal yang sedang dituju.
  final FocusNode? fokusJudul;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final judul = Text('Soal $nomor', style: tema.textTheme.titleMedium);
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
                Semantics(
                  container: true,
                  header: true,
                  child: fokusJudul == null ? judul : Focus(focusNode: fokusJudul, skipTraversal: true, child: judul),
                ),
                _LabelHasil(_HasilSoal.dari(data)),
                Text(data.soal.tipe.label, style: tema.textTheme.bodySmall),
              ],
            ),
            if (stimulus != null) ...[
              const SizedBox(height: Jarak.s2),
              ExpansionTile(
                // Bacaan pendek rata kiri; bawaannya di tengah.
                expandedAlignment: Alignment.centerLeft,
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                title: Text(stimulus!.judul.isEmpty ? 'Bacaan' : stimulus!.judul),
                children: [Konten(stimulus!.teks, soal: true)],
              ),
            ],
            const SizedBox(height: Jarak.s3),
            Konten(data.soal.teks, soal: true),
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
                    Konten(data.pembahasan, soal: true),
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
enum _HasilSoal {
  benar('Benar', Nada.sukses, Icons.check_circle),
  salah('Salah', Nada.bahaya, Icons.cancel),
  tidakDijawab('Tidak dijawab', Nada.bahaya, Icons.remove_circle_outline);

  const _HasilSoal(this.teks, this.nada, this.ikon);

  final String teks;
  final Nada nada;
  final IconData ikon;

  static _HasilSoal dari(SoalPembahasan s) => s.benar ? benar : (s.jawaban != null ? salah : tidakDijawab);
}

class _LabelHasil extends StatelessWidget {
  const _LabelHasil(this.hasil);

  final _HasilSoal hasil;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(6, 3, 10, 3),
    decoration: BoxDecoration(color: hasil.nada.latar, borderRadius: Sudut.rPil, border: Border.all(color: hasil.nada.garis)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(hasil.ikon, size: 16, color: hasil.nada.ikon),
        const SizedBox(width: Jarak.s1),
        Flexible(
          child: Text(
            hasil.teks,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: hasil.nada.teks),
          ),
        ),
      ],
    ),
  );
}
