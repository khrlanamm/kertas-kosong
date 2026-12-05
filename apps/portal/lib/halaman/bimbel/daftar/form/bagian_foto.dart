import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_program.dart' show JenisFoto, PlatformSosmed;
import '../../../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../layanan/bimbel/pilih_foto.dart';
import '../../../../tema.dart';
import '../../../../widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import '../../../../widget/bimbel/foto_akun.dart' show pilihGambar;
import '../../../../widget/umum.dart' show tampilkanPesan;
import 'isian_form.dart';
import 'kolom.dart';

// Bagian bukti media sosial formulir pendaftaran. Foto formal tidak diunggah di formulir: formulir memakai foto di profil
// (`widget/bimbel/foto_akun.dart`, A-142).

/// Sisi terpanjang tangkapan layar bukti media sosial setelah diperkecil (piksel).
const int sisiMaksBukti = 1280;

/// Bagian "Syarat media sosial" (A-125): untuk tiap platform yang diwajibkan program, tombol membuka akun komunitas di tab
/// baru, unggah tangkapan layar (diperkecil di browser sampai sisi terpanjang [sisiMaksBukti] piksel), dan pratinjau. Dalam
/// mode ubah, bukti yang sudah tersimpan cukup; tombol "Lihat bukti tersimpan" mengambilnya lewat `ambilFoto`.
class BagianSosmed extends ConsumerStatefulWidget {
  const BagianSosmed({super.key, required this.isian, required this.programId, required this.tautan, required this.nonaktif});

  final IsianForm isian;
  final String programId;

  /// Tautan akun komunitas per platform (sudah diperiksa `tautanSosmedValid`).
  final String Function(PlatformSosmed platform) tautan;
  final bool nonaktif;

  @override
  ConsumerState<BagianSosmed> createState() => _BagianSosmedState();
}

class _BagianSosmedState extends ConsumerState<BagianSosmed> {
  final Set<PlatformSosmed> _memproses = {};
  final Map<PlatformSosmed, String> _galat = {};

  static String _petunjuk(PlatformSosmed p) => switch (p) {
    PlatformSosmed.instagram => 'Ikuti akun Instagram komunitas, lalu unggah tangkapan layar yang menunjukkan kamu sudah mengikutinya.',
    PlatformSosmed.youtube => 'Subscribe kanal YouTube komunitas, lalu unggah tangkapan layar yang menunjukkan kamu sudah subscribe.',
  };

