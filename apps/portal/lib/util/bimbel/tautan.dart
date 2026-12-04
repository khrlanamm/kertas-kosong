import '../../data/bimbel/kontrak.dart';

/// Pembantu tautan program bimbel (kontrak bagian 3). Padanan Dart dari `uraiTautanHttps`, `tautanMeetValid`,
/// `tautanRekamanValid`, `tautanMateriValid`, `tautanAbstrakValid`, dan `bukanTautanRapat` di `skema.ts`.
/// Semua fungsi murni; masukan bertipe `Object?` supaya nilai bukan teks (null, angka) ditolak, bukan melempar.
/// Acuan perilaku: `functions/test/fixtures/bimbel/vektor-tautan.json` dan `vektor-tautan-sosmed.json`.

final RegExp _karakterTautan = RegExp(Kontrak.polaKarakterTautan);
final RegExp _terlarang = RegExp(Kontrak.polaKarakterTautanTerlarang);
final RegExp _host = RegExp(Kontrak.polaHostTautan);
final RegExp _hostAngka = RegExp(Kontrak.polaHostSemuaAngka);
final RegExp _punycode = RegExp(Kontrak.polaHostPunycode);
final RegExp _rapat = RegExp(Kontrak.polaTautanRapatAbaikanKapital, caseSensitive: false);
final RegExp _pemisahHost = RegExp(r'[/?#]');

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

/// Tautan materi: `tautanHttps` biasa (batas panjang materi). Tidak boleh kosong.
bool tautanMateriValid(Object? v) => tautanHttps(v, maks: Kontrak.batasMateriUrlMaks);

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

/// Catatan pertemuan dan teks materi ditolak bila memuat tautan rapat (pengurangan risiko, bukan jaminan).
bool bukanTautanRapat(Object? v) => v is String && !_rapat.hasMatch(v);

/// Tautan akun media sosial komunitas (`tautanSosmedValid`, A-124): host tepat milik [platform] (`instagram.com` atau
/// `youtube.com`, boleh dengan `www.`) dan jalur akun yang tidak kosong. [platform] adalah nilai platform di kontrak
/// (`Kontrak.platformSosmedInstagram` atau `Kontrak.platformSosmedYoutube`); nilai lain selalu ditolak.
bool tautanSosmedValid(String platform, Object? v) {
  final host = switch (platform) {
    Kontrak.platformSosmedInstagram => Kontrak.hostInstagram,
    Kontrak.platformSosmedYoutube => Kontrak.hostYoutube,
    _ => const <String>[],
  };
  final u = uraiTautanHttps(v);
  return u != null && host.contains(u.host) && u.jalur.length > 1;
}
