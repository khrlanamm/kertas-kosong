import 'dart:math' as math;

/// Hitungan murni potongan persegi Foto Profil dan foto alumni (dialog "Potong foto"). Teruji di VM; pengolahan pikselnya
/// ada di `gambar_web.dart`.
///
/// Potongan disimpan sebagai pecahan, bukan piksel: [Potongan.x] pecahan lebar, [Potongan.y] pecahan tinggi, dan
/// [Potongan.sisi] pecahan sisi TERPENDEK gambar. Dialog memakai gambar pratinjau yang sudah diperkecil, sedangkan hasil
/// akhir dipotong dari berkas asli; dengan pecahan keduanya cocok, termasuk foto ponsel yang diputar browser menurut EXIF.
typedef Potongan = ({double x, double y, double sisi});

/// Sisi hasil Foto Profil dan foto alumni (piksel): ukuran postingan persegi Instagram.
const int sisiFotoPersegi = 1080;

/// Mutu JPEG hasil potongan (0..1). Lebih tinggi dari mutu bawaan karena foto dipakai untuk postingan.
const double mutuFotoPersegi = 0.9;

/// Sisi terpanjang gambar pratinjau untuk dialog potong (piksel). Cukup tajam untuk layar, ringan untuk dekode Flutter.
const int sisiPratinjauPotong = 1600;

/// Sisi potongan terkecil di berkas asli (piksel): batas perbesaran supaya hasil tidak terlalu kecil.
const int sisiPotongMin = 320;

/// Perbesaran terbesar di dialog potong.
const double perbesaranMaks = 4;

/// Sisi hasil di bawah angka ini diberi peringatan "kurang tajam untuk diposting".
const int sisiHasilLayak = 600;

/// Perbesaran terbesar untuk gambar dengan sisi terpendek [sisiTerpendek] piksel: sisi potongan tidak pernah di bawah
/// [sisiPotongMin] dan tidak lebih dari [perbesaranMaks]. Gambar yang sudah kecil tidak bisa diperbesar (1).
double perbesaranMaksUntuk(int? sisiTerpendek) {
  if (sisiTerpendek == null || sisiTerpendek <= sisiPotongMin) return 1;
  return math.min(perbesaranMaks, sisiTerpendek / sisiPotongMin);
}

/// Potongan awal: persegi terbesar, di tengah untuk foto lanskap, dan condong ke atas (seperempat sisa tinggi) untuk foto
/// potret supaya kepala tidak terpotong. Melempar [ArgumentError] bila ukuran tidak positif.
Potongan persegiAwal(int lebar, int tinggi) {
  _wajibPositif(lebar, tinggi);
  if (lebar >= tinggi) return (x: (lebar - tinggi) / 2 / lebar, y: 0, sisi: 1);
  return (x: 0, y: (tinggi - lebar) * 0.25 / tinggi, sisi: 1);
}

/// Jepit [p] supaya sah untuk gambar [lebar] x [tinggi]: sisi antara 1/[perbesaran] dan 1, dan persegi tidak keluar gambar.
Potongan jepitPotongan(Potongan p, int lebar, int tinggi, {double perbesaran = perbesaranMaks}) {
  _wajibPositif(lebar, tinggi);
  final terpendek = math.min(lebar, tinggi);
  final sisi = p.sisi.isFinite ? p.sisi.clamp(1 / math.max(1, perbesaran), 1.0).toDouble() : 1.0;
  final s = sisi * terpendek;
  final xMaks = (lebar - s) / lebar;
  final yMaks = (tinggi - s) / tinggi;
  final x = p.x.isFinite ? p.x.clamp(0.0, math.max(0.0, xMaks)).toDouble() : 0.0;
  final y = p.y.isFinite ? p.y.clamp(0.0, math.max(0.0, yMaks)).toDouble() : 0.0;
  return (x: x, y: y, sisi: sisi);
}

/// Geser [p] sejauh ([dx], [dy]) dalam pecahan sisi kotak potong (seret ke kanan = gambar ikut ke kanan, jadi potongan
/// bergeser ke kiri), lalu dijepit.
Potongan geserPotongan(Potongan p, double dx, double dy, int lebar, int tinggi, {double perbesaran = perbesaranMaks}) {
  _wajibPositif(lebar, tinggi);
  final s = p.sisi * math.min(lebar, tinggi);
  return jepitPotongan((x: p.x - dx * s / lebar, y: p.y - dy * s / tinggi, sisi: p.sisi), lebar, tinggi, perbesaran: perbesaran);
}

/// Ubah sisi [p] menjadi [sisiBaru] dengan titik fokus ([fx], [fy]) (pecahan kotak potong, 0..1) tetap di tempatnya, lalu
/// dijepit.
Potongan ubahSisiPotongan(
  Potongan p,
  double sisiBaru,
  int lebar,
  int tinggi, {
  double fx = 0.5,
  double fy = 0.5,
  double perbesaran = perbesaranMaks,
}) {
  _wajibPositif(lebar, tinggi);
  final terpendek = math.min(lebar, tinggi);
  final sisi = sisiBaru.clamp(1 / math.max(1, perbesaran), 1.0).toDouble();
  // Titik gambar (piksel) di bawah fokus sebelum dan sesudah perubahan harus sama.
  final ix = p.x * lebar + fx * p.sisi * terpendek;
  final iy = p.y * tinggi + fy * p.sisi * terpendek;
  return jepitPotongan(
    (x: (ix - fx * sisi * terpendek) / lebar, y: (iy - fy * sisi * terpendek) / tinggi, sisi: sisi),
    lebar,
    tinggi,
    perbesaran: perbesaran,
  );
}

/// Persegi [p] dalam piksel untuk gambar [lebar] x [tinggi] (dibulatkan, minimal 1 piksel, tidak keluar gambar).
({int x, int y, int sisi}) potonganPiksel(Potongan p, int lebar, int tinggi) {
  _wajibPositif(lebar, tinggi);
  final terpendek = math.min(lebar, tinggi);
  final s = (p.sisi * terpendek).round().clamp(1, terpendek);
  final x = (p.x * lebar).round().clamp(0, lebar - s);
  final y = (p.y * tinggi).round().clamp(0, tinggi - s);
  return (x: x, y: y, sisi: s);
}

/// Sisi hasil (piksel) untuk potongan bersisi [sisiSumber] piksel: paling besar [sisiMaks], tidak pernah diperbesar.
int sisiHasilPersegi(int sisiSumber, {int sisiMaks = sisiFotoPersegi}) => math.max(1, math.min(sisiSumber, sisiMaks));

void _wajibPositif(int lebar, int tinggi) {
  if (lebar <= 0 || tinggi <= 0) throw ArgumentError('Ukuran gambar harus positif.');
}
