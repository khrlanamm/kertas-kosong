import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/layanan/bimbel/tulis_pertemuan.dart';
import 'package:portal/util/bimbel/tautan.dart';

// Tulis klien fasilitator harus lolos firestore.rules (pertemuan: hanya catatan, linkRekaman, diperbarui, diperbaruiOleh;
// meet: kunci persis tautan, diperbarui, diperbaruiOleh). Rules ditiru di sini dengan pembantu murni supaya setiap perubahan
// bentuk dokumen langsung ketahuan tanpa emulator.

const String uid = 'uid-fasil-1';

bool _waktuServer(Object? v) => v is FieldValue;

/// Tiruan `meetValid` + syarat uid dan waktu di firestore.rules.
bool meetLolosRules(Map<String, Object?> d, String uidPenulis) =>
    d.keys.toSet().difference({'tautan', 'diperbarui', 'diperbaruiOleh'}).isEmpty &&
    d.keys.length == 3 &&
    tautanMeetValid(d['tautan']) &&
    _waktuServer(d['diperbarui']) &&
    d['diperbaruiOleh'] == uidPenulis;

/// Tiruan aturan update `pertemuan` untuk fasilitator slot: kolom yang berubah hanya yang diizinkan, `diperbarui` waktu server,
/// `diperbaruiOleh` uid sendiri, isi valid.
bool pertemuanLolosRules(Map<String, Object?> d, String uidPenulis) {
  const boleh = {'catatan', 'linkRekaman', 'diperbarui', 'diperbaruiOleh'};
  if (d.keys.any((k) => !boleh.contains(k))) return false;
  if (!_waktuServer(d['diperbarui']) || d['diperbaruiOleh'] != uidPenulis) return false;
  final catatan = d['catatan'] as String? ?? '';
  final rekaman = d['linkRekaman'] as String? ?? '';
  return catatan.length <= 1000 && bukanTautanRapat(catatan) && (rekaman.isEmpty || tautanRekamanValid(rekaman));
}

