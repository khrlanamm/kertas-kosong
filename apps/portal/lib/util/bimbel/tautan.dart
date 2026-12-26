import '../../data/bimbel/kontrak.dart';

/// Pembantu tautan program bimbel (kontrak bagian 3). Padanan Dart dari `uraiTautanHttps`, `tautanMeetValid`,
/// `tautanRekamanValid`, `tautanMateriValid`, `tautanAbstrakValid`, dan `bukanTautanRapat` di `skema.ts`.
/// Semua fungsi murni; masukan bertipe `Object?` supaya nilai bukan teks (null, angka) ditolak, bukan melempar.
/// Acuan perilaku: `functions/test/fixtures/bimbel/vektor-tautan.json`.

final RegExp _karakterTautan = RegExp(Kontrak.polaKarakterTautan);
final RegExp _terlarang = RegExp(Kontrak.polaKarakterTautanTerlarang);
final RegExp _host = RegExp(Kontrak.polaHostTautan);
final RegExp _hostAngka = RegExp(Kontrak.polaHostSemuaAngka);
final RegExp _punycode = RegExp(Kontrak.polaHostPunycode);
final RegExp _rapat = RegExp(Kontrak.polaTautanRapatAbaikanKapital, caseSensitive: false);
final RegExp _pemisahHost = RegExp(r'[/?#]');
final RegExp _queryAtauFragmen = RegExp(r'[?#]');

// Untuk [rapikanTautan]: yang biasa mengapit tautan di dalam kalimat.
final RegExp _spasi = RegExp(r'\s+');
final RegExp _pembuka = RegExp(r'''^[<(\["'“‘]+''');
final RegExp _penutup = RegExp(r'''[>)\]"'”’.,;:!?]+$''');
final RegExp _skema = RegExp('^https?://', caseSensitive: false);

/// Label terakhir berupa angka (desimal atau oktal) atau berawalan `0x`.
final RegExp _labelAkhirAngka = RegExp(r'(^|\.)(0x[0-9a-f]*|[0-9]+)$', caseSensitive: false);

/// Peramban (aturan WHATWG) membaca host yang label terakhirnya angka atau berawalan `0x` sebagai alamat IPv4, mis.
/// `0x7f.0.0.1` menjadi 127.0.0.1 dan `127.1` juga. Host seperti itu tidak boleh jadi tautan. Pemeriksaan ini hanya ada di
/// sisi klien: pola server (`polaHostSemuaAngka` di `skema.ts`) hanya menolak host yang seluruhnya angka dan titik.
bool hostBerbentukAngka(String host) => _labelAkhirAngka.hasMatch(host);

/// Bagian tautan https yang lolos pemeriksaan bentuk dasar.
/// [jalur] dimulai dari `/` pertama setelah host (jalur, query, fragmen); kosong bila tidak ada.
typedef TautanUrai = ({String host, String jalur});

/// Pemeriksaan bentuk dasar SEMUA tautan: hanya ASCII tercetak (0x21..0x7e), tanpa `\ " < > ` ``, awalan `https://`
/// huruf kecil, host berupa nama DNS huruf kecil dengan minimal satu titik (tanpa `@`, port, `%`, titik di akhir,
/// alamat angka termasuk bentuk `0x7f.0.0.1`, label `xn--`), panjang paling banyak [maks] (UTF-16, sama dengan `.length` JS).
TautanUrai? uraiTautanHttps(Object? v, {int maks = Kontrak.batasTautanMaks}) {
  if (v is! String || v.isEmpty || v.length > maks) return null;
  if (!_karakterTautan.hasMatch(v) || _terlarang.hasMatch(v)) return null;
  const awalan = 'https://';
  if (!v.startsWith(awalan)) return null;
  final sisa = v.substring(awalan.length);
  final batas = sisa.indexOf(_pemisahHost);
  final host = batas < 0 ? sisa : sisa.substring(0, batas);
  final jalur = batas >= 0 && sisa[batas] == '/' ? sisa.substring(batas) : '';
  if (!_host.hasMatch(host) || _hostAngka.hasMatch(host) || hostBerbentukAngka(host) || _punycode.hasMatch(host)) return null;
  return (host: host, jalur: jalur);
}

/// Nama host tautan https yang sah, atau null. Dipakai layar untuk menampilkan tujuan tautan sebelum dibuka.
String? hostDari(Object? url) => uraiTautanHttps(url)?.host;

