// Pembantu murni langkah Penempatan: mengubah slot dan pendaftar menjadi masukan util/bimbel/penempatan.dart, mengubah isi
// sel, mencari slot yang berubah, dan menyusun saran penempatan dari preferensi mapel. Tanpa Flutter dan tanpa jam.

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../util/bimbel/penempatan.dart';

/// Slot dari dokumen menjadi bentuk util penempatan (uid saja).
List<SlotPenempatan> slotPenempatanDari(List<Slot> slot) => [
  for (final s in slot) (id: s.id, kelas: s.kelas, mapel: s.mapel, tentor: [...s.tentorUid], fasilitator: [...s.fasilitatorUid]),
];

/// Kandidat staf dari semua pendaftar staf (semua status, supaya peringatan "belum diterima" tahu namanya). Uid yang
/// tercantum di slot tetapi tidak punya pendaftar ikut sebagai kandidat berstatus `tidakAda`, memakai nama dari dokumen slot.
List<KandidatPenempatan> kandidatDari(List<PendaftarProgram> pendaftar, List<Slot> slot) {
  final hasil = <KandidatPenempatan>[
    for (final d in pendaftar)
      if (d.peran.staf)
        (
          uid: d.uid,
          nama: d.nama.isEmpty ? d.uid : d.nama,
          peran: d.peran.nilai,
          status: d.status.name,
          pilihanMapel: d.data.pilihanMapel,
        ),
  ];
  final ada = {for (final k in hasil) k.uid};
  for (final s in slot) {
    for (final (peran, tim) in [(Kontrak.peranTentor, s.tentor), (Kontrak.peranFasilitator, s.fasilitator)]) {
      for (final o in tim) {
        if (ada.add(o.uid)) hasil.add((uid: o.uid, nama: o.nama.isEmpty ? o.uid : o.nama, peran: peran, status: 'tidakAda', pilihanMapel: const <String>[]));
      }
    }
  }
  return hasil;
}

bool samaIsi(List<String> a, List<String> b) => a.length == b.length && a.toSet().length == b.toSet().length && a.toSet().containsAll(b);

bool samaSlot(SlotPenempatan a, SlotPenempatan b) => samaIsi(a.tentor, b.tentor) && samaIsi(a.fasilitator, b.fasilitator);

/// Id slot yang isinya berbeda antara [lokal] dan [dasar] (urutan mengikuti [lokal]).
List<String> slotBerubah(Iterable<SlotPenempatan> lokal, Map<String, SlotPenempatan> dasar) => [
  for (final s in lokal)
    if (dasar[s.id] == null || !samaSlot(s, dasar[s.id]!)) s.id,
];

/// Salinan [slot] dengan isi [peran] di slot [slotIds] diganti [uid].
List<SlotPenempatan> aturSel(List<SlotPenempatan> slot, {required String peran, required Iterable<String> slotIds, required List<String> uid}) {
  final ids = slotIds.toSet();
  return [
    for (final s in slot)
      if (!ids.contains(s.id))
        s
      else if (peran == Kontrak.peranTentor)
        (id: s.id, kelas: s.kelas, mapel: s.mapel, tentor: [...uid], fasilitator: s.fasilitator)
      else
        (id: s.id, kelas: s.kelas, mapel: s.mapel, tentor: s.tentor, fasilitator: [...uid]),
  ];
}

/// Mapel unik menurut urutan kemunculan.
List<String> mapelUnik(List<SlotPenempatan> slot) {
  final hasil = <String>[];
  for (final s in slot) {
    if (!hasil.contains(s.mapel)) hasil.add(s.mapel);
  }
  return hasil;
}

/// Jumlah sel kosong: slot tanpa tentor, dan mapel yang semua slotnya tanpa fasilitator.
int hitungSelKosong(List<SlotPenempatan> slot) {
  final kosongTentor = slot.where((s) => s.tentor.isEmpty).length;
  final kosongFasilitator = mapelUnik(slot).where((m) => slot.where((s) => s.mapel == m).every((s) => s.fasilitator.isEmpty)).length;
  return kosongTentor + kosongFasilitator;
}

/// Hasil saran: slot baru dan berapa sel yang diisi.
typedef HasilSaran = ({List<SlotPenempatan> slot, int terisi});

