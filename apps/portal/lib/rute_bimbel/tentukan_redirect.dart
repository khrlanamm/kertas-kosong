// Keputusan pengalihan rute sebagai fungsi murni: tanpa Riverpod, tanpa Firebase, tanpa Flutter. `rute.dart` mengubah keadaan
// provider menjadi enum di bawah, lalu menyerahkan keputusannya ke sini supaya semua cabang teruji tanpa emulator.

/// Keadaan login.
enum StatusAuth { memuat, belumMasuk, masuk }

/// Keadaan konteks keanggotaan bimbel (`konteksSayaProvider`). Galat membaca konteks dilaporkan sebagai [ada]: halaman beranda
/// menampilkan galatnya dengan tombol "Coba lagi", daripada router menahan pengguna di layar memuat atau melemparnya ke `/daftar`.
enum StatusKonteks { memuat, tidakAda, ada }

/// [JenisProfil.gagal]: profil tidak terbaca (jaringan, rules). Bukan [JenisProfil.tidakAda]: pengguna lama tidak boleh dibawa ke
/// formulir profil kosong seolah akunnya baru. Layar memuat menampilkan galatnya dengan "Coba lagi".
enum JenisProfil { memuat, gagal, tidakAda, ada }

/// Keadaan profil akun (`penggunaProvider`). Pakai [StatusProfil.memuat], [StatusProfil.gagal], [StatusProfil.tidakAda], atau
/// `StatusProfil.ada(admin: ..., lengkap: ...)`.
class StatusProfil {
  const StatusProfil._(this.jenis, this.admin, this.lengkap);

  const StatusProfil.ada({required bool admin, bool lengkap = true}) : this._(JenisProfil.ada, admin, lengkap);

  static const memuat = StatusProfil._(JenisProfil.memuat, false, false);
  static const gagal = StatusProfil._(JenisProfil.gagal, false, false);
  static const tidakAda = StatusProfil._(JenisProfil.tidakAda, false, false);

  final JenisProfil jenis;

  /// Hanya berarti bila [jenis] adalah [JenisProfil.ada].
  final bool admin;

  /// `periksaProfil` kosong. Hanya berarti bila [jenis] adalah [JenisProfil.ada].
  final bool lengkap;

  @override
  bool operator ==(Object other) => other is StatusProfil && other.jenis == jenis && other.admin == admin && other.lengkap == lengkap;

  @override
  int get hashCode => Object.hash(jenis, admin, lengkap);

  @override
  String toString() => jenis == JenisProfil.ada ? 'StatusProfil.ada(admin: $admin, lengkap: $lengkap)' : 'StatusProfil.${jenis.name}';
}

/// Halaman gerbang: tempat pengguna ditahan sampai syaratnya terpenuhi. Mereka membawa tujuan asli lewat parameter `ke`.
const Set<String> _halamanGerbang = {'/masuk', '/memuat', '/verifikasi-email', '/lengkapi-profil'};

/// Panjang maksimum `ke` yang diterima.
const int panjangKeMaks = 500;

/// Awalan jalur yang hanya untuk anggota program (admin boleh semuanya). `/konsultasi` tidak termasuk: peserta seminar tanpa
/// keanggotaan juga membukanya (A-179), dan halamannya menjaga sendiri.
const List<String> _awalanAnggota = ['/beranda', '/jadwal', '/perpustakaan', '/peringkat', '/soal-saya', '/pertemuan'];

/// Jalur tanpa garis miring penutup (kecuali `/`) dan tanpa query.
String _jalur(Uri lokasi) {
  final p = lokasi.path.isEmpty ? '/' : lokasi.path;
  return p.length > 1 && p.endsWith('/') ? p.substring(0, p.length - 1) : p;
}

bool _awalan(String jalur, String awalan) => jalur == awalan || jalur.startsWith('$awalan/');

/// Tujuan kembali dari alamat halaman gerbang (`?ke=`), utuh dengan query-nya.
///
/// Peramban menampilkan `/masuk?ke=/absen?p=X&s=Y&k=Z` tanpa pengodean. Bila halaman itu dimuat ulang atau alamatnya disalin,
/// `s` dan `k` terbaca sebagai parameter halaman masuk, dan peserta mendarat di halaman absen tanpa pertemuan dan tokennya.
/// Halaman gerbang tidak punya parameter lain, jadi sisanya dikembalikan ke tujuannya.
String? keDariAlamat(Uri alamat) {
  final ke = alamat.queryParameters['ke'];
  if (ke == null || !ke.contains('?')) return ke;
  final sisa = {...alamat.queryParametersAll}..remove('ke');
  final tujuan = Uri.tryParse(ke);
  if (sisa.isEmpty || tujuan == null) return ke;
  return tujuan.replace(queryParameters: {...tujuan.queryParametersAll, ...sisa}).toString();
}

