import 'dart:async';

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../konfigurasi.dart';
import '../layanan/bimbel/galat_bimbel.dart';
import '../tema.dart';
import '../util/bimbel/suntingan_belum_disimpan.dart' show suntinganBelumDisimpanProvider;
import '../util/bimbel/tautan.dart' show hostBerbentukAngka;
import '../util/periksa_versi.dart' show muatUlangHalaman;
import 'konten_tampil.dart' deferred as tampil;
import 'muat_ulang.dart';

/// Aturan keamanan Markdown di [Konten]; satu aturan untuk semua pemakai (soal, pembahasan, deskripsi, materi, panduan).
///
/// Konten ditulis admin dan tentor tetapi dibaca banyak orang, jadi Markdown diperlakukan seperti masukan tak tepercaya:
///
/// - Gambar HANYA dimuat bila `https` dan berasal dari tempat sendiri: bucket Storage proyek ini
///   (`firebasestorage.googleapis.com/v0/b/{bucket}/...` atau `storage.googleapis.com/{bucket}/...`), situs portal sendiri,
///   aset bawaan (`assets/...`), atau host pada [hostGambarTambahan]. Gambar dari tempat lain TIDAK dimuat (gambar pelacak
///   dan gambar yang bisa diganti diam-diam oleh pihak luar); pembaca hanya melihat pemberitahuan dan, bila alamatnya
///   `https`, tombol untuk membukanya sendiri.
/// - Tautan HANYA skema `https` (bukan `javascript:`, `data:`, `http:`, `mailto:`), host ditampilkan di samping teks tautan,
///   dan dibuka di tab baru. Alamat polos `http://` dan `www.` dinaikkan ke https ([keHttps]); alamat `mailto:`, `tel:`, dan
///   `http://` di balik label tetap ditulis supaya terbaca ([alamatTertulis]).
/// - HTML mentah tidak ditafsirkan; tampil sebagai teks.
/// - Teks lebih panjang dari [batasPanjang] dipotong.
abstract final class KebijakanKonten {
  /// Karakter (UTF-16) paling banyak yang ditampilkan.
  static const int batasPanjang = 30000;

  /// Panjang alamat paling banyak yang dianggap sah.
  static const int batasUrl = 2000;

  /// Daftar host gambar tepercaya tambahan, satu-satunya tempat melonggarkan aturan gambar. Isi hanya nama host persis
  /// (huruf kecil, tanpa subdomain bebas). `kertas-kosong.web.app` adalah alamat lama website sebelum pindah ke
  /// kertaskosong.id; konten lama yang menautkan gambar dari sana tetap tampil.
  static const List<String> hostGambarTambahan = <String>['kertas-kosong.web.app'];

  static final RegExp _terlarang = RegExp(r'[^\x21-\x7e]|[\\"<>`]');
  static final RegExp _punycode = RegExp(r'(^|\.)xn--', caseSensitive: false);
  static final RegExp _ekstensiAset = RegExp(r'^assets/[A-Za-z0-9_./-]{1,200}$');

  /// Uraikan [url] menjadi alamat https yang aman dibuka, atau null. Menolak skema lain (termasuk skema ganda seperti
  /// `https://https://x`, `javascript:...https://x`), karakter di luar ASCII tercetak (spasi, kontrol, huruf non-Latin
  /// penyamar), kredensial `user@`, port, host tanpa titik, alamat IP (termasuk bentuk yang dibaca peramban sebagai IPv4,
  /// seperti `0x7f.0.0.1`), dan host punycode (`xn--`).
  static Uri? tautanAman(String? url) {
    if (url == null || url.isEmpty || url.length > batasUrl) return null;
    if (_terlarang.hasMatch(url)) return null;
    if (!url.toLowerCase().startsWith('https://')) return null;
    final u = Uri.tryParse(url);
    if (u == null || u.scheme != 'https') return null;
    if (u.userInfo.isNotEmpty || u.hasPort) return null;
    final host = u.host;
    if (host.isEmpty || !host.contains('.') || host.startsWith('.') || host.endsWith('.')) return null;
    if (host.contains(':') || host.contains('%') || host.contains('@') || hostBerbentukAngka(host) || _punycode.hasMatch(host)) return null;
    return u;
  }

