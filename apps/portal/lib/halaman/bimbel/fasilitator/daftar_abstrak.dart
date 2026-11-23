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
import '../../../util/bimbel/peringkat.dart' show labelNama;
import '../../../util/bimbel/tautan.dart';
import '../../../util/waktu.dart';
import '../../../widget/umum.dart';
import 'penyedia_fasilitator.dart';

/// Abstrak yang masih menunggu tinjauan pada satu pertemuan: teks, tautan, catatan peninjau, dan tombol Terima atau Tolak.
/// Hanya untuk fasilitator slot dan admin (rules membatasi pembacaan abstrak).
class DaftarAbstrak extends ConsumerStatefulWidget {
  const DaftarAbstrak({super.key, required this.program, required this.pertemuan, this.bacaSaja = false});

  final ProgramBimbel program;
  final Pertemuan pertemuan;
  final bool bacaSaja;

  @override
  ConsumerState<DaftarAbstrak> createState() => _DaftarAbstrakState();
}

class _DaftarAbstrakState extends ConsumerState<DaftarAbstrak> {
  String _kunciNamaDicoba = '';

  KunciPertemuan get _kunci => (programId: widget.program.id, pertemuanId: widget.pertemuan.id);

  void _periksaNama(List<Abstrak> daftar, Map<String, String> nama) {
    final hilang = [for (final a in daftar) if (!nama.containsKey(a.uid)) a.uid]..sort();
    final kunci = hilang.join(',');
    if (hilang.isEmpty || kunci == _kunciNamaDicoba) return;
    _kunciNamaDicoba = kunci;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(skorSemuaProvider(widget.program.id));
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final abstrak = ref.watch(abstrakPertemuanProvider(_kunci));
    final skor = ref.watch(skorSemuaProvider(widget.program.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Abstrak menunggu tinjauan', style: tema.textTheme.titleLarge),
        const SizedBox(height: 8),
        abstrak.when(
          loading: () => const Padding(padding: EdgeInsets.all(24), child: Memuat(pesan: 'Memuat abstrak...')),
          error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(abstrakPertemuanProvider(_kunci))),
          data: (semua) {
            final nama = {for (final s in skor.value ?? const <Skor>[]) s.uid: s.nama};
            _periksaNama(semua, nama);
            final menunggu = [for (final a in semua) if (a.status == StatusAbstrak.diajukan) a]
              ..sort((a, b) => (a.dibuat?.millisecondsSinceEpoch ?? 0).compareTo(b.dibuat?.millisecondsSinceEpoch ?? 0));
            final selesai = semua.length - menunggu.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    selesai == 0 ? '${menunggu.length} abstrak menunggu.' : '${menunggu.length} abstrak menunggu, $selesai sudah ditinjau.',
                    style: tema.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: 8),
                if (menunggu.isEmpty)
                  const Kosong(ikon: Icons.task_alt_outlined, judul: 'Tidak ada abstrak menunggu', pesan: 'Abstrak yang dikirim peserta tidak hadir akan muncul di sini.')
                else
                  for (final a in menunggu)
                    Padding(
                      key: ValueKey(a.id),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _KartuAbstrak(
                        abstrak: a,
                        nama: labelNama(nama[a.uid] ?? ''),
                        program: widget.program,
                        pertemuanId: widget.pertemuan.id,
                        bacaSaja: widget.bacaSaja,
                      ),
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
  const _KartuAbstrak({required this.abstrak, required this.nama, required this.program, required this.pertemuanId, required this.bacaSaja});

  final Abstrak abstrak;
  final String nama;
  final ProgramBimbel program;
  final String pertemuanId;
  final bool bacaSaja;

  @override
  ConsumerState<_KartuAbstrak> createState() => _KartuAbstrakState();
}

class _KartuAbstrakState extends ConsumerState<_KartuAbstrak> {
  final TextEditingController _catatan = TextEditingController();
  StatusAbstrak? _memproses;

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _tinjau(StatusAbstrak status) async {
    final catatan = _catatan.text.trim();
    if (catatan.length > Kontrak.batasCatatanAbstrakMaks) {
      tampilkanPesan(context, 'Catatan terlalu panjang (maksimal ${Kontrak.batasCatatanAbstrakMaks} karakter).', galat: true);
      return;
    }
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
      tampilkanPesan(context, status == StatusAbstrak.diterima ? 'Abstrak ${widget.nama} diterima (+$poin poin).' : 'Abstrak ${widget.nama} ditolak.');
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.nama, style: tema.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            if (a.dibuat != null) Text('Dikirim ${formatTanggalSingkat(a.dibuat!)}', style: tema.textTheme.bodySmall),
            const SizedBox(height: 8),
            SelectableText(a.teks, style: tema.textTheme.bodyMedium),
            if (a.tautan.isNotEmpty) ...[
              const SizedBox(height: 8),
              if (host == null)
                Text('Tautan tidak valid.', style: tema.textTheme.bodySmall?.copyWith(color: Warna.salah))
              else ...[
                Text('Tautan dari peserta ke $host. Buka dengan hati-hati.', style: tema.textTheme.bodySmall),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _bukaTautan(a.tautan),
                    icon: const Icon(Icons.open_in_new),
                    label: Text('Buka tautan ($host)'),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  ),
                ),
              ],
            ],
            if (!widget.bacaSaja) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _catatan,
                enabled: !sibuk,
                minLines: 1,
                maxLines: 4,
                maxLength: Kontrak.batasCatatanAbstrakMaks,
                decoration: InputDecoration(labelText: 'Catatan untuk ${widget.nama} (boleh kosong)'),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: sibuk ? null : () => _tinjau(StatusAbstrak.diterima),
                    icon: _memproses == StatusAbstrak.diterima
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.check),
                    label: Text('Terima (+${widget.program.poin.abstrak} poin)'),
                  ),
                  OutlinedButton.icon(
                    onPressed: sibuk ? null : () => _tinjau(StatusAbstrak.ditolak),
                    icon: _memproses == StatusAbstrak.ditolak
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.close),
                    label: const Text('Tolak'),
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
