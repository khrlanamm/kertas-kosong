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
}
