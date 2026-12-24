import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:portal/data/model.dart';
import 'package:portal/data/olahan_skor.dart';
import 'package:portal/layanan/fungsi.dart';

// Pratinjau skor contoh berbentuk dokumen Firestore `ujian/{id}/olahan/skor`, dan fungsi skor palsu, untuk tes metode IRT.

/// Tryout dua subtes dengan metode IRT, ditutup 2 Mei 2027.
Ujian ujianIrt({DateTime? skorDihitung, MetodeSkor skorMetode = MetodeSkor.irt, bool hasilSegera = true}) => Ujian(
  id: 'u1',
  judul: 'Tryout Contoh',
  terbit: true,
  buka: DateTime.utc(2027, 5, 1),
  tutup: DateTime.utc(2027, 5, 2),
  subtes: const [
    Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1800, targetSoal: 30),
    Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200, targetSoal: 20),
  ],
  pengaturan: PengaturanUjian(hasilSegera: hasilSegera, metodeSkor: MetodeSkor.irt),
  skorDihitung: skorDihitung,
  skorMetode: skorMetode,
);

Map<String, Object?> ringkasanContoh({int peserta = 120}) => {
  'peserta': peserta,
  'rata': 500.4,
  'sd': 99.8,
  'min': 231.5,
  'maks': 783.2,
  'histogram': [1, 3, 8, 14, 20, 24, 22, 14, 8, 4, 1, 1, 0, 0, 0, 0],
};

Map<String, Object?> soalContoh(String id, int nomor, {double benar = 0.6, double? dayaBeda = 0.4, int disajikan = 120, String tanda = 'hijau'}) => {
  'id': id,
  'nomor': nomor,
  'benar': benar,
  'dayaBeda': dayaBeda,
  'a': 1.1,
  'b': 0.2,
  'disajikan': disajikan,
  'tanda': tanda,
};

Map<String, Object?> subtesContoh(String id, {String model = '2pl', int peserta = 120, int lembarKosong = 0, List<Map<String, Object?>>? soal}) => {
  'id': id,
  'model': model,
  'peserta': peserta,
  'lembarKosong': lembarKosong,
  'jumlahSoal': 20,
  'konvergen': true,
  'rataBenar': 11.6,
  'kr20': 0.78,
  'galat': model == 'luar' || model == 'mentah' ? null : 46.2,
  'korelasiMentah': 0.99,
  'skor': model == 'mentah' ? null : ringkasanContoh(peserta: peserta),
  'soal': soal ?? [soalContoh('$id-1', 1)],
};

Map<String, Object?> pesertaContoh(int i, {bool tanpaSkor = false}) => {
  'uid': 'uid-$i',
  'kode': 'P${'$i'.padLeft(3, '0')}',
  'nama': 'Peserta $i',
  'sekolah': i.isEven ? 'SMA Genap' : 'SMA Ganjil',
  'benar': 60 - i,
  'rata': tanpaSkor ? null : 700.0 - i,
  'hasil': {
    'pu': {'benar': 40 - i, 'kosong': 1, 'jumlah': 60, 'skor': tanpaSkor ? null : 710.0 - i},
  },
};

/// Dokumen pratinjau. [lain] menimpa kolom tingkat atas.
Map<String, Object?> olahanContoh({int peserta = 25, Map<String, Object?> lain = const {}}) => {
  'versi': 'v2',
  'dibuat': Timestamp.fromDate(DateTime.utc(2027, 5, 2, 3)),
  'oleh': 'Admin Contoh',
  'sumber': 'portal',
  'catatanSumber': '',
  'keadaan': 'pratinjau',
  'catatanTahan': '',
  'terbit': null,
  'peserta': peserta,
  'status': 'hijau',
  'bisaTerbit': true,
  'peringatan': const <Object?>[],
  'gabungan': ringkasanContoh(peserta: peserta),
  'subtes': [subtesContoh('pu'), subtesContoh('pk')],
  'skor': [for (var i = 1; i <= peserta; i++) pesertaContoh(i)],
  ...lain,
};

/// Mencatat semua panggilan skor; [galat] dilempar bila diisi.
class FungsiSkorPalsu implements LayananFungsi {
  final List<String> panggilan = [];
  Object? galat;
  bool pratinjau = true;
  MatriksSkor matriks = const MatriksSkor(versi: 'v2', soal: [], baris: []);

  T _catat<T>(String p, T hasil) {
    if (galat != null) throw galat!;
    panggilan.add(p);
    return hasil;
  }

  @override
  Future<({int peserta, bool pratinjau})> hitungSkor(String ujianId) async => _catat('hitung $ujianId', (peserta: 25, pratinjau: pratinjau));

  @override
  Future<int> terbitkanSkor(String ujianId, String versi, {bool paksa = false}) async => _catat('terbitkan $ujianId $versi paksa=$paksa', 25);

  @override
  Future<void> tahanSkor(String ujianId, String versi, String catatan) async => _catat('tahan $ujianId $versi "$catatan"', null);

  @override
  Future<int> tarikSkor(String ujianId) async => _catat('tarik $ujianId', 25);

  @override
  Future<MatriksSkor> matriksSkor(String ujianId, String versi) async => _catat('matriks $ujianId $versi', matriks);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
