import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_kelas.dart' show Pertemuan;
import 'package:portal/halaman/bimbel/admin/pemantauan/hitungan.dart';

import '../bantu/fixture_bimbel.dart';

// Urutan dan kelengkapan pertemuan di langkah Pemantauan (A-215).

/// 1 Maret 2027 12.00 WIB.
final DateTime _sekarang = DateTime.utc(2027, 3, 1, 5);

/// Pertemuan dua jam yang mulai [jam] jam dari [_sekarang]; null berarti belum dijadwalkan.
Pertemuan _p(num? jam, {String kelas = 'A', String mapel = 'pu', int fase = 1, bool terbuka = false, int bukaKe = 0, String rekaman = ''}) {
  final mulai = jam == null ? null : _sekarang.add(Duration(minutes: (jam * 60).round()));
  return Pertemuan(
    id: '${kelas}_${mapel}_$fase',
    kelas: kelas,
    mapel: mapel,
    fase: fase,
    mulai: mulai,
    selesai: mulai?.add(const Duration(hours: 2)),
    linkRekaman: rekaman,
    absenDibuka: terbuka,
    absenSampai: terbuka ? _sekarang.add(const Duration(minutes: 30)) : null,
    bukaKe: bukaKe,
  );
}

void main() {
  final program = programContoh();

  test('CSV pertemuan: status kelas yang sedang berjalan sama dengan labelnya di layar (c3-21)', () {
    String status(Pertemuan p) => csvPertemuan(program, [p], const {}, _sekarang).split('\n')[1].split(';')[6];
    expect(status(_p(1)), 'Terjadwal');
    expect(status(_p(-1)), 'Sedang berlangsung');
    expect(status(_p(-1, terbuka: true)), 'Absen terbuka');
    expect(status(_p(-2)), 'Selesai');
    expect(status(_p(null)), 'Belum dijadwalkan');
  });

  group('urutkanPemantauan', () {
    // Fase dipakai sebagai nama supaya urutannya mudah dibaca.
    List<int> urut(List<Pertemuan> daftar, {DateTime? sekarang}) => [for (final p in urutkanPemantauan(daftar, program, sekarang ?? _sekarang)) p.fase];

    test('berlangsung, hari ini, akan datang, sudah lewat, lalu belum dijadwalkan', () {
      expect(
        urut([
          _p(null, fase: 9),
          _p(null, fase: 8),
          _p(-48, fase: 7), // dua hari lalu
          _p(-24, fase: 6), // kemarin
          _p(48, fase: 5), // lusa
          _p(24, fase: 4), // besok
          _p(3, fase: 3), // hari ini, belum mulai
          _p(-4, fase: 2), // hari ini, sudah selesai
          _p(-1, fase: 1), // sedang berlangsung
          _p(-5, fase: 0, terbuka: true), // sudah lewat jamnya, tetapi absennya masih terbuka
        ]),
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
      );
    });

    test('batas hari ini memakai WIB', () {
      final malam = DateTime.utc(2027, 3, 1, 16, 50); // 23.50 WIB
      final daftar = [
        Pertemuan(id: 'a', kelas: 'A', mapel: 'pu', fase: 3, mulai: DateTime.utc(2027, 3, 1, 17), selesai: DateTime.utc(2027, 3, 1, 19)), // 2 Maret 00.00 WIB
        Pertemuan(id: 'b', kelas: 'A', mapel: 'pu', fase: 2, mulai: DateTime.utc(2027, 2, 28, 17), selesai: DateTime.utc(2027, 2, 28, 19)), // 1 Maret 00.00 WIB
        Pertemuan(id: 'c', kelas: 'A', mapel: 'pu', fase: 4, mulai: DateTime.utc(2027, 2, 28, 14), selesai: DateTime.utc(2027, 2, 28, 16)), // 28 Februari 21.00 WIB
      ];
      expect(urut(daftar, sekarang: malam), [2, 3, 4]);
      expect([for (final p in daftar) mulaiHariIni(p, malam)], [false, true, false]);
      expect(mulaiHariIni(_p(null), malam), isFalse);
    });

    test('jam yang sama: urutan mapel program, lalu kelas; mapel di luar program di belakang', () {
      final hasil = urutkanPemantauan([_p(1, mapel: 'lama'), _p(1, mapel: 'lbe'), _p(1, mapel: 'ppu', kelas: 'B'), _p(1, mapel: 'ppu'), _p(1, kelas: 'B'), _p(1)], program, _sekarang);
      expect([for (final p in hasil) '${p.kelas} ${p.mapel}'], ['A pu', 'B pu', 'A ppu', 'B ppu', 'A lbe', 'A lama']);
    });
  });

  test('urutkanWaktu (berkas CSV): menurut waktu mulai, yang belum dijadwalkan di bawah menurut fase', () {
    final hasil = urutkanWaktu([_p(null, fase: 2), _p(null), _p(24, fase: 3), _p(-24, fase: 4), _p(0, mapel: 'ppu', fase: 5), _p(0, fase: 5)], program);
    expect([for (final p in hasil) '${p.fase} ${p.mapel}'], ['4 pu', '5 pu', '5 ppu', '3 pu', '1 pu', '2 pu']);
  });

  test('kurangPertemuan: Meet sampai kelas selesai, rekaman dan absen sesudahnya', () {
    List<String> kurang(Pertemuan p, {Set<String>? ada = const {}, bool diturunkan = false}) =>
        kurangPertemuan(p, adaMeet: ada, sekarang: _sekarang, rekamanDiturunkan: diturunkan);

    expect(kurang(_p(24)), ['Meet belum ada']);
    expect(kurang(_p(-1)), ['Meet belum ada'], reason: 'sedang berlangsung');
    expect(kurang(_p(24), ada: {'A_pu_1'}), isEmpty);
    expect(kurang(_p(24), ada: null), isEmpty, reason: 'tautan Meet belum terbaca: tidak menuduh keliru');
    expect(kurang(_p(-24)), ['Rekaman belum ada', 'Absen belum pernah dibuka']);
    expect(kurang(_p(-24, bukaKe: 1)), ['Rekaman belum ada']);
    expect(kurang(_p(-24, bukaKe: 1, rekaman: 'https://youtu.be/abcdefghijk')), isEmpty);
    expect(kurang(_p(-24, bukaKe: 1), diturunkan: true), isEmpty, reason: 'rekamannya sudah diturunkan 12 bulan sesudah program');
    expect(kurang(_p(null)), isEmpty, reason: 'belum dijadwalkan sudah tertulis di statusnya');
  });
}
