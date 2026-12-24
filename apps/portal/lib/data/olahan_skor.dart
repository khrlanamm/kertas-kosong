import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import 'model.dart' show HasilSubtes;

// Pratinjau skor metode IRT, `ujian/{id}/olahan/skor` (A-189). Ditulis server, dibaca admin saja. Angka dan daftar yang hilang
// dibaca sebagai kosong; nilai yang menentukan boleh atau tidaknya terbit dibaca ke arah yang lebih hati-hati.

Map<Object?, Object?> _peta(Object? v) => v is Map ? v : const {};
String _teks(Object? v) => v is String ? v : '';
String? _teksAda(Object? v) => v is String && v.isNotEmpty ? v : null;
int _bulat(Object? v) => v is num && v.isFinite ? v.round() : 0;
double? _pecahan(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
DateTime? _waktu(Object? v) => v is Timestamp ? v.toDate() : null;
List<T> _daftar<T>(Object? v, T Function(Object? e) ubah) => v is List ? v.map(ubah).toList() : <T>[];

/// Hasil pemeriksaan otomatis, untuk seluruh pratinjau, satu peringatan, atau satu soal.
enum TingkatSkor {
  hijau,
  kuning,
  merah;

  /// Status pratinjau yang tidak dikenal dibaca [merah]: menerbitkannya harus disengaja.
  static TingkatSkor dari(Object? v, {TingkatSkor bawaan = merah}) => values.where((t) => t.name == v).firstOrNull ?? bawaan;
}

enum KeadaanOlahan {
  pratinjau,
  ditahan,
  terbit;

  static KeadaanOlahan dari(Object? v) => values.where((k) => k.name == v).firstOrNull ?? pratinjau;
}

/// Cara satu subtes dihitung. Server memilihnya dari jumlah peserta; [luar] = skornya diolah developer di luar portal.
enum ModelSubtes {
  duaParameter('2pl'),
  rasch('rasch'),
  mentah('mentah'),
  luar('luar');

  const ModelSubtes(this.nilai);

  /// Nilai di Firestore.
  final String nilai;

  static ModelSubtes dari(Object? v) => values.where((m) => m.nilai == v).firstOrNull ?? mentah;
}

class PeringatanSkor {
  const PeringatanSkor({required this.tingkat, required this.pesan, this.kode = '', this.subtesId, this.soalId});

  final TingkatSkor tingkat;
  final String pesan;
  final String kode;
  final String? subtesId;
  final String? soalId;

  factory PeringatanSkor.dariMap(Object? v) {
    final m = _peta(v);
    return PeringatanSkor(
      tingkat: TingkatSkor.dari(m['tingkat']),
      pesan: _teks(m['pesan']),
      kode: _teks(m['kode']),
      subtesId: _teksAda(m['subtesId']),
      soalId: _teksAda(m['soalId']),
    );
  }
}

class RingkasanSkor {
  const RingkasanSkor({this.peserta = 0, this.rata = 0, this.sd = 0, this.min = 0, this.maks = 0, this.histogram = const []});

  /// Skala skor dan lebar satu kotak histogram.
  static const int skalaMin = 200;
  static const int skalaMaks = 1000;
  static const int lebarKotak = 50;
  static const int jumlahKotak = (skalaMaks - skalaMin) ~/ lebarKotak;

  /// 0 = tidak ada skor (mis. rata-rata saat ada subtes tanpa skor skala).
  final int peserta;
  final double rata;
  final double sd;
  final double min;
  final double maks;

  /// Jumlah peserta per kotak, [jumlahKotak] angka dari skor terendah.
  final List<int> histogram;

  factory RingkasanSkor.dariMap(Object? v) {
    final m = _peta(v);
    final kotak = _daftar(m['histogram'], _bulat);
    return RingkasanSkor(
      peserta: _bulat(m['peserta']),
      rata: _pecahan(m['rata']) ?? 0,
      sd: _pecahan(m['sd']) ?? 0,
      min: _pecahan(m['min']) ?? 0,
      maks: _pecahan(m['maks']) ?? 0,
      histogram: [for (var i = 0; i < jumlahKotak; i++) i < kotak.length ? kotak[i] : 0],
    );
  }
}

class SoalOlahan {
  const SoalOlahan({required this.id, required this.nomor, required this.benar, this.dayaBeda, this.disajikan, this.tanda = TingkatSkor.hijau});

  final String id;
  final int nomor;

  /// Bagian peserta yang menjawab benar, 0 sampai 1.
  final double benar;

  /// Korelasi jawaban soal ini dengan soal lainnya. Negatif: peserta yang nilainya tinggi justru lebih sering salah.
  final double? dayaBeda;

  /// Jumlah peserta yang mendapat soal ini; null bila tidak diketahui.
  final int? disajikan;
  final TingkatSkor tanda;

  /// Tidak dihitung untuk siapa pun: dianulir developer, atau ditambahkan setelah semua peserta memulai.
  bool get tidakDihitung => disajikan == 0;

  factory SoalOlahan.dariMap(Object? v) {
    final m = _peta(v);
    return SoalOlahan(
      id: _teks(m['id']),
      nomor: _bulat(m['nomor']),
      benar: _pecahan(m['benar']) ?? 0,
      dayaBeda: _pecahan(m['dayaBeda']),
      disajikan: m['disajikan'] is num ? _bulat(m['disajikan']) : null,
      tanda: TingkatSkor.dari(m['tanda'], bawaan: TingkatSkor.hijau),
    );
  }
}

class SubtesOlahan {
  const SubtesOlahan({
    required this.id,
    required this.model,
    this.peserta = 0,
    this.lembarKosong = 0,
    this.jumlahSoal = 0,
    this.konvergen = true,
    this.rataBenar = 0,
    this.kr20,
    this.galat,
    this.skor,
    this.soal = const [],
  });

  final String id;
  final ModelSubtes model;

  /// Peserta yang menjawab minimal satu soal.
  final int peserta;

  /// Peserta yang memulai tetapi tidak menjawab satu soal pun; bernilai 200.
  final int lembarKosong;
  final int jumlahSoal;
  final bool konvergen;
  final double rataBenar;
  final double? kr20;

  /// Galat baku rata-rata per peserta, dalam poin skor.
  final double? galat;

  /// Null bila [model] mentah.
  final RingkasanSkor? skor;
  final List<SoalOlahan> soal;

  factory SubtesOlahan.dariMap(Object? v) {
    final m = _peta(v);
    return SubtesOlahan(
      id: _teks(m['id']),
      model: ModelSubtes.dari(m['model']),
      peserta: _bulat(m['peserta']),
      lembarKosong: _bulat(m['lembarKosong']),
      jumlahSoal: _bulat(m['jumlahSoal']),
      konvergen: m['konvergen'] == true,
      rataBenar: _pecahan(m['rataBenar']) ?? 0,
      kr20: _pecahan(m['kr20']),
      galat: _pecahan(m['galat']),
      skor: m['skor'] is Map ? RingkasanSkor.dariMap(m['skor']) : null,
      soal: _daftar(m['soal'], SoalOlahan.dariMap),
    );
  }
}

class PesertaOlahan {
  const PesertaOlahan({required this.uid, required this.kode, this.nama = '', this.sekolah = '', this.benar = 0, this.rata, this.hasil = const {}});

  final String uid;

  /// Kode tanpa nama ("P001"), sama dengan kolom pertama berkas data olahan.
  final String kode;
  final String nama;
  final String sekolah;
  final int benar;

  /// Null bila ada subtes tanpa skor skala.
  final double? rata;

  /// Subtes yang tidak dimulai tidak ada kuncinya.
  final Map<String, HasilSubtes> hasil;

  factory PesertaOlahan.dariMap(Object? v) {
    final m = _peta(v);
    return PesertaOlahan(
      uid: _teks(m['uid']),
      kode: _teks(m['kode']),
      nama: _teks(m['nama']),
      sekolah: _teks(m['sekolah']),
      benar: _bulat(m['benar']),
      rata: _pecahan(m['rata']),
      hasil: {for (final e in _peta(m['hasil']).entries) '${e.key}': HasilSubtes.dariMap(e.value)},
    );
  }
}

/// Versi yang sekarang tampil ke peserta.
class SkorTerbit {
  const SkorTerbit({required this.versi, this.waktu, this.oleh = ''});

  final String versi;
  final DateTime? waktu;
  final String oleh;

  static SkorTerbit? dariMap(Object? v) => v is Map ? SkorTerbit(versi: _teks(v['versi']), waktu: _waktu(v['waktu']), oleh: _teks(v['oleh'])) : null;
}

class OlahanSkor {
  const OlahanSkor({
    required this.versi,
    this.dibuat,
    this.oleh = '',
    this.dariDeveloper = false,
    this.catatanSumber = '',
    this.keadaan = KeadaanOlahan.pratinjau,
    this.catatanTahan = '',
    this.terbit,
    this.peserta = 0,
    this.status = TingkatSkor.merah,
    this.bisaTerbit = false,
    this.peringatan = const [],
    this.gabungan = const RingkasanSkor(),
    this.subtes = const [],
    this.skor = const [],
  });

  /// Berubah tiap perhitungan. Dikirim balik saat menerbitkan, supaya yang terbit selalu yang diperiksa admin.
  final String versi;
  final DateTime? dibuat;
  final String oleh;
  final bool dariDeveloper;
  final String catatanSumber;
  final KeadaanOlahan keadaan;
  final String catatanTahan;
  final SkorTerbit? terbit;
  final int peserta;
  final TingkatSkor status;
  final bool bisaTerbit;

  /// Merah lebih dulu.
  final List<PeringatanSkor> peringatan;

  /// Sebaran skor rata-rata semua subtes.
  final RingkasanSkor gabungan;
  final List<SubtesOlahan> subtes;

  /// Urut peringkat.
  final List<PesertaOlahan> skor;

  /// Peserta melihat skor dari perhitungan lain, bukan yang ada di pratinjau ini.
  bool get terbitVersiLain => terbit != null && terbit!.versi != versi;

  factory OlahanSkor.dariMap(Object? v) {
    final m = _peta(v);
    final peringatan = _daftar(m['peringatan'], PeringatanSkor.dariMap);
    return OlahanSkor(
      versi: _teks(m['versi']),
      dibuat: _waktu(m['dibuat']),
      oleh: _teks(m['oleh']),
      dariDeveloper: m['sumber'] == 'developer',
      catatanSumber: _teks(m['catatanSumber']),
      keadaan: KeadaanOlahan.dari(m['keadaan']),
      catatanTahan: _teks(m['catatanTahan']),
      terbit: SkorTerbit.dariMap(m['terbit']),
      peserta: _bulat(m['peserta']),
      status: TingkatSkor.dari(m['status']),
      bisaTerbit: m['bisaTerbit'] == true,
      peringatan: [
        ...peringatan.where((p) => p.tingkat == TingkatSkor.merah),
        ...peringatan.where((p) => p.tingkat != TingkatSkor.merah),
      ],
      gabungan: RingkasanSkor.dariMap(m['gabungan']),
      subtes: _daftar(m['subtes'], SubtesOlahan.dariMap),
      skor: _daftar(m['skor'], PesertaOlahan.dariMap),
    );
  }
}

/// Jawaban semua peserta per soal, tanpa nama (`hitungSkor` aksi `matriks`).
class MatriksSkor {
  const MatriksSkor({required this.versi, required this.soal, required this.baris});

  /// Huruf untuk soal yang tidak pernah ditampilkan ke peserta itu.
  static const String tidakDisajikan = '-';

  final String versi;
  final List<({String id, String subtesId, int nomor})> soal;

  /// `nilai`: satu huruf per soal sesuai urutan [soal]: `1` benar, `0` salah, `k` kosong, [tidakDisajikan].
  final List<({String kode, String nilai})> baris;

  factory MatriksSkor.dariMap(Object? v) {
    final m = _peta(v);
    return MatriksSkor(
      versi: _teks(m['versi']),
      soal: _daftar(m['soal'], (e) {
        final s = _peta(e);
        return (id: _teks(s['id']), subtesId: _teks(s['subtesId']), nomor: _bulat(s['nomor']));
      }),
      baris: _daftar(m['baris'], (e) {
        final b = _peta(e);
        return (kode: _teks(b['kode']), nilai: _teks(b['nilai']));
      }),
    );
  }

  /// Tabel untuk CSV: kode peserta, lalu satu kolom `{subtesId}-{nomor}` per soal. Soal yang tidak disajikan menjadi sel kosong:
  /// tanda `-` akan diberi petik oleh pelindung rumus Excel di `selCsv`.
  List<List<Object?>> get tabel => [
    ['kode', for (final s in soal) '${s.subtesId}-${s.nomor}'],
    for (final b in baris)
      [
        b.kode,
        for (var i = 0; i < soal.length; i++) i < b.nilai.length && b.nilai[i] != tidakDisajikan ? b.nilai[i] : null,
      ],
  ];
}
