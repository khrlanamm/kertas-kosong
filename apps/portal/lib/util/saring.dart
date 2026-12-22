// Pencarian teks bebas untuk daftar di portal (program, tryout, pengguna, kabar, sertifikat). Murni (tanpa Flutter) supaya
// bisa diuji unit. Aturannya sama dengan pencarian alumni: tidak membedakan huruf besar-kecil, spasi dirapikan, dan setiap
// kata kueri harus muncul di salah satu kolom.

final RegExp _spasi = RegExp(r'\s+');

/// Tanda petik di nama (Nur'aini) diabaikan: orang mencari tanpa petik, dan papan ketik iPhone mengetik petik lengkung.
final RegExp _petik = RegExp("['`\u2018\u2019\u02bc]");

/// Huruf kecil, tepi dipangkas, spasi berulang menjadi satu, tanpa tanda petik.
String normalCari(String v) => v.trim().replaceAll(_petik, '').replaceAll(_spasi, ' ').toLowerCase();

/// Cocok bila setiap kata di [kueri] muncul di salah satu [kolom]. Kueri kosong selalu cocok; kolom null dilewati.
bool cocokCari(Iterable<String?> kolom, String kueri) {
  final kata = normalCari(kueri).split(' ').where((k) => k.isNotEmpty).toList();
  if (kata.isEmpty) return true;
  final teks = normalCari([for (final k in kolom) ?k].join(' '));
  return kata.every(teks.contains);
}
