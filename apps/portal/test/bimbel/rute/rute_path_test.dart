import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/rute.dart';
import 'package:portal/rute_bimbel/alamat_program.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/rute_bimbel/tentukan_redirect.dart' show layak;

/// Pola jalur lengkap semua rute di tabel (anak digabung dengan induknya; shell tidak menambah jalur).
List<String> _pola(List<RouteBase> rute, [String awal = '']) {
  final hasil = <String>[];
  for (final r in rute) {
    if (r is GoRoute) {
      final penuh = r.path.startsWith('/') ? r.path : '${awal == '/' ? '' : awal}/${r.path}';
      hasil.add(penuh);
      hasil.addAll(_pola(r.routes, penuh));
    } else if (r is ShellRouteBase) {
      hasil.addAll(_pola(r.routes, awal));
    }
  }
  return hasil;
}

bool _cocok(String pola, String jalur) {
  final a = pola.split('/');
  final b = jalur.split('/');
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].startsWith(':')) {
      if (b[i].isEmpty) return false;
    } else if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

/// Komponen yang sengaja nakal: garis miring, tanda tanya, pagar, spasi, persen, dan huruf non-ASCII. Titik tunggal dan ganda
/// tidak ikut: `Uri.parse` membuang segmen titik walau ter-encode (`%2E%2E`), jadi id seperti itu memang tidak bisa dibawa lewat
/// alamat (id dokumen sah menolaknya, kontrak bagian 3); yang dijaga hanya bahwa `Rute` tidak menulisnya mentah.
const _nakal = ['a/b', 'a?b=c', 'a#b', 'a b', '100%', 'é/ü', 'x&y=z', 'p1', '../x', 'a/../b'];

