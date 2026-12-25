import 'package:intl/intl.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../../data/bimbel/model_kelas.dart' show GeserJadwal, Pertemuan;
import '../../../../data/bimbel/model_program.dart' show Fase, ProgramBimbel;
import '../../../../util/bimbel/jadwal_grid.dart';
import '../../../../util/waktu.dart';

/// Perubahan lokal satu sel. `dasar...` adalah nilai server yang dilihat admin saat kolom itu mulai diubah (A-207). Kolom
/// yang sama dengan dasarnya tidak diubah: tampilannya selalu mengikuti server dan tidak dikirim. [tersimpan] true: sudah
/// dikirim ke server, menunggu snapshot berikutnya (tidak lagi ditandai "belum disimpan").
typedef UbahanSel = ({
  DateTime? mulai,
  DateTime? selesai,
  String judul,
  DateTime? dasarMulai,
  DateTime? dasarSelesai,
  String dasarJudul,
  bool tersimpan,
});

extension KolomUbahanSel on UbahanSel {
  /// Mulai dan selesai selalu diubah, dikirim, dan dibandingkan sebagai satu pasangan.
  bool get waktuDiubah => !samaWaktu(mulai, dasarMulai) || !samaWaktu(selesai, dasarSelesai);
  bool get judulDiubah => judul != dasarJudul;

  /// Jam (atau judul) diubah di layar ini, sedangkan [server] tidak lagi memuat nilai yang dilihat admin saat itu.
  bool waktuBasi(Pertemuan server) => waktuDiubah && !(samaWaktu(server.mulai, dasarMulai) && samaWaktu(server.selesai, dasarSelesai));
  bool judulBasi(Pertemuan server) => judulDiubah && server.judul != dasarJudul;

  UbahanSel get terkirim => (
    mulai: mulai,
    selesai: selesai,
    judul: judul,
    dasarMulai: dasarMulai,
    dasarSelesai: dasarSelesai,
    dasarJudul: dasarJudul,
    tersimpan: true,
  );
}

/// Keadaan satu sel grid setelah perubahan lokal digabung dengan data server.
class KeadaanSel {
  const KeadaanSel({
    required this.id,
    required this.ada,
    this.mulai,
    this.selesai,
    this.judul = '',
    this.berubah = false,
    this.waktuBentrok = false,
    this.judulBentrok = false,
    this.bentrok = const [],
    this.digeser,
  });

  final String id;

  /// Dokumen pertemuan ada di server.
  final bool ada;
  final DateTime? mulai;
  final DateTime? selesai;
  final String judul;

  /// Ada perubahan lokal yang belum disimpan.
  final bool berubah;

  /// Jam (atau judul) yang diubah di layar ini juga sudah diubah orang lain menjadi isi yang berbeda.
  final bool waktuBentrok;
  final bool judulBentrok;

  /// Kalimat untuk [waktuBentrok] dan [judulBentrok], mis. "Diubah orang lain menjadi Kam 7 Jan 19.00 sampai 21.00 WIB". Kosong
  /// bila tidak ada. Selama berisi, Simpan ditahan sampai admin memilih isinya.
  final List<String> bentrok;

  /// Geser dengan alasan yang menghasilkan jam sel ini. Null selama jamnya sedang diubah di layar.
  final GeserJadwal? digeser;

  bool get terjadwal => mulai != null && selesai != null;
}

bool samaWaktu(DateTime? a, DateTime? b) => a?.millisecondsSinceEpoch == b?.millisecondsSinceEpoch;

KeadaanSel keadaanSel(String id, Pertemuan? server, UbahanSel? ubahan) {
  if (server == null) return KeadaanSel(id: id, ada: false);
  if (ubahan == null) {
    return KeadaanSel(id: id, ada: true, mulai: server.mulai, selesai: server.selesai, judul: server.judul, digeser: server.geserTerakhir);
  }
  final waktuBeda = ubahan.waktuDiubah && !(samaWaktu(ubahan.mulai, server.mulai) && samaWaktu(ubahan.selesai, server.selesai));
  final judulBeda = ubahan.judulDiubah && ubahan.judul != server.judul;
  final waktuBentrok = !ubahan.tersimpan && waktuBeda && ubahan.waktuBasi(server);
  final judulBentrok = !ubahan.tersimpan && judulBeda && ubahan.judulBasi(server);
  return KeadaanSel(
    id: id,
    ada: true,
    mulai: ubahan.waktuDiubah ? ubahan.mulai : server.mulai,
    selesai: ubahan.waktuDiubah ? ubahan.selesai : server.selesai,
    judul: ubahan.judulDiubah ? ubahan.judul : server.judul,
    berubah: !ubahan.tersimpan && (waktuBeda || judulBeda),
    waktuBentrok: waktuBentrok,
    judulBentrok: judulBentrok,
    bentrok: [
      if (waktuBentrok) _teksWaktuOrangLain(server),
      if (judulBentrok) server.judul.isEmpty ? 'Judulnya dihapus orang lain' : 'Judul diubah orang lain menjadi "${server.judul}"',
    ],
    digeser: ubahan.waktuDiubah ? null : server.geserTerakhir,
  );
}

