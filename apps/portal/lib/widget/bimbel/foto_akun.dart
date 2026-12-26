import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../layanan/bimbel/hasil_fungsi.dart' show FotoAkun;
import '../../layanan/bimbel/lapor_foto.dart';
import '../../layanan/bimbel/pilih_foto.dart';
import '../../tema.dart';
import '../../util/bimbel/dimensi_gambar.dart' show bacaDimensiGambar;
import '../../util/bimbel/gambar.dart' show FotoSiap, masukanMaksByte, pesanFotoTerlaluBanyakPiksel, tipeDariBytes;
import '../../util/bimbel/potong_persegi.dart';
import '../spanduk.dart';
import '../umum.dart' show tunjukkanDiLayar;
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

/// Berkas di atas [masukanMaksByte]: isinya tidak dibaca.
const String pesanFotoTerlaluBesar = 'Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.';

/// Pesan Foto Profil yang tetap di atas 1,5 MB setelah diperkecil.
const String pesanFotoProfilBesar = 'Foto masih terlalu besar (maksimal 1,5 MB) meski sudah diperkecil. Coba foto lain yang lebih sederhana.';

/// Buka pemilih lalu periksa berkasnya (tipe dari tanda tangan, paling besar 20 MB). Null bila pengguna batal memilih;
/// melempar [GalatFoto] dengan pesan untuk pengguna.
Future<BerkasFoto?> _pilihBerkasGambar(PemilihFoto pilih) async {
  BerkasFoto? berkas;
  try {
    berkas = await pilih();
  } on UnsupportedError {
    throw const GalatFoto('Memilih foto belum bisa di perangkat ini. Buka portal lewat browser.', tahap: Kontrak.tahapFotoPilih, kode: 'tidak-didukung');
  } on BerkasFotoTerlaluBesar catch (e) {
    // Pemilih menolak berkas besar sebelum membacanya ke memori.
    throw GalatFoto(pesanFotoTerlaluBesar, tahap: Kontrak.tahapFotoPilih, kode: 'terlalu-besar', ukuran: e.ukuran);
  } catch (_) {
    throw const GalatFoto('Berkas tidak bisa dibaca. Coba pilih foto lain.', tahap: Kontrak.tahapFotoPilih, kode: 'tidak-terbaca');
  }
  if (berkas == null) return null;
  final bytes = berkas.bytes;
  if (bytes.isEmpty || tipeDariBytes(bytes) == null) {
    throw GalatFoto(_pesanFormat, tahap: Kontrak.tahapFotoPilih, kode: 'format', ukuran: bytes.length);
  }
  if (bytes.length > masukanMaksByte) {
    throw GalatFoto(pesanFotoTerlaluBesar, tahap: Kontrak.tahapFotoPilih, kode: 'terlalu-besar', ukuran: bytes.length);
  }
  return berkas;
}

