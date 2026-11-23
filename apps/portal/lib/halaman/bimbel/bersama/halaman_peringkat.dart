import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart';
import '../../../widget/bimbel/bersama/latar_program.dart';
import '../../../widget/bimbel/bersama/papan_peringkat.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart';
import '../../../util/waktu.dart';
import '../../../widget/umum.dart';

/// Peringkat (`/peringkat`): tab Semua dan satu tab per kelas program (satu kelas: tanpa tab), klasemen kelas, lencana
/// sendiri, dan penjelasan cara poin dihitung. Skor diambil SEKALI (bukan stream) dengan tombol Segarkan. Tentor, fasilitator,
/// dan admin melihat papan tanpa baris "kamu". Tanpa Scaffold sendiri: bilah atas dan menu disediakan `AnggotaShell`.
class HalamanPeringkat extends StatelessWidget {
  const HalamanPeringkat({super.key});

  @override
  Widget build(BuildContext context) => LatarProgram(pembangun: (context, tampil) => IsiPeringkat(key: ValueKey(tampil.programId), tampil: tampil));
}

/// Hasil pengambilan satu daftar skor.
class _Muatan {
  const _Muatan({this.memuat = false, this.galat, this.data, this.diperbarui});

  final bool memuat;
  final Object? galat;
  final List<Skor>? data;
  final DateTime? diperbarui;
}

/// Isi peringkat untuk satu program yang sudah dimuat.
class IsiPeringkat extends ConsumerStatefulWidget {
  const IsiPeringkat({super.key, required this.tampil});

  final TampilProgram tampil;

  @override
  ConsumerState<IsiPeringkat> createState() => _IsiPeringkatState();
}

class _IsiPeringkatState extends ConsumerState<IsiPeringkat> {
  // Kunci '' = Semua; selain itu id kelas.
  final Map<String, _Muatan> _muatan = {};
  int _tab = 0;
  bool _semuaTampil = false;

  @override
  void initState() {
    super.initState();
    // Setelah bingkai pertama: `_muat` memanggil setState.
    Future.microtask(() {
      if (mounted) _muat('');
    });
  }

  Future<void> _muat(String kunci) async {
    final pid = widget.tampil.programId;
    final sebelumnya = _muatan[kunci];
    setState(() => _muatan[kunci] = _Muatan(memuat: true, data: sebelumnya?.data, diperbarui: sebelumnya?.diperbarui));
    try {
      final data = await ref.read(repoBimbelProvider).ambilPeringkat(pid, kelas: kunci.isEmpty ? null : kunci);
      if (!mounted) return;
      setState(() => _muatan[kunci] = _Muatan(data: data, diperbarui: ref.read(jamServerProvider).sekarang()));
    } catch (e) {
      if (!mounted) return;
      setState(() => _muatan[kunci] = _Muatan(galat: e, data: sebelumnya?.data, diperbarui: sebelumnya?.diperbarui));
    }
  }

  void _pilihTab(int i) {
    final kelas = widget.tampil.program.kelas;
    final kunci = i == 0 || i > kelas.length ? '' : kelas[i - 1];
    setState(() {
      _tab = i;
      _semuaTampil = false;
    });
    if (!_muatan.containsKey(kunci)) _muat(kunci);
  }

  void _segarkan(String kunciTab) {
    _muat('');
    if (kunciTab.isNotEmpty) _muat(kunciTab);
  }