  /// Bentuk https dari alamat polos `http://` atau `www.`; alamat lain dikembalikan apa adanya.
  static String keHttps(String alamat) {
    final rendah = alamat.toLowerCase();
    if (rendah.startsWith('http://')) return 'https://${alamat.substring('http://'.length)}';
    return rendah.startsWith('www.') ? 'https://$alamat' : alamat;
  }

  static final RegExp _terbaca = RegExp(r'^[\x21-\x7e]{1,100}$');

  /// Alamat yang tidak boleh dibuka dari label tautannya tetapi berguna dibaca: isi `mailto:` dan `tel:` sampai sebelum "?", serta
  /// alamat `http://` dan `www.` apa adanya. Null untuk skema lain dan untuk alamat yang terlalu panjang atau tidak terbaca.
  static String? alamatTertulis(String url) {
    final rendah = url.toLowerCase();
    final alamat = switch (rendah) {
      _ when rendah.startsWith('mailto:') || rendah.startsWith('tel:') => url.substring(url.indexOf(':') + 1).split('?').first,
      _ when rendah.startsWith('http://') || rendah.startsWith('www.') => url,
      _ => '',
    };
    return _terbaca.hasMatch(alamat) ? alamat : null;
  }

  /// Ada segmen `.` atau `..` (setelah dekode) yang dapat dipakai menyeberang folder.
  static bool _adaSegmenLompat(Uri u) => u.pathSegments.any((s) => s == '.' || s == '..');

  /// Gambar dari tempat sendiri: https dengan host dan jalur yang cocok persis. [bucket] bawaan [Konfigurasi.storageBucket].
  static bool gambarTepercaya(String url, {String? bucket}) {
    final u = tautanAman(url);
    if (u == null) return false;
    final host = u.host.toLowerCase();
    final nama = (bucket ?? Konfigurasi.storageBucket).trim();
    final segmen = u.pathSegments;
    if (_adaSegmenLompat(u)) return false;
    if (nama.isNotEmpty) {
      // https://firebasestorage.googleapis.com/v0/b/{bucket}/o/{objek}?alt=media&token=...
      if (host == 'firebasestorage.googleapis.com' && segmen.length >= 5 && segmen[0] == 'v0' && segmen[1] == 'b' && segmen[2] == nama && segmen[3] == 'o') {
        return true;
      }
      // https://storage.googleapis.com/{bucket}/{objek}
      if (host == 'storage.googleapis.com' && segmen.length >= 2 && segmen[0] == nama) return true;
    }
    final situs = Uri.tryParse(Konfigurasi.urlWebsite);
    if (situs != null && situs.scheme == 'https' && situs.host.isNotEmpty && host == situs.host.toLowerCase()) return true;
    return hostGambarTambahan.contains(host);
  }

  /// Jalur aset bawaan (`assets/...`) tanpa `..`, atau null bila [url] bukan aset sendiri.
  static String? asetSendiri(String url) {
    if (!_ekstensiAset.hasMatch(url)) return null;
    if (url.split('/').any((s) => s == '.' || s == '..' || s.isEmpty)) return null;
    return url;
  }
}

/// Keterangan di bawah kolom yang isinya ditampilkan dengan [Konten]. Penulisnya panitia dan relawan yang belum tentu mengenal
/// kata "Markdown", jadi yang ditulis cara memakainya.
const String bantuanMarkdown = 'Tebal: **teks**. Daftar: awali baris dengan "- ". Tautan harus diawali https://.';

/// `helperMaxLines` untuk [bantuanMarkdown]: di layar 320 px dengan teks dua kali, kalimatnya perlu lebih dari tiga baris bawaan tema.
const int barisBantuanMarkdown = 12;

