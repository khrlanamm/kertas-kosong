import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/model.dart';
import 'package:portal/layanan/fungsi.dart';

// Bentuk keluaran callable tryout, termasuk dari server yang belum diperbarui.

/// `FirebaseFunctions` palsu: semua callable dijawab [jawaban], dan kirimannya dicatat.
class _Functions implements FirebaseFunctions {
  Map<Object?, Object?> jawaban = const {};
  final List<(String, Object?)> kiriman = [];

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) => _Callable(this, name);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Callable implements HttpsCallable {
  _Callable(this._f, this._nama);

  final _Functions _f;
  final String _nama;

  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    _f.kiriman.add((_nama, parameters));
    return _Hasil<T>(_f.jawaban as T);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Hasil<T> implements HttpsCallableResult<T> {
  _Hasil(this.data);

  @override
  final T data;
}

void main() {
  test('aturPengerjaan: batas dan menit yang benar-benar diberikan; server lama tanpa menit memakai menit yang diminta', () async {
    final f = _Functions();
    Future<({DateTime? batas, int menit})> tambah() =>
        LayananFungsi(f).aturPengerjaan(ujianId: 'u1', uid: 'x', subtesId: 'pu', aksi: AksiPengerjaan.tambahWaktu, menit: 30);
    final batas = DateTime.utc(2027, 5, 3, 4);

    f.jawaban = {'batas': batas.millisecondsSinceEpoch, 'menit': 3};
    var hasil = await tambah();
    expect((hasil.batas?.toUtc(), hasil.menit), (batas, 3));
    expect(f.kiriman.single.$1, 'aturPengerjaan');
    expect(f.kiriman.single.$2, {'ujianId': 'u1', 'uid': 'x', 'subtesId': 'pu', 'aksi': 'tambahWaktu', 'menit': 30});

    f.jawaban = {'batas': batas.millisecondsSinceEpoch};
    hasil = await tambah();
    expect((hasil.batas?.toUtc(), hasil.menit), (batas, 30));

    f.jawaban = {'batas': null, 'menit': 0};
    expect(await LayananFungsi(f).aturPengerjaan(ujianId: 'u1', uid: 'x', subtesId: 'pu', aksi: AksiPengerjaan.ulangAwal), (batas: null, menit: 0));
  });

  test('mulaiSubtes: selalu menyebut apakah hanya melanjutkan', () async {
    final f = _Functions()..jawaban = {'status': 'lanjut', 'sekarang': 1000, 'batas': 2000};
    await LayananFungsi(f).mulaiSubtes('u1', 'pu', lanjutSaja: true);
    await LayananFungsi(f).mulaiSubtes('u1', 'pu');
    expect([for (final k in f.kiriman) k.$1], ['mulaiSubtes', 'mulaiSubtes']);
    expect([for (final k in f.kiriman) k.$2], [
      {'ujianId': 'u1', 'subtesId': 'pu', 'lanjutSaja': true},
      {'ujianId': 'u1', 'subtesId': 'pu', 'lanjutSaja': false},
    ]);
  });

  test('kumpulkanSubtes: `otomatis` hanya dikirim saat waktu habis, dan `belumHabis` membawa batas dan jam server', () async {
    final f = _Functions()..jawaban = {'ok': true, 'semuaSelesai': true, 'benar': 12, 'jumlah': 20, 'kosong': 3};
    final hasil = await LayananFungsi(f).kumpulkanSubtes('u1', 'pu');
    expect(hasil, (semuaSelesai: true, benar: 12, jumlah: 20, kosong: 3, belumHabis: null));

    final sekarang = DateTime.utc(2027, 5, 3, 4);
    final batas = sekarang.add(const Duration(minutes: 10));
    f.jawaban = {'belumHabis': true, 'batas': batas.millisecondsSinceEpoch, 'sekarang': sekarang.millisecondsSinceEpoch};
    final belum = (await LayananFungsi(f).kumpulkanSubtes('u1', 'pu', otomatis: true)).belumHabis!;
    expect((belum.batas.toUtc(), belum.sekarang.toUtc()), (batas, sekarang));
    expect([for (final k in f.kiriman) k.$2], [
      {'ujianId': 'u1', 'subtesId': 'pu'},
      {'ujianId': 'u1', 'subtesId': 'pu', 'otomatis': true},
    ]);
  });
}
