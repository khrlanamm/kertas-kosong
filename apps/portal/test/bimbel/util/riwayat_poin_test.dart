import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/util/bimbel/riwayat_poin.dart';

// Tes murni riwayat poin: gabungan sumber, urutan, ringkasan per sumber dan per mapel, dan jumlah total sama dengan
// rumus skor (Σ dasar + bonus + abstrak + hadiah + koreksi).

Absen _absen(String kelas, String mapel, int fase, {int dasar = 10, int bonus = 0, bool lintas = false, required int jam, String kelasAsal = 'A'}) => Absen(
  id: Absen.buatId(Pertemuan.buatId(kelas, mapel, fase), 'u1'),
  uid: 'u1',
  programId: 'p',
  pertemuanId: Pertemuan.buatId(kelas, mapel, fase),
  mapel: mapel,
  fase: fase,
  kelasAsal: kelasAsal,
  kelasPertemuan: kelas,
  lintasKelas: lintas,
  poinDasar: dasar,
  poinBonus: bonus,
  waktu: DateTime.utc(2027, 3, 1, jam),
);

final Map<String, Pertemuan> _pertemuan = {
  for (final p in [
    Pertemuan(id: 'A_pu_1', kelas: 'A', mapel: 'pu', fase: 1, judul: 'Silogisme'),
    Pertemuan(id: 'B_pk_1', kelas: 'B', mapel: 'pk', fase: 1, judul: '  '),
  ])
    p.id: p,
};

void main() {
  final absen = [
    _absen('A', 'pu', 1, bonus: 3, jam: 1),
    _absen('B', 'pk', 1, dasar: 15, lintas: true, jam: 3),
  ];
  final abstrak = [
    Abstrak(id: 'A_pu_1_u1', uid: 'u1', pertemuanId: 'A_pu_1', status: StatusAbstrak.diterima, poin: 20, catatan: 'Rapi', ditinjauPada: DateTime.utc(2027, 3, 1, 5)),
    Abstrak(id: 'B_pk_1_u1', uid: 'u1', pertemuanId: 'B_pk_1', status: StatusAbstrak.ditolak, poin: 0, ditinjauPada: DateTime.utc(2027, 3, 1, 6)),
    const Abstrak(id: 'A_pk_9_u1', uid: 'u1', pertemuanId: 'A_pk_9', status: StatusAbstrak.diterima, poin: 7),
  ];
  final hadiah = [
    Hadiah.dariMap('kam-1_u1', {'uid': 'u1', 'kampanyeId': 'kam-1', 'judul': 'Juara Tryout', 'catatan': 'Peringkat 1', 'poin': 50}),
  ];
  final koreksi = [Koreksi(id: 'k1', uid: 'u1', delta: -4, alasan: 'Salah catat', waktu: DateTime.utc(2027, 3, 1, 4))];

  test('gabungan: hanya abstrak diterima; urut terbaru, tanpa waktu di bawah; pertemuan melengkapi mapel dan judul', () {
    final r = susunRiwayatPoin(absen: absen, abstrak: abstrak, hadiah: hadiah, koreksi: koreksi, pertemuan: _pertemuan);
    expect([for (final e in r) '${e.jenis.name}:${e.id}'], [
      'abstrak:A_pu_1_u1',
      'koreksi:k1',
      'hadir:B_pk_1_u1',
      'hadir:A_pu_1_u1',
      'abstrak:A_pk_9_u1',
      'hadiah:kam-1_u1',
    ]);
    final abs = r.first;
    expect((abs.mapel, abs.kelas, abs.fase, abs.judulPertemuan, abs.catatan), ('pu', 'A', 1, 'Silogisme', 'Rapi'));
    final lintas = r[2];
    expect((lintas.kelas, lintas.lintasKelas, lintas.judulPertemuan, lintas.poin), ('B', true, null, 15));
    expect(r[4].mapel, isNull, reason: 'pertemuan tidak dikenal');
    expect((r.last.judul, r.last.catatan, r.last.poin), ('Juara Tryout', 'Peringkat 1', 50));
  });

  test('pemberi koreksi dan hadiah terbawa untuk layar admin; kehadiran dan abstrak tanpa pemberi (A-216)', () {
    final r = susunRiwayatPoin(
      absen: absen,
      abstrak: abstrak,
      hadiah: [Hadiah.dariMap('kam-1_u1', {'uid': 'u1', 'kampanyeId': 'kam-1', 'poin': 50, 'olehUid': 'admin-1'})],
      koreksi: const [Koreksi(id: 'k1', uid: 'u1', delta: -4, olehUid: 'admin-2'), Koreksi(id: 'k2', uid: 'u1', delta: 1)],
    );
    expect({for (final e in r) '${e.jenis.name}:${e.id}': e.olehUid}, {
      'hadir:A_pu_1_u1': null,
      'hadir:B_pk_1_u1': null,
      'abstrak:A_pu_1_u1': null,
      'abstrak:A_pk_9_u1': null,
      'hadiah:kam-1_u1': 'admin-1',
      'koreksi:k1': 'admin-2',
      'koreksi:k2': null,
    });
  });

  test('ringkasan per sumber sama dengan rumus skor', () {
    final r = susunRiwayatPoin(absen: absen, abstrak: abstrak, hadiah: hadiah, koreksi: koreksi, pertemuan: _pertemuan);
    final s = ringkasSumber(r);
    expect(s, (hadir: 2, lintas: 1, dasar: 25, bonus: 3, abstrak: 27, hadiah: 50, koreksi: -4, total: 101));
    expect(s.total, r.fold<int>(0, (j, e) => j + e.poin));
    final skor = Skor(uid: 'u1', nama: 'U', poin: 101, hadir: 2, lintas: 1, bonus: 3, abstrak: 27, hadiah: 50, koreksi: -4);
    expect(skor.poinDasarTotal, s.dasar);
  });

  test('ringkasan per mapel: kehadiran dan abstrak; total terbesar dulu; tak diketahui paling bawah', () {
    final r = susunRiwayatPoin(absen: absen, abstrak: abstrak, hadiah: hadiah, koreksi: koreksi, pertemuan: _pertemuan);
    expect(ringkasMapel(r), [
      (mapel: 'pu', hadir: 1, lintas: 0, poinHadir: 13, poinAbstrak: 20),
      (mapel: 'pk', hadir: 1, lintas: 1, poinHadir: 15, poinAbstrak: 0),
      (mapel: '', hadir: 0, lintas: 0, poinHadir: 0, poinAbstrak: 7),
    ]);
  });

  test('kosong', () {
    expect(susunRiwayatPoin(), isEmpty);
    expect(ringkasSumber(const []).total, 0);
    expect(ringkasMapel(const []), isEmpty);
  });
}
