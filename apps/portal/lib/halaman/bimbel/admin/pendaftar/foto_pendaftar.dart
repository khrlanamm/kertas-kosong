import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';

/// Foto formal pendaftar. Dimuat hanya saat admin menekan tombolnya (lewat `ambilFoto`), disimpan di keadaan widget ini
/// saja (bukan di cache global), dan hilang saat panel ditutup.
class FotoPendaftar extends ConsumerStatefulWidget {
  const FotoPendaftar({super.key, required this.programId, required this.uid, required this.nama, required this.adaFoto});

  final String programId;
  final String uid;
  final String nama;

  /// Dokumen pendaftar punya `fotoPath`.
  final bool adaFoto;

  @override
  ConsumerState<FotoPendaftar> createState() => _FotoPendaftarState();
}

class _FotoPendaftarState extends ConsumerState<FotoPendaftar> {
  Uint8List? _bytes;
  bool _memuat = false;
  String? _galat;

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final foto = await ref.read(fungsiBimbelProvider).ambilFoto(widget.programId, uid: widget.uid);
      if (!mounted) return;
      final bytes = foto.bytes;
      setState(() {
        _memuat = false;
        _bytes = bytes;
        if (bytes == null) _galat = 'Foto tidak bisa ditampilkan. Coba lagi.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = GalatBimbel.dari(e).pesan;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.adaFoto) {
      return const Text('Pendaftar ini tidak mengunggah foto.');
    }
    final bytes = _bytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (bytes != null)
          Semantics(
            image: true,
            label: 'Foto formal ${widget.nama}',
            child: ClipRRect(
              borderRadius: Sudut.rSedang,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280, maxWidth: 220),
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  errorBuilder: (context, galat, jejak) => const Padding(
                    padding: EdgeInsets.all(Jarak.s3),
                    child: Text('Foto rusak dan tidak bisa ditampilkan.', style: TextStyle(color: Warna.salah)),
                  ),
                ),
              ),
            ),
          )
        else if (_memuat)
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: Jarak.s3),
              Flexible(child: Text('Memuat foto')),
            ],
          )
        else ...[
          if (_galat != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Jarak.s2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, size: 18, color: Warna.salah),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_galat!, style: const TextStyle(color: Warna.salah))),
                ],
              ),
            ),
          OutlinedButton.icon(
            onPressed: _muat,
            icon: const Icon(Icons.photo_outlined),
            label: Text(_galat == null ? 'Tampilkan foto' : 'Coba lagi'),
          ),
        ],
      ],
    );
  }
}
