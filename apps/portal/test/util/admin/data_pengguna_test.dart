import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kabar.dart' show IsianKabar, OpsiKabar;
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart';
import 'package:portal/util/admin/data_pengguna.dart';
import 'package:portal/util/admin/ekspor_pengguna.dart';

// Menu Pengguna (A-182): gabung akun dengan pendaftaran, filter pada satu pendaftaran, lembar ekspor, dan penulis XLSX.

final _bimbel = ProgramBimbel(
  id: 'b1',
  jenis: JenisProgram.bimbel,
  judul: 'Bimbel UTBK 2027',
  mapel: const [Mapel(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU')],
  aturanPerPeran: const {
    PeranProgram.fasilitator: AturanPeran(pertanyaan: [Pertanyaan(id: 'q1', label: 'Pengalaman mengajar')]),
  },
);
final _seminar = ProgramBimbel(id: 's1', jenis: JenisProgram.seminar, judul: 'Seminar Ayo Kuliah');

PendaftarProgram _daftar(String uid, String pid, {String jenis = 'bimbel', String peran = 'peserta', String status = 'diterima', DateTime? dibuat, Map<String, Object?> data = const {}}) =>
    PendaftarProgram.dariMap(uid, {'programId': pid, 'jenis': jenis, 'peran': peran, 'status': status, 'dibuat': dibuat, 'data': data});

const _ani = Pengguna(uid: 'u1', nama: 'Ani Fasil', email: 'ani@contoh.id', peran: Peran.siswa, jenjang: 's1', jenisKelamin: 'perempuan', adaFoto: true);
const _budi = Pengguna(uid: 'u2', nama: 'Budi Peserta', email: 'budi@contoh.id', peran: Peran.siswa, jenjang: 'sma', jenisKelamin: 'lakiLaki');
const _cici = Pengguna(uid: 'u3', nama: 'Cici Admin', email: 'cici@contoh.id', peran: Peran.admin);

List<BarisPengguna> _gabung() => gabungPengguna(
  [_ani, _budi, _cici],
  [
    _daftar('u1', 'b1', peran: 'fasilitator', dibuat: DateTime.utc(2026, 12, 1), data: {'isian': {'q1': {'teks': 'Dua tahun'}}}),
    _daftar('u1', 's1', jenis: 'seminar', dibuat: DateTime.utc(2026, 12, 5)),
    _daftar('u2', 'b1', status: 'menunggu', dibuat: DateTime.utc(2026, 12, 2)),
    _daftar('u2', 's1', jenis: 'seminar', dibuat: DateTime.utc(2026, 12, 3)),
    _daftar('hilang', 'b1'),
    _daftar('u3', 'dihapus'),
  ],
  [_bimbel, _seminar],
);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('gabungPengguna', () {
    test('urutan akun tetap, pendaftaran terbaru dulu, akun terhapus dilewati, program hilang tetap tampil', () {
      final g = _gabung();
      expect(g.map((b) => b.uid), ['u1', 'u2', 'u3']);
      expect(g[0].pendaftaran.map((d) => d.programId), ['s1', 'b1']);
      expect(g[0].pendaftaran[1].ringkas, 'Bimbel UTBK 2027 · Fasilitator · Diterima');
      expect(g[0].pendaftaran[0].ringkas, 'Seminar Ayo Kuliah · Seminar · Diterima');
      expect(g[2].pendaftaran.single.judul, '(program tidak ditemukan)');
    });
  });

  group('FilterPengguna', () {
    test('filter pendaftaran berlaku bersama pada satu pendaftaran', () {
      final g = _gabung();
      // Fasilitator yang menunggu: Ani fasilitator tetapi diterima, Budi menunggu tetapi peserta. Tidak ada yang cocok.
      expect(const FilterPengguna(peran: PeranProgram.fasilitator, status: StatusPendaftar.menunggu).terapkan(g), isEmpty);
      final fasil = const FilterPengguna(programId: 'b1', peran: PeranProgram.fasilitator);
      expect(fasil.terapkan(g).map((b) => b.uid), ['u1']);
      expect(fasil.pendaftaranTampil(g[0]).map((d) => d.programId), ['b1']);
      expect(const FilterPengguna(jenis: JenisProgram.seminar).terapkan(g).map((b) => b.uid), ['u1', 'u2']);
    });

    test('seminar selalu dibaca peserta', () {
      final g = _gabung();
      final s = const FilterPengguna(programId: 's1', peran: PeranProgram.peserta);
      expect(s.terapkan(g).map((b) => b.uid), ['u1', 'u2']);
    });

    test('filter akun: peran akun, jenjang, jenis kelamin, foto, cari', () {
      final g = _gabung();
      expect(const FilterPengguna(peranAkun: Peran.admin).terapkan(g).map((b) => b.uid), ['u3']);
      expect(const FilterPengguna(jenjang: 'sma').terapkan(g).map((b) => b.uid), ['u2']);
      expect(const FilterPengguna(jenisKelamin: 'perempuan').terapkan(g).map((b) => b.uid), ['u1']);
      expect(const FilterPengguna(adaFoto: false).terapkan(g).map((b) => b.uid), ['u2', 'u3']);
      expect(const FilterPengguna(cari: 'budi').terapkan(g).map((b) => b.uid), ['u2']);
      expect(const FilterPengguna(jenjang: 'sma', jenisKelamin: 'perempuan').jumlahAktif, 2);
    });

    test('tanpa filter pendaftaran: semua akun, termasuk yang belum mendaftar', () {
      final g = gabungPengguna([_ani, _budi, const Pengguna(uid: 'u9', nama: 'Baru', email: 'baru@contoh.id', peran: Peran.siswa)], const [], const []);
      expect(const FilterPengguna().terapkan(g).length, 3);
      expect(const FilterPengguna(status: StatusPendaftar.diterima).terapkan(g), isEmpty);
    });

    test('lingkup program selalu masuk akal: program menetapkan jenis, seminar tanpa peran', () {
      const awal = FilterPengguna(jenjang: 'sma', status: StatusPendaftar.diterima);
      final bimbel = awal.denganJenis(JenisProgram.bimbel).denganPeran(PeranProgram.fasilitator);
      expect(bimbel.peranTersedia, isTrue);
      expect(bimbel.peran, PeranProgram.fasilitator);
      // Pilih program seminar: jenis ikut seminar, peran dihapus, status dan filter akun tetap.
      final seminar = bimbel.denganProgram(_seminar);
      expect((seminar.programId, seminar.jenis, seminar.peran, seminar.status, seminar.jenjang), ('s1', JenisProgram.seminar, null, StatusPendaftar.diterima, 'sma'));
      expect(seminar.peranTersedia, isFalse);
      expect(seminar.denganPeran(PeranProgram.tentor).peran, isNull, reason: 'peran tidak bisa dipasang di lingkup seminar');
      // Pilih program bimbel: peran yang sudah dipilih tetap.
      expect(bimbel.denganProgram(_bimbel).peran, PeranProgram.fasilitator);
      // Ganti jenis: program terlepas.
      final semuaJenis = bimbel.denganProgram(_bimbel).denganJenis(null);
      expect((semuaJenis.programId, semuaJenis.jenis, semuaJenis.peran), (null, null, null));
      expect(bimbel.denganProgram(_bimbel).jumlahAktif, 4, reason: 'program dan jenisnya dihitung satu');
      // Peran dipilih saat lingkup semua program: lingkup menyempit ke semua bimbel.
      final tentor = const FilterPengguna().denganPeran(PeranProgram.tentor);
      expect((tentor.jenis, tentor.peran), (JenisProgram.bimbel, PeranProgram.tentor));
      expect(tentor.denganPeran(null).jenis, JenisProgram.bimbel, reason: 'menghapus peran tidak mengubah lingkup');
    });

    test('belum mendaftar: hanya akun tanpa pendaftaran, filter pendaftaran lain dikosongkan', () {
      final g = gabungPengguna([_ani, _budi, const Pengguna(uid: 'u9', nama: 'Baru', email: 'baru@contoh.id', peran: Peran.siswa)], [_daftar('u1', 'b1')], [_bimbel]);
      final f = const FilterPengguna(status: StatusPendaftar.diterima).denganProgram(_bimbel).denganBelumMendaftar();
      expect((f.programId, f.jenis, f.status, f.statusTersedia), (null, null, null, false));
      expect(f.terapkan(g).map((b) => b.uid), ['u2', 'u9']);
      expect(f.denganStatus(StatusPendaftar.menunggu).status, isNull);
      expect(f.denganJenis(JenisProgram.bimbel).belumMendaftar, isFalse);
      expect(f.jumlahAktif, 1);
    });

    test('hitung untuk angka pilihan, kosong menyisakan kata cari', () {
      final g = _gabung();
      expect(const FilterPengguna().denganJenis(JenisProgram.seminar).hitung(g), 2);
      final f = const FilterPengguna(cari: 'ani', peranAkun: Peran.siswa, jenjang: 's1');
      expect(f.kosong.cari, 'ani');
      expect(f.kosong.jumlahAktif, 0);
      expect(f.tanpaCari.cari, '');
      expect(f.tanpaCari.jenjang, 's1');
    });
  });

  group('ekspor', () {
    test('nama berkas foto: nomor 4 digit, slug, ekstensi dari tipe', () {
      expect(namaBerkasFotoEkspor(7, 'Siti Aminah, S.Pd.', 'image/jpeg'), 'foto/0007_siti-aminah-s-pd.jpg');
      expect(namaBerkasFotoEkspor(12, '', 'image/png'), 'foto/0012_pengguna.png');
      expect(namaBerkasFotoEkspor(1, 'Ā' * 3, 'image/webp'), 'foto/0001_pengguna.webp');
      expect(namaBerkasFotoEkspor(3, 'a' * 80, 'image/jpeg').length, 'foto/0003_'.length + 40 + '.jpg'.length);
      expect(namaBerkasEksporPengguna(DateTime(2026, 12, 9)), 'data-pengguna-2026-12-09.zip');
    });

    test('huruf kolom Excel', () {
      expect([hurufKolom(0), hurufKolom(25), hurufKolom(26), hurufKolom(51), hurufKolom(701), hurufKolom(702)], ['A', 'Z', 'AA', 'AZ', 'ZZ', 'AAA']);
    });

    test('lembar Pengguna dan Pendaftaran tanpa saringan program: tanpa kolom jawaban', () {
      final g = _gabung();
      final lembar = lembarEksporPengguna(g, const FilterPengguna(), fileFoto: {'u1': 'foto/0001_ani-fasil.jpg'});
      expect(lembar.map((l) => l.nama), ['Pengguna', 'Pendaftaran']);
      final p = lembar[0];
      expect(p.kepala, kepalaLembarPengguna);
      expect(p.baris.length, 3);
      final ani = {for (var i = 0; i < p.kepala.length; i++) p.kepala[i]: p.baris[0][i]};
      expect(ani['Nama']!.teks, 'Ani Fasil');
      expect(ani['Jenis kelamin']!.teks, 'Perempuan');
      expect([for (final b in p.baris) b[p.kepala.indexOf('Peran akun')].teks], ['Anggota', 'Anggota', 'Admin']);
      expect(ani['File foto']!.tautan, 'foto/0001_ani-fasil.jpg');
      expect(ani['Pendaftaran']!.teks, 'Seminar Ayo Kuliah · Seminar · Diterima\nBimbel UTBK 2027 · Fasilitator · Diterima');
      expect(p.baris[1][p.kepala.indexOf('File foto')].teks, '');
      expect(lembar[1].kepala, kepalaLembarPendaftaran);
      expect(lembar[1].baris.length, 5);
    });

    test('satu program: lembar Pendaftaran menambah jawaban pertanyaan peran itu', () {
      final g = _gabung();
      final s = const FilterPengguna(programId: 'b1', peran: PeranProgram.fasilitator);
      final lembar = lembarEksporPengguna(s.terapkan(g), s);
      final d = lembar[1];
      expect(d.kepala.last, 'Pengalaman mengajar');
      expect(d.baris.single.last.teks, 'Dua tahun');
      expect(d.baris.single[d.kepala.indexOf('Program')].teks, 'Bimbel UTBK 2027');
    });

    test('jawaban pilihan memakai label opsi', () {
      final p = ProgramBimbel(
        id: 'b2',
        jenis: JenisProgram.bimbel,
        judul: 'B2',
        aturanPerPeran: const {
          PeranProgram.peserta: AturanPeran(pertanyaan: [Pertanyaan(id: 'q', label: 'Ukuran kaos', jenis: JenisPertanyaanDaftar.pilihan, opsi: [OpsiKabar(id: 'm', label: 'M')])]),
        },
      );
      final g = [
        BarisPengguna(
          pengguna: _budi,
          pendaftaran: [
            PendaftaranPengguna(
              pendaftar: const PendaftarProgram(
                uid: 'u2',
                programId: 'b2',
                status: StatusPendaftar.diterima,
                data: DataPendaftar(isian: {'q': IsianKabar.pilihan(['m'])}),
              ),
              program: p,
            ),
          ],
        ),
      ];
      final lembar = lembarEksporPengguna(g, const FilterPengguna(programId: 'b2'));
      expect(lembar[1].baris.single.last.teks, 'M');
    });

    test('buatXlsx: ZIP OOXML sah, teks di-escape, rumus diawali = disimpan sebagai teks, HYPERLINK untuk tautan', () {
      final xlsx = buatXlsx([
        LembarXlsx(
          nama: 'Pengguna',
          kepala: const ['Nama', 'File foto'],
          baris: const [
            [SelXlsx('=HYPERLINK("http://jahat")'), SelXlsx('foto/0001_a.jpg', tautan: 'foto/0001_a.jpg')],
            [SelXlsx('A & B <c>\u0001'), SelXlsx('')],
          ],
        ),
        const LembarXlsx(nama: 'Nama: [panjang] sekali melebihi tiga puluh satu', kepala: ['X'], baris: []),
      ]);
      final arsip = ZipDecoder().decodeBytes(xlsx);
      final nama = arsip.files.map((f) => f.name).toSet();
      expect(nama, containsAll(['[Content_Types].xml', '_rels/.rels', 'xl/workbook.xml', 'xl/_rels/workbook.xml.rels', 'xl/styles.xml', 'xl/worksheets/sheet1.xml', 'xl/worksheets/sheet2.xml']));
      String isi(String n) => utf8.decode(arsip.findFile(n)!.content as List<int>);
      final s1 = isi('xl/worksheets/sheet1.xml');
      expect(s1, contains('<c r="A2" t="inlineStr"><is><t xml:space="preserve">=HYPERLINK(&quot;http://jahat&quot;)</t></is></c>'));
      expect(s1, contains('<f>HYPERLINK(&quot;foto/0001_a.jpg&quot;,&quot;foto/0001_a.jpg&quot;)</f>'));
      expect(s1, contains('A &amp; B &lt;c&gt;</t>'));
      expect(s1, contains('<autoFilter ref="A1:B3"/>'));
      final wb = isi('xl/workbook.xml');
      expect(wb, contains('<sheet name="Pengguna" sheetId="1" r:id="rId1"/>'));
      expect(RegExp(r'<sheet name="([^"]*)" sheetId="2"').firstMatch(wb)!.group(1)!.length, lessThanOrEqualTo(31));
      expect(wb, isNot(contains('[panjang]')));
    });

    test('zipEksporPengguna: xlsx dan foto di folder foto/', () {
      final zip = zipEksporPengguna(buatXlsx([const LembarXlsx(nama: 'A', kepala: ['x'], baris: [])]), {
        'foto/0001_a.jpg': utf8.encode('jpg'),
      });
      final arsip = ZipDecoder().decodeBytes(zip);
      expect(arsip.files.map((f) => f.name), ['data-pengguna.xlsx', 'foto/0001_a.jpg']);
    });
  });
}
