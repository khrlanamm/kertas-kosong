/// Satu sel CSV berpemisah titik koma.
///
/// Sel yang diawali `= + - @`, tab, CR, atau LF diberi tanda petik tunggal. Isinya bisa berasal dari
/// data yang diketik peserta, dan Excel menjalankan teks seperti itu sebagai rumus. CR dan LF di
/// tengah teks membuat selnya dikutip supaya tidak memulai baris baru.
String selCsv(Object? v) {
  // Angka (termasuk negatif) ditulis apa adanya: perlindungan rumus hanya untuk teks.
  if (v is num) return '$v';
  final teks = '${v ?? ''}';
  final aman = teks.startsWith(RegExp('[=+\\-@\t\r\n]')) ? "'$teks" : teks;
  return aman.contains(RegExp('[",;\r\n]')) ? '"${aman.replaceAll('"', '""')}"' : aman;
}

/// Nomor yang hanya berisi angka dikelompokkan per empat supaya Excel dan Sheets membacanya sebagai teks: nol di depan
/// tidak hilang dan nomor panjang tidak menjadi 8,1E+11. Dipakai untuk nomor WhatsApp dan jawaban teks formulir, yang bisa berisi
/// NISN, NIK, atau nomor orang tua. Angka pendek seperti nilai tetap apa adanya.
String nomorUntukCsv(String nomor) => RegExp(r'^\d{6,}$').hasMatch(nomor) ? nomor.replaceAllMapped(RegExp(r'\d{4}(?=\d)'), (m) => '${m[0]} ') : nomor;

/// Gabungkan baris menjadi isi berkas CSV.
String barisCsv(Iterable<List<Object?>> baris) => baris.map((r) => r.map(selCsv).join(';')).join('\n');
