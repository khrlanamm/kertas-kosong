// Pembantu murni penempatan tentor dan fasilitator ke slot (kelas x mapel) untuk editor admin.
//
// Mencerminkan `aturSlot` (docs/program-bimbel.md bagian 8.5) dan invarian 13 supaya layar memberi umpan balik
// sebelum memanggil fungsi. Tidak bergantung pada model Dart lain dan tidak membaca jam.

import '../../data/bimbel/kontrak.dart';

/// Satu slot `{kelas}_{mapel}` beserta uid tentor dan fasilitator yang ditempatkan.
typedef SlotPenempatan = ({String id, String kelas, String mapel, List<String> tentor, List<String> fasilitator});

/// Kandidat staf. `peran` = `Kontrak.peranTentor` atau `Kontrak.peranFasilitator`; `status` = `menunggu`,
/// `diterima`, atau `ditolak` (status pendaftar), atau `tidakAda` bila tidak ada lagi di daftar pendaftar. `pilihanMapel`
/// berisi id mapel pilihan (1..3).
typedef KandidatPenempatan = ({String uid, String nama, String peran, String status, List<String> pilihanMapel});

/// Peringatan penempatan. `lunak` true berarti hanya saran (server tetap menerima); false berarti server menolak
/// atau data tidak konsisten. `slotId` dan `uid` diisi bila relevan.
typedef PeringatanPenempatan = ({String jenis, bool lunak, String? slotId, String? uid, String pesan});

/// Hasil pemeriksaan. Hitungan adalah jumlah uid berbeda yang ditempatkan.
typedef HasilPenempatan = ({int hitungTentor, int hitungFasilitator, List<PeringatanPenempatan> peringatan});

/// Letak satu sel yang sedang diisi: slot dan peran (`tentor` atau `fasilitator`).
typedef SelTarget = ({String slotId, String peran});

/// Kandidat yang sudah memegang sel lain, beserta semua slotnya.
typedef KandidatDitempatkan = ({KandidatPenempatan kandidat, List<SlotPenempatan> slot});

/// Satu sel matriks. Sel tentor milik satu slot; sel fasilitator menggabungkan semua slot satu mapel
/// (fasilitator lazimnya memegang satu mapel di semua kelas). `seragam` false bila slot-slot itu punya fasilitator berbeda.
typedef SelMatriks = ({String jenis, String? kelas, List<String> slotIds, List<String> uid, bool seragam});

/// Satu baris matriks: satu mapel. `sel` berurutan: tentor tiap kelas (menurut `kelasUrut`), lalu fasilitator.
typedef BarisMatriks = ({String mapel, List<SelMatriks> sel});

/// Kode `jenis` peringatan penempatan.
abstract final class JenisPeringatanPenempatan {
  static const tentorLebihDariSatuSlot = 'tentorLebihDariSatuSlot';
  static const slotTanpaTentor = 'slotTanpaTentor';
  static const slotTanpaFasilitator = 'slotTanpaFasilitator';
  static const fasilitatorLebihDariSatuMapel = 'fasilitatorLebihDariSatuMapel';
  static const belumDiterima = 'belumDiterima';
  static const duplikatDiSlot = 'duplikatDiSlot';
  static const tidakCocokPreferensi = 'tidakCocokPreferensi';
  static const jumlahTentorTidakSesuai = 'jumlahTentorTidakSesuai';
  static const jumlahFasilitatorTidakSesuai = 'jumlahFasilitatorTidakSesuai';
}

/// Apakah [mapel] ada di pilihan mapel kandidat.
bool cocokPreferensi(KandidatPenempatan kandidat, String mapel) => kandidat.pilihanMapel.contains(mapel);

/// Nomor pilihan [mapel] bagi kandidat menurut urutan di formulir (1 = pilihan utama), atau null bila bukan pilihannya.
int? nomorPilihan(KandidatPenempatan kandidat, String mapel) {
  final i = kandidat.pilihanMapel.indexOf(mapel);
  return i < 0 ? null : i + 1;
}