String _teksWaktuOrangLain(Pertemuan server) {
  final mulai = server.mulai;
  final selesai = server.selesai;
  if (mulai == null || selesai == null) return 'Jadwalnya dikosongkan orang lain';
  return 'Diubah orang lain menjadi ${DateFormat('EEE d MMM', 'id_ID').format(keWib(mulai))} ${teksRentangJam(mulai, selesai)}';
}

/// Ubahan satu sel sesudah admin menerapkan isian baru (dialog sel atau isian cepat). [server] dan [lama] adalah data server
/// dan ubahan sel itu saat admin mulai mengisi. Kolom yang diganti di isian ini berdasar nilai server saat itu; kolom yang
/// tidak diganti membawa dasar [lama]-nya. Null bila tidak ada yang berbeda dari server.
UbahanSel? terapkanIsian(Pertemuan server, UbahanSel? lama, {required DateTime? mulai, required DateTime? selesai, required String judul}) {
  final terlihat = keadaanSel(server.id, server, lama);
  var (dasarMulai, dasarSelesai, dasarJudul) = (server.mulai, server.selesai, server.judul);
  if (lama != null && lama.tersimpan) {
    // Yang sudah terkirim adalah isi server terbaru walau snapshot-nya belum tiba.
    (dasarMulai, dasarSelesai, dasarJudul) = (terlihat.mulai, terlihat.selesai, terlihat.judul);
  } else if (lama != null) {
    if (lama.waktuDiubah && samaWaktu(mulai, terlihat.mulai) && samaWaktu(selesai, terlihat.selesai)) {
      (dasarMulai, dasarSelesai) = (lama.dasarMulai, lama.dasarSelesai);
    }
    if (lama.judulDiubah && judul == terlihat.judul) dasarJudul = lama.dasarJudul;
  }
  return _atauNull((
    mulai: mulai,
    selesai: selesai,
    judul: judul,
    dasarMulai: dasarMulai,
    dasarSelesai: dasarSelesai,
    dasarJudul: dasarJudul,
    tersimpan: false,
  ));
}

/// "Pakai yang terbaru" di dialog sel: kolom yang bentrok mengikuti [server] lagi, kolom lain memakai isian.
UbahanSel? pakaiYangTerbaru(Pertemuan server, UbahanSel lama, {required DateTime? mulai, required DateTime? selesai, required String judul}) {
  final k = keadaanSel(server.id, server, lama);
  return terapkanIsian(
    server,
    lama,
    mulai: k.waktuBentrok ? server.mulai : mulai,
    selesai: k.waktuBentrok ? server.selesai : selesai,
    judul: k.judulBentrok ? server.judul : judul,
  );
}

/// "Tetap pakai isianku" di dialog sel: semua isian dipakai, dan isi [server] yang baru dilihat admin menjadi dasarnya.
UbahanSel? tetapPakaiIsian(Pertemuan server, {required DateTime? mulai, required DateTime? selesai, required String judul}) =>
    terapkanIsian(server, null, mulai: mulai, selesai: selesai, judul: judul);

UbahanSel? _atauNull(UbahanSel u) => u.waktuDiubah || u.judulDiubah ? u : null;

/// Jadwal efektif semua pertemuan di server (perubahan lokal sudah berlaku), urutan mengikuti [server].
List<JadwalPertemuan> jadwalEfektif(Map<String, Pertemuan> server, Map<String, UbahanSel> ubahan) => [
  for (final k in server.values.map((p) => keadaanSel(p.id, p, ubahan[p.id]))) (pertemuanId: k.id, mulai: k.mulai, selesai: k.selesai),
];

FaseJadwal faseJadwal(Fase f) => (no: f.no, nama: f.nama, mulai: f.mulai, selesai: f.selesai);

/// Kunci unik satu peringatan bentrok (untuk menghilangkan kembar).
String kunciBentrok(PeringatanBentrok b) => '${b.jenis}|${b.ids.join(',')}|${b.uid ?? ''}';

/// Peringatan lokal dari jadwal efektif. Pasangan pertemuan dari slot (kelas dan mapel) yang sama tidak dilaporkan
/// sebagai bentrok orang: server juga melewatkannya (kelas sama sudah dilaporkan sebagai bentrok kelas).
List<PeringatanBentrok> peringatanLokal(List<JadwalPertemuan> jadwal, List<Slot> slot) {
  final orang = {
    for (final s in slot) s.id: [...s.tentorUid, ...s.fasilitatorUid],
  };
  final semua = peringatanBentrok(jadwal: jadwal, orangPerSlot: orang);
  return [
    for (final b in semua)
      if (!(b.jenis != Kontrak.jenisBentrokKelas && _slotSama(b.ids))) b,
  ];
}