/// Isi sel kosong dari preferensi mapel kandidat DITERIMA, tanpa menimpa isian yang sudah ada. Hanya kandidat yang memilih
/// mapel slot itu yang dipakai; sel tanpa kandidat cocok dibiarkan kosong. Tiap orang paling banyak sekali (tentor: satu slot;
/// fasilitator: satu mapel). Yang paling sulit diisi (kandidat cocok paling sedikit) didahulukan, jadi hasilnya deterministik.
/// Untuk satu sel, kandidat yang menaruh mapel itu di nomor pilihan lebih kecil didahulukan (pilihan 1 dulu).
HasilSaran saranPenempatan(List<SlotPenempatan> slot, List<KandidatPenempatan> kandidat) {
  var kerja = [for (final s in slot) s];
  var terisi = 0;

  // Tentor: satu sel per slot kosong.
  while (true) {
    String? pilihSlot;
    List<KandidatPenempatan> pilihKandidat = const [];
    for (final s in kerja) {
      if (s.tentor.isNotEmpty) continue;
      final cocok = kandidatTersedia(kerja, kandidat, (slotId: s.id, peran: Kontrak.peranTentor)).where((k) => cocokPreferensi(k, s.mapel)).toList();
      if (cocok.isEmpty) continue;
      if (pilihSlot == null || cocok.length < pilihKandidat.length) {
        pilihSlot = s.id;
        pilihKandidat = cocok;
      }
    }
    if (pilihSlot == null) break;
    final s = kerja.firstWhere((x) => x.id == pilihSlot);
    // Nomor pilihan terkecil untuk mapel slot ini didahulukan, lalu orang yang cocok di paling sedikit slot kosong lain;
    // seri menurut urutan kandidat (nama).
    int peminat(KandidatPenempatan k) => kerja.where((x) => x.tentor.isEmpty && x.id != s.id && cocokPreferensi(k, x.mapel)).length;
    final orang = _terbaik(pilihKandidat, s.mapel, peminat);
    kerja = aturSel(kerja, peran: Kontrak.peranTentor, slotIds: [pilihSlot], uid: [orang.uid]);
    terisi++;
  }

  // Fasilitator: satu sel per mapel yang semua slotnya tanpa fasilitator.
  while (true) {
    String? pilihMapel;
    List<KandidatPenempatan> pilihKandidat = const [];
    for (final m in mapelUnik(kerja)) {
      final slotMapel = kerja.where((s) => s.mapel == m).toList();
      if (!slotMapel.every((s) => s.fasilitator.isEmpty)) continue;
      final cocok = kandidatTersedia(kerja, kandidat, (slotId: slotMapel.first.id, peran: Kontrak.peranFasilitator)).where((k) => cocokPreferensi(k, m)).toList();
      if (cocok.isEmpty) continue;
      if (pilihMapel == null || cocok.length < pilihKandidat.length) {
        pilihMapel = m;
        pilihKandidat = cocok;
      }
    }
    if (pilihMapel == null) break;
    final m = pilihMapel;
    bool kosongMapel(String mapel) => kerja.where((s) => s.mapel == mapel).every((s) => s.fasilitator.isEmpty);
    int peminat(KandidatPenempatan k) => mapelUnik(kerja).where((x) => x != m && kosongMapel(x) && cocokPreferensi(k, x)).length;
    final orang = _terbaik(pilihKandidat, m, peminat);
    kerja = aturSel(kerja, peran: Kontrak.peranFasilitator, slotIds: [for (final s in kerja) if (s.mapel == m) s.id], uid: [orang.uid]);
    terisi++;
  }
  return (slot: kerja, terisi: terisi);
}

/// Kandidat terbaik untuk [mapel] dari [calon] (semua memilih mapel itu): nomor pilihan terkecil, lalu [peminat] terkecil.
/// Seri: yang lebih dulu di [calon].
KandidatPenempatan _terbaik(List<KandidatPenempatan> calon, String mapel, int Function(KandidatPenempatan) peminat) {
  int nomor(KandidatPenempatan k) => nomorPilihan(k, mapel) ?? Kontrak.batasPilihanMapelMaks + 1;
  return calon.reduce((a, b) {
    final na = nomor(a), nb = nomor(b);
    if (na != nb) return nb < na ? b : a;
    return peminat(b) < peminat(a) ? b : a;
  });
}

/// Ganti id slot (`A_pk`) di [pesan] dengan sebutan ramah ("kelas A, PK"). [slot] memberi kelas dan mapel tiap id.
String pesanRamah(String pesan, List<SlotPenempatan> slot, ProgramBimbel program) {
  var hasil = pesan;
  // Daftar id mapel dalam kurung, mis. "(pk, pm)", dan kalimat "pk bukan pilihan mapel ...".
  hasil = hasil.replaceAllMapped(RegExp(r'\(([a-z0-9]+(?:, [a-z0-9]+)*)\)'), (m) {
    final ids = m[1]!.split(', ');
    if (!ids.every((i) => program.mapelId(i) != null)) return m[0]!;
    return '(${ids.map((i) => program.mapelId(i)!.tampil).join(', ')})';
  });
  for (final m in program.mapel) {
    if (hasil.startsWith('${m.id} bukan pilihan mapel')) hasil = hasil.replaceFirst(m.id, m.tampil);
  }
  // Id terpanjang dulu supaya id yang saling memuat tidak salah ganti.
  final urut = [...slot]..sort((a, b) => b.id.length.compareTo(a.id.length));
  for (final s in urut) {
    final sebutan = 'kelas ${s.kelas}, ${program.mapelId(s.mapel)?.tampil ?? s.mapel}';
    hasil = hasil.replaceAll('Slot ${s.id}', 'Kelas ${s.kelas}, ${program.mapelId(s.mapel)?.tampil ?? s.mapel}').replaceAll('slot ${s.id}', sebutan);
    hasil = hasil.replaceAll(RegExp('\\b${RegExp.escape(s.id)}\\b'), sebutan);
  }
  return hasil;
}
