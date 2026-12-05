import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../layanan/bimbel/hasil_fungsi.dart' show FotoAkun;
import '../../layanan/bimbel/pilih_foto.dart';
import '../../tema.dart';
import '../../util/bimbel/gambar.dart' show FotoSiap, masukanMaksByte, tipeDariBytes;
import '../umum.dart' show tampilkanPesan;

// Foto formal di profil akun (A-141, A-142): satu foto per akun yang disalin server ke setiap pendaftaran bimbel. Diunggah
// dan diganti hanya di halaman Profil; formulir pendaftaran dan Data saya hanya menampilkannya.

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Foto formal di profil akun yang sedang masuk (`ambilFoto` aksi `akun`). Dimuat ulang setelah foto diunggah, diganti,
/// atau diadopsi (`ref.invalidate`). Galat tidak diulang otomatis; layar menawarkan "Coba lagi".
final fotoAkunProvider = FutureProvider.autoDispose<FotoAkun>((ref) => ref.watch(fungsiBimbelProvider).ambilFotoAkun(), retry: _tanpaUlang);

const String _pesanFormat = 'Berkas harus berupa gambar JPEG, PNG, atau WebP.';
const String _pesanTerlaluBesar = 'Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.';

/// Pesan foto formal yang tetap di atas 1,5 MB setelah diperkecil.
const String pesanFotoFormalBesar = 'Foto masih terlalu besar (maksimal 1,5 MB) meski sudah diperkecil. Coba foto lain yang lebih sederhana.';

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

/// Pratinjau kecil foto formal di profil.
class PratinjauFotoAkun extends StatelessWidget {
  const PratinjauFotoAkun({super.key, required this.bytes, this.ukuran = 96});

  final Uint8List bytes;
  final double ukuran;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: Sudut.rSedang,
    child: Image.memory(
      bytes,
      key: const ValueKey('pratinjau-foto-akun'),
      width: ukuran,
      height: ukuran,
      fit: BoxFit.cover,
      semanticLabel: 'Foto formal di profil',
      errorBuilder: (context, error, stack) => SizedBox(width: ukuran, height: ukuran, child: const Icon(Icons.image_not_supported_outlined)),
    ),
  );
}

/// Bagian "Foto formal" di halaman Profil: pratinjau foto di profil, tombol "Unggah foto formal" (atau "Ganti foto formal")
/// yang memperkecil foto di browser lalu menyimpannya lewat `ambilFoto` aksi `akunSimpan`, dan "Pakai foto pendaftaran
/// sebelumnya" (aksi `akunAdopsi`) bila profil belum punya foto tetapi pendaftaran bimbel lama punya.
class BagianFotoAkun extends ConsumerStatefulWidget {
  const BagianFotoAkun({super.key});

  @override
  ConsumerState<BagianFotoAkun> createState() => _BagianFotoAkunState();
}

class _BagianFotoAkunState extends ConsumerState<BagianFotoAkun> {
  bool _memproses = false;
  bool _menyimpan = false;
  String? _galat;

  bool get _sibuk => _memproses || _menyimpan;

  Future<void> _simpan(Future<void> Function() kirim) async {
    setState(() {
      _memproses = false;
      _menyimpan = true;
    });
    try {
      await kirim();
      if (!mounted) return;
      ref.invalidate(fotoAkunProvider);
      tampilkanPesan(context, 'Foto formal tersimpan.');
    } catch (e) {
      final pesan = GalatBimbel.dari(e).pesan;
      if (mounted) {
        setState(() => _galat = pesan);
        tampilkanPesan(context, pesan, galat: true);
      }
    } finally {
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  Future<void> _unggah() async {
    setState(() => _galat = null);
    ({FotoSiap foto, String nama})? hasil;
    try {
      hasil = await pilihGambar(
        ref,
        ref.read(siapkanFotoProvider),
        pesanBesar: pesanFotoFormalBesar,
        mulai: () {
          if (mounted) setState(() => _memproses = true);
        },
      );
    } on FormatException catch (e) {
      if (mounted) setState(() => _galat = e.message);
    } finally {
      if (mounted) setState(() => _memproses = false);
    }
    // Halaman bisa sudah ditinggalkan selama foto diperkecil: foto tidak dikirim.
    final foto = hasil?.foto;
    if (!mounted || foto == null) return;
    await _simpan(() => ref.read(fungsiBimbelProvider).simpanFotoAkun(foto));
  }

  Future<void> _adopsi() async {
    setState(() => _galat = null);
    await _simpan(() => ref.read(fungsiBimbelProvider).adopsiFotoAkun());
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final foto = ref.watch(fotoAkunProvider);
    final f = foto.value;
    final ada = f?.ada ?? false;
    final bisaAdopsi = !foto.hasError && (f?.bisaAdopsi ?? false);
    final bytes = f?.bytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Foto ini dipakai untuk setiap pendaftaran bimbel dan hanya bisa diganti di sini. Pakai foto formal: wajah terlihat '
          'jelas, berpakaian rapi, latar polos. Foto hanya bisa dilihat olehmu dan panitia.',
          style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
        ),
        const SizedBox(height: Jarak.s4),
        if (foto.isLoading && !foto.hasValue)
          const Row(
            children: [
              SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: Jarak.s3),
              Expanded(child: Text('Memuat foto formal...')),
            ],
          )
        else if (foto.hasError && !foto.hasValue)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Jarak.s2,
            children: [
              Text(GalatBimbel.dari(foto.error!).pesan),
              TextButton(key: const ValueKey('coba-lagi-foto-akun'), onPressed: () => ref.invalidate(fotoAkunProvider), child: const Text('Coba lagi')),
            ],
          )
        else if (ada)
          bytes == null
              ? const Text('Foto formal sudah tersimpan, tetapi tidak bisa ditampilkan.')
              : Align(alignment: Alignment.centerLeft, child: PratinjauFotoAkun(bytes: bytes, ukuran: 120))
        else
          Text(
            bisaAdopsi
                ? 'Belum ada foto formal di profil. Kamu bisa memakai foto formal dari pendaftaran bimbel sebelumnya, atau mengunggah foto baru.'
                : 'Belum ada foto formal di profil.',
            key: const ValueKey('foto-akun-kosong'),
          ),
        const SizedBox(height: Jarak.s3),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('tombol-unggah-foto-akun'),
              onPressed: _sibuk ? null : _unggah,
              icon: _memproses
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_photo_alternate_outlined),
              label: Text(_memproses ? 'Memproses foto' : (ada ? 'Ganti foto formal' : 'Unggah foto formal')),
            ),
            if (!ada && bisaAdopsi)
              OutlinedButton.icon(
                key: const ValueKey('tombol-adopsi-foto-akun'),
                onPressed: _sibuk ? null : _adopsi,
                icon: const Icon(Icons.history),
                label: const Text('Pakai foto pendaftaran sebelumnya'),
              ),
          ],
        ),
        if (_menyimpan) ...[
          const SizedBox(height: Jarak.s2),
          const Row(
            children: [
              SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: Jarak.s2),
              Expanded(child: Text('Menyimpan foto formal...')),
            ],
          ),
        ],
        if (_galat != null) ...[
          const SizedBox(height: Jarak.s2),
          Text(_galat!, key: const ValueKey('galat-foto-akun-profil'), style: tema.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
        ],
      ],
    );
  }
}
