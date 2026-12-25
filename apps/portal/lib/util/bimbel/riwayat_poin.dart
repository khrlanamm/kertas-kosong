import '../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../data/bimbel/model_presensi.dart';
import '../waktu.dart' show formatAngka;

// Riwayat poin peserta: gabungan absen, abstrak diterima, hadiah kampanye, dan koreksi menjadi satu daftar kronologis,
// plus ringkasan per sumber dan per mapel. Semua fungsi murni. Jumlah semua entri sama dengan `skor.poin` selama skor
// konsisten dengan sumbernya (rumus `poin = Σ poinDasar + bonus + abstrak + hadiah + koreksi`).

/// Judul pertemuan sudah menyebut fase dan kelasnya ("LBE Fase 1 Kelas A", atau "LBE Pendalaman Kelas A" bila [namaFase]
/// "Pendalaman"), jadi keduanya tidak perlu ditulis lagi.
bool judulMemuatTempat(String judul, {required int? fase, required String? kelas, String? namaFase}) {
  if (fase == null || kelas == null || kelas.isEmpty) return false;
  // Nama fase bisa berakhir tanda baca, jadi batas katanya bukan \b.
  bool memuat(String kata) => RegExp('(^|\\W)${RegExp.escape(kata.toLowerCase())}(\\W|\$)').hasMatch(judul.toLowerCase());
  return (memuat('fase $fase') || (namaFase != null && namaFase.isNotEmpty && memuat(namaFase))) && memuat('kelas $kelas');
}

/// Asal satu entri poin.
enum JenisPoin {
  hadir('Kehadiran'),
  abstrak('Abstrak'),
  hadiah('Hadiah'),
  koreksi('Koreksi');

  const JenisPoin(this.label);

  final String label;
}

/// Satu baris riwayat poin.
class EntriPoin {
  const EntriPoin({
    required this.jenis,
    required this.id,
    required this.poin,
    this.waktu,
    this.mapel,
    this.fase,
    this.kelas,
    this.pertemuanId,
    this.judulPertemuan,
    this.lintasKelas = false,
    this.manual = false,
    this.poinDasar = 0,
    this.poinBonus = 0,
    this.judul = '',
    this.catatan = '',
    this.olehUid,
  });

  final JenisPoin jenis;

  /// Id dokumen asal (unik per jenis).
  final String id;

  /// Poin entri ini (hadir: dasar + bonus; koreksi boleh negatif).
  final int poin;
  final DateTime? waktu;

  /// Kode mapel (kehadiran dan abstrak); null bila tidak diketahui.
  final String? mapel;
  final int? fase;

  /// Kelas tempat pertemuan berlangsung.
  final String? kelas;
  final String? pertemuanId;
  final String? judulPertemuan;
  final bool lintasKelas;

  /// Kehadiran dicatat manual oleh fasilitator atau admin, bukan lewat QR atau kode.
  final bool manual;
  final int poinDasar;
  final int poinBonus;

  /// Judul kampanye (hadiah) atau alasan (koreksi).
  final String judul;

  /// Catatan hadiah atau catatan peninjau abstrak.
  final String catatan;

  /// Admin yang memberi hadiah atau koreksi; null untuk kehadiran dan abstrak. Hanya ditampilkan di layar admin.
  final String? olehUid;
}

/// Gabungkan semua sumber poin menjadi riwayat, terbaru di atas (tanpa waktu di bawah). Hanya abstrak `diterima` yang
/// masuk. [pertemuan] (id ke pertemuan) melengkapi mapel, kelas, dan judul pertemuan bila ada.
List<EntriPoin> susunRiwayatPoin({
  Iterable<Absen> absen = const [],
  Iterable<Abstrak> abstrak = const [],
  Iterable<Hadiah> hadiah = const [],
  Iterable<Koreksi> koreksi = const [],
  Map<String, Pertemuan> pertemuan = const {},
}) {
  String? judulPertemuan(String id) {
    final j = pertemuan[id]?.judul.trim();
    return j == null || j.isEmpty ? null : j;
  }

  final hasil = <EntriPoin>[
    for (final a in absen)
      EntriPoin(
        jenis: JenisPoin.hadir,
        id: a.id,
        poin: a.poin,
        waktu: a.waktu,
        mapel: a.mapel,
        fase: a.fase,
        kelas: a.kelasPertemuan.isEmpty ? a.kelasAsal : a.kelasPertemuan,
        pertemuanId: a.pertemuanId,
        judulPertemuan: judulPertemuan(a.pertemuanId),
        lintasKelas: a.lintasKelas,
        manual: a.manual,
        poinDasar: a.poinDasar,
        poinBonus: a.poinBonus,
      ),
    for (final a in abstrak)
      if (a.status == StatusAbstrak.diterima)
        EntriPoin(
          jenis: JenisPoin.abstrak,
          id: a.id,
          poin: a.poin,
          waktu: a.ditinjauPada ?? a.dibuat,
          mapel: pertemuan[a.pertemuanId]?.mapel,
          fase: pertemuan[a.pertemuanId]?.fase,
          kelas: pertemuan[a.pertemuanId]?.kelas,
          pertemuanId: a.pertemuanId,
          judulPertemuan: judulPertemuan(a.pertemuanId),
          catatan: a.catatan,
        ),
    for (final h in hadiah)
      EntriPoin(jenis: JenisPoin.hadiah, id: h.id, poin: h.poin, waktu: h.waktu, judul: h.judul, catatan: h.catatan, olehUid: h.olehUid),
    for (final k in koreksi) EntriPoin(jenis: JenisPoin.koreksi, id: k.id, poin: k.delta, waktu: k.waktu, judul: k.alasan, olehUid: k.olehUid),
  ];
  hasil.sort((a, b) {
    final wa = a.waktu, wb = b.waktu;
    if (wa == null || wb == null) {
      if (wa != wb) return wa == null ? 1 : -1;
    } else {
      final c = wb.compareTo(wa);
      if (c != 0) return c;
    }
    final j = a.jenis.index.compareTo(b.jenis.index);
    return j != 0 ? j : a.id.compareTo(b.id);
  });
  return hasil;
}