/// Apakah [ke] aman dipakai sebagai tujuan kembali (cegah open redirect dan putaran gerbang).
///
/// Syarat: diawali `/` tetapi bukan `//`; tanpa `\`, karakter kontrol, atau skema (`://`, atau `:` sebelum `/` pertama);
/// bukan halaman gerbang (`/masuk`, `/memuat`, `/lengkapi-profil`, `/verifikasi-email`); panjang paling banyak [panjangKeMaks].
bool layak(String? ke) {
  if (ke == null || ke.isEmpty || ke.length > panjangKeMaks) return false;
  if (!ke.startsWith('/') || ke.startsWith('//')) return false;
  if (ke.contains(r'\')) return false;
  for (final unit in ke.codeUnits) {
    // Peramban membuang tab dan baris baru di dalam URL, jadi `/\t/evil.com` bisa menjadi `//evil.com`.
    if (unit < 0x20 || unit == 0x7f) return false;
  }
  if (ke.contains('://')) return false;
  final titikDua = ke.indexOf(':');
  final garis = ke.indexOf('/');
  if (titikDua != -1 && titikDua < garis) return false;
  final uri = Uri.tryParse(ke);
  if (uri == null) return false;
  // Bentuk ter-encode yang menjadi `//` atau `\` setelah didekode.
  try {
    final dekode = Uri.decodeComponent(uri.path);
    if (dekode.startsWith('//') || dekode.contains(r'\')) return false;
  } on FormatException {
    return false;
  }
  return !_halamanGerbang.contains(_jalur(uri));
}

/// Alamat [halaman] dengan tujuan [tujuan] terbawa (hanya bila layak dan bukan `/`).
String _gerbang(String halaman, String? tujuan) =>
    layak(tujuan) && tujuan != '/' ? '$halaman?ke=${Uri.encodeComponent(tujuan!)}' : halaman;

/// Tentukan ke mana [lokasi] harus dialihkan, atau null bila boleh tetap di sana.
///
/// Urutan: `/cbt` ke `/`; `/v` (verifikasi sertifikat) selalu boleh; tunggu login dan profil (dan konteks untuk non-admin); belum masuk ke `/masuk`; email belum
/// terverifikasi ke `/verifikasi-email`; profil belum ada, atau belum lengkap untuk non-admin, ke `/lengkapi-profil` (hanya
/// `/data-saya` yang tetap terbuka); keluar dari halaman gerbang ke tujuan asli (`ke`) bila layak; `/` ke beranda menurut
/// peran, dan `/beranda` admin ke panel admin; lalu pembatasan rute admin dan rute khusus anggota.
///
/// Akun tanpa program yang membuka rute khusus anggota dialihkan ke `/daftar?ke=<alamatnya>`, supaya halaman itu bisa menjelaskan
/// sebabnya, dan supaya ganti akun atau memuat ulang mengantar ke halaman yang diminta. `/beranda` tidak dibawa: itu halaman bawaan,
/// bukan tautan yang diminta orang.
///
/// [ingatTujuan] false (sesudah tombol Keluar) membuat halaman masuk tidak membawa `ke`: akun berikutnya tidak boleh dibawa
/// ke halaman terakhir akun sebelumnya.
String? tentukanRedirect({
  required Uri lokasi,
  required StatusAuth auth,
  required bool perluVerifikasiEmail,
  required StatusProfil profil,
  required StatusKonteks konteks,
  bool ingatTujuan = true,
}) {
  final di = _jalur(lokasi);

  // Alamat lama portal CBT.
  if (_awalan(di, '/cbt')) return '/';

  // Verifikasi sertifikat publik (QR tercetak): tanpa login, profil, atau konteks. Tidak pernah dialihkan.
  if (_awalan(di, '/v')) return null;

  final gerbang = _halamanGerbang.contains(di);
  final ke = keDariAlamat(lokasi);
  // Dari halaman gerbang, dan dari `/daftar` hasil pengalihan, yang diingat adalah tujuan aslinya, bukan halaman itu sendiri.
  final tujuan = gerbang || (di == '/daftar' && layak(ke)) ? ke : lokasi.toString();

  if (auth == StatusAuth.memuat || (auth == StatusAuth.masuk && (profil.jenis == JenisProfil.memuat || profil.jenis == JenisProfil.gagal))) {
    return di == '/memuat' ? null : '/memuat?ke=${Uri.encodeComponent(layak(tujuan) ? tujuan! : '/')}';
  }

  if (auth == StatusAuth.belumMasuk) return di == '/masuk' ? null : _gerbang('/masuk', ingatTujuan ? tujuan : null);

  if (perluVerifikasiEmail) return di == '/verifikasi-email' ? null : _gerbang('/verifikasi-email', tujuan);

  // Profil wajib ada dan lengkap untuk memakai portal (A-161). Data saya tetap terbuka: melihat data dan menghapus akun tidak
  // boleh bersyarat mengisi data baru (A-193).
  final admin = profil.admin;
  if (profil.jenis == JenisProfil.tidakAda || (!admin && !profil.lengkap)) {
    if (di == '/lengkapi-profil' || di == '/data-saya') return null;
    // Dibuka langsung atau dimuat ulang, Data saya datang sebagai tujuan halaman gerbang lain.
    if (gerbang && layak(ke) && _jalur(Uri.parse(ke!)) == '/data-saya') return ke;
    return _gerbang('/lengkapi-profil', tujuan);
  }

  // Non-admin menunggu konteks keanggotaan supaya keputusan di bawah tidak berkedip ke `/daftar`.
  if (!admin && konteks == StatusKonteks.memuat) {
    return di == '/memuat' ? null : '/memuat?ke=${Uri.encodeComponent(layak(tujuan) ? tujuan! : '/')}';
  }

  // Gerbang sudah lolos: kembali ke tujuan asli.
  if (gerbang) return layak(ke) ? ke : '/';

  final anggota = konteks == StatusKonteks.ada;
  final rumah = anggota ? '/beranda' : '/daftar';

  if (di == '/') return admin ? '/admin/program' : rumah;
  // Beranda admin adalah panel admin, juga bila akunnya terdaftar di sebuah program.
  if (admin && di == '/beranda') return '/admin/program';
  if (!admin && _awalan(di, '/admin')) return rumah;
  if (!admin && !anggota && _awalanAnggota.any((a) => _awalan(di, a))) return _awalan(di, '/beranda') ? '/daftar' : _gerbang('/daftar', lokasi.toString());
  return null;
}
