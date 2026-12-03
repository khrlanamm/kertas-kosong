import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../layanan/bimbel/pilih_foto.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/gambar.dart' show masukanMaksByte, tipeDariBytes;
import 'isian_form.dart';
import 'kolom.dart';

/// Bagian foto formal: pilih berkas (JPEG, PNG, WebP), pratinjau, dan diperkecil di browser sebelum dikirim. Tanpa kamera
/// dalam aplikasi. Ukuran akhir paling banyak 1,5 MiB; bila tidak bisa, pesan jelas dan foto tidak dipakai.
class BagianFoto extends ConsumerStatefulWidget {
  const BagianFoto({super.key, required this.isian, required this.ubah, required this.nonaktif});

  final IsianForm isian;

  /// Mode ubah: foto lama sudah tersimpan di server, jadi memilih foto baru opsional.
  final bool ubah;
  final bool nonaktif;

  @override
  ConsumerState<BagianFoto> createState() => _BagianFotoState();
}

class _BagianFotoState extends ConsumerState<BagianFoto> {
  bool _memproses = false;
  String? _galat;

  static const String _pesanFormat = 'Berkas harus berupa gambar JPEG, PNG, atau WebP.';
  static const String _pesanTerlaluBesar = 'Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.';

  Future<void> _pilih() async {
    setState(() => _galat = null);
    BerkasFoto? berkas;
    try {
      berkas = await ref.read(pilihFotoProvider)();
    } on UnsupportedError {
      if (mounted) setState(() => _galat = 'Memilih foto belum bisa di perangkat ini. Buka portal lewat browser.');
      return;
    } on BerkasFotoTerlaluBesar {
      // Pemilih menolak berkas besar sebelum membacanya ke memori.
      if (mounted) setState(() => _galat = _pesanTerlaluBesar);
      return;
    } catch (_) {
      if (mounted) setState(() => _galat = 'Berkas tidak bisa dibaca. Coba pilih foto lain.');
      return;
    }
    if (berkas == null || !mounted) return;
    final bytes = berkas.bytes;
    if (bytes.isEmpty || tipeDariBytes(bytes) == null) {
      setState(() => _galat = _pesanFormat);
      return;
    }
    if (bytes.length > masukanMaksByte) {
      setState(() => _galat = _pesanTerlaluBesar);
      return;
    }
    setState(() => _memproses = true);
    try {
      final hasil = await ref.read(siapkanFotoProvider)(bytes);
      if (!mounted) return;
      if (hasil.bytes.length > Kontrak.batasFotoMaksByte) {
        setState(() => _galat = 'Foto masih terlalu besar (maksimal 1,5 MB) meski sudah diperkecil. Coba foto lain yang lebih sederhana.');
      } else {
        widget.isian.ubah(() {
          widget.isian.foto = hasil;
          widget.isian.namaFoto = berkas!.nama;
        });
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _galat = e.message.isEmpty ? _pesanFormat : e.message);
    } catch (_) {
      if (mounted) setState(() => _galat = 'Foto tidak bisa diproses. Coba foto lain.');
    } finally {
      if (mounted) setState(() => _memproses = false);
    }
  }

  void _hapus() => widget.isian.ubah(() {
    widget.isian.foto = null;
    widget.isian.namaFoto = null;
  });

  @override
  Widget build(BuildContext context) {
    final foto = widget.isian.foto;
    final sibuk = widget.nonaktif || _memproses;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        JudulBagian(
          widget.ubah ? 'Foto formal (tidak wajib diganti)' : BagianForm.foto.judul,
          keterangan: widget.ubah
              ? 'Fotomu sudah tersimpan. Pilih foto baru hanya kalau ingin menggantinya.'
              : 'Pakai foto formal: wajah terlihat jelas, berpakaian rapi, latar polos. Foto hanya bisa dilihat olehmu dan panitia.',
        ),
        FormField<Object>(
          validator: (_) => widget.isian.cekFoto(),
          builder: (f) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (foto != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: Jarak.s3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: Sudut.rSedang,
                        child: Image.memory(
                          foto.bytes,
                          key: const ValueKey('pratinjau-foto'),
                          width: 120,
                          height: 120,
                          fit: BoxFit.cover,
                          semanticLabel: 'Pratinjau foto formal',
                          errorBuilder: (context, error, stack) => const SizedBox(width: 120, height: 120, child: Icon(Icons.image_not_supported_outlined)),
                        ),
                      ),
                      const SizedBox(width: Jarak.s3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.isian.namaFoto ?? 'Foto terpilih', style: Theme.of(context).textTheme.titleSmall),
                            const SizedBox(height: 2),
                            Text('Siap dikirim (${(foto.bytes.length / 1024).round()} KB).', style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s2,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('tombol-pilih-foto'),
                    onPressed: sibuk
                        ? null
                        : () async {
                            await _pilih();
                            // Memperkecil foto besar memakan beberapa detik; halaman bisa sudah ditinggalkan selama itu, dan
                            // FormFieldState ikut dibuang bersamanya (didChange sesudah dispose melempar galat setState).
                            if (!f.mounted) return;
                            f.didChange(widget.isian.foto);
                          },
                    icon: _memproses
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(_memproses ? 'Memproses foto' : (foto == null ? 'Pilih foto' : 'Ganti foto')),
                  ),
                  if (foto != null) TextButton(onPressed: sibuk ? null : _hapus, child: const Text('Hapus foto')),
                ],
              ),
              if (_galat != null)
                Padding(
                  padding: const EdgeInsets.only(top: Jarak.s2, left: Jarak.s3),
                  child: Text(_galat!, key: const ValueKey('galat-foto'), style: gayaGalat(context)),
                ),
              if (f.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: Jarak.s2, left: Jarak.s3),
                  child: Text(f.errorText!, style: gayaGalat(context)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