/// Ringkasan poin per sumber. [dasar] dan [bonus] dari kehadiran; [hadir] dan [lintas] jumlah kehadiran.
typedef RingkasanSumber = ({int hadir, int lintas, int dasar, int bonus, int abstrak, int hadiah, int koreksi, int total});

RingkasanSumber ringkasSumber(Iterable<EntriPoin> riwayat) {
  var hadir = 0, lintas = 0, dasar = 0, bonus = 0, abstrak = 0, hadiah = 0, koreksi = 0;
  for (final e in riwayat) {
    switch (e.jenis) {
      case JenisPoin.hadir:
        hadir++;
        if (e.lintasKelas) lintas++;
        dasar += e.poinDasar;
        bonus += e.poinBonus;
      case JenisPoin.abstrak:
        abstrak += e.poin;
      case JenisPoin.hadiah:
        hadiah += e.poin;
      case JenisPoin.koreksi:
        koreksi += e.poin;
    }
  }
  return (
    hadir: hadir,
    lintas: lintas,
    dasar: dasar,
    bonus: bonus,
    abstrak: abstrak,
    hadiah: hadiah,
    koreksi: koreksi,
    total: dasar + bonus + abstrak + hadiah + koreksi,
  );
}

/// Keterangan di bawah poin yang tampil 0 padahal [jumlah] catatannya negatif (hadiah atau kehadiran ditarik sesudah koreksi minus),
/// supaya peserta tahu mengapa poin baru belum menaikkan angkanya (A-216).
String keteranganPoinNegatif(int jumlah) => 'Jumlah catatan ${formatAngka(jumlah)}. Poin tampil 0 sampai jumlahnya di atas 0.';

/// Ringkasan satu mapel: [mapel] kode mapel ('' = tidak diketahui), [hadir] jumlah kehadiran (termasuk [lintas] kehadiran
/// lintas kelas), [poinHadir] dasar + bonus, [poinAbstrak] abstrak diterima.
typedef RingkasanMapel = ({String mapel, int hadir, int lintas, int poinHadir, int poinAbstrak});

/// Ringkasan per mapel dari kehadiran dan abstrak (hadiah dan koreksi tidak terikat mapel). Urut total poin terbesar, lalu
/// kode mapel; mapel tak diketahui paling bawah.
List<RingkasanMapel> ringkasMapel(Iterable<EntriPoin> riwayat) {
  final peta = <String, RingkasanMapel>{};
  for (final e in riwayat) {
    if (e.jenis != JenisPoin.hadir && e.jenis != JenisPoin.abstrak) continue;
    final k = e.mapel ?? '';
    final r = peta[k] ?? (mapel: k, hadir: 0, lintas: 0, poinHadir: 0, poinAbstrak: 0);
    peta[k] = e.jenis == JenisPoin.hadir
        ? (mapel: k, hadir: r.hadir + 1, lintas: r.lintas + (e.lintasKelas ? 1 : 0), poinHadir: r.poinHadir + e.poin, poinAbstrak: r.poinAbstrak)
        : (mapel: k, hadir: r.hadir, lintas: r.lintas, poinHadir: r.poinHadir, poinAbstrak: r.poinAbstrak + e.poin);
  }
  return peta.values.toList()..sort((a, b) {
    if (a.mapel.isEmpty != b.mapel.isEmpty) return a.mapel.isEmpty ? 1 : -1;
    final t = (b.poinHadir + b.poinAbstrak).compareTo(a.poinHadir + a.poinAbstrak);
    return t != 0 ? t : a.mapel.compareTo(b.mapel);
  });
}
