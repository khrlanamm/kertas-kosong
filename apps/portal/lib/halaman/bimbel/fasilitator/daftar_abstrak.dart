import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/abstrak.dart' show batasAbstrakLewat;
import '../../../util/bimbel/peringkat.dart' show labelNama;
import '../../../util/bimbel/tautan.dart';
import '../../../util/waktu.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show JudulBagian;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show pantauNama, sekarangMenitProvider, skorSemuaProvider;
import '../../../widget/umum.dart';
import 'penyedia_fasilitator.dart';

/// Abstrak pada satu pertemuan: yang masih menunggu tinjauan (teks, tautan, catatan peninjau, tombol Terima atau Tolak),
/// lalu yang tidak perlu ditinjau karena pesertanya sudah tercatat hadir, dan di seksi "Sudah ditinjau" yang diterima atau
/// ditolak, dengan tombol "Ubah keputusan" (server memberikan atau mengurangkan poinnya, dan menolak menerima abstrak peserta
/// yang sudah hadir). Hanya untuk fasilitator slot dan admin (rules membatasi pembacaan abstrak).
class DaftarAbstrak extends ConsumerStatefulWidget {
  const DaftarAbstrak({
    super.key,
    required this.program,
    required this.pertemuan,
    required this.catatanDitulis,
    required this.padaCatatan,
    this.bacaSaja = false,
    this.berakhir = false,
  });

  final ProgramBimbel program;
  final Pertemuan pertemuan;

  /// Catatan peninjau yang belum dikirim, per id abstrak. Dipegang halaman induknya, jadi tidak hilang selama Mode layar bersama
  /// menyembunyikan daftar ini atau bagian "Sudah ditinjau" dilipat.
  final Map<String, String> catatanDitulis;

  /// Isi [catatanDitulis] berubah.
  final VoidCallback padaCatatan;
  final bool bacaSaja;

  /// Programnya sudah berakhir. Admin masih bisa meninjau, tetapi server tidak lagi membedakan nama yang sama.
  final bool berakhir;

  @override
  ConsumerState<DaftarAbstrak> createState() => _DaftarAbstrakState();
}

class _DaftarAbstrakState extends ConsumerState<DaftarAbstrak> {
  KunciPertemuan get _kunci => (programId: widget.program.id, pertemuanId: widget.pertemuan.id);

  /// Buang catatan yang tidak bisa dikirim lagi (abstraknya sudah tidak ada, tidak perlu ditinjau, atau programnya berakhir) atau yang sudah tersimpan,
  /// supaya halaman tidak bertanya tentang tulisan yang tidak terlihat di mana pun. Abstrak yang baru ditinjau bisa sampai
  /// sebelum jawaban server; kartunya lalu pindah ke "Sudah ditinjau" yang terlipat, dan tidak sempat mengeluarkan catatannya.
  void _buangCatatanUsang(List<Abstrak> daftar, Set<String> hadir) {
    final tersimpan = {for (final a in daftar) if (!_hanyaBaca(a, hadir)) a.id: a.catatan.trim()};
    final semula = widget.catatanDitulis.length;
    widget.catatanDitulis.removeWhere((id, tulisan) => !tersimpan.containsKey(id) || tersimpan[id] == tulisan.trim());
    if (widget.catatanDitulis.length != semula) widget.padaCatatan();
  }

