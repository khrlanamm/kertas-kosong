// Pembantu murni jadwal pertemuan untuk editor admin program bimbel.
//
// Mencerminkan logika server (docs/program-bimbel.md bagian 3 dan 8.3 `aturJadwal`) supaya layar memberi
// umpan balik sebelum memanggil fungsi. Semua fungsi murni: tipe masukan sederhana (record lokal), tidak
// bergantung pada model Dart lain, dan tidak membaca jam. Waktu absolut diwakili `DateTime` UTC; hari dan jam
// dihitung di WIB lewat `util/waktu.dart`.

import 'package:material_ui/material_ui.dart' show TimeOfDay;

import '../../data/bimbel/kontrak.dart';
import '../waktu.dart';

/// Satu fase program. `mulai` dan `selesai` adalah teks tanggal WIB `YYYY-MM-DD` (selesai ikut dihitung).
typedef FaseJadwal = ({int no, String nama, String mulai, String selesai});

/// Rentang waktu fase: `awal` = 00:00 WIB tanggal mulai, `akhirEksklusif` = 00:00 WIB sehari setelah tanggal selesai.
/// Pertemuan sah bila `mulai >= awal` dan `selesai <= akhirEksklusif` (selesai tepat di batas masih sah).
typedef RentangFase = ({DateTime awal, DateTime akhirEksklusif});

/// Jadwal satu pertemuan. `mulai` dan `selesai` null berarti belum berjadwal.
typedef JadwalPertemuan = ({String pertemuanId, DateTime? mulai, DateTime? selesai});

/// Usulan jadwal yang sudah pasti punya waktu.
typedef UsulanJadwal = ({String pertemuanId, DateTime mulai, DateTime selesai});

/// Hasil usulan: yang muat di rentang fase dan yang jatuh di luarnya (ditandai terpisah, tidak dibuang diam-diam).
typedef HasilUsulan = ({List<UsulanJadwal> usulan, List<UsulanJadwal> diLuarRentang});

/// Peringatan bentrok. `jenis` = `Kontrak.jenisBentrokKelas` atau `Kontrak.jenisBentrokOrang`; `uid` hanya untuk orang.
typedef PeringatanBentrok = ({String jenis, List<String> ids, String? uid});

/// Terisi dari total pertemuan.
typedef KelengkapanJadwal = ({int terisi, int total});

final RegExp _polaTanggal = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final RegExp _polaIdPertemuan = RegExp(r'^([A-Za-z0-9]{1,10})_([a-z0-9]{1,12})_([1-9]|1[0-2])$');

const TimeOfDay _tengahMalam = TimeOfDay(hour: 0, minute: 0);

/// Tanggal `YYYY-MM-DD` yang benar-benar ada (29 Februari hanya di tahun kabisat).
bool tanggalWibValid(String teks) {
  if (!_polaTanggal.hasMatch(teks)) return false;
  final b = teks.split('-').map(int.parse).toList();
  final t = DateTime.utc(b[0], b[1], b[2]);
  return t.year == b[0] && t.month == b[1] && t.day == b[2];
}

DateTime _tanggal(String teks) {
  if (!tanggalWibValid(teks)) throw ArgumentError.value(teks, 'tanggal', 'harus YYYY-MM-DD yang ada di kalender');
  final b = teks.split('-').map(int.parse).toList();
  return DateTime.utc(b[0], b[1], b[2]);
}

