import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart' show PesertaCari;
import '../../../tema.dart';
import '../../../util/bimbel/peringkat.dart' show labelKelas, labelNama;
import 'penyedia_fasilitator.dart';

/// Dialog tambah hadir manual: cari peserta program menurut awalan nama tampil (paling sedikit 2 karakter), lalu catat
/// hadir. Dialog tetap terbuka supaya beberapa peserta bisa ditambahkan berturut-turut.
class DialogTambahHadir extends ConsumerStatefulWidget {
  const DialogTambahHadir({super.key, required this.programId, required this.pertemuanId});

  final String programId;
  final String pertemuanId;

  @override
  ConsumerState<DialogTambahHadir> createState() => _DialogTambahHadirState();
}

class _DialogTambahHadirState extends ConsumerState<DialogTambahHadir> {
  final TextEditingController _kueri = TextEditingController();
  List<PesertaCari>? _hasil;
  bool _mencari = false;
  String? _uidDitambah;
  String? _galat;
  String? _kabar;

  @override
  void dispose() {
    _kueri.dispose();
    super.dispose();
  }

  Future<void> _cari() async {
    final kueri = _kueri.text.trim();
    if (kueri.length < Kontrak.batasCariPesertaKueriMin) {
      setState(() => _galat = 'Ketik paling sedikit ${Kontrak.batasCariPesertaKueriMin} huruf nama.');
      return;
    }
    setState(() {
      _mencari = true;
      _galat = null;
      _kabar = null;
    });
    try {
      final hasil = await ref.read(fungsiBimbelProvider).cariPeserta(widget.programId, kueri);
      if (!mounted) return;
      setState(() => _hasil = hasil);
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() => _galat = e.pesan);
    } finally {
      if (mounted) setState(() => _mencari = false);
    }
  }

  Future<void> _tambah(PesertaCari p) async {
    setState(() {
      _uidDitambah = p.uid;
      _galat = null;
      _kabar = null;
    });
    final nama = labelNama(p.nama);
    try {
      final hasil = await ref.read(fungsiBimbelProvider).absenManual(widget.programId, widget.pertemuanId, p.uid);
      if (!mounted) return;
      setState(() => _kabar = hasil.sudahAbsen ? '$nama sudah tercatat hadir.' : 'Hadir dicatat untuk $nama (+${hasil.poin} poin).');
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() => _galat = e.pesan);
    } finally {
      if (mounted) setState(() => _uidDitambah = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final sudahHadir = {for (final a in ref.watch(absenPertemuanProvider((programId: widget.programId, pertemuanId: widget.pertemuanId))).value ?? const []) a.uid};
    final sibuk = _mencari || _uidDitambah != null;
    final hasil = _hasil;
    return AlertDialog(
      title: const Text('Tambah hadir manual'),
      scrollable: true,
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Cari peserta program ini dengan mengetik awal namanya. Gunakan hanya bila peserta tidak bisa memindai kode.'),
            const SizedBox(height: Jarak.s3),
            TextField(
              controller: _kueri,
              enabled: !sibuk,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(labelText: 'Nama peserta'),
              onSubmitted: (_) => _cari(),
            ),
            const SizedBox(height: Jarak.s2),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: sibuk ? null : _cari,
                icon: _mencari ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.search),
                label: const Text('Cari'),
              ),
            ),
            if (_galat != null) ...[
              const SizedBox(height: Jarak.s2),
              Semantics(
                liveRegion: true,
                child: Text(_galat!, style: tema.textTheme.bodyMedium?.copyWith(color: Nada.bahaya.teks, fontWeight: FontWeight.w600)),
              ),
            ],
            if (_kabar != null) ...[
              const SizedBox(height: Jarak.s2),
              Semantics(
                liveRegion: true,
                child: Text(_kabar!, style: tema.textTheme.bodyMedium?.copyWith(color: Nada.sukses.teks, fontWeight: FontWeight.w600)),
              ),
            ],
            const SizedBox(height: Jarak.s2),
            if (hasil != null && hasil.isEmpty)
              const Text('Tidak ada peserta dengan nama itu. Coba awal nama yang lain.')
            else if (hasil != null)
              for (final p in hasil)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(labelNama(p.nama), style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text(p.kelas == null ? 'Belum berkelas' : 'Kelas ${labelKelas(p.kelas!)}', style: tema.textTheme.bodySmall),
                      const SizedBox(height: Jarak.s1),
                      if (sudahHadir.contains(p.uid))
                        Text('Sudah hadir', style: TextStyle(color: Nada.sukses.teks, fontWeight: FontWeight.w600))
                      else if (_uidDitambah == p.uid)
                        const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                      else
                        OutlinedButton(onPressed: sibuk ? null : () => _tambah(p), child: Text('Catat hadir ${labelNama(p.nama)}')),
                    ],
                  ),
                ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup'))],
    );
  }
}
