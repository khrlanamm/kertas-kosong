import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_program.dart' show JenisFoto, PlatformSosmed;
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';

/// Berkas pendaftar dalam tab: foto formal (hanya bimbel), bukti Instagram, dan bukti YouTube (A-125, A-126). Tiap tab
/// memuat berkasnya sendiri hanya saat admin menekan tombolnya; tab yang sudah dimuat tetap tersimpan selama panel terbuka.
class BerkasPendaftar extends StatefulWidget {
  const BerkasPendaftar({
    super.key,
    required this.programId,
    required this.uid,
    required this.nama,
    required this.adaFoto,
    required this.bukti,
    this.fotoFormal = true,
  });

  final String programId;
  final String uid;
  final String nama;

  /// Dokumen pendaftar punya `fotoPath`.
  final bool adaFoto;

  /// Platform yang buktinya tersimpan (`buktiPath`).
  final Set<PlatformSosmed> bukti;

  /// Tampilkan tab foto formal (seminar tidak punya foto formal).
  final bool fotoFormal;

  @override
  State<BerkasPendaftar> createState() => _BerkasPendaftarState();
}

class _BerkasPendaftarState extends State<BerkasPendaftar> with SingleTickerProviderStateMixin {
  late final List<JenisFoto> _jenis = [if (widget.fotoFormal) JenisFoto.formal, JenisFoto.instagram, JenisFoto.youtube];
  late final TabController _tab = TabController(length: _jenis.length, vsync: this)..addListener(_ganti);

  void _ganti() {
    if (!_tab.indexIsChanging) setState(() {});
  }

  @override
  void dispose() {
    _tab.removeListener(_ganti);
    _tab.dispose();
    super.dispose();
  }

  bool _ada(JenisFoto j) => switch (j) {
    JenisFoto.formal => widget.adaFoto,
    JenisFoto.instagram => widget.bukti.contains(PlatformSosmed.instagram),
    JenisFoto.youtube => widget.bukti.contains(PlatformSosmed.youtube),
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TabBar(
        key: const ValueKey('tab-berkas-pendaftar'),
        controller: _tab,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: [for (final j in _jenis) Tab(text: j.label)],
      ),
      const SizedBox(height: Jarak.s3),
      // IndexedStack: berkas yang sudah dimuat di tab lain tidak hilang saat berpindah tab.
      IndexedStack(
        index: _tab.index,
        children: [
          for (final j in _jenis)
            Align(
              alignment: Alignment.topLeft,
              child: FotoPendaftar(programId: widget.programId, uid: widget.uid, nama: widget.nama, adaFoto: _ada(j), jenis: j),
            ),
        ],
      ),
    ],
  );
}

/// Satu berkas pendaftar (bawaan foto formal; bukti media sosial bila [jenis] diisi). Dimuat hanya saat admin menekan
/// tombolnya (lewat `ambilFoto`), disimpan di keadaan widget ini saja (bukan di cache global), dan hilang saat panel ditutup.
class FotoPendaftar extends ConsumerStatefulWidget {
  const FotoPendaftar({super.key, required this.programId, required this.uid, required this.nama, required this.adaFoto, this.jenis = JenisFoto.formal});

  final String programId;
  final String uid;
  final String nama;

  /// Berkas [jenis] tersimpan (`fotoPath` atau `buktiPath.{platform}`).
  final bool adaFoto;
  final JenisFoto jenis;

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
      final formal = widget.jenis == JenisFoto.formal;
      final foto = await ref.read(fungsiBimbelProvider).ambilFoto(widget.programId, uid: widget.uid, jenis: formal ? null : widget.jenis);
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

  bool get _formal => widget.jenis == JenisFoto.formal;

  @override
  Widget build(BuildContext context) {
    if (!widget.adaFoto) {
      return Text(_formal ? 'Pendaftar ini tidak mengunggah foto.' : 'Pendaftar ini tidak mengunggah bukti ${widget.jenis.label}.');
    }
    final bytes = _bytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (bytes != null)
          Semantics(
            image: true,
            label: _formal ? 'Foto formal ${widget.nama}' : 'Bukti ${widget.jenis.label} ${widget.nama}',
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
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: Jarak.s3),
              Flexible(child: Text(_formal ? 'Memuat foto' : 'Memuat bukti ${widget.jenis.label}')),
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
            label: Text(_galat == null ? (_formal ? 'Tampilkan foto' : 'Tampilkan bukti ${widget.jenis.label}') : 'Coba lagi'),
          ),
        ],
      ],
    );
  }
}