void main() {
  final pola = _pola(tabelRute());

  /// Semua jalur yang bisa dibangun `Rute`, sebagai (nama, jalur).
  final contoh = <String, String>{
    'akar': Rute.akar,
    'memuat': Rute.memuat,
    'masuk': Rute.masukHalaman,
    'masuk(ke)': Rute.masuk(ke: '/absen?p=1'),
    'verifikasiEmail': Rute.verifikasiEmail,
    'lengkapiProfil': Rute.lengkapiProfil,
    'profil': Rute.profil,
    'profilKe': Rute.profilKe(Rute.formDaftar('p1', PeranProgram.peserta, ke: '/absen?p=p1')),
    'dataSaya': Rute.dataSaya,
    'kabar': Rute.kabar,
    'sertifikat': Rute.sertifikat,
    'verifikasi': Rute.verifikasi,
    'verifikasiKode': Rute.verifikasiKode('7K3M-9QX2-HC5V'),
    'beranda': Rute.beranda,
    'jadwal': Rute.jadwal,
    'perpustakaan': Rute.perpustakaan,
    'peringkat': Rute.peringkat,
    'riwayatPoin': Rute.riwayatPoin,
    'soalSaya': Rute.soalSaya,
    'soalSayaDetail': Rute.soalSayaDetail('s1'),
    'konsultasi': Rute.konsultasi,
    'pertemuan': Rute.pertemuan('p1', 'A_pu_1'),
    'qrAbsen': Rute.qrAbsen('p1', 'A_pu_1'),
    'kelolaMateri': Rute.kelolaMateri('p1', 'A_pu_1'),
    'absen': Rute.absen(programId: 'p1', pertemuanId: 'A_pu_1', token: 'abcdefghijklmnop'),
    'absen(tanpa token)': Rute.absen(programId: 'p1', pertemuanId: 'A_pu_1'),
    'absen(seminar)': Rute.absen(programId: 'p1', token: 'abcdefghijklmnop'),
    'absen()': Rute.absen(),
    'daftar': Rute.daftar,
    for (final p in PeranProgram.values) 'daftarPeran(${p.nilai})': Rute.daftarPeran(p),
    'program': Rute.program('p1'),
    'programPeringkat': Rute.programPeringkat('p1'),
    'programPerpustakaan': Rute.programPerpustakaan('p1'),
    for (final p in PeranProgram.values) 'formDaftar(${p.nilai})': Rute.formDaftar('p1', p),
    'formDaftar(ke)': Rute.formDaftar('p1', PeranProgram.peserta, ke: '/absen?p=p1'),
    'ujian': Rute.ujian,
    'ujianDetail': Rute.ujianDetail('u1'),
    'ujianKerjakan': Rute.ujianKerjakan('u1', 'pu'),
    'ujianPembahasan': Rute.ujianPembahasan('u1'),
    'adminProgram': Rute.adminProgram,
    'adminProgramEditor': Rute.adminProgramEditor('p1'),
    'adminProgramEditor(langkah)': Rute.adminProgramEditor('p1', langkah: 'jadwal'),
    'adminProgramQr': Rute.adminProgramQr('p1'),
    'adminUjian': Rute.adminUjian,
    'adminUjianDetail': Rute.adminUjianDetail('u1'),
    'adminUjianDetail(tab)': Rute.adminUjianDetail('u1', tab: 'soal', subtes: 'pu'),
    'adminUjianSoal': Rute.adminUjianSoal('u1', 's1', subtes: 'pu'),
    'adminBankSoal': Rute.adminBankSoal,
    'adminBankSoalDetail': Rute.adminBankSoalDetail('s1'),
    'adminPengguna': Rute.adminPengguna,
    'adminAlumni': Rute.adminAlumni,
    'adminKabar': Rute.adminKabar,
  };

  group('setiap Rute.* cocok dengan tepat satu rute di tabel', () {
    for (final e in contoh.entries) {
      test(e.key, () {
        final jalur = Uri.parse(e.value).path;
        final cocok = pola.where((p) => _cocok(p, jalur)).toList();
        expect(cocok, hasLength(1), reason: '${e.value} cocok dengan $cocok dari $pola');
      });
    }

    test('tabel tidak punya dua rute yang bentrok untuk jalur contoh', () {
      // Jalur literal dan jalur berparameter tidak boleh sama-sama cocok (mis. /soal-saya/:soalId vs /soal-saya).
      for (final jalur in contoh.values.map((v) => Uri.parse(v).path)) {
        expect(pola.where((p) => _cocok(p, jalur)).length, lessThanOrEqualTo(1), reason: jalur);
      }
    });

    test('jalur bimbel baru dari rencana semuanya ada di tabel', () {
      for (final p in [
        '/',
        '/memuat',
        '/masuk',
        '/verifikasi-email',
        '/lengkapi-profil',
        '/profil',
        '/data-saya',
        '/sertifikat',
        '/v',
        '/v/:kode',
        '/daftar',
        '/daftar/:peran',
        '/program/:id',
        '/program/:id/daftar/:peran',
        '/program/:id/peringkat',
        '/program/:id/perpustakaan',
        '/absen',
        '/pertemuan/:programId/:id',
        '/pertemuan/:programId/:id/qr',
        '/pertemuan/:programId/:id/materi',
        '/ujian',
        '/ujian/:id',
        '/ujian/:id/kerjakan/:subtes',
        '/ujian/:id/pembahasan',
        '/beranda',
        '/jadwal',
        '/perpustakaan',
        '/peringkat',
        '/soal-saya',
        '/soal-saya/:soalId',
        '/konsultasi',
        '/admin',
        '/admin/ujian',
        '/admin/ujian/:id',
        '/admin/ujian/:id/soal/:soal',
        '/admin/program',
        '/admin/program/:id',
        '/admin/program/:id/qr',
        '/admin/bank-soal',
        '/admin/bank-soal/:soalId',
        '/admin/pengguna',
      ]) {
        expect(pola, contains(p));
      }
    });
  });

  group('encode: komponen nakal tidak bocor menjadi jalur atau query', () {
    for (final h in _nakal) {
      test('komponen "$h"', () {
        // (pembangun, jumlah segmen jalur, indeks segmen yang memuat komponen)
        final kasus = <(String, int, int)>[
          (Rute.program(h), 2, 1),
          (Rute.programPeringkat(h), 3, 1),
          (Rute.programPerpustakaan(h), 3, 1),
          (Rute.verifikasiKode(h), 2, 1),
          (Rute.soalSayaDetail(h), 2, 1),
          (Rute.pertemuan(h, 'x'), 3, 1),
          (Rute.pertemuan('x', h), 3, 2),
          (Rute.qrAbsen(h, 'x'), 4, 1),
          (Rute.qrAbsen('x', h), 4, 2),
          (Rute.kelolaMateri(h, 'x'), 4, 1),
          (Rute.kelolaMateri('x', h), 4, 2),
          (Rute.formDaftar(h, PeranProgram.tentor), 4, 1),
          (Rute.ujianDetail(h), 2, 1),
          (Rute.ujianKerjakan(h, 'pu'), 4, 1),
          (Rute.ujianKerjakan('u', h), 4, 3),
          (Rute.ujianPembahasan(h), 3, 1),
          (Rute.adminProgramEditor(h), 3, 2),
          (Rute.adminProgramQr(h), 4, 2),
          (Rute.adminBankSoalDetail(h), 3, 2),
          (Rute.adminUjianDetail(h), 3, 2),
          (Rute.adminUjianSoal(h, 'x'), 5, 2),
          (Rute.adminUjianSoal('x', h), 5, 4),
        ];
        for (final (jalur, jumlah, indeks) in kasus) {
          final uri = Uri.parse(jalur);
          expect(uri.hasQuery, isFalse, reason: jalur);
          expect(uri.hasFragment, isFalse, reason: jalur);
          expect(uri.pathSegments, hasLength(jumlah), reason: jalur);
          expect(uri.pathSegments[indeks], h, reason: jalur);
          // Segmen titik mentah akan dibaca sebagai direktori induk atau saat ini: harus sudah di-encode.
          expect(jalur.contains('/../'), isFalse, reason: jalur);
          expect(jalur.endsWith('/..'), isFalse, reason: jalur);
          expect(jalur.contains('/./'), isFalse, reason: jalur);
        }
      });
    }

    test('hasil encode memakai satu komponen per segmen dan cocok dengan tabel', () {
      for (final h in _nakal) {
        for (final jalur in [Rute.pertemuan(h, h), Rute.qrAbsen(h, h), Rute.program(h), Rute.formDaftar(h, PeranProgram.fasilitator), Rute.ujianKerjakan(h, h)]) {
          expect(pola.where((p) => _cocok(p, Uri.parse(jalur).path)), hasLength(1), reason: jalur);
        }
      }
    });
  });

  group('bentuk jalur', () {
    test('jalur dasar', () {
      expect(Rute.pertemuan('p1', 'A_pu_1'), '/pertemuan/p1/A_pu_1');
      expect(Rute.qrAbsen('p1', 'A_pu_1'), '/pertemuan/p1/A_pu_1/qr');
      expect(Rute.kelolaMateri('p1', 'A_pu_1'), '/pertemuan/p1/A_pu_1/materi');
      expect(Rute.soalSayaDetail('s1'), '/soal-saya/s1');
      expect(Rute.program('p1'), '/program/p1');
      expect(Rute.formDaftar('p1', PeranProgram.tentor), '/program/p1/daftar/tentor');
      expect(Rute.daftarPeran(PeranProgram.fasilitator), '/daftar/fasilitator');
      expect(Rute.daftarPeran(PeranProgram.peserta), '/daftar/peserta');
      expect(Rute.ujianDetail('u1'), '/ujian/u1');
      expect(Rute.ujianKerjakan('u1', 'pu'), '/ujian/u1/kerjakan/pu');
      expect(Rute.ujianPembahasan('u1'), '/ujian/u1/pembahasan');
      expect(Rute.adminBankSoalDetail('s1'), '/admin/bank-soal/s1');
      expect(Rute.adminBankSoalDetail('s1', status: 'draf', pakai: 'belum'), '/admin/bank-soal/s1?status=draf&pakai=belum');
      expect(Rute.adminBankSoalDetail('baru', mapel: 'pu'), '/admin/bank-soal/baru?mapel=pu');
      expect(Rute.adminBankSoalMapel('pu'), '/admin/bank-soal?mapel=pu');
      expect(Rute.adminProgramEditor('p1'), '/admin/program/p1');
      expect(Rute.adminProgramEditor('p1', langkah: 'jadwal'), '/admin/program/p1?tab=jadwal');
      expect(Rute.adminProgramEditor('p1', langkah: ''), '/admin/program/p1');
      expect(Rute.adminProgramEditor('p1', langkah: 'absen'), '/admin/program/p1?tab=absen');
      expect(Rute.adminProgramQr('p1'), '/admin/program/p1/qr');
    });

    test('formDaftar(ke) membawa tujuan penuh dengan query-nya; ke kosong dibuang', () {
      expect(Rute.formDaftar('p1', PeranProgram.peserta, ke: ''), '/program/p1/daftar/peserta');
      final uri = Uri.parse(Rute.formDaftar('p1', PeranProgram.peserta, ke: Rute.absen(programId: 'p1')));
      expect(uri.path, '/program/p1/daftar/peserta');
      expect(uri.queryParameters, {'ke': '/absen?p=p1'});
    });

    test('layar QR seminar ada di luar kerangka admin dan sebelum rute admin yang lain', () {
      final atas = tabelRute();
      final iQr = atas.indexWhere((r) => r is GoRoute && r.path == '/admin/program/:id/qr');
      final iShell = atas.indexWhere((r) => r is ShellRouteBase && _pola(r.routes).contains('/admin/program/:id'));
      expect(iQr, isNonNegative);
      expect(iShell, greaterThan(iQr));
    });

    test('program dengan alamat tetap memakai slug; program lain memakai id', () {
      expect(alamatProgram, isNotEmpty);
      for (final MapEntry(key: slug, value: id) in alamatProgram.entries) {
        expect(RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$').hasMatch(slug), isTrue, reason: slug);
        expect(alamatProgram.containsKey(id), isFalse, reason: 'slug tidak boleh sama dengan id program');
        expect(idProgramDariAlamat(slug), id);
        expect(idProgramDariAlamat(id), id);
        expect(alamatProgramDariId(id), slug);
        expect(Rute.program(id), '/program/$slug');
        expect(Rute.formDaftar(id, PeranProgram.fasilitator), '/program/$slug/daftar/fasilitator');
        expect(Rute.programPeringkat(id), '/program/$slug/peringkat');
        expect(Rute.programPerpustakaan(id), '/program/$slug/perpustakaan');
      }
      expect(alamatProgram.values.toSet(), hasLength(alamatProgram.length), reason: 'satu program satu slug');
      expect(Rute.program('p1'), '/program/p1');
      expect(Rute.program('seminar-ayo-kuliah-2027'), '/program/seminar-ayo-kuliah-2027');
      expect(Rute.program(idProgramDariAlamat('seminar-ayo-kuliah-2027')), '/program/seminar-ayo-kuliah-2027');
    });

    test('titik tunggal dan ganda di-encode', () {
      expect(Rute.program('..'), '/program/%2E%2E');
      expect(Rute.program('.'), '/program/%2E');
    });

    test('/absen: bagian kosong dibuang, nilai ter-encode, bisa dibaca kembali', () {
      expect(Rute.absen(), '/absen');
      expect(Rute.absen(programId: '', pertemuanId: null, token: ''), '/absen');
      expect(Rute.absen(programId: 'p1', pertemuanId: 'A_pu_1'), '/absen?p=p1&s=A_pu_1');
      expect(Rute.absen(programId: 'p1', pertemuanId: 'A_pu_1', token: 'abc_-DEF'), '/absen?p=p1&s=A_pu_1&k=abc_-DEF');
      expect(Rute.absen(programId: 'p1', token: 'abc_-DEF'), '/absen?p=p1&k=abc_-DEF');
      expect(Rute.absen(programId: 'p1'), '/absen?p=p1');
      final uri = Uri.parse(Rute.absen(programId: 'a&b', pertemuanId: 'c d', token: 'e=f'));
      expect(uri.path, '/absen');
      expect(uri.queryParameters, {'p': 'a&b', 's': 'c d', 'k': 'e=f'});
    });

    test('profilKe membawa formulir beserta query-nya sebagai satu nilai ke; ke kosong dibuang', () {
      expect(Rute.profilKe(null), '/profil');
      expect(Rute.profilKe(''), '/profil');
      final form = Rute.formDaftar('p1', PeranProgram.peserta, ke: Rute.absen(programId: 'p1'));
      final uri = Uri.parse(Rute.profilKe(form));
      expect(uri.path, '/profil');
      expect(uri.queryParameters, {'ke': form});
      // Dua tingkat: tujuan formulir tetap utuh setelah dibaca dua kali.
      expect(Uri.parse(uri.queryParameters['ke']!).queryParameters, {'ke': '/absen?p=p1'});
      expect(layak(uri.queryParameters['ke']), isTrue);
    });

    test('profil menolak ke yang bukan jalur dalam portal (sama dengan ke router)', () {
      for (final ke in ['https://contoh.example/x', '//contoh.example', r'/\contoh.example', 'javascript:alert(1)', 'program/p1', '/masuk', '/%2F%2Fcontoh.example']) {
        expect(layak(Uri.parse(Rute.profilKe(ke)).queryParameters['ke']), isFalse, reason: ke);
      }
    });

    test('/masuk(ke) mengencode tujuan penuh dengan query-nya', () {
      expect(Rute.masuk(), '/masuk');
      expect(Rute.masuk(ke: ''), '/masuk');
      final uri = Uri.parse(Rute.masuk(ke: '/absen?p=1&s=2'));
      expect(uri.queryParameters, {'ke': '/absen?p=1&s=2'});
    });

    test('adminUjianDetail dan adminUjianSoal membawa query', () {
      expect(Uri.parse(Rute.adminUjianDetail('u1', tab: 'soal', subtes: 'pu')).queryParameters, {'tab': 'soal', 'subtes': 'pu'});
      expect(Rute.adminUjianDetail('u1'), '/admin/ujian/u1');
      expect(Rute.adminUjianSoal('u1', 's1', subtes: 'pu'), '/admin/ujian/u1/soal/s1?subtes=pu');
      expect(Rute.adminUjianSoal('u1', 'baru'), '/admin/ujian/u1/soal/baru');
    });
  });
}
