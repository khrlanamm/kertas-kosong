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
