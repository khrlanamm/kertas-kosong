import 'dart:typed_data';

import 'package:portal/data/bimbel/model_alumni.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/tulis_alumni.dart';

import 'fake_repo_bimbel.dart';

/// Pengganti [TulisAlumni] untuk tes: menyimpan direktori di memori, mencatat setiap panggilan di [log], dan (bila [repo]
/// diberikan) mendorong daftar terbaru ke `FakeRepoBimbel.isiAlumni` supaya layar ikut berubah. Galat bisa diprogram per
/// operasi lewat [galat] (kunci: `unggahFoto`, `buat`, `ubah`, `hapus`, `hapusFoto`).
class TulisAlumniPalsu implements TulisAlumni {
  TulisAlumniPalsu({this.repo, Iterable<Alumni> awal = const []}) {
    for (final a in awal) {
      data[a.id] = a;
    }
  }

  final FakeRepoBimbel? repo;
  final Map<String, Alumni> data = {};
  final List<String> log = [];
  final Map<String, Object> galat = {};

  /// Berkas foto yang "ada" di Storage.
  final Set<String> berkas = {};
  int _id = 0;
  int _foto = 0;

  void _periksa(String op) {
    final g = galat[op];
    if (g != null) throw g;
  }

  void _dorong() => repo?.isiAlumni(data.values.toList());

  @override
  String idBaru() => 'alumniBaru${++_id}';

  @override
  Future<FotoAlumni> unggahFoto(String id, Uint8List data) async {
    log.add('unggahFoto:$id');
    _periksa('unggahFoto');
    final path = 'alumni/$id/foto-${++_foto}.jpg';
    berkas.add(path);
    return FotoAlumni(path: path, url: 'https://firebasestorage.googleapis.com/v0/b/uji/o/${Uri.encodeComponent(path)}?alt=media');
  }

  @override
  Future<void> hapusFoto(String path) async {
    log.add('hapusFoto:$path');
    _periksa('hapusFoto');
    berkas.remove(path);
  }

  @override
  Future<void> buat(String id, IsiAlumni isi, {required String uid, FotoAlumni? foto}) async {
    log.add('buat:$id');
    _periksa('buat');
    final sekarang = DateTime(2026, 12, 4, 9);
    data[id] = Alumni(
      id: id,
      isi: isi,
      fotoPath: foto?.path,
      fotoUrl: foto?.url,
      setuju: sekarang,
      setujuOleh: uid,
      dibuat: sekarang,
      diperbarui: sekarang,
      diperbaruiOleh: uid,
    );
    _dorong();
  }

  @override
  Future<void> ubah(String id, IsiAlumni isi, {required String uid, required bool gantiFoto, FotoAlumni? foto}) async {
    log.add('ubah:$id');
    _periksa('ubah');
    final lama = data[id];
    if (lama == null) throw const GalatBimbel(kode: 'not-found', pesan: 'Data tidak ditemukan.');
    data[id] = Alumni(
      id: id,
      isi: isi,
      fotoPath: gantiFoto ? foto?.path : lama.fotoPath,
      fotoUrl: gantiFoto ? foto?.url : lama.fotoUrl,
      setuju: lama.setuju,
      setujuOleh: lama.setujuOleh,
      dibuat: lama.dibuat,
      diperbarui: DateTime(2026, 12, 5, 9),
      diperbaruiOleh: uid,
    );
    _dorong();
  }

  @override
  Future<void> hapus(String id) async {
    log.add('hapus:$id');
    _periksa('hapus');
    data.remove(id);
    _dorong();
  }
}
