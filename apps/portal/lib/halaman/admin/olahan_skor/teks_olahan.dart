import '../../../data/model.dart';
import '../../../data/olahan_skor.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';

/// Kata dan warna tiap tingkat pemeriksaan. Artinya selalu dibawa kata atau ikon, bukan warna saja.
extension TampilanTingkat on TingkatSkor {
  String get kata => switch (this) {
    TingkatSkor.hijau => 'Hijau',
    TingkatSkor.kuning => 'Kuning',
    TingkatSkor.merah => 'Merah',
  };

  Nada get nada => switch (this) {
    TingkatSkor.hijau => Nada.sukses,
    TingkatSkor.kuning => Nada.peringatan,
    TingkatSkor.merah => Nada.bahaya,
  };
}

/// Nama pendek subtes [id] di layar admin (singkatan bila ada).
String namaPendekSubtes(Ujian u, String id) {
  final s = u.subtes.where((t) => t.id == id).firstOrNull;
  return s == null ? id : (s.singkatan.isEmpty ? s.nama : s.singkatan);
}

/// Cara hitung satu subtes dalam kalimat biasa.
String teksModel(SubtesOlahan s) => switch (s.model) {
  ModelSubtes.duaParameter => 'IRT dua parameter: tingkat kesulitan dan daya beda tiap soal ikut dihitung.',
  ModelSubtes.rasch => 'Rasch: hanya tingkat kesulitan soal yang dihitung, karena peserta kurang dari 100.',
  ModelSubtes.luar => 'Diolah developer di luar portal.',
  // Server juga memakai cara ini bila hampir semua soal dijawab sama oleh semua peserta.
  ModelSubtes.mentah => s.peserta < 50 ? 'Tanpa skor skala: peserta kurang dari 50.' : 'Tanpa skor skala: soal yang bisa membedakan peserta terlalu sedikit.',
};

/// "Skor 645,20" atau "Tanpa skor".
String teksSkorPeserta(double? skor) => skor == null ? 'Tanpa skor' : 'Skor ${formatAngka(skor, desimal: 2)}';

/// Letak masalah di depan peringatan: "PU nomor 3", "PU", atau null bila menyangkut seluruh tryout.
String? letakPeringatan(PeringatanSkor p, Ujian u, OlahanSkor o) {
  final id = p.subtesId;
  if (id == null) return null;
  final nama = namaPendekSubtes(u, id);
  if (p.soalId == null) return nama;
  final soal = [
    for (final s in o.subtes)
      if (s.id == id) ...s.soal,
  ].where((s) => s.id == p.soalId).firstOrNull;
  return soal == null ? nama : '$nama nomor ${soal.nomor}';
}
