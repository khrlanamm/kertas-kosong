import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../widget/umum.dart';
import '../kabar/hasil_kabar.dart' show pengunduhByteProvider;

/// Nama berkas unduhan foto pendaftar: `foto-<nama>.<ekstensi>` (huruf dan angka saja, selain itu tanda hubung; paling
/// panjang 60 karakter nama). Ekstensi mengikuti [tipe]; tipe tak dikenal menjadi `.jpg` (portal selalu mengirim JPEG).
String namaBerkasFotoPendaftar(String nama, String tipe) {
  var aman = nama.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  if (aman.length > 60) aman = aman.substring(0, 60).replaceAll(RegExp(r'-+$'), '');
  final ekstensi = switch (tipe) {
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => 'jpg',
  };
  return 'foto-${aman.isEmpty ? 'pendaftar' : aman}.$ekstensi';
}

/// Foto di pendaftaran. Dimuat hanya saat admin menekan tombolnya (lewat `ambilFoto`), disimpan di keadaan widget ini saja
/// (bukan di cache global), dan hilang saat panel ditutup. Setelah tampil, admin bisa mengunduhnya (mis. untuk postingan).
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
  String _tipe = '';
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
        _tipe = foto.tipe;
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

  Future<void> _unduh(Uint8List bytes) async {
    try {
      await ref.read(pengunduhByteProvider)(namaBerkasFotoPendaftar(widget.nama, _tipe), bytes, mime: _tipe.isEmpty ? 'image/jpeg' : _tipe);
    } on UnsupportedError {
      if (mounted) tampilkanPesan(context, 'Unduh berkas hanya tersedia di versi web.', galat: true);
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'Foto belum bisa diunduh. Coba lagi.', galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.adaFoto) return const Text('Pendaftaran ini tidak punya foto.');
    final bytes = _bytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (bytes != null) ...[
          Semantics(
            image: true,
            label: 'Foto ${widget.nama}',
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
          ),
          const SizedBox(height: Jarak.s2),
          OutlinedButton.icon(
            key: ValueKey('unduh-foto-${widget.uid}'),
            onPressed: () => _unduh(bytes),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Unduh foto'),
          ),
        ] else if (_memuat)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: Jarak.s3),
              const Flexible(child: Text('Memuat foto')),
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