  /// Tanpa kolom catatan dan tombol: programnya berakhir, atau pesertanya sudah tercatat hadir sehingga abstraknya tidak bisa
  /// diterima. Yang terlanjur diterima masih bisa ditolak.
  bool _hanyaBaca(Abstrak a, Set<String> hadir) => widget.bacaSaja || (a.status != StatusAbstrak.diterima && hadir.contains(a.uid));

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final abstrak = ref.watch(abstrakPertemuanProvider(_kunci));
    final skor = ref.watch(skorSemuaProvider(widget.program.id));
    // Daftar hadir yang belum atau gagal dimuat dibaca kosong: server yang memutuskan.
    final hadir = {for (final a in ref.watch(absenPertemuanProvider(_kunci)).value ?? const <Absen>[]) a.uid};
    final batasLewat = batasAbstrakLewat(widget.program, widget.pertemuan, ref.watch(sekarangMenitProvider));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JudulBagian('Abstrak menunggu tinjauan', ikon: Icons.rate_review_outlined),
        abstrak.when(
          loading: () => const Padding(padding: EdgeInsets.all(Jarak.s6), child: Memuat(pesan: 'Memuat abstrak...')),
          error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(abstrakPertemuanProvider(_kunci))),
          data: (semua) {
            final nama = pantauNama(ref, widget.program.id, skor, [for (final a in semua) a.uid], bedakan: !widget.berakhir).nama;
            _buangCatatanUsang(semua, hadir);
            int terlama(Abstrak a, Abstrak b) => (a.dibuat?.millisecondsSinceEpoch ?? 0).compareTo(b.dibuat?.millisecondsSinceEpoch ?? 0);
            final menunggu = abstrakMenunggu(semua, hadir)..sort(terlama);
            final tidakPerlu = [for (final a in semua) if (a.status == StatusAbstrak.diajukan && hadir.contains(a.uid)) a]..sort(terlama);
            // Yang paling baru ditinjau di atas: salah tekan paling mungkin terjadi pada yang barusan.
            final ditinjau = [for (final a in semua) if (a.status != StatusAbstrak.diajukan) a]
              ..sort((a, b) => (b.ditinjauPada?.millisecondsSinceEpoch ?? 0).compareTo(a.ditinjauPada?.millisecondsSinceEpoch ?? 0));
            final selesai = ditinjau.length;
            Widget kartu(Abstrak a) => Padding(
              key: ValueKey(a.id),
              padding: const EdgeInsets.only(bottom: Jarak.s2),
              child: _KartuAbstrak(
                abstrak: a,
                nama: labelNama(nama[a.uid] ?? ''),
                program: widget.program,
                pertemuanId: widget.pertemuan.id,
                catatanDitulis: widget.catatanDitulis,
                padaCatatan: widget.padaCatatan,
                bacaSaja: _hanyaBaca(a, hadir),
                sudahHadir: hadir.contains(a.uid),
                batasLewat: batasLewat,
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 32 + Jarak.s3),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      '${menunggu.length} abstrak menunggu${selesai == 0 ? '' : ', $selesai sudah ditinjau'}.'
                      '${tidakPerlu.isEmpty ? '' : ' ${tidakPerlu.length} tidak perlu ditinjau.'}',
                      style: tema.textTheme.bodyMedium?.copyWith(color: Warna.teksRedup),
                    ),
                  ),
                ),
                if (widget.bacaSaja && menunggu.isNotEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 32 + Jarak.s3, top: Jarak.s1),
                    child: Text('Program sudah selesai, jadi hanya panitia yang bisa meninjaunya.', style: tema.textTheme.bodySmall),
                  ),
                const SizedBox(height: Jarak.s4),
                if (menunggu.isEmpty)
                  const Kosong(ikon: Icons.task_alt_outlined, judul: 'Tidak ada abstrak menunggu', pesan: 'Abstrak dari peserta yang tidak hadir akan muncul di sini.')
                else
                  for (final a in menunggu) kartu(a),
                for (final a in tidakPerlu) kartu(a),
                if (ditinjau.isNotEmpty)
                  // Tertutup bawaan supaya antrean yang menunggu tetap yang utama.
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: EdgeInsets.zero,
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    title: Text('Sudah ditinjau ($selesai)', style: tema.textTheme.titleMedium),
                    children: [for (final a in ditinjau) kartu(a)],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _KartuAbstrak extends ConsumerStatefulWidget {
  const _KartuAbstrak({
    required this.abstrak,
    required this.nama,
    required this.program,
    required this.pertemuanId,
    required this.catatanDitulis,
    required this.padaCatatan,
    required this.bacaSaja,
    required this.sudahHadir,
    required this.batasLewat,
  });

  final Abstrak abstrak;
  final String nama;
  final ProgramBimbel program;
  final String pertemuanId;
  final Map<String, String> catatanDitulis;
  final VoidCallback padaCatatan;
  final bool bacaSaja;

  /// Pesertanya sudah tercatat hadir di pertemuan ini.
  final bool sudahHadir;

  /// Batas kirimnya lewat, jadi abstrak yang ditolak tidak bisa dikirim ulang.
  final bool batasLewat;

  @override
  ConsumerState<_KartuAbstrak> createState() => _KartuAbstrakState();
}

class _KartuAbstrakState extends ConsumerState<_KartuAbstrak> {
  // Catatan peninjau yang sudah ada ikut terisi: mengubah keputusan tanpa menyentuhnya tidak boleh menghapus catatan lama
  // (server membaca catatan yang tidak dikirim sebagai kosong).
  late final TextEditingController _catatan = TextEditingController(text: widget.catatanDitulis[widget.abstrak.id] ?? widget.abstrak.catatan);
  StatusAbstrak? _memproses;

