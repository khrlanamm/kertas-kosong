import 'validasi.dart';

// Tautan WhatsApp untuk tombol "Chat WhatsApp" di direktori Konsultasi Jurusan. Murni supaya bisa diuji unit.

/// Kata pertama dari [nama]; kosong bila nama kosong.
String namaDepan(String nama) {
  final kata = nama.trim().split(RegExp(r'\s+'));
  return kata.isEmpty ? '' : kata.first;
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

/// `https://wa.me/62...?text=...` dari nomor bentuk apa pun yang diterima [normalNoHp]; null bila nomornya tidak sah.
Uri? tautanWa(String noWa, {String pesan = ''}) {
  final n = normalNoHp(noWa);
  if (n == null) return null;
  return Uri(
    scheme: 'https',
    host: 'wa.me',
    path: '/62${n.substring(1)}',
    // `encodeComponent` (spasi = %20), bukan `queryParameters` (spasi = +), supaya pesan pasti terbaca utuh.
    query: pesan.isEmpty ? null : 'text=${Uri.encodeComponent(pesan)}',
  );
}
