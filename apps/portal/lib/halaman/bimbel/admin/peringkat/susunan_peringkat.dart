import '../../../../data/bimbel/model_presensi.dart';
import '../../../../data/bimbel/model_program.dart' show TampilNama;
import '../../../../util/bimbel/peringkat.dart';
import '../pemantauan/hitungan.dart' show barisCsvBerangka;

// Susunan papan peringkat admin dan CSV-nya. Semua fungsi murni; urutan dan peringkat memakai util/bimbel/peringkat.dart.

/// Satu baris papan: peringkat kompetisi standar (seri berbagi nomor) beserta skor lengkapnya.
typedef BarisPapan = ({int peringkat, Skor skor});

/// Urutkan dan beri peringkat seluruh [skor]. Peringkat memakai `poin` mentah (sama dengan peringkat server, A-61);
/// tampilan poin memakai `Skor.poinTampil`.
List<BarisPapan> susunPapan(List<Skor> skor) {
  final peta = {for (final s in skor) s.uid: s};
  final urut = hitungPeringkat([for (final s in skor) (uid: s.uid, nama: s.nama, poin: s.poin, hadir: s.hadir)]);
  return [for (final b in urut) (peringkat: b.peringkat, skor: peta[b.uid]!)];
}

/// Saring papan menurut [kueri]: nama tampil mengandung kueri (tanpa beda huruf besar kecil). Kueri kosong = semua.
/// Nomor peringkat tidak berubah karena penyaringan.
List<BarisPapan> saringPapan(List<BarisPapan> papan, String kueri) {
  final k = kueri.trim().toLowerCase();
  if (k.isEmpty) return papan;
  return [
    for (final b in papan)
      if (labelNama(b.skor.nama).toLowerCase().contains(k)) b,
  ];
}

/// CSV papan peringkat. Poin memakai nilai tampil (tidak negatif).
String csvPeringkat(List<BarisPapan> papan) {
  final kepala = ['Peringkat', 'Nama', 'Kelas', 'Poin', 'Hadir', 'Lintas kelas', 'Bonus', 'Abstrak', 'Hadiah', 'Koreksi'];
  return barisCsvBerangka([
    kepala,
    for (final b in papan)
      [
        b.peringkat,
        labelNama(b.skor.nama),
        labelKelas(b.skor.kelas ?? ''),
        b.skor.poinTampil,
        b.skor.hadir,
        b.skor.lintas,
        b.skor.bonus,
        b.skor.abstrak,
        b.skor.hadiah,
        b.skor.koreksi,
      ],
  ]);
}

final RegExp _bentukSingkat = RegExp(r'^\S\.$');

/// Nama di `skor` kemungkinan belum sesuai pengaturan `tampilNama` program (nama diganti setelah skor dibuat), jadi perlu
/// hitung ulang. Perkiraan dari bentuk namanya: mode singkat memakai satu kata atau "Kata I."; mode lengkap yang semua
/// nama berkata banyaknya berbentuk "Kata I." dianggap masih singkat.
bool namaPerluHitungUlang(TampilNama mode, List<Skor> skor) {
  final banyakKata = [
    for (final s in skor)
      if (s.nama.trim().contains(RegExp(r'\s'))) s.nama.trim().split(RegExp(r'\s+')),
  ];
  if (banyakKata.isEmpty) return false;
  bool singkat(List<String> kata) => kata.length == 2 && _bentukSingkat.hasMatch(kata.last);
  return switch (mode) {
    TampilNama.singkat => banyakKata.any((k) => !singkat(k)),
    TampilNama.lengkap => banyakKata.every(singkat),
  };
}
