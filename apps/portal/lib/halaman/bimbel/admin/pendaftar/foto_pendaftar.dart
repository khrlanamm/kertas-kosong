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

/// Foto pendaftar untuk admin. Bawaannya Foto Profil TERBARU akun (`ambilFoto.akunAdmin`, A-181); bila pendaftaran punya
/// salinan foto ([adaFoto], bimbel), admin bisa beralih ke **Foto saat mendaftar** (`ambilFoto` per program). Dimuat hanya saat
/// admin menekan tombolnya, disimpan di keadaan widget ini saja (bukan di cache global), dan hilang saat panel ditutup. Setelah
/// tampil, admin bisa mengunduhnya (mis. untuk postingan).
class FotoPendaftar extends ConsumerStatefulWidget {
  const FotoPendaftar({super.key, required this.programId, required this.uid, required this.nama, required this.adaFoto});

  final String programId;
  final String uid;
  final String nama;

  /// Dokumen pendaftar punya `fotoPath` (salinan foto saat mendaftar).
  final bool adaFoto;

  @override
  ConsumerState<FotoPendaftar> createState() => _FotoPendaftarState();
}

class _FotoPendaftarState extends ConsumerState<FotoPendaftar> {
  Uint8List? _bytes;
  String _tipe = '';
  bool _memuat = false;
  String? _galat;

  /// Foto yang sedang tampil berasal dari pendaftaran (bukan Foto Profil terbaru).
  bool _saatDaftar = false;

  /// Keterangan di bawah foto, mis. bila Foto Profil belum ada dan yang tampil foto saat mendaftar.
  String? _catatan;

  Future<void> _muat({bool saatDaftar = false}) async {
    setState(() {
      _memuat = true;
      _galat = null;
      _catatan = null;
    });
    final fungsi = ref.read(fungsiBimbelProvider);
    try {
      Uint8List? bytes;
      var tipe = '';
      var dariDaftar = saatDaftar;
      String? catatan;
      if (!saatDaftar) {
        final hasil = await fungsi.ambilFotoAkunAdmin([widget.uid]);
        final foto = hasil.where((f) => f.uid == widget.uid).firstOrNull;
        if (foto != null && foto.ada) {
          bytes = foto.bytes;
          tipe = foto.tipe;
        } else if (widget.adaFoto) {
          dariDaftar = true;
          catatan = 'Foto profil terbaru belum ada. Yang tampil foto saat mendaftar.';
        }
      }
      if (dariDaftar) {
        final foto = await fungsi.ambilFoto(widget.programId, uid: widget.uid);
        bytes = foto.bytes;
        tipe = foto.tipe;
      }
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _bytes = bytes;
        _tipe = tipe;
        _saatDaftar = dariDaftar;
        _catatan = catatan;
        if (bytes == null) _galat = !dariDaftar && !widget.adaFoto ? 'Akun ini belum punya foto profil.' : 'Foto tidak bisa ditampilkan. Coba lagi.';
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
          const SizedBox(height: Jarak.s1),
          Text(_saatDaftar ? 'Foto saat mendaftar' : 'Foto profil terbaru', style: Theme.of(context).textTheme.bodySmall),
          if (_catatan != null) Text(_catatan!, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: Jarak.s2),
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s2,
            children: [
              OutlinedButton.icon(
                key: ValueKey('unduh-foto-${widget.uid}'),
                onPressed: _memuat ? null : () => _unduh(bytes),
                icon: const Icon(Icons.download_outlined),
                label: const Text('Unduh foto'),
              ),
              if (widget.adaFoto && _catatan == null)
                TextButton(
                  key: ValueKey('ganti-sumber-foto-${widget.uid}'),
                  onPressed: _memuat ? null : () => _muat(saatDaftar: !_saatDaftar),
                  child: Text(
                    _memuat
                        ? 'Memuat foto...'
                        : _saatDaftar
                        ? 'Lihat foto profil terbaru'
                        : 'Lihat foto saat mendaftar',
                  ),
                ),
            ],
          ),
          // Foto yang tampil dan sumbernya tidak berganti bila foto yang satunya gagal dimuat.
          if (_galat != null) Padding(padding: const EdgeInsets.only(top: Jarak.s2), child: _BarisGalat('Foto itu tidak bisa ditampilkan. $_galat')),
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
          if (_galat != null) Padding(padding: const EdgeInsets.only(bottom: Jarak.s2), child: _BarisGalat(_galat!)),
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

class _BarisGalat extends StatelessWidget {
  const _BarisGalat(this.pesan);

  final String pesan;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExcludeSemantics(child: Icon(Icons.error_outline, size: 18, color: Warna.salah)),
        const SizedBox(width: 6),
        Expanded(child: Text(pesan, style: const TextStyle(color: Warna.salah))),
      ],
    ),
  );
}
