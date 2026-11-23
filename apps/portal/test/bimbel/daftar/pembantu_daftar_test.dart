import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextSelection;
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/teks_persetujuan.dart';
import 'package:portal/data/model.dart' show Minat;
import 'package:portal/halaman/bimbel/daftar/form/isian_form.dart';
import 'package:portal/halaman/bimbel/daftar/form/penyedia_daftar.dart';
import 'package:portal/util/bimbel/draf_form.dart';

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

IsianForm _peserta({DateTime? sekarang}) => IsianForm(peran: PeranProgram.peserta, seminar: false, sekarang: () => sekarang ?? DateTime.utc(2027, 2, 1, 5));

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

  group('IsianForm', () {
    test('usia dihitung dari tanggal UTC jam server (sama atau lebih ketat daripada WIB)', () {
      final f = _peserta(sekarang: DateTime.utc(2027, 2, 1, 5));
      f.tanggalLahir = '2009-02-01';
      expect(f.usia(), 18);
      expect(f.perluWali, isFalse);
      f.tanggalLahir = '2009-02-02';
      expect(f.usia(), 17);
      expect(f.perluWali, isTrue);
      // 18 tahun menurut WIB (sudah 2 Februari pukul 06.00 WIB), tetapi masih 1 Februari UTC: server menganggap 17.
      final tengahMalam = _peserta(sekarang: DateTime.utc(2027, 2, 1, 23));
      tengahMalam.tanggalLahir = '2009-02-02';
      expect(tengahMalam.perluWali, isTrue);
      f.dispose();
      tengahMalam.dispose();
    });

    test('tanggal lahir kosong atau tidak sah: tidak ada wali, tetapi galat tanggal', () {
      final f = _peserta();
      expect(f.usia(), isNull);
      expect(f.perluWali, isFalse);
      expect(f.cekTanggalLahir(), 'Tanggal lahir wajib diisi.');
      f.tanggalLahir = '2009-02-30';
      expect(f.cekTanggalLahir(), 'Tanggal lahir tidak valid.');
      f.tanggalLahir = '2020-01-01';
      expect(f.cekTanggalLahir(), 'Tanggal lahir tidak valid.');
      f.tanggalLahir = '2005-06-07';
      expect(f.cekTanggalLahir(), isNull);
      f.dispose();
    });

    test('ringkasan galat peserta kosong memuat semua pesan server yang relevan', () {
      final f = _peserta()..fotoWajib = true;
      final g = f.ringkasanGalat();
      expect(g, contains('Foto formal belum diunggah.'));
      expect(g, contains('Nama wajib diisi.'));
      expect(g, contains('Nomor HP tidak valid.'));
      expect(g, contains('Alamat minimal 10 karakter.'));
      expect(g, contains('Kota wajib diisi.'));
      expect(g, contains('Asal sekolah wajib diisi.'));
      expect(g, contains('Isi minimal satu pilihan jurusan dan kampus.'));
      expect(g, contains('Tanggal lahir wajib diisi.'));
      expect(g, contains('Pilih status eligible SNBP sekolahmu.'));
      expect(g, contains('Surat motivasi minimal 100 karakter.'));
      expect(g, contains('Semua persetujuan wajib dicentang.'));
      f.dispose();
    });

    test('minat setengah terisi ditolak; kosong semua juga', () {
      final f = _peserta();
      expect(f.cekMinatSemua(), 'Isi minimal satu pilihan jurusan dan kampus.');
      f.minat.first.kampus.text = 'UNAIR';
      expect(f.cekMinatSemua(), 'Setiap pilihan harus berisi jurusan dan kampus.');
      expect(f.cekMinatJurusan(0), 'Jurusan wajib diisi.');
      f.minat.first.jurusan.text = 'Kedokteran';
      expect(f.cekMinatSemua(), isNull);
      f.tambahMinat();
      f.tambahMinat();
      f.tambahMinat();
      expect(f.minat, hasLength(Kontrak.batasMinatMaks));
      f.hapusMinat(2);
      f.hapusMinat(1);
      f.hapusMinat(0);
      expect(f.minat, hasLength(1));
      f.dispose();
    });

    test('buatPeserta: nomor HP dinormalkan, wali hanya bila di bawah 18, kunci opsional kosong tidak ikut', () {
      final f = _peserta();
      f.nama.text = '  Rani   Contoh ';
      f.noHp.text = '+62 812-3456-7890';
      f.alamat.text = 'Jalan Contoh Nomor 1';
      f.kota.text = 'Kota Contoh';
      f.sekolah.text = 'SMA Contoh';
      f.kelasSekolah = 'Kelas XII';
      f.minat.first.kampus.text = 'UNAIR';
      f.minat.first.jurusan.text = 'Kedokteran';
      f.tanggalLahir = '2005-01-20';
      f.eligible = 'tidak';
      f.motivasi.text = motivasiSah;
      f.setujuData = f.setujuRekaman = f.setujuKontrak = true;
      final dewasa = f.buatPeserta();
      expect(dewasa.noHp, '081234567890');
      expect(dewasa.wali, isNull);
      expect(dewasa.keMap().containsKey('wali'), isFalse);
      expect(dewasa.keMap().containsKey('tambahan'), isFalse);
      expect(dewasa.minat.single, isA<Minat>());
      expect(dewasa.setuju.versi, Kontrak.versiKebijakan);
      expect(dewasa.setuju.waliRekaman, isNull);

      f.tanggalLahir = '2010-05-17';
      f.namaWali.text = 'Ibu Contoh';
      f.hpWali.text = '0812 9876 5432';
      f.hubunganWali.text = 'Ibu';
      f.setujuWaliRekaman = f.setujuWaliFoto = true;
      final anak = f.buatPeserta();
      expect(anak.wali?.noHp, '081298765432');
      expect(anak.setuju.waliRekaman, isTrue);
      expect(anak.setuju.waliFoto, isTrue);
      f.dispose();
    });

    test('draf: bolak-balik tanpa foto dan tanpa persetujuan', () {
      final a = _peserta();
      a.nama.text = 'Rani';
      a.motivasi.text = 'Surat';
      a.minat.first.kampus.text = 'UNAIR';
      a.minat.first.jurusan.text = 'Hukum';
      a.kelasSekolah = 'Kelas XI';
      a.tanggalLahir = '2006-03-04';
      a.eligible = 'belumTahu';
      a.setujuData = true;
      final draf = a.keDraf();
      expect(draf.toString().contains('setuju'), isFalse);

      final b = _peserta();
      expect(b.daripadaDraf(draf), isTrue);
      expect(b.nama.text, 'Rani');
      expect(b.motivasi.text, 'Surat');
      expect(b.minat.first.kampus.text, 'UNAIR');
      expect(b.kelasSekolah, 'Kelas XI');
      expect(b.tanggalLahir, '2006-03-04');
      expect(b.eligible, 'belumTahu');
      expect(b.setujuData, isFalse);
      expect(b.foto, isNull);
      a.dispose();
      b.dispose();
    });

    test('draf rusak atau berversi lain tidak memulihkan apa pun dan tidak melempar', () {
      final f = _peserta();
      expect(f.daripadaDraf({'v': 2, 'teks': {'nama': 'X'}}), isFalse);
      expect(f.daripadaDraf({'v': 1, 'teks': 'bukan peta', 'minat': 'x', 'pilih': 3}), isFalse);
      expect(f.daripadaDraf({'v': 1, 'teks': {'nama': 5}, 'pilih': {'tanggalLahir': '2005-02-31', 'eligible': 'mungkin'}}), isFalse);
      expect(f.nama.text, isEmpty);
      expect(f.tanggalLahir, isNull);
      expect(f.eligible, isNull);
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
      f.nama.text = 'A';
      expect(n, 1);
      f.nama.selection = const TextSelection.collapsed(offset: 0);
      expect(n, 1);
      f.nama.text = 'AB';
      expect(n, 2);
      f.dispose();
    });
  });
}