void main() {
  group('dokumenMeet', () {
    test('kunci persis seperti rules dan waktu server', () {
      final d = dokumenMeet(tautan: ' https://meet.google.com/abc-defg-hij ', uid: uid);
      expect(d.keys.toSet(), {'tautan', 'diperbarui', 'diperbaruiOleh'});
      expect(d['tautan'], 'https://meet.google.com/abc-defg-hij');
      expect(d['diperbaruiOleh'], uid);
      expect(d['diperbarui'], isA<FieldValue>());
      expect(meetLolosRules(d, uid), isTrue);
    });

    test('uid lain atau kunci tambahan ditolak tiruan rules (penjaga tes)', () {
      final d = dokumenMeet(tautan: 'https://zoom.us/j/123456789', uid: uid);
      expect(meetLolosRules(d, 'uid-lain'), isFalse);
      expect(meetLolosRules({...d, 'dibuat': 1}, uid), isFalse);
      expect(meetLolosRules({'tautan': d['tautan'], 'diperbarui': d['diperbarui']}, uid), isFalse);
    });

    test('subdomain Zoom lolos', () {
      expect(meetLolosRules(dokumenMeet(tautan: 'https://us02web.zoom.us/j/123456789', uid: uid), uid), isTrue);
    });
  });

  group('perubahanPertemuan', () {
    test('hanya kolom yang diizinkan fasilitator', () {
      final d = perubahanPertemuan(linkRekaman: ' https://youtu.be/abc123 ', catatan: ' Bahan bab 1. ', uid: uid);
      expect(d.keys.toSet(), {'linkRekaman', 'catatan', 'diperbarui', 'diperbaruiOleh'});
      expect(d['linkRekaman'], 'https://youtu.be/abc123');
      expect(d['catatan'], 'Bahan bab 1.');
      expect(d['diperbaruiOleh'], uid);
      expect(d['diperbarui'], isA<FieldValue>());
      expect(pertemuanLolosRules(d, uid), isTrue);
    });

    test('rekaman kosong boleh (menghapus tautan)', () {
      final d = perubahanPertemuan(linkRekaman: '', catatan: '', uid: uid);
      expect(d['linkRekaman'], '');
      expect(pertemuanLolosRules(d, uid), isTrue);
    });

    test('kolom yang tidak diubah tidak ikut ditulis, supaya isian orang lain tidak terhapus (r3-21)', () {
      final catatan = perubahanPertemuan(catatan: ' Bab 1 ', uid: uid);
      expect(catatan.keys.toSet(), {'catatan', 'diperbarui', 'diperbaruiOleh'});
      expect(catatan['catatan'], 'Bab 1');
      expect(pertemuanLolosRules(catatan, uid), isTrue);
      final rekaman = perubahanPertemuan(linkRekaman: '', uid: uid);
      expect(rekaman.keys.toSet(), {'linkRekaman', 'diperbarui', 'diperbaruiOleh'});
      expect(rekaman['linkRekaman'], '', reason: 'dikosongkan dengan sengaja tetap ditulis');
    });

    test('tidak pernah memuat kolom jadwal atau absen', () {
      final d = perubahanPertemuan(linkRekaman: '', catatan: 'x', uid: uid);
      for (final k in ['mulai', 'selesai', 'absenDibuka', 'absenSampai', 'bukaKe', 'judul', 'kelas', 'mapel', 'fase']) {
        expect(d.containsKey(k), isFalse, reason: k);
      }
    });
  });

  group('pesan galat tautan Meet', () {
    test('kosong', () => expect(galatTautanMeet('   '), 'Tautan Meet belum diisi.'));

    test('host tidak diizinkan memberi pesan yang menyebut host yang diizinkan', () {
      for (final salah in ['https://example.com/rapat', 'http://meet.google.com/abc', 'https://meet.google.com.palsu.id/x', 'meet.google.com/abc', 'https://evil.zoom.us.example.com/j/1']) {
        final pesan = galatTautanMeet(salah);
        expect(pesan, isNotNull, reason: salah);
        expect(pesan, contains('meet.google.com'));
        expect(pesan, contains('zoom.us'));
      }
    });

    test('tautan sah', () {
      expect(galatTautanMeet('https://meet.google.com/abc-defg-hij'), isNull);
      expect(galatTautanMeet(' https://zoom.us/j/123456789 '), isNull);
    });

    test('tanpa kode ruang: pesannya menyebut yang kurang (b1-03)', () {
      for (final u in ['https://meet.google.com', 'https://meet.google.com/', 'https://meet.google.com/new', 'https://meet.google.com/?authuser=0', 'https://zoom.us']) {
        expect(galatTautanMeet(u), startsWith('Tautan ini belum memuat kode ruangnya.'), reason: u);
        expect(tautanMeetValid(u), isTrue, reason: 'yang sudah tersimpan tetap bisa dibuka peserta');
      }
    });
  });

  group('pesan galat tautan rekaman', () {
    test('kosong boleh', () => expect(galatTautanRekaman(''), isNull));

    test('tautan Meet ditolak dengan pesan tersendiri', () {
      expect(galatTautanRekaman('https://meet.google.com/abc-defg-hij'), contains('tautan rapat'));
      expect(galatTautanRekaman('https://zoom.us/j/123456789'), contains('tautan rapat'));
    });

    test('Zoom hanya dengan jalur /rec/', () {
      expect(galatTautanRekaman('https://us02web.zoom.us/rec/share/abc'), isNull);
      expect(galatTautanRekaman('https://us02web.zoom.us/profile'), isNotNull);
    });

    test('host lain ditolak, host rekaman lolos', () {
      expect(galatTautanRekaman('https://example.com/video'), contains('Google Drive'));
      expect(galatTautanRekaman('https://docs.google.com/document/d/1'), isNotNull);
      expect(galatTautanRekaman('https://drive.google.com/file/d/1/view'), isNull);
      expect(galatTautanRekaman('https://www.youtube.com/watch?v=abc'), isNull);
      expect(galatTautanRekaman('https://youtu.be/abc'), isNull);
    });

    test('tanpa berkas atau video: pesannya menyebut yang kurang (b1-03)', () {
      for (final u in ['https://drive.google.com', 'https://drive.google.com/', 'https://www.youtube.com/']) {
        expect(galatTautanRekaman(u), startsWith('Tautan ini belum menuju satu rekaman.'), reason: u);
      }
    });
  });

  group('pesan galat catatan', () {
    test('kosong dan wajar lolos', () {
      expect(galatCatatan(''), isNull);
      expect(galatCatatan('Bahan: bab 1 sampai 3.'), isNull);
    });

    test('batas 1000 karakter', () {
      expect(galatCatatan('a' * 1000), isNull);
      expect(galatCatatan('a' * 1001), contains('1000'));
    });

    test('tautan rapat di catatan ditolak', () {
      expect(galatCatatan('Gabung di https://meet.google.com/abc-defg-hij'), contains('tautan rapat'));
      expect(galatCatatan('zoom.us/j/12345'), contains('tautan rapat'));
      expect(galatCatatan('MEET.GOOGLE.COM'), contains('tautan rapat'));
    });

    test('catatan yang ditolak juga ditolak tiruan rules', () {
      expect(pertemuanLolosRules({...perubahanPertemuan(linkRekaman: '', catatan: '', uid: uid), 'catatan': 'meet.google.com/x'}, uid), isFalse);
    });
  });
}
