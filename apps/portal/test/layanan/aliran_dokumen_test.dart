import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/model.dart' show Json;
import 'package:portal/layanan/aliran_dokumen.dart';
import 'package:portal/layanan/repo.dart';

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
  String get id => reference.path.split('/').last;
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

// Koleksi `sesi` (atau `pengerjaan` di bawahnya) palsu untuk `Repo.adaPeserta` dan `Repo.ambilJejak`: menyaring `isEqualTo` seperti
// Firestore. Saat luring, SDK web menjawab daftar kosong bertanda cache, atau galat bila yang diminta jawaban server.
// ignore: subtype_of_sealed_class
class _Sesi implements CollectionReference<Json> {
  _Sesi(this.isi, {this.luring = false});
  final List<Json> isi;
  final bool luring;
  @override
  Future<QuerySnapshot<Json>> get([GetOptions? options]) async {
    if (luring && options?.source == Source.server) throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    return _Daftar([if (!luring) for (final d in isi) _Dok(d)], cache: luring);
  }

  @override
  dynamic noSuchMethod(Invocation i) => switch (i.memberName) {
    #where => _Sesi([
      for (final d in isi)
        if (d[i.positionalArguments.single] == i.namedArguments[#isEqualTo]) d,
    ], luring: luring),
    #limit => _Sesi(isi.take(i.positionalArguments.single as int).toList(), luring: luring),
    _ => super.noSuchMethod(i),
  };
}

// Koleksi `pengguna` palsu untuk `Repo.pantauSemuaPengguna`. `orderBy('nama')` mengurutkan menurut kode huruf, seperti Firestore.
// ignore: subtype_of_sealed_class
class _Akun implements CollectionReference<Json> {
  _Akun(this.isi);
  final List<(String, String)> isi;
  @override
  Stream<QuerySnapshot<Json>> snapshots({bool includeMetadataChanges = false, ListenSource source = ListenSource.defaultSource}) =>
      Stream.value(_Daftar([for (final (uid, nama) in isi) _Dok({'nama': nama}, jalur: 'pengguna/$uid')]));
  @override
  dynamic noSuchMethod(Invocation i) =>
      i.memberName == #orderBy ? _Akun([...isi]..sort((a, b) => a.$2.compareTo(b.$2))) : super.noSuchMethod(i);
}

