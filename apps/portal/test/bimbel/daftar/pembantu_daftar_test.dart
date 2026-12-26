import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextSelection;
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show PendaftarProgram;
import 'package:portal/data/bimbel/model_kabar.dart' show OpsiKabar;
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/teks_persetujuan.dart';
import 'package:portal/data/model.dart' show Pendaftar, Pengguna, StatusPendaftar;
import 'package:portal/halaman/bimbel/daftar/form/isian_form.dart';
import 'package:portal/halaman/bimbel/daftar/form/penyedia_daftar.dart';
import 'package:portal/layanan/bimbel/hasil_fungsi.dart' show BerkasKirimKabar;
import 'package:portal/util/bimbel/draf_form.dart';
import 'package:portal/util/profil.dart' show teksJenjang;

import '../bantu/bantu_seminar.dart' show idSeminar, pendaftaranSemuaJenjang, sekarangSeminar, seminarBelumAbsen, seminarContoh;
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

  @override
  List<String> kunciBerawalan(String awalan) => throw StateError('diblokir');
}

IsianForm _peserta({DateTime? sekarang, Pengguna? akun}) =>
    IsianForm(peran: PeranProgram.peserta, seminar: false, sekarang: () => sekarang ?? DateTime.utc(2027, 2, 1, 5), akun: akun);

const Pertanyaan _asal = Pertanyaan(id: 'asal', label: 'Asal', wajib: false, maks: 100);

/// Seminar contoh ber-id [id] yang dibuat pada tanggal [dibuat] Desember 2026; pendaftarannya dibuka pada [waktuBuka].
ProgramBimbel _seminar(String id, {required int dibuat, String status = 'terbit'}) {
  final kasus = kasusSah('program').firstWhere((k) => k.nama.startsWith('seminar'));
  return ProgramBimbel.dariMap(id, {...kasus.data, 'pendaftaran': pendaftaranSemuaJenjang, 'status': status, 'dibuat': DateTime.utc(2026, 12, dibuat)});
}