  @override
  Widget build(BuildContext context) {
    final tampil = widget.tampil;
    final program = tampil.program;
    final adaTab = program.kelas.length > 1;
    final tab = adaTab && _tab <= program.kelas.length ? _tab : 0;
    final kunciTab = tab == 0 ? '' : program.kelas[tab - 1];
    final muatan = _muatan[kunciTab] ?? const _Muatan(memuat: true);
    final semua = _muatan[''];
    final uidSaya = tampil.peserta && (kunciTab.isEmpty || kunciTab == tampil.kelas) ? tampil.uid : null;

    return ListView(
      children: [
        Lebar(
          maks: 960,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (adaTab) ...[_Klasemen(tampil: tampil, semua: semua, segarkan: () => _muat('')), const SizedBox(height: 16)],
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Expanded(child: JudulBagian('Peringkat', ikon: Icons.leaderboard_outlined)),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
                    onPressed: muatan.memuat ? null : () => _segarkan(kunciTab),
                    icon: muatan.memuat ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh),
                    label: const Text('Segarkan'),
                  ),
                ],
              ),
              if (muatan.diperbarui != null) ...[
                const SizedBox(height: 4),
                Text('Diperbarui pukul ${formatJam(muatan.diperbarui!)}', style: const TextStyle(color: Colors.black87)),
              ],
              const SizedBox(height: 8),
              if (adaTab)
                _TabKelas(
                  key: ValueKey(program.kelas.length),
                  label: ['Semua', for (final k in program.kelas) 'Kelas $k'],
                  awal: tab,
                  padaPilih: _pilihTab,
                ),
              const SizedBox(height: 12),
              _Papan(
                tampil: tampil,
                muatan: muatan,
                uidSaya: uidSaya,
                semuaTampil: _semuaTampil,
                padaToggle: () => setState(() => _semuaTampil = !_semuaTampil),
                ulangi: () => _muat(kunciTab),
              ),
              const SizedBox(height: 16),
              PanelLencana(tampil: tampil),
              if (tampil.peserta && tampil.kelas != null) const SizedBox(height: 16),
              PenjelasanPoin(program: program),
            ],
          ),
        ),
      ],
    );
  }
}

class _Papan extends StatelessWidget {
  const _Papan({required this.tampil, required this.muatan, required this.uidSaya, required this.semuaTampil, required this.padaToggle, required this.ulangi});

  final TampilProgram tampil;
  final _Muatan muatan;
  final String? uidSaya;
  final bool semuaTampil;
  final VoidCallback padaToggle;
  final VoidCallback ulangi;

  @override
  Widget build(BuildContext context) {
    final data = muatan.data;
    if (data == null) {
      if (muatan.galat != null) return PesanGalat(GalatBimbel.dari(muatan.galat!).pesan, ulangi: ulangi);
      return const Padding(padding: EdgeInsets.all(24), child: Memuat(pesan: 'Memuat peringkat'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (muatan.galat != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Gagal menyegarkan: ${GalatBimbel.dari(muatan.galat!).pesan} Yang tampil adalah data sebelumnya.', style: const TextStyle(color: Colors.black87)),
          ),
        PapanPeringkat(program: tampil.program, data: data, uidSaya: uidSaya, semuaTampil: semuaTampil, padaToggle: padaToggle),
      ],
    );
  }
}

class _Klasemen extends StatelessWidget {
  const _Klasemen({required this.tampil, required this.semua, required this.segarkan});

  final TampilProgram tampil;
  final _Muatan? semua;
  final VoidCallback segarkan;

  @override
  Widget build(BuildContext context) {
    final data = semua?.data;
    if (data != null) return KartuKlasemen(program: tampil.program, data: data, kelasSaya: tampil.kelas);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const JudulBagian('Klasemen kelas', ikon: Icons.emoji_events_outlined),
            const SizedBox(height: 8),
            if (semua?.galat != null)
              PesanGalat(GalatBimbel.dari(semua!.galat!).pesan, ulangi: segarkan)
            else
              const Padding(padding: EdgeInsets.all(16), child: Memuat(pesan: 'Memuat klasemen')),
          ],
        ),
      ),
    );
  }
}

/// Tab Semua dan kelas. Memiliki [TabController] sendiri; pilihan dilaporkan lewat [padaPilih].
class _TabKelas extends StatefulWidget {
  const _TabKelas({super.key, required this.label, required this.awal, required this.padaPilih});

  final List<String> label;
  final int awal;
  final ValueChanged<int> padaPilih;

  @override
  State<_TabKelas> createState() => _TabKelasState();
}

class _TabKelasState extends State<_TabKelas> with SingleTickerProviderStateMixin {
  late final TabController _c;

  @override
  void initState() {
    super.initState();
    _c = TabController(length: widget.label.length, vsync: this, initialIndex: widget.awal.clamp(0, widget.label.length - 1).toInt());
    _c.addListener(() {
      if (!_c.indexIsChanging) widget.padaPilih(_c.index);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TabBar(
    controller: _c,
    isScrollable: true,
    tabAlignment: TabAlignment.start,
    tabs: [for (final l in widget.label) Tab(text: l)],
  );
}
