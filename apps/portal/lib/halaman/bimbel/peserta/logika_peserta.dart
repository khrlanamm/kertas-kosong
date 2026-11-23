import '../../../data/bimbel/model_kelas.dart';

// Aturan murni untuk beranda peserta: memilih pertemuan, jendela Meet, kelas lain, dan rekaman. Semua waktu berasal dari
// jam server yang dioper pemanggil; tidak ada akses jam perangkat di sini.

/// Tombol Meet aktif mulai sekian menit sebelum kelas dimulai.
const Duration jendelaMeetSebelum = Duration(minutes: 15);

/// Jumlah rekaman yang ditampilkan di beranda.
const int jumlahRekamanBeranda = 5;

/// Jumlah pertemuan berikutnya yang ditampilkan di beranda.
const int jumlahJadwalTerdekat = 3;

/// Kelas sedang berlangsung: `mulai <= sekarang < selesai`. Tanpa jadwal lengkap selalu false.
bool sedangBerlangsung(Pertemuan p, DateTime sekarang) {
  final a = p.mulai;
  final b = p.selesai;
  if (a == null || b == null) return false;
  return !sekarang.isBefore(a) && sekarang.isBefore(b);
}

/// Awal jendela Meet (`mulai - 15 menit`), atau null tanpa jadwal.
DateTime? awalMeet(Pertemuan p) => p.mulai?.subtract(jendelaMeetSebelum);

/// Tombol Meet aktif dari 15 menit sebelum mulai sampai selesai (akhir eksklusif).
bool meetAktif(Pertemuan p, DateTime sekarang) {
  final awal = awalMeet(p);
  final akhir = p.selesai;
  if (awal == null || akhir == null) return false;
  return !sekarang.isBefore(awal) && sekarang.isBefore(akhir);
}

/// Pertemuan yang masih relevan: belum selesai, atau absennya masih terbuka.
bool _belumSelesai(Pertemuan p, DateTime sekarang) {
  final s = p.status(sekarang);
  return s == StatusPertemuan.terjadwal || s == StatusPertemuan.absenTerbuka;
}

int _urutMulai(Pertemuan a, Pertemuan b) {
  final c = a.mulai!.compareTo(b.mulai!);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Pertemuan kelas sendiri: [utama] untuk kartu "Pertemuan berikutnya" dan [berikutnya] untuk daftar terdekat.
/// [adaPertemuan] true bila kelas punya pertemuan terjadwal (membedakan "belum ada jadwal" dari "semua sudah selesai").
typedef RencanaPertemuan = ({Pertemuan? utama, List<Pertemuan> berikutnya, bool adaPertemuan});

/// Pilih pertemuan utama kelas [kelas]: yang sedang berlangsung dulu, lalu yang absennya masih terbuka, lalu yang paling
/// dekat. Sisanya (urut menurut waktu mulai, paling banyak [jumlahJadwalTerdekat]) menjadi daftar berikutnya.
RencanaPertemuan rencanaKelasSendiri(List<Pertemuan> semua, String kelas, DateTime sekarang) {
  final milik = [
    for (final p in semua)
      if (p.kelas == kelas && p.mulai != null) p,
  ];
  final aktif = [
    for (final p in milik)
      if (_belumSelesai(p, sekarang)) p,
  ]..sort(_urutMulai);
  int peringkat(Pertemuan p) => sedangBerlangsung(p, sekarang) ? 0 : (p.absenTerbuka(sekarang) ? 1 : 2);
  final urut = [...aktif]..sort((a, b) {
    final c = peringkat(a).compareTo(peringkat(b));
    return c != 0 ? c : _urutMulai(a, b);
  });
  final utama = urut.isEmpty ? null : urut.first;
  final berikutnya = [
    for (final p in aktif)
      if (p.id != utama?.id) p,
  ].take(jumlahJadwalTerdekat).toList();
  return (utama: utama, berikutnya: berikutnya, adaPertemuan: milik.isNotEmpty);
}

/// Pertemuan kelas LAIN yang sedang berlangsung atau absennya terbuka, menurut waktu mulai.
List<Pertemuan> kelasLainBerlangsung(List<Pertemuan> semua, String kelasSaya, DateTime sekarang) {
  return [
    for (final p in semua)
      if (p.kelas != kelasSaya && p.mulai != null && (sedangBerlangsung(p, sekarang) || p.absenTerbuka(sekarang))) p,
  ]..sort(_urutMulai);
}

/// Rekaman terbaru semua kelas: `linkRekaman` tidak kosong dan lolos [sah], terbaru dulu (menurut selesai, lalu mulai;
/// tanpa jadwal paling akhir), paling banyak [maks].
List<Pertemuan> rekamanTerbaru(List<Pertemuan> semua, {required bool Function(String url) sah, int maks = jumlahRekamanBeranda}) {
  final berisi = [
    for (final p in semua)
      if (p.adaRekaman && sah(p.linkRekaman)) p,
  ];
  DateTime? kunci(Pertemuan p) => p.selesai ?? p.mulai;
  berisi.sort((a, b) {
    final x = kunci(a);
    final y = kunci(b);
    if (x == null && y == null) return a.id.compareTo(b.id);
    if (x == null) return 1;
    if (y == null) return -1;
    final c = y.compareTo(x);
    return c != 0 ? c : a.id.compareTo(b.id);
  });
  return berisi.take(maks).toList();
}

/// Tautan Meet pertemuan [id] dari daftar [meet]; null bila belum ada.
Meet? meetUntuk(List<Meet> meet, String id) {
  for (final m in meet) {
    if (m.id == id) return m;
  }
  return null;
}

/// Teks hitung mundur: hari dan jam bila lebih dari sehari, selain itu hasil [format] ("jam:menit:detik" atau "menit:detik").
String teksHitungMundur(Duration sisa, String Function(Duration) format) {
  if (sisa.inHours >= 24) {
    final hari = sisa.inDays;
    final jam = sisa.inHours.remainder(24);
    return jam == 0 ? '$hari hari' : '$hari hari $jam jam';
  }
  return format(sisa);
}