String _teksTanggal(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// Geser tanggal `YYYY-MM-DD` sebanyak [hari] hari kalender (negatif boleh).
String geserTanggal(String tanggal, int hari) {
  final t = _tanggal(tanggal);
  return _teksTanggal(DateTime.utc(t.year, t.month, t.day + hari));
}

/// 00:00 WIB pada tanggal WIB [tanggal].
DateTime awalHariWib(String tanggal) => dariWib(_tanggal(tanggal), _tengahMalam);

/// Id pertemuan `{kelas}_{mapel}_{fase}`.
String idPertemuan(String kelas, String mapel, int fase) => '${kelas}_${mapel}_$fase';

/// Urai id pertemuan. Null bila bentuk salah atau fase di luar 1..12 (sama dengan `uraiIdPertemuan` di server).
({String kelas, String mapel, int fase})? uraiPertemuan(String id) {
  final m = _polaIdPertemuan.firstMatch(id);
  if (m == null) return null;
  return (kelas: m.group(1)!, mapel: m.group(2)!, fase: int.parse(m.group(3)!));
}

/// Rentang fase. Melempar [ArgumentError] bila tanggal fase bukan tanggal yang sah.
RentangFase batasFase(FaseJadwal fase) =>
    (awal: awalHariWib(fase.mulai), akhirEksklusif: awalHariWib(geserTanggal(fase.selesai, 1)));

/// Durasi pertemuan 15 menit..6 jam (Kontrak), termasuk kedua batas.
bool durasiPertemuanValid(DateTime mulai, DateTime selesai) {
  final menit = selesai.difference(mulai).inSeconds / 60;
  return menit >= Kontrak.batasDurasiPertemuanMinMenit && menit <= Kontrak.batasDurasiPertemuanMaksMenit;
}

/// Jam selesai pertemuan selama [lama] yang mulai pukul [mulai]. `hariBerikut` benar bila selesainya tepat tengah malam di akhir
/// hari itu (00.00). Null bila pertemuannya melewati tengah malam.
({TimeOfDay jam, bool hariBerikut})? selesaiMengikuti({required TimeOfDay mulai, required Duration lama}) {
  const sehari = 24 * 60;
  final selesai = mulai.hour * 60 + mulai.minute + lama.inMinutes;
  if (selesai > sehari) return null;
  return (jam: TimeOfDay(hour: selesai ~/ 60 % 24, minute: selesai % 60), hariBerikut: selesai == sehari);
}

/// Cermin pemeriksaan `aturJadwal`. Null bila sah, selain itu pesan yang sama dengan server.
/// Urutan: selesai setelah mulai, di dalam rentang fase, lalu durasi.
String? periksaWaktu(FaseJadwal fase, DateTime mulai, DateTime selesai) {
  if (!selesai.isAfter(mulai)) return 'Jam selesai harus setelah jam mulai.';
  final r = batasFase(fase);
  if (mulai.isBefore(r.awal) || selesai.isAfter(r.akhirEksklusif)) return 'Waktu di luar rentang ${fase.nama}.';
  if (!durasiPertemuanValid(mulai, selesai)) return 'Durasi pertemuan harus 15 menit sampai 6 jam.';
  return null;
}

bool _dalamFase(RentangFase r, DateTime mulai, DateTime selesai) =>
    !mulai.isBefore(r.awal) && !selesai.isAfter(r.akhirEksklusif);

/// Jadwal ini jatuh di luar tanggal [fase]. Terjadi bila tanggal fasenya diubah sesudah jadwalnya terisi (A-207).
bool diLuarFase(FaseJadwal fase, DateTime mulai, DateTime selesai) => !_dalamFase(batasFase(fase), mulai, selesai);

HasilUsulan _pilah(List<UsulanJadwal> semua, RentangFase? rentang) {
  if (rentang == null) return (usulan: semua, diLuarRentang: const []);
  final dalam = <UsulanJadwal>[];
  final luar = <UsulanJadwal>[];
  for (final u in semua) {
    (_dalamFase(rentang, u.mulai, u.selesai) ? dalam : luar).add(u);
  }
  return (usulan: dalam, diLuarRentang: luar);
}

/// Usulan jadwal berurutan: satu mapel per hari mulai [tanggalAwal], tiap hari kelas pertama lalu kelas berikutnya
/// (kelas berikutnya mulai tepat saat kelas sebelumnya selesai). Tanggal di [hariLibur] (`YYYY-MM-DD`) dilewati.
/// Pertemuan yang keluar rentang fase dikembalikan terpisah di `diLuarRentang`.
/// Melempar [ArgumentError] bila [durasiMenit] di luar 15..360 atau tanggal tidak sah, dan [FormatException] berisi pesan
/// untuk admin bila kelas terakhir selesai lewat tengah malam (A-207).
HasilUsulan usulanBerurutan({
  required FaseJadwal fase,
  required List<String> mapelUrut,
  required List<String> kelasUrut,
  required String tanggalAwal,
  required TimeOfDay jamMulai,
  required int durasiMenit,
  Iterable<String> hariLibur = const [],
}) {
  if (durasiMenit < Kontrak.batasDurasiPertemuanMinMenit || durasiMenit > Kontrak.batasDurasiPertemuanMaksMenit) {
    throw ArgumentError.value(durasiMenit, 'durasiMenit', 'harus 15..360');
  }
  if (selesaiMengikuti(mulai: jamMulai, lama: Duration(minutes: durasiMenit * kelasUrut.length)) == null) {
    final jam = '${jamMulai.hour.toString().padLeft(2, '0')}.${jamMulai.minute.toString().padLeft(2, '0')}';
    throw FormatException(
      '${kelasUrut.length} kelas x $durasiMenit menit mulai $jam selesai lewat tengah malam. Majukan jam mulai atau kurangi durasinya.',
    );
  }
  final libur = hariLibur.toSet();
  final rentang = batasFase(fase);
  final semua = <UsulanJadwal>[];
  var tanggal = tanggalAwal;
  _tanggal(tanggal);
  for (final mapel in mapelUrut) {
    while (libur.contains(tanggal)) {
      tanggal = geserTanggal(tanggal, 1);
    }
    var mulai = dariWib(_tanggal(tanggal), jamMulai);
    for (final kelas in kelasUrut) {
      final selesai = mulai.add(Duration(minutes: durasiMenit));
      semua.add((pertemuanId: idPertemuan(kelas, mapel, fase.no), mulai: mulai, selesai: selesai));
      mulai = selesai;
    }
    tanggal = geserTanggal(tanggal, 1);
  }
  return _pilah(semua, rentang);
}

/// Selisih hari kalender antara tanggal mulai fase [dari] dan [ke] (positif bila [ke] lebih akhir).
int selisihHariFase(FaseJadwal dari, FaseJadwal ke) =>
    _tanggal(ke.mulai).difference(_tanggal(dari.mulai)).inDays;

/// Salin jadwal satu fase ke fase lain: id diganti ke nomor fase tujuan, hari bergeser [geserHari] (bawaan: selisih
/// tanggal mulai kedua fase), jam WIB tetap. Hanya pertemuan fase sumber yang sudah berjadwal yang disalin.
/// Yang jatuh di luar rentang fase tujuan dikembalikan terpisah.
HasilUsulan usulanSalinDariFase({
  required List<JadwalPertemuan> jadwalSumber,
  required FaseJadwal faseSumber,
  required FaseJadwal faseTujuan,
  int? geserHari,
}) {
  final geser = Duration(days: geserHari ?? selisihHariFase(faseSumber, faseTujuan));
  final semua = <UsulanJadwal>[];
  for (final j in jadwalSumber) {
    final id = uraiPertemuan(j.pertemuanId);
    final mulai = j.mulai;
    final selesai = j.selesai;
    if (id == null || id.fase != faseSumber.no || mulai == null || selesai == null) continue;
    semua.add((
      pertemuanId: idPertemuan(id.kelas, id.mapel, faseTujuan.no),
      mulai: mulai.add(geser),
      selesai: selesai.add(geser),
    ));
  }
  return _pilah(semua, batasFase(faseTujuan));
}

/// Samakan jadwal kelas lain dengan [jadwalKelasA]: tiap pertemuan kelas sumber menghasilkan pertemuan
/// [kelasTujuan] dengan mapel dan fase yang sama, digeser [selisihHari] hari ditambah [selisihMenit] menit.
/// [fase] opsional: bila diberikan, usulan di luar rentang fasenya dikembalikan terpisah.
HasilUsulan usulanSamakan({
  required List<JadwalPertemuan> jadwalKelasA,
  String kelasSumber = 'A',
  String kelasTujuan = 'B',
  int selisihMenit = 0,
  int selisihHari = 0,
  List<FaseJadwal> fase = const [],
}) {
  final geser = Duration(days: selisihHari, minutes: selisihMenit);
  final rentang = {for (final f in fase) f.no: batasFase(f)};
  final dalam = <UsulanJadwal>[];
  final luar = <UsulanJadwal>[];
  for (final j in jadwalKelasA) {
    final id = uraiPertemuan(j.pertemuanId);
    final mulai = j.mulai;
    final selesai = j.selesai;
    if (id == null || id.kelas != kelasSumber || mulai == null || selesai == null) continue;
    final u = (
      pertemuanId: idPertemuan(kelasTujuan, id.mapel, id.fase),
      mulai: mulai.add(geser),
      selesai: selesai.add(geser),
    );
    final r = rentang[id.fase];
    (r == null || _dalamFase(r, u.mulai, u.selesai) ? dalam : luar).add(u);
  }
  return (usulan: dalam, diLuarRentang: luar);
}

bool _beririsan(DateTime aMulai, DateTime aSelesai, DateTime bMulai, DateTime bSelesai) =>
    aMulai.isBefore(bSelesai) && bMulai.isBefore(aSelesai);

/// Kedua pertemuan berjadwal pada waktu yang beririsan (bersentuhan di satu titik tidak dihitung).
bool jadwalBeririsan(JadwalPertemuan a, JadwalPertemuan b) => switch ((a.mulai, a.selesai, b.mulai, b.selesai)) {
  (final aMulai?, final aSelesai?, final bMulai?, final bSelesai?) => _beririsan(aMulai, aSelesai, bMulai, bSelesai),
  _ => false,
};

/// Cermin `cariTumpangTindih` di server. Dua pertemuan berbeda bentrok bila waktunya beririsan (bersentuhan di
/// satu titik tidak dihitung). `jenis` kelas: kelas yang sama. `jenis` orang: ada uid yang sama di kedua slot
/// pertemuan (termasuk fasilitator satu mapel yang memegang dua kelas). [orangPerSlot] memetakan id slot
/// (`{kelas}_{mapel}`) ke uid tentor dan fasilitatornya. Pertemuan yang belum berjadwal diabaikan.
/// `ids` terurut menurut abjad; hasil terurut menurut ids, kelas sebelum orang, lalu uid. Peringatan tidak memblokir.
List<PeringatanBentrok> peringatanBentrok({
  required List<JadwalPertemuan> jadwal,
  Map<String, List<String>> orangPerSlot = const {},
}) {
  final berjadwal = <({String id, String kelas, String slot, DateTime mulai, DateTime selesai})>[];
  for (final j in jadwal) {
    final id = uraiPertemuan(j.pertemuanId);
    final mulai = j.mulai;
    final selesai = j.selesai;
    if (id == null || mulai == null || selesai == null || !selesai.isAfter(mulai)) continue;
    berjadwal.add((id: j.pertemuanId, kelas: id.kelas, slot: '${id.kelas}_${id.mapel}', mulai: mulai, selesai: selesai));
  }
  final hasil = <PeringatanBentrok>[];
  for (var i = 0; i < berjadwal.length; i++) {
    for (var k = i + 1; k < berjadwal.length; k++) {
      final a = berjadwal[i];
      final b = berjadwal[k];
      if (a.id == b.id || !_beririsan(a.mulai, a.selesai, b.mulai, b.selesai)) continue;
      final ids = [a.id, b.id]..sort();
      if (a.kelas == b.kelas) hasil.add((jenis: Kontrak.jenisBentrokKelas, ids: ids, uid: null));
      final orangA = (orangPerSlot[a.slot] ?? const <String>[]).toSet();
      final sama = (orangPerSlot[b.slot] ?? const <String>[]).toSet().intersection(orangA).toList()..sort();
      for (final uid in sama) {
        hasil.add((jenis: Kontrak.jenisBentrokOrang, ids: ids, uid: uid));
      }
    }
  }
  hasil.sort((x, y) {
    final c = '${x.ids[0]}|${x.ids[1]}'.compareTo('${y.ids[0]}|${y.ids[1]}');
    if (c != 0) return c;
    if (x.jenis != y.jenis) return x.jenis == Kontrak.jenisBentrokKelas ? -1 : 1;
    return (x.uid ?? '').compareTo(y.uid ?? '');
  });
  return hasil;
}

/// Berapa pertemuan yang sudah punya mulai dan selesai dari seluruh pertemuan.
KelengkapanJadwal ringkasanKelengkapan(List<JadwalPertemuan> jadwal) =>
    (terisi: jadwal.where((j) => j.mulai != null && j.selesai != null).length, total: jadwal.length);
