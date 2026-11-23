import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show JenisProgram;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/umum.dart';
import 'widget_program.dart';

/// Daftar semua program (rute /admin/program): buka, salin, dan buat program baru.
class HalamanDaftarProgram extends ConsumerWidget {
  const HalamanDaftarProgram({super.key});

  Future<void> _baru(BuildContext context) async {
    final id = await showDialog<String>(context: context, builder: (_) => const _DialogProgramBaru());
    if (id != null && id.isNotEmpty && context.mounted) context.go('/admin/program/$id');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = ref.watch(programAdminProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Program'), actions: const [MenuAkun()]),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _baru(context), icon: const Icon(Icons.add), label: const Text('Program baru')),
      body: program.when(
        loading: () => const Memuat(pesan: 'Memuat program'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programAdminProvider)),
        data: (daftar) {
          final nol = DateTime.fromMillisecondsSinceEpoch(0);
          final urut = [...daftar]..sort((a, b) => (b.dibuat ?? nol).compareTo(a.dibuat ?? nol));
          return ListView(
            children: [
              Lebar(
                child: urut.isEmpty
                    ? Kosong(
                        ikon: Icons.app_registration,
                        judul: 'Belum ada program',
                        pesan: 'Buat program bimbel atau seminar untuk membuka pendaftaran di portal.',
                        aksi: FilledButton(onPressed: () => _baru(context), child: const Text('Program baru')),
                      )
                    : Column(
                        children: [
                          for (final p in urut) Padding(padding: const EdgeInsets.only(bottom: 12), child: _KartuProgram(program: p)),
                          const SizedBox(height: 72),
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

String _rentangFase(List<Fase> fase) {
  if (fase.isEmpty) return 'Fase belum diatur';
  final a = fase.first.awal;
  final b = fase.last.akhir;
  if (a == null || b == null) return 'Fase belum diatur';
  return 'Fase ${formatTanggal(a)} sampai ${formatTanggal(b)}';
}

class _KartuProgram extends StatelessWidget {
  const _KartuProgram({required this.program});

  final ProgramBimbel program;

  Future<void> _salin(BuildContext context) async {
    final id = await dialogSalinProgram(context, program);
    if (id != null && id.isNotEmpty && context.mounted) {
      tampilkanPesan(context, 'Program disalin sebagai draf.');
      context.go('/admin/program/$id');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = program;
    final tema = Theme.of(context).textTheme;
    final h = p.penghitung;
    final ringkas = p.bimbel
        ? ['${p.kelas.length} kelas', '${p.mapel.length} mapel', '${p.fase.length} fase']
        : [if (p.waktuAcara.isNotEmpty) p.waktuAcara, if (p.tempat.isNotEmpty) p.tempat];
    final orang = p.bimbel ? '${h.peserta} pendaftar, ${h.tentor} tentor, ${h.fasilitator} fasilitator' : '${h.peserta} pendaftar';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/admin/program/${p.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 12),
                child: Icon(p.bimbel ? Icons.school_outlined : Icons.campaign_outlined, color: Warna.tinta),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(p.judul.isEmpty ? '(tanpa judul)' : p.judul, style: tema.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Label(p.jenis.label, warna: Warna.tintaTua),
                        LabelStatusProgram(p.status),
                        if (p.uji) const Label('Uji', warna: Warna.raguTeks),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (ringkas.isNotEmpty) Text(ringkas.join(' · ')),
                    Text(orang),
                    if (p.bimbel) Text(_rentangFase(p.fase)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Menu program ${p.judul}',
                onSelected: (v) {
                  if (v == 'buka') context.go('/admin/program/${p.id}');
                  if (v == 'salin') _salin(context);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'buka', child: Text('Buka')),
                  if (p.bimbel) const PopupMenuItem(value: 'salin', child: Text('Salin')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogProgramBaru extends ConsumerStatefulWidget {
  const _DialogProgramBaru();

  @override
  ConsumerState<_DialogProgramBaru> createState() => _DialogProgramBaruState();
}

class _DialogProgramBaruState extends ConsumerState<_DialogProgramBaru> {
  final _judul = TextEditingController();
  JenisProgram _jenis = JenisProgram.bimbel;
  bool _uji = false;
  bool _sibuk = false;
  String? _galat;

  @override
  void dispose() {
    _judul.dispose();
    super.dispose();
  }

  Future<void> _buat() async {
    final judul = _judul.text.trim();
    if (judul.isEmpty || judul.length > Kontrak.batasJudulProgramMaks) {
      setState(() => _galat = 'Judul harus 1 sampai ${Kontrak.batasJudulProgramMaks} karakter.');
      return;
    }
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      final hasil = await ref.read(fungsiBimbelProvider).simpanProgram(jenis: _jenis, perubahan: {'judul': judul, 'uji': _uji});
      if (mounted) Navigator.pop(context, hasil.programId);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sibuk = false;
          _galat = GalatBimbel.dari(e).pesan;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Program baru'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RadioGroup<JenisProgram>(
            groupValue: _jenis,
            onChanged: (v) => setState(() => _jenis = v ?? _jenis),
            child: Column(
              children: [
                RadioListTile<JenisProgram>(
                  value: JenisProgram.bimbel,
                  enabled: !_sibuk,
                  title: const Text('Bimbel'),
                  subtitle: const Text('Beberapa kelas, mapel, dan fase dengan presensi QR'),
                ),
                RadioListTile<JenisProgram>(
                  value: JenisProgram.seminar,
                  enabled: !_sibuk,
                  title: const Text('Seminar'),
                  subtitle: const Text('Satu acara dengan pendaftaran sederhana'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _judul,
            enabled: !_sibuk,
            autofocus: true,
            maxLength: Kontrak.batasJudulProgramMaks,
            decoration: InputDecoration(labelText: 'Judul', hintText: _jenis == JenisProgram.bimbel ? 'Bimbel Ayo Kuliah 2027' : 'Seminar Ayo Kuliah 2027'),
          ),
          CheckboxListTile(
            value: _uji,
            onChanged: _sibuk ? null : (v) => setState(() => _uji = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('Program uji coba (bisa dihapus bersih)'),
            subtitle: const Text('Pilihan ini tidak bisa diubah setelah program dibuat.'),
          ),
          if (_galat != null) ...[
            const SizedBox(height: 8),
            Text(_galat!, style: const TextStyle(color: Warna.salah, fontWeight: FontWeight.w600)),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _sibuk ? null : () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: _sibuk ? null : _buat, child: Text(_sibuk ? 'Membuat' : 'Buat')),
    ],
  );
}
