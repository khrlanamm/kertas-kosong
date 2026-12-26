import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/model_sertifikat.dart';
import 'package:portal/layanan/bimbel/repo_sertifikat.dart';
import 'package:portal/util/bimbel/qr_sertifikat.dart';
import 'package:portal/util/bimbel/sertifikat.dart';

import '../bantu/fixture_bimbel.dart';

// Keputusan murni sertifikat di portal: vektor normalisasi kode, nomor, dan templat sama dengan
// functions/test/unit/sertifikat-murni.test.mjs, supaya portal dan server menilai masukan yang sama dengan cara yang sama.

SertifikatAdmin _s(String kode, String nomor, {String nama = 'Siti', bool dicabut = false, String? url}) => SertifikatAdmin(
  kode: kode,
  nomor: nomor,
  nama: nama,
  peranLabel: 'Peserta',
  periode: '1 Februari 2027 sampai 30 April 2027',
  terbit: '2027-05-03',
  status: dicabut ? StatusSertifikat.dicabut : StatusSertifikat.aktif,
  url: url,
);

void main() {
  group('kode dan URL verifikasi (sama dengan server)', () {
    test('normalkanKodeSertifikat: huruf besar, tanpa strip dan spasi, O ke 0, I dan L ke 1', () {
      expect(normalkanKodeSertifikat('7k3m-9qx2-hc5v'), '7K3M9QX2HC5V');
      expect(normalkanKodeSertifikat(' 7K3M 9QX2 HC5V '), '7K3M9QX2HC5V');
      expect(normalkanKodeSertifikat('OOOO-IIII-LLLL'), '000011111111');
      expect(normalkanKodeSertifikat('7K3M9QX2HC5U'), isNull, reason: 'U tidak dipetakan');
      expect(normalkanKodeSertifikat('7K3M9QX2HC5'), isNull);
      expect(normalkanKodeSertifikat(42), isNull);
      expect(normalkanKodeSertifikat('x' * 65), isNull);
    });

    test('kode tersimpan sah hanya 12 karakter alfabet Crockford huruf besar', () {
      expect(Kontrak.alfabetKodeSertifikat, hasLength(32));
      expect(kodeSertifikatSah(Kontrak.alfabetKodeSertifikat.substring(0, 12)), isTrue);
      for (final salah in ['7K3M9QX2HC5', '7K3M9QX2HC5VV', '7k3m9qx2hc5v', '7K3M-9QX2-HC5V', '7K3M9QX2HC5U', '7K3M9QX2HC5I', null, 12]) {
        expect(kodeSertifikatSah(salah), isFalse, reason: '$salah');
      }
    });

    test('formatKodeSertifikat dan urlVerifikasiSertifikat', () {
      expect(formatKodeSertifikat('7K3M9QX2HC5V'), '7K3M-9QX2-HC5V');
      expect(urlVerifikasiSertifikat('7K3M9QX2HC5V'), 'https://kertas-kosong-portal.web.app/v/7K3M-9QX2-HC5V');
      expect(formatKodeSertifikat('PENDEK'), 'PENDEK');
    });
  });

  group('nomor dan templat (sama dengan server)', () {
    test('nomor sah dan tidak sah', () {
      for (final ok in ['001/KK/AK/2027', '1', 'SEM-01/2027 (umum)', 'A.1.', 'KK_2027.001', 'No. 12', 'a' * 60]) {
        expect(nomorSertifikatSah(ok), isTrue, reason: ok);
      }
      for (final salah in ['', '/001', '001/', '001-', '-1', '001"', 'nomor#1', 'a' * 61, ' 001', '001 ', null]) {
        expect(nomorSertifikatSah(salah), isFalse, reason: '$salah');
      }
    });

    test('isiTemplatNomor: nomor urut minimal tiga digit', () {
      expect(isiTemplatNomor('{n}/KK/AK/2027', 1), '001/KK/AK/2027');
      expect(isiTemplatNomor('KK-{n}', 42), 'KK-042');
      expect(isiTemplatNomor('KK-{n}', 1234), 'KK-1234');
    });

    test('templatNomorSah', () {
      for (final ok in ['{n}/KK/AK/2027', 'KK-{n}', '{n}', 'SEM ({n}) 2027', '{n}.2027', '{n}${'x' * 47}']) {
        expect(templatNomorSah(ok), isTrue, reason: ok);
      }
      for (final salah in ['KK/2027', '{n}/{n}', '{N}/KK', '/{n}', '{n}/', '{n}#', '{n}${'x' * 48}', '', null, 5]) {
        expect(templatNomorSah(salah), isFalse, reason: '$salah');
      }
    });

    test('nomorBerurutan melewati nomor yang sudah dipakai di program', () {
      expect(nomorBerurutan('{n}/KK', 3, {'002/KK'}), ['001/KK', '003/KK', '004/KK']);
      expect(nomorBerurutan('{n}/KK', 0, const {}), isEmpty);
    });

    test('nomor yang hanya beda huruf besar kecil atau spasi dianggap nomor yang sama (A-203)', () {
      expect(kunciNomorSertifikat('001/kk/ AK/2027'), kunciNomorSertifikat('001/KK/AK/2027'));
      expect(kunciNomorSertifikat(' sem\u00a0002 '), 'SEM002');
      for (final lain in ['01/KK/AK/2027', '001-KK-AK-2027', '001/KK/AK/2028']) {
        expect(kunciNomorSertifikat(lain), isNot(kunciNomorSertifikat('001/KK/AK/2027')), reason: lain);
      }
      expect(nomorBerurutan('{n}/KK', 2, {'002/kk', '003 /KK'}), ['001/KK', '004/KK']);
      const a = IsiSertifikat(uid: 'a', nomor: '001/KK', nama: 'A', peranLabel: 'Peserta');
      expect(nomorGanda([a, a.salin(nomor: '001 /kk'), a.salin(nomor: '002/KK')]), {'001 /kk'});
    });

    test('pesan templat dan nomor menyebut syarat huruf depan dan belakangnya (A-203)', () {
      for (final salah in ['/{n}/KK/2027', 'KK/{n}/']) {
        expect(templatNomorSah(salah), isFalse, reason: salah);
      }
      expect(pesanTemplatNomor, endsWith('Awali dengan huruf, angka, atau {n}, dan jangan akhiri dengan / _ ( atau -.'));
      expect(pesanNomorSertifikat, endsWith('diawali huruf atau angka, dan tidak diakhiri / _ ( atau -.'));
    });

    test('nomorGanda dan galatIsiSertifikat', () {
      const a = IsiSertifikat(uid: 'a', nomor: '001', nama: 'A', peranLabel: 'Peserta');
      expect(nomorGanda([a, a.salin(), a.salin(nomor: '002')]), {'001'});
      expect(galatIsiSertifikat(a), isNull);
      expect(galatIsiSertifikat(a.salin(nomor: '001/')), pesanNomorSertifikat);
      expect(galatIsiSertifikat(a.salin(nama: '')), isNotNull);
      expect(galatIsiSertifikat(a.salin(peranLabel: 'x' * 61)), isNotNull);
      expect(galatIsiSertifikat(a.salin(keterangan: 'x' * 201)), isNotNull);
    });
  });

  group('calon dan isian awal', () {
    const calon = [
      CalonSertifikat(uid: 'p1', nama: 'Ani', peran: 'peserta', kelas: 'A', hadir: 12),
      CalonSertifikat(uid: 'p2', nama: 'Budi', peran: 'peserta', kelas: 'A', hadir: 5),
      CalonSertifikat(uid: 'p3', nama: 'Citra', peran: 'peserta', kelas: 'B', hadir: 10, sertifikatKode: '7K3M9QX2HC5V'),
      CalonSertifikat(uid: 't1', nama: ' Dodi ', peran: 'tentor'),
      CalonSertifikat(uid: 'f1', nama: 'Eka', peran: 'fasilitator'),
      CalonSertifikat(uid: 's1', nama: 'Fani', peran: 'peserta', hadir: 0, layak: false),
    ];

    test('pilihMinimalHadir: peserta yang memenuhi, staf selalu ikut, yang sudah punya dan tidak layak tidak ikut', () {
      expect(pilihMinimalHadir(calon, 10), {'p1', 't1', 'f1'});
      expect(pilihMinimalHadir(calon, 0), {'p1', 'p2', 't1', 'f1'});
      expect(pilihMinimalHadir(calon, 13), {'t1', 'f1'});
      expect(pilihMinimalHadir(calon, 0, kecuali: {'p2', 'f1'}), {'p1', 't1'});
    });

    test('dicabutPerCalon: yang paling akhir dicabut, hanya untuk yang belum punya sertifikat lagi, tanpa sertifikat tambahan (A-203)', () {
      SertifikatAdmin cabut(String kode, String uid, int? hari, {bool tambahan = false}) => SertifikatAdmin(
        kode: kode,
        uid: uid,
        status: StatusSertifikat.dicabut,
        dicabut: hari == null ? null : DateTime.utc(2027, 5, hari),
        tambahan: tambahan,
      );
      final h = dicabutPerCalon(calon, [
        cabut('A', 'p1', 3),
        cabut('B', 'p1', 9),
        cabut('C', 'p1', null),
        cabut('D', 'p3', 4),
        cabut('E', 't1', 4, tambahan: true),
        const SertifikatAdmin(kode: 'F', uid: 'p2'),
        cabut('G', 'bukan-calon', 4),
      ]);
      expect({for (final e in h.entries) e.key: e.value.kode}, {'p1': 'B'});
    });

    test('isianAwal mengikuti urutan calon, memberi nomor dari templat, dan label peran bawaan', () {
      final isian = isianAwal(calon, {'t1', 'p1', 'p3', 'f1'}, '{n}/KK/2027', {'001/KK/2027'});
      expect([for (final i in isian) i.uid], ['p1', 't1', 'f1']);
      expect([for (final i in isian) i.nomor], ['002/KK/2027', '003/KK/2027', '004/KK/2027']);
      expect([for (final i in isian) i.peranLabel], ['Peserta', 'Tentor', 'Fasilitator']);
      expect(isian[1].nama, 'Dodi');
      expect(isian[1].keMapSiapkan(), {'uid': 't1', 'nomor': '003/KK/2027', 'nama': 'Dodi', 'peranLabel': 'Tentor', 'keterangan': ''});
    });

    test('labelAlasanLewatSertifikat mengenal semua alasan kontrak', () {
      for (final a in Kontrak.daftarAlasanLewatSertifikat) {
        expect(labelAlasanLewatSertifikat(a), isNot(a), reason: a);
      }
    });
  });

  group('CSV untuk Canva', () {
    test('berpemisah koma, hanya sertifikat sah, kolom tetap, sel berbahaya dinetralkan', () {
      final csv = csvSertifikat([
        _s('7K3M9QX2HC5V', '001/KK/2027', nama: 'Siti, Aminah', url: 'https://drive.google.com/file/d/1/view'),
        _s('Z9Y8X7W6V5T4', '002/KK/2027', dicabut: true),
        _s('0A1B2C3D4E5F', '003/KK/2027', nama: '=HYPERLINK("x")'),
      ]);
      final baris = csv.split('\n');
      expect(baris, hasLength(3));
      expect(baris[0], kolomCsvSertifikat.join(','));
      expect(
        baris[1],
        '001/KK/2027,"Siti, Aminah",Peserta,,1 Februari 2027 sampai 30 April 2027,3 Mei 2027,'
        'https://kertas-kosong-portal.web.app/v/7K3M-9QX2-HC5V,7K3M-9QX2-HC5V,https://drive.google.com/file/d/1/view',
      );
      expect(baris[2], isNot(contains(',=HYPERLINK')));
      expect(csv, isNot(contains('002/KK/2027')));
    });

    test('tanggalTerbitPanjang', () {
      expect(tanggalTerbitPanjang('2027-05-03'), '3 Mei 2027');
      expect(tanggalTerbitPanjang('2027-13-03'), '2027-13-03');
      expect(tanggalTerbitPanjang('kemarin'), 'kemarin');
    });
  });

  group('tempel tautan', () {
    final daftar = [
      _s('7K3M9QX2HC5V', '001/KK/2027'),
      _s('0A1B2C3D4E5F', '002/KK/2027'),
      _s('Z9Y8X7W6V5T4', '003/KK/2027', dicabut: true),
    ];

    test('kode (berstrip, huruf kecil) atau nomor; koma, titik koma, atau tab; judul kolom dilewati', () {
      final h = uraiTempelTautan(
        'nomor,url\n'
        '7k3m-9qx2-hc5v, https://drive.google.com/file/d/A/view\n'
        '\n'
        '"002/KK/2027"\thttps://drive.google.com/file/d/B/view\r\n',
        daftar,
      );
      expect(h.tidakCocok, isEmpty);
      expect([for (final c in h.cocok) (c.baris, c.sertifikat.kode, c.url)], [
        (2, '7K3M9QX2HC5V', 'https://drive.google.com/file/d/A/view'),
        (4, '0A1B2C3D4E5F', 'https://drive.google.com/file/d/B/view'),
      ]);
    });

    test('baris pertama yang salah dilaporkan, bukan dianggap judul kolom', () {
      final h = uraiTempelTautan('009/KK/2027,https://drive.google.com/a\n', daftar);
      expect(h.cocok, isEmpty);
      expect(h.tidakCocok, hasLength(1));
    });

    test('nomor yang beda huruf besar kecil atau spasi tetap dikenali, kecuali dimiliki dua sertifikat lama (A-203)', () {
      final kembar = [...daftar, _s('4P5Q6R7S8T9V', '010/KK'), _s('4P5Q6R7S8T9W', '010/kk')];
      final h = uraiTempelTautan(
        '001 /kk/2027,https://drive.google.com/a\n'
        '010/kk,https://drive.google.com/b\n'
        '010/Kk,https://drive.google.com/c',
        kembar,
      );
      expect([for (final c in h.cocok) (c.baris, c.sertifikat.kode)], [(1, '7K3M9QX2HC5V'), (2, '4P5Q6R7S8T9W')]);
      expect(h.tidakCocok.single.alasan, contains('tidak ditemukan'), reason: 'tidak jelas milik yang mana');
      // Baris pertama tanpa https:// tetap dilaporkan, bukan dikira judul kolom.
      expect(uraiTempelTautan('001/kk/2027,drive.google.com/a', daftar).tidakCocok.single.alasan, contains('https://'));
    });

    test('sisa tempelan sebelumnya: baris pertamanya bukan judul kolom (A-203)', () {
      const teks = '009/KK/2027,drive.google.com/a\n002/KK/2027,https://drive.google.com/b';
      expect(uraiTempelTautan(teks, daftar).tidakCocok, isEmpty, reason: 'tempelan pertama: dikira judul kolom');
      final h = uraiTempelTautan(teks, daftar, barisJudul: false);
      expect([for (final t in h.tidakCocok) (t.baris, t.teks)], [(1, '009/KK/2027,drive.google.com/a')]);
      expect([for (final c in h.cocok) c.baris], [2]);
    });

    test('baris kembar dilaporkan, dan ditolak lagi sesudah pasangannya tersimpan kecuali diubah (A-203)', () {
      const a = 'https://drive.google.com/a', b = 'https://drive.google.com/b';
      expect(uraiTempelTautan('001/KK/2027,$a\n002/KK/2027,$b', daftar).kembar, isEmpty);
      final kembar = uraiTempelTautan('001/KK/2027,$a\n7k3m-9qx2-hc5v,$b', daftar).kembar;
      expect(kembar, {(kode: '7K3M9QX2HC5V', url: b)});
      HasilTempelTautan lagi(String teks) => uraiTempelTautan(teks, daftar, barisJudul: false, tertahan: kembar);
      // Cara menulis nomornya tidak mengubah barisnya.
      for (final kiri in ['7k3m-9qx2-hc5v', '001/kk/2027']) {
        final h = lagi('$kiri,$b');
        expect(h.cocok, isEmpty, reason: kiri);
        expect(h.tidakCocok.single.alasan, startsWith('Tautan sertifikat ini baru saja disimpan'), reason: kiri);
      }
      expect(lagi('002/KK/2027,$b').cocok.single.sertifikat.kode, '0A1B2C3D4E5F');
      // Pembetulan di atasnya tidak dikira kembar dengan baris yang tertahan.
      final h = lagi('001/KK/2027,$b\n001/KK/2027,${a}2');
      expect([for (final c in h.cocok) (c.baris, c.url)], [(2, '${a}2')]);
    });

    test('baris yang tidak bisa dipakai diberi alasan', () {
      final h = uraiTempelTautan(
        '001/KK/2027;https://drive.google.com/a\n'
        '001/KK/2027,https://drive.google.com/b\n'
        '003/KK/2027,https://drive.google.com/c\n'
        '009/KK/2027,https://drive.google.com/d\n'
        '002/KK/2027,http://drive.google.com/e\n'
        'tanpa pemisah https://x.id',
        daftar,
      );
      expect([for (final c in h.cocok) c.baris], [1]);
      expect([for (final t in h.tidakCocok) t.baris], [2, 3, 4, 5, 6]);
      expect(h.tidakCocok[0].alasan, contains('baris 1'));
      expect(h.tidakCocok[1].alasan, pesanSertifikatDicabut);
      expect(h.tidakCocok[2].alasan, contains('tidak ditemukan'));
      expect(h.tidakCocok[3].alasan, contains('https://'));
      expect(h.tidakCocok[4].alasan, contains('koma'));
    });
  });

  group('nama berkas QR dan ZIP', () {
    test('karakter selain huruf, angka, dan . ( ) _ - menjadi garis bawah; bentrok diberi akhiran kode', () {
      expect(namaBerkasQr('001/KK/AK/2027'), '001_KK_AK_2027.png');
      expect(namaBerkasQr('SEM-01/2027 (umum)'), 'SEM-01_2027_(umum).png');
      final nama = namaBerkasQrSemua([_s('7K3M9QX2HC5V', '001/KK'), _s('0A1B2C3D4E5F', '001_KK'), _s('Z9Y8X7W6V5T4', '002', dicabut: true)]);
      expect(nama, {'7K3M9QX2HC5V': '001_KK.png', '0A1B2C3D4E5F': '001_KK-0A1B2C3D4E5F.png'});
      expect(namaBerkasZipQr('Bimbel Ayo Kuliah 2027'), 'qr-sertifikat-bimbel-ayo-kuliah-2027.zip');
      expect(namaBerkasCsvSertifikat(''), 'sertifikat.csv');
    });

    test('PNG QR: tanda tangan PNG, sisi minimal 600 piksel dengan zona tenang, modul gelap dari matriks level H', () {
      final url = urlVerifikasiSertifikat('7K3M9QX2HC5V');
      final png = pngQr(url);
      expect(png.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      expect(String.fromCharCodes(png.sublist(12, 16)), 'IHDR');
      final lebar = (png[16] << 24) | (png[17] << 16) | (png[18] << 8) | png[19];
      final tinggi = (png[20] << 24) | (png[21] << 16) | (png[22] << 8) | png[23];
      expect(lebar, tinggi);
      expect(lebar, greaterThanOrEqualTo(sisiQrMinimal));
      final matriks = matriksQrSertifikat(url);
      final modul = matriks.length + 2 * zonaTenangQr;
      expect(lebar % modul, 0);
      // IDAT terurai kembali menjadi baris piksel: pojok (zona tenang) putih, modul pojok penanda posisi gelap.
      final idat = _potongan(png, 'IDAT');
      final mentah = const ZLibDecoder().decodeBytes(idat);
      final skala = lebar ~/ modul;
      final perBaris = (lebar + 7) ~/ 8 + 1;
      bool gelap(int x, int y) => (mentah[y * perBaris + 1 + (x >> 3)] & (0x80 >> (x & 7))) == 0;
      expect(gelap(0, 0), isFalse);
      expect(gelap(zonaTenangQr * skala, zonaTenangQr * skala), isTrue);
      expect(matriks[0][0], isTrue);
    });

    test('ZIP berisi satu PNG per sertifikat sah', () {
      final zip = zipQrSertifikat([_s('7K3M9QX2HC5V', '001/KK'), _s('0A1B2C3D4E5F', '002/KK'), _s('Z9Y8X7W6V5T4', '003/KK', dicabut: true)]);
      final arsip = ZipDecoder().decodeBytes(zip);
      expect([for (final f in arsip.files) f.name], ['001_KK.png', '002_KK.png']);
      expect(arsip.files.first.content.sublist(1, 4), 'PNG'.codeUnits);
    });
  });

  group('kunci pemegang (urutan sama dengan sertifikatBuka)', () {
    const sah = Sertifikat(kode: '7K3M9QX2HC5V', adaBerkas: true);
    test('dicabut, sakelar program, berkas, lalu survei', () {
      expect(kunciSertifikat(const Sertifikat(kode: 'k', status: StatusSertifikat.dicabut)), KunciSertifikat.dicabut);
      expect(kunciSertifikat(sah, programTerbuka: false, surveiBelum: true), KunciSertifikat.belumTerbuka);
      expect(kunciSertifikat(const Sertifikat(kode: 'k'), programTerbuka: true, surveiBelum: true), KunciSertifikat.belumAdaBerkas);
      expect(kunciSertifikat(sah, programTerbuka: true, surveiBelum: true), KunciSertifikat.survei);
      expect(kunciSertifikat(sah, programTerbuka: null), isNull, reason: 'program tidak terbaca: server yang memutuskan');
      expect(kunciSertifikat(Sertifikat(kode: 'k', adaBerkas: true, syaratTerpenuhi: DateTime(2027)), programTerbuka: true, surveiBelum: true), isNull);
    });

    test('alasan server dikenali', () {
      expect(kunciDariAlasan(Kontrak.alasanSertifikatSurvei), KunciSertifikat.survei);
      expect(kunciDariAlasan(Kontrak.alasanSertifikatBelumAdaBerkas), KunciSertifikat.belumAdaBerkas);
      expect(kunciDariAlasan('lain'), isNull);
      for (final k in KunciSertifikat.values) {
        expect(pesanKunciSertifikat(k), isNotEmpty);
      }
    });
  });

  group('model dari fixture bersama', () {
    for (final k in kasusSah('sertifikat')) {
      test('sertifikat: ${k.nama}', () {
        final s = Sertifikat.dariMap(k.id, k.data);
        expect(s.kode, k.id);
        expect(s.uid, k.data['uid'] ?? '');
        expect(s.peran, k.data['peran'] ?? '');
        expect(s.tambahan, k.data['tambahan'] ?? false);
        expect(s.programId, k.data['programId']);
        expect(s.judulProgram, k.data['judulProgram']);
        expect(s.nomor, k.data['nomor']);
        expect(s.nama, k.data['nama']);
        expect(s.peranLabel, k.data['peranLabel']);
        expect(s.kelas, k.data['kelas']);
        expect(s.terbit, k.data['terbit']);
        expect(s.status.nilai, k.data['status']);
        expect(s.adaBerkas, k.data['adaBerkas']);
        expect(s.alasanCabut, k.data['alasanCabut']);
        expect(s.syaratTerpenuhi == null, k.data['syaratTerpenuhi'] == null);
        expect(s.dibuat, isNotNull);
      });
    }

    for (final k in kasusSah('verifikasi')) {
      test('verifikasi: ${k.nama}', () {
        final v = Verifikasi.dariMap(k.id, k.data);
        expect(v.kode, k.id);
        expect(v.nomor, k.data['nomor']);
        expect(v.nama, k.data['nama']);
        expect(v.periode, k.data['periode']);
        expect(v.keterangan, k.data['keterangan']);
        expect(v.sah, k.data['status'] == Kontrak.statusSertifikatAktif);
        expect(v.dicabutPada == null, k.data['dicabutPada'] == null);
      });
    }

    test('surat (A-178): jenis surat, lampiran, dan penanda tangan dibaca; tanpa jenis = sertifikat', () {
      final s = Verifikasi.dariMap('k', {
        'jenis': Kontrak.jenisVerifikasiSurat,
        'nomor': '001.03/SP/GAK/K3/XII/2026',
        'lampiran': '1 (satu) berkas proposal',
        'penandaTangan': 'Gloria Excelcise Muhamad, S.Psi.',
        'status': Kontrak.statusSertifikatAktif,
      });
      expect(s.surat, isTrue);
      expect(s.lampiran, '1 (satu) berkas proposal');
      expect(s.penandaTangan, 'Gloria Excelcise Muhamad, S.Psi.');
      expect(s.sah, isTrue);
      final lama = Verifikasi.dariMap('k', {'nomor': '001/KK', 'status': Kontrak.statusSertifikatAktif});
      expect(lama.surat, isFalse);
      expect(lama.lampiran, '');
      expect(Verifikasi.dariMap('k', {'jenis': Kontrak.jenisVerifikasiSertifikat}).surat, isFalse);
    });

    test('status rusak tidak pernah dibaca sah; peta kosong tidak melempar', () {
      expect(Verifikasi.dariMap('k', {'status': 'lain'}).sah, isFalse);
      expect(Sertifikat.dariMap('k', null).aktif, isFalse);
      expect(CalonSertifikat.dariMap(null).layak, isTrue);
      expect(SertifikatAdmin.dariMap('x').url, isNull);
    });

    test('program: pengaturan sertifikat dibaca dan ditulis ulang utuh', () {
      final kasus = kasusSah('program').firstWhere((k) => k.data['sertifikat'] is Map);
      final p = ProgramBimbel.dariMap(kasus.id, kasus.data);
      expect(p.sertifikat, PengaturanSertifikat.dariMap(kasus.data['sertifikat']));
      expect(p.sertifikat!.keMap(), kasus.data['sertifikat']);
      expect(ProgramBimbel.dariMap('x', {}).sertifikat, isNull);
    });

    test('urutSertifikatTerbaru: tanggal terbit, lalu waktu dibuat, lalu kode', () {
      final urut = urutSertifikatTerbaru([
        Sertifikat(kode: 'B', terbit: '2027-05-03', dibuat: DateTime(2027, 5, 3)),
        Sertifikat(kode: 'A', terbit: '2027-05-03', dibuat: DateTime(2027, 5, 3)),
        Sertifikat(kode: 'C', terbit: '2027-06-01', dibuat: DateTime(2027, 6)),
        Sertifikat(kode: 'D', terbit: '2027-05-03', dibuat: DateTime(2027, 5, 4)),
      ]);
      expect([for (final s in urut) s.kode], ['C', 'D', 'A', 'B']);
    });
  });
}

/// Isi potongan PNG [jenis] pertama.
List<int> _potongan(List<int> png, String jenis) {
  var i = 8;
  while (i < png.length) {
    final panjang = (png[i] << 24) | (png[i + 1] << 16) | (png[i + 2] << 8) | png[i + 3];
    final j = String.fromCharCodes(png.sublist(i + 4, i + 8));
    if (j == jenis) return png.sublist(i + 8, i + 8 + panjang);
    i += 12 + panjang;
  }
  throw StateError('tidak ada $jenis');
}