Pendaftar _pendaftaranSaya(String programId, StatusPendaftar status, {bool hadir = false}) =>
    Pendaftar(uid: uidPesertaContoh, programId: programId, email: 'rani@contoh.id', status: status, data: penggunaLengkap(), sudahHadir: hadir);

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
      for (final t in [TeksPersetujuan.pesertaRekaman, TeksPersetujuan.stafRekaman, TeksPersetujuan.izinOrangTua]) {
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

    test('kuota penuh tidak membatasi yang sudah terdaftar, hanya periodenya (sama dengan server)', () {
      final penuh = programJendela(tentorTerisi: 14);
      expect(keadaanPeran(penuh, PeranProgram.tentor, waktuBuka, baru: false), KeadaanPeran.dibuka);
      expect(keadaanPeran(penuh, PeranProgram.tentor, waktuSesudahTutup, baru: false), KeadaanPeran.ditutup);
    });

    test('belum diatur untuk peran tanpa periode', () {
      final p = ProgramBimbel.dariMap('x', {'jenis': 'bimbel', 'status': 'terbit'});
      expect(keadaanPeran(p, PeranProgram.tentor, waktuBuka), KeadaanPeran.belumDiatur);
      expect(teksKeadaanPeran(p, PeranProgram.tentor, waktuBuka), 'Belum dibuka.');
      expect(teksKuota(p, PeranProgram.tentor), '');
    });

    test('bimbel tanpa kuota belum dibuka bagi pendaftar baru; di seminar kuota kosong berarti tanpa batas (A-209)', () {
      final buka = DateTime.utc(2027, 1, 5);
      final tutup = DateTime.utc(2027, 2, 20);
      final p = programDaftar(timpa: {
        'kuota': null,
        'buka': buka,
        'tutup': tutup,
        'pendaftaran': {
          'peserta': {'jenjang': ['sma']},
          'tentor': {'buka': buka, 'tutup': tutup, 'kuota': null, 'jenjang': ['s1']},
        },
      });
      for (final peran in [PeranProgram.peserta, PeranProgram.tentor]) {
        expect(keadaanPeran(p, peran, waktuBuka), KeadaanPeran.belumDiatur, reason: peran.nilai);
        expect(teksKeadaanPeran(p, peran, waktuBuka), 'Belum dibuka.', reason: peran.nilai);
        expect(keadaanPeran(p, peran, waktuSesudahTutup), KeadaanPeran.ditutup, reason: peran.nilai);
        expect(keadaanPeran(p, peran, waktuBuka, baru: false), KeadaanPeran.dibuka, reason: 'yang sudah mendaftar mengikuti periode');
      }
      for (final kuota in [null, 0]) {
        expect(keadaanPeran(seminarDaftar(timpa: {'kuota': kuota, 'buka': buka, 'tutup': tutup}), PeranProgram.peserta, waktuBuka), KeadaanPeran.dibuka);
      }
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

    test('program yang didaftar sendiri paling atas walau lebih lama, juga program uji miliknya (A-199)', () {
      ProgramBimbel buat(String id, int dibuat, {bool uji = false, String status = 'terbit'}) =>
          programDaftar(id: id, timpa: {'dibuat': DateTime.utc(2026, 12, dibuat), 'uji': uji, 'status': status});
      final semua = [buat('uji-lain', 20, uji: true), buat('lama', 5), buat('baru', 10), buat('uji-ku', 1, uji: true), buat('selesai-ku', 2, status: 'selesai')];
      List<String> urutan(Set<String> milik) => [for (final p in programBimbelTerbuka(semua, waktuBuka, milik: milik)) p.id];
      expect(urutan(const {}), ['baru', 'lama']);
      expect(urutan({'lama'}), ['lama', 'baru']);
      expect(urutan({'uji-ku', 'lama', 'selesai-ku'}), ['lama', 'uji-ku', 'baru'], reason: 'yang sudah selesai tetap tidak ikut');
    });
  });

  test('seminarAbsenDibuka: seminar uji coba hanya bagi admin dan yang mendaftar di sana (A-200)', () {
    final uji = seminarContoh(timpa: {'uji': true});
    List<String> tampil(List<ProgramBimbel> semua, {bool admin = false, Set<String> milik = const {}}) =>
        [for (final p in seminarAbsenDibuka(semua, sekarangSeminar, sertakanUji: admin, milik: milik)) p.id];
    expect(tampil([uji]), isEmpty);
    expect(tampil([uji], milik: {'seminar-lain'}), isEmpty);
    expect(tampil([uji], milik: {idSeminar}), [idSeminar]);
    expect(tampil([uji], admin: true), [idSeminar]);
    expect(tampil([seminarContoh()]), [idSeminar]);
    expect(tampil([seminarBelumAbsen()], admin: true, milik: {idSeminar}), isEmpty);
  });

  test('programPernahDiikuti: bimbel yang sudah berakhir dan pendaftarannya diterima, yang terbaru dulu (A-199)', () {
    ProgramBimbel buat(String id, int dibuat, [Map<String, Object?> timpa = const {'status': 'selesai'}]) =>
        programDaftar(id: id, timpa: {'dibuat': DateTime.utc(2026, 12, dibuat), ...timpa});
    final semua = [
      buat('selesai-lama', 1),
      buat('selesai-baru', 9),
      buat('lewat-berakhir', 5, {'berakhir': waktuBuka.subtract(const Duration(days: 1))}),
      buat('berjalan', 6, const {}),
      buat('ditolak', 7),
      buat('menunggu', 8),
      buat('tidak-ikut', 4),
      _seminar('seminar', dibuat: 3, status: 'selesai'),
    ];
    final milik = [
      for (final id in ['selesai-lama', 'selesai-baru', 'lewat-berakhir', 'berjalan', 'seminar']) _pendaftaranSaya(id, StatusPendaftar.diterima, hadir: true),
      _pendaftaranSaya('ditolak', StatusPendaftar.ditolak),
      _pendaftaranSaya('menunggu', StatusPendaftar.menunggu),
    ];
    expect([for (final p in programPernahDiikuti(semua, milik, waktuBuka)) p.id], ['selesai-baru', 'lewat-berakhir', 'selesai-lama']);
    expect(programPernahDiikuti(semua, const [], waktuBuka), isEmpty);
  });

  group('seminarRumah sesudah seminar selesai (A-199)', () {
    test('hanya bagi yang diterima dan tercatat hadir', () {
      List<String> tampil(List<Pendaftar> milik) => [
        for (final s in seminarRumah([_seminar('s', dibuat: 1, status: 'selesai')], milik, waktuSesudahTutup)) s.program.id,
      ];
      expect(tampil([_pendaftaranSaya('s', StatusPendaftar.diterima, hadir: true)]), ['s']);
      expect(tampil([_pendaftaranSaya('s', StatusPendaftar.diterima)]), isEmpty, reason: 'tidak hadir: tidak ada sertifikat atau survei untuknya');
      expect(tampil([_pendaftaranSaya('s', StatusPendaftar.menunggu)]), isEmpty);
      expect(tampil([_pendaftaranSaya('s', StatusPendaftar.ditolak, hadir: true)]), isEmpty);
      expect(tampil([_pendaftaranSaya('seminar-lain', StatusPendaftar.diterima, hadir: true)]), isEmpty);
      expect(tampil(const []), isEmpty);
    });

    test('urutan: milik sendiri yang berjalan, milik sendiri yang selesai, lalu yang belum didaftar; yang terbaru dulu', () {
      final hasil = seminarRumah(
        [
          _seminar('dibuka-baru', dibuat: 20),
          _seminar('selesai-lama', dibuat: 2, status: 'selesai'),
          _seminar('ikut-lama', dibuat: 1),
          _seminar('selesai-baru', dibuat: 15, status: 'selesai'),
          _seminar('ikut-baru', dibuat: 10),
          _seminar('dibuka-lama', dibuat: 5),
        ],
        [
          _pendaftaranSaya('ikut-lama', StatusPendaftar.menunggu),
          _pendaftaranSaya('ikut-baru', StatusPendaftar.diterima),
          _pendaftaranSaya('selesai-lama', StatusPendaftar.diterima, hadir: true),
          _pendaftaranSaya('selesai-baru', StatusPendaftar.diterima, hadir: true),
        ],
        waktuBuka,
      );
      expect([for (final s in hasil) s.program.id], ['ikut-baru', 'ikut-lama', 'selesai-baru', 'selesai-lama', 'dibuka-baru', 'dibuka-lama']);
    });
  });

  group('syarat jenjang', () {
    test('teks "Untuk:" mengikuti urutan jenjang dan kosong bila belum dipilih', () {
      expect(teksUntukJenjang(programDaftar(), PeranProgram.peserta), 'Untuk: Siswa SMA, Gap Year.');
      expect(teksUntukJenjang(programDaftar(), PeranProgram.tentor), 'Untuk: Mahasiswa/Lulusan S1, Mahasiswa/Lulusan S2.');
      expect(teksUntukJenjang(ProgramBimbel.dariMap('x', {}), PeranProgram.peserta), '');
      expect(teksJenjang(['s2', 'sma', 'lain']), 'Siswa SMA, Mahasiswa/Lulusan S2');
    });

    test('alasan hanya bila ada daftar jenjang dan statusnya tidak termasuk', () {
      final p = programDaftar();
      expect(alasanJenjang(p, PeranProgram.peserta, 'sma'), isNull);
      expect(alasanJenjang(p, PeranProgram.peserta, 's2'), 'Pendaftaran peserta hanya untuk Siswa SMA, Gap Year. Status di profilmu: Mahasiswa/Lulusan S2.');
      expect(alasanJenjang(p, PeranProgram.tentor, ''), contains('Status di profilmu: belum diisi.'));
      expect(alasanJenjang(ProgramBimbel.dariMap('x', {}), PeranProgram.peserta, 'sma'), isNull);
      final seminar = seminarDaftar(timpa: {
        'pendaftaran': {
          'peserta': {'jenjang': ['s1']},
        },
      });
      expect(alasanJenjang(seminar, PeranProgram.peserta, 'sma'), startsWith('Seminar ini hanya untuk Mahasiswa/Lulusan S1.'));
    });

    test('tanpa jenjang: belum dibuka bagi pendaftar baru, tetapi yang sudah mendaftar mengikuti periode', () {
      final p = programDaftar(timpa: {
        'pendaftaran': {
          'peserta': {'info': ''},
        },
      });
      expect(keadaanPeran(p, PeranProgram.peserta, waktuBuka), KeadaanPeran.belumDiatur);
      expect(keadaanPeran(p, PeranProgram.peserta, waktuBuka, baru: false), KeadaanPeran.dibuka);
      expect(keadaanPeran(p, PeranProgram.peserta, waktuSesudahTutup), KeadaanPeran.ditutup);
    });
  });

  group('IsianForm', () {
    test('anak mengikuti tanggal lahir di profil menurut tanggal WIB', () {
      final f = _peserta(akun: penggunaLengkap(tanggalLahir: '2009-02-01'));
      expect(f.anak, isFalse);
      f.akun = penggunaLengkap(tanggalLahir: '2009-02-02');
      expect(f.anak, isTrue);
      // 1 Februari 23.00 UTC sudah 2 Februari di WIB: genap 18.
      final lewatTengahMalam = _peserta(sekarang: DateTime.utc(2027, 2, 1, 23), akun: penggunaLengkap(tanggalLahir: '2009-02-02'));
      expect(lewatTengahMalam.anak, isFalse);
      f.dispose();
      lewatTengahMalam.dispose();
    });

    test('profil: lengkap, belum lengkap, hanya kurang foto, dan belum ada', () {
      final f = _peserta(akun: penggunaLengkap());
      expect(f.cekProfil(), isNull);
      f.akun = penggunaLengkap(adaFoto: false);
      expect(f.cekProfil(), pesanFotoProfilBelumAda);
      f.akun = penggunaLengkap(adaFoto: false, kota: '');
      expect(f.cekProfil(), pesanProfilBelumLengkap);
      f.akun = null;
      expect(f.cekProfil(), pesanProfilBelumLengkap);
      expect(f.nama, isEmpty);
      expect(f.anak, isFalse);
      f.dispose();
    });

    test('buatData: peserta, anak, staf, dan seminar mengirim persetujuan yang berbeda', () {
      final peserta = _peserta(akun: penggunaLengkap())..setujuData = true;
      expect(peserta.buatData(), {
        'setuju': {'data': true, 'versi': Kontrak.versiKebijakan, 'rekaman': false, 'kontrak': false},
      });
      peserta.akun = penggunaLengkap(tanggalLahir: '2010-05-17');
      expect((peserta.buatData()['setuju'] as Map)['izinOrangTua'], isFalse);

      final staf = IsianForm(peran: PeranProgram.tentor, seminar: false, sekarang: () => waktuBuka, akun: penggunaLengkap(jenjang: 's1'))
        ..setujuData = true
        ..setujuRekaman = true
        ..kesanggupan = true
        ..pilihMapel('pu', true);
      staf.pengalaman.text = '  Dua tahun.  ';
      expect(staf.buatData(), {
        'setuju': {'data': true, 'versi': Kontrak.versiKebijakan, 'rekaman': true, 'tampilTim': false},
        'pilihanMapel': ['pu'],
        'pengalaman': 'Dua tahun.',
        'kesanggupan': true,
      });

      final seminar = IsianForm(peran: PeranProgram.peserta, seminar: true, sekarang: () => waktuBuka, akun: penggunaLengkap())..setujuData = true;
      expect(seminar.buatData(), {
        'setuju': {'data': true, 'versi': Kontrak.versiKebijakan},
      });
      peserta.dispose();
      staf.dispose();
      seminar.dispose();
    });

    test('draf: jawaban dan pilihan saja, bolak-balik tanpa data akun, berkas, dan persetujuan', () {
      const pilih = Pertanyaan(id: 'p', label: 'Pilih', jenis: JenisPertanyaanDaftar.pilihan, opsi: [OpsiKabar(id: 'a', label: 'A')]);
      final a = _peserta(akun: penggunaLengkap())..pertanyaan = const [_asal, pilih];
      a.jawaban('asal').text = 'Teman';
      a.pilihan['p'] = 'a';
      a.setujuData = true;
      final draf = a.keDraf();
      expect(draf['v'], 2);
      expect(draf.toString().contains('setuju'), isFalse);
      expect(draf.toString().contains('Rani'), isFalse);

      final b = _peserta()..pertanyaan = const [_asal, pilih];
      expect(b.daripadaDraf(draf), isTrue);
      expect(b.jawaban('asal').text, 'Teman');
      expect(b.pilihan['p'], 'a');
      expect(b.setujuData, isFalse);
      a.dispose();
      b.dispose();
    });

    test('draf saat mengubah pendaftaran: yang dikosongkan di draf ikut kosong; kembaliKe memulihkan yang tersimpan', () {
      const pilih = Pertanyaan(id: 'p', label: 'Pilih', jenis: JenisPertanyaanDaftar.pilihan, opsi: [OpsiKabar(id: 'a', label: 'A')]);
      const baru = Pertanyaan(id: 'baru', label: 'Baru', wajib: false, maks: 100);
      final saya = PendaftarProgram.dariMap(uidTentorContoh, {
        'peran': 'tentor',
        'data': {
          'pilihanMapel': ['pu'],
          'pengalaman': 'Tersimpan',
          'isian': {
            'asal': {'teks': 'Dari teman'},
            'p': {
              'pilihan': ['a'],
            },
            'baru': {'teks': 'Sudah dijawab'},
          },
        },
      });
      final f = IsianForm(peran: PeranProgram.tentor, seminar: false, sekarang: () => waktuBuka)
        ..pertanyaan = const [_asal, pilih, baru]
        ..isiDariPendaftar(saya)
        ..setujuData = true;
      List<Object?> isi() => [f.pengalaman.text, ...f.pilihanMapel, f.jawaban('asal').text, f.pilihan['p'], f.jawaban('baru').text];
      expect(isi(), ['Tersimpan', 'pu', 'Dari teman', 'a', 'Sudah dijawab']);

      const draf = {'v': 2, 'pengalaman': '', 'mapel': <String>[], 'teks': {'asal': ''}, 'pilihan': <String, String>{}};
      expect(f.daripadaDraf(draf), isFalse);
      expect(isi(), ['Tersimpan', 'pu', 'Dari teman', 'a', 'Sudah dijawab']);
      expect(f.daripadaDraf(draf, timpa: true), isTrue);
      expect(isi(), ['', '', null, 'Sudah dijawab'], reason: 'pertanyaan yang tidak ada di draf dibiarkan');

      var kabar = 0;
      f.addListener(() => kabar++);
      f.kembaliKe(saya);
      expect(isi(), ['Tersimpan', 'pu', 'Dari teman', 'a', 'Sudah dijawab']);
      expect(f.setujuData, isTrue);
      expect(kabar, greaterThan(0));
      f.dispose();
    });

    test('kembaliKe juga membatalkan tanda hapus berkas, berkas yang baru dipilih, dan pilihan berkas yang ditolak', () {
      const bukti = Pertanyaan(id: 'bukti', label: 'Bukti', jenis: JenisPertanyaanDaftar.berkas, wajib: false);
      const surat = Pertanyaan(id: 'surat', label: 'Surat', jenis: JenisPertanyaanDaftar.berkas, wajib: false);
      final saya = PendaftarProgram.dariMap(uidPesertaContoh, {
        'peran': 'peserta',
        'data': {
          'isian': {
            'bukti': {
              'berkas': {'path': 'foto/p1/u1/tanya_bukti_0123', 'nama': 'lama.pdf', 'tipe': 'application/pdf', 'ukuran': 1234},
            },
          },
        },
      });
      final f = _peserta()
        ..pertanyaan = const [bukti, surat]
        ..isiDariPendaftar(saya)
        ..hapusBerkas.add('bukti')
        ..berkasBaru['surat'] = BerkasKirimKabar(nama: 'baru.pdf', tipe: 'application/pdf', bytes: Uint8List(8))
        ..galatPilihBerkas['bukti'] = 'Berkas harus PDF.';
      expect(f.buatHapusBerkas(), ['bukti']);

      f.kembaliKe(saya);
      expect(f.buatHapusBerkas(), isEmpty);
      expect(f.dipertahankan(bukti)?.nama, 'lama.pdf');
      expect(f.buatBerkas(), isEmpty);
      expect(f.cekJawaban(bukti), isNull);
      f.dispose();
    });

    test('draf mencatat pertanyaan yang berkasnya baru dipilih, tanpa nama dan isi berkasnya, sampai dipilih lagi', () {
      const bukti = Pertanyaan(id: 'bukti', label: 'Bukti', jenis: JenisPertanyaanDaftar.berkas);
      const pertanyaan = [_asal, bukti];
      final berkas = BerkasKirimKabar(nama: 'rahasia.pdf', tipe: 'application/pdf', bytes: Uint8List(8));
      final a = _peserta()..pertanyaan = pertanyaan;
      a.jawaban('asal').text = 'Teman';
      expect(a.keDraf()['berkas'], isEmpty);
      a.berkasBaru['bukti'] = berkas;
      final draf = a.keDraf();
      expect(draf['berkas'], ['bukti']);
      expect('$draf', isNot(contains('rahasia')));

      final b = _peserta()..pertanyaan = pertanyaan;
      expect(b.berkasPerluDipilihLagi, isFalse);
      expect(b.daripadaDraf(draf), isTrue);
      expect(b.berkasPerluDipilihLagi, isTrue);
      expect(b.keDraf()['berkas'], ['bukti'], reason: 'draf yang ditulis lagi tetap ingat selama belum dipilih lagi');
      b.berkasBaru['bukti'] = berkas;
      expect(b.berkasPerluDipilihLagi, isFalse);
      expect(b.keDraf()['berkas'], ['bukti']);

      // Pertanyaannya sudah dibuang panitia, atau drafnya rusak: tidak ada yang diminta.
      final c = _peserta()..pertanyaan = const [_asal];
      expect(c.daripadaDraf(draf), isTrue);
      expect(c.berkasPerluDipilihLagi, isFalse);
      final d = _peserta()..pertanyaan = pertanyaan;
      expect(d.daripadaDraf({...draf, 'berkas': 'bukti'}), isTrue);
      expect(d.berkasPerluDipilihLagi, isFalse);
      for (final f in [a, b, c, d]) {
        f.dispose();
      }
    });

    test('draf rusak atau bentuk lama diabaikan tanpa melempar', () {
      final f = _peserta()..pertanyaan = const [_asal];
      expect(f.daripadaDraf({'v': 1, 'teks': {'asal': 'X'}}), isFalse);
      expect(f.daripadaDraf({'v': 2, 'teks': 'bukan peta', 'pilihan': 3, 'mapel': 'x'}), isFalse);
      expect(f.daripadaDraf({'v': 2, 'teks': {'asal': 5, 'lain': 'Y'}}), isFalse);
      expect(f.jawaban('asal').text, isEmpty);
      f.dispose();
    });

    test('draf staf memulihkan mapel dan membuang yang lebih dari tiga', () {
      final f = IsianForm(peran: PeranProgram.tentor, seminar: false, sekarang: () => waktuBuka);
      expect(f.daripadaDraf({'v': 2, 'pengalaman': 'Pernah', 'mapel': ['pu', 'pk', 'pm', 'lbi']}), isTrue);
      expect(f.pengalaman.text, 'Pernah');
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
      final c = f.jawaban('asal');
      c.text = 'A';
      expect(n, 1);
      c.selection = const TextSelection.collapsed(offset: 0);
      expect(n, 1);
      c.text = 'AB';
      expect(n, 2);
      f.dispose();
    });
  });
}
