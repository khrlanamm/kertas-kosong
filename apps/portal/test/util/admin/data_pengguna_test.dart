import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:portal/data/bimbel/kontrak.dart';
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

    test('"Belum diisi": pilihan-pilihannya menjumlah ke semua akun, juga bila ada nilai lama yang tidak dikenal (A-213)', () {
      Pengguna akun(String uid, String jenjang, String jenisKelamin) =>
          Pengguna(uid: uid, nama: uid, email: '$uid@contoh.id', peran: Peran.siswa, jenjang: jenjang, jenisKelamin: jenisKelamin);
      final g = gabungPengguna([akun('a', 'sma', 'perempuan'), akun('b', '', ''), akun('c', 'mahasiswa', 'L'), akun('d', 's2', 'lakiLaki')], const [], const []);
      int jumlah(Iterable<FilterPengguna> pilihan) => pilihan.fold(0, (n, f) => n + f.hitung(g));
      const f = FilterPengguna();
      expect(jumlah([for (final j in [...Kontrak.daftarJenjang, '']) f.denganJenjang(j)]), 4);
      expect(jumlah([for (final j in [...Kontrak.daftarJenisKelamin, '']) f.denganJenisKelamin(j)]), 4);
      expect(f.denganJenjang('').terapkan(g).map((b) => b.uid), ['b', 'c']);
      expect(f.denganJenisKelamin('').terapkan(g).map((b) => b.uid), ['b', 'c']);
      expect(f.denganJenjang('').jumlahAktif, 1);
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

  // Satu kolom cari untuk semua yang tampil di kartu dan detail (A-213): nomor ditempel dari WhatsApp, "@nama" disalin dari
  // kartu, kota tinggal di luar negeri, dan kampus S1 milik mahasiswa S2.
  group('cari akun (A-213)', () {
    List<String> temukan(List<Pengguna> akun, String cari) =>
        [for (final b in FilterPengguna(cari: cari).terapkan(gabungPengguna(akun, const [], const []))) b.uid];
    Pengguna nomor(String uid, String noHp, {String nama = 'Orang Contoh', String email = 'orang@contoh.id', String sekolah = ''}) =>
        Pengguna(uid: uid, nama: nama, email: email, peran: Peran.siswa, noHp: noHp, jenjang: 'sma', sekolah: sekolah);

    test('nomor WhatsApp cocok dalam bentuk apa pun', () {
      final akun = [nomor('a', '081234567890'), nomor('b', '+60123456789')];
      for (final cari in [
        '+62 812-3456-7890',
        '6281234567890',
        '+6281234567890',
        '0812-3456-7890',
        '0812 3456 7890',
        '(0812) 3456.7890',
        '\u202a+62\u00a0812\u20113456\u20117890\u202c',
        '34567890',
      ]) {
        expect(temukan(akun, cari), ['a'], reason: cari);
      }
      expect(temukan(akun, '+60 12-345 6789'), ['b']);
    });

    // Sampai Desember 2026 formulir profil menyimpan nomor seperti yang diketik.
    test('nomor lama yang tersimpan dengan tanda hubung, spasi, atau +62 tetap ditemukan (B7-t02)', () {
      for (final tersimpan in ['0812-3456-7890', '+62 812 3456 7890', '62812-3456-7890']) {
        final akun = [nomor('a', tersimpan), nomor('b', '081200010000'), nomor('c', 'belum punya')];
        for (final cari in ['0812-3456-7890', '+62 812 3456 7890', '081234567890', '34567890', '0812 3456']) {
          expect(temukan(akun, cari), ['a'], reason: '$tersimpan dicari dengan $cari');
        }
      }
    });

    test('nomor yang diketik berspasi dicari utuh, bukan sepotong-sepotong', () {
      final akun = [nomor('a', '081200000001'), nomor('b', '081200010000')];
      expect(temukan(akun, '0812 0000 0001'), ['a']);
    });

    test('angka pendek dan angka di kolom lain tetap pencarian biasa', () {
      final akun = [
        nomor('a', '081234567890', sekolah: 'SMAN 62 Jakarta'),
        nomor('b', '081299990000', nama: 'Budi Contoh', email: '6212345678@kampus.contoh.id'),
      ];
      expect(temukan(akun, '62'), ['a', 'b']);
      expect(temukan(akun, 'SMAN 62'), ['a']);
      expect(temukan(akun, '6212345678'), ['b'], reason: 'nomor induk di email');
      expect(temukan(akun, 'budi 0812'), ['b']);
    });

    test('sekolah bernomor: orang dari sekolah lain tidak ikut karena angka di email atau nomornya', () {
      final akun = [
        nomor('a', '081234567890', nama: 'Budi', email: 'budi2009@gmail.com', sekolah: 'SMA Negeri 1 Gresik'),
        nomor('b', '081355555555', nama: 'Siti', email: 'siti@gmail.com', sekolah: 'SMA Negeri 2 Gresik'),
      ];
      expect(temukan(akun, 'SMA Negeri 2 Gresik'), ['b']);
      expect(temukan(akun, 'SMA Negeri 1 Gresik'), ['a']);
      expect(temukan(akun, 'budi2009'), ['a']);
    });

    test('nama sekolah lengkap tidak menemukan siswa sekolah lain lewat status pendidikannya (B7-u01)', () {
      const akun = [
        Pengguna(uid: 'a', nama: 'Ani', email: 'a@contoh.id', peran: Peran.siswa, jenjang: 'sma', sekolah: 'SMA Negeri 1 Gresik', kota: 'Kabupaten Gresik'),
        Pengguna(uid: 'b', nama: 'Budi', email: 'b@contoh.id', peran: Peran.siswa, jenjang: 'sma', sekolah: 'SMK Negeri 1 Cerme', kota: 'Kabupaten Gresik'),
      ];
      expect(temukan(akun, 'sma negeri 1 gresik'), ['a']);
      expect(temukan(akun, 'budi sma'), isEmpty, reason: 'sekolahnya SMK');
      expect(temukan(akun, 'budi gresik'), ['b'], reason: 'nama dan kota tetap boleh digabung');
      // Status pendidikan yang ditulis sendiri tetap menemukan semuanya.
      expect(temukan(akun, 'siswa sma'), ['a', 'b']);
      expect(temukan(akun, 'SMA'), ['a', 'b']);
    });

    test('Instagram dengan atau tanpa @; @ di tengah email tidak berubah', () {
      const akun = [
        Pengguna(uid: 'a', nama: 'Siti Aminah', email: 'siti@uji.test', peran: Peran.siswa, instagram: 'siti.aminah'),
        Pengguna(uid: 'b', nama: 'Budi Aminah', email: 'budi@gmail.com', peran: Peran.siswa, instagram: 'budi.a'),
      ];
      expect(temukan(akun, '@siti.aminah'), ['a']);
      expect(temukan(akun, ' @Siti.Aminah '), ['a']);
      expect(temukan(akun, 'siti @siti.aminah'), ['a']);
      expect(temukan(akun, 'budi @siti.aminah'), isEmpty, reason: 'kedua kata harus cocok');
      expect(temukan(akun, 'siti@uji.test'), ['a']);
      expect(temukan(akun, '@gmail.com'), ['b']);
    });

    test('kampus dan prodi S1 milik mahasiswa S2 ikut dicari', () {
      const akun = [
        Pengguna(
          uid: 'a',
          nama: 'Rani Contoh',
          email: 'rani@contoh.id',
          peran: Peran.siswa,
          jenjang: 's2',
          s1: Kuliah(kampus: 'Institut Teknologi Sepuluh Nopember', fakultas: 'FTI', prodi: 'Teknik Kimia', tahunMasuk: '2020'),
          s2: Kuliah(kampus: 'Institut Teknologi Bandung', fakultas: 'SBM', prodi: 'Administrasi Bisnis', tahunMasuk: '2025'),
        ),
      ];
      for (final cari in ['sepuluh nopember', 'institut teknologi bandung', 'teknik kimia', 'administrasi bisnis']) {
        expect(temukan(akun, cari), ['a'], reason: cari);
      }
    });

    test('tinggal di luar negeri: kota tinggal dan kota asal sama-sama menemukan', () {
      const akun = [
        Pengguna(uid: 'a', nama: 'Jose', email: 'jose@contoh.id', peran: Peran.siswa, negara: 'Malaysia', kotaLuar: 'Kuala Lumpur', kota: 'Kabupaten Gresik'),
      ];
      for (final cari in ['kuala lumpur', 'gresik', 'malaysia']) {
        expect(temukan(akun, cari), ['a'], reason: cari);
      }
    });

    test('huruf beraksen dan tanpa aksen saling menemukan', () {
      const akun = [
        Pengguna(uid: 'a', nama: 'Jos\u00e9 \u00c1lvarez', email: 'a@contoh.id', peran: Peran.siswa),
        // Huruf ditambah tanda gabung, seperti yang ditempel dari iPhone.
        Pengguna(uid: 'b', nama: 'Jose\u0301 Rizal', email: 'b@contoh.id', peran: Peran.siswa),
        Pengguna(uid: 'c', nama: 'Jose Mourinho', email: 'c@contoh.id', peran: Peran.siswa),
      ];
      expect(temukan(akun, 'jose'), ['a', 'b', 'c']);
      expect(temukan(akun, 'JOS\u00c9'), ['a', 'b', 'c']);
    });
  });

  group('ekspor', () {
    test('nama berkas foto: nomor 4 digit, slug, ekstensi dari tipe', () {
      expect(namaBerkasFotoEkspor(7, 'Siti Aminah, S.Pd.', 'image/jpeg'), 'foto/0007_siti-aminah-s-pd.jpg');
      expect(namaBerkasFotoEkspor(12, '', 'image/png'), 'foto/0012_pengguna.png');
      expect(namaBerkasFotoEkspor(1, 'محمد', 'image/webp'), 'foto/0001_pengguna.webp', reason: 'tanpa huruf Latin');
      expect(namaBerkasFotoEkspor(3, 'a' * 80, 'image/jpeg').length, 'foto/0003_'.length + 40 + '.jpg'.length);
      expect(namaBerkasEksporPengguna(DateTime(2026, 12, 9)), 'data-pengguna-2026-12-09.zip');
    });

    test('nama berkas foto: huruf beraksen menjadi huruf dasarnya, petik dibuang (A-213)', () {
      // Bentuk utuh, dan huruf ditambah tanda gabung seperti yang ditempel dari iPhone.
      for (final nama in ['Jos\u00e9 \u00c1lvarez \u00d1and\u00fa', 'Jose\u0301 A\u0301lvarez N\u0303andu\u0301']) {
        expect(namaBerkasFotoEkspor(5, nama, 'image/jpeg'), 'foto/0005_jose-alvarez-nandu.jpg');
      }
      expect(namaBerkasFotoEkspor(6, "Nur'aini", 'image/jpeg'), 'foto/0006_nuraini.jpg');
      expect(namaBerkasFotoEkspor(8, '\u00e9' * 45, 'image/jpeg'), 'foto/0008_${'e' * 40}.jpg');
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

    test('pertanyaan dua peran: satu kolom per peran, juga bila id-nya sama (A-213)', () {
      final p = ProgramBimbel(
        id: 'b3',
        jenis: JenisProgram.bimbel,
        judul: 'B3',
        aturanPerPeran: const {
          PeranProgram.peserta: AturanPeran(pertanyaan: [Pertanyaan(id: 'q1', label: 'Surat motivasi')]),
          PeranProgram.tentor: AturanPeran(pertanyaan: [Pertanyaan(id: 'q1', label: 'Pengalaman mengajar')]),
        },
      );
      final g = gabungPengguna(
        [_ani, _budi],
        [
          _daftar('u1', 'b3', peran: 'tentor', data: {'isian': {'q1': {'teks': 'Dua tahun'}}}),
          _daftar('u2', 'b3', data: {'isian': {'q1': {'teks': 'Ingin kuliah'}}}),
        ],
        [p],
      );
      final tambahan = kepalaLembarPendaftaran.length;
      final semua = const FilterPengguna().denganProgram(p);
      final d = lembarEksporPengguna(semua.terapkan(g), semua)[1];
      expect(d.kepala.sublist(tambahan), ['Peserta: Surat motivasi', 'Tentor: Pengalaman mengajar']);
      expect([for (final b in d.baris) [for (final s in b.sublist(tambahan)) s.teks]], [
        ['', 'Dua tahun'],
        ['Ingin kuliah', ''],
      ]);
      final tentor = semua.denganPeran(PeranProgram.tentor);
      final satu = lembarEksporPengguna(tentor.terapkan(g), tentor)[1];
      expect(satu.kepala.sublist(tambahan), ['Pengalaman mengajar'], reason: 'satu peran: tanpa awalan');
      expect(satu.baris.single.last.teks, 'Dua tahun');
    });

    // Dibuka di Excel: kolom angka dan tanggal bisa diurutkan, isi berbaris-baris tidak menyatu, dan kolomnya selebar isinya (A-213).
    group('isi sel di berkasnya (A-213)', () {
      final g = gabungPengguna(
        const [
          Pengguna(uid: 'a', nama: 'Ani', email: 'ani@contoh.id', peran: Peran.siswa, noHp: '081234567890', tanggalLahir: '2008-08-15', tahunLulus: '2027', sekolah: 'SMA Contoh', jenjang: 'sma'),
          Pengguna(uid: 'b', nama: 'Budi', email: 'budi@contoh.id', peran: Peran.siswa, tahunLulus: 'belum tahu', kota: 'Kota Contoh', alamat: 'Jalan yang panjang sekali, sangat panjang, lebih panjang daripada lebar kolom terbesar di lembar ini'),
        ],
        [
          _daftar('a', 'b1', dibuat: DateTime.utc(2026, 12, 24, 13, 7)),
          _daftar('a', 's1', jenis: 'seminar', dibuat: DateTime.utc(2026, 12, 24, 18)),
        ],
        [_bimbel, _seminar],
      );
      late final Archive berkas = ZipDecoder().decodeBytes(buatXlsx(lembarEksporPengguna(g, const FilterPengguna())));
      String isi(String nama) => utf8.decode(berkas.findFile(nama)!.content as List<int>);
      late final String pengguna = isi('xl/worksheets/sheet1.xml');
      late final String pendaftaran = isi('xl/worksheets/sheet2.xml');
      String sel(String lembar, List<String> kepala, String kolom, int baris) {
        final ref = '${hurufKolom(kepala.indexWhere((k) => k.startsWith(kolom)))}$baris';
        return RegExp('<c r="$ref".*?</c>', dotAll: true).firstMatch(lembar)![0]!;
      }

      test('No dan Tahun lulus berupa angka; nomor WhatsApp tetap teks', () {
        expect(sel(pengguna, kepalaLembarPengguna, 'No', 2), '<c r="A2"><v>1</v></c>');
        expect(sel(pengguna, kepalaLembarPengguna, 'No', 3), '<c r="A3"><v>2</v></c>');
        expect(sel(pendaftaran, kepalaLembarPendaftaran, 'No', 3), '<c r="A3"><v>1</v></c>');
        expect(sel(pengguna, kepalaLembarPengguna, 'Tahun lulus', 2), contains('<v>2027</v>'));
        expect(sel(pengguna, kepalaLembarPengguna, 'Tahun lulus', 3), contains('t="inlineStr"'));
        expect(sel(pengguna, kepalaLembarPengguna, 'Nomor WhatsApp', 2), contains('>081234567890</t>'));
      });

      test('tanggal bisa diurutkan sebagai teks, dan jam mendaftar menurut WIB', () {
        expect(sel(pengguna, kepalaLembarPengguna, 'Tanggal lahir', 2), contains('>2008-08-15</t>'));
        expect(sel(pengguna, kepalaLembarPengguna, 'Tanggal lahir', 3), contains('></t>'));
        expect(kepalaLembarPendaftaran.last, 'Mendaftar (WIB)');
        expect(sel(pendaftaran, kepalaLembarPendaftaran, 'Mendaftar', 2), contains('>2026-12-25 01:00</t>'));
        expect(sel(pendaftaran, kepalaLembarPendaftaran, 'Mendaftar', 3), contains('>2026-12-24 20:07</t>'));
      });

      test('hanya sel berbaris-baris yang memakai gaya ketiga', () {
        expect(sel(pengguna, kepalaLembarPengguna, 'Pendaftaran', 2), startsWith('<c r="R2" t="inlineStr" s="2">'));
        expect('s="2"'.allMatches(pengguna).length, 1);
        final gaya = RegExp('<cellXfs count="(\\d+)">(.*?)</cellXfs>').firstMatch(isi('xl/styles.xml'))!;
        expect(gaya[1], '3');
        expect('<xf '.allMatches(gaya[2]!).length, 3);
        expect(gaya[2], endsWith('<alignment vertical="top" wrapText="1"/></xf>'));
      });

      test('lebar kolom menurut isinya, 10 sampai 60, ditulis sebelum baris data', () {
        for (final (lembar, kepala) in [(pengguna, kepalaLembarPengguna), (pendaftaran, kepalaLembarPendaftaran)]) {
          final cols = RegExp('</sheetViews><cols>(.*?)</cols><sheetData>').firstMatch(lembar)![1]!;
          final lebar = [for (final m in RegExp('<col min="(\\d+)" max="(\\d+)" width="(\\d+)" customWidth="1"/>').allMatches(cols)) (m[1], m[2], int.parse(m[3]!))];
          expect([for (final (a, b, _) in lebar) (a, b)], [for (var i = 1; i <= kepala.length; i++) ('$i', '$i')]);
          int kolom(String nama) => lebar[kepala.indexOf(nama)].$3;
          expect(kolom('No'), 10);
          expect([for (final (_, _, n) in lebar) n], everyElement(inInclusiveRange(10, 60)));
          if (kepala != kepalaLembarPengguna) continue;
          expect(kolom('Email'), 'budi@contoh.id'.length + 2);
          expect(kolom('Alamat'), 60);
          expect(kolom('Pendaftaran'), 'Seminar Ayo Kuliah · Seminar · Diterima'.length + 2, reason: 'baris terpanjang di dalam sel, bukan seluruh isinya');
        }
      });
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