/// Jalankan [olah] dan ubah galatnya menjadi [GalatFoto] dengan pesan untuk pengguna. [ukuran] berkas asli, untuk laporan.
Future<FotoSiap> _olahFoto(Future<FotoSiap> Function() olah, {required int ukuran}) async {
  try {
    return await olah();
  } on FormatException catch (e) {
    final kode = e.message == pesanFotoTerlaluBanyakPiksel ? 'piksel' : 'tidak-terbaca';
    throw GalatFoto(e.message.isEmpty ? _pesanFormat : e.message, tahap: Kontrak.tahapFotoPotong, kode: kode, ukuran: ukuran);
  } catch (_) {
    throw GalatFoto('Foto tidak bisa diproses. Coba foto lain.', tahap: Kontrak.tahapFotoPotong, kode: 'gagal-olah', ukuran: ukuran);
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
  return (foto: await perkecilGambar(perkecil, berkas.bytes, pesanBesar: pesanBesar, maksByte: maksByte), nama: berkas.nama);
}

/// Perkecil isi gambar [bytes] dengan [perkecil]. Melempar [FormatException] dengan pesan untuk pengguna; hasil di atas
/// [maksByte] ditolak dengan [pesanBesar].
Future<FotoSiap> perkecilGambar(
  Future<FotoSiap> Function(Uint8List bytes) perkecil,
  Uint8List bytes, {
  required String pesanBesar,
  int maksByte = Kontrak.batasFotoMaksByte,
}) async {
  final hasil = await _olahFoto(() => perkecil(bytes), ukuran: bytes.length);
  if (hasil.bytes.length > maksByte) throw FormatException(pesanBesar);
  return hasil;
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
  final pratinjau = await _olahFoto(() => pratinjauFoto(bytes, sisiMaks: sisiPratinjauPotong), ukuran: bytes.length);
  memproses?.call(false);
  if (!context.mounted) return null;
  final dimensi = bacaDimensiGambar(bytes);
  final Potongan? potong;
  try {
    potong = await bukaPotong(context, pratinjau: pratinjau, sisiTerpendek: dimensi == null ? null : math.min(dimensi.lebar, dimensi.tinggi));
  } on FormatException catch (e) {
    throw GalatFoto(e.message.isEmpty ? _pesanFormat : e.message, tahap: Kontrak.tahapFotoPotong, kode: 'pratinjau', ukuran: bytes.length);
  }
  if (potong == null || !context.mounted) return null;
  final dipotong = potong;
  memproses?.call(true);
  final hasil = await _olahFoto(() => potongFoto(bytes, dipotong, maksByte: maksByte), ukuran: bytes.length);
  if (hasil.bytes.length > maksByte) {
    throw GalatFoto(pesanBesar, tahap: Kontrak.tahapFotoPotong, kode: 'hasil-besar', ukuran: hasil.bytes.length);
  }
  if (hasil.bytes.isEmpty || tipeDariBytes(hasil.bytes) == null) {
    throw GalatFoto(_pesanFormat, tahap: Kontrak.tahapFotoPotong, kode: 'hasil-rusak', ukuran: bytes.length);
  }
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

/// Keadaan pengiriman foto di [KolomFotoProfil].
sealed class KeadaanKirimFoto {
  const KeadaanKirimFoto();
}

/// Koneksi putus dan foto sedang dikirim lagi otomatis: percobaan ke-[ke] dari [dari].
class MengirimUlangFoto extends KeadaanKirimFoto {
  const MengirimUlangFoto(this.ke, this.dari);

  final int ke;
  final int dari;
}

/// Data profil tersimpan tetapi foto belum terkirim. [jaringan]: sebabnya koneksi. [bisaUlang] false bila server menolak
/// fotonya, jadi foto yang sama percuma dikirim lagi.
class GagalKirimFoto extends KeadaanKirimFoto {
  const GagalKirimFoto(this.pesan, {required this.jaringan, required this.bisaUlang});

  final String pesan;
  final bool jaringan;
  final bool bisaUlang;
}

/// Kolom "Foto profil" di formulir profil: foto yang tersimpan atau foto baru yang dipilih ([pilihan]), dan tombol memilih
/// foto. Foto diperkecil di browser; pengirimannya dilakukan formulir saat disimpan, setelah dokumen profil ada.
class KolomFotoProfil extends ConsumerStatefulWidget {
  const KolomFotoProfil({super.key, required this.pilihan, required this.onPilih, this.aktif = true, this.onMemproses, this.galat, this.kirim, this.onKirimUlang});

  /// Foto baru yang belum tersimpan.
  final FotoSiap? pilihan;
  final ValueChanged<FotoSiap> onPilih;
  final bool aktif;

  /// Dipanggil saat foto mulai dan selesai diperkecil, supaya tombol simpan menunggu.
  final ValueChanged<bool>? onMemproses;

  /// Galat formulir (mis. foto belum dipilih).
  final String? galat;

  /// Keadaan pengiriman foto saat formulir disimpan: sedang mengirim ulang, atau gagal. Null = tidak ada yang perlu tampil.
  final KeadaanKirimFoto? kirim;

  /// Kirim ulang foto saja, tanpa isian profil.
  final VoidCallback? onKirimUlang;

  @override
  ConsumerState<KolomFotoProfil> createState() => _KolomFotoProfilState();
}

class _KolomFotoProfilState extends ConsumerState<KolomFotoProfil> {
  bool _memproses = false;
  String? _galatPilih;
  final _kunciKirim = GlobalKey();

  /// Tombol simpan ada di bawah formulir panjang: begitu pengiriman foto bermasalah, gulir ke keterangannya.
  @override
  void didUpdateWidget(KolomFotoProfil lama) {
    super.didUpdateWidget(lama);
    final kirim = widget.kirim;
    if (kirim == null || kirim.runtimeType == lama.kirim.runtimeType) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => tunjukkanDiLayar(_kunciKirim.currentContext, posisi: 0.5));
  }

  void _atur(bool memproses) {
    if (!mounted) return;
    setState(() => _memproses = memproses);
    widget.onMemproses?.call(memproses);
  }

  Future<void> _pilih() async {
    // Dibaca di awal: halaman bisa ditinggalkan selama foto diolah.
    final pelapor = ref.read(pelaporFotoProvider);
    setState(() => _galatPilih = null);
    try {
      final hasil = await pilihFotoPersegi(context, ref, pesanBesar: pesanFotoProfilBesar, memproses: _atur);
      if (hasil != null && mounted) widget.onPilih(hasil.foto);
    } on FormatException catch (e) {
      if (e is GalatFoto) pelapor.catat(tahap: e.tahap, kode: e.kode, ukuran: e.ukuran);
      if (mounted) setState(() => _galatPilih = e.message);
    } finally {
      if (_memproses) _atur(false);
    }
  }

  Widget _statusKirim(KeadaanKirimFoto kirim) => switch (kirim) {
    MengirimUlangFoto(:final ke, :final dari) => Spanduk(
      key: const ValueKey('foto-akun-mengirim-ulang'),
      ikon: Icons.sync,
      pesan: 'Koneksi terputus. Mengirim ulang foto ($ke dari $dari).',
      umumkan: true,
    ),
    GagalKirimFoto(:final pesan, :final jaringan, :final bisaUlang) => Spanduk(
      key: const ValueKey('foto-akun-gagal-kirim'),
      nada: Nada.bahaya,
      judul: 'Data profil sudah tersimpan, tetapi foto belum terkirim.',
      pesan: jaringan ? '$pesan Bila masih gagal, ganti jaringan (Wi-Fi atau data seluler) lalu kirim ulang.' : pesan,
      umumkan: true,
      aksi: bisaUlang
          ? OutlinedButton.icon(
              key: const ValueKey('tombol-kirim-ulang-foto'),
              onPressed: widget.aktif && !_memproses ? widget.onKirimUlang : null,
              icon: const Icon(Icons.refresh),
              label: const Text('Kirim ulang foto'),
            )
          : null,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final warnaGalat = Theme.of(context).colorScheme.error;
    final pilihan = widget.pilihan;
    final kirim = widget.kirim;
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
          // Selama atau sesudah kiriman bermasalah, keterangannya ada di bawah foto.
          if (kirim == null) ...[
            const SizedBox(height: Jarak.s2),
            Text('Foto baru tersimpan setelah kamu menekan tombol simpan.', key: const ValueKey('foto-akun-belum-disimpan'), style: tema.bodySmall),
          ],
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
        if (kirim != null) ...[KeyedSubtree(key: _kunciKirim, child: _statusKirim(kirim)), const SizedBox(height: Jarak.s3)],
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