/// Tanda preferensi di sel dan pemilih: "Pilihan 1" sampai "Pilihan 3", atau "Bukan pilihan mapel ini".
String teksPreferensi(int? nomor) => nomor == null ? 'Bukan pilihan mapel ini' : 'Pilihan $nomor';

/// Pilihan mapel bernomor menurut urutan pendaftar, mis. "1. PU, 2. PK". Satu pilihan ditulis tanpa nomor.
String teksPilihanMapel(List<String> mapel, String Function(String id) nama) {
  if (mapel.length == 1) return nama(mapel.single);
  return [for (var i = 0; i < mapel.length; i++) '${i + 1}. ${nama(mapel[i])}'].join(', ');
}

PeringatanPenempatan _p(String jenis, String pesan, {bool lunak = true, String? slotId, String? uid}) =>
    (jenis: jenis, lunak: lunak, slotId: slotId, uid: uid, pesan: pesan);

/// Periksa seluruh penempatan. [targetTentor] dan [targetFasilitator] (null = tidak diperiksa) dibandingkan dengan
/// jumlah uid berbeda yang ditempatkan. Urutan peringatan: menurut slot (urutan masukan), lalu per orang,
/// lalu jumlah. Uid yang sama dilaporkan sekali per jenis.
HasilPenempatan periksaPenempatan({
  required List<SlotPenempatan> slot,
  required List<KandidatPenempatan> kandidat,
  int? targetTentor,
  int? targetFasilitator,
}) {
  final peringatan = <PeringatanPenempatan>[];
  final nama = {for (final k in kandidat) k.uid: k.nama};
  String sebut(String uid) => nama[uid] ?? uid;
  KandidatPenempatan? cari(String uid, String peran) {
    for (final k in kandidat) {
      if (k.uid == uid && k.peran == peran) return k;
    }
    return null;
  }

  final slotTentor = <String, List<String>>{};
  final mapelFasilitator = <String, List<String>>{};
  final tentorUnik = <String>{};
  final fasilitatorUnik = <String>{};
  final sudahDilaporkan = <String>{};

  for (final s in slot) {
    if (s.tentor.isEmpty) {
      peringatan.add(_p(JenisPeringatanPenempatan.slotTanpaTentor, 'Slot ${s.id} belum punya tentor.', slotId: s.id));
    }
    if (s.fasilitator.isEmpty) {
      peringatan.add(_p(JenisPeringatanPenempatan.slotTanpaFasilitator, 'Slot ${s.id} belum punya fasilitator.', slotId: s.id));
    }
    for (final (peran, daftar) in [(Kontrak.peranTentor, s.tentor), (Kontrak.peranFasilitator, s.fasilitator)]) {
      final lihat = <String>{};
      for (final uid in daftar) {
        if (!lihat.add(uid) && sudahDilaporkan.add('dup|${s.id}|$peran|$uid')) {
          peringatan.add(_p(JenisPeringatanPenempatan.duplikatDiSlot, '${sebut(uid)} tercantum dua kali di slot ${s.id}.',
              lunak: false, slotId: s.id, uid: uid));
        }
        final k = cari(uid, peran);
        if (k == null || k.status != 'diterima') {
          if (sudahDilaporkan.add('terima|${s.id}|$peran|$uid')) {
            final pesan = switch (k?.status) {
              'ditolak' || 'tidakAda' => '${sebut(uid)} tidak lagi diterima sebagai $peran. Hapus dari slot ${s.id}.',
              _ => '${sebut(uid)} belum diterima sebagai $peran, jadi belum bisa ditempatkan di slot ${s.id}.',
            };
            peringatan.add(_p(JenisPeringatanPenempatan.belumDiterima, pesan, lunak: false, slotId: s.id, uid: uid));
          }
        } else if (!cocokPreferensi(k, s.mapel) && sudahDilaporkan.add('cocok|${s.id}|$peran|$uid')) {
          peringatan.add(_p(JenisPeringatanPenempatan.tidakCocokPreferensi,
              '${s.mapel} bukan pilihan mapel ${k.nama}.', slotId: s.id, uid: uid));
        }
        if (peran == Kontrak.peranTentor) {
          tentorUnik.add(uid);
          (slotTentor[uid] ??= []).add(s.id);
        } else {
          fasilitatorUnik.add(uid);
          final daftarMapel = mapelFasilitator[uid] ??= [];
          if (!daftarMapel.contains(s.mapel)) daftarMapel.add(s.mapel);
        }
      }
    }
  }

  for (final e in slotTentor.entries) {
    final slotIds = e.value.toSet().toList();
    if (slotIds.length > 1) {
      peringatan.add(_p(JenisPeringatanPenempatan.tentorLebihDariSatuSlot,
          '${sebut(e.key)} ditempatkan di ${slotIds.length} slot (${slotIds.join(', ')}).', uid: e.key));
    }
  }
  for (final e in mapelFasilitator.entries) {
    if (e.value.length > 1) {
      peringatan.add(_p(JenisPeringatanPenempatan.fasilitatorLebihDariSatuMapel,
          '${sebut(e.key)} memegang ${e.value.length} mapel (${e.value.join(', ')}); biasanya satu fasilitator untuk satu mapel.',
          uid: e.key));
    }
  }

  if (targetTentor != null && tentorUnik.length != targetTentor) {
    peringatan.add(_p(JenisPeringatanPenempatan.jumlahTentorTidakSesuai,
        'Tentor ditempatkan ${tentorUnik.length} orang, target $targetTentor.'));
  }
  if (targetFasilitator != null && fasilitatorUnik.length != targetFasilitator) {
    peringatan.add(_p(JenisPeringatanPenempatan.jumlahFasilitatorTidakSesuai,
        'Fasilitator ditempatkan ${fasilitatorUnik.length} orang, target $targetFasilitator.'));
  }

  return (hitungTentor: tentorUnik.length, hitungFasilitator: fasilitatorUnik.length, peringatan: peringatan);
}

