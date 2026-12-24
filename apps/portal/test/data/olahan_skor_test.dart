import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/olahan_skor.dart';
import 'package:portal/util/csv.dart';

import '../halaman/admin/olahan_contoh.dart';

// Model metode skor dan pratinjau skor (A-189): tahan terhadap kolom hilang atau asing, dan berpihak ke arah hati-hati.

void main() {
  group('pengaturan tryout', () {
    test('metode skor bertahan lewat simpan dan baca; data lama memakai bobot', () {
      for (final m in MetodeSkor.values) {
        final simpan = const PengaturanUjian().salin(metodeSkor: m);
        expect(PengaturanUjian.dariMap(simpan.keMap()).metodeSkor, m);
        expect(simpan.salin(acakSoal: true).metodeSkor, m, reason: 'salin kolom lain tidak mengubahnya');
      }
      expect(const PengaturanUjian(metodeSkor: MetodeSkor.irt).keMap()['metodeSkor'], 'irt');
      expect(PengaturanUjian.dariMap(const <String, Object?>{}).metodeSkor, MetodeSkor.bobot);
      expect(PengaturanUjian.dariMap(const {'metodeSkor': 'baru'}).metodeSkor, MetodeSkor.bobot);
    });

    test('skor hanya tampil saat tryout ditutup dan sudah terbit', () {
      final terbit = ujianIrt(skorDihitung: DateTime.utc(2027, 5, 2, 4));
      expect(terbit.skorTampil(DateTime.utc(2027, 5, 3)), isTrue);
      expect(terbit.skorTampil(DateTime.utc(2027, 5, 1, 12)), isFalse, reason: 'dibuka lagi');
      expect(ujianIrt().skorTampil(DateTime.utc(2027, 5, 3)), isFalse);
    });
  });

  test('hasil subtes: benar, salah, kosong; hasil lama tanpa kolom kosong', () {
    final baru = HasilSubtes.dariMap(const {'benar': 12, 'jumlah': 20, 'kosong': 3});
    expect((baru.salah, baru.rincian), (5, '12 benar, 5 salah, 3 kosong'));
    final lama = HasilSubtes.dariMap(const {'benar': 12, 'jumlah': 20});
    expect((lama.salah, lama.rincian), (null, '12 dari 20 benar'));
    expect(const HasilSubtes(benar: 5, jumlah: 6, kosong: 4).salah, 0, reason: 'tidak pernah negatif');
  });

  group('pratinjau', () {
    test('dokumen lengkap terbaca', () {
      final o = OlahanSkor.dariMap(
        olahanContoh(
          lain: {
            'peringatan': [
              {'tingkat': 'kuning', 'kode': 'curiga-kunci', 'subtesId': 'pu', 'soalId': 'pu-1', 'pesan': 'kuning dulu'},
              {'tingkat': 'merah', 'kode': 'curiga-kunci', 'subtesId': 'pk', 'soalId': null, 'pesan': 'merah'},
            ],
          },
        ),
      );
      expect((o.versi, o.keadaan, o.status, o.bisaTerbit, o.peserta), ('v2', KeadaanOlahan.pratinjau, TingkatSkor.hijau, true, 25));
      expect(o.dibuat!.toUtc(), DateTime.utc(2027, 5, 2, 3));
      expect(o.peringatan.map((p) => p.pesan), ['merah', 'kuning dulu'], reason: 'merah lebih dulu, menurut tingkat dan bukan kode');
      expect(o.subtes.first.model, ModelSubtes.duaParameter);
      expect(o.subtes.first.skor!.histogram, hasLength(12));
      expect(o.skor.first.hasil['pu']!.skor, 709.0);
      expect(o.skor.first.hasil.containsKey('pk'), isFalse);
      expect(o.terbitVersiLain, isFalse);
    });

    test('dokumen kosong atau rusak: tidak boleh diterbitkan dan tidak melempar', () {
      for (final Object? isi in [
        null,
        const <String, Object?>{},
        const {'status': 'ungu', 'keadaan': 7, 'subtes': 'x', 'skor': [null, 3], 'peringatan': [null], 'gabungan': {'histogram': [1, 'x']}, 'terbit': 'x'},
      ]) {
        final o = OlahanSkor.dariMap(isi);
        expect((o.status, o.bisaTerbit, o.keadaan), (TingkatSkor.merah, false, KeadaanOlahan.pratinjau));
        expect(o.gabungan.histogram, hasLength(12));
        expect(o.terbit, isNull);
      }
    });

    test('model diolah developer dikenal, model asing dibaca tanpa skor skala', () {
      expect(SubtesOlahan.dariMap(subtesContoh('pu', model: 'luar')).model, ModelSubtes.luar);
      expect(SubtesOlahan.dariMap(subtesContoh('pu', model: '4pl')).model, ModelSubtes.mentah);
      expect(SubtesOlahan.dariMap(const <String, Object?>{}).model, ModelSubtes.mentah);
    });

    test('soal dianulir: tidak dihitung; kolom disajikan yang hilang bukan dianulir', () {
      expect(SoalOlahan.dariMap(soalContoh('a', 1, disajikan: 0)).tidakDihitung, isTrue);
      expect(SoalOlahan.dariMap(soalContoh('a', 1)).tidakDihitung, isFalse);
      expect(SoalOlahan.dariMap(const {'id': 'a', 'nomor': 1}).tidakDihitung, isFalse);
    });
  });

  test('CSV data olahan: kode dan satu kolom per soal, soal yang tidak disajikan kosong', () {
    final m = MatriksSkor.dariMap(const {
      'versi': 'v2',
      'soal': [
        {'id': 'a', 'subtesId': 'pu', 'nomor': 1},
        {'id': 'b', 'subtesId': 'pu', 'nomor': 2},
        {'id': 'c', 'subtesId': 'pk', 'nomor': 1},
      ],
      'baris': [
        {'kode': 'P001', 'nilai': '10k'},
        {'kode': 'P002', 'nilai': '1-'},
      ],
    });
    expect(barisCsv(m.tabel), 'kode;pu-1;pu-2;pk-1\nP001;1;0;k\nP002;1;;');
  });
}
