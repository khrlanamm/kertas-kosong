import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart' show TampilNama;
import '../../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider, programBimbelProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart' show PesertaCari;
import '../../../tema.dart';
import '../../../util/bimbel/peringkat.dart' show labelKelas, labelNama;
import 'penyedia_fasilitator.dart';

/// Bentuk [kueri] yang cocok dengan nama tampil singkat: "Siti Aminah" menjadi "Siti A", awalan dari "Siti A.". Null bila [kueri]
/// hanya satu kata atau sudah sesingkat itu.
String? kueriNamaSingkat(String kueri) {
  final kata = kueri.trim().split(RegExp(r'\s+'));
  if (kata.length < 2) return null;
  final singkat = '${kata[0]} ${String.fromCharCode(kata[1].runes.first)}';
  return singkat == kata.join(' ') ? null : singkat;
}

/// Dialog tambah hadir manual: cari peserta program menurut awalan nama tampil (paling sedikit 2 karakter), lalu catat
/// hadir. Dialog tetap terbuka supaya beberapa peserta bisa ditambahkan berturut-turut.
///
/// Server hanya mencocokkan nama tampil, supaya nama lengkap tidak bocor lewat pencarian. Fasilitator sering mengetik nama lengkap
/// dari daftar kertas, jadi kueri yang kosong hasilnya dicari sekali lagi menurut [kueriNamaSingkat].
class DialogTambahHadir extends ConsumerStatefulWidget {
  const DialogTambahHadir({super.key, required this.programId, required this.pertemuanId});

  final String programId;
  final String pertemuanId;

  @override
  ConsumerState<DialogTambahHadir> createState() => _DialogTambahHadirState();
}

class _DialogTambahHadirState extends ConsumerState<DialogTambahHadir> {
  /// Mereka juga tidak bisa dicatat hadir, dan justru merekalah yang ditolak saat memindai lalu minta dicatat manual.
  static const String _tidakMuncul = 'Peserta yang belum diterima atau belum berkelas tidak muncul di sini.';

  final TextEditingController _kueri = TextEditingController();
  List<PesertaCari>? _hasil;

  /// Nama singkat yang menghasilkan [_hasil]; null bila hasilnya langsung dari kueri yang diketik.
  String? _kueriSingkat;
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
      final fungsi = ref.read(fungsiBimbelProvider);
      final langsung = await fungsi.cariPeserta(widget.programId, kueri);
      if (!mounted) return;
      final singkat = langsung.isEmpty ? kueriNamaSingkat(kueri) : null;
      final hasil = singkat == null ? langsung : await fungsi.cariPeserta(widget.programId, singkat);
      if (!mounted) return;
      setState(() {
        _hasil = hasil;
        _kueriSingkat = hasil.isEmpty ? null : singkat;
      });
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
    final namaLengkap = ref.watch(programBimbelProvider(widget.programId)).value?.tampilNama == TampilNama.lengkap;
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
              decoration: const InputDecoration(
                labelText: 'Nama peserta',
                helperText: 'Ketik nama depan. Bila banyak yang sama, tambahkan huruf pertama nama kedua, misalnya Siti A.',
                helperMaxLines: 6,
              ),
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
              const Text('Tidak ada peserta dengan nama itu. Periksa ejaan nama depannya. $_tidakMuncul')
            else if (hasil != null) ...[
              if (_kueriSingkat case final singkat?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    namaLengkap
                        ? 'Menampilkan hasil untuk "$singkat".'
                        : 'Portal memakai nama singkat, jadi yang tampil cocok dengan "$singkat" dan bisa orang lain. '
                              'Cocokkan kelasnya sebelum mencatat hadir. $_tidakMuncul',
                  ),
                ),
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
              // Server memotong hasilnya tanpa kabar, jadi orang yang dicari bisa ada di luar daftar ini.
              if (hasil.length >= Kontrak.batasCariPesertaHasilMaks)
                Text(
                  'Menampilkan ${Kontrak.batasCariPesertaHasilMaks} nama pertama. Tambahkan huruf pertama nama kedua, misalnya Siti A.',
                  style: tema.textTheme.bodySmall,
                ),
            ],
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup'))],
    );
  }
}
