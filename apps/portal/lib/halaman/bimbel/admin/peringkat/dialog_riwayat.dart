import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_presensi.dart' show Skor;
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart' show uidAktifProvider;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/riwayat_poin.dart';
import '../../../../widget/bimbel/bersama/riwayat_poin.dart';
import '../../../../widget/umum.dart';
import '../pendaftar/providers_pendaftar.dart' show profilTerbaruPendaftarProvider;
import '../pendaftar/saring.dart' show IdentitasPeserta;
import 'susunan_peringkat.dart' show keteranganPeserta, namaPeserta;

/// Riwayat poin satu peserta untuk admin (A-216): isinya sama dengan halaman Riwayat poin milik peserta itu, ditambah siapa yang
/// memberi koreksi dan hadiah, supaya pertanyaan "poinku kok turun" bisa dijawab dari portal.
Future<void> tampilkanDialogRiwayat(BuildContext context, {required ProgramBimbel program, required Skor skor, IdentitasPeserta? identitas}) =>
    showDialog<void>(context: context, builder: (_) => _DialogRiwayat(program: program, skor: skor, identitas: identitas));

class _DialogRiwayat extends ConsumerStatefulWidget {
  const _DialogRiwayat({required this.program, required this.skor, required this.identitas});

  final ProgramBimbel program;
  final Skor skor;
  final IdentitasPeserta? identitas;

  @override
  ConsumerState<_DialogRiwayat> createState() => _DialogRiwayatState();
}

class _DialogRiwayatState extends ConsumerState<_DialogRiwayat> {
  static const int _per = 30;

  int _tampil = _per;

  ({String pid, String uid}) get _kunci => (pid: widget.program.id, uid: widget.skor.uid);

  /// "Oleh kamu" atau "Oleh Rina Panitia". Null untuk catatan tanpa pemberi (kehadiran dan abstrak).
  String? _oleh(EntriPoin e) {
    final uid = e.olehUid;
    if (uid == null) return null;
    if (uid == ref.watch(uidAktifProvider)) return 'Oleh kamu';
    final nama = ref.watch(profilTerbaruPendaftarProvider(uid)).value?.nama.trim() ?? '';
    return 'Oleh ${nama.isEmpty ? 'admin lain' : nama}';
  }

  Widget _isi() {
    final riwayat = ref.watch(riwayatPoinSayaProvider(_kunci));
    if (riwayat.hasError) return PesanGalat(GalatBimbel.dari(riwayat.error!).pesan, ulangi: () => segarkanRiwayatPoin(ref, _kunci));
    final semua = riwayat.value;
    if (semua == null) return const Memuat(pesan: 'Memuat riwayat poin');
    final ringkasan = ringkasSumber(semua);
    // Skor peserta data contoh ditulis tanpa dokumen absen dan abstrak (kontrak 8.3), jadi jumlah catatannya bukan poin di papan.
    final poinTanpaCatatan = widget.skor.uji && ringkasan.total != widget.skor.poin;
    if (semua.isEmpty && !poinTanpaCatatan) return const Text('Belum ada poin yang tercatat.');
    final sisa = semua.length - _tampil;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (poinTanpaCatatan)
          const Text('Poin awal data contoh tidak punya catatan. Yang tampil di sini hanya yang ditambahkan sesudahnya.')
        else
          RingkasanSumberPoin(ringkasan: ringkasan),
        if (semua.isNotEmpty) const Divider(height: Jarak.s6),
        for (final e in semua.take(_tampil)) BarisEntriPoin(entri: e, program: widget.program, oleh: _oleh(e)),
        if (sisa > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => setState(() => _tampil += _per), child: Text('Tampilkan lebih banyak ($sisa lagi)')),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    constraints: batasDialog,
    scrollable: true,
    title: Text('Riwayat poin ${namaPeserta(widget.skor, widget.identitas)}'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(keteranganPeserta(widget.skor, widget.identitas), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: Jarak.s3),
        _isi(),
      ],
    ),
    // Fokus awal supaya Escape langsung sampai ke dialog.
    actions: [TextButton(autofocus: true, onPressed: () => Navigator.pop(context), child: const Text('Tutup'))],
  );
}
