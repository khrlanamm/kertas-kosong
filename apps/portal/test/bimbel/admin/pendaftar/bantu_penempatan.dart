import 'package:portal/data/bimbel/model_anggota.dart';

import 'bantu_seleksi.dart';

// Data contoh langkah Penempatan: tujuh mapel UTBK, kelas A dan B (14 slot), dan staf contoh.

const List<String> idMapel = ['pu', 'ppu', 'pbm', 'pk', 'lbi', 'lbe', 'pm'];

/// Pasangan uid dan nama untuk satu orang di slot.
typedef Staf = (String uid, String nama);

Slot buatSlot(String kelas, String mapel, {List<Staf> tentor = const [], List<Staf> fasilitator = const []}) => Slot(
  id: '${kelas}_$mapel',
  kelas: kelas,
  mapel: mapel,
  tentor: [for (final (u, n) in tentor) Orang(uid: u, nama: n)],
  tentorUid: [for (final (u, _) in tentor) u],
  fasilitator: [for (final (u, n) in fasilitator) Orang(uid: u, nama: n)],
  fasilitatorUid: [for (final (u, _) in fasilitator) u],
);

/// 14 slot (kelas A lalu B untuk tiap mapel). [tentor] dan [fasilitator] memetakan id slot ke orangnya.
List<Slot> semuaSlot({Map<String, Staf> tentor = const {}, Map<String, Staf> fasilitator = const {}}) => [
  for (final k in ['A', 'B'])
    for (final m in idMapel)
      buatSlot(k, m, tentor: [if (tentor['${k}_$m'] != null) tentor['${k}_$m']!], fasilitator: [if (fasilitator['${k}_$m'] != null) fasilitator['${k}_$m']!]),
];

/// Penempatan penuh: 14 tentor (satu per slot, memilih mapel slotnya) dan 7 fasilitator (satu per mapel).
({List<Slot> slot, List<PendaftarProgram> pendaftar}) penempatanPenuh() {
  final tentor = <String, Staf>{};
  final fasilitator = <String, Staf>{};
  final pendaftar = <PendaftarProgram>[];
  var n = 0;
  for (final k in ['A', 'B']) {
    for (final m in idMapel) {
      final uid = 't${n.toString().padLeft(2, '0')}';
      final nama = 'Tentor ${n.toString().padLeft(2, '0')}';
      tentor['${k}_$m'] = (uid, nama);
      pendaftar.add(buatStaf(uid, nama: nama, status: 'diterima', mapel: [m], menit: n));
      n++;
    }
  }
  for (var i = 0; i < idMapel.length; i++) {
    final uid = 'f$i';
    final nama = 'Fasil $i';
    pendaftar.add(buatStaf(uid, nama: nama, peran: 'fasilitator', status: 'diterima', mapel: [idMapel[i]], menit: 20 + i));
    for (final k in ['A', 'B']) {
      fasilitator['${k}_${idMapel[i]}'] = (uid, nama);
    }
  }
  return (slot: semuaSlot(tentor: tentor, fasilitator: fasilitator), pendaftar: pendaftar);
}

/// Staf contoh untuk slot kosong: tiga tentor diterima, satu tentor menunggu, dua fasilitator diterima.
List<PendaftarProgram> stafContoh() => [
  buatStaf('budi', nama: 'Budi Contoh', status: 'diterima', mapel: ['pk', 'pm'], menit: 0),
  buatStaf('citra', nama: 'Citra Contoh', status: 'diterima', mapel: ['pu'], menit: 1),
  buatStaf('dedi', nama: 'Dedi Contoh', status: 'diterima', mapel: ['pk'], menit: 2),
  buatStaf('gita', nama: 'Gita Contoh', status: 'menunggu', mapel: ['pk'], menit: 3),
  buatStaf('eka', nama: 'Eka Fasil', peran: 'fasilitator', status: 'diterima', mapel: ['pu'], menit: 4),
  buatStaf('fani', nama: 'Fani Fasil', peran: 'fasilitator', status: 'diterima', mapel: ['pk', 'pm'], menit: 5),
];
