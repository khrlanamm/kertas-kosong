import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart' show JenisFoto, PlatformSosmed;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../widget/spanduk.dart';

/// Foto formal milik akun ini, atau tangkapan layar bukti media sosial bila [bukti] diisi (A-126). Gambar hanya terbaca lewat
/// server (`ambilFoto`), jadi ia diminta saat tombol ditekan, ditampilkan dari memori, dan tidak disimpan di mana pun. [ada]
/// false berarti pendaftaran tidak punya gambar itu.
class FotoSaya extends ConsumerStatefulWidget {
  const FotoSaya({super.key, required this.programId, required this.ada, this.bukti});

  final String programId;
  final bool ada;

  /// Platform bukti media sosial; null = foto formal.
  final PlatformSosmed? bukti;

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
      final bukti = widget.bukti;
      final foto = await ref.read(fungsiBimbelProvider).ambilFoto(widget.programId, jenis: bukti == null ? null : JenisFoto.bukti(bukti));
      final bytes = foto.bytes;
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _galat = bytes == null ? _tidakBisa : null;
      });
    } catch (e) {
      if (mounted) setState(() => _galat = GalatBimbel.dari(e).pesan);
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  String get _tidakBisa => widget.bukti == null ? 'Foto tidak bisa ditampilkan.' : 'Bukti tidak bisa ditampilkan.';

  @override
  Widget build(BuildContext context) {
    final bukti = widget.bukti;
    if (!widget.ada) {
      return Text(bukti == null ? 'Tidak ada foto formal yang tersimpan untuk pendaftaranmu.' : 'Tidak ada bukti ${bukti.label} yang tersimpan untuk pendaftaranmu.');
    }
    final bytes = _bytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          bukti == null
              ? 'Foto formal hanya bisa dilihat olehmu dan panitia. Foto ditampilkan dari server dan tidak disimpan di perangkat.'
              : 'Bukti ${bukti.label}: tangkapan layar yang kamu unggah saat mendaftar. Hanya bisa dilihat olehmu dan panitia, '
                    'ditampilkan dari server, dan tidak disimpan di perangkat.',
        ),
        const SizedBox(height: Jarak.s3),
        if (bytes != null) ...[
          Center(
            child: ClipRRect(
              borderRadius: Sudut.rSedang,
              child: Image.memory(
                bytes,
                width: 220,
                fit: BoxFit.contain,
                semanticLabel: bukti == null ? 'Foto formal milikmu' : 'Bukti ${bukti.label} milikmu',
                errorBuilder: (context, error, stack) => Padding(padding: const EdgeInsets.all(Jarak.s4), child: Text(_tidakBisa)),
              ),
            ),
          ),
          const SizedBox(height: Jarak.s3),
          OutlinedButton.icon(
            onPressed: () => setState(() => _bytes = null),
            icon: const Icon(Icons.visibility_off_outlined),
            label: Text(bukti == null ? 'Sembunyikan foto' : 'Sembunyikan bukti ${bukti.label}'),
          ),
        ] else
          OutlinedButton.icon(
            onPressed: _memuat ? null : _tampilkan,
            icon: _memuat ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.photo_outlined),
            label: Text(
              _memuat
                  ? (bukti == null ? 'Memuat foto...' : 'Memuat bukti...')
                  : (bukti == null ? 'Tampilkan foto saya' : 'Tampilkan bukti ${bukti.label}'),
            ),
          ),
        if (_galat != null) ...[
          const SizedBox(height: Jarak.s2),
          Spanduk(nada: Nada.bahaya, umumkan: true, pesan: _galat),
        ],
      ],
    );
  }
}

/// Foto formal di profil akun (A-141): satu foto per akun yang dipakai setiap pendaftaran bimbel. Seperti [FotoSaya], foto
/// diminta lewat server (`ambilFoto` aksi `akun`) hanya saat tombol ditekan dan tidak disimpan di perangkat. Mengganti foto
/// dilakukan di halaman Profil.
class FotoAkunSaya extends ConsumerStatefulWidget {
  const FotoAkunSaya({super.key});

  @override
  ConsumerState<FotoAkunSaya> createState() => _FotoAkunSayaState();
}

class _FotoAkunSayaState extends ConsumerState<FotoAkunSaya> {
  bool _memuat = false;
  bool _dimuat = false;
  Uint8List? _bytes;
  String? _galat;

  Future<void> _tampilkan() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final foto = await ref.read(fungsiBimbelProvider).ambilFotoAkun();
      if (!mounted) return;
      setState(() {
        _dimuat = true;
        _bytes = foto.bytes;
        _galat = foto.ada && foto.bytes == null ? 'Foto tidak bisa ditampilkan.' : null;
      });
    } catch (e) {
      if (mounted) setState(() => _galat = GalatBimbel.dari(e).pesan);
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Foto formal di profilmu dipakai untuk setiap pendaftaran bimbel dan hanya bisa diganti di halaman Profil. Foto hanya bisa '
          'dilihat olehmu dan panitia, ditampilkan dari server, dan tidak disimpan di perangkat.',
        ),
        const SizedBox(height: Jarak.s3),
        if (bytes != null) ...[
          Center(
            child: ClipRRect(
              borderRadius: Sudut.rSedang,
              child: Image.memory(
                bytes,
                width: 220,
                fit: BoxFit.contain,
                semanticLabel: 'Foto formal di profil milikmu',
                errorBuilder: (context, error, stack) => const Padding(padding: EdgeInsets.all(Jarak.s4), child: Text('Foto tidak bisa ditampilkan.')),
              ),
            ),
          ),
          const SizedBox(height: Jarak.s3),
          OutlinedButton.icon(
            onPressed: () => setState(() {
              _bytes = null;
              _dimuat = false;
            }),
            icon: const Icon(Icons.visibility_off_outlined),
            label: const Text('Sembunyikan foto'),
          ),
        ] else if (_dimuat && _galat == null)
          const Text('Belum ada foto formal di profil.', key: ValueKey('foto-akun-saya-kosong'))
        else
          OutlinedButton.icon(
            key: const ValueKey('tombol-foto-akun-saya'),
            onPressed: _memuat ? null : _tampilkan,
            icon: _memuat ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.photo_outlined),
            label: Text(_memuat ? 'Memuat foto...' : 'Tampilkan foto formal di profil'),
          ),
        if (_galat != null) ...[
          const SizedBox(height: Jarak.s2),
          Spanduk(nada: Nada.bahaya, umumkan: true, pesan: _galat),
        ],
      ],
    );
  }
}
