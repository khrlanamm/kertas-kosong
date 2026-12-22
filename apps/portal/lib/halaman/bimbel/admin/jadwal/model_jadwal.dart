import 'package:intl/intl.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../../data/bimbel/model_program.dart' show Fase, ProgramBimbel;
import '../../../../util/bimbel/jadwal_grid.dart';
import '../../../../util/waktu.dart';

/// Perubahan lokal satu sel. [tersimpan] true: sudah dikirim ke server, menunggu snapshot berikutnya (tidak lagi
/// ditandai "belum disimpan").
typedef UbahanSel = ({DateTime? mulai, DateTime? selesai, String judul, bool tersimpan});

/// Keadaan satu sel grid setelah perubahan lokal digabung dengan data server.
class KeadaanSel {
  const KeadaanSel({
    required this.id,
    required this.ada,
    this.mulai,
    this.selesai,
    this.judul = '',
    this.berubah = false,
  });

  final String id;

  /// Dokumen pertemuan ada di server.
  final bool ada;
  final DateTime? mulai;
  final DateTime? selesai;
  final String judul;

  /// Ada perubahan lokal yang belum disimpan.
  final bool berubah;

  bool get terjadwal => mulai != null && selesai != null;
}

bool samaWaktu(DateTime? a, DateTime? b) => a?.millisecondsSinceEpoch == b?.millisecondsSinceEpoch;

KeadaanSel keadaanSel(String id, Pertemuan? server, UbahanSel? ubahan) {
  if (server == null) return KeadaanSel(id: id, ada: false);
  if (ubahan == null) {
    return KeadaanSel(id: id, ada: true, mulai: server.mulai, selesai: server.selesai, judul: server.judul);
  }
  final beda =
      !samaWaktu(ubahan.mulai, server.mulai) || !samaWaktu(ubahan.selesai, server.selesai) || ubahan.judul != server.judul;
  return KeadaanSel(
    id: id,
    ada: true,
    mulai: ubahan.mulai,
    selesai: ubahan.selesai,
    judul: ubahan.judul,
    berubah: !ubahan.tersimpan && beda,
  );
}

/// Jadwal efektif semua pertemuan di server (perubahan lokal sudah berlaku), urutan mengikuti [server].
List<JadwalPertemuan> jadwalEfektif(Map<String, Pertemuan> server, Map<String, UbahanSel> ubahan) {
  final hasil = <JadwalPertemuan>[];
  for (final p in server.values) {
    final u = ubahan[p.id];
    hasil.add((pertemuanId: p.id, mulai: u == null ? p.mulai : u.mulai, selesai: u == null ? p.selesai : u.selesai));
  }
  return hasil;
}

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

/// "08.00-10.00 WIB".
String teksRentangJam(DateTime mulai, DateTime selesai) => '${teksJam(mulai)}-${teksJam(selesai)} WIB';

/// Tanggal WIB `YYYY-MM-DD` sebagai `DateTime.utc` tanggal itu.
DateTime tanggalDariTeks(String teks) {
  final b = teks.split('-').map(int.parse).toList();
  return DateTime.utc(b[0], b[1], b[2]);
}

String teksTanggalKalender(DateTime tanggal) => DateFormat('EEEE, d MMMM y', 'id_ID').format(tanggal);

/// Rentang tanggal fase, mis. "1 Maret 2027 sampai 14 Maret 2027".
String teksRentangFase(Fase f) =>
    '${DateFormat('d MMMM y', 'id_ID').format(tanggalDariTeks(f.mulai))} sampai ${DateFormat('d MMMM y', 'id_ID').format(tanggalDariTeks(f.selesai))}';
