import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/model.dart' show Json;
import 'package:portal/layanan/aliran_dokumen.dart';

class _Meta implements SnapshotMetadata {
  const _Meta(this.isFromCache);
  @override
  final bool isFromCache;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _Ref implements DocumentReference<Json> {
  const _Ref(this.path);
  @override
  final String path;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _Dok implements QueryDocumentSnapshot<Json> {
  _Dok(this._isi, {bool cache = false, String jalur = 'a/1'}) : metadata = _Meta(cache), reference = _Ref(jalur);
  final Json? _isi;
  @override
  final SnapshotMetadata metadata;
  @override
  final DocumentReference<Json> reference;
  @override
  bool get exists => _isi != null;
  @override
  Json data() => _isi ?? const {};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Daftar implements QuerySnapshot<Json> {
  _Daftar(this.docs, {bool cache = false}) : metadata = _Meta(cache);
  @override
  final List<QueryDocumentSnapshot<Json>> docs;
  @override
  final SnapshotMetadata metadata;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('buangKosongDariCache', () {
    Future<List<bool>> jalankan(List<DocumentSnapshot<Json>> masuk) async =>
        [for (final d in await buangKosongDariCache(Stream.fromIterable(masuk)).toList()) d.exists];

    test('kosong dari cache saat luring tidak diteruskan; dokumen aslinya diteruskan', () async {
      expect(await jalankan([_Dok(null, cache: true), _Dok({'nama': 'Dewi'})]), [true]);
    });

    test('server memastikan dokumennya memang tidak ada: diteruskan sekali', () async {
      expect(await jalankan([_Dok(null, cache: true), _Dok(null), _Dok(null)]), [false]);
    });

    test('perubahan metadata saja tidak menyiarkan ulang isi yang sama', () async {
      final isi = {
        'a': [
          1,
          {'b': 2},
        ],
      };
      final sama = {
        'a': [
          1,
          {'b': 2},
        ],
      };
      expect(await jalankan([_Dok(isi, cache: true), _Dok(sama), _Dok({'a': 3})]), [true, true]);
    });

    test('galat diteruskan', () => expect(buangKosongDariCache(Stream.error(StateError('ditolak'))), emitsError(isStateError)));
  });

  group('buangDaftarKosongDariCache', () {
    Future<List<int>> jalankan(List<QuerySnapshot<Json>> masuk) async =>
        [for (final s in await buangDaftarKosongDariCache(Stream.fromIterable(masuk)).toList()) s.docs.length];

    test('kosong dari cache dibuang, kosong dari server diteruskan', () async {
      expect(await jalankan([_Daftar([], cache: true), _Daftar([])]), [0]);
    });

    test('isi sama tidak diulang; urutan yang berubah diteruskan', () async {
      final a = _Dok({'n': 1}, jalur: 'x/a');
      final b = _Dok({'n': 1}, jalur: 'x/b');
      expect(await jalankan([_Daftar([a, b], cache: true), _Daftar([a, b]), _Daftar([b, a])]), [2, 2]);
    });
  });

  test('dokumenServer: daftar kosong dari cache adalah galat, bukan "belum ada data"', () {
    expect(() => dokumenServer(_Daftar([], cache: true)), throwsA(isA<FirebaseException>().having((e) => e.code, 'code', 'unavailable')));
    expect(dokumenServer(_Daftar([])), isEmpty);
    expect(dokumenServer(_Daftar([_Dok({'n': 1})], cache: true)), hasLength(1));
  });
}