/// Menampilkan teks soal, bacaan, atau pembahasan: Markdown, tabel, gambar, dan rumus LaTeX.
///
/// Rumus ditulis di antara tanda dolar: `$\frac{a}{b}$` untuk rumus dalam kalimat,
/// atau `$$x^2 + y^2 = r^2$$` untuk rumus di baris sendiri.
///
/// Aman untuk masukan tak tepercaya: lihat [KebijakanKonten].
///
/// Pengurai Markdown dan rumusnya kira-kira separuh kode portal, sedangkan halaman masuk dan pendaftaran tidak memerlukannya. Karena itu
/// yang menggambar isinya (konten_tampil.dart) adalah berkas terpisah yang diunduh belakangan ([siapkan]). Selama belum ada, tempatnya
/// diisi garis abu-abu.
class Konten extends StatefulWidget {
  const Konten(this.teks, {super.key, this.style, this.bucket, this.soal = false, this.tautanAktif = true});

  final String teks;
  final TextStyle? style;

  /// Isi soal: pertanyaan, bacaan, pilihan, pernyataan, atau pembahasan. Yang berlaku sebagai format hanya yang ada di dialog Format
  /// teks soal; tanda lain, misalnya "- 5" dan "2*3*4", tampil apa adanya (`amankanMarkdown`).
  final bool soal;

  /// False selama mengerjakan tryout: tautan dan alamat hanya teks. Membukanya memindahkan peserta ke tab lain, yang dicatat pengawasan
  /// sebagai pelanggaran.
  final bool tautanAktif;

  /// Bucket Storage yang dianggap milik sendiri; bawaan [Konfigurasi.storageBucket]. Diubah hanya di tes.
  final String? bucket;

  /// Pembuka tautan. Bawaan membuka di tab baru (aplikasi luar di luar web); selain di sini hanya diganti di tes.
  static Future<bool> Function(Uri) pembuka = _bukaDiTabBaru;

  static Future<bool> _bukaDiTabBaru(Uri u) => launchUrl(u, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');

  /// Pemuat ulang halaman untuk tombol di [_GagalDimuat]; diganti di tes.
  @visibleForTesting
  static void Function() pemuatUlang = muatUlangHalaman;

  /// Yang tampil bila bagiannya gagal diunduh. Tab yang sudah melewati banyak rilis tidak menemukan bagiannya lagi (tool/ramping.mjs),
  /// jadi mencoba lagi saja tidak selalu cukup.
  static const String pesanGagal =
      'Bagian ini belum bisa dimuat. Periksa koneksi, lalu coba lagi. Kalau tetap gagal, muat ulang halaman ini.';

  static final ValueNotifier<bool> _siap = ValueNotifier(false);
  static Future<void>? _pemuatan;
  static Future<void> Function() _pemuat = _unduhBagian;
  static Future<void> Function(String berkas) _pemuatFont = _daftarkanFont;

  /// Font `\text{...}` di dalam rumus, yang tidak ikut diunduh saat portal dibuka (tool/ramping.mjs).
  static const String _folderFont = 'packages/val_latex_flutter/fonts/latin-modern';
  static const List<String> _font = [
    '$_folderFont/lmroman10-regular.otf',
    '$_folderFont/lmroman10-bold.otf',
    '$_folderFont/lmroman10-italic.otf',
    '$_folderFont/lmroman10-bolditalic.otf',
  ];

  /// Yang sudah terdaftar, supaya percobaan berikutnya meminta lagi yang gagal saja.
  static final Set<String> _fontSiap = {};

  /// Unduh tampilannya bila belum ada. Aman dipanggil berkali-kali: unduhannya satu, dan yang gagal bisa diulang. Kegagalannya
  /// [GalatBimbel] dengan [pesanGagal].
  static Future<void> siapkan() => _siap.value ? Future.value() : _pemuatan ??= _siapkan();

  static Future<void> _siapkan() async {
    try {
      // Fontnya ditunggu juga: paket rumus mengingat lebar teks sejak pertama kali diukur, jadi font yang baru ada sesudah rumus pertama
      // digambar tidak lagi pas.
      await Future.wait<void>([Future.sync(_pemuat), for (final berkas in _font) if (!_fontSiap.contains(berkas)) _siapkanFont(berkas)]);
      _siap.value = true;
    } catch (_) {
      _pemuatan = null;
      // Bukan `unavailable`: kode itu berarti jawaban server hilang, dan halaman tryout lalu menulis waktunya mungkin sudah berjalan.
      throw const GalatBimbel(kode: 'unknown', pesan: pesanGagal);
    }
  }

  static Future<void> _unduhBagian() => tampil.loadLibrary();

  /// Tanpa fontnya rumus tetap terbaca, dengan huruf lain, jadi kegagalannya tidak menahan isi soal.
  static Future<void> _siapkanFont(String berkas) async {
    try {
      await _pemuatFont(berkas);
      _fontSiap.add(berkas);
    } catch (_) {}
  }

  /// Batas waktunya hanya untuk unduhannya, jadi font yang tiba sesudah itu tidak didaftarkan.
  static Future<void> _daftarkanFont(String berkas) async {
    final isi = await rootBundle.load(berkas).timeout(const Duration(seconds: 20));
    await (FontLoader('packages/val_latex_flutter/LatinModernRoman')..addFont(Future.value(isi))).load();
  }

  /// Anggap tampilannya belum diunduh, dan ganti cara mengunduhnya. Tanpa [font], fontnya dianggap langsung ada.
  @visibleForTesting
  static void aturPemuat(Future<void> Function() pemuat, {Future<void> Function(String berkas)? font}) {
    _pemuat = pemuat;
    _pemuatFont = font ?? (_) async {};
    _fontSiap.clear();
    _pemuatan = null;
    _siap.value = false;
  }

  @override
  State<Konten> createState() => _KontenState();
}

class _KontenState extends State<Konten> {
  bool _gagal = false;

