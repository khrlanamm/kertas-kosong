import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../layanan/bimbel/hasil_fungsi.dart' show FotoAkun;
import '../../layanan/bimbel/pilih_foto.dart';
import '../../tema.dart';
import '../../util/bimbel/dimensi_gambar.dart' show bacaDimensiGambar;
import '../../util/bimbel/gambar.dart' show FotoSiap, masukanMaksByte, tipeDariBytes;
import '../../util/bimbel/potong_persegi.dart';
import 'panduan_foto.dart';
import 'potong_foto.dart';

// Foto Profil (A-141, A-162): satu foto per akun, wajib untuk semua pendaftaran, disalin server ke pendaftaran bimbel.
// Dipilih di formulir profil, dipotong persegi 1080 px, dan tersimpan bersama profil; formulir pendaftaran dan Data saya
// hanya menampilkannya.

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Foto Profil akun yang sedang masuk (`ambilFoto` aksi `akun`). Dimuat ulang setelah foto disimpan (`ref.invalidate`).
/// Galat tidak diulang otomatis; layar menawarkan "Coba lagi".
final fotoAkunProvider = FutureProvider.autoDispose<FotoAkun>((ref) => ref.watch(fungsiBimbelProvider).ambilFotoAkun(), retry: _tanpaUlang);

const String _pesanFormat = 'Berkas harus berupa gambar JPEG, PNG, atau WebP.';
const String _pesanTerlaluBesar = 'Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.';

/// Pesan Foto Profil yang tetap di atas 1,5 MB setelah diperkecil.
const String pesanFotoProfilBesar = 'Foto masih terlalu besar (maksimal 1,5 MB) meski sudah diperkecil. Coba foto lain yang lebih sederhana.';

/// Buka pemilih lalu periksa berkasnya (tipe dari tanda tangan, paling besar 20 MB). Null bila pengguna batal memilih;
/// melempar [FormatException] dengan pesan untuk pengguna.
Future<BerkasFoto?> _pilihBerkasGambar(PemilihFoto pilih) async {
  BerkasFoto? berkas;
  try {
    berkas = await pilih();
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
  return berkas;
}

/// Jalankan [olah] dan ubah galatnya menjadi [FormatException] dengan pesan untuk pengguna.
Future<FotoSiap> _olahFoto(Future<FotoSiap> Function() olah) async {
  try {
    return await olah();
  } on FormatException catch (e) {
    throw FormatException(e.message.isEmpty ? _pesanFormat : e.message);
  } catch (_) {
    throw const FormatException('Foto tidak bisa diproses. Coba foto lain.');
  }
}

/// Pilih satu gambar lalu perkecil dengan [perkecil] (tanpa dipotong: gambar ilustrasi dan gambar jawaban). Mengembalikan
/// gambar dan nama berkas, atau melempar [FormatException] dengan pesan untuk pengguna. Null bila pengguna batal memilih.
/// [mulai] dipanggil setelah berkas lolos pemeriksaan awal, tepat sebelum diperkecil (memperkecil bisa memakan beberapa
/// detik). Hasil di atas [maksByte] ditolak dengan [pesanBesar].
Future<({FotoSiap foto, String nama})?> pilihGambar(
  WidgetRef ref,
  Future<FotoSiap> Function(Uint8List bytes) perkecil, {
  required String pesanBesar,
  VoidCallback? mulai,
  int maksByte = Kontrak.batasFotoMaksByte,
}) async {
  final berkas = await _pilihBerkasGambar(ref.read(pilihFotoProvider));
  if (berkas == null) return null;
  mulai?.call();
  final hasil = await _olahFoto(() => perkecil(berkas.bytes));
  if (hasil.bytes.length > maksByte) throw FormatException(pesanBesar);
  return (foto: hasil, nama: berkas.nama);
}

/// Pilih foto lalu potong persegi (Foto Profil dan foto alumni): berkas diperiksa, dibuat pratinjau, pengguna memotongnya di
/// dialog "Potong foto", lalu potongan itu diambil dari berkas ASLI dan diperkecil ke paling besar 1080 x 1080 JPEG.
/// Null bila pengguna batal memilih atau batal memotong; melempar [FormatException] dengan pesan untuk pengguna. Hasil di
/// atas [maksByte] ditolak dengan [pesanBesar]. [memproses] menerima true selama foto diolah (sebelum dan sesudah dialog)
/// dan false saat dialog terbuka; pemanggil tetap mengembalikannya ke false sesudah selesai.
Future<({FotoSiap foto, String nama})?> pilihFotoPersegi(
  BuildContext context,
  WidgetRef ref, {
  required String pesanBesar,
  int maksByte = Kontrak.batasFotoMaksByte,
  ValueChanged<bool>? memproses,
}) async {
  // Semua provider dibaca di awal: pemanggil bisa dibuang selama menunggu, dan ref tidak boleh dipakai sesudah itu.
  final pilih = ref.read(pilihFotoProvider);
  final pratinjauFoto = ref.read(siapkanFotoBersisiProvider);
  final bukaPotong = ref.read(potongFotoProvider);
  final potongFoto = ref.read(siapkanFotoPersegiProvider);

  final berkas = await _pilihBerkasGambar(pilih);
  if (berkas == null) return null;
  final bytes = berkas.bytes;
  memproses?.call(true);
  final pratinjau = await _olahFoto(() => pratinjauFoto(bytes, sisiMaks: sisiPratinjauPotong));
  memproses?.call(false);
  if (!context.mounted) return null;
  final dimensi = bacaDimensiGambar(bytes);
  final Potongan? potong;
  try {
    potong = await bukaPotong(context, pratinjau: pratinjau, sisiTerpendek: dimensi == null ? null : math.min(dimensi.lebar, dimensi.tinggi));
  } on FormatException catch (e) {
    throw FormatException(e.message.isEmpty ? _pesanFormat : e.message);
  }
  if (potong == null || !context.mounted) return null;
  final dipotong = potong;
  memproses?.call(true);
  final hasil = await _olahFoto(() => potongFoto(bytes, dipotong, maksByte: maksByte));
  if (hasil.bytes.length > maksByte) throw FormatException(pesanBesar);
  if (hasil.bytes.isEmpty || tipeDariBytes(hasil.bytes) == null) throw const FormatException(_pesanFormat);
  return (foto: hasil, nama: berkas.nama);
}

/// Pratinjau kecil Foto Profil.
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
      semanticLabel: 'Foto profil',
      errorBuilder: (context, error, stack) => SizedBox(width: ukuran, height: ukuran, child: const Icon(Icons.image_not_supported_outlined)),
    ),
  );
}

