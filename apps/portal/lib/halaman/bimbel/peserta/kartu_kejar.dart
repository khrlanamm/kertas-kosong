import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show abstrakSayaProvider, sekarangMenitProvider;
import '../../../widget/kartu_bagian.dart';
import 'logika_peserta.dart';
import 'provider_peserta.dart';
import 'widget_peserta.dart';

/// Jumlah kelas yang disebut sebelum "Tampilkan semua" ditekan. Sisanya tidak dititipkan ke Jadwal: di sana kelas yang terlewat tidak
/// ditandai dan batas kirimnya tidak disebut.
const int _maksKejar = 3;

/// Kelas yang poinnya masih bisa dikejar dengan abstrak: abstrak yang ditolak dan kelas terlewat yang rekamannya sudah ada
/// ([kelasBisaDikejar]). Portal tidak mengirim pemberitahuan untuk hasil tinjauan abstrak, jadi beranda satu-satunya tempat peserta
/// tahu sebelum batasnya lewat. Tidak tampil bila tidak ada yang bisa dikejar, selama memuat, atau saat gagal dimuat.
class KartuKejar extends ConsumerStatefulWidget {
  const KartuKejar({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  ConsumerState<KartuKejar> createState() => _KartuKejarState();
}

class _KartuKejarState extends ConsumerState<KartuKejar> {
  bool _semua = false;

  @override
  Widget build(BuildContext context) {
    final konteks = widget.konteks;
    final program = widget.program;
    final uid = konteks.keanggotaan.uid;
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId)).value;
    final absen = ref.watch(absenSayaProvider((programId: konteks.programId, uid: uid))).value;
    final abstrak = ref.watch(abstrakSayaProvider((pid: konteks.programId, uid: uid))).value;
    if (pertemuan == null || absen == null || abstrak == null) return const SizedBox.shrink();
    final daftar = kelasBisaDikejar(
      program: program,
      kelas: konteks.kelas,
      pertemuan: pertemuan,
      absen: absen,
      abstrak: abstrak,
      sekarang: ref.watch(sekarangMenitProvider),
    );
    if (daftar.isEmpty) return const SizedBox.shrink();
    return KartuBagian(
      judul: 'Kelas yang bisa kamu kejar',
      ikon: Icons.history_edu_outlined,
      jarakBawah: Jarak.s4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, k) in (_semua ? daftar : daftar.take(_maksKejar)).indexed) ...[
            if (i > 0) const Divider(height: Jarak.s2),
            _BarisKejar(programId: konteks.programId, program: program, kelas: k),
          ],
          if (daftar.length > _maksKejar)
            TextButton(
              style: gayaTombolTeks,
              onPressed: () => setState(() => _semua = !_semua),
              child: Text(_semua ? 'Tampilkan lebih sedikit' : 'Tampilkan semua (${daftar.length})'),
            ),
        ],
      ),
    );
  }
}

class _BarisKejar extends StatelessWidget {
  const _BarisKejar({required this.programId, required this.program, required this.kelas});

  final String programId;
  final ProgramBimbel program;
  final KelasKejar kelas;

  @override
  Widget build(BuildContext context) {
    final p = kelas.pertemuan;
    final tema = Theme.of(context).textTheme;
    final namaFase = program.faseNomor(p.fase)?.nama.trim() ?? '';
    final batas = formatTanggalSingkat(kelas.batas);
    return MergeSemantics(
      child: Semantics(
        container: true,
        button: true,
        child: InkWell(
          borderRadius: Sudut.rKecil,
          onTap: () => context.push(Rute.pertemuan(programId, p.id)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${program.namaMapel(p.mapel)}, ${namaFase.isEmpty ? 'Fase ${p.fase}' : namaFase}', style: tema.titleSmall),
                        const SizedBox(height: 2),
                        Text(switch (kelas.sebab) {
                          SebabKejar.ditolak => 'Abstrakmu perlu diperbaiki. Kirim ulang sebelum $batas.',
                          SebabKejar.terlewat => 'Tonton rekamannya, lalu kirim abstrak sebelum $batas.',
                        }, style: tema.bodySmall),
                      ],
                    ),
                  ),
                  const ExcludeSemantics(child: Icon(Icons.chevron_right, color: Warna.teksRedup)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
