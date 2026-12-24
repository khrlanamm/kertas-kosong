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

/// Sebutan orang yang namanya tidak diketahui lagi. Uid tidak pernah tampil di layar.
const String orangTidakTerdaftar = 'Seseorang yang tidak lagi terdaftar';

/// Kandidat staf: pendaftar staf yang dibaca layar (menunggu dan diterima, A-84), lalu orang di [slot] atau di isian [lokal] yang
/// tidak ada di antaranya, berstatus `tidakAda`. Nama mereka dari [namaDikenal] (nama lengkap dari pendaftarannya), dokumen slot
/// (bisa nama singkat), atau [orangTidakTerdaftar].
List<KandidatPenempatan> kandidatDari(
  List<PendaftarProgram> pendaftar,
  List<Slot> slot, {
  Iterable<SlotPenempatan> lokal = const [],
  Map<String, String> namaDikenal = const {},
}) {
  final hasil = <KandidatPenempatan>[
    for (final d in pendaftar)
      if (d.peran.staf)
        (
          uid: d.uid,
          nama: d.nama.isEmpty ? '(tanpa nama)' : d.nama,
          peran: d.peran.nilai,
          status: d.status.name,
          pilihanMapel: d.data.pilihanMapel,
        ),
  ];
  final ada = {for (final k in hasil) k.uid};
  final namaSlot = {
    for (final s in slot)
      for (final o in [...s.tentor, ...s.fasilitator])
        if (o.nama.isNotEmpty) o.uid: o.nama,
  };
  for (final s in [...slotPenempatanDari(slot), ...lokal]) {
    for (final peran in peranStaf) {
      for (final uid in isiPeran(s, peran)) {
        if (!ada.add(uid)) continue;
        hasil.add((uid: uid, nama: namaDikenal[uid] ?? namaSlot[uid] ?? orangTidakTerdaftar, peran: peran, status: 'tidakAda', pilihanMapel: const <String>[]));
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

/// Hasil saran: slot baru, jumlah sel yang diisi, dan jumlahnya menurut nomor pilihan orang yang mengisinya.
typedef HasilSaran = ({List<SlotPenempatan> slot, int terisi, Map<int, int> perNomor});

/// Isi sel kosong dari pilihan mapel kandidat DITERIMA, tanpa menimpa isian yang sudah ada: sebanyak mungkin sel terisi, lalu
/// sebanyak mungkin orang mendapat nomor pilihan terkecil (A-175). Orang yang sudah ditempatkan dan mapel yang bukan
/// pilihannya tidak dipakai; tiap orang mengisi paling banyak satu sel. Hasilnya tidak bergantung urutan [kandidat].
HasilSaran saranPenempatan(List<SlotPenempatan> slot, List<KandidatPenempatan> kandidat) {
  var hasil = slot;
  var terisi = 0;
  final perNomor = <int, int>{};

  void isi(String peran, List<({String mapel, List<String> slotIds})> sel) {
    final terpakai = {for (final s in slot) ...isiPeran(s, peran)};
    final orang = [
      for (final k in kandidat)
        if (k.peran == peran && k.status == 'diterima' && !terpakai.contains(k.uid)) k,
    ]..sort((a, b) {
        final nama = a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
        return nama != 0 ? nama : a.uid.compareTo(b.uid);
      });
    int? nomor(int o, int s) => nomorPilihan(orang[o], sel[s].mapel);
    // Pilihan 1, 2, 3 = 0, 1, 3: dua orang di Pilihan 2 lebih baik daripada satu di Pilihan 1 dan satu di Pilihan 3.
    int? biaya(int o, int s) {
      final n = nomor(o, s);
      return n == null ? null : n * (n - 1) ~/ 2;
    }

    for (final (s, o) in pasangkanTermurah(orang.length, sel.length, biaya).indexed) {
      if (o == null) continue;
      hasil = aturSel(hasil, peran: peran, slotIds: sel[s].slotIds, uid: [orang[o].uid]);
      terisi++;
      perNomor.update(nomor(o, s)!, (n) => n + 1, ifAbsent: () => 1);
    }
  }

  isi(Kontrak.peranTentor, [
    for (final s in slot)
      if (s.tentor.isEmpty) (mapel: s.mapel, slotIds: [s.id]),
  ]);
  isi(Kontrak.peranFasilitator, [
    for (final m in mapelUnik(slot))
      if (slot.where((s) => s.mapel == m).every((s) => s.fasilitator.isEmpty)) (mapel: m, slotIds: [for (final s in slot) if (s.mapel == m) s.id]),
  ]);
  return (slot: hasil, terisi: terisi, perNomor: perNomor);
}

/// Pasangkan [orang] ke [sel] (keduanya bernomor dari 0) supaya sel terisi sebanyak mungkin, lalu jumlah [biaya] sekecil
/// mungkin. [biaya] null: orang itu tidak boleh mengisi sel itu. Hasilnya nomor orang tiap sel, atau null bila tetap kosong.
///
/// Tiap putaran mengisi satu sel lagi lewat rangkaian termurah: orang yang belum dapat sel mengambil satu sel, penghuninya
/// pindah ke sel lain, dan seterusnya sampai ke sel kosong.
List<int?> pasangkanTermurah(int orang, int sel, int? Function(int orang, int sel) biaya) {
  final selOrang = List<int?>.filled(orang, null);
  final orangSel = List<int?>.filled(sel, null);
  while (true) {
    // Biaya termurah sampai ke tiap sel, dan orang yang mengambilnya di rangkaian itu.
    final jarak = List<int?>.filled(sel, null);
    final pengambil = List<int?>.filled(sel, null);
    final jarakOrang = [for (final s in selOrang) s == null ? 0 : null];
    for (var berubah = true; berubah;) {
      berubah = false;
      for (var o = 0; o < orang; o++) {
        final awal = jarakOrang[o];
        if (awal == null) continue;
        for (var s = 0; s < sel; s++) {
          final b = biaya(o, s);
          if (b == null || selOrang[o] == s) continue;
          final kini = jarak[s];
          if (kini != null && awal + b >= kini) continue;
          jarak[s] = awal + b;
          pengambil[s] = o;
          berubah = true;
          final penghuni = orangSel[s];
          if (penghuni != null) jarakOrang[penghuni] = awal + b - biaya(penghuni, s)!;
        }
      }
    }
    int? tujuan;
    for (var s = 0; s < sel; s++) {
      if (orangSel[s] == null && jarak[s] != null && (tujuan == null || jarak[s]! < jarak[tujuan]!)) tujuan = s;
    }
    if (tujuan == null) return orangSel;
    for (int? s = tujuan; s != null;) {
      final o = pengambil[s]!;
      final semula = selOrang[o];
      selOrang[o] = s;
      orangSel[s] = o;
      s = semula;
    }
  }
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
