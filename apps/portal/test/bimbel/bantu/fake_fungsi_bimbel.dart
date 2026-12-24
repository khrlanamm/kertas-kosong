import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/layanan/bimbel/fungsi_bimbel.dart';

/// Satu panggilan callable yang tercatat: [nama] callable, [data] persis yang dikirim, dan [batas] waktunya.
class PanggilanFungsi {
  const PanggilanFungsi(this.nama, this.data, this.batas);

  final String nama;
  final Map<String, Object?> data;
  final Duration? batas;

  /// `aksi` untuk callable berparameter aksi, selain itu null.
  String? get aksi => data['aksi'] is String ? data['aksi'] as String : null;

  /// `nama` atau `nama.aksi`, sama dengan kunci pemrograman respons.
  String get kunci => kunciFungsi(nama, aksi);

  @override
  String toString() => 'PanggilanFungsi($kunci, $data)';
}

/// Kunci pemrograman respons: `nama` atau `nama.aksi`.
String kunciFungsi(String nama, [String? aksi]) => aksi == null ? nama : '$nama.$aksi';

typedef PenangananPanggilan = FutureOr<Map<String, Object?>> Function(Map<String, Object?> data);

class _Keadaan {
  _Keadaan({required this.longgar});

  final bool longgar;
  final List<PanggilanFungsi> panggilan = [];
  final Map<String, PenangananPanggilan> penanganan = {};

  /// Kunci panggilan yang belum diprogram (mode ketat) dan belum diakui lewat `ambilTakDiprogram`.
  final List<String> takDiprogram = [];
  bool _penjagaTerpasang = false;

  Future<Map<String, Object?>> panggil(String nama, Map<String, Object?> data, {Duration? batas}) async {
    final p = PanggilanFungsi(nama, data, batas);
    panggilan.add(p);
    final penangan = penanganan[p.kunci] ?? penanganan[nama];
    if (penangan == null) {
      // Jam server tanpa program: jam perangkat (selisih nol), supaya layar yang menyelaraskan jam tidak perlu diprogram.
      if (nama == Kontrak.callableWaktuServer) return {'sekarangMs': DateTime.now().millisecondsSinceEpoch};
      if (longgar) return <String, Object?>{};
      takDiprogram.add(p.kunci);
      _pasangPenjaga();
      throw StateError(
        'Panggilan ${p.kunci} (callable "$nama", aksi ${p.aksi == null ? 'tidak ada' : '"${p.aksi}"'}, kunci data: ${p.data.keys.join(', ')}) '
        'belum diprogram di FakeFungsiBimbel. Program jawabannya dengan atur, aturGalat, aturDengan, atau tahan; '
        'atau pakai FakeFungsiBimbel(longgar: true) hanya bila tes ini memang tidak peduli pada callable.',
      );
    }
    return await penangan(data);
  }

  /// `FungsiBimbel` membungkus semua galat pemanggil menjadi `GalatBimbel`, dan layar bisa saja menelannya. Karena itu panggilan
  /// yang belum diprogram juga dicatat, dan tes gagal saat selesai bila catatannya tidak diakui (seperti `takeException`).
  void _pasangPenjaga() {
    if (_penjagaTerpasang) return;
    try {
      addTearDown(() {
        _penjagaTerpasang = false;
        if (takDiprogram.isEmpty) return;
        final daftar = takDiprogram.join(', ');
        takDiprogram.clear();
        fail(
          'FakeFungsiBimbel menerima panggilan yang belum diprogram: $daftar. Program jawabannya, hapus panggilan itu dari kode, '
          'atau akui dengan ambilTakDiprogram() bila tes memang menguji penolakan itu.',
        );
      });
      _penjagaTerpasang = true;
    } catch (_) {
      // Dipanggil di luar tes (tanpa addTearDown): StateError yang dilempar tetap sampai ke pemanggil.
    }
  }
}