  bool get _sudahDitinjau => widget.abstrak.status != StatusAbstrak.diajukan;

  @override
  void initState() {
    super.initState();
    _catatan.addListener(_lapor);
    _lapor();
  }

  @override
  void didUpdateWidget(_KartuAbstrak lama) {
    super.didUpdateWidget(lama);
    final (dulu, kini) = (lama.abstrak.catatan, widget.abstrak.catatan);
    // Catatannya baru saja tersimpan, di sini atau oleh peninjau lain: kolom yang belum disentuh mengikutinya.
    if (dulu != kini && _catatan.text.trim() == dulu.trim()) _catatan.text = kini;
    if (dulu != kini || lama.bacaSaja != widget.bacaSaja) _lapor();
  }

  void _lapor() => _tandai(!widget.bacaSaja && _catatan.text.trim() != widget.abstrak.catatan.trim());

  /// [belumDikirim]: catatannya disimpan sementara di halaman induk, dan meninggalkan layar QR bertanya dulu.
  void _tandai(bool belumDikirim) {
    belumDikirim ? widget.catatanDitulis[widget.abstrak.id] = _catatan.text : widget.catatanDitulis.remove(widget.abstrak.id);
    widget.padaCatatan();
  }

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  /// Balikkan keputusan (diterima menjadi ditolak dan sebaliknya) setelah konfirmasi, karena poin peserta ikut berubah.
  Future<void> _ubahKeputusan() async {
    final jadiTolak = widget.abstrak.status == StatusAbstrak.diterima;
    if (jadiTolak && !await _bolehTolak()) return;
    if (!mounted) return;
    final poin = widget.abstrak.poin;
    final ya = await konfirmasi(
      context,
      judul: 'Ubah keputusan?',
      isi: jadiTolak
          ? 'Abstrak ${widget.nama} akan ditolak${poin > 0 ? ' dan $poin poinnya dikurangkan' : ''}.'
          : 'Abstrak ${widget.nama} akan diterima dan peserta mendapat +${widget.program.poin.abstrak} poin.',
      ya: jadiTolak ? 'Tolak' : 'Terima',
      bahaya: jadiTolak,
    );
    if (!ya || !mounted) return;
    await _tinjau(jadiTolak ? StatusAbstrak.ditolak : StatusAbstrak.diterima);
  }

  /// Penolakan tanpa catatan ditanyakan dulu: peserta hanya tahu alasannya dari catatan itu.
  Future<bool> _bolehTolak() async {
    if (_catatan.text.trim().isNotEmpty) return true;
    final ya = await konfirmasi(
      context,
      judul: 'Tolak tanpa catatan?',
      isi: widget.batasLewat
          ? '${widget.nama} tidak akan tahu alasannya, dan batas kirimnya sudah lewat.'
          : '${widget.nama} tidak akan tahu apa yang harus diperbaiki. Tulis alasannya di kolom catatan supaya abstraknya bisa dikirim ulang.',
      ya: 'Tolak tanpa catatan',
      tidak: 'Tulis catatan',
      bahaya: true,
    );
    return ya && mounted;
  }

  Future<void> _tolak() async {
    if (await _bolehTolak()) await _tinjau(StatusAbstrak.ditolak);
  }

  Future<void> _tinjau(StatusAbstrak status) async {
    final catatan = _catatan.text.trim();
    if (catatan.length > Kontrak.batasCatatanAbstrakMaks) {
      tampilkanPesan(context, 'Catatan terlalu panjang (maksimal ${Kontrak.batasCatatanAbstrakMaks} karakter).', galat: true);
      return;
    }
    // Dibaca sebelum menunggu server: abstraknya di layar bisa sudah berganti saat jawabannya sampai.
    final poinSemula = widget.abstrak.poin;
    setState(() => _memproses = status);
    try {
      final poin = await ref.read(fungsiBimbelProvider).tinjauAbstrak(
        programId: widget.program.id,
        pertemuanId: widget.pertemuanId,
        uid: widget.abstrak.uid,
        status: status,
        catatan: catatan.isEmpty ? null : catatan,
      );
      if (!mounted) return;
      // Tanpa menunggu daftarnya disegarkan: tombol kembali bisa ditekan lebih dulu.
      _tandai(false);
      tampilkanPesan(
        context,
        status == StatusAbstrak.diterima
            ? 'Abstrak ${widget.nama} diterima (+$poin poin).'
            : 'Abstrak ${widget.nama} ditolak.${poinSemula > 0 ? ' $poinSemula poinnya dikurangkan.' : ''}',
      );
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      tampilkanPesan(context, e.pesan, galat: true);
    } finally {
      if (mounted) setState(() => _memproses = null);
    }
  }