/// `https://` apa saja, tanpa kredensial, panjang <= [maks].
bool tautanHttps(Object? v, {int maks = Kontrak.batasTautanMaks}) => uraiTautanHttps(v, maks: maks) != null;

/// Tautan materi: `tautanHttps` yang bukan tautan rapat, sebab materi tetap terbuka sesudah kelas selesai. Tidak boleh kosong.
bool tautanMateriValid(Object? v) => tautanHttps(v, maks: Kontrak.batasMateriUrlMaks) && bukanTautanRapat(v);

/// Tautan abstrak opsional: kosong atau `tautanHttps`.
bool tautanAbstrakValid(Object? v) => v == '' || tautanHttps(v);

bool _hostMeet(String host) => Kontrak.hostMeetTepat.contains(host) || Kontrak.hostMeetAkhiran.any(host.endsWith);

/// Tautan Meet: `meet.google.com`, `zoom.us`, atau `*.zoom.us`. Tidak boleh kosong.
bool tautanMeetValid(Object? v) {
  final u = uraiTautanHttps(v);
  return u != null && _hostMeet(u.host);
}

/// Tautan rekaman: kosong boleh; host Meet (`meet.google.com`) ditolak karena tidak ada di daftar host rekaman;
/// `zoom.us` dan `*.zoom.us` hanya dengan jalur `/rec/...`.
bool tautanRekamanValid(Object? v) {
  if (v == '') return true;
  final u = uraiTautanHttps(v);
  if (u == null) return false;
  if (Kontrak.hostRekamanTepat.contains(u.host)) return true;
  final zoom = u.host == Kontrak.hostRekamanZoom || u.host.endsWith('.${Kontrak.hostRekamanZoom}');
  return zoom &&
      u.jalur.startsWith(Kontrak.hostRekamanZoomAwalanJalur) &&
      u.jalur.length > Kontrak.hostRekamanZoomAwalanJalur.length;
}

/// Jalur tautan https yang sah, tanpa query dan fragmen; kosong bila tautannya tidak sah.
String _jalurSaja(Object? url) => (uraiTautanHttps(url)?.jalur ?? '').split(_queryAtauFragmen).first;

/// Tautan rapat yang sah menuju satu ruang, bukan halaman depan Google Meet atau Zoom. Hanya diperiksa saat tautannya disimpan:
/// server menerima keduanya, dan tautan lama tanpa ruang tetap bisa dibuka.
bool meetPunyaRuang(Object? url) => !const {'', '/', '/new', '/landing'}.contains(_jalurSaja(url));

/// Tautan rekaman yang sah menuju satu berkas atau video, bukan halaman depan situsnya. Diperiksa seperti [meetPunyaRuang].
bool rekamanPunyaBerkas(Object? url) => _jalurSaja(url).length > 1;

/// Tempelan [masukan] yang dirapikan menjadi tautan yang lolos [sah]. Aplikasi Google Meet menyalin tautannya tanpa `https://`,
/// undangan Kalender dan Zoom berupa satu paragraf, dan browser ponsel memberi alamat `m.youtube.com`.
///
/// Potongan pertama yang lolos [sah] yang dipakai. Bila tidak ada, masukannya dikembalikan (dipangkas), jadi tetap ditolak seperti
/// biasa. Tidak untuk tautan yang host-nya bebas (materi): di sana kata apa saja akan menjadi tautan.
String rapikanTautan(String masukan, {required bool Function(Object?) sah}) {
  final utuh = masukan.trim();
  if (sah(utuh)) return utuh;
  for (final potongan in utuh.split(_spasi)) {
    final isi = potongan.replaceFirst(_pembuka, '').replaceFirst(_penutup, '').replaceFirst(_skema, '');
    final batas = isi.indexOf(_pemisahHost);
    final host = (batas < 0 ? isi : isi.substring(0, batas)).toLowerCase();
    final tautan = 'https://${host == 'm.youtube.com' ? 'www.youtube.com' : host}${batas < 0 ? '' : isi.substring(batas)}';
    if (sah(tautan)) return tautan;
  }
  return utuh;
}

/// Catatan pertemuan serta judul, tautan, dan teks materi ditolak bila memuat tautan rapat (pengurangan risiko, bukan jaminan).
bool bukanTautanRapat(Object? v) => v is String && !_rapat.hasMatch(v);