// Dokumen pengerjaan palsu untuk `Repo.pantauBatas`. Seperti Firestore, snapshot yang isinya sama dengan sebelumnya hanya dikirim
// bila perubahan metadata diminta.
// ignore: subtype_of_sealed_class
class _Pengerjaan implements DocumentReference<Json> {
  const _Pengerjaan(this.urutan);
  final List<_Dok> urutan;
  @override
  Stream<DocumentSnapshot<Json>> snapshots({bool includeMetadataChanges = false, ListenSource source = ListenSource.defaultSource}) async* {
    _Dok? lalu;
    for (final d in urutan) {
      if (includeMetadataChanges || lalu == null || lalu.exists != d.exists || !samaIsi(lalu.data(), d.data())) yield d;
      lalu = d;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Firestore implements FirebaseFirestore {
  _Firestore(this.koleksi, {this.dokumen = const {}});
  final Map<String, CollectionReference<Json>> koleksi;
  final Map<String, DocumentReference<Json>> dokumen;
  @override
  DocumentReference<Json> doc(String jalur) => dokumen[jalur] ?? (throw StateError(jalur));
  @override
  CollectionReference<Json> collection(String jalur) => koleksi[jalur] ?? (throw StateError(jalur));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Storage implements FirebaseStorage {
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

  test('Repo.pantauSemuaPengguna: urut abjad tanpa membedakan huruf besar, aksen, dan spasi di depan', () async {
    Future<List<String>> urutan(List<(String, String)> akun) async =>
        [for (final p in await Repo(_Firestore({'pengguna': _Akun(akun)}), _Storage()).pantauSemuaPengguna().first) p.uid];
    expect(
      await urutan([
        ('zaki', 'Zaki'),
        ('kecil', 'budi santoso'),
        ('beda', 'Budi Santosa'),
        ('spasi', ' Ani'),
        ('abdul', 'abdul'),
        ('aksen', '\u00c1lvaro'),
      ]),
      ['abdul', 'aksen', 'spasi', 'beda', 'kecil', 'zaki'],
    );
    // Nama yang sama persis: urut uid, supaya kartunya tidak bertukar tempat setiap kali ada akun yang berubah.
    expect(await urutan([('c', 'Siti'), ('a', 'Siti'), ('b', 'Siti')]), ['a', 'b', 'c']);
  });

  group('Repo.adaPeserta', () {
    Future<bool> periksa(_Sesi sesi) => Repo(_Firestore({'sesi': sesi}), _Storage()).adaPeserta('u1');
    Json baris(String ujianId, {required bool uji}) => {'ujianId': ujianId, 'uji': uji};

    test('percobaan admin dan peserta tryout lain tidak dihitung', () async {
      expect(await periksa(_Sesi([baris('u1', uji: true), baris('u2', uji: false)])), isFalse);
      expect(await periksa(_Sesi([baris('u1', uji: true), baris('u1', uji: false)])), isTrue);
    });

    test('luring: galat, bukan "belum ada peserta"', () async {
      await expectLater(
        periksa(_Sesi([baris('u1', uji: false)], luring: true)),
        throwsA(isA<FirebaseException>().having((e) => e.code, 'code', 'unavailable')),
      );
    });
  });

  group('Repo.pantauBatas (A-227)', () {
    final batas = DateTime.utc(2027, 4, 4, 3);
    final diperpanjang = batas.add(const Duration(minutes: 10));
    Json isi(DateTime batas, {Json jawaban = const {}, bool selesai = false}) =>
        {'batas': Timestamp.fromDate(batas), 'selesai': selesai, 'jawaban': jawaban};
    Future<List<(DateTime, bool)?>> pantau(List<_Dok> urutan) async => [
      for (final k
          in await Repo(
            _Firestore(const {}, dokumen: {'sesi/u1_x/pengerjaan/pu': _Pengerjaan(urutan)}),
            _Storage(),
          ).pantauBatas('u1', 'x', 'pu').toList())
        k == null ? null : (k.batas.toUtc(), k.selesai),
    ];

    test('isi dari server sama dengan cache kunjungan sebelumnya: batasnya tetap sampai', () async {
      expect(await pantau([_Dok(isi(batas), cache: true), _Dok(isi(batas))]), [(batas, false)]);
    });

    test('batas lama dari cache diabaikan', () async {
      expect(await pantau([_Dok(isi(batas), cache: true), _Dok(isi(diperpanjang))]), [(diperpanjang, false)]);
      expect(await pantau([_Dok(isi(batas), cache: true)]), isEmpty);
    });

    test('jawaban yang tersimpan tidak menyiarkan ulang batas yang sama; tambahan waktu, selesai, dan ulang dari awal disiarkan', () async {
      expect(
        await pantau([
          _Dok(isi(batas)),
          _Dok(isi(batas, jawaban: {'s1': 'a'})),
          _Dok(isi(batas, jawaban: {'s1': 'a'})),
          _Dok(isi(diperpanjang)),
          _Dok(isi(diperpanjang, selesai: true)),
          _Dok(null),
        ]),
        [(batas, false), (diperpanjang, false), (diperpanjang, true), null],
      );
    });
  });

  group('Repo.ambilJejak', () {
    Future<int> jumlah(_Sesi pengerjaan) async =>
        (await Repo(_Firestore({'sesi/u1_x/pengerjaan': pengerjaan}), _Storage()).ambilJejak('u1_x')).catatan.length;
    final isi = [
      {'jejak': ['keluarTab@1800000000000', 'salin@1800000060000']},
      {'jejak': <String>[]},
    ];

    test('semua subtes digabung; pengerjaan yang memang tidak ada bukan galat', () async {
      expect(await jumlah(_Sesi(isi)), 2);
      expect(await jumlah(_Sesi(const [])), 0);
    });

    test('luring: galat, bukan "Tidak ada catatan"', () async {
      await expectLater(jumlah(_Sesi(isi, luring: true)), throwsA(isA<FirebaseException>().having((e) => e.code, 'code', 'unavailable')));
    });
  });
}