  Future<void> _bukaTautan(String url) async {
    try {
      await launchUrl(Uri.parse(url), webOnlyWindowName: '_blank');
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'Tautan tidak bisa dibuka.', galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final a = widget.abstrak;
    final host = a.tautan.isEmpty ? null : hostDari(a.tautan);
    final sibuk = _memproses != null;
    final terima = 'Terima (+${widget.program.poin.abstrak} poin)';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.nama, style: tema.textTheme.titleSmall),
            if (_sudahDitinjau || widget.sudahHadir)
              Padding(
                padding: const EdgeInsets.only(top: Jarak.s1),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _sudahDitinjau
                      ? Label(a.status.label, nada: a.status == StatusAbstrak.diterima ? Nada.sukses : Nada.bahaya)
                      : const Label('Sudah tercatat hadir', nada: Nada.info),
                ),
              ),
            if (a.dibuat != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Dikirim ${formatTanggalSingkat(a.dibuat!)}', style: tema.textTheme.bodySmall),
              ),
            const SizedBox(height: Jarak.s3),
            // Teks abstrak dalam kotak kertas tipis supaya terpisah dari kendali tinjauan di bawahnya.
            Container(
              padding: const EdgeInsets.all(Jarak.s3),
              decoration: const BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang),
              child: SelectableText(a.teks, semanticsLabel: a.teks, style: tema.textTheme.bodyMedium),
            ),
            if (a.tautan.isNotEmpty) ...[
              const SizedBox(height: Jarak.s2),
              if (host == null)
                Text('Tautan tidak valid.', style: tema.textTheme.bodySmall?.copyWith(color: Nada.bahaya.teks))
              else ...[
                Text('Tautan dari peserta ke $host. Buka dengan hati-hati.', style: tema.textTheme.bodySmall),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => _bukaTautan(a.tautan),
                    icon: const Icon(Icons.open_in_new),
                    label: Text('Buka tautan ($host)', semanticsLabel: 'Buka tautan ($host) ${widget.nama}'),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  ),
                ),
              ],
            ],
            if (!_sudahDitinjau && widget.sudahHadir) ...[
              const SizedBox(height: Jarak.s3),
              Text('Peserta ini sudah tercatat hadir, jadi abstraknya tidak perlu ditinjau.', style: tema.textTheme.bodyMedium),
            ],
            if (!widget.bacaSaja) ...[
              if (!_sudahDitinjau && widget.batasLewat) ...[
                const SizedBox(height: Jarak.s3),
                Text('Batas kirim abstrak pertemuan ini sudah lewat, jadi abstrak yang ditolak tidak bisa diperbaiki peserta.', style: tema.textTheme.bodySmall),
              ],
              const SizedBox(height: Jarak.s3),
              // Simpul sendiri, supaya pembaca layar tidak membacakan seluruh abstrak sebagai nama kolomnya.
              Semantics(
                container: true,
                child: TextField(
                  controller: _catatan,
                  enabled: !sibuk,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: Kontrak.batasCatatanAbstrakMaks,
                  decoration: InputDecoration(label: LabelKolom('Catatan untuk ${widget.nama} (boleh kosong)')),
                ),
              ),
              const SizedBox(height: Jarak.s1),
              if (_sudahDitinjau)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: sibuk ? null : _ubahKeputusan,
                    icon: sibuk ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.undo),
                    label: Text('Ubah keputusan', semanticsLabel: 'Ubah keputusan ${widget.nama}'),
                  ),
                )
              else
                Wrap(
                  spacing: Jarak.s2,
                  runSpacing: Jarak.s2,
                  children: [
                    FilledButton.icon(
                      onPressed: sibuk ? null : () => _tinjau(StatusAbstrak.diterima),
                      icon: _memproses == StatusAbstrak.diterima
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.check),
                      label: Text(terima, semanticsLabel: '$terima ${widget.nama}'),
                    ),
                    OutlinedButton.icon(
                      onPressed: sibuk ? null : _tolak,
                      icon: _memproses == StatusAbstrak.ditolak
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.close),
                      label: Text('Tolak', semanticsLabel: 'Tolak ${widget.nama}'),
                      style: OutlinedButton.styleFrom(foregroundColor: Warna.salah),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}
