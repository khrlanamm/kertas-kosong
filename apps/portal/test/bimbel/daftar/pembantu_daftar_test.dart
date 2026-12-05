import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextSelection;
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/teks_persetujuan.dart';
import 'package:portal/data/model.dart' show Minat, Peran, Pengguna, Wali;
import 'package:portal/halaman/bimbel/daftar/form/isian_form.dart';
import 'package:portal/halaman/bimbel/daftar/form/penyedia_daftar.dart';
import 'package:portal/util/bimbel/draf_form.dart';
import 'package:portal/widget/validasi_akun.dart';

import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';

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
}

IsianForm _peserta({DateTime? sekarang, Pengguna? akun}) =>
    IsianForm(peran: PeranProgram.peserta, seminar: false, sekarang: () => sekarang ?? DateTime.utc(2027, 2, 1, 5), akun: akun);

Pengguna _akun({
  String nama = '',
  String noHp = '',
  String alamat = '',
  String kota = '',
  String sekolah = '',
  String kelas = '',
  List<Minat> minat = const [],
  String tanggalLahir = '',
  String eligibleSnbp = '',
  String nomorSnbp = '',
  Wali? wali,
}) => Pengguna(
  uid: 'u',
  nama: nama,
  email: 'rani@contoh.id',
  peran: Peran.siswa,
  noHp: noHp,
  alamat: alamat,
  kota: kota,
  sekolah: sekolah,
  kelas: kelas,
  minat: minat,
  tanggalLahir: tanggalLahir,
  eligibleSnbp: eligibleSnbp,
  nomorSnbp: nomorSnbp,
  wali: wali,
);

