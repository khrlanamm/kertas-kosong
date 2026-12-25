// Pencarian teks bebas untuk daftar di portal (program, tryout, pengguna, kabar, sertifikat). Murni (tanpa Flutter) supaya
// bisa diuji unit. Aturannya sama dengan pencarian alumni: tidak membedakan huruf besar-kecil, spasi dirapikan, dan setiap
// kata kueri harus muncul di salah satu kolom. Tanda petik dan aksen juga diabaikan.

final RegExp _spasi = RegExp(r'\s+');

/// Tanda petik di nama (Nur'aini) diabaikan: orang mencari tanpa petik, dan papan ketik iPhone mengetik petik lengkung.
final RegExp _petik = RegExp("['`\u2018\u2019\u02bc]");

/// Huruf Latin beraksen menurut huruf dasarnya.
const Map<String, String> _beraksen = {
  'a': 'àáâãäåāăą',
  'ae': 'æ',
  'c': 'çćč',
  'd': 'ďđð',
  'e': 'èéêëēėęě',
  'g': 'ğ',
  'i': 'ìíîïīįı',
  'l': 'ł',
  'n': 'ñńň',
  'o': 'òóôõöøōő',
  'oe': 'œ',
  'r': 'ř',
  's': 'śşšș',
  'ss': 'ß',
  't': 'ťţț',
  'u': 'ùúûüūůű',
  'y': 'ýÿ',
  'z': 'źżž',
};

final Map<String, String> _hurufDasar = {
  for (final MapEntry(key: dasar, value: huruf) in _beraksen.entries)
    for (final h in huruf.split('')) h: dasar,
};

final RegExp _aksen = RegExp('[${_hurufDasar.keys.join()}\u0300-\u036f]');

/// Huruf beraksen diganti huruf dasarnya: "josé" menjadi "jose". [v] sudah huruf kecil. Tanda gabung (U+0300 sampai U+036F)
/// dibuang, karena nama yang ditempel dari iPhone bisa berbentuk huruf ditambah tanda.
String tanpaAksen(String v) => v.replaceAllMapped(_aksen, (m) => _hurufDasar[m[0]] ?? '');

/// Huruf kecil, tepi dipangkas, spasi berulang menjadi satu, tanpa tanda petik dan aksen.
String normalCari(String v) => tanpaAksen(v.trim().replaceAll(_petik, '').replaceAll(_spasi, ' ').toLowerCase());

/// Urutan abjad menurut [normalCari], jadi "budi santoso" berada di dekat "Budi Santoso". Yang sama menurut aturan itu
/// diurutkan menurut tulisan aslinya; 0 hanya untuk nama yang persis sama.
int bandingNama(String a, String b) {
  final c = normalCari(a).compareTo(normalCari(b));
  return c != 0 ? c : a.compareTo(b);
}

/// Cocok bila setiap kata di [kueri] muncul di salah satu [kolom]. Kueri kosong selalu cocok; kolom null dilewati.
bool cocokCari(Iterable<String?> kolom, String kueri) {
  final kata = normalCari(kueri).split(' ').where((k) => k.isNotEmpty).toList();
  if (kata.isEmpty) return true;
  final teks = normalCari([for (final k in kolom) ?k].join(' '));
  return kata.every(teks.contains);
}
