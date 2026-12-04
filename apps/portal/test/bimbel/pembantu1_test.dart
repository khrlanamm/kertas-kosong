import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/util/bimbel/gambar.dart';
import 'package:portal/util/bimbel/lencana.dart';
import 'package:portal/util/bimbel/peringkat.dart';
import 'package:portal/util/bimbel/tautan.dart';
import 'package:portal/util/bimbel/url_absen.dart';
import 'package:portal/util/bimbel/validasi.dart';

// flutter test dijalankan dari apps/portal.
const _folderFixture = '../../functions/test/fixtures/bimbel';

dynamic _baca(String nama) => jsonDecode(File('$_folderFixture/$nama').readAsStringSync());

void main() {
  group('tautan: vektor-tautan.json', () {
    final vektor = (_baca('vektor-tautan.json') as List).cast<Map<String, dynamic>>();

    test('fixture terbaca dan memuat ketiga jenis', () {
      expect(vektor.length, greaterThan(100));
      expect(vektor.map((v) => v['jenis']).toSet(), {'meet', 'rekaman', 'materi'});
    });

    for (final v in vektor) {
      final url = v['url'] as String;
      final jenis = v['jenis'] as String;
      final harus = v['valid'] as bool;
      final judul = '$jenis ${url.length > 60 ? '${url.substring(0, 60)}... (${url.length})' : url} -> $harus (${v['catatan']})';
      test(judul, () {
        final hasil = switch (jenis) {
          'meet' => tautanMeetValid(url),
          'rekaman' => tautanRekamanValid(url),
          'materi' => tautanMateriValid(url),
          _ => throw StateError('jenis tak dikenal: $jenis'),
        };
        expect(hasil, harus);
      });
    }
  });

  group('tautan: vektor-tautan-sosmed.json (A-124)', () {
    final vektor = (_baca('vektor-tautan-sosmed.json') as List).cast<Map<String, dynamic>>();

    test('fixture terbaca dan memuat kedua platform', () {
      expect(vektor.length, greaterThanOrEqualTo(20));
      expect(vektor.map((v) => v['platform']).toSet(), Kontrak.daftarPlatformSosmed.toSet());
    });

    for (final v in vektor) {
      final url = v['url'];
      final platform = v['platform'] as String;
      final harus = v['valid'] as bool;
      test('$platform $url -> $harus (${v['catatan']})', () => expect(tautanSosmedValid(platform, url), harus));
    }

    test('platform tidak dikenal selalu ditolak', () {
      expect(tautanSosmedValid('tiktok', 'https://www.instagram.com/komunitaskertaskosong'), isFalse);
      expect(tautanSosmedValid(Kontrak.platformSosmedInstagram, null), isFalse);
    });
  });

  group('tautan: kasus tepi', () {
    test('bukan teks ditolak tanpa melempar', () {
      for (final x in <Object?>[null, 1, true, <String>[], <String, String>{}]) {
        expect(tautanMeetValid(x), isFalse);
        expect(tautanRekamanValid(x), isFalse);
        expect(tautanMateriValid(x), isFalse);
        expect(tautanHttps(x), isFalse);
        expect(tautanAbstrakValid(x), isFalse);
        expect(bukanTautanRapat(x), isFalse);
        expect(hostDari(x), isNull);
      }
    });

    test('kosong: hanya rekaman dan abstrak yang boleh kosong', () {
      expect(tautanRekamanValid(''), isTrue);
      expect(tautanAbstrakValid(''), isTrue);
      expect(tautanMeetValid(''), isFalse);
      expect(tautanMateriValid(''), isFalse);
    });

    test('Meet ditolak sebagai rekaman, rekaman Drive ditolak sebagai Meet', () {
      expect(tautanRekamanValid('https://meet.google.com/abc-defg-hij'), isFalse);
      expect(tautanMeetValid('https://drive.google.com/file/d/1'), isFalse);
      expect(tautanRekamanValid('https://us02web.zoom.us/rec/share/abc'), isTrue);
      expect(tautanRekamanValid('https://us02web.zoom.us/j/123'), isFalse);
      expect(tautanRekamanValid('https://zoom.us/rec/'), isFalse);
    });

    test('kredensial, port, punycode, karakter kontrol, dan alamat angka ditolak', () {
      for (final u in [
        'https://user@meet.google.com/x',
        'https://meet.google.com:443/x',
        'https://xn--e1afmkfd.zoom.us/x',
        'https://meet.google.com/x\n',
        'https://meet.google.com/x\u0000',
        'https://meet.google.com/a b',
        'https://127.0.0.1/x',
        'https://meet.google.com./x',
        'https://MEET.google.com/x',
        'http://meet.google.com/x',
        'https://meet.google.com/x"y',
        'https://meet.google.com/x\\y',
      ]) {
        expect(tautanMeetValid(u), isFalse, reason: u);
        expect(tautanMateriValid(u), isFalse, reason: u);
      }
    });

    test('panjang tepat 500 sah, 501 tidak (materi, abstrak, Meet)', () {
      const dasar = 'https://meet.google.com/';
      final sah = dasar + 'a' * (500 - dasar.length);
      final lewat = '${sah}a';
      for (final f in [tautanMeetValid, tautanMateriValid, tautanAbstrakValid, tautanHttps]) {
        expect(f(sah), isTrue);
        expect(f(lewat), isFalse);
      }
    });

    test('hostDari', () {
      expect(hostDari('https://drive.google.com/file/d/1?x=y'), 'drive.google.com');
      expect(hostDari('https://youtu.be'), 'youtu.be');
      expect(hostDari('https://youtu.be?x=1'), 'youtu.be');
      expect(hostDari('ftp://youtu.be'), isNull);
      expect(hostDari('https://localhost/x'), isNull);
    });

    test('bukanTautanRapat tanpa beda huruf besar/kecil', () {
      expect(bukanTautanRapat('Materi minggu ini di buku'), isTrue);
      expect(bukanTautanRapat('gabung di MEET.Google.com/abc'), isFalse);
      expect(bukanTautanRapat('https://zoom.us/j/123'), isFalse);
      expect(bukanTautanRapat('https://us02web.zoom.us/wc/123'), isFalse);
      expect(bukanTautanRapat('https://zoom.us/rec/share/x'), isTrue);
      expect(bukanTautanRapat(''), isTrue);
    });
  });

  group('url absen', () {
    const origin = 'https://portal.contoh.id';
    const token = 'AbCd_fGh-JkLmNoP';

    test('putaran penuh: buat lalu urai', () {
      final url = buatUrlAbsen(origin: origin, programId: 'bimbel-uji', pertemuanId: 'A_pu_1', token: token);
      expect(url, 'https://portal.contoh.id/absen?p=bimbel-uji&s=A_pu_1&k=$token');
      final u = uraiUrlAbsen(Uri.parse(url));
      expect(u, (programId: 'bimbel-uji', pertemuanId: 'A_pu_1', token: token));
    });

    test('putaran penuh seminar: tanpa pertemuanId, tanpa s', () {
      final url = buatUrlAbsen(origin: origin, programId: 'seminar-1', token: token);
      expect(url, 'https://portal.contoh.id/absen?p=seminar-1&k=$token');
      expect(url.contains('s='), isFalse);
      expect(uraiUrlAbsen(Uri.parse(url)), (programId: 'seminar-1', pertemuanId: null, token: token));
      // Seminar tetap memeriksa origin, id program, dan token.
      expect(() => buatUrlAbsen(origin: origin, programId: 'p&q', token: token), throwsArgumentError);
      expect(() => buatUrlAbsen(origin: origin, programId: 'seminar-1', token: 'pendek'), throwsArgumentError);
      expect(() => buatUrlAbsen(origin: 'http://portal.contoh.id', programId: 'seminar-1', token: token), throwsArgumentError);
      expect(urlAbsenMuatQr(url), isTrue);
    });

    test('origin: garis miring penutup dibuang, localhost http boleh, lainnya ditolak', () {
      expect(buatUrlAbsen(origin: '$origin/', programId: 'p1', pertemuanId: 'A_pu_1', token: token), startsWith('$origin/absen?'));
      expect(buatUrlAbsen(origin: 'http://localhost:5000', programId: 'p1', pertemuanId: 'A_pu_1', token: token), startsWith('http://localhost:5000/absen?'));
      for (final o in ['', 'portal.contoh.id', 'http://portal.contoh.id', 'https://portal.contoh.id/x', 'https://a@portal.contoh.id', 'https://portal.contoh.id?x=1', 'ftp://portal.contoh.id']) {
        expect(() => buatUrlAbsen(origin: o, programId: 'p1', pertemuanId: 'A_pu_1', token: token), throwsArgumentError, reason: o);
      }
    });

    test('id dan token berbentuk salah ditolak saat membuat', () {
      expect(() => buatUrlAbsen(origin: origin, programId: 'p&q', pertemuanId: 'A_pu_1', token: token), throwsArgumentError);
      expect(() => buatUrlAbsen(origin: origin, programId: '', pertemuanId: 'A_pu_1', token: token), throwsArgumentError);
      expect(() => buatUrlAbsen(origin: origin, programId: 'p1', pertemuanId: 'A_pu', token: token), throwsArgumentError);
      expect(() => buatUrlAbsen(origin: origin, programId: 'p1', pertemuanId: 'A_pu_1', token: 'pendek'), throwsArgumentError);
      expect(() => buatUrlAbsen(origin: origin, programId: 'p1', pertemuanId: 'A_pu_1', token: '${token}x'), throwsArgumentError);
    });

    test('urai: tanpa k hanya mengembalikan id; bidang salah bernilai null', () {
      expect(uraiUrlAbsen(Uri.parse('$origin/absen?p=bimbel-uji&s=A_pu_1')), (programId: 'bimbel-uji', pertemuanId: 'A_pu_1', token: null));
      expect(uraiUrlAbsen(Uri.parse('$origin/absen')), (programId: null, pertemuanId: null, token: null));
      // huruf aneh, spasi, persen, terlalu pendek/panjang
      expect(uraiUrlAbsen(Uri.parse('$origin/absen?p=a%20b&s=A_pu_1&k=pendek')), (programId: null, pertemuanId: 'A_pu_1', token: null));
      expect(uraiUrlAbsen(Uri.parse('$origin/absen?p=%C3%A9&s=a_b&k=${'x' * 17}')), (programId: null, pertemuanId: null, token: null));
      expect(uraiUrlAbsen(Uri.parse('$origin/absen?p=${'a' * 129}&s=${'a' * 500}&k=${'a' * 5000}')), (programId: null, pertemuanId: null, token: null));
      expect(uraiUrlAbsen(Uri.parse('$origin/absen?p=../x&s=A_pu_1')).programId, isNull);
      expect(uraiUrlAbsen(Uri.parse('$origin/absen?p=_x&s=A_pu_1')).programId, isNull);
    });

    test('urai: parameter ganda ditolak, bukan dipilih salah satu', () {
      final u = uraiUrlAbsen(Uri.parse('$origin/absen?p=a&p=b&s=A_pu_1&k=$token'));
      expect(u.programId, isNull);
      expect(u.pertemuanId, 'A_pu_1');
      expect(u.token, token);
    });

    test('urai: persen salah-bentuk tidak melempar', () {
      expect(() => uraiUrlAbsen(Uri.parse('$origin/absen?p=%ZZ&s=A_pu_1')), returnsNormally);
      expect(() => uraiUrlAbsen(Uri.parse('$origin/absen#/absen?p=%ZZ')), returnsNormally);
    });

    test('urai: query di fragmen (strategi hash) dibaca bila query kosong', () {
      final u = uraiUrlAbsen(Uri.parse('$origin/#/absen?p=bimbel-uji&s=A_pu_1&k=$token'));
      expect(u, (programId: 'bimbel-uji', pertemuanId: 'A_pu_1', token: token));
    });

    test('pembulatan QR: URL tipikal muat, URL terlalu panjang tidak', () {
      final tipikal = buatUrlAbsen(origin: origin, programId: 'a' * 20, pertemuanId: 'A_pu_1', token: token);
      expect(utf8.encode(tipikal).length, lessThanOrEqualTo(batasUrlQrByte));
      expect(urlAbsenMuatQr(tipikal), isTrue);
      final panjang = buatUrlAbsen(origin: 'https://${'a' * 40}.contoh.id', programId: 'a' * 40, pertemuanId: 'ABCDEFGHIJ_abcdefghijkl_12', token: token);
      expect(urlAbsenMuatQr(panjang), isFalse);
      expect(uraiUrlAbsen(Uri.parse(panjang)).token, token); // tetap bisa diurai
    });
  });

  group('validasi: vektor-validasi.json', () {
    final v = _baca('vektor-validasi.json') as Map<String, dynamic>;
    List<Map<String, dynamic>> daftar(String k) => (v[k] as List).cast<Map<String, dynamic>>();

    test('hitungKarakter', () {
      for (final x in daftar('hitungKarakter')) {
        expect(hitungKarakterTeks(x['teks'] as String), x['hasil'], reason: jsonEncode(x['teks']));
      }
    });

    test('suratMotivasi dan abstrak lewat pesan form', () {
      for (final x in daftar('suratMotivasi')) {
        expect(pesanSuratMotivasi(x['teks'] as String) == null, x['valid'], reason: '${x['catatan']}');
      }
      for (final x in daftar('abstrak')) {
        expect(pesanAbstrak(x['teks'] as String) == null, x['valid'], reason: '${x['catatan']}');
      }
    });

    test('noHp', () {
      for (final x in daftar('noHp')) {
        expect(normalNoHp(x['masukan']), x['hasil'], reason: jsonEncode(x['masukan']));
      }
    });

    test('kodeEnamDigit', () {
      for (final x in daftar('kodeEnamDigit')) {
        expect(normalKodeEnamDigit(x['masukan']), x['hasil'], reason: jsonEncode(x['masukan']));
      }
    });

    test('bentukMasukanKode', () {
      for (final x in daftar('bentukMasukanKode')) {
        final m = x['masukan'] as Map<String, dynamic>;
        expect(bentukMasukanKodeValid(token: m['token'], kode: m['kode']), x['valid'], reason: '${jsonEncode(m)} ${x['catatan']}');
      }
    });

    test('namaTampil', () {
      for (final x in daftar('namaTampil')) {
        expect(namaTampil(x['nama'] as String, x['mode'] as String), x['hasil'], reason: jsonEncode(x));
      }
    });
  });

  group('validasi: kasus tepi', () {
    test('batas surat 100..3000 dan abstrak 100..1500 (setelah normalisasi)', () {
      expect(pesanSuratMotivasi('x' * 99), 'Surat motivasi minimal 100 karakter.');
      expect(pesanSuratMotivasi('x' * 100), isNull);
      expect(pesanSuratMotivasi('x' * 3000), isNull);
      expect(pesanSuratMotivasi('x' * 3001), 'Surat motivasi maksimal 3000 karakter.');
      expect(pesanSuratMotivasi(null), isNotNull);
      expect(pesanSuratMotivasi('   ${'x' * 99}   '), isNotNull, reason: 'spasi tepi tidak dihitung');
      expect(pesanSuratMotivasi('${'x' * 49}\r\n${'x' * 49}'), isNotNull, reason: 'CRLF dihitung 1: 99 karakter');
      expect(pesanSuratMotivasi('${'x' * 49}\r\n${'x' * 50}'), isNull);
      expect(pesanAbstrak('x' * 99), isNotNull);
      expect(pesanAbstrak('x' * 100), isNull);
      expect(pesanAbstrak('x' * 1500), isNull);
      expect(pesanAbstrak('x' * 1501), isNotNull);
      expect(pesanAbstrak(null), isNotNull);
    });

    test('emoji dihitung dua (UTF-16)', () {
      expect(pesanAbstrak('😀' * 50), isNull);
      expect(pesanAbstrak('😀' * 49), isNotNull);
    });

    test('spasi Unicode di tepi dipangkas seperti JavaScript', () {
      expect(hitungKarakterTeks(' 　﻿abc '), 3);
      // U+0085 BUKAN spasi JS: tidak dipangkas (beda dengan String.trim Dart).
      expect(hitungKarakterTeks('\u0085abc'), 4);
    });

    test('alamat: bimbel >= 10, seminar >= 5, maks 300', () {
      expect(pesanAlamat('Jl. Mawar'), isNotNull); // 9
      expect(pesanAlamat('Jl. Mawar1'), isNull); // 10
      expect(pesanAlamat('Jl. 1', seminar: true), isNull);
      expect(pesanAlamat('Jl. ', seminar: true), isNotNull);
      expect(pesanAlamat('     ${'x' * 9}'), isNotNull);
      expect(pesanAlamat('x' * 300), isNull);
      expect(pesanAlamat('x' * 301), isNotNull);
      expect(pesanAlamat(null), isNotNull);
    });

    test('angkatan harus tepat 4 digit', () {
      expect(pesanAngkatan('2022'), isNull);
      for (final x in ['', '202', '20222', '20a2', ' 2022', '2022 ', '２０２２']) {
        expect(pesanAngkatan(x), isNotNull, reason: x);
      }
      expect(pesanAngkatan(null), isNotNull);
    });

    test('nomor HP: pesan dan batas', () {
      expect(pesanNoHp('0812 3456 7890'), isNull);
      expect(pesanNoHp('+6281234567890'), isNull);
      expect(pesanNoHp('0712345678'), 'Nomor HP tidak valid.');
      expect(pesanNoHp(null), isNotNull);
      expect(normalNoHp('+62'), isNull);
      expect(normalNoHp('62'), isNull);
    });

    test('kode absen', () {
      expect(pesanKodeAbsen('123 456'), isNull);
      expect(pesanKodeAbsen('12345'), isNotNull);
      expect(pesanKodeAbsen(null), isNotNull);
    });

    test('namaTampil: mode tak dikenal dianggap singkat; nama tiga kata; kata kedua berhuruf non-ASCII', () {
      expect(namaTampil('Siti Aminah', 'aneh'), 'Siti A.');
      expect(namaTampil('Siti Aminah Putri', 'singkat'), 'Siti A.');
      expect(namaTampil('Siti émile', 'singkat'), 'Siti É.');
      expect(namaTampil('Siti 😀x', 'singkat'), 'Siti 😀.');
      expect(namaTampil('Siti  Aminah', 'singkat'), 'Siti A.');
    });
  });

  group('gambar', () {
    test('ukuranTarget: tidak membesarkan', () {
      expect(ukuranTarget(800, 600, 1000), (lebar: 800, tinggi: 600));
      expect(ukuranTarget(1000, 1000, 1000), (lebar: 1000, tinggi: 1000));
      expect(ukuranTarget(1, 1, 1000), (lebar: 1, tinggi: 1));
    });

    test('ukuranTarget: rasio terjaga, sisi terpanjang tepat sisiMaks', () {
      expect(ukuranTarget(4000, 3000, 1000), (lebar: 1000, tinggi: 750));
      expect(ukuranTarget(3000, 4000, 1000), (lebar: 750, tinggi: 1000));
      expect(ukuranTarget(2000, 2000, 1000), (lebar: 1000, tinggi: 1000));
      final a = ukuranTarget(4032, 3024, 1000);
      expect(a.lebar, 1000);
      expect(a.tinggi, 750);
      final b = ukuranTarget(1001, 1000, 1000);
      expect(b.lebar, 1000);
      expect(b.tinggi, 999);
    });

    test('ukuranTarget: gambar sangat panjang tidak menjadi 0 piksel', () {
      expect(ukuranTarget(10000, 1, 1000), (lebar: 1000, tinggi: 1));
      expect(ukuranTarget(1, 10000, 100), (lebar: 1, tinggi: 100));
    });

    test('ukuranTarget: masukan tidak sah melempar', () {
      expect(() => ukuranTarget(0, 10, 100), throwsArgumentError);
      expect(() => ukuranTarget(10, -1, 100), throwsArgumentError);
      expect(() => ukuranTarget(10, 10, 0), throwsArgumentError);
    });

    test('tipeDariBytes: tanda tangan JPEG, PNG, WebP; selain itu null', () {
      expect(tipeDariBytes(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 0])), 'image/jpeg');
      expect(tipeDariBytes(Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0])), 'image/png');
      expect(tipeDariBytes(Uint8List.fromList([...'RIFF'.codeUnits, 1, 2, 3, 4, ...'WEBP'.codeUnits])), 'image/webp');
      expect(tipeDariBytes(Uint8List.fromList([...'RIFF'.codeUnits, 1, 2, 3, 4, ...'WAVE'.codeUnits])), isNull);
      expect(tipeDariBytes(Uint8List.fromList('GIF89a'.codeUnits)), isNull);
      expect(tipeDariBytes(Uint8List(0)), isNull);
      expect(tipeDariBytes(Uint8List.fromList([0xff, 0xd8])), isNull);
    });

    test('siapkanFoto (platform tanpa pengolah): bytes dikembalikan apa adanya', () async {
      final b = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]);
      final hasil = await siapkanFoto(b);
      expect(hasil.bytes, b);
      expect(hasil.tipe, 'image/jpeg');
      expect(hasil.lebar, 0);
      expect(hasil.tinggi, 0);
      final lain = await siapkanFoto(Uint8List.fromList([1, 2, 3]));
      expect(lain.tipe, 'application/octet-stream');
    });

    test('siapkanFoto: masukan kosong, terlalu besar, atau sisiMaks tidak sah menjadi galat Future', () async {
      await expectLater(siapkanFoto(Uint8List(0)), throwsArgumentError);
      await expectLater(siapkanFoto(Uint8List(masukanMaksByte + 1)), throwsArgumentError);
      await expectLater(siapkanFoto(Uint8List(3), sisiMaks: 0), throwsArgumentError);
    });
  });

  group('peringkat', () {
    BarisSkor b(String uid, String nama, int poin, [int hadir = 0]) => (uid: uid, nama: nama, poin: poin, hadir: hadir);

    test('kompetisi standar 1,2,2,4 dan urutan poin desc, hadir desc, nama asc', () {
      final hasil = hitungPeringkat([
        b('u1', 'Budi', 10, 1),
        b('u2', 'Citra', 30, 3),
        b('u3', 'Ani', 20, 2),
        b('u4', 'Dewi', 20, 5),
        b('u5', 'Eka', 20, 5),
      ]);
      expect(hasil.map((e) => e.uid).toList(), ['u2', 'u4', 'u5', 'u3', 'u1']);
      expect(hasil.map((e) => e.peringkat).toList(), [1, 2, 2, 2, 5]);
    });

    test('contoh klasik 1,2,2,4', () {
      final hasil = hitungPeringkat([b('a', 'A', 50), b('b', 'B', 40), b('c', 'C', 40), b('d', 'D', 10)]);
      expect(hasil.map((e) => e.peringkat).toList(), [1, 2, 2, 4]);
    });

    test('nama menaik tanpa beda huruf besar/kecil, uid memecah seri total, masukan tidak diubah', () {
      final masukan = [b('u2', 'budi', 5), b('u1', 'Budi', 5), b('u3', 'Ani', 5)];
      final salinan = List.of(masukan);
      final hasil = hitungPeringkat(masukan);
      expect(hasil.map((e) => e.uid).toList(), ['u3', 'u1', 'u2']);
      expect(masukan, salinan);
    });

    test('daftar kosong, satu baris, semua seri, poin 0 dan nama kosong', () {
      expect(hitungPeringkat([]), isEmpty);
      expect(hitungPeringkat([b('a', 'A', 0)]).single.peringkat, 1);
      expect(hitungPeringkat([b('a', 'A', 7), b('b', 'B', 7), b('c', 'C', 7)]).map((e) => e.peringkat), [1, 1, 1]);
      final hasil = hitungPeringkat([b('a', '', 0), b('b', '  ', 0), b('c', 'Z', 0)]);
      expect(hasil.length, 3);
      expect(labelNama(''), '(tanpa nama)');
      expect(labelNama('  Budi '), 'Budi');
    });

    test('posisiSaya: ditemukan, tak ditemukan, dan 300+', () {
      final daftar = [for (var i = 0; i < 12; i++) b('u$i', 'N$i', 100 - i)];
      expect(posisiSaya(daftar, 'u11'), (peringkat: 12, tampil: '12', total: 12));
      expect(posisiSaya(daftar, 'u0'), (peringkat: 1, tampil: '1', total: 12));
      expect(posisiSaya(daftar, 'tidakada'), (peringkat: null, tampil: '-', total: 12));
      expect(posisiSaya([], 'x'), (peringkat: null, tampil: '-', total: 0));
    });

    test('posisiSaya: daftar penuh 300 tanpa uid berarti di bawah batas -> 300+', () {
      final penuh = [for (var i = 0; i < 300; i++) b('u$i', 'N$i', 1000 - i)];
      expect(posisiSaya(penuh, 'u299').tampil, '300');
      expect(posisiSaya(penuh, 'orangLuar'), (peringkat: null, tampil: '300+', total: 300));
      final kurang = penuh.sublist(0, 299);
      expect(posisiSaya(kurang, 'orangLuar').tampil, '-');
    });

    test('posisiSaya: batas kustom dan peringkat melewati batas', () {
      final daftar = [for (var i = 0; i < 10; i++) b('u$i', 'N$i', 100 - i)];
      expect(posisiSaya(daftar, 'u7', batas: 5), (peringkat: 8, tampil: '5+', total: 10));
      expect(posisiSaya(daftar, 'u4', batas: 5).tampil, '5');
    });

    test('posisiSaya: peserta seri memakai peringkat bersama', () {
      final daftar = [b('a', 'A', 10), b('b', 'B', 10), b('c', 'C', 5)];
      expect(posisiSaya(daftar, 'b').peringkat, 1);
      expect(posisiSaya(daftar, 'c').peringkat, 3);
    });

    test('klasemenKelas: jumlah dan total poin per kelas, urut total poin', () {
      BarisSkorKelas k(String uid, String kelas, int poin) => (uid: uid, nama: uid, kelas: kelas, poin: poin, hadir: 0);
      final hasil = klasemenKelas([k('1', 'A', 10), k('2', 'B', 40), k('3', 'A', 20), k('4', 'B', 5), k('5', 'C', 45)]);
      expect(hasil.map((e) => e.kelas).toList(), ['B', 'C', 'A']);
      expect(hasil.map((e) => e.jumlah).toList(), [2, 1, 2]);
      expect(hasil.map((e) => e.totalPoin).toList(), [45, 45, 30]);
    });

    test('klasemenKelas: seri total poin diurut label; kosong dan label kosong aman', () {
      BarisSkorKelas k(String kelas, int poin) => (uid: 'u', nama: 'n', kelas: kelas, poin: poin, hadir: 0);
      expect(klasemenKelas([]), isEmpty);
      final hasil = klasemenKelas([k('B', 10), k('A', 10), k('', 3), k('  ', 4), k(' A ', 0)]);
      expect(hasil.map((e) => e.label).toList(), ['A', 'B', 'Tanpa kelas']);
      expect(hasil.first, (kelas: 'A', label: 'A', jumlah: 2, totalPoin: 10));
      expect(hasil.last, (kelas: '', label: 'Tanpa kelas', jumlah: 2, totalPoin: 7));
      expect(labelKelas('   '), 'Tanpa kelas');
    });
  });

  group('lencana', () {
    // Program uji: 2 kelas x 3 mapel x 3 fase.
    final pertemuan = <PertemuanProgram>[
      for (final kelas in ['A', 'B'])
        for (final mapel in ['pu', 'pk', 'lbi'])
          for (final fase in [1, 2, 3]) (id: '${kelas}_${mapel}_$fase', mapel: mapel, fase: fase, kelas: kelas),
    ];

    AbsenSaya hadir(String kelas, String mapel, int fase, {bool lintas = false, int bonus = 0}) =>
        (pertemuanId: '${kelas}_${mapel}_$fase', mapel: mapel, fase: fase, lintas: lintas, bonus: bonus);

    Map<String, Lencana> hitung(List<AbsenSaya> absen, {String kelas = 'A', int abstrak = 0, List<PertemuanProgram>? daftar}) => {
      for (final l in hitungLencana(absen, pertemuan: daftar ?? pertemuan, kelasSaya: kelas, abstrakDiterima: abstrak)) l.kode: l,
    };

    test('urutan dan kode tujuh lencana tetap', () {
      expect(hitungLencana([], pertemuan: pertemuan, kelasSaya: 'A', abstrakDiterima: 0).map((l) => l.kode).toList(), KodeLencana.semua);
      expect(KodeLencana.semua.length, 7);
    });

    test('tanpa absen: tidak ada yang diraih, kemajuan nol', () {
      final h = hitung([]);
      for (final l in h.values) {
        expect(l.diraih, isFalse, reason: l.kode);
        expect(l.kemajuan, 0, reason: l.kode);
        expect(l.judul, isNotEmpty);
        expect(l.deskripsi, isNotEmpty);
      }
    });

    test('hadir perdana setelah satu absen', () {
      final h = hitung([hadir('A', 'pu', 1)]);
      expect(h[KodeLencana.hadirPerdana]!.diraih, isTrue);
      expect(h[KodeLencana.hadirPerdana]!.kemajuan, 1);
      expect(h[KodeLencana.lengkapMapel]!.diraih, isFalse);
      expect(h[KodeLencana.lengkapMapel]!.kemajuan, closeTo(1 / 3, 1e-9));
      expect(h[KodeLencana.penjelajah]!.kemajuan, closeTo(1 / 3, 1e-9));
      expect(h[KodeLencana.faseSatuPenuh]!.kemajuan, closeTo(1 / 3, 1e-9));
    });

    test('lengkap satu mapel: 3 dari 3 fase satu mapel; dua dari tiga belum', () {
      final dua = hitung([hadir('A', 'pu', 1), hadir('A', 'pu', 2)]);
      expect(dua[KodeLencana.lengkapMapel]!.diraih, isFalse);
      expect(dua[KodeLencana.lengkapMapel]!.kemajuan, closeTo(2 / 3, 1e-9));
      final tiga = hitung([hadir('A', 'pu', 1), hadir('A', 'pu', 2), hadir('A', 'pu', 3)]);
      expect(tiga[KodeLencana.lengkapMapel]!.diraih, isTrue);
      expect(tiga[KodeLencana.lengkapMapel]!.kemajuan, 1);
      expect(tiga[KodeLencana.faseSatuPenuh]!.diraih, isFalse);
    });

    test('tiga mapel berbeda satu fase tidak melengkapi mapel mana pun', () {
      final h = hitung([hadir('A', 'pu', 1), hadir('A', 'pk', 1), hadir('A', 'lbi', 1)]);
      expect(h[KodeLencana.lengkapMapel]!.diraih, isFalse);
      expect(h[KodeLencana.faseSatuPenuh]!.diraih, isTrue);
      expect(h[KodeLencana.penjelajah]!.diraih, isTrue);
    });

    test('satu fase penuh: semua mapel kelas sendiri di satu fase', () {
      final h = hitung([hadir('A', 'pu', 2), hadir('A', 'pk', 2)]);
      expect(h[KodeLencana.faseSatuPenuh]!.diraih, isFalse);
      expect(h[KodeLencana.faseSatuPenuh]!.kemajuan, closeTo(2 / 3, 1e-9));
      final penuh = hitung([hadir('A', 'pu', 2), hadir('A', 'pk', 2), hadir('A', 'lbi', 2)]);
      expect(penuh[KodeLencana.faseSatuPenuh]!.diraih, isTrue);
    });

    test('hadir di kelas lain untuk pasangan mapel-fase yang sama ikut menutup tuntutan kelas sendiri', () {
      final h = hitung([hadir('A', 'pu', 1), hadir('A', 'pu', 2), hadir('B', 'pu', 3, lintas: true)]);
      expect(h[KodeLencana.lengkapMapel]!.diraih, isTrue);
      expect(h[KodeLencana.lintasKelas]!.diraih, isTrue);
    });

    test('kelas sendiri menentukan tuntutan: kelas yang tidak punya pertemuan tidak meraih lengkap/fase', () {
      final h = hitung([hadir('A', 'pu', 1), hadir('A', 'pu', 2), hadir('A', 'pu', 3)], kelas: 'Z');
      expect(h[KodeLencana.lengkapMapel]!.diraih, isFalse);
      expect(h[KodeLencana.faseSatuPenuh]!.diraih, isFalse);
      expect(h[KodeLencana.lengkapMapel]!.kemajuan, 0);
    });

    test('penjelajah: semua mapel program (daftar ketujuh mapel)', () {
      final tujuh = ['pu', 'ppu', 'pbm', 'pk', 'lbi', 'lbe', 'pm'];
      final daftar = [for (final m in tujuh) (id: 'A_${m}_1', mapel: m, fase: 1, kelas: 'A')];
      final enam = [for (final m in tujuh.take(6)) hadir('A', m, 1)];
      final h6 = hitung(enam, daftar: daftar);
      expect(h6[KodeLencana.penjelajah]!.diraih, isFalse);
      expect(h6[KodeLencana.penjelajah]!.kemajuan, closeTo(6 / 7, 1e-9));
      final h7 = hitung([...enam, hadir('A', 'pm', 1)], daftar: daftar);
      expect(h7[KodeLencana.penjelajah]!.diraih, isTrue);
    });

    test('penjelajah dengan daftar pertemuan kosong memakai tujuh mapel bawaan', () {
      final tujuh = [for (final m in Kontrak.mapelBawaan) hadir('A', m.id, 1)];
      expect(tujuh.length, 7);
      expect(hitung(tujuh.take(6).toList(), daftar: []) [KodeLencana.penjelajah]!.diraih, isFalse);
      expect(hitung(tujuh, daftar: [])[KodeLencana.penjelajah]!.diraih, isTrue);
      // tanpa daftar: lengkap/fase tidak bisa diraih dan tidak membagi nol
      expect(hitung(tujuh, daftar: [])[KodeLencana.lengkapMapel]!.kemajuan, 0);
    });

    test('mapel yang tidak ada di program tidak dihitung untuk penjelajah', () {
      final h = hitung([hadir('A', 'xx', 1), hadir('A', 'yy', 1)]);
      expect(h[KodeLencana.penjelajah]!.kemajuan, 0);
      expect(h[KodeLencana.hadirPerdana]!.diraih, isTrue);
    });

    test('lintas kelas dan dapat bonus', () {
      expect(hitung([hadir('A', 'pu', 1, bonus: 0)])[KodeLencana.dapatBonus]!.diraih, isFalse);
      expect(hitung([hadir('A', 'pu', 1, bonus: 3)])[KodeLencana.dapatBonus]!.diraih, isTrue);
      expect(hitung([hadir('A', 'pu', 1)])[KodeLencana.lintasKelas]!.diraih, isFalse);
      expect(hitung([hadir('B', 'pu', 1, lintas: true)])[KodeLencana.lintasKelas]!.diraih, isTrue);
    });

    test('abstrak diterima: > 0; negatif dan nol tidak', () {
      expect(hitung([], abstrak: 1)[KodeLencana.abstrakDiterima]!.diraih, isTrue);
      expect(hitung([], abstrak: 0)[KodeLencana.abstrakDiterima]!.diraih, isFalse);
      expect(hitung([], abstrak: -1)[KodeLencana.abstrakDiterima]!.diraih, isFalse);
      expect(hitung([], abstrak: 2)[KodeLencana.abstrakDiterima]!.kemajuan, 1);
    });

    test('absen ganda untuk pertemuan yang sama dihitung sekali', () {
      final h = hitung([hadir('A', 'pu', 1), hadir('A', 'pu', 1), hadir('A', 'pu', 1)]);
      expect(h[KodeLencana.lengkapMapel]!.diraih, isFalse);
      expect(h[KodeLencana.lengkapMapel]!.kemajuan, closeTo(1 / 3, 1e-9));
    });

    test('kemajuan selalu 0..1 dan diraih berarti kemajuan 1', () {
      final semua = hitung([for (final p in pertemuan) hadir(p.kelas, p.mapel, p.fase, lintas: p.kelas == 'B', bonus: 1)], abstrak: 3);
      for (final l in semua.values) {
        expect(l.kemajuan, inInclusiveRange(0, 1), reason: l.kode);
        expect(l.diraih, isTrue, reason: l.kode);
        expect(l.kemajuan, 1, reason: l.kode);
      }
    });
  });
}
