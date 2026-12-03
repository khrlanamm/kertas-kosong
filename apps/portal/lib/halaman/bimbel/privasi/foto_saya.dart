import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../widget/spanduk.dart';

/// Foto formal milik akun ini. Foto hanya terbaca lewat server (`ambilFoto`), jadi ia diminta saat tombol ditekan, ditampilkan
/// dari memori, dan tidak disimpan di mana pun. [ada] false berarti pendaftaran tidak punya foto.
class FotoSaya extends ConsumerStatefulWidget {
  const FotoSaya({super.key, required this.programId, required this.ada});

  final String programId;
  final bool ada;

  @override
  ConsumerState<FotoSaya> createState() => _FotoSayaState();
}

class _FotoSayaState extends ConsumerState<FotoSaya> {
  bool _memuat = false;
  Uint8List? _bytes;
  String? _galat;

  Future<void> _tampilkan() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final foto = await ref.read(fungsiBimbelProvider).ambilFoto(widget.programId);
      final bytes = foto.bytes;
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _galat = bytes == null ? 'Foto tidak bisa ditampilkan.' : null;
      });
    } catch (e) {
      if (mounted) setState(() => _galat = GalatBimbel.dari(e).pesan);
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.ada) return const Text('Tidak ada foto formal yang tersimpan untuk pendaftaranmu.');
    final bytes = _bytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Foto formal hanya bisa dilihat olehmu dan panitia. Foto ditampilkan dari server dan tidak disimpan di perangkat.'),
        const SizedBox(height: Jarak.s3),
        if (bytes != null) ...[
          Center(
            child: ClipRRect(
              borderRadius: Sudut.rSedang,
              child: Image.memory(
                bytes,
                width: 220,
                fit: BoxFit.contain,
                semanticLabel: 'Foto formal milikmu',
                errorBuilder: (context, error, stack) => const Padding(padding: EdgeInsets.all(Jarak.s4), child: Text('Foto tidak bisa ditampilkan.')),
              ),
            ),
          ),
          const SizedBox(height: Jarak.s3),
          OutlinedButton.icon(
            onPressed: () => setState(() => _bytes = null),
            icon: const Icon(Icons.visibility_off_outlined),
            label: const Text('Sembunyikan foto'),
          ),
        ] else
          OutlinedButton.icon(
            onPressed: _memuat ? null : _tampilkan,
            icon: _memuat ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.photo_outlined),
            label: Text(_memuat ? 'Memuat foto...' : 'Tampilkan foto saya'),
          ),
        if (_galat != null) ...[
          const SizedBox(height: Jarak.s2),
          Spanduk(nada: Nada.bahaya, umumkan: true, pesan: _galat),
        ],
      ],
    );
  }
}