void main() {
  group('draf_form', () {
    test('kunci memuat uid, program, dan peran', () {
      expect(kunciDrafForm(uid: 'u1', programId: 'p1', peran: 'tentor'), 'draf-daftar/u1/p1/tentor');
    });

    test('penyimpan yang melempar tidak pernah membuat pemanggil melempar', () {
      final rusak = _PenyimpanRusak();
      expect(bacaDrafForm(rusak, 'k'), isNull);
      expect(() => tulisDrafForm(rusak, 'k', {'a': 1}), returnsNormally);
      expect(() => hapusDrafForm(rusak, 'k'), returnsNormally);
      expect(() => hapusSemuaDrafForm(rusak), returnsNormally);
    });

    test('baca: kosong, bukan JSON, dan bukan peta dibaca sebagai tidak ada', () {
      final m = PenyimpanDrafMemori({'a': '', 'b': 'bukan json', 'c': '[1,2]', 'd': '{"v":1}'});
      expect(bacaDrafForm(m, 'a'), isNull);
      expect(bacaDrafForm(m, 'b'), isNull);
      expect(bacaDrafForm(m, 'c'), isNull);
      expect(bacaDrafForm(m, 'd'), {'v': 1});
      expect(bacaDrafForm(m, 'tidak-ada'), isNull);
    });

    test('tulis lalu baca kembali, lalu hapus', () {
      final m = PenyimpanDrafMemori();
      tulisDrafForm(m, 'k', {'v': 1, 'teks': {'nama': 'Rani'}});
      expect(bacaDrafForm(m, 'k'), {'v': 1, 'teks': {'nama': 'Rani'}});
      hapusDrafForm(m, 'k');
      expect(bacaDrafForm(m, 'k'), isNull);
    });
  });

  group('TeksPersetujuan', () {
    test('versi sama persis dengan kontrak dan tautan privasi di website', () {
      expect(TeksPersetujuan.versi, Kontrak.versiKebijakan);
      expect(TeksPersetujuan.urlPrivasi, endsWith('/privasi'));
      expect(TeksPersetujuan.urlPrivasi, startsWith('https://'));
      expect(TeksPersetujuan.urlPrivasiTampil, isNot(startsWith('https://')));
      expect(TeksPersetujuan.catatanVersi, contains(Kontrak.versiKebijakan));
    });

    test('rekaman menyebut wajah, suara, dan semua akun yang masuk', () {
      for (final t in [TeksPersetujuan.pesertaRekaman, TeksPersetujuan.stafRekaman, TeksPersetujuan.waliRekaman]) {
        expect(t, contains('semua akun yang masuk ke portal ini'));
      }
      expect(TeksPersetujuan.pesertaRekaman, contains('Wajah dan suaraku'));
      expect(TeksPersetujuan.pesertaData, contains('hanya panitia'));
    });

    test('nama tampil mengikuti mode dan menyebut perubahannya', () {
      final singkat = TeksPersetujuan.namaTampilPeserta(TampilNama.singkat, 'Muhammad Rizky Pratama');
      final lengkap = TeksPersetujuan.namaTampilPeserta(TampilNama.lengkap, 'Muhammad Rizky Pratama');
      expect(singkat, contains('"Muhammad R."'));
      expect(lengkap, contains('"Muhammad Rizky Pratama"'));
      expect(singkat, contains('Panitia bisa mengubah'));
      expect(TeksPersetujuan.namaTampilPeserta(TampilNama.singkat, ''), contains('"Siti A."'));
    });
  });

  group('keadaan jendela peran', () {
    test('menurut jam: belum dibuka, dibuka, ditutup', () {
      final p = programDaftar();
      expect(keadaanPeran(p, PeranProgram.tentor, waktuSebelumBuka), KeadaanPeran.belumBuka);
      expect(keadaanPeran(p, PeranProgram.tentor, waktuBuka), KeadaanPeran.dibuka);
      expect(keadaanPeran(p, PeranProgram.tentor, waktuSesudahTutup), KeadaanPeran.ditutup);
    });

    test('penuh bila penghitung mencapai kuota, hanya saat jendela dibuka', () {
      final penuh = programJendela(tentorTerisi: 14);
      expect(keadaanPeran(penuh, PeranProgram.tentor, waktuBuka), KeadaanPeran.penuh);
      expect(keadaanPeran(penuh, PeranProgram.tentor, waktuSesudahTutup), KeadaanPeran.ditutup);
      expect(keadaanPeran(programJendela(tentorTerisi: 13), PeranProgram.tentor, waktuBuka), KeadaanPeran.dibuka);
    });

    test('belum diatur untuk peran tanpa periode', () {
      final p = ProgramBimbel.dariMap('x', {'jenis': 'bimbel', 'status': 'terbit'});
      expect(keadaanPeran(p, PeranProgram.tentor, waktuBuka), KeadaanPeran.belumDiatur);
      expect(teksKeadaanPeran(p, PeranProgram.tentor, waktuBuka), 'Belum dibuka.');
      expect(teksKuota(p, PeranProgram.tentor), '');
    });

    test('teks kuota dan ringkasan struktur', () {
      final p = programDaftar();
      expect(teksKuota(p, PeranProgram.peserta), 'Kuota 200 orang, tersisa 200.');
      expect(ringkasanStruktur(p), '2 kelas, 7 mapel, 3 fase');
      expect(ringkasanStruktur(ProgramBimbel.dariMap('x', {})), '');
    });

    test('programBimbelTerbuka menyaring jenis, status, dan program yang sudah berakhir', () {
      final daftar = programBimbelTerbuka(
        [programDaftar(), seminarDaftar(), programDaftar(id: 'draf', timpa: {'status': 'draf'}), programDaftar(id: 'selesai', timpa: {'status': 'selesai'})],
        waktuBuka,
      );
      expect([for (final p in daftar) p.id], [idProgramContoh]);
      // Lewat `berakhir` (26 April 2027): tidak lagi tampil.
      expect(programBimbelTerbuka([programDaftar()], DateTime.utc(2027, 5, 1)), isEmpty);
    });

    test('program uji hanya tampil bila diminta (admin)', () {
      final uji = programDaftar(id: 'prog-uji', timpa: {'uji': true, 'judul': '[UJI] Percobaan'});
      expect([for (final p in programBimbelTerbuka([programDaftar(), uji], waktuBuka)) p.id], [idProgramContoh]);
      expect([for (final p in programBimbelTerbuka([programDaftar(), uji], waktuBuka, sertakanUji: true)) p.id], unorderedEquals([idProgramContoh, 'prog-uji']));
      expect(programBimbelTerbuka([uji], waktuBuka), isEmpty);
    });
  });

  group('validasi_akun (dipakai bersama Profil dan formulir pendaftaran)', () {
    final sekarang = DateTime.utc(2027, 2, 1, 5);

    test('usia dari tanggal UTC jam server dan batas tanggal lahir sama dengan server', () {
      expect(usiaPada('2009-02-01', sekarang), 18);
      expect(usiaPada('2009-02-02', sekarang), 17);
      expect(usiaPada('', sekarang), isNull);
      expect(usiaPada('2009-02-30', sekarang), isNull);
      expect(cekTanggalLahir('', sekarang), 'Tanggal lahir wajib diisi.');
      expect(cekTanggalLahir('2009-02-30', sekarang), 'Tanggal lahir tidak valid.');
      expect(cekTanggalLahir('2020-01-01', sekarang), 'Tanggal lahir tidak valid.');
      expect(cekTanggalLahir('1990-01-01', sekarang), 'Tanggal lahir tidak valid.');
      expect(cekTanggalLahir('2005-06-07', sekarang), isNull);
    });

    test('nomor HP, alamat (batas bimbel dan seminar), dan kolom wajib', () {
      expect(cekNoHp('+62 812-3456-7890'), isNull);
      expect(cekNoHp('12345'), 'Nomor HP tidak valid.');
      expect(bentukNoHp('+62 812-3456-7890'), '081234567890');
      expect(bentukNoHp(' 12345 '), '12345');
      expect(cekAlamat('Jl. Mawar'), 'Alamat minimal 10 karakter.');
      expect(cekAlamat('Jl. Mawar', seminar: true), isNull);
      expect(cekNama(' '), 'Nama wajib diisi.');
      expect(cekKota(''), 'Kota wajib diisi.');
      expect(cekSekolah(''), 'Asal sekolah wajib diisi.');
      expect(cekKelas(''), 'Kelas wajib diisi.');
    });

    test('minat: minimal satu, tiap baris lengkap; baris tidak wajib boleh kosong tetapi tidak setengah', () {
      expect(cekMinat(const []), 'Isi minimal satu pilihan jurusan dan kampus.');
      expect(cekMinat(const [Minat('', '')]), 'Isi minimal satu pilihan jurusan dan kampus.');
      expect(cekMinat(const [Minat('UNAIR', '')]), 'Setiap pilihan harus berisi jurusan dan kampus.');
      expect(cekMinat(const [Minat('UNAIR', 'Kedokteran'), Minat('', '')]), isNull);
      expect(cekMinatKampus('', ''), isNull);
      expect(cekMinatKampus('', 'Kedokteran'), 'Isi kampusnya.');
      expect(cekMinatJurusan('UNAIR', ''), 'Isi jurusannya.');
      expect(cekMinatJurusan('', '', wajib: true), 'Jurusan wajib diisi.');
    });

    test('SNBP dan wali', () {
      expect(cekEligible('ya'), isNull);
      expect(cekEligible('mungkin'), 'Pilih status eligible SNBP sekolahmu.');
      expect(cekNomorSnbp('tidak', ''), isNull);
      expect(cekNomorSnbp('ya', ''), 'Isi nomor pendaftaran SNBP (5-30 karakter angka/huruf).');
      expect(cekNomorSnbp('ya', 'AB 123 45'), isNull);
      expect(normalNomorSnbp('AB 123 45'), 'AB12345');
      expect(cekNamaWali(''), 'Nama orang tua atau wali wajib diisi untuk peserta di bawah 18 tahun.');
      expect(cekNamaWali('', wajib: false), isNull);
      expect(cekHpWali('', wajib: false), isNull);
      expect(cekHpWali('123', wajib: false), 'Nomor HP orang tua atau wali tidak valid. Gunakan format 08xxxxxxxxxx.');
      expect(cekHubunganWali('', wajib: false), isNull);
      expect(cekHubunganWali('', ), 'Hubungan dengan peserta wajib diisi.');
      expect(cekHubunganWali('x' * (Kontrak.batasWaliHubunganMaks + 1), wajib: false), startsWith('Hubungan wali terlalu panjang'));
    });
  });

  group('IsianForm', () {
    test('usia dihitung dari tanggal lahir di profil menurut tanggal UTC jam server', () {
      final f = _peserta(sekarang: DateTime.utc(2027, 2, 1, 5), akun: _akun(tanggalLahir: '2009-02-01'));
      expect(f.usia(), 18);
      expect(f.perluWali, isFalse);
      f.akun = _akun(tanggalLahir: '2009-02-02');
      expect(f.usia(), 17);
      expect(f.perluWali, isTrue);
      // 18 tahun menurut WIB (sudah 2 Februari pukul 06.00 WIB), tetapi masih 1 Februari UTC: server menganggap 17.
      final tengahMalam = _peserta(sekarang: DateTime.utc(2027, 2, 1, 23), akun: _akun(tanggalLahir: '2009-02-02'));
      expect(tengahMalam.perluWali, isTrue);
      f.dispose();
      tengahMalam.dispose();
    });

    test('tanggal lahir kosong atau tidak sah: tidak ada wali, tetapi galat tanggal', () {
      final f = _peserta(akun: _akun());
      expect(f.usia(), isNull);
      expect(f.perluWali, isFalse);
      expect(f.galatAkun(KolomAkun.tanggalLahir), 'Tanggal lahir belum diisi di profil.');
      f.akun = _akun(tanggalLahir: '2009-02-30');
      expect(f.galatAkun(KolomAkun.tanggalLahir), 'Tanggal lahir tidak valid.');
      f.akun = _akun(tanggalLahir: '2005-06-07');
      expect(f.galatAkun(KolomAkun.tanggalLahir), isNull);
      f.dispose();
    });

    test('tanpa profil: semua kolom akun belum diisi, tanpa melempar', () {
      final f = _peserta();
      expect(f.nama, isEmpty);
      expect(f.akunBelumLengkap, isTrue);
      expect(f.galatAkun(KolomAkun.nama), 'Nama lengkap belum diisi di profil.');
      f.dispose();
    });

    test('ringkasan galat peserta dengan profil kosong memuat pesan "belum diisi di profil" dan galat isian', () {
      final f = _peserta(akun: _akun())..fotoAkunBelumAda = true;
      final g = f.ringkasanGalat();
      expect(g, containsAll([
        'Nama lengkap belum diisi di profil.',
        'Nomor HP/WhatsApp belum diisi di profil.',
        'Alamat lengkap belum diisi di profil.',
        'Kota/kabupaten belum diisi di profil.',
        'Asal sekolah belum diisi di profil.',
        'Kelas belum diisi di profil.',
        'Minat jurusan dan kampus belum diisi di profil.',
        'Tanggal lahir belum diisi di profil.',
        'Status eligible SNBP belum diisi di profil.',
        'Foto formal belum ada di profil.',
        'Surat motivasi minimal 100 karakter.',
        'Semua persetujuan wajib dicentang.',
      ]));
      // Nomor SNBP dan wali hanya diminta bila berlaku.
      expect(g.any((x) => x.contains('SNBP belum') && x.startsWith('Nomor')), isFalse);
      expect(g.any((x) => x.contains('wali belum')), isFalse);
      f.dispose();
    });

    test('kolom akun terisi tetapi tidak sah memakai pesan validator bersama', () {
      final f = _peserta(akun: _akun(noHp: '123', alamat: 'Jl. A', minat: const [Minat('UNAIR', '')], eligibleSnbp: 'ya', nomorSnbp: '1'));
      expect(f.galatAkun(KolomAkun.noHp), 'Nomor HP tidak valid.');
      expect(f.galatAkun(KolomAkun.alamat), 'Alamat minimal 10 karakter.');
      expect(f.galatAkun(KolomAkun.minat), 'Setiap pilihan harus berisi jurusan dan kampus.');
      expect(f.kolomAkun, contains(KolomAkun.nomorSnbp));
      expect(f.galatAkun(KolomAkun.nomorSnbp), 'Isi nomor pendaftaran SNBP (5-30 karakter angka/huruf).');
      f.dispose();
    });

    test('foto formal: hanya "belum ada dan tidak bisa diadopsi" yang menghalangi, dan tidak untuk seminar', () {
      final f = _peserta(akun: _akun());
      expect(f.cekFotoAkun(), isNull);
      f.fotoAkunBelumAda = true;
      expect(f.cekFotoAkun(), 'Foto formal belum ada di profil.');
      final seminar = IsianForm(peran: PeranProgram.peserta, seminar: true, sekarang: () => waktuBuka)..fotoAkunBelumAda = true;
      expect(seminar.cekFotoAkun(), isNull);
      f.dispose();
      seminar.dispose();
    });

    test('tampilan nilai akun: tanggal, SNBP, dan minat dalam kata-kata; kosong tetap kosong', () async {
      await siapkanLokal();
      final f = _peserta(
        akun: _akun(tanggalLahir: '2005-01-20', eligibleSnbp: 'ya', noHp: '+62 812-3456-7890', minat: const [Minat('UNAIR', 'Kedokteran'), Minat('ITS', 'Informatika')]),
      );
      expect(f.tampilAkun(KolomAkun.tanggalLahir), '20 Januari 2005');
      expect(f.tampilAkun(KolomAkun.eligibleSnbp), 'Ya, eligible SNBP');
      expect(f.tampilAkun(KolomAkun.noHp), '081234567890');
      expect(f.tampilAkun(KolomAkun.minat), 'Kedokteran, UNAIR\nInformatika, ITS');
      expect(f.tampilAkun(KolomAkun.kota), isEmpty);
      f.dispose();
    });

    test('buatPeserta dari profil: nomor HP dinormalkan, wali hanya bila di bawah 18, kunci opsional kosong tidak ikut', () {
      final dasar = _akun(
        nama: '  Rani Contoh ',
        noHp: '+62 812-3456-7890',
        alamat: 'Jalan Contoh Nomor 1',
        kota: 'Kota Contoh',
        sekolah: 'SMA Contoh',
        kelas: 'Kelas XII',
        minat: const [Minat('UNAIR', 'Kedokteran'), Minat('', '')],
        tanggalLahir: '2005-01-20',
        eligibleSnbp: 'tidak',
        nomorSnbp: '12345',
        wali: const Wali('Ibu Contoh', '0812 9876 5432', 'Ibu'),
      );
      final f = _peserta(akun: dasar);
      f.motivasi.text = motivasiSah;
      f.setujuData = f.setujuRekaman = f.setujuKontrak = true;
      final dewasa = f.buatPeserta();
      expect(dewasa.nama, 'Rani Contoh');
      expect(dewasa.noHp, '081234567890');
      expect(dewasa.wali, isNull);
      expect(dewasa.nomorSnbp, isEmpty, reason: 'nomor SNBP hanya dikirim bila eligible');
      expect(dewasa.keMap().containsKey('wali'), isFalse);
      expect(dewasa.keMap().containsKey('tambahan'), isFalse);
      expect(dewasa.minat.single, isA<Minat>());
      expect(dewasa.setuju.versi, Kontrak.versiKebijakan);
      expect(dewasa.setuju.waliRekaman, isNull);

      f.akun = _akun(
        nama: 'Rani',
        noHp: '081234567890',
        alamat: 'Jalan Contoh Nomor 1',
        kota: 'Kota',
        sekolah: 'SMA',
        kelas: 'Kelas XII',
        minat: const [Minat('UNAIR', 'Kedokteran')],
        tanggalLahir: '2010-05-17',
        eligibleSnbp: 'tidak',
        wali: const Wali('Ibu Contoh', '0812 9876 5432', 'Ibu'),
      );
      f.setujuWaliRekaman = f.setujuWaliFoto = true;
      final anak = f.buatPeserta();
      expect(anak.wali?.noHp, '081298765432');
      expect(anak.wali?.hubungan, 'Ibu');
      expect(anak.setuju.waliRekaman, isTrue);
      expect(anak.setuju.waliFoto, isTrue);
      f.dispose();
    });

    test('draf: hanya jawaban program, bolak-balik tanpa data akun, foto, dan persetujuan', () {
      final a = _peserta(akun: _akun(nama: 'Rani'));
      a.motivasi.text = 'Surat';
      a.jawaban('asal').text = 'Teman';
      a.pertanyaan = const [Pertanyaan(id: 'asal', label: 'Asal', wajib: false, maks: 100)];
      a.setujuData = true;
      final draf = a.keDraf();
      expect(draf.toString().contains('setuju'), isFalse);
      expect(draf.toString().contains('Rani'), isFalse);
      expect((draf['teks'] as Map).containsKey('nama'), isFalse);
      expect(draf.containsKey('minat'), isFalse);

      final b = _peserta()..pertanyaan = const [Pertanyaan(id: 'asal', label: 'Asal', wajib: false, maks: 100)];
      expect(b.daripadaDraf(draf), isTrue);
      expect(b.motivasi.text, 'Surat');
      expect(b.jawaban('asal').text, 'Teman');
      expect(b.setujuData, isFalse);
      a.dispose();
      b.dispose();
    });

    test('draf lama berisi data akun: kuncinya diabaikan tanpa galat', () {
      final f = _peserta(akun: _akun(nama: 'Profil'));
      final ada = f.daripadaDraf({
        'v': 1,
        'teks': {'nama': 'Dari Draf', 'noHp': '089999999999', 'motivasi': 'Surat lama'},
        'minat': [
          {'kampus': 'UNAIR', 'jurusan': 'Hukum'},
        ],
        'pilih': {'kelasSekolah': 'Kelas XI', 'tanggalLahir': '2011-01-01', 'eligible': 'ya'},
      });
      expect(ada, isTrue);
      expect(f.motivasi.text, 'Surat lama');
      expect(f.nama, 'Profil');
      expect(f.tanggalLahir, isEmpty);
      expect(f.perluWali, isFalse);
      f.dispose();
    });

    test('draf rusak, berversi lain, atau hanya berisi data akun tidak memulihkan apa pun dan tidak melempar', () {
      final f = _peserta();
      expect(f.daripadaDraf({'v': 2, 'teks': {'motivasi': 'X'}}), isFalse);
      expect(f.daripadaDraf({'v': 1, 'teks': 'bukan peta', 'minat': 'x', 'pilih': 3, 'tambahan': 4}), isFalse);
      expect(f.daripadaDraf({'v': 1, 'teks': {'nama': 'X', 'motivasi': 5}, 'pilih': {'tanggalLahir': '2005-02-31', 'eligible': 'mungkin'}}), isFalse);
      expect(f.motivasi.text, isEmpty);
      f.dispose();
    });

    test('draf staf memulihkan mapel dan membuang yang lebih dari tiga', () {
      final f = IsianForm(peran: PeranProgram.tentor, seminar: false, sekarang: () => waktuBuka);
      final ada = f.daripadaDraf({
        'v': 1,
        'teks': {'kampus': 'UNAIR', 'angkatan': '2023'},
        'pilih': {
          'pilihanMapel': ['pu', 'pk', 'pm', 'lbi'],
        },
      });
      expect(ada, isTrue);
      expect(f.kampus.text, 'UNAIR');
      expect(f.pilihanMapel, ['pu', 'pk', 'pm']);
      f.dispose();
    });

    test('pilih mapel: batas tiga dan tanpa duplikat', () {
      final f = IsianForm(peran: PeranProgram.fasilitator, seminar: false, sekarang: () => waktuBuka);
      for (final id in ['pu', 'pk', 'pm', 'lbi', 'pu']) {
        f.pilihMapel(id, true);
      }
      expect(f.pilihanMapel, ['pu', 'pk', 'pm']);
      f.pilihMapel('pk', false);
      expect(f.pilihanMapel, ['pu', 'pm']);
      f.dispose();
    });

    test('pendengar: perubahan teks memberi tahu, tetapi perubahan kursor tanpa teks baru tidak', () {
      final f = _peserta()..mulaiPantau();
      var n = 0;
      f.addListener(() => n++);
      f.motivasi.text = 'A';
      expect(n, 1);
      f.motivasi.selection = const TextSelection.collapsed(offset: 0);
      expect(n, 1);
      f.motivasi.text = 'AB';
      expect(n, 2);
      f.dispose();
    });
  });
}
