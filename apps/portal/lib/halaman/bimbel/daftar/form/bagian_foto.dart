import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_program.dart' show JenisFoto, PlatformSosmed;
import '../../../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../layanan/bimbel/pilih_foto.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/gambar.dart' show FotoSiap, masukanMaksByte, tipeDariBytes;
import '../../../../widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import '../../../../widget/umum.dart' show tampilkanPesan;
import 'isian_form.dart';
import 'kolom.dart';
import 'penyedia_daftar.dart' show fotoLamaProvider;

/// Sisi terpanjang tangkapan layar bukti media sosial setelah diperkecil (piksel).
const int sisiMaksBukti = 1280;

const String _pesanFormat = 'Berkas harus berupa gambar JPEG, PNG, atau WebP.';
const String _pesanTerlaluBesar = 'Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.';

/// Pilih satu gambar lalu perkecil dengan [perkecil]. Mengembalikan gambar dan nama berkas, atau melempar
/// [FormatException] dengan pesan untuk pengguna. Null bila pengguna batal memilih. [mulai] dipanggil setelah berkas lolos
/// pemeriksaan awal, tepat sebelum diperkecil (memperkecil bisa memakan beberapa detik).
Future<({FotoSiap foto, String nama})?> pilihGambar(
  WidgetRef ref,
  Future<FotoSiap> Function(Uint8List bytes) perkecil, {
  required String pesanBesar,
  VoidCallback? mulai,
}) async {
  BerkasFoto? berkas;
  try {
    berkas = await ref.read(pilihFotoProvider)();
  } on UnsupportedError {
    throw const FormatException('Memilih foto belum bisa di perangkat ini. Buka portal lewat browser.');
  } on BerkasFotoTerlaluBesar {
    // Pemilih menolak berkas besar sebelum membacanya ke memori.
    throw const FormatException(_pesanTerlaluBesar);
  } catch (_) {
    throw const FormatException('Berkas tidak bisa dibaca. Coba pilih foto lain.');
  }
  if (berkas == null) return null;
  final bytes = berkas.bytes;
  if (bytes.isEmpty || tipeDariBytes(bytes) == null) throw const FormatException(_pesanFormat);
  if (bytes.length > masukanMaksByte) throw const FormatException(_pesanTerlaluBesar);
  mulai?.call();
  final FotoSiap hasil;
  try {
    hasil = await perkecil(bytes);
  } on FormatException catch (e) {
    throw FormatException(e.message.isEmpty ? _pesanFormat : e.message);
  } catch (_) {
    throw const FormatException('Foto tidak bisa diproses. Coba foto lain.');
  }
  if (hasil.bytes.length > Kontrak.batasFotoMaksByte) throw FormatException(pesanBesar);
  return (foto: hasil, nama: berkas.nama);
}

/// Bagian foto formal: pilih berkas (JPEG, PNG, WebP), pratinjau, dan diperkecil di browser sebelum dikirim. Tanpa kamera
/// dalam aplikasi. Ukuran akhir paling banyak 1,5 MiB; bila tidak bisa, pesan jelas dan foto tidak dipakai.
class BagianFoto extends ConsumerStatefulWidget {
  const BagianFoto({super.key, required this.isian, required this.ubah, required this.nonaktif, this.programId});

  final IsianForm isian;

  /// Program yang sedang didaftari; bila diisi (dan bukan mode ubah), foto formal dari pendaftaran bimbel sebelumnya bisa
  /// dipakai lagi.
  final String? programId;

  /// Mode ubah: foto lama sudah tersimpan di server, jadi memilih foto baru opsional.
  final bool ubah;
  final bool nonaktif;

  @override
  ConsumerState<BagianFoto> createState() => _BagianFotoState();
}

class _BagianFotoState extends ConsumerState<BagianFoto> {
  bool _memproses = false;
  String? _galat;

  Future<void> _pilih() async {
    setState(() => _galat = null);
    try {
      final hasil = await pilihGambar(
        ref,
        ref.read(siapkanFotoProvider),
        pesanBesar: 'Foto masih terlalu besar (maksimal 1,5 MB) meski sudah diperkecil. Coba foto lain yang lebih sederhana.',
        mulai: () {
          if (mounted) setState(() => _memproses = true);
        },
      );
      if (!mounted || hasil == null) return;
      widget.isian.ubah(() {
        widget.isian.foto = hasil.foto;
        widget.isian.namaFoto = hasil.nama;
        widget.isian.fotoDari = null;
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => _galat = e.message);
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
    final pid = widget.programId;
    final lama = pid == null || widget.ubah ? null : ref.watch(fotoLamaProvider(pid)).value;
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
              if (lama != null)
                CheckboxListTile(
                  key: const ValueKey('pakai-foto-lama'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: widget.isian.fotoDari == lama.programId,
                  onChanged: sibuk
                      ? null
                      : (v) {
                          widget.isian.ubah(() {
                            widget.isian.fotoDari = (v ?? false) ? lama.programId : null;
                            if (v ?? false) {
                              widget.isian.foto = null;
                              widget.isian.namaFoto = null;
                            }
                          });
                          f.didChange(widget.isian.fotoDari);
                        },
                  title: const Text('Pakai foto formal dari pendaftaran sebelumnya'),
                  subtitle: Text(lama.judul.isEmpty ? 'Foto yang kamu unggah di program bimbel lain.' : 'Foto yang kamu unggah di ${lama.judul}.'),
                ),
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
