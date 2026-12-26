import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show PendaftarProgram;
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/model.dart' show Sesi;
import 'package:portal/halaman/bimbel/admin/hadiah/susunan_hadiah.dart';
import 'package:portal/layanan/bimbel/fungsi_bimbel.dart' show ItemHadiah;
import 'package:portal/util/peringkat_tryout.dart';

import '../../bantu/fixture_bimbel.dart';

// Tes murni susunan editor kampanye poin: selisih yang dikirim ke hadiahAtur, validasi, dan bantuan isi dari tryout.

Hadiah _h(String uid, int poin, [String catatan = '']) => Hadiah.dariMap('kam-1_$uid', {'uid': uid, 'kampanyeId': 'kam-1', 'poin': poin, 'catatan': catatan});
BarisPenerima _b(String uid, int? poin, [String catatan = '']) => (uid: uid, nama: 'Nama $uid', kelas: 'A', poin: poin, catatan: catatan);
List<String> _ringkas(List<ItemHadiah> d) => [for (final h in d) '${h.uid}:${h.poin}:${h.catatan}'];

void main() {
  group('perubahanHadiah', () {
    test('baru, berubah nilai, berubah catatan (dipangkas), tetap, dan dikeluarkan', () {
      final tersimpan = [_h('a', 10), _h('b', 20, 'Juara 2'), _h('c', 5), _h('d', 7)];
      final baris = [_b('a', 10), _b('b', 20, ' Juara dua '), _b('c', 6), _b('e', 30)];
      expect(_ringkas(perubahanHadiah(tersimpan, baris)), ['b:20:Juara dua', 'c:6:', 'e:30:', 'd:0:']);
    });

    test('tanpa perubahan kosong; poin tak sah dilewati', () {
      expect(perubahanHadiah([_h('a', 10)], [_b('a', 10)]), isEmpty);
      expect(_ringkas(perubahanHadiah(const [], [_b('a', null), _b('b', 0), _b('c', Kontrak.batasHadiahPoinMaks + 1), _b('d', 1)])), ['d:1:']);
    });
  });

  group('ikutiServer: hadiah tersimpan berganti selama editor terbuka (A-225)', () {
    PendaftarProgram peserta(String uid) =>
        PendaftarProgram.dariMap(uid, {...kasusSah('pendaftar').first.data, 'uid': uid, 'data': {...kasusSah('pendaftar').first.data['data'] as Map, 'nama': 'Nama $uid'}}, programIdInduk: idProgramContoh);
    List<String> ikuti(List<Hadiah> dasar, List<Hadiah> server, List<BarisPenerima> baris) => [
      for (final b in ikutiServer(dasar: dasar, server: server, baris: baris, peserta: [for (final u in ['a', 'b', 'c']) peserta(u)])) '${b.uid}:${b.nama}:${b.poin}:${b.catatan}',
    ];

    test('yang belum disentuh mengikuti server: nilai baru, penerima baru di akhir, dan yang ditarik hilang', () {
      final server = [_h('a', 70, 'Juara 1'), _h('b', 30)];
      expect(ikuti([_h('a', 50)], server, [_b('a', 50)]), ['a:Nama a:70:Juara 1', 'b:Nama b:30:']);
      expect(perubahanHadiah(server, ikutiServer(dasar: [_h('a', 50)], server: server, baris: [_b('a', 50)], peserta: const [])), isEmpty);
      expect(ikuti([_h('a', 50), _h('b', 30)], [_h('b', 30)], [_b('a', 50), _b('b', 30)]), ['b:Nama b:30:']);
      expect(ikuti(const [], [_h('hilang', 5)], const []), ['hilang:Bukan peserta lagi:5:']);
    });

    test('yang diubah, dikosongkan, ditambahkan, atau dikeluarkan di layar ini tetap', () {
      final dasar = [_h('a', 50), _h('b', 30, 'Juara')];
      final server = [_h('a', 70), _h('b', 35, 'Juara'), _h('c', 9)];
      expect(ikuti(dasar, server, [_b('a', 60), _b('b', null, 'Juara')]), ['a:Nama a:60:', 'b:Nama b:null:Juara', 'c:Nama c:9:']);
      expect(ikuti(dasar, server, [_b('b', 30, 'Lain')]), ['b:Nama b:35:Lain', 'c:Nama c:9:'], reason: 'a dikeluarkan di sini; poin b tidak diubah di sini');
      expect(ikuti(dasar, server, [_b('c', 4), _b('a', 50), _b('b', 30, 'Juara')]), ['c:Nama c:4:', 'a:Nama a:70:', 'b:Nama b:35:Juara']);
    });

    test('kolom yang tidak diubah di layar ini mengikuti server, walau kolom satunya diubah (A-226)', () {
      final dasar = [_h('a', 50), _h('b', 30)];
      expect(ikuti(dasar, [_h('a', 70), _h('b', 30)], [_b('a', 50, 'Juara 1'), _b('b', 30)]), ['a:Nama a:70:Juara 1', 'b:Nama b:30:']);
      expect(ikuti(dasar, [_h('a', 50, 'Juara 1'), _h('b', 30, 'Juara 2')], [_b('a', 40), _b('b', null)]), ['a:Nama a:40:Juara 1', 'b:Nama b:null:Juara 2']);
      expect(ikuti(dasar, [_h('a', 70, 'Dari server'), _h('b', 30)], [_b('a', 40, 'Dari sini'), _b('b', 30)]), ['a:Nama a:40:Dari sini', 'b:Nama b:30:']);
      expect(ikuti(dasar, [_h('b', 30)], [_b('a', 50, 'Juara 1'), _b('b', 30)]), ['a:Nama a:50:Juara 1', 'b:Nama b:30:'], reason: 'a ditarik di server');
    });

    test('spasi yang baru diketik di catatan tidak hilang bila server tidak mengubah baris itu', () {
      expect(ikuti([_h('a', 50, 'Juara')], [_h('a', 50, 'Juara'), _h('b', 1)], [_b('a', 50, 'Juara ')]), ['a:Nama a:50:Juara ', 'b:Nama b:1:']);
    });
  });

  test('pesanPenerimaSalah menyebut paling banyak tiga nama (A-225)', () {
    expect(pesanPenerimaSalah(['Alya']), 'Poin 1 penerima belum benar: Alya. Isi 1 sampai 1000.');
    expect(pesanPenerimaSalah(['Alya', 'Bagas', 'Citra']), 'Poin 3 penerima belum benar: Alya, Bagas, Citra. Isi 1 sampai 1000.');
    expect(pesanPenerimaSalah(['Alya', 'Bagas', 'Citra', 'Dimas', 'Eka']), 'Poin 5 penerima belum benar: Alya, Bagas, Citra, dan 2 lainnya. Isi 1 sampai 1000.');
  });

  test('pesanCatatanPanjang menyebut catatannya, bukan poinnya (A-226)', () {
    expect(pesanCatatanPanjang(['Ani']), 'Catatan 1 penerima terlalu panjang: Ani. Pendekkan sampai 100 karakter; satu emoji dihitung dua atau lebih.');
    expect(pesanCatatanPanjang(['Ani', 'Budi', 'Citra', 'Dodi']), startsWith('Catatan 4 penerima terlalu panjang: Ani, Budi, Citra, dan 1 lainnya. '));
  });

  test('csvHadiah: hadiah tersimpan urut nama; yang bukan peserta lagi tanpa email; catatan berawalan "=" dilindungi (A-225)', () {
    final p = pendaftarContoh(nama: 'peserta dewasa gap year, diterima berkelas');
    expect(csvHadiah([_h(p.uid, 40, '=1+1'), _h('hilang', 5, 'Juara; 2')], [p]).split('\n').toSet(), {
      'Nama lengkap;Email;Kelas;Poin;Catatan',
      '${p.nama};${p.email};${p.kelas};40;\'=1+1',
      'Bukan peserta lagi;;;5;"Juara; 2"',
    });
    expect(p.email, contains('@'), reason: 'prasyarat: contohnya punya email');
  });

  test('galatPoin, galatCatatan, galatKepala mengikuti batas kontrak', () {
    expect(galatPoin(null), 'Isi poin.');
    expect(galatPoin(0), 'Minimal 1.');
    expect(galatPoin(1), isNull);
    expect(galatPoin(Kontrak.batasHadiahPoinMaks), isNull);
    expect(galatPoin(Kontrak.batasHadiahPoinMaks + 1), isNotNull);
    expect(galatCatatan('x' * Kontrak.batasHadiahCatatanMaks), isNull);
    expect(galatCatatan('x' * (Kontrak.batasHadiahCatatanMaks + 1)), isNotNull);
    expect(galatKepala(judul: '  ab ', keterangan: ''), ['Judul kampanye minimal 3 karakter.']);
    expect(galatKepala(judul: 'Juara', keterangan: 'k' * (Kontrak.batasKampanyeKeteranganMaks + 1)), hasLength(1));
    expect(galatKepala(judul: 'Juara', keterangan: ''), isEmpty);
  });

  test('galatTeksPoin membaca isian seperti yang diketik (A-216)', () {
    final hasil = {for (final teks in ['', ' ', '2,5', '2.5', '-', '-3', '0', '1', ' 7 ', '1000', '1001']) teks: galatTeksPoin(teks)};
    expect(hasil, {
      '': 'Isi poin.',
      ' ': 'Isi poin.',
      '2,5': 'Isi bilangan bulat.',
      '2.5': 'Isi bilangan bulat.',
      '-': 'Isi bilangan bulat.',
      '-3': 'Minimal 1.',
      '0': 'Minimal 1.',
      '1': null,
      ' 7 ': null,
      '1000': null,
      '1001': 'Maksimal 1000.',
    });
  });

  test('barisDariHadiah memberi nama dari pendaftar; yang bukan peserta lagi ditandai', () {
    final p = pendaftarContoh(nama: 'peserta dewasa gap year, diterima berkelas');
    final baris = barisDariHadiah([_h(p.uid, 10), _h('hilang', 5)], [p]);
    expect(baris.map((b) => b.nama), containsAll([p.nama, 'Bukan peserta lagi']));
    expect(baris.firstWhere((b) => b.uid == p.uid).kelas, p.kelas);
  });

  test('calonDariTryout: hanya sesi berskor dan bukan uji; peringkat di antara yang berskor; teratas melewati bukan peserta', () {
    final p = pendaftarContoh(nama: 'peserta dewasa gap year, diterima berkelas');
    final sesi = urutkanSesiTryout([
      const Sesi(id: '1', uid: 'luar', ujianId: 'u', nama: 'Luar', skorRata: 900),
      Sesi(id: '2', uid: p.uid, ujianId: 'u', nama: 'Peserta', skorRata: 800),
      const Sesi(id: '3', uid: 'belum', ujianId: 'u', nama: 'Belum dinilai'),
      const Sesi(id: '4', uid: 'admin', ujianId: 'u', nama: 'Uji', skorRata: 1000, uji: true),
    ]);
    final calon = calonDariTryout(sesi, [p]);
    expect([for (final c in calon) '${c.peringkat}:${c.sesi.uid}:${c.peserta}'], ['1:luar:false', '2:${p.uid}:true']);
    expect(teratas(calon, 1), {p.uid});
    expect(teratas(calon, 0), isEmpty);
  });

  test('calonDariTryout: skor dan jumlah benar yang sama berbagi peringkat; teratas ikut mengambil yang seri di batasnya (A-225)', () {
    final uid = ['a', 'b', 'c', 'd'];
    final peserta = [for (final u in uid) PendaftarProgram.dariMap(u, {...kasusSah('pendaftar').first.data, 'uid': u}, programIdInduk: idProgramContoh)];
    final sesi = urutkanSesiTryout(const [
      Sesi(id: '4', uid: 'd', ujianId: 'u', nama: 'Dimas', skorRata: 600, totalBenar: 30),
      Sesi(id: '3', uid: 'c', ujianId: 'u', nama: 'Citra', skorRata: 650, totalBenar: 40),
      Sesi(id: '2', uid: 'b', ujianId: 'u', nama: 'Bagas', skorRata: 650, totalBenar: 40),
      Sesi(id: '1', uid: 'a', ujianId: 'u', nama: 'Alya', skorRata: 700, totalBenar: 45),
    ]);
    final calon = calonDariTryout(sesi, peserta);
    expect([for (final c in calon) '${c.peringkat}:${c.sesi.nama}'], ['1:Alya', '2:Bagas', '2:Citra', '4:Dimas']);
    expect(teratas(calon, 1), {'a'});
    expect(teratas(calon, 2), {'a', 'b', 'c'});
    expect(teratas(calon, 3), {'a', 'b', 'c'});
    expect(teratas(calon, 9), {'a', 'b', 'c', 'd'});
    // Seri dihitung di antara peserta program: Bagas bukan peserta, jadi yang teratas sesudah Alya hanya Citra.
    expect(teratas(calonDariTryout(sesi, [for (final p in peserta) if (p.uid != 'b') p]), 2), {'a', 'c'});
  });

  test('catatanTryout dipotong ke batas catatan; gabungBaris mengganti yang ada dan menambah yang baru', () {
    expect(catatanTryout(1, 'Tryout Akbar'), 'Peringkat 1 Tryout Akbar');
    expect(catatanTryout(1, 'x' * 200).length, Kontrak.batasHadiahCatatanMaks);
    final hasil = gabungBaris([_b('a', 1), _b('b', 2)], [_b('b', 9, 'baru'), _b('c', 3)]);
    expect([for (final b in hasil) '${b.uid}:${b.poin}:${b.catatan}'], ['a:1:', 'b:9:baru', 'c:3:']);
  });
}
