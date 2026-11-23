// Peringkat dan klasemen program bimbel, dihitung di klien dari `skor` (kontrak bagian 11, A-04).
// Daftar `skor` dibaca SEKALI dengan `limit 300`; di atas itu peringkat tampil "300+". Semua fungsi murni.

/// Satu baris `skor` untuk peringkat.
typedef BarisSkor = ({String uid, String nama, int poin, int hadir});

/// Satu baris `skor` dengan kelas, untuk klasemen kelas.
typedef BarisSkorKelas = ({String uid, String nama, String kelas, int poin, int hadir});

/// Baris peringkat: [peringkat] memakai peringkat kompetisi standar (1, 2, 2, 4).
typedef BarisPeringkat = ({int peringkat, String uid, String nama, int poin, int hadir});

/// Posisi satu peserta: [peringkat] null bila tidak ada di daftar; [tampil] teks siap pakai ("12", "300+", atau "-").
typedef PosisiSaya = ({int? peringkat, String tampil, int total});

/// Klasemen satu kelas: jumlah peserta dan total poin.
typedef KlasemenKelas = ({String kelas, String label, int jumlah, int totalPoin});

/// Batas daftar skor yang dibaca klien (kuota peserta bimbel paling banyak 300).
const int batasPeringkat = 300;

/// Label kelas yang aman ditampilkan: kosong atau spasi saja menjadi "Tanpa kelas".
String labelKelas(String kelas) => kelas.trim().isEmpty ? 'Tanpa kelas' : kelas.trim();

/// Label nama yang aman ditampilkan: kosong atau spasi saja menjadi "(tanpa nama)".
String labelNama(String nama) => nama.trim().isEmpty ? '(tanpa nama)' : nama.trim();

int _banding(BarisSkor a, BarisSkor b) {
  var c = b.poin.compareTo(a.poin);
  if (c != 0) return c;
  c = b.hadir.compareTo(a.hadir);
  if (c != 0) return c;
  c = a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
  if (c != 0) return c;
  c = a.nama.compareTo(b.nama);
  if (c != 0) return c;
  // uid terakhir supaya urutan selalu deterministik.
  return a.uid.compareTo(b.uid);
}

/// Urutkan dan beri peringkat. Urutan: poin menurun, hadir menurun, nama menaik (tanpa beda huruf besar/kecil),
/// uid. Peringkat memakai kompetisi standar: peserta dengan POIN sama berbagi peringkat dan peringkat berikutnya
/// melompat (1, 2, 2, 4); hadir dan nama hanya menentukan urutan tampil di antara yang seri.
/// Daftar masukan tidak diubah.
List<BarisPeringkat> hitungPeringkat(List<BarisSkor> daftar) {
  final urut = List<BarisSkor>.of(daftar)..sort(_banding);
  final hasil = <BarisPeringkat>[];
  var peringkat = 0;
  for (var i = 0; i < urut.length; i++) {
    final b = urut[i];
    if (i == 0 || b.poin != urut[i - 1].poin) peringkat = i + 1;
    hasil.add((peringkat: peringkat, uid: b.uid, nama: b.nama, poin: b.poin, hadir: b.hadir));
  }
  return hasil;
}

/// Posisi [uid] di [daftar]. [total] = jumlah baris daftar.
/// Bila [uid] tidak ditemukan: daftar yang sudah penuh ([batas] baris atau lebih, jadi mungkin terpotong)
/// berarti peringkatnya di bawah batas, tampil "$batas+"; daftar yang belum penuh berarti belum punya skor, tampil "-".
/// Peringkat di atas [batas] juga tampil "$batas+".
PosisiSaya posisiSaya(List<BarisSkor> daftar, String uid, {int batas = batasPeringkat}) {
  final total = daftar.length;
  final urut = hitungPeringkat(daftar);
  for (final b in urut) {
    if (b.uid == uid) {
      return (peringkat: b.peringkat, tampil: b.peringkat > batas ? '$batas+' : '${b.peringkat}', total: total);
    }
  }
  return (peringkat: null, tampil: total >= batas ? '$batas+' : '-', total: total);
}

/// Klasemen per kelas: jumlah peserta dan total poin, urut total poin menurun lalu label menaik.
/// Kelas dikelompokkan setelah dipangkas; kelas kosong dikelompokkan sebagai "Tanpa kelas".
List<KlasemenKelas> klasemenKelas(List<BarisSkorKelas> daftar) {
  final jumlah = <String, int>{};
  final total = <String, int>{};
  for (final b in daftar) {
    final k = b.kelas.trim();
    jumlah[k] = (jumlah[k] ?? 0) + 1;
    total[k] = (total[k] ?? 0) + b.poin;
  }
  final hasil = [
    for (final k in jumlah.keys) (kelas: k, label: labelKelas(k), jumlah: jumlah[k]!, totalPoin: total[k]!),
  ]..sort((a, b) {
      final c = b.totalPoin.compareTo(a.totalPoin);
      return c != 0 ? c : a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
  return hasil;
}
