import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/model.dart' show TipeSoal;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/tulis_bank.dart';

import 'bantu_bank.dart';

class _FirestorePalsu implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Storage palsu untuk satu unggahan yang ditolak dengan [galat]; [tersimpan]: berkasnya sudah sampai di server.
class _StoragePalsu implements FirebaseStorage {
  _StoragePalsu({required this.tersimpan, required this.galat});

  final bool tersimpan;
  final String galat;

  @override
  Reference ref([String? path]) => _BerkasPalsu(this, path!);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BerkasPalsu implements Reference {
  _BerkasPalsu(this._storage, this._jalur);

  final _StoragePalsu _storage;
  final String _jalur;

  @override
  UploadTask putData(Uint8List data, [SettableMetadata? metadata]) => _UnggahanDitolak(_storage.galat);

  @override
  Future<String> getDownloadURL() async => _storage.tersimpan ? 'https://contoh.id/$_jalur' : throw _galatStorage('object-not-found');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnggahanDitolak implements UploadTask {
  _UnggahanDitolak(this._kode);

  final String _kode;

  @override
  Future<R> then<R>(FutureOr<R> Function(TaskSnapshot) onValue, {Function? onError}) =>
      Future<TaskSnapshot>.error(_galatStorage(_kode)).then(onValue, onError: onError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

FirebaseException _galatStorage(String kode) => FirebaseException(plugin: 'firebase_storage', code: kode);

void main() {
  group('payload sesuai firestore.rules', () {
    final isi = butirLengkap('x', StatusBank.draf);

    test('buat: kunci persis daftar rules, tanpa kolom khusus admin', () {
      final p = PayloadBank.buat(uid: 'u1', nama: 'Budi Contoh', programId: 'prog', mapel: 'pk', isi: isi, status: StatusBank.diajukan);
      expect(p.keys.toSet(), kunciBuatBank.toSet());
      for (final dilarang in ['catatanAdmin', 'ditinjauOleh', 'ditinjauPada', 'dipakaiDi']) {
        expect(p.containsKey(dilarang), isFalse, reason: dilarang);
      }
      expect(p['status'], 'diajukan');
      expect(p['penulisUid'], 'u1');
      expect(p['mapel'], 'pk');
      expect(p['programId'], 'prog');
      expect(p['dibuat'], isA<FieldValue>());
      expect(p['diperbarui'], isA<FieldValue>());
    });

    test('ubah penulis: persis kunci isi, tanpa mapel dan programId', () {
      final p = PayloadBank.ubahPenulis(isi, StatusBank.draf);
      expect(p.keys.toSet(), kunciUbahBank.toSet());
      expect(p.containsKey('mapel'), isFalse);
      expect(p.containsKey('programId'), isFalse);
      expect(p['diperbarui'], isA<FieldValue>());
    });

    test('nama penulis dipotong 100 karakter', () {
      final p = PayloadBank.buat(uid: 'u', nama: 'N' * 150, programId: 'p', mapel: 'pk', isi: isi, status: StatusBank.draf);
      expect((p['penulisNama'] as String).length, 100);
    });

    test('bentuk kunci menurut tipe', () {
      expect(PayloadBank.ubahPenulis(butirBank('pilihan ganda draf'), StatusBank.draf)['kunci'], 'B');
      expect(PayloadBank.ubahPenulis(butirBank('pilihan ganda kompleks diajukan'), StatusBank.draf)['kunci'], ['A', 'C']);
      expect(PayloadBank.ubahPenulis(butirBank('benar-salah'), StatusBank.draf)['kunci'], {'p1': true, 'p2': false});
      final isian = PayloadBank.ubahPenulis(butirBank('isian numerik'), StatusBank.draf);
      expect(isian['kunci'], isA<Map>());
      expect(isian['opsi'], isEmpty);
      expect(isian['labelBs'], isEmpty);
    });

    test('pilihan ganda tanpa kunci dikirim sebagai teks kosong, bukan null', () {
      final tanpaKunci = butirBank('pilihan ganda draf', timpa: {'kunci': ''});
      expect(tanpaKunci.soal.tipe, TipeSoal.pg);
      expect(PayloadBank.ubahPenulis(tanpaKunci, StatusBank.draf)['kunci'], '');
    });

    test('stimulus kosong menjadi null', () {
      expect(PayloadBank.ubahPenulis(butirBank('pilihan ganda draf'), StatusBank.draf)['stimulus'], isNull);
      expect(PayloadBank.ubahPenulis(butirBank('disetujui dengan stimulus dan jejak pemakaian'), StatusBank.draf)['stimulus'], {'judul': 'Bacaan', 'teks': 'Teks bacaan contoh.'});
    });

    test('tindakan admin', () {
      final setuju = PayloadBank.setujui('adm');
      expect(setuju.keys.toSet(), {'status', 'catatanAdmin', 'ditinjauOleh', 'ditinjauPada', 'diperbarui'});
      expect(setuju['status'], 'disetujui');
      expect(setuju['catatanAdmin'], '');
      expect(setuju['ditinjauOleh'], 'adm');

      final revisi = PayloadBank.mintaRevisi('adm', 'Perbaiki kunci.');
      expect(revisi['status'], 'perlu_revisi');
      expect(revisi['catatanAdmin'], 'Perbaiki kunci.');

      expect(PayloadBank.kembalikanKeDiajukan().keys.toSet(), {'status', 'diperbarui'});
      expect(PayloadBank.kembalikanKeDiajukan()['status'], 'diajukan');

      final ubah = PayloadBank.ubahAdmin(isi);
      expect(ubah.containsKey('status'), isFalse);
      expect(ubah['diperbarui'], isA<FieldValue>());
    });
  });

  group('pemeriksaan gambar', () {
    test('jenis dari byte awal', () {
      expect(jenisGambarBank(pngKecil()), 'image/png');
      expect(jenisGambarBank(jpegKecil()), 'image/jpeg');
      expect(jenisGambarBank(webpKecil()), 'image/webp');
      expect(jenisGambarBank(Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61])), isNull, reason: 'GIF ditolak');
      expect(jenisGambarBank(Uint8List(0)), isNull);
    });

    test('gambar sah lolos', () {
      expect(periksaGambarBank('a.png', 'png', pngKecil()), isNull);
      expect(periksaGambarBank('a.JPG', '.JPG', jpegKecil()), isNull);
      expect(periksaGambarBank('a.webp', null, webpKecil()), isNull);
      // Yang menentukan isinya: Windows kadang menamai JPEG dari browser ".jfif".
      expect(periksaGambarBank('a.jfif', 'jfif', jpegKecil()), isNull);
      expect(periksaGambarBank('gambar', null, pngKecil()), isNull);
    });

    test('format, isi, dan ukuran yang salah ditolak dengan pesan', () {
      final gif = Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
      expect(periksaGambarBank('a.gif', 'gif', gif), 'Gambar harus berformat JPEG, PNG, atau WebP.');
      expect(periksaGambarBank('a.svg', 'svg', Uint8List.fromList('<svg/>'.codeUnits)), 'Gambar harus berformat JPEG, PNG, atau WebP.');
      expect(periksaGambarBank('a.png', 'png', gif), 'Isi berkas bukan gambar JPEG, PNG, atau WebP yang sah.');
      expect(periksaGambarBank('a.png', 'png', Uint8List(0)), 'Berkas gambar kosong.');
      expect(periksaGambarBank('a.png', 'png', Uint8List.fromList([1, 2, 3, 4])), contains('bukan gambar'));
      final besar = Uint8List(batasGambarBankByte)..setRange(0, 8, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      expect(periksaGambarBank('a.png', 'png', besar), 'Ukuran gambar harus kurang dari 2 MB.', reason: 'tepat 2 MiB ditolak');
      expect(periksaGambarBank('a.jpg', 'jpg', Uint8List(batasGambarBankByte)), contains('bukan gambar'), reason: 'memperkecilnya tidak menolong');
      final cukup = Uint8List(batasGambarBankByte - 1)..setRange(0, 8, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      expect(periksaGambarBank('a.png', 'png', cukup), isNull);
    });
  });

  test('nama gambar dibuat portal: akhirannya menurut isinya, dan dua gambar bersamaan tidak bertabrakan (A-227)', () {
    for (final (tipe, akhiran) in [('image/jpeg', 'jpg'), ('image/png', 'png'), ('image/webp', 'webp')]) {
      expect(namaGambarSoal(tipe), matches(RegExp('^[0-9]+-[a-z0-9]{8}\\.$akhiran\$')));
    }
    expect({for (var i = 0; i < 50; i++) namaGambarSoal('image/png')}, hasLength(50));
  });

  group('unggah gambar yang ditolak', () {
    Future<String> unggah(_StoragePalsu storage) => TulisBank(_FirestorePalsu(), storage).unggahGambar('u1', jpegKecil());

    test('sudah sampai, tetapi jawabannya hilang dan kiriman ulang SDK ditolak: gambarnya dipakai', () async {
      final storage = _StoragePalsu(tersimpan: true, galat: 'unauthorized');
      expect(await unggah(storage), matches(RegExp(r'^https://contoh\.id/bank/u1/\d+-[a-z0-9]{8}\.jpg$')));
    });

    test('tidak pernah sampai: galat aslinya', () async {
      for (final kode in ['unauthorized', 'retry-limit-exceeded']) {
        await expectLater(
          unggah(_StoragePalsu(tersimpan: false, galat: kode)),
          throwsA(isA<GalatBimbel>().having((g) => g.kode, 'kode', kode)),
        );
      }
    });
  });

  group('pemeriksaan isi', () {
    test('draf hanya butuh teks; ajukan butuh soal lengkap', () {
      final kosong = butirBank('pilihan ganda draf', timpa: {'teks': '   ', 'kunci': ''});
      expect(periksaSebelumSimpanBank(kosong, lengkap: false), 'Teks soal masih kosong.');
      final tanpaKunci = butirBank('pilihan ganda draf', timpa: {'kunci': ''});
      expect(periksaSebelumSimpanBank(tanpaKunci, lengkap: false), isNull);
      expect(periksaSebelumSimpanBank(tanpaKunci, lengkap: true), 'Pilih kunci jawaban.');
      expect(periksaSebelumSimpanBank(butirBank('pilihan ganda draf'), lengkap: true), isNull);
    });

    test('bacaan: boleh tidak ada, tetapi yang ada harus berjudul dan berisi (A-227)', () {
      String? periksa(Map<String, Object?>? stimulus) =>
          periksaSebelumSimpanBank(butirBank('pilihan ganda draf', timpa: {'stimulus': stimulus}), lengkap: true);
      expect(periksa(null), isNull);
      expect(periksa({'judul': 'Teks 1', 'teks': 'Isi bacaan.'}), isNull);
      expect(periksa({'judul': ' ', 'teks': 'Isi bacaan.'}), 'Judul bacaan masih kosong.');
      expect(periksa({'judul': 'Teks 1', 'teks': ''}), 'Isi bacaan masih kosong. Isi, atau kosongkan juga judulnya.');
      expect(periksaSebelumSimpanBank(butirBank('pilihan ganda draf', timpa: {'stimulus': {'judul': '', 'teks': 'Isi.'}}), lengkap: false), isNull);
    });

    test('batas panjang kontrak', () {
      expect(periksaBatasBank(butirBank('pilihan ganda draf', timpa: {'teks': 'a' * 5001})), contains('Teks soal terlalu panjang'));
      expect(periksaBatasBank(butirBank('pilihan ganda draf', timpa: {'pembahasan': 'a' * 5001})), contains('Pembahasan terlalu panjang'));
      expect(periksaBatasBank(butirBank('pilihan ganda draf', timpa: {'kelompok': 'a' * 101})), contains('kelompok'));
      expect(periksaBatasBank(butirBank('pilihan ganda draf', timpa: {'tingkat': 'a' * 51})), contains('Tingkat'));
      expect(periksaBatasBank(butirBank('pilihan ganda draf', timpa: {'stimulus': {'judul': 'j' * 201, 'teks': ''}})), contains('Judul bacaan'));
      expect(periksaBatasBank(butirBank('pilihan ganda draf')), isNull);
    });

    test('batas jumlah butir sama dengan rules (A-222)', () {
      List<Object?> butir(int n) => [for (var i = 0; i < n; i++) {'id': 'o$i', 'teks': 'Teks $i'}];
      const terlaluBanyak = 'Paling banyak 20 pilihan atau pernyataan.';
      expect(periksaBatasBank(butirBank('pilihan ganda draf', timpa: {'opsi': butir(20)})), isNull);
      expect(periksaBatasBank(butirBank('pilihan ganda draf', timpa: {'opsi': butir(21)})), terlaluBanyak);
      expect(periksaBatasBank(butirBank('benar-salah', timpa: {'pernyataan': butir(20)})), isNull);
      expect(periksaBatasBank(butirBank('benar-salah', timpa: {'pernyataan': butir(21)})), terlaluBanyak);

      Map<String, Object?> kunci(List<String> jawaban) => {'kunci': {'jawaban': jawaban, 'numerik': false, 'toleransi': 0}};
      const jawabanLebih = 'Jawaban yang diterima paling banyak 20 baris, masing-masing paling panjang 100 karakter.';
      expect(periksaBatasBank(butirBank('isian numerik', timpa: kunci(List.filled(20, 'j' * 100)))), isNull);
      expect(periksaBatasBank(butirBank('isian numerik', timpa: kunci(List.filled(21, '1')))), jawabanLebih);
      expect(periksaBatasBank(butirBank('isian numerik', timpa: kunci(['j' * 101]))), jawabanLebih);

      expect(periksaBatasBank(butirBank('benar-salah', timpa: {'labelBs': ['Benar', 's' * 50]})), isNull);
      expect(periksaBatasBank(butirBank('benar-salah', timpa: {'labelBs': ['Benar', 's' * 51]})), 'Label kolom terlalu panjang (maksimal 50 karakter).');
    });
  });
}
