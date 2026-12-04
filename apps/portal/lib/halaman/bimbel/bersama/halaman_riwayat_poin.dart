import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/riwayat_poin.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show sasaranSentuh;
import '../../../widget/bimbel/bersama/latar_program.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart';
import '../../../widget/bimbel/bersama/riwayat_poin.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/umum.dart';

/// Riwayat poin (`/peringkat/riwayat`): total, ringkasan per sumber dan per mapel, lalu semua catatan poin milik sendiri
/// dengan saringan jenis. Hanya untuk peserta diterima; peran lain melihat penjelasan singkat. Tanpa Scaffold sendiri:
/// bilah atas dan menu disediakan `AnggotaShell`.
class HalamanRiwayatPoin extends StatelessWidget {
  const HalamanRiwayatPoin({super.key});

  @override
  Widget build(BuildContext context) => LatarProgram(pembangun: (context, tampil) => IsiRiwayatPoin(key: ValueKey(tampil.programId), tampil: tampil));
}

/// Jumlah catatan yang tampil sebelum tombol "Tampilkan lebih banyak".
const int _per = 30;

class IsiRiwayatPoin extends ConsumerStatefulWidget {
  const IsiRiwayatPoin({super.key, required this.tampil});

  final TampilProgram tampil;

  @override
  ConsumerState<IsiRiwayatPoin> createState() => _IsiRiwayatPoinState();
}

class _IsiRiwayatPoinState extends ConsumerState<IsiRiwayatPoin> {
  /// Null = semua jenis.
  JenisPoin? _jenis;
  int _tampil = _per;

  Widget _bungkus(List<Widget> isi) => ListView(
    children: [
      Lebar(
        maks: 960,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...isi, const SizedBox(height: Jarak.s6)]),
      ),
    ],
  );

  Widget _kembali() => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      style: TextButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
      onPressed: () => context.go(Rute.peringkat),
      icon: const Icon(Icons.arrow_back),
      label: const Text('Peringkat'),
    ),
  );

  Widget _saringan(List<EntriPoin> semua) => Wrap(
    spacing: Jarak.s2,
    runSpacing: Jarak.s1,
    children: [
      ChoiceChip(
        label: Text('Semua (${semua.length})'),
        selected: _jenis == null,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        onSelected: (_) => setState(() {
          _jenis = null;
          _tampil = _per;
        }),
      ),
      for (final j in JenisPoin.values)
        ChoiceChip(
          label: Text('${j.label} (${semua.where((e) => e.jenis == j).length})'),
          selected: _jenis == j,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onSelected: (_) => setState(() {
            _jenis = j;
            _tampil = _per;
          }),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final tampil = widget.tampil;
    final program = tampil.program;
    if (!tampil.peserta) {
      return _bungkus([
        _kembali(),
        const KepalaHalaman(judul: 'Riwayat poin'),
        const Kosong(
          ikon: Icons.history_toggle_off,
          judul: 'Riwayat poin hanya untuk peserta',
          pesan: 'Poin dikumpulkan peserta yang diterima di program ini dari kehadiran, abstrak, hadiah, dan koreksi.',
        ),
      ]);
    }
    final kunci = (pid: tampil.programId, uid: tampil.uid);
    final riwayat = ref.watch(riwayatPoinSayaProvider(kunci));
    final kepala = [
      _kembali(),
      KepalaHalaman(
        judul: 'Riwayat poin',
        keterangan: 'Asal setiap poinmu di ${program.judul}: kelas yang dihadiri, abstrak, hadiah, dan koreksi panitia.',
        jarakBawah: Jarak.s4,
      ),
    ];
    if (riwayat.hasError) {
      return _bungkus([...kepala, PesanGalat(GalatBimbel.dari(riwayat.error!).pesan, ulangi: () => segarkanRiwayatPoin(ref, kunci))]);
    }
    final semua = riwayat.value;
    if (semua == null) return _bungkus([...kepala, const Padding(padding: EdgeInsets.all(Jarak.s6), child: Memuat(pesan: 'Memuat riwayat poin'))]);
    if (semua.isEmpty) {
      return _bungkus([
        ...kepala,
        const Kosong(
          ikon: Icons.history_toggle_off,
          judul: 'Belum ada poin',
          pesan: 'Poin dari kehadiran, abstrak, hadiah, dan koreksi panitia akan tercatat di sini.',
        ),
      ]);
    }
    final mapel = ringkasMapel(semua);
    final saring = _jenis == null ? semua : semua.where((e) => e.jenis == _jenis).toList();
    final daftar = saring.take(_tampil).toList();
    return _bungkus([
      ...kepala,
      KartuBagian(judul: 'Ringkasan', ikon: Icons.summarize_outlined, child: RingkasanSumberPoin(ringkasan: ringkasSumber(semua))),
      const SizedBox(height: Jarak.s4),
      if (mapel.isNotEmpty) ...[
        KartuBagian(
          judul: 'Per mapel',
          ikon: Icons.menu_book_outlined,
          keterangan: 'Poin kehadiran (dasar dan bonus) dan abstrak menurut mapel kelasnya.',
          child: RingkasanMapelPoin(program: program, daftar: mapel),
        ),
        const SizedBox(height: Jarak.s4),
      ],
      KartuBagian(
        judul: 'Semua catatan poin',
        ikon: Icons.history,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _saringan(semua),
            const SizedBox(height: Jarak.s2),
            if (daftar.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: Jarak.s3), child: Text('Belum ada catatan ${_jenis!.label.toLowerCase()}.'))
            else
              for (final e in daftar) BarisEntriPoin(entri: e, program: program),
            if (saring.length > daftar.length)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
                  onPressed: () => setState(() => _tampil += _per),
                  child: Text('Tampilkan lebih banyak (${saring.length - daftar.length} lagi)'),
                ),
              ),
          ],
        ),
      ),
    ]);
  }
}