  @override
  void initState() {
    super.initState();
    if (Konten._siap.value) return;
    Konten._siap.addListener(_perbarui);
    unawaited(_muat());
  }

  /// Juga saat unduhannya berhasil dari tempat lain, misalnya "Coba lagi" di bagian lain halaman ini.
  void _perbarui() => setState(() {});

  @override
  void dispose() {
    Konten._siap.removeListener(_perbarui);
    super.dispose();
  }

  Future<void> _muat() async {
    if (_gagal) setState(() => _gagal = false);
    try {
      await Konten.siapkan();
    } catch (_) {
      if (mounted) setState(() => _gagal = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (Konten._siap.value) {
      return tampil.KontenTampil(
        widget.teks,
        style: widget.style,
        bucket: widget.bucket,
        soal: widget.soal,
        tautanAktif: widget.tautanAktif,
      );
    }
    return _gagal ? _GagalDimuat(ulangi: _muat) : _SelagiDimuat(baris: (widget.teks.length / 60).ceil().clamp(1, 4));
  }
}

/// Garis abu-abu selebar beberapa kata, sebanyak [baris].
class _SelagiDimuat extends StatelessWidget {
  const _SelagiDimuat({required this.baris});

  final int baris;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat isi',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final lebar in const [240.0, 320.0, 280.0, 160.0].take(baris))
          Container(
            width: lebar,
            height: 12,
            margin: const EdgeInsets.symmetric(vertical: 6),
            decoration: const BoxDecoration(color: Warna.tinta100, borderRadius: Sudut.rKecil),
          ),
      ],
    ),
  );
}

/// Pengganti isi yang tampilannya gagal diunduh.
class _GagalDimuat extends ConsumerWidget {
  const _GagalDimuat({required this.ulangi});

  final VoidCallback ulangi;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(Konten.pesanGagal),
      Wrap(
        spacing: Jarak.s2,
        children: [
          TextButton(onPressed: ulangi, child: const Text('Coba lagi')),
          TextButton(
            onPressed: () => muatUlangPortal(
              context,
              ref.read(suntinganBelumDisimpanProvider),
              lokasi: GoRouter.maybeOf(context)?.state.uri.path,
              muatUlang: Konten.pemuatUlang,
            ),
            child: const Text('Muat ulang'),
          ),
        ],
      ),
    ],
  );
}
