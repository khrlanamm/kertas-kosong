import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../util/bimbel/abstrak.dart';
import '../../../util/bimbel/jendela_meet.dart' show meetAktif;

// Aturan murni untuk beranda peserta: memilih pertemuan, kelas lain, kelas yang bisa dikejar, dan rekaman. Semua waktu berasal dari
// jam server yang dioper pemanggil; tidak ada akses jam perangkat di sini. Jendela Meet ada di util/bimbel/jendela_meet.dart (satu
// aturan untuk beranda, jadwal, dan halaman pertemuan), syarat kirim abstrak di util/bimbel/abstrak.dart.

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

/// Id pertemuan yang poinnya sudah tercatat untuk satu peserta: yang sudah ia absen, dan yang abstraknya sudah diterima (server menolak
/// absen sesudah itu). Di pertemuan ini tidak ada lagi yang perlu diabsen.
Set<String> pertemuanSudahTercatat(List<Absen> absen, List<Abstrak> abstrak) => {
  for (final a in absen) a.pertemuanId,
  for (final a in abstrak)
    if (a.status == StatusAbstrak.diterima) a.pertemuanId,
};

/// Jam kelasnya sudah lewat dan poinnya sudah tercatat: tidak ada lagi yang perlu dilakukan peserta di sana, walau absennya masih
/// terbuka untuk orang lain.
bool _tuntas(Pertemuan p, DateTime sekarang, Set<String> sudahAbsen) {
  final akhir = p.selesai;
  return akhir != null && !sekarang.isBefore(akhir) && sudahAbsen.contains(p.id);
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

/// Pertemuan kelas sendiri: [utama] untuk kartu utama dan [berikutnya] untuk daftar terdekat.
/// [adaPertemuan] true bila kelas punya pertemuan terjadwal (membedakan "belum ada jadwal" dari "semua sudah selesai").
typedef RencanaPertemuan = ({Pertemuan? utama, List<Pertemuan> berikutnya, bool adaPertemuan});

/// Pilih pertemuan utama kelas [kelas]: yang sedang berlangsung dulu, lalu yang Meet-nya sudah bisa dibuka, lalu yang absennya masih
/// terbuka, lalu yang paling dekat. Sisanya (urut menurut waktu mulai, paling banyak [jumlahJadwalTerdekat]) menjadi daftar
/// berikutnya. Kelas yang sudah selesai dan ada di [sudahAbsen] ([pertemuanSudahTercatat]) tidak ikut.
RencanaPertemuan rencanaKelasSendiri(List<Pertemuan> semua, String kelas, DateTime sekarang, {Set<String> sudahAbsen = const {}}) {
  final milik = [
    for (final p in semua)
      if (p.kelas == kelas && p.mulai != null) p,
  ];
  final aktif = [
    for (final p in milik)
      if (_belumSelesai(p, sekarang) && !_tuntas(p, sekarang, sudahAbsen)) p,
  ]..sort(_urutMulai);
  int peringkat(Pertemuan p) {
    if (sedangBerlangsung(p, sekarang)) return 0;
    if (meetAktif(p, sekarang)) return 1;
    return p.absenTerbuka(sekarang) ? 2 : 3;
  }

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

/// Pertemuan kelas LAIN yang sedang berlangsung atau absennya terbuka, menurut waktu mulai. Yang sudah selesai dan ada di [sudahAbsen]
/// tidak ikut.
List<Pertemuan> kelasLainBerlangsung(List<Pertemuan> semua, String kelasSaya, DateTime sekarang, {Set<String> sudahAbsen = const {}}) {
  return [
    for (final p in semua)
      if (p.kelas != kelasSaya &&
          p.mulai != null &&
          (sedangBerlangsung(p, sekarang) || p.absenTerbuka(sekarang)) &&
          !_tuntas(p, sekarang, sudahAbsen))
        p,
  ]..sort(_urutMulai);
}

/// Panduan program ditaruh di bagian atas beranda sampai pertemuan pertama kelas sendiri selesai, supaya terbaca sebelum kelas dimulai.
/// [semua] null selama jadwalnya dimuat.
bool panduanDiAtas(List<Pertemuan>? semua, String? kelas, DateTime sekarang) =>
    semua != null && !semua.any((p) => p.kelas == kelas && p.selesai != null && !sekarang.isBefore(p.selesai!));

/// Kenapa sebuah kelas bisa dikejar lewat abstrak: abstraknya ditolak dan masih bisa dikirim ulang, atau kelasnya terlewat dan
/// abstraknya belum dikirim. Urutannya juga urutan tampilnya.
enum SebabKejar { ditolak, terlewat }

/// Satu kelas yang poinnya masih bisa dikejar sampai [batas].
typedef KelasKejar = ({Pertemuan pertemuan, SebabKejar sebab, DateTime batas});

/// Kelas [kelas] yang poinnya masih bisa dikejar dengan abstrak (syarat kirim: [bolehKirimAbstrak]), yang ditolak dulu, lalu yang
/// batasnya paling dekat. Kelas terlewat hanya diingatkan bila abstraknya bernilai dan pesertanya belum hadir di kelas lain untuk
/// mapel dan fase yang sama. Selama absennya masih terbuka kelasnya belum masuk: absennya masih bisa, dan tombolnya ada di jadwal
/// terdekat.
List<KelasKejar> kelasBisaDikejar({
  required ProgramBimbel program,
  required String? kelas,
  required List<Pertemuan> pertemuan,
  required List<Absen> absen,
  required List<Abstrak> abstrak,
  required DateTime sekarang,
}) {
  final dihadiri = {for (final a in absen) a.pertemuanId};
  final materiDihadiri = {for (final a in absen) (a.mapel, a.fase)};
  final status = {for (final a in abstrak) a.pertemuanId: a.status};
  SebabKejar? sebab(Pertemuan p) => switch (status[p.id]) {
    StatusAbstrak.ditolak => SebabKejar.ditolak,
    null when program.poin.abstrak > 0 && !materiDihadiri.contains((p.mapel, p.fase)) => SebabKejar.terlewat,
    _ => null,
  };
  final daftar = <KelasKejar>[
    for (final p in pertemuan)
      if (!p.absenTerbuka(sekarang) && bolehKirimAbstrak(program: program, kelas: kelas, pertemuan: p, pertemuanDihadiri: dihadiri, sekarang: sekarang))
        if (sebab(p) case final s?) (pertemuan: p, sebab: s, batas: batasKirimAbstrak(program, p)!),
  ];
  return daftar..sort((a, b) {
    if (a.sebab != b.sebab) return a.sebab.index.compareTo(b.sebab.index);
    final c = a.batas.compareTo(b.batas);
    return c != 0 ? c : a.pertemuan.id.compareTo(b.pertemuan.id);
  });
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