/// Pengganti [FungsiBimbel] untuk tes: mencatat setiap panggilan dan menjawab sesuai program. Karena memakai metode berketik
/// asli [FungsiBimbel] di atas pemanggil palsu, parser keluaran dan pembungkus galat ikut teruji. Dipakai lewat
/// `fungsiBimbelProvider.overrideWithValue(fake)`.
///
/// KETAT secara bawaan: callable yang belum diprogram melempar [StateError] (berisi nama callable dan aksi). Karena
/// [FungsiBimbel] membungkus galat itu menjadi `GalatBimbel` dan layar bisa menampilkannya sebagai pesan biasa, panggilan itu
/// juga dicatat dan tes GAGAL saat selesai kecuali dia diakui lewat [ambilTakDiprogram]. Dengan begitu panggilan tak terduga
/// (mis. panggilan destruktif tambahan) tidak lolos diam-diam. Pengecualian: `waktuServer` dijawab jam perangkat.
///
/// Program tanpa aksi (`atur(Kontrak.callableKelolaProgram, ...)`) menjawab semua aksi callable itu; sebut [aksi] bila callable
/// berparameter aksi supaya aksi lain tetap tertangkap.
///
/// [longgar] true menjawab peta kosong untuk panggilan yang belum diprogram (parser lunak memberi nilai bawaan). Pakai hanya
/// untuk tes yang benar-benar tidak peduli pada callable, dan tulis alasannya di komentar tepat di atasnya.
class FakeFungsiBimbel extends FungsiBimbel {
  FakeFungsiBimbel({bool longgar = false}) : this._(_Keadaan(longgar: longgar));

  FakeFungsiBimbel._(this._k) : super(_k.panggil);

  final _Keadaan _k;

  /// Pemanggil mentah tanpa pembungkus [FungsiBimbel]: galatnya (mis. [StateError] panggilan yang belum diprogram) tidak
  /// diubah menjadi `GalatBimbel`.
  PemanggilFungsi get pemanggil => _k.panggil;

  /// Semua panggilan menurut urutan.
  List<PanggilanFungsi> get panggilan => List.unmodifiable(_k.panggilan);

  /// Kunci (`nama` atau `nama.aksi`) semua panggilan menurut urutan, untuk penegasan daftar lengkap:
  /// `expect(fungsi.kunciPanggilan, [Kontrak.callableKeluarProgram])`.
  List<String> get kunciPanggilan => [for (final p in _k.panggilan) p.kunci];

  /// Panggilan satu callable (dan satu aksi bila diberikan).
  List<PanggilanFungsi> panggilanUntuk(String nama, {String? aksi}) => [
    for (final p in _k.panggilan)
      if (p.nama == nama && (aksi == null || p.aksi == aksi)) p,
  ];

  /// [nama] (dan [aksi]) sudah punya jawaban dengan kunci persis itu. Dipakai pembantu tes untuk memasang jawaban bawaan
  /// tanpa menimpa jawaban yang sudah diprogram tes.
  bool diprogram(String nama, {String? aksi}) => _k.penanganan.containsKey(kunciFungsi(nama, aksi));

  /// Panggilan terakhir, atau null.
  PanggilanFungsi? get terakhir => _k.panggilan.isEmpty ? null : _k.panggilan.last;

  /// Kunci panggilan yang belum diprogram sejak pengambilan terakhir. Pemanggilan ini MENGAKUI catatannya (mengosongkannya);
  /// hanya untuk tes yang memang menguji penolakan itu. Tanpa pengakuan, tes gagal saat selesai.
  List<String> ambilTakDiprogram() {
    final daftar = List<String>.of(_k.takDiprogram);
    _k.takDiprogram.clear();
    return daftar;
  }

  /// Jawab [nama] (dan [aksi]) dengan [respons] tetap.
  void atur(String nama, Map<String, Object?> respons, {String? aksi}) => _k.penanganan[kunciFungsi(nama, aksi)] = (_) => respons;

  /// Jawab dengan melempar [galat] (biasanya `GalatBimbel` atau `FirebaseFunctionsException`; apa pun yang dilempar
  /// dibungkus `GalatBimbel.dari` oleh [FungsiBimbel]).
  void aturGalat(String nama, Object galat, {String? aksi}) => _k.penanganan[kunciFungsi(nama, aksi)] = (_) => throw galat;

  /// Jawab dengan fungsi yang melihat data masukan.
  void aturDengan(String nama, PenangananPanggilan penangan, {String? aksi}) => _k.penanganan[kunciFungsi(nama, aksi)] = penangan;

  /// Tahan jawaban sampai [Completer] diselesaikan; dipakai untuk menguji keadaan memuat dan tombol yang dinonaktifkan.
  /// Selesaikan dengan `completer.complete({...})` atau `completer.completeError(galat)` sebelum tes berakhir: panggilan yang
  /// masih ditunggu menyisakan pewaktu `pantauPanggilan` ("A Timer is still pending").
  Completer<Map<String, Object?>> tahan(String nama, {String? aksi}) {
    final c = Completer<Map<String, Object?>>();
    _k.penanganan[kunciFungsi(nama, aksi)] = (_) => c.future;
    return c;
  }

  /// Hapus semua program dan catatan panggilan (termasuk catatan panggilan yang belum diprogram).
  void bersihkan() {
    _k.panggilan.clear();
    _k.penanganan.clear();
    _k.takDiprogram.clear();
  }
}
