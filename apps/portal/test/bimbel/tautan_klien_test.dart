import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/bimbel/tautan.dart';

// Pemeriksaan tambahan di sisi klien untuk host yang dibaca peramban sebagai alamat IPv4 (aturan WHATWG: label terakhir
// angka atau berawalan 0x). Server (skema.ts dan firestore.rules) belum memeriksanya, jadi bagian ini TIDAK ada di
// functions/test/fixtures/bimbel/vektor-tautan.json; vektor itu tetap dijalankan pembantu1_test.dart.

void main() {
  group('hostBerbentukAngka', () {
    test('label terakhir angka desimal, oktal, atau berawalan 0x dianggap alamat IP', () {
      for (final h in ['127.0.0.1', '127.1', '0x7f.0.0.1', '0xc0.0xa8.0.1', '0177.0.0.1', '192.168.0.0x1', 'contoh.0x7f', 'a.b.123', '0x', '0X7F.0.0.1', '2130706433']) {
        expect(hostBerbentukAngka(h), isTrue, reason: h);
      }
    });

    test('nama host biasa bukan alamat IP, juga bila label lain memuat angka atau 0x', () {
      for (final h in ['contoh.id', 'meet.google.com', '0x7f.contoh.id', '127.contoh.id', 's3.contoh.id', 'a1.b2.c3d.id', 'contoh2.id', 'x0x7f.id', 'contoh.id0x']) {
        expect(hostBerbentukAngka(h), isFalse, reason: h);
      }
    });
  });

  group('uraiTautanHttps dan turunannya menolak host berbentuk alamat IP', () {
    const ditolak = [
      'https://0x7f.0.0.1/',
      'https://0x7f.0.0.1/admin',
      'https://0xc0.0xa8.0.1/x',
      'https://0177.0.0.1/',
      'https://127.1/',
      'https://192.168.0.0x1/',
      'https://contoh.0x7f/',
      'https://a.b.123/x',
    ];

    test('uraiTautanHttps, tautanHttps, dan hostDari', () {
      for (final u in ditolak) {
        expect(uraiTautanHttps(u), isNull, reason: u);
        expect(tautanHttps(u), isFalse, reason: u);
        expect(hostDari(u), isNull, reason: u);
      }
    });

    test('tautan materi dan abstrak', () {
      for (final u in ditolak) {
        expect(tautanMateriValid(u), isFalse, reason: u);
        expect(tautanAbstrakValid(u), isFalse, reason: u);
      }
      expect(tautanAbstrakValid(''), isTrue);
    });

    test('host biasa tetap sah', () {
      for (final u in ['https://contoh.id/materi', 'https://0x7f.contoh.id/x', 'https://127.contoh.id/', 'https://s3.contoh.id/a', 'https://contoh.id/0x7f.0.0.1']) {
        expect(tautanHttps(u), isTrue, reason: u);
      }
      expect(hostDari('https://0x7f.contoh.id/x'), '0x7f.contoh.id');
    });

    test('Meet dan rekaman yang sah tidak terpengaruh', () {
      expect(tautanMeetValid('https://meet.google.com/abc-defg-hij'), isTrue);
      expect(tautanMeetValid('https://us02web.zoom.us/j/123'), isTrue);
      expect(tautanRekamanValid('https://us02web.zoom.us/rec/share/abc'), isTrue);
      expect(tautanRekamanValid('https://drive.google.com/file/d/1/view'), isTrue);
    });
  });

  // Server menerima tautan tanpa ruang atau berkas (vektor-tautan.json: aturannya menjaga host, bukan kelengkapan), jadi bantuan ini
  // hanya ada di dialog portal.
  group('kelengkapan tautan rapat dan rekaman (b1-03)', () {
    test('meetPunyaRuang', () {
      for (final u in ['https://meet.google.com/abc-defg-hij', 'https://meet.google.com/abc-defg-hij?authuser=0', 'https://us05web.zoom.us/j/123456789?pwd=x', 'https://zoom.us/my/nama']) {
        expect(meetPunyaRuang(u), isTrue, reason: u);
      }
      for (final u in [
        'https://meet.google.com',
        'https://meet.google.com/',
        'https://meet.google.com/new',
        'https://meet.google.com/landing?hs=197',
        'https://meet.google.com/?authuser=0',
        'https://meet.google.com?authuser=0',
        'https://meet.google.com/#x',
        'https://zoom.us',
        'https://us05web.zoom.us/meeting/tZ0contoh/ics?icsToken=98contoh',
        'bukan tautan',
        null,
      ]) {
        expect(meetPunyaRuang(u), isFalse, reason: '$u');
      }
    });

    test('rekamanPunyaBerkas', () {
      for (final u in ['https://drive.google.com/file/d/1/view', 'https://www.youtube.com/watch?v=abc', 'https://youtu.be/abc', 'https://us02web.zoom.us/rec/share/abc']) {
        expect(rekamanPunyaBerkas(u), isTrue, reason: u);
      }
      for (final u in ['https://drive.google.com', 'https://drive.google.com/', 'https://www.youtube.com/', 'https://youtu.be/?si=x', '', null]) {
        expect(rekamanPunyaBerkas(u), isFalse, reason: '$u');
      }
    });
  });

  group('rapikanTautan (b1-05, b1-13)', () {
    const meet = 'https://meet.google.com/abc-defg-hij';

    test('bentuk yang disalin aplikasi Meet, Kalender, dan Zoom menjadi satu tautan sah', () {
      for (final (tempel, hasil) in [
        ('  $meet ', meet),
        ('meet.google.com/abc-defg-hij', meet),
        ('Https://meet.google.com/abc-defg-hij', meet),
        ('HTTP://meet.google.com/abc-defg-hij', meet),
        ('Meet.Google.com/abc-defg-hij', meet),
        ('($meet)', meet),
        ('<$meet>', meet),
        ('Kelas malam ini di $meet.', meet),
        ('"$meet",', meet),
        (
          'Kelas A\nSenin, 1 Maret · 19.00 sampai 20.30\nInfo bergabung Google Meet\nLink panggilan video: $meet\n'
              'Atau panggil: (US) +1 234-567-8901 PIN: 123 456 789#\nNomor telepon lainnya: https://tel.meet/abc-defg-hij?pin=1234567890123',
          meet,
        ),
        (
          'Panitia is inviting you to a scheduled Zoom meeting.\n\nJoin Zoom Meeting\nhttps://us05web.zoom.us/j/12345678901?pwd=AbC123.1\n\n'
              'Meeting ID: 123 4567 8901\nPasscode: rahasia',
          'https://us05web.zoom.us/j/12345678901?pwd=AbC123.1',
        ),
      ]) {
        expect(rapikanTautan(tempel, sah: tautanMeetValid, tepat: tautanMasukRuang), hasil, reason: tempel);
      }
    });

    test('tautan yang masuk ruangnya didahulukan dari tautan lain yang juga sah (A10-t01)', () {
      const zoom = 'https://us05web.zoom.us/j/12345678901?pwd=AbC123.1';
      for (final (tempel, hasil) in [
        // Undangan rapat berulang memuat berkas kalendernya lebih dulu.
        (
          'Panitia is inviting you to a scheduled Zoom meeting.\n\nTopic: Kelas A\nTime: Mar 1, 2027 07:00 PM Jakarta\n        Every week on Mon\n'
              'Please download and import the following iCalendar (.ics) files to your calendar system.\n'
              'Weekly: https://us05web.zoom.us/meeting/tZ0contoh/ics?icsToken=98contoh\n\nJoin Zoom Meeting\n$zoom\n\n'
              'Meeting ID: 123 4567 8901\nPasscode: rahasia',
          zoom,
        ),
        ('Pasang Zoom dari https://zoom.us/download lalu buka $zoom', zoom),
        ('Buka meet.google.com lalu $meet', meet),
        ('https://meet.google.com/ $meet', meet),
        ('Webinar: https://zoom.us/meeting/tZ0contoh/ics https://zoom.us/w/123?tk=x', 'https://zoom.us/w/123?tk=x'),
        ('https://zoom.us/ https://zoom.us/my/kelasa', 'https://zoom.us/my/kelasa'),
        ('https://zoom.us/ https://zoom.us/wc/123/join', 'https://zoom.us/wc/123/join'),
        // Tidak ada yang masuk ruang: yang pertama sah dipakai, lalu dialognya yang menolak bila perlu.
        ('Daftar dulu di https://us05web.zoom.us/meeting/register/tZ0contoh ya', 'https://us05web.zoom.us/meeting/register/tZ0contoh'),
        ('Kalender: https://us05web.zoom.us/meeting/tZ0contoh/ics?icsToken=98contoh', 'https://us05web.zoom.us/meeting/tZ0contoh/ics?icsToken=98contoh'),
      ]) {
        expect(rapikanTautan(tempel, sah: tautanMeetValid, tepat: tautanMasukRuang), hasil, reason: tempel);
      }
      expect(
        rapikanTautan('Dari drive.google.com: https://drive.google.com/file/d/1/view', sah: tautanRekamanValid, tepat: rekamanPunyaBerkas),
        'https://drive.google.com/file/d/1/view',
      );
    });

    test('kodeSandiTerbuang: tempelan menyebut kode sandi yang tidak ada di tautannya (A10-t03)', () {
      const rekaman = 'https://us02web.zoom.us/rec/share/abc';
      for (final kata in ['Passcode: x1y2', 'Access Passcode: x1y2', 'Kode sandi: x1y2', 'Kata Sandi: x1y2', 'password x1y2']) {
        expect(kodeSandiTerbuang('Rekaman kelas\n$rekaman\n$kata', rekaman), isTrue, reason: kata);
        expect(kodeSandiTerbuang('$rekaman?pwd=x1y2 $kata', '$rekaman?pwd=x1y2'), isFalse, reason: 'sudah ada di tautannya: $kata');
      }
      expect(kodeSandiTerbuang(rekaman, rekaman), isFalse);
      expect(kodeSandiTerbuang('  $rekaman ', rekaman), isFalse);
      expect(kodeSandiTerbuang('Rekaman kelas A: $rekaman', rekaman), isFalse);
      expect(kodeSandiTerbuang('', ''), isFalse);
      expect(kodeSandiTerbuang('$meet Kata sandi Wi-Fi: x1y2', meet), isFalse, reason: 'Google Meet tidak memakai kode sandi');
    });

    test('alamat YouTube di browser ponsel menjadi alamat yang diterima server, dengan jalur yang sama', () {
      expect(rapikanTautan('https://m.youtube.com/watch?v=aBc&t=10s', sah: tautanRekamanValid, tepat: rekamanPunyaBerkas), 'https://www.youtube.com/watch?v=aBc&t=10s');
      expect(rapikanTautan('m.youtube.com/watch?v=aBc', sah: tautanRekamanValid, tepat: rekamanPunyaBerkas), 'https://www.youtube.com/watch?v=aBc');
      expect(rapikanTautan('  ', sah: tautanRekamanValid, tepat: rekamanPunyaBerkas), '', reason: 'kosong menghapus rekaman');
    });

    test('yang tidak memuat tautan sah dikembalikan apa adanya, jadi tetap ditolak', () {
      for (final u in [
        'meet.google.com.palsu.id/x',
        'https://meet.google.com@evil.example',
        'https://evilzoom.us/j/1',
        'https://meet.google.com:8443/abc',
        'https://docs.google.com/document/d/1',
        'kode rapatnya abc-defg-hij',
        'https://',
        '',
      ]) {
        final hasil = rapikanTautan(' $u ', sah: tautanMeetValid, tepat: tautanMasukRuang);
        expect(hasil, u);
        expect(tautanMeetValid(hasil), isFalse, reason: u);
      }
    });

    test('tautan sah di vektor-tautan.json tidak berubah', () {
      final vektor = (jsonDecode(File('../../functions/test/fixtures/bimbel/vektor-tautan.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();
      final diperiksa = <String, int>{};
      for (final x in vektor.where((x) => x['valid'] == true)) {
        final aturan = switch (x['jenis']) {
          'meet' => (sah: tautanMeetValid, tepat: tautanMasukRuang),
          'rekaman' => (sah: tautanRekamanValid, tepat: rekamanPunyaBerkas),
          _ => null,
        };
        if (aturan == null) continue;
        diperiksa.update(x['jenis'] as String, (n) => n + 1, ifAbsent: () => 1);
        expect(rapikanTautan(x['url'] as String, sah: aturan.sah, tepat: aturan.tepat), x['url']);
      }
      expect(diperiksa.keys, containsAll(['meet', 'rekaman']));
    });
  });
}