  Future<void> _buka(PlatformSosmed p) async {
    try {
      await ref.read(pembukaTautanProvider)(widget.tautan(p));
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'Tautan tidak bisa dibuka. Coba lagi.', galat: true);
    }
  }

  Future<void> _pilih(PlatformSosmed p) async {
    setState(() => _galat.remove(p));
    try {
      final perkecil = ref.read(siapkanFotoBersisiProvider);
      final hasil = await pilihGambar(
        ref,
        (bytes) => perkecil(bytes, sisiMaks: sisiMaksBukti),
        pesanBesar: 'Tangkapan layar masih terlalu besar (maksimal 1,5 MB) meski sudah diperkecil. Coba potong bagian yang tidak perlu.',
        mulai: () {
          if (mounted) setState(() => _memproses.add(p));
        },
      );
      if (!mounted || hasil == null) return;
      widget.isian.ubah(() {
        widget.isian.bukti[p] = hasil.foto;
        widget.isian.namaBukti[p] = hasil.nama;
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => _galat[p] = e.message);
    } finally {
      if (mounted) setState(() => _memproses.remove(p));
    }
  }

  void _hapus(PlatformSosmed p) => widget.isian.ubah(() {
    widget.isian.bukti.remove(p);
    widget.isian.namaBukti.remove(p);
  });

  Future<void> _lihatTersimpan(PlatformSosmed p) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _DialogBukti(programId: widget.programId, platform: p),
    );
  }

  Widget _platform(BuildContext context, PlatformSosmed p) {
    final tema = Theme.of(context).textTheme;
    final isian = widget.isian;
    final baru = isian.bukti[p];
    final tersimpan = isian.buktiTersimpan.contains(p);
    final sibuk = widget.nonaktif || _memproses.contains(p);
    return FormField<Object>(
      key: ValueKey('bukti-${p.nilai}'),
      validator: (_) => isian.cekBukti(p),
      builder: (f) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          JudulBagian(p.label, keterangan: _petunjuk(p), sub: true),
          OutlinedButton.icon(
            key: ValueKey('tombol-buka-${p.nilai}'),
            onPressed: () => _buka(p),
            icon: const Icon(Icons.open_in_new),
            label: Text(switch (p) {
              PlatformSosmed.instagram => 'Buka Instagram',
              PlatformSosmed.youtube => 'Buka YouTube',
            }),
          ),
          const SizedBox(height: Jarak.s3),
          if (baru != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Jarak.s3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: Sudut.rSedang,
                    child: Image.memory(
                      baru.bytes,
                      key: ValueKey('pratinjau-bukti-${p.nilai}'),
                      width: 96,
                      height: 160,
                      fit: BoxFit.cover,
                      semanticLabel: 'Pratinjau bukti ${p.label}',
                      errorBuilder: (context, error, stack) => const SizedBox(width: 96, height: 160, child: Icon(Icons.image_not_supported_outlined)),
                    ),
                  ),
                  const SizedBox(width: Jarak.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(isian.namaBukti[p] ?? 'Tangkapan layar terpilih', style: tema.titleSmall),
                        const SizedBox(height: 2),
                        Text('Siap dikirim (${(baru.bytes.length / 1024).round()} KB).', style: tema.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else if (tersimpan)
            Padding(
              padding: const EdgeInsets.only(bottom: Jarak.s2),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Jarak.s2,
                children: [
                  Text('Bukti ${p.label} sudah tersimpan. Unggah baru hanya kalau ingin menggantinya.', style: tema.bodyMedium),
                  TextButton(
                    key: ValueKey('lihat-bukti-${p.nilai}'),
                    onPressed: widget.nonaktif ? null : () => _lihatTersimpan(p),
                    child: Text('Lihat bukti tersimpan', semanticsLabel: 'Lihat bukti ${p.label} tersimpan'),
                  ),
                ],
              ),
            ),
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s2,
            children: [
              OutlinedButton.icon(
                key: ValueKey('tombol-pilih-bukti-${p.nilai}'),
                onPressed: sibuk
                    ? null
                    : () async {
                        await _pilih(p);
                        if (!f.mounted) return;
                        f.didChange(isian.bukti[p]);
                      },
                icon: _memproses.contains(p)
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.add_photo_alternate_outlined),
                label: Text(_memproses.contains(p) ? 'Memproses gambar' : (baru == null ? 'Pilih tangkapan layar ${p.label}' : 'Ganti tangkapan layar ${p.label}')),
              ),
              if (baru != null)
                TextButton(
                  onPressed: sibuk ? null : () => _hapus(p),
                  child: Text('Hapus', semanticsLabel: 'Hapus tangkapan layar ${p.label}'),
                ),
            ],
          ),
          if (_galat[p] != null)
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s2, left: Jarak.s3),
              child: Text(_galat[p]!, key: ValueKey('galat-bukti-${p.nilai}'), style: gayaGalat(context)),
            ),
          if (f.hasError)
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s2, left: Jarak.s3),
              child: Text(f.errorText!, style: gayaGalat(context)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      JudulBagian(
        BagianForm.sosmed.judul,
        keterangan: 'Panitia mewajibkan bukti mengikuti akun komunitas. Tangkapan layar hanya bisa dilihat olehmu dan panitia.',
      ),
      for (final (i, p) in widget.isian.sosmedWajib.indexed) ...[
        if (i > 0) const SizedBox(height: Jarak.s5),
        _platform(context, p),
      ],
    ],
  );
}

/// Dialog yang memuat bukti tersimpan milik sendiri lewat `ambilFoto` dengan `jenis`.
class _DialogBukti extends ConsumerStatefulWidget {
  const _DialogBukti({required this.programId, required this.platform});

  final String programId;
  final PlatformSosmed platform;

  @override
  ConsumerState<_DialogBukti> createState() => _DialogBuktiState();
}

class _DialogBuktiState extends ConsumerState<_DialogBukti> {
  late final Future<Uint8List?> _muat = ref
      .read(fungsiBimbelProvider)
      .ambilFoto(widget.programId, jenis: JenisFoto.bukti(widget.platform))
      .then((f) => f.bytes);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Bukti ${widget.platform.label} tersimpan'),
    content: FutureBuilder<Uint8List?>(
      future: _muat,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
        }
        final bytes = s.data;
        if (s.hasError || bytes == null) {
          return Text(s.hasError ? GalatBimbel.dari(s.error!).pesan : 'Gambar tidak bisa ditampilkan. Coba lagi.', style: gayaGalat(context));
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480, maxWidth: 360),
          child: Image.memory(bytes, fit: BoxFit.contain, semanticLabel: 'Bukti ${widget.platform.label} tersimpan'),
        );
      },
    ),
    actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tutup'))],
  );
}
