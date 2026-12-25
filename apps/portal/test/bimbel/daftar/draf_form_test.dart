import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/bimbel/draf_form.dart';

// Draf formulir berisi data pribadi (nama, HP, alamat, data wali) di penyimpanan browser. Tes ini menjaga tiga janji:
// draf hilang saat keluar, hapus akun, dan keluar program; draf akun lain tidak terbaca; dan draf paling lama 7 hari, juga bila
// formulirnya tidak pernah dibuka lagi.

/// Penyimpan yang selalu melempar, seperti `localStorage` di jendela pribadi.
class _PenyimpanRusak extends PenyimpanDraf {
  @override
  String? baca(String kunci) => throw StateError('diblokir');

  @override
  void tulis(String kunci, String nilai) => throw StateError('diblokir');

  @override
  void hapus(String kunci) => throw StateError('diblokir');

  @override
  void hapusBerawalan(String awalan) => throw StateError('diblokir');

  @override
  List<String> kunciBerawalan(String awalan) => throw StateError('diblokir');
}

final DateTime _sekarang = DateTime.utc(2027, 2, 1, 5);

String _kunci(String uid, String pid, [String peran = 'peserta']) => kunciDrafForm(uid: uid, programId: pid, peran: peran);

void main() {
  group('hapus draf menurut awalan', () {
    test('hapusBerawalan di penyimpan memori hanya menghapus kunci berawalan itu', () {
      final m = PenyimpanDrafMemori({'a/1': 'x', 'a/2': 'x', 'b/1': 'x', 'ab': 'x'});
      m.hapusBerawalan('a/');
      expect(m.isi.keys, unorderedEquals(['b/1', 'ab']));
    });

    test('hapusSemuaDrafForm menghapus draf semua akun dan semua program, kunci lain tetap', () {
      final m = PenyimpanDrafMemori({
        _kunci('A', 'p1'): '{}',
        _kunci('A', 'p2', 'tentor'): '{}',
        _kunci('B', 'p1'): '{}',
        'tema': 'gelap',
        'draf-lain/A': 'x',
      });
      hapusSemuaDrafForm(m);
      expect(m.isi.keys, unorderedEquals(['tema', 'draf-lain/A']));
    });

    test('hapusDrafFormProgram menghapus semua peran akun itu di program itu saja', () {
      final m = PenyimpanDrafMemori({
        _kunci('A', 'p1'): '{}',
        _kunci('A', 'p1', 'tentor'): '{}',
        _kunci('A', 'p1', 'fasilitator'): '{}',
        _kunci('A', 'p10'): '{}',
        _kunci('A', 'p2'): '{}',
        _kunci('B', 'p1'): '{}',
      });
      hapusDrafFormProgram(m, uid: 'A', programId: 'p1');
      // p10 berawalan sama dengan p1 tetapi program lain: tidak boleh ikut terhapus.
      expect(m.isi.keys, unorderedEquals([_kunci('A', 'p10'), _kunci('A', 'p2'), _kunci('B', 'p1')]));
    });

    test('penyimpan kosong dan penyimpan yang melempar tidak membuat pemanggil melempar', () {
      expect(() => hapusSemuaDrafForm(PenyimpanDrafMemori()), returnsNormally);
      expect(() => hapusSemuaDrafForm(_PenyimpanRusak()), returnsNormally);
      expect(() => hapusDrafFormProgram(_PenyimpanRusak(), uid: 'A', programId: 'p1'), returnsNormally);
    });
  });

  group('tulisDrafForm', () {
    test('mengembalikan true bila draf benar-benar tersimpan', () {
      final m = PenyimpanDrafMemori();
      expect(tulisDrafForm(m, _kunci('A', 'p1'), {'v': 1}, sekarang: _sekarang), isTrue);
      expect(m.isi, hasLength(1));
    });

    test('mengembalikan false bila penyimpanan diblokir: menolak tulisan diam-diam atau melempar', () {
      expect(tulisDrafForm(_PenyimpanTolakTulis(), _kunci('A', 'p1'), {'v': 1}, sekarang: _sekarang), isFalse);
      expect(tulisDrafForm(_PenyimpanRusak(), _kunci('A', 'p1'), {'v': 1}, sekarang: _sekarang), isFalse);
    });
  });

  group('akun lain', () {
    test('akun B tidak membaca draf akun A di komputer yang sama', () {
      final m = PenyimpanDrafMemori();
      tulisDrafForm(m, _kunci('A', 'p1'), {'v': 1, 'teks': {'nama': 'Rani'}}, sekarang: _sekarang);
      expect(bacaDrafForm(m, _kunci('B', 'p1'), sekarang: _sekarang), isNull);
      expect(bacaDrafForm(m, _kunci('A', 'p1'), sekarang: _sekarang), isNotNull);
      // Membaca sebagai B tidak menghapus draf A.
      expect(m.isi.containsKey(_kunci('A', 'p1')), isTrue);
    });
  });

  group('umur draf', () {
    final kunci = _kunci('A', 'p1');
    const isi = {'v': 1, 'teks': {'nama': 'Rani'}};

    PenyimpanDrafMemori tersimpan() {
      final m = PenyimpanDrafMemori();
      tulisDrafForm(m, kunci, isi, sekarang: _sekarang);
      return m;
    }

    test('draf diberi stempel waktu, dan isi yang terbaca tidak memuat stempel itu', () {
      final m = tersimpan();
      expect((jsonDecode(m.isi[kunci]!) as Map)['t'], _sekarang.millisecondsSinceEpoch);
      expect(bacaDrafForm(m, kunci, sekarang: _sekarang), isi);
    });

    test('draf yang sama persis 7 hari masih dibaca, lebih dari itu tidak', () {
      final m = tersimpan();
      expect(bacaDrafForm(m, kunci, sekarang: _sekarang.add(const Duration(days: 6, hours: 23))), isi);
      expect(bacaDrafForm(m, kunci, sekarang: _sekarang.add(const Duration(days: 7))), isi);
      expect(m.isi.containsKey(kunci), isTrue);
      expect(bacaDrafForm(m, kunci, sekarang: _sekarang.add(const Duration(days: 7, minutes: 1))), isNull);
    });

    test('draf berumur 8 hari diabaikan dan dihapus dari penyimpan', () {
      final m = tersimpan();
      expect(bacaDrafForm(m, kunci, sekarang: _sekarang.add(const Duration(days: 8))), isNull);
      expect(m.isi.containsKey(kunci), isFalse);
      expect(m.isi, isEmpty);
    });

    test('stempel dari masa depan yang jauh dan stempel rusak diabaikan dan dihapus', () {
      final masaDepan = PenyimpanDrafMemori({kunci: jsonEncode({'v': 1, 't': _sekarang.add(const Duration(days: 3)).millisecondsSinceEpoch})});
      expect(bacaDrafForm(masaDepan, kunci, sekarang: _sekarang), isNull);
      expect(masaDepan.isi, isEmpty);

      final rusak = PenyimpanDrafMemori({kunci: jsonEncode({'v': 1, 't': 'kemarin'})});
      expect(bacaDrafForm(rusak, kunci, sekarang: _sekarang), isNull);
      expect(rusak.isi, isEmpty);
    });

    test('selisih jam kecil ke masa depan tidak membuang draf yang baru ditulis', () {
      final m = PenyimpanDrafMemori({kunci: jsonEncode({'v': 1, 't': _sekarang.add(const Duration(hours: 3)).millisecondsSinceEpoch})});
      expect(bacaDrafForm(m, kunci, sekarang: _sekarang), {'v': 1});
    });

    test('draf lama tanpa stempel (ditulis sebelum ada umur draf) tetap dibaca', () {
      final m = PenyimpanDrafMemori({kunci: jsonEncode(isi)});
      expect(bacaDrafForm(m, kunci, sekarang: _sekarang), isi);
    });

    test('data tersimpan yang dikirim sesudah draf ditulis membuang drafnya; tanpa stempel juga', () {
      for (final (dikirim, terbaca) in [(const Duration(minutes: -1), true), (Duration.zero, false), (const Duration(minutes: 1), false)]) {
        final m = tersimpan();
        final hasil = bacaDrafForm(m, kunci, sekarang: _sekarang.add(const Duration(days: 1)), sesudah: _sekarang.add(dikirim));
        expect(hasil, terbaca ? isi : isNull, reason: '$dikirim');
        expect(m.isi.containsKey(kunci), terbaca, reason: '$dikirim');
      }
      final tanpaStempel = PenyimpanDrafMemori({kunci: jsonEncode(isi)});
      expect(bacaDrafForm(tanpaStempel, kunci, sekarang: _sekarang, sesudah: _sekarang.subtract(const Duration(days: 1))), isNull);
      expect(tanpaStempel.isi, isEmpty);
    });

    test('sapuan saat portal dibuka membuang draf yang lewat umur, rusak, atau tanpa stempel dari semua akun, tanpa membuka formulirnya', () {
      String berumur(Duration umur) => jsonEncode({...isi, 't': _sekarang.subtract(umur).millisecondsSinceEpoch});
      final m = PenyimpanDrafMemori({
        _kunci('A', 'p1'): berumur(const Duration(days: 8)),
        _kunci('B', 'p2', 'tentor'): berumur(const Duration(days: 7, minutes: 1)),
        _kunci('A', 'p2'): 'bukan json',
        _kunci('A', 'p3'): '[1]',
        _kunci('A', 'p4'): jsonEncode(isi),
        _kunci('A', 'p5'): jsonEncode({...isi, 't': 'kemarin'}),
        _kunci('A', 'p6'): berumur(const Duration(days: 6)),
        _kunci('B', 'p6'): berumur(Duration.zero),
        '${awalanKunciLaporFoto}A': 'bukan draf',
        'tema': 'gelap',
      });
      sapuDrafKedaluwarsa(m, sekarang: _sekarang);
      expect(m.isi.keys, unorderedEquals([_kunci('A', 'p6'), _kunci('B', 'p6'), '${awalanKunciLaporFoto}A', 'tema']));
    });

    test('sapuan memakai jam perangkat: jam yang tertinggal tidak membuang draf yang baru ditulis', () {
      final m = tersimpan();
      sapuDrafKedaluwarsa(m, sekarang: _sekarang.subtract(const Duration(days: 3)));
      expect(m.isi.keys, [kunci]);
    });

    test('sapuan pada penyimpan yang diblokir atau gagal menghapus tidak melempar', () {
      expect(() => sapuDrafKedaluwarsa(_PenyimpanRusak(), sekarang: _sekarang), returnsNormally);
      expect(() => sapuDrafKedaluwarsa(_PenyimpanHapusGagal({kunci: 'bukan json'}), sekarang: _sekarang), returnsNormally);
    });

    test('draf kedaluwarsa pada penyimpan yang gagal menghapus tetap tidak dikembalikan', () {
      final m = _PenyimpanHapusGagal({kunci: jsonEncode({'v': 1, 't': _sekarang.millisecondsSinceEpoch})});
      expect(bacaDrafForm(m, kunci, sekarang: _sekarang.add(const Duration(days: 9))), isNull);
    });
  });
}

/// Penyimpan yang menolak tulisan tanpa melempar, seperti `localStorage` yang diblokir pada sebagian peramban.
class _PenyimpanTolakTulis extends PenyimpanDrafMemori {
  @override
  void tulis(String kunci, String nilai) {}
}

/// Penyimpan yang bisa dibaca tetapi menolak menghapus.
class _PenyimpanHapusGagal extends PenyimpanDrafMemori {
  _PenyimpanHapusGagal([super.awal]);

  @override
  void hapus(String kunci) => throw StateError('diblokir');
}