/// Kolom "Foto profil" di formulir profil: foto yang tersimpan atau foto baru yang dipilih ([pilihan]), dan tombol memilih
/// foto. Foto diperkecil di browser; pengirimannya dilakukan formulir saat disimpan, setelah dokumen profil ada.
class KolomFotoProfil extends ConsumerStatefulWidget {
  const KolomFotoProfil({super.key, required this.pilihan, required this.onPilih, this.aktif = true, this.onMemproses, this.galat});

  /// Foto baru yang belum tersimpan.
  final FotoSiap? pilihan;
  final ValueChanged<FotoSiap> onPilih;
  final bool aktif;

  /// Dipanggil saat foto mulai dan selesai diperkecil, supaya tombol simpan menunggu.
  final ValueChanged<bool>? onMemproses;

  /// Galat formulir (mis. foto belum dipilih).
  final String? galat;

  @override
  ConsumerState<KolomFotoProfil> createState() => _KolomFotoProfilState();
}

class _KolomFotoProfilState extends ConsumerState<KolomFotoProfil> {
  bool _memproses = false;
  String? _galatPilih;

  void _atur(bool memproses) {
    if (!mounted) return;
    setState(() => _memproses = memproses);
    widget.onMemproses?.call(memproses);
  }

  Future<void> _pilih() async {
    setState(() => _galatPilih = null);
    try {
      final hasil = await pilihFotoPersegi(context, ref, pesanBesar: pesanFotoProfilBesar, memproses: _atur);
      if (hasil != null && mounted) widget.onPilih(hasil.foto);
    } on FormatException catch (e) {
      if (mounted) setState(() => _galatPilih = e.message);
    } finally {
      if (_memproses) _atur(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final warnaGalat = Theme.of(context).colorScheme.error;
    final pilihan = widget.pilihan;
    final foto = ref.watch(fotoAkunProvider);
    final f = foto.value;
    final ada = f?.ada ?? false;
    final bytes = pilihan?.bytes ?? f?.bytes;
    final Widget pratinjau;
    if (pilihan != null) {
      pratinjau = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PratinjauFotoAkun(bytes: bytes!, ukuran: 120),
          const SizedBox(height: Jarak.s2),
          Text('Foto baru tersimpan setelah kamu menekan tombol simpan.', key: const ValueKey('foto-akun-belum-disimpan'), style: tema.bodySmall),
        ],
      );
    } else if (foto.isLoading && !foto.hasValue) {
      pratinjau = const Row(
        children: [
          SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: Jarak.s3),
          Expanded(child: Text('Memuat foto profil...')),
        ],
      );
    } else if (foto.hasError && !foto.hasValue) {
      pratinjau = Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Jarak.s2,
        children: [
          Text(GalatBimbel.dari(foto.error!).pesan),
          TextButton(key: const ValueKey('coba-lagi-foto-akun'), onPressed: () => ref.invalidate(fotoAkunProvider), child: const Text('Coba lagi')),
        ],
      );
    } else if (ada) {
      pratinjau = bytes == null ? const Text('Foto profil sudah tersimpan, tetapi tidak bisa ditampilkan.') : PratinjauFotoAkun(bytes: bytes, ukuran: 120);
    } else {
      pratinjau = const Text('Belum ada foto profil.', key: ValueKey('foto-akun-kosong'));
    }
    final galat = _galatPilih ?? widget.galat;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PoinPanduanFoto(
          catatan: 'Foto hanya bisa dilihat olehmu dan panitia. Bila akan diposting di media sosial komunitas, panitia minta izinmu dulu.',
        ),
        const SizedBox(height: Jarak.s3),
        pratinjau,
        const SizedBox(height: Jarak.s3),
        OutlinedButton.icon(
          key: const ValueKey('tombol-unggah-foto-akun'),
          onPressed: !widget.aktif || _memproses ? null : _pilih,
          icon: _memproses
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.add_photo_alternate_outlined),
          label: Text(_memproses ? 'Memproses foto' : (ada || pilihan != null ? 'Ganti foto' : 'Unggah foto')),
        ),
        if (galat != null) ...[
          const SizedBox(height: Jarak.s2),
          Text(galat, key: const ValueKey('galat-foto-akun-profil'), style: tema.bodySmall?.copyWith(color: warnaGalat)),
        ],
      ],
    );
  }
}