/// Matriks tampilan: satu baris per mapel, kolom tentor tiap kelas lalu fasilitator. [kelasUrut] dan [mapelUrut]
/// bawaannya urutan kemunculan di [slot]. Kelas atau mapel tanpa slot tetap muncul dengan sel kosong
/// (`slotIds` kosong) bila disebut eksplisit.
List<BarisMatriks> matriks(List<SlotPenempatan> slot, {List<String>? kelasUrut, List<String>? mapelUrut}) {
  final kelas = kelasUrut ?? _unik(slot.map((s) => s.kelas));
  final mapel = mapelUrut ?? _unik(slot.map((s) => s.mapel));
  return [
    for (final m in mapel)
      (
        mapel: m,
        sel: [
          for (final k in kelas) _selTentor(slot, k, m),
          _selFasilitator(slot, m),
        ],
      ),
  ];
}

List<String> _unik(Iterable<String> a) {
  final hasil = <String>[];
  for (final x in a) {
    if (!hasil.contains(x)) hasil.add(x);
  }
  return hasil;
}

SelMatriks _selTentor(List<SlotPenempatan> slot, String kelas, String mapel) {
  final cocok = slot.where((s) => s.kelas == kelas && s.mapel == mapel).toList();
  return (
    jenis: Kontrak.peranTentor,
    kelas: kelas,
    slotIds: [for (final s in cocok) s.id],
    uid: _unik(cocok.expand((s) => s.tentor)),
    seragam: true,
  );
}

