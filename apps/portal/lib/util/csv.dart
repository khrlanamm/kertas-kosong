/// Satu sel CSV berpemisah titik koma.
///
/// Sel yang diawali `= + - @`, tab, atau CR diberi tanda petik tunggal. Isinya bisa berasal dari
/// data yang diketik peserta, dan Excel menjalankan teks seperti itu sebagai rumus.
String selCsv(Object? v) {
  // Angka (termasuk negatif) ditulis apa adanya: perlindungan rumus hanya untuk teks.
  if (v is num) return '$v';
  final teks = '${v ?? ''}';
  final aman = teks.startsWith(RegExp('[=+\\-@\t\r]')) ? "'$teks" : teks;
  return aman.contains(RegExp('[",;\n]')) ? '"${aman.replaceAll('"', '""')}"' : aman;
}

/// Gabungkan baris menjadi isi berkas CSV.
String barisCsv(Iterable<List<Object?>> baris) => baris.map((r) => r.map(selCsv).join(';')).join('\n');
