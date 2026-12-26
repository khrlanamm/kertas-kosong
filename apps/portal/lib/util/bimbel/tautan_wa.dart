import '../profil.dart';

// Tautan WhatsApp untuk tombol "Chat WhatsApp" di direktori Konsultasi Jurusan. Murni supaya bisa diuji unit.

/// Gelar yang sering ditulis tanpa titik di depan nama.
const Set<String> _gelar = {'dr', 'drg', 'drh', 'drs', 'dra', 'prof', 'ir', 'hj', 'kh', 'moh', 'muh'};

/// Nama sapaan dari [nama]: kata pertama yang bukan gelar atau singkatan, tanpa koma dan yang menempel di belakangnya. "Dr. Maya
/// Sari" menjadi "Maya", "M.Rizky" menjadi "Rizky", "Budi,S.Pd" menjadi "Budi". Bila semua katanya singkatan, [nama] utuh; kosong
/// bila nama kosong.
String namaDepan(String nama) {
  final utuh = nama.trim();
  for (var kata in utuh.split(RegExp(r'\s+'))) {
    kata = kata.split(',').first;
    if (kata.endsWith('.')) continue;
    // "M.Rizky": yang di depan titik terakhir adalah singkatan.
    kata = kata.substring(kata.lastIndexOf('.') + 1);
    if (kata.length > 1 && !_gelar.contains(kata.toLowerCase())) return kata;
  }
  return utuh;
}

/// Pesan pembuka yang masih bisa diubah pengguna di WhatsApp sebelum dikirim.
///
/// Contoh: "Halo Kak Rina, saya Budi, peserta Bimbel UTBK 2027. Saya ingin bertanya tentang jurusan Teknik Sipil di
/// Universitas Gadjah Mada." Bagian yang kosong dilewati supaya kalimatnya tetap wajar.
String pesanPembukaWa({
  required String namaAlumni,
  required String namaSaya,
  required String peran,
  required String judulProgram,
  required String jurusan,
  required String kampus,
}) {
  final sapaan = namaDepan(namaAlumni);
  final saya = namaDepan(namaSaya);
  final identitas = [peran.trim(), judulProgram.trim()].where((s) => s.isNotEmpty).join(' ');
  final buka = [
    sapaan.isEmpty ? 'Halo Kak' : 'Halo Kak $sapaan',
    if (saya.isNotEmpty) 'saya $saya',
    if (identitas.isNotEmpty) identitas,
  ].join(', ');
  final j = jurusan.trim();
  final k = kampus.trim();
  final tanya = j.isEmpty
      ? 'Saya ingin bertanya tentang kampus dan jurusan.'
      : k.isEmpty
      ? 'Saya ingin bertanya tentang jurusan $j.'
      : 'Saya ingin bertanya tentang jurusan $j di $k.';
  return '$buka. $tanya';
}

/// `https://wa.me/...?text=...` dari nomor bentuk apa pun yang diterima [normalNoHpProfil]: `08...` menjadi `62...`,
/// nomor luar negeri `+<kode negara>...` tanpa tanda tambahnya. Null bila nomornya tidak sah.
Uri? tautanWa(String noWa, {String pesan = ''}) {
  final n = normalNoHpProfil(noWa);
  if (n == null) return null;
  return Uri(
    scheme: 'https',
    host: 'wa.me',
    path: n.startsWith('+') ? '/${n.substring(1)}' : '/62${n.substring(1)}',
    // `encodeComponent` (spasi = %20), bukan `queryParameters` (spasi = +), supaya pesan pasti terbaca utuh.
    query: pesan.isEmpty ? null : 'text=${Uri.encodeComponent(pesan)}',
  );
}

// ---------------------------------------------------------------------------------------------------------------------------
// Kontak alumni lain (A-180): email, Instagram, TikTok. Semua opsional; normalisasi dipakai form admin, tautan dipakai kartu.

final RegExp _emailAlumni = RegExp(r'^[^\s@]{1,64}@[^\s@]+\.[^\s@]+$');
final RegExp _tiktokAlumni = RegExp(r'^[a-z0-9._]{2,24}$');
final RegExp _tautanTiktok = RegExp(r'^(?:https?://)?(?:www\.|m\.)?tiktok\.com/@([^/?#]+)');

/// Email alumni: dipangkas dan huruf kecil. Null bila tidak sah.
String? normalEmailAlumni(Object? v) {
  if (v is! String) return null;
  final n = v.trim().toLowerCase();
  return n.length <= 120 && _emailAlumni.hasMatch(n) ? n : null;
}

/// Username TikTok alumni tanpa `@`, huruf kecil. Menerima `@nama` atau tautan profil yang ditempel. Null bila tidak sah.
String? normalTiktokAlumni(Object? v) {
  if (v is! String) return null;
  var n = v.trim().toLowerCase();
  n = _tautanTiktok.firstMatch(n)?.group(1) ?? n;
  if (n.startsWith('@')) n = n.substring(1);
  return _tiktokAlumni.hasMatch(n) ? n : null;
}

/// `mailto:` dengan subjek dan isi pesan pembuka. Null bila email tidak sah.
Uri? tautanEmail(String email, {String subjek = '', String pesan = ''}) {
  final n = normalEmailAlumni(email);
  if (n == null) return null;
  final q = [
    if (subjek.isNotEmpty) 'subject=${Uri.encodeComponent(subjek)}',
    if (pesan.isNotEmpty) 'body=${Uri.encodeComponent(pesan)}',
  ].join('&');
  return Uri.parse('mailto:$n${q.isEmpty ? '' : '?$q'}');
}

/// Halaman profil Instagram. Null bila username tidak sah.
Uri? tautanInstagram(String username) {
  final n = normalInstagramProfil(username);
  return n == null ? null : Uri.https('www.instagram.com', '/$n/');
}

/// Halaman profil TikTok. Null bila username tidak sah.
Uri? tautanTiktok(String username) {
  final n = normalTiktokAlumni(username);
  return n == null ? null : Uri.https('www.tiktok.com', '/@$n');
}
