import '../../data/bimbel/kontrak.dart';

/// Lencana kehadiran program bimbel, dihitung di klien dari `absen` milik sendiri (kontrak: fungsi murni `hitungLencana`).
///
/// Kebijakan yang dipilih (kontrak tidak merinci):
/// - Satuan kemajuan adalah pasangan (mapel, fase). Daftar tuntutan diambil dari pertemuan KELAS SENDIRI, tetapi hadir
///   di kelas lain untuk pasangan yang sama ikut menutupnya (peserta boleh absen di kelas lain dan tetap mendapat poin hadir).
/// - "3 dari 3" tidak ditulis mati: yang dituntut = jumlah fase mapel itu di kelas sendiri (program awal: 3).
/// - Penjelajah: hadir di SEMUA mapel pada daftar pertemuan (program awal: tujuh). Bila daftar pertemuan kosong,
///   dipakai jumlah mapel bawaan ([Kontrak.mapelBawaan]).
/// - Pertemuan yang sama dihitung sekali (absen ganda dengan `pertemuanId` sama diabaikan).

/// Satu absen milik sendiri. [bonus] adalah poin bonus (> 0 berarti dapat bonus), [lintas] absen di kelas lain.
typedef AbsenSaya = ({String pertemuanId, String mapel, int fase, bool lintas, int bonus});

/// Satu pertemuan program (sumber daftar tuntutan).
typedef PertemuanProgram = ({String id, String mapel, int fase, String kelas});

/// Satu lencana. [kemajuan] 0..1; [diraih] berarti kemajuan 1.
class Lencana {
  const Lencana({required this.kode, required this.judul, required this.deskripsi, required this.diraih, required this.kemajuan});

  final String kode;
  final String judul;
  final String deskripsi;
  final bool diraih;
  final double kemajuan;

  @override
  String toString() => 'Lencana($kode, diraih: $diraih, kemajuan: ${kemajuan.toStringAsFixed(2)})';
}

/// Kode lencana (stabil; dipakai untuk ikon dan uji).
abstract final class KodeLencana {
  static const hadirPerdana = 'hadirPerdana';
  static const lengkapMapel = 'lengkapMapel';
  static const faseSatuPenuh = 'faseSatuPenuh';
  static const penjelajah = 'penjelajah';
  static const lintasKelas = 'lintasKelas';
  static const dapatBonus = 'dapatBonus';
  static const abstrakDiterima = 'abstrakDiterima';

  static const semua = [hadirPerdana, lengkapMapel, faseSatuPenuh, penjelajah, lintasKelas, dapatBonus, abstrakDiterima];
}

double _rasio(int ada, int tuntut) => tuntut <= 0 ? 0 : (ada / tuntut).clamp(0.0, 1.0).toDouble();

Lencana _biner(String kode, String judul, String deskripsi, bool diraih) =>
    Lencana(kode: kode, judul: judul, deskripsi: deskripsi, diraih: diraih, kemajuan: diraih ? 1 : 0);

Lencana _bertahap(String kode, String judul, String deskripsi, int ada, int tuntut) {
  final diraih = tuntut > 0 && ada >= tuntut;
  return Lencana(kode: kode, judul: judul, deskripsi: deskripsi, diraih: diraih, kemajuan: diraih ? 1 : _rasio(ada, tuntut));
}

/// Hitung semua lencana, urutan tetap seperti [KodeLencana.semua].
List<Lencana> hitungLencana(
  List<AbsenSaya> absen, {
  required List<PertemuanProgram> pertemuan,
  required String kelasSaya,
  required int abstrakDiterima,
}) {
  // Satu kejadian per pertemuan.
  final unik = <String, AbsenSaya>{};
  for (final a in absen) {
    unik.putIfAbsent(a.pertemuanId, () => a);
  }
  final hadir = unik.values.toList();
  final hadirUnit = {for (final a in hadir) '${a.mapel}|${a.fase}'};

  // Tuntutan kelas sendiri: mapel -> fase, fase -> mapel.
  final saya = pertemuan.where((p) => p.kelas == kelasSaya);
  final faseDariMapel = <String, Set<int>>{};
  final mapelDariFase = <int, Set<String>>{};
  for (final p in saya) {
    faseDariMapel.putIfAbsent(p.mapel, () => <int>{}).add(p.fase);
    mapelDariFase.putIfAbsent(p.fase, () => <String>{}).add(p.mapel);
  }

  // Lengkap satu mapel: mapel terdekat menuju lengkap.
  var terbaikAda = 0;
  var terbaikTuntut = 0;
  for (final e in faseDariMapel.entries) {
    final ada = e.value.where((f) => hadirUnit.contains('${e.key}|$f')).length;
    final tuntut = e.value.length;
    if (terbaikTuntut == 0 || _rasio(ada, tuntut) > _rasio(terbaikAda, terbaikTuntut)) {
      terbaikAda = ada;
      terbaikTuntut = tuntut;
    }
  }

  // Satu fase penuh: fase terdekat menuju penuh.
  var faseAda = 0;
  var faseTuntut = 0;
  for (final e in mapelDariFase.entries) {
    final ada = e.value.where((m) => hadirUnit.contains('$m|${e.key}')).length;
    final tuntut = e.value.length;
    if (faseTuntut == 0 || _rasio(ada, tuntut) > _rasio(faseAda, faseTuntut)) {
      faseAda = ada;
      faseTuntut = tuntut;
    }
  }

  // Penjelajah: mapel berbeda yang pernah dihadiri terhadap semua mapel program.
  final semuaMapel = {for (final p in pertemuan) p.mapel};
  final mapelHadir = {for (final a in hadir) a.mapel};
  final int jelajahTuntut;
  final int jelajahAda;
  if (semuaMapel.isEmpty) {
    jelajahTuntut = Kontrak.mapelBawaan.length;
    jelajahAda = mapelHadir.length;
  } else {
    jelajahTuntut = semuaMapel.length;
    jelajahAda = mapelHadir.where(semuaMapel.contains).length;
  }

  return [
    _biner(KodeLencana.hadirPerdana, 'Hadir perdana', 'Hadir di pertemuan pertamamu.', hadir.isNotEmpty),
    _bertahap(KodeLencana.lengkapMapel, 'Lengkap satu mapel', 'Hadir di semua fase satu mapel.', terbaikAda, terbaikTuntut),
    _bertahap(KodeLencana.faseSatuPenuh, 'Satu fase penuh', 'Hadir di semua mapel pada satu fase.', faseAda, faseTuntut),
    _bertahap(KodeLencana.penjelajah, 'Penjelajah', 'Hadir di setiap mapel yang diajarkan.', jelajahAda, jelajahTuntut),
    _biner(KodeLencana.lintasKelas, 'Lintas kelas', 'Hadir di pertemuan kelas lain.', hadir.any((a) => a.lintas)),
    _biner(KodeLencana.dapatBonus, 'Dapat bonus', 'Mendapat poin bonus dari fasilitator.', hadir.any((a) => a.bonus > 0)),
    _biner(KodeLencana.abstrakDiterima, 'Abstrak diterima', 'Abstrakmu diterima tim pengajar.', abstrakDiterima > 0),
  ];
}
