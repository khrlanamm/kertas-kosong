import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../../data/model.dart' show Ujian;
import '../../../data/providers.dart' show semuaUjianProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart';
import '../../../tema.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'tampilan_bank.dart';

/// Banyak butir paling banyak dalam satu panggilan `salinKeTryout` (kontrak bagian 8.8).
const int salinMaksButir = 100;

/// Dialog "Salin ke tryout": pilih tryout dan subtes, panggil `salinKeTryout`, lalu tampilkan hasilnya (jumlah disalin dan
/// butir yang dilewati beserta alasannya). Mengembalikan hasil bila salinan dijalankan, null bila dibatalkan.
Future<HasilSalinKeTryout?> bukaDialogSalin(BuildContext context, List<SoalBank> butir) =>
    showDialog<HasilSalinKeTryout>(context: context, barrierDismissible: false, builder: (_) => _DialogSalin(butir: butir));

class _DialogSalin extends ConsumerStatefulWidget {
  const _DialogSalin({required this.butir});

  final List<SoalBank> butir;

  @override
  ConsumerState<_DialogSalin> createState() => _DialogSalinState();
}

class _DialogSalinState extends ConsumerState<_DialogSalin> {
  String? _ujianId;
  String? _subtesId;
  bool _sibuk = false;
  String? _galat;
  HasilSalinKeTryout? _hasil;
  String _judulTujuan = '';

  Future<void> _salin(List<Ujian> ujian) async {
    final u = ujian.where((x) => x.id == _ujianId).firstOrNull;
    final subtes = _subtesId;
    if (u == null || subtes == null) return;
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      final hasil = await ref.read(fungsiBimbelProvider).salinKeTryout(ujianId: u.id, subtesId: subtes, soalIds: [for (final b in widget.butir) b.id]);
      if (!mounted) return;
      setState(() {
        _hasil = hasil;
        _judulTujuan = u.judul;
        _sibuk = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galat = GalatBimbel.dari(e).pesan;
        _sibuk = false;
      });
    }
  }

  String _potongan(String id) {
    final b = widget.butir.where((x) => x.id == id).firstOrNull;
    return b == null ? id : potonganSoal(b.soal.teks, maks: 80);
  }

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    if (hasil != null) return _tampilHasil(context, hasil);

    final ujian = ref.watch(semuaUjianProvider);
    final terlaluBanyak = widget.butir.length > salinMaksButir;
    final daftar = ujian.value ?? const <Ujian>[];
    final tujuan = daftar.where((x) => x.id == _ujianId).firstOrNull;

    return AlertDialog(
      title: const Text('Salin ke tryout'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${widget.butir.length} soal disetujui akan disalin.'),
              if (terlaluBanyak) ...[
                const SizedBox(height: Jarak.s2),
                const Spanduk(nada: Nada.bahaya, pesan: 'Paling banyak $salinMaksButir soal sekali salin. Kurangi pilihanmu.'),
              ],
              const SizedBox(height: Jarak.s4),
              ujian.when(
                loading: () => const Padding(padding: EdgeInsets.all(Jarak.s4), child: Memuat(pesan: 'Memuat daftar tryout')),
                error: (e, _) => PesanGalat('Daftar tryout gagal dimuat.', ulangi: () => ref.invalidate(semuaUjianProvider)),
                data: (u) => u.isEmpty
                    ? const Text('Belum ada tryout. Buat tryout dulu di menu Tryout.')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<String>(
                            style: Theme.of(context).textTheme.bodyLarge,
                            initialValue: _ujianId,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Tryout tujuan'),
                            items: [
                              for (final x in u)
                                DropdownMenuItem(
                                  value: x.id,
                                  child: Text(x.judul, overflow: TextOverflow.ellipsis),
                                ),
                            ],
                            onChanged: _sibuk
                                ? null
                                : (v) => setState(() {
                                    _ujianId = v;
                                    _subtesId = null;
                                  }),
                          ),
                          const SizedBox(height: Jarak.s3),
                          DropdownButtonFormField<String>(
                            style: Theme.of(context).textTheme.bodyLarge,
                            key: ValueKey('subtes-$_ujianId'),
                            initialValue: _subtesId,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Subtes tujuan'),
                            items: [
                              for (final s in tujuan?.subtes ?? const [])
                                DropdownMenuItem(
                                  value: s.id,
                                  child: Text(s.label, overflow: TextOverflow.ellipsis),
                                ),
                            ],
                            onChanged: _sibuk || tujuan == null ? null : (v) => setState(() => _subtesId = v),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: Jarak.s4),
              const _Peringatan(
                'Gambar di soal disalin otomatis oleh server. Soal yang gambarnya gagal disalin dilewati, '
                'dan gambarnya harus diunggah ulang di editor tryout. Soal yang sudah ada di tryout tujuan juga dilewati.',
              ),
              if (_galat != null) ...[
                const SizedBox(height: Jarak.s3),
                Spanduk(nada: Nada.bahaya, pesan: _galat!, umumkan: true),
              ],
              if (_sibuk) ...[const SizedBox(height: Jarak.s3), const LinearProgressIndicator()],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _sibuk ? null : () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: _sibuk || terlaluBanyak || widget.butir.isEmpty || _ujianId == null || _subtesId == null ? null : () => _salin(daftar),
          child: const Text('Salin ke tryout'),
        ),
      ],
    );
  }

  Widget _tampilHasil(BuildContext context, HasilSalinKeTryout hasil) {
    final tema = Theme.of(context);
    return AlertDialog(
      title: const Text('Hasil salin'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(hasil.disalin > 0 ? Icons.check_circle_outline : Icons.info_outline, color: hasil.disalin > 0 ? Nada.sukses.ikon : Nada.info.ikon, semanticLabel: 'Hasil'),
                  const SizedBox(width: Jarak.s2),
                  Expanded(child: Text('${hasil.disalin} soal disalin ke $_judulTujuan.', style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
                ],
              ),
              if (hasil.dilewati.isNotEmpty) ...[
                const SizedBox(height: Jarak.s4),
                Text('${hasil.dilewati.length} soal dilewati', style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: Nada.peringatan.teks)),
                const SizedBox(height: Jarak.s2),
                for (final d in hasil.dilewati)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Jarak.s3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_potongan(d.id), style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                        Text(d.alasan.isEmpty ? 'Tidak ada alasan dari server.' : d.alasan, style: tema.textTheme.bodySmall),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context, hasil), child: const Text('Selesai'))],
    );
  }
}

/// Peringatan tentang gambar dan soal yang dilewati saat menyalin.
class _Peringatan extends StatelessWidget {
  const _Peringatan(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Spanduk(nada: Nada.peringatan, labelIkon: 'Peringatan', pesan: teks);
}