SelMatriks _selFasilitator(List<SlotPenempatan> slot, String mapel) {
  final cocok = slot.where((s) => s.mapel == mapel).toList();
  final gabungan = _unik(cocok.expand((s) => s.fasilitator));
  final seragam = cocok.every((s) => s.fasilitator.toSet().length == gabungan.length && s.fasilitator.toSet().containsAll(gabungan));
  return (
    jenis: Kontrak.peranFasilitator,
    kelas: null,
    slotIds: [for (final s in cocok) s.id],
    uid: gabungan,
    seragam: seragam,
  );
}

/// Kandidat yang boleh dipilih untuk sel [slotTarget]: peran cocok, sudah `diterima`, dan belum ditempatkan di
/// tempat lain atau sedang menempati sel itu. Untuk tentor "tempat lain" = slot mana pun selain target. Untuk
/// fasilitator = slot mapel lain (slot mapel yang sama di kelas lain tidak menghalangi karena satu fasilitator
/// lazim memegang satu mapel di semua kelas). Urutan: nomor pilihan mapel slot (pilihan 1 dulu, yang tidak memilihnya
/// paling akhir), lalu nama.
List<KandidatPenempatan> kandidatTersedia(
  List<SlotPenempatan> slot,
  List<KandidatPenempatan> kandidat,
  SelTarget slotTarget,
) {
  final ditemukan = slot.where((s) => s.id == slotTarget.slotId);
  if (ditemukan.isEmpty) return const [];
  final target = ditemukan.first;
  final tentor = slotTarget.peran == Kontrak.peranTentor;
  final menempati = (tentor ? target.tentor : target.fasilitator).toSet();
  final terpakaiLain = <String>{};
  for (final s in slot) {
    if (s.id == target.id) continue;
    if (tentor) {
      terpakaiLain.addAll(s.tentor);
    } else if (s.mapel != target.mapel) {
      terpakaiLain.addAll(s.fasilitator);
    }
  }
  final hasil = kandidat
      .where((k) => k.peran == slotTarget.peran && k.status == 'diterima')
      .where((k) => menempati.contains(k.uid) || !terpakaiLain.contains(k.uid))
      .toList();
  return hasil..sort(_menurutPilihan(target.mapel));
}

/// Kandidat yang sudah memegang sel lain tetapi masih boleh ditambahkan ke sel [slotTarget] (A-65): peran cocok, sudah
/// `diterima`, dan belum ada di sel itu. Sel fasilitator mencakup semua slot mapelnya. Urutannya sama dengan [kandidatTersedia].
List<KandidatDitempatkan> kandidatSudahDitempatkan(
  List<SlotPenempatan> slot,
  List<KandidatPenempatan> kandidat,
  SelTarget slotTarget,
) {
  final target = slot.where((s) => s.id == slotTarget.slotId).firstOrNull;
  if (target == null) return const [];
  final tentor = slotTarget.peran == Kontrak.peranTentor;
  final hasil = <KandidatDitempatkan>[];
  for (final k in kandidat) {
    if (k.peran != slotTarget.peran || k.status != 'diterima') continue;
    final dipegang = [for (final s in slot) if ((tentor ? s.tentor : s.fasilitator).contains(k.uid)) s];
    if (dipegang.isEmpty || dipegang.any((s) => tentor ? s.id == target.id : s.mapel == target.mapel)) continue;
    hasil.add((kandidat: k, slot: dipegang));
  }
  final urutan = _menurutPilihan(target.mapel);
  return hasil..sort((a, b) => urutan(a.kandidat, b.kandidat));
}

/// Urutan kandidat untuk satu mapel: nomor pilihannya (yang tidak memilihnya paling akhir), lalu nama.
int Function(KandidatPenempatan, KandidatPenempatan) _menurutPilihan(String mapel) => (a, b) {
  final ca = nomorPilihan(a, mapel) ?? Kontrak.batasPilihanMapelMaks + 1;
  final cb = nomorPilihan(b, mapel) ?? Kontrak.batasPilihanMapelMaks + 1;
  if (ca != cb) return ca.compareTo(cb);
  return a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
};
