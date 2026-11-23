import 'dart:async';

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
  _Keadaan({required this.ketat});

  final bool ketat;
  final List<PanggilanFungsi> panggilan = [];
  final Map<String, PenangananPanggilan> penanganan = {};

  Future<Map<String, Object?>> panggil(String nama, Map<String, Object?> data, {Duration? batas}) async {
    final p = PanggilanFungsi(nama, data, batas);
    panggilan.add(p);
    final penangan = penanganan[p.kunci] ?? penanganan[nama];
    if (penangan == null) {
      // Jam server tanpa program: jam perangkat (selisih nol), supaya layar yang menyelaraskan jam tidak perlu diprogram.
      if (nama == Kontrak.callableWaktuServer) return {'sekarangMs': DateTime.now().millisecondsSinceEpoch};
      if (ketat) throw StateError('Panggilan ${p.kunci} belum diprogram di FakeFungsiBimbel.');
      return <String, Object?>{};
    }
    return await penangan(data);
  }
}

/// Pengganti [FungsiBimbel] untuk tes: mencatat setiap panggilan dan menjawab sesuai program. Karena memakai metode berketik
/// asli [FungsiBimbel] di atas pemanggil palsu, parser keluaran dan pembungkus galat ikut teruji. Dipakai lewat
/// `fungsiBimbelProvider.overrideWithValue(fake)`.
///
/// Panggilan yang belum diprogram dijawab peta kosong (parser lunak memberi nilai bawaan), atau melempar [StateError] bila
/// [ketat] true. Pengecualian: `waktuServer` dijawab jam perangkat.
class FakeFungsiBimbel extends FungsiBimbel {
  FakeFungsiBimbel({bool ketat = false}) : this._(_Keadaan(ketat: ketat));

  FakeFungsiBimbel._(this._k) : super(_k.panggil);

  final _Keadaan _k;

  /// Semua panggilan menurut urutan.
  List<PanggilanFungsi> get panggilan => List.unmodifiable(_k.panggilan);

  /// Panggilan satu callable (dan satu aksi bila diberikan).
  List<PanggilanFungsi> panggilanUntuk(String nama, {String? aksi}) => [
    for (final p in _k.panggilan)
      if (p.nama == nama && (aksi == null || p.aksi == aksi)) p,
  ];

  /// Panggilan terakhir, atau null.
  PanggilanFungsi? get terakhir => _k.panggilan.isEmpty ? null : _k.panggilan.last;

  /// Jawab [nama] (dan [aksi]) dengan [respons] tetap.
  void atur(String nama, Map<String, Object?> respons, {String? aksi}) => _k.penanganan[kunciFungsi(nama, aksi)] = (_) => respons;

  /// Jawab dengan melempar [galat] (biasanya `GalatBimbel` atau `FirebaseFunctionsException`; apa pun yang dilempar
  /// dibungkus `GalatBimbel.dari` oleh [FungsiBimbel]).
  void aturGalat(String nama, Object galat, {String? aksi}) => _k.penanganan[kunciFungsi(nama, aksi)] = (_) => throw galat;

  /// Jawab dengan fungsi yang melihat data masukan.
  void aturDengan(String nama, PenangananPanggilan penangan, {String? aksi}) => _k.penanganan[kunciFungsi(nama, aksi)] = penangan;

  /// Tahan jawaban sampai [Completer] diselesaikan; dipakai untuk menguji keadaan memuat dan tombol yang dinonaktifkan.
  /// Selesaikan dengan `completer.complete({...})` atau `completer.completeError(galat)`.
  Completer<Map<String, Object?>> tahan(String nama, {String? aksi}) {
    final c = Completer<Map<String, Object?>>();
    _k.penanganan[kunciFungsi(nama, aksi)] = (_) => c.future;
    return c;
  }

  /// Hapus semua program dan catatan panggilan.
  void bersihkan() {
    _k.panggilan.clear();
    _k.penanganan.clear();
  }
}