/// Peringatan dari [server] yang kedua pertemuannya masih beririsan di [jadwal]. Yang lain sudah dibereskan sesudah peringatan
/// itu dikirim, misalnya digeser orang lain.
List<PeringatanBentrok> masihBentrok(List<PeringatanBentrok> server, List<JadwalPertemuan> jadwal) {
  final peta = {for (final j in jadwal) j.pertemuanId: j};
  return [
    for (final b in server)
      if ([for (final id in b.ids) peta[id]] case [final x?, final y?] when jadwalBeririsan(x, y)) b,
  ];
}

/// Bentrok yang terjadi bila [usulan] menggantikan jadwal sekarang. [jadwal] memuat semua pertemuan program; bentrok antara
/// pertemuan yang tidak diusulkan tidak ikut.
List<PeringatanBentrok> bentrokUsulan(List<JadwalPertemuan> jadwal, List<UsulanJadwal> usulan, List<Slot> slot) {
  final baru = {for (final u in usulan) u.pertemuanId: u};
  final sesudah = <JadwalPertemuan>[for (final j in jadwal) baru[j.pertemuanId] ?? j];
  return [
    for (final b in peringatanLokal(sesudah, slot))
      if (b.ids.any(baru.containsKey)) b,
  ];
}

/// Id pertemuan terjadwal yang jatuh di luar tanggal fasenya. Jadwal tidak ikut berubah saat tanggal fase diubah (A-207).
Set<String> idDiLuarFase(List<JadwalPertemuan> jadwal, List<Fase> fases) {
  final fase = {for (final f in fases) f.no: faseJadwal(f)};
  return {
    for (final (:pertemuanId, :mulai, :selesai) in jadwal)
      if ((fase[uraiPertemuan(pertemuanId)?.fase], mulai, selesai) case (final f?, final m?, final s?) when diLuarFase(f, m, s)) pertemuanId,
  };
}

bool _slotSama(List<String> ids) {
  if (ids.length != 2) return false;
  final a = uraiPertemuan(ids[0]);
  final b = uraiPertemuan(ids[1]);
  return a != null && b != null && a.kelas == b.kelas && a.mapel == b.mapel;
}

/// Nama sel untuk teks dan semantik, mis. "Kelas A, Penalaran Umum, Fase 1".
String namaSel(ProgramBimbel p, String idPertemuan) {
  final u = uraiPertemuan(idPertemuan);
  if (u == null) return idPertemuan;
  final fase = p.faseNomor(u.fase)?.nama ?? 'Fase ${u.fase}';
  return 'Kelas ${u.kelas}, ${p.namaMapel(u.mapel)}, $fase';
}

String _namaOrang(String uid, List<Slot> slot) {
  for (final s in slot) {
    for (final o in [...s.tentor, ...s.fasilitator]) {
      if (o.uid == uid && o.nama.isNotEmpty) return o.nama;
    }
  }
  return 'Seorang pengajar';
}

/// Kalimat peringatan bentrok yang ramah dibaca.
String teksBentrok(PeringatanBentrok b, ProgramBimbel p, List<Slot> slot) {
  final a = b.ids.isNotEmpty ? namaSel(p, b.ids[0]) : '?';
  final c = b.ids.length > 1 ? namaSel(p, b.ids[1]) : '?';
  if (b.jenis == Kontrak.jenisBentrokOrang) {
    final fasilitator = !slot.any((s) => s.tentor.any((o) => o.uid == b.uid)) && slot.any((s) => s.fasilitator.any((o) => o.uid == b.uid));
    return '${_namaOrang(b.uid ?? '', slot)} ${fasilitator ? 'bertugas' : 'mengajar'} di $a dan $c pada waktu yang sama.';
  }
  return 'Kelas yang sama punya dua pertemuan bersamaan: $a dan $c.';
}

String _pad(int n) => n.toString().padLeft(2, '0');

/// "08.00" (WIB) untuk waktu absolut [t].
String teksJam(DateTime t) {
  final w = keWib(t);
  return '${_pad(w.hour)}.${_pad(w.minute)}';
}

/// "Sen, 1 Mar 2027" (WIB).
String teksTanggalSel(DateTime t) => DateFormat('EEE, d MMM y', 'id_ID').format(keWib(t));

/// "08.00 sampai 10.00 WIB".
String teksRentangJam(DateTime mulai, DateTime selesai) => '${teksJam(mulai)} sampai ${teksJam(selesai)}\u00a0WIB';

/// Tanggal WIB `YYYY-MM-DD` sebagai `DateTime.utc` tanggal itu.
DateTime tanggalDariTeks(String teks) {
  final b = teks.split('-').map(int.parse).toList();
  return DateTime.utc(b[0], b[1], b[2]);
}

String teksTanggalKalender(DateTime tanggal) => DateFormat('EEEE, d MMMM y', 'id_ID').format(tanggal);

/// Rentang tanggal fase, mis. "1 Maret 2027 sampai 14 Maret 2027".
String teksRentangFase(Fase f) =>
    '${DateFormat('d MMMM y', 'id_ID').format(tanggalDariTeks(f.mulai))} sampai ${DateFormat('d MMMM y', 'id_ID').format(tanggalDariTeks(f.selesai))}';
