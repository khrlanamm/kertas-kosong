// Pembantu murni langkah Penempatan: mengubah slot dan pendaftar menjadi masukan util/bimbel/penempatan.dart, menyimpan isian
// yang sedang disunting di atas isi server, dan menyusun saran penempatan dari preferensi mapel. Tanpa Flutter dan tanpa jam.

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

const List<String> peranStaf = [Kontrak.peranTentor, Kontrak.peranFasilitator];

/// Uid pemegang [peran] di [s].
List<String> isiPeran(SlotPenempatan s, String peran) => peran == Kontrak.peranTentor ? s.tentor : s.fasilitator;

/// Salinan [s] dengan isi [peran] diganti [uid].
SlotPenempatan gantiPeran(SlotPenempatan s, String peran, List<String> uid) => peran == Kontrak.peranTentor
    ? (id: s.id, kelas: s.kelas, mapel: s.mapel, tentor: [...uid], fasilitator: s.fasilitator)
    : (id: s.id, kelas: s.kelas, mapel: s.mapel, tentor: s.tentor, fasilitator: [...uid]);

/// Salinan [slot] dengan isi [peran] di slot [slotIds] diganti [uid].
List<SlotPenempatan> aturSel(List<SlotPenempatan> slot, {required String peran, required Iterable<String> slotIds, required List<String> uid}) {
  final ids = slotIds.toSet();
  return [for (final s in slot) ids.contains(s.id) ? gantiPeran(s, peran, uid) : s];
}

/// Papan yang sedang disunting: isian admin ini di atas isi server, dibandingkan per peran di tiap slot (A-208). Peran yang
/// tidak ia ubah selalu mengikuti server, jadi pekerjaan admin lain langsung tampil dan tidak tertimpa.
class PapanPenempatan {
  Map<String, SlotPenempatan> _isi = const {};
  Map<String, SlotPenempatan> _dasar = const {};
  Map<String, SlotPenempatan> _server = const {};

  /// Yang tampil di layar, per id slot.
  Map<String, SlotPenempatan> get isi => _isi;

  /// Isi server yang dilihat admin saat mulai mengubah tiap peran. Peran yang tidak diubah: isi server terbaru.
  Map<String, SlotPenempatan> get dasar => _dasar;

  /// Isian admin ini belum tersimpan.
  bool berubah(String slotId, String peran) => _beda(_isi[slotId], _dasar[slotId], peran);

  /// Isian yang belum tersimpan itu juga sudah diubah orang lain di server menjadi isi yang berbeda.
  bool bentrok(String slotId, String peran) => berubah(slotId, peran) && _beda(_server[slotId], _dasar[slotId], peran);

  static bool _beda(SlotPenempatan? a, SlotPenempatan? b, String peran) => a != null && b != null && !samaIsi(isiPeran(a, peran), isiPeran(b, peran));

  bool selBerubah(SelMatriks s) => s.slotIds.any((id) => berubah(id, s.jenis));
  bool selBentrok(SelMatriks s) => s.slotIds.any((id) => bentrok(id, s.jenis));

  /// Orang di sel [s] menurut server.
  List<String> isiServer(SelMatriks s) => {for (final id in s.slotIds) ...isiPeran(_server[id]!, s.jenis)}.toList();

  void sinkron(List<Slot> slot) {
    _server = {for (final s in slotPenempatanDari(slot)) s.id: s};
    _selaraskan();
  }

  /// Ganti isi [peran] di [slotIds]. [dasar]: isi [PapanPenempatan.dasar] saat admin mulai memilih, bila isi server bisa berganti
  /// sebelum pilihannya jadi. Slot yang sudah tidak ada dilewati.
  void atur(Iterable<String> slotIds, String peran, List<String> uid, {Map<String, SlotPenempatan>? dasar}) {
    for (final id in slotIds) {
      _isi = _ganti(_isi, id, peran, uid);
      if (dasar?[id] case final lama?) _dasar = _ganti(_dasar, id, peran, isiPeran(lama, peran));
    }
    _selaraskan();
  }

  /// "Pakai yang terbaru": isian [peran] di [slotIds] dibuang.
  void pakaiServer(Iterable<String> slotIds, String peran) {
    for (final id in slotIds) {
      if (_server[id] case final s?) _isi = _ganti(_isi, id, peran, isiPeran(s, peran));
    }
    _selaraskan();
  }

  /// "Tetap pakai isianku": isian tetap, dan isi server yang baru dilihat admin menjadi dasarnya.
  void tetapPakaiIsian(Iterable<String> slotIds, String peran) {
    for (final id in slotIds) {
      if (_server[id] case final s?) _dasar = _ganti(_dasar, id, peran, isiPeran(s, peran));
    }
    _selaraskan();
  }

  /// Perubahan di [slotIds] sudah diterima server. Isi server yang sudah berbeda dari dasarnya lebih baru daripada kiriman
  /// itu (server menolak kiriman yang dasarnya basi), jadi isi itulah yang dipakai.
  void tersimpan(Iterable<String> slotIds) {
    for (final id in slotIds) {
      for (final peran in peranStaf) {
        if (berubah(id, peran) && !bentrok(id, peran)) _server = _ganti(_server, id, peran, isiPeran(_isi[id]!, peran));
        pakaiServer([id], peran);
      }
    }
  }

  void buang() {
    _isi = _server;
    _selaraskan();
  }

  static Map<String, SlotPenempatan> _ganti(Map<String, SlotPenempatan> m, String id, String peran, List<String> uid) =>
      m[id] == null ? m : {...m, id: gantiPeran(m[id]!, peran, uid)};

  /// Peran yang belum diubah, dan yang isiannya sudah sama dengan isi server, mengikuti server. Sisanya tetap beserta dasarnya.
  void _selaraskan() {
    final isi = <String, SlotPenempatan>{};
    final dasar = <String, SlotPenempatan>{};
    for (final s in _server.values) {
      var (i, d) = (_isi[s.id] ?? s, _dasar[s.id] ?? s);
      for (final peran in peranStaf) {
        if (_beda(i, d, peran) && _beda(i, s, peran)) continue;
        i = gantiPeran(i, peran, isiPeran(s, peran));
        d = gantiPeran(d, peran, isiPeran(s, peran));
      }
      isi[s.id] = i;
      dasar[s.id] = d;
    }
    _isi = isi;
    _dasar = dasar;
  }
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
