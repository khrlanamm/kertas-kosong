import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/model.dart' show Subtes, Ujian;
import 'package:portal/halaman/bimbel/banksoal/dialog_salin.dart';
import 'package:portal/halaman/bimbel/banksoal/formulir_bank.dart';
import 'package:portal/halaman/bimbel/banksoal/modul_bank.dart';

import 'bantu_bank.dart';

// Logika murni bank soal bernomor (A-188): penyusunan modul, nomor, filter, dan urutan pindah soal.

SoalBank _s(String id, {String mapel = 'pu', StatusBank status = StatusBank.disetujui, int menit = 0, bool admin = true, List<String> dipakai = const [], bool tanpaWaktu = false}) =>
    butirLengkap(
      id,
      status,
      timpa: {
        'mapel': mapel,
        'programId': admin ? null : 'p1',
        'dibuat': tanpaWaktu ? null : Timestamp.fromDate(DateTime.utc(2027, 1, 1, 0, menit)),
        'dipakaiDi': [
          for (final u in dipakai) {'ujianId': u, 'soalId': 'b-$id'},
        ],
      },
    );

List<String> _id(Iterable<SoalBernomor> s) => [for (final x in s) x.id];

void main() {
  test('isiSama membandingkan isi soal saja, tanpa melihat urutan kunci peta (A-228)', () {
    SoalBank bs(Map<String, bool> kunci, {String status = 'draf', String catatan = '', String teks = 'Tentukan benar atau salah.'}) =>
        butirBank('benar-salah', id: 'x', timpa: {'kunci': kunci, 'status': status, 'catatanAdmin': catatan, 'teks': teks});
    final a = bs({'p1': true, 'p2': false});
    expect(a.isiSama(bs({'p2': false, 'p1': true}, status: 'diajukan', catatan: 'Perbaiki.')), isTrue);
    expect(a.isiSama(bs({'p1': false, 'p2': false})), isFalse);
    expect(a.isiSama(bs({'p1': true, 'p2': false}, teks: 'Lain')), isFalse);
    final bacaan = butirLengkap('y', StatusBank.draf, timpa: {
      'stimulus': {'teks': 'Isi', 'judul': 'Judul'},
    });
    expect(bacaan.isiSama(butirLengkap('y', StatusBank.draf, timpa: {'stimulus': {'judul': 'Judul', 'teks': 'Isi'}})), isTrue);
    expect(bacaan.isiSama(butirLengkap('y', StatusBank.draf)), isFalse);
  });

  test('isiSama: pilihan ganda tanpa kunci di formulir sama dengan kunci kosong di dokumennya (A-228)', () {
    final dokumen = butirLengkap('z', StatusBank.draf, timpa: {'kunci': ''});
    final kontrol = KontrolBank()..isiDari(butirLengkap('z', StatusBank.draf));
    addTearDown(kontrol.dispose);
    kontrol.soal.kunciPg = null;
    final isian = kontrol.bentuk(id: 'z', mapel: dokumen.mapel);
    expect(isian.isiSama(dokumen), isTrue);
    expect(dokumen.isiSama(isian), isTrue);
    expect(isian.isiSama(butirLengkap('z', StatusBank.draf)), isFalse);
  });

  group('susunBank', () {
    test('modul mengikuti urutan mapel, termasuk yang kosong; mapel lain di belakang', () {
      final b = susunBank([_s('a', mapel: 'pm'), _s('b', mapel: 'khusus'), _s('c')], urutanMapel: ['pu', 'pk', 'pm']);
      expect([for (final m in b.modul) m.mapel], ['pu', 'pk', 'pm', 'khusus']);
      expect(b.modulMapel('pk')!.soal, isEmpty);
      expect(_id(b.semua), ['c', 'a', 'b']);
      expect(b.modulMapel('tidak-ada'), isNull);
    });

    test('nomor menurut waktu dibuat lalu id, tidak bergantung urutan kueri; draf ikut dihitung', () {
      final soal = [_s('z', menit: 1), _s('b', menit: 2, status: StatusBank.draf), _s('a', menit: 2), _s('baru', tanpaWaktu: true)];
      for (final urutan in [soal, soal.reversed.toList()]) {
        final m = susunBank(urutan).modul.single;
        expect(_id(m.soal), ['z', 'a', 'b', 'baru']);
        expect([for (final s in m.soal) s.nomor], [1, 2, 3, 4]);
      }
    });

    test('tryout yang sudah dihapus tidak dihitung sebagai pemakaian; daftar tryout belum termuat = semua berlaku', () {
      final soal = [_s('a', dipakai: ['u1', 'hilang']), _s('b', dipakai: ['hilang']), _s('c')];
      final b = susunBank(soal, ujianAda: {'u1'});
      expect([for (final p in b.cari('a')!.dipakai) p.ujianId], ['u1']);
      expect(b.cari('b')!.sudahDipakai, isFalse);
      expect(b.terpakai, 1);
      expect(susunBank(soal).terpakai, 2);
    });

    test('terpotong bila kueri mencapai batas', () {
      expect(susunBank([_s('a')]).terpotong, isFalse);
      expect(susunBank([for (var i = 0; i < Kontrak.batasLimitBankSoal; i++) _s('s$i')]).terpotong, isTrue);
    });
  });

  test('jenis soal: draf tentor terpisah dan belum bisa disetujui', () {
    expect(JenisSoal.dari(_s('a', status: StatusBank.draf)), JenisSoal.draf);
    expect(JenisSoal.dari(_s('a', status: StatusBank.draf, admin: false)), JenisSoal.drafTentor);
    expect({for (final j in JenisSoal.values) if (j.bisaDisetujui) j}, {JenisSoal.diajukan, JenisSoal.draf});
  });

  group('FilterBank', () {
    test('dari dan ke query; nilai asing diabaikan', () {
      final f = FilterBank.dariQuery(const {'status': 'draf', 'pakai': 'belum'});
      expect(f, const FilterBank(status: JenisSoal.draf, dipakai: false));
      expect((f.status!.kunci, f.kunciPakai), ('draf', 'belum'));
      expect(f.keterangan, 'Draf, belum dipakai');
      expect(FilterBank.dariQuery(const {'status': 'xx', 'pakai': '1'}).kosong, isTrue);
      expect(const FilterBank().keterangan, '');
    });

    test('status dan pemakaian digabung', () {
      final b = susunBank([_s('a', dipakai: ['u1']), _s('b'), _s('c', status: StatusBank.draf)]);
      expect(_id(b.semua.where(const FilterBank(status: JenisSoal.disetujui, dipakai: false).cocok)), ['b']);
      expect(_id(b.semua.where(const FilterBank(dipakai: true).cocok)), ['a']);
    });
  });

  group('pindah soal', () {
    // Urutan: pu a(draf) b(ok) c(draf), pk d(draf tentor) e(diajukan) f(ok).
    final b = susunBank([
      _s('a', status: StatusBank.draf),
      _s('b', menit: 1),
      _s('c', menit: 2, status: StatusBank.draf),
      _s('d', mapel: 'pk', status: StatusBank.draf, admin: false),
      _s('e', mapel: 'pk', menit: 1, status: StatusBank.diajukan),
      _s('f', mapel: 'pk', menit: 2),
    ], urutanMapel: ['pu', 'pk']);
    const semua = FilterBank();
    const draf = FilterBank(status: JenisSoal.draf);

    test('tetangga mengikuti filter dan melewati batas modul', () {
      expect(b.tetangga('a', semua, 1)!.id, 'b');
      expect(b.tetangga('c', semua, 1)!.id, 'd');
      expect(b.tetangga('d', semua, -1)!.id, 'c');
      expect(b.tetangga('a', semua, -1), isNull);
      expect(b.tetangga('f', semua, 1), isNull);
      expect(b.tetangga('a', draf, 1)!.id, 'c');
    });

    test('soal yang tidak lagi cocok dengan filter tetap punya letak', () {
      // b sudah disetujui: di luar filter Draf, tetapi Sebelumnya dan Berikutnya tetap dari letaknya.
      expect(b.tetangga('b', draf, 1)!.id, 'c');
      expect(b.tetangga('b', draf, -1)!.id, 'a');
    });

    test('berikutnya ditinjau: diajukan dan draf admin saja, kembali ke awal, null bila habis', () {
      expect(b.berikutnyaDitinjau('a', semua)!.id, 'c');
      expect(b.berikutnyaDitinjau('c', semua)!.id, 'e', reason: 'draf tentor dan soal disetujui dilewati');
      expect(b.berikutnyaDitinjau('e', semua)!.id, 'a');
      expect(b.berikutnyaDitinjau('c', draf)!.id, 'a');
      expect(b.berikutnyaDitinjau('e', const FilterBank(status: JenisSoal.diajukan)), isNull);
    });
  });

  test('asal soal impor dibaca dari id; id portal tidak punya asal', () {
    expect(asalSoal('to1-pu-05'), 'Tryout 1 tahun lalu, nomor 5');
    expect(asalSoal('to2-lbi-30'), 'Tryout 2 tahun lalu, nomor 30');
    for (final id in ['b27-pm-01', 'Zk3XqP9aLm', 'to1-pu', 'xto1-pu-05']) {
      expect(asalSoal(id), isNull, reason: id);
    }
  });

  test('subtes untuk mapel: id sama, lalu nama sama, selain itu null', () {
    final u = Ujian(
      id: 'u',
      judul: '',
      terbit: false,
      buka: DateTime.utc(2027),
      tutup: DateTime.utc(2027),
      subtes: const [Subtes(id: 'pu', nama: 'Umum', durasiDetik: 1), Subtes(id: 's-x', nama: 'Penalaran  matematika', durasiDetik: 1)],
    );
    expect(subtesUntukMapel(u, 'pu', 'Penalaran Umum')!.id, 'pu');
    expect(subtesUntukMapel(u, 'pm', 'Penalaran Matematika')!.id, 's-x');
    expect(subtesUntukMapel(u, 'pk', 'Pengetahuan Kuantitatif'), isNull);
  });
}
