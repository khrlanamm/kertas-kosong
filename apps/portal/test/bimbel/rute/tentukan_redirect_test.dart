import 'package:flutter_test/flutter_test.dart';
import 'package:portal/rute_bimbel/tentukan_redirect.dart';

const _anggota = StatusKonteks.ada;
const _bukanAnggota = StatusKonteks.tidakAda;
const _siswa = StatusProfil.ada(admin: false);
const _admin = StatusProfil.ada(admin: true);

/// Panggil `tentukanRedirect` dengan bawaan: sudah masuk, terverifikasi, profil siswa, anggota program.
String? _r(
  String lokasi, {
  StatusAuth auth = StatusAuth.masuk,
  bool verifikasi = false,
  StatusProfil profil = _siswa,
  StatusKonteks konteks = _anggota,
  bool ingatTujuan = true,
}) => tentukanRedirect(
  lokasi: Uri.parse(lokasi),
  auth: auth,
  perluVerifikasiEmail: verifikasi,
  profil: profil,
  konteks: konteks,
  ingatTujuan: ingatTujuan,
);

String _ke(String? hasil) => Uri.parse(hasil!).queryParameters['ke']!;

String _jalur(String? hasil) => Uri.parse(hasil!).path;

/// Lokasi penting yang dipakai di banyak keadaan.
const _lokasiPenting = [
  '/',
  '/beranda',
  '/jadwal',
  '/perpustakaan',
  '/peringkat',
  '/soal-saya',
  '/soal-saya/s1',
  '/konsultasi',
  '/pertemuan/p1/A_pu_1',
  '/pertemuan/p1/A_pu_1/qr',
  '/pertemuan/p1/A_pu_1/materi',
  '/absen?p=p1&s=A_pu_1&k=abcdefghijklmnop',
  '/absen?p=p1&s=A_pu_1',
  '/absen',
  '/daftar',
  '/daftar/peserta',
  '/daftar/tentor',
  '/program/p1',
  '/program/p1/daftar/tentor',
  '/profil',
  '/data-saya',
  '/ujian',
  '/ujian/u1',
  '/ujian/u1/kerjakan/pu',
  '/ujian/u1/pembahasan',
  '/admin',
  '/admin/program',
  '/admin/program/p1?tab=poin',
  '/admin/ujian',
  '/admin/bank-soal',
  '/admin/bank-soal/s1',
  '/admin/pengguna',
  '/tidak-ada',
];

void main() {
  group('menunggu', () {
    test('login belum selesai: ke /memuat dengan tujuan terbawa', () {
      expect(_r('/beranda', auth: StatusAuth.memuat), '/memuat?ke=%2Fberanda');
      expect(_r('/', auth: StatusAuth.memuat), '/memuat?ke=%2F');
      expect(_r('/absen?p=p1&s=x_y_1&k=abcdefghijklmnop', auth: StatusAuth.memuat), '/memuat?ke=${Uri.encodeComponent('/absen?p=p1&s=x_y_1&k=abcdefghijklmnop')}');
    });

    test('sudah di /memuat: tetap di sana', () {
      expect(_r('/memuat?ke=%2Fberanda', auth: StatusAuth.memuat), isNull);
      expect(_r('/memuat', auth: StatusAuth.memuat), isNull);
      expect(_r('/memuat?ke=%2Fberanda', profil: StatusProfil.memuat), isNull);
      expect(_r('/memuat?ke=%2Fberanda', konteks: StatusKonteks.memuat), isNull);
    });

    test('dari /masuk saat login memuat: tujuan asli (ke) yang dibawa, bukan /masuk', () {
      expect(_r('/masuk?ke=%2Fjadwal', auth: StatusAuth.memuat), '/memuat?ke=%2Fjadwal');
      expect(_r('/masuk', auth: StatusAuth.memuat), '/memuat?ke=%2F');
      expect(_r('/masuk?ke=%2F%2Fevil.com', auth: StatusAuth.memuat), '/memuat?ke=%2F');
    });

    test('profil memuat (sudah masuk): ke /memuat', () {
      expect(_r('/beranda', profil: StatusProfil.memuat), '/memuat?ke=%2Fberanda');
      expect(_r('/admin/program', profil: StatusProfil.memuat), '/memuat?ke=%2Fadmin%2Fprogram');
    });

    test('profil memuat tidak ditunggu bila belum masuk', () {
      expect(_r('/beranda', auth: StatusAuth.belumMasuk, profil: StatusProfil.memuat), '/masuk?ke=%2Fberanda');
    });

    test('profil gagal dibaca: ditahan di layar memuat, bukan formulir akun baru', () {
      expect(_r('/beranda', profil: StatusProfil.gagal), '/memuat?ke=%2Fberanda');
      expect(_r('/lengkapi-profil?ke=%2Fjadwal', profil: StatusProfil.gagal), '/memuat?ke=%2Fjadwal');
      expect(_r('/memuat?ke=%2Fberanda', profil: StatusProfil.gagal), isNull);
      expect(_r('/v/ABC', profil: StatusProfil.gagal), isNull);
    });

    test('konteks memuat: non-admin menunggu, admin tidak', () {
      expect(_r('/beranda', konteks: StatusKonteks.memuat), '/memuat?ke=%2Fberanda');
      expect(_r('/', konteks: StatusKonteks.memuat), '/memuat?ke=%2F');
      expect(_r('/admin/program', profil: _admin, konteks: StatusKonteks.memuat), isNull);
      expect(_r('/', profil: _admin, konteks: StatusKonteks.memuat), '/admin/program');
    });

    test('konteks tidak ditunggu sebelum profil ada atau email terverifikasi', () {
      expect(_r('/beranda', profil: StatusProfil.tidakAda, konteks: StatusKonteks.memuat), '/lengkapi-profil?ke=%2Fberanda');
      expect(_r('/beranda', verifikasi: true, konteks: StatusKonteks.memuat), '/verifikasi-email?ke=%2Fberanda');
    });
  });

  group('belum masuk', () {
    test('tujuan asli terpelihara untuk semua rute, termasuk query', () {
      for (final lokasi in _lokasiPenting.where((l) => l != '/')) {
        final hasil = _r(lokasi, auth: StatusAuth.belumMasuk);
        expect(_jalur(hasil), '/masuk', reason: lokasi);
        expect(_ke(hasil), lokasi, reason: lokasi);
      }
    });

    test('bentuk persis untuk /absen, /daftar/peserta, /program/x/daftar/tentor, /pertemuan', () {
      expect(_r('/absen?p=p1&s=A_pu_1&k=abcdefghijklmnop', auth: StatusAuth.belumMasuk), '/masuk?ke=%2Fabsen%3Fp%3Dp1%26s%3DA_pu_1%26k%3Dabcdefghijklmnop');
      expect(_r('/daftar/peserta', auth: StatusAuth.belumMasuk), '/masuk?ke=%2Fdaftar%2Fpeserta');
      expect(_r('/program/x/daftar/tentor', auth: StatusAuth.belumMasuk), '/masuk?ke=%2Fprogram%2Fx%2Fdaftar%2Ftentor');
      expect(_r('/pertemuan/p1/A_pu_1', auth: StatusAuth.belumMasuk), '/masuk?ke=%2Fpertemuan%2Fp1%2FA_pu_1');
    });

    test('pengalihan sesudah tombol Keluar tidak membawa ke', () {
      for (final lokasi in _lokasiPenting) {
        final hasil = tentukanRedirect(
          lokasi: Uri.parse(lokasi),
          auth: StatusAuth.belumMasuk,
          perluVerifikasiEmail: false,
          profil: StatusProfil.tidakAda,
          konteks: StatusKonteks.tidakAda,
          ingatTujuan: false,
        );
        expect(hasil, '/masuk', reason: lokasi);
      }
    });

    test('/ polos tidak membawa ke', () {
      expect(_r('/', auth: StatusAuth.belumMasuk), '/masuk');
    });

    test('di /masuk tetap di /masuk, apa pun ke-nya', () {
      expect(_r('/masuk', auth: StatusAuth.belumMasuk), isNull);
      expect(_r('/masuk?ke=%2Fabsen', auth: StatusAuth.belumMasuk), isNull);
      expect(_r('/masuk?ke=%2F%2Fevil.com', auth: StatusAuth.belumMasuk), isNull);
    });

    test('dari halaman gerbang lain: tujuan asli dibawa ke /masuk', () {
      expect(_r('/memuat?ke=%2Fabsen%3Fp%3D1', auth: StatusAuth.belumMasuk), '/masuk?ke=%2Fabsen%3Fp%3D1');
      expect(_r('/verifikasi-email?ke=%2Fjadwal', auth: StatusAuth.belumMasuk), '/masuk?ke=%2Fjadwal');
      expect(_r('/lengkapi-profil?ke=%2Fjadwal', auth: StatusAuth.belumMasuk), '/masuk?ke=%2Fjadwal');
      expect(_r('/memuat', auth: StatusAuth.belumMasuk), '/masuk');
    });

    test('ke yang tidak layak dibuang', () {
      expect(_r('/memuat?ke=%2F%2Fevil.com', auth: StatusAuth.belumMasuk), '/masuk');
      expect(_r('/lengkapi-profil?ke=https%3A%2F%2Fevil.com', auth: StatusAuth.belumMasuk), '/masuk');
    });
  });

  group('verifikasi email', () {
    test('akun belum terverifikasi dikirim ke /verifikasi-email dengan tujuan terbawa', () {
      for (final lokasi in _lokasiPenting.where((l) => l != '/')) {
        final hasil = _r(lokasi, verifikasi: true);
        expect(_jalur(hasil), '/verifikasi-email', reason: lokasi);
        expect(_ke(hasil), lokasi, reason: lokasi);
      }
      expect(_r('/', verifikasi: true), '/verifikasi-email');
    });

    test('di /verifikasi-email tetap di sana; dari /masuk atau /memuat diteruskan ke sana', () {
      expect(_r('/verifikasi-email', verifikasi: true), isNull);
      expect(_r('/verifikasi-email?ke=%2Fabsen%3Fp%3D1', verifikasi: true), isNull);
      expect(_r('/masuk?ke=%2Fjadwal', verifikasi: true), '/verifikasi-email?ke=%2Fjadwal');
      expect(_r('/memuat?ke=%2Fjadwal', verifikasi: true), '/verifikasi-email?ke=%2Fjadwal');
    });

    test('setelah terverifikasi: kembali ke tujuan asli bila layak, selain itu /', () {
      expect(_r('/verifikasi-email?ke=%2Fabsen%3Fp%3Dp1%26s%3Dx_y_1%26k%3Dabc'), '/absen?p=p1&s=x_y_1&k=abc');
      expect(_r('/verifikasi-email?ke=%2Fdaftar%2Ftentor'), '/daftar/tentor');
      expect(_r('/verifikasi-email'), '/');
      expect(_r('/verifikasi-email?ke=%2F%2Fevil.com'), '/');
    });
  });

  group('profil belum lengkap', () {
    const belum = StatusProfil.ada(admin: false, lengkap: false);

    test('semua rute dialihkan ke /lengkapi-profil dengan tujuan terbawa, termasuk /profil', () {
      for (final lokasi in ['/beranda', '/daftar/tentor', '/program/p1/daftar/peserta', '/profil', '/ujian', '/absen?p=p1']) {
        final hasil = _r(lokasi, profil: belum);
        expect(_jalur(hasil), '/lengkapi-profil', reason: lokasi);
        expect(_ke(hasil), lokasi, reason: lokasi);
      }
      expect(_r('/', profil: belum), '/lengkapi-profil');
    });

    test('Data saya dan verifikasi sertifikat tetap terbuka', () {
      expect(_r('/data-saya', profil: belum), isNull);
      expect(_r('/v/ABC123', profil: belum), isNull);
    });

    test('di halaman gerbang tujuan asli bertahan, juga sebelum konteks keanggotaan selesai', () {
      expect(_r('/lengkapi-profil?ke=%2Fdaftar%2Ftentor', profil: belum, konteks: StatusKonteks.memuat), isNull);
      expect(_r('/masuk?ke=%2Fdaftar%2Ftentor', profil: belum), '/lengkapi-profil?ke=%2Fdaftar%2Ftentor');
      expect(_r('/memuat?ke=%2Fprogram%2Fp1', profil: belum), '/lengkapi-profil?ke=%2Fprogram%2Fp1');
    });

    test('admin tidak ditahan', () {
      expect(_r('/admin/program', profil: const StatusProfil.ada(admin: true, lengkap: false)), isNull);
    });
  });

  group('lengkapi profil', () {
    test('profil belum ada: ke /lengkapi-profil dengan tujuan terbawa', () {
      for (final lokasi in _lokasiPenting.where((l) => l != '/' && l != '/data-saya')) {
        final hasil = _r(lokasi, profil: StatusProfil.tidakAda);
        expect(_jalur(hasil), '/lengkapi-profil', reason: lokasi);
        expect(_ke(hasil), lokasi, reason: lokasi);
      }
      expect(_r('/', profil: StatusProfil.tidakAda), '/lengkapi-profil');
    });

    test('profil belum ada: Data saya tetap terbuka, juga langsung ke hapus akun, sesudah email terverifikasi', () {
      expect(_r('/data-saya', profil: StatusProfil.tidakAda), isNull);
      expect(_r('/data-saya?bagian=hapus-akun', profil: StatusProfil.tidakAda, konteks: StatusKonteks.memuat), isNull);
      expect(_jalur(_r('/data-saya', verifikasi: true, profil: StatusProfil.tidakAda)), '/verifikasi-email');
      expect(_jalur(_r('/data-saya', auth: StatusAuth.belumMasuk)), '/masuk');
    });

    test('Data saya yang dibuka langsung datang lewat halaman gerbang lain: tetap dibuka, bukan ditahan di formulir', () {
      for (final profil in const [StatusProfil.tidakAda, StatusProfil.ada(admin: false, lengkap: false)]) {
        for (final gerbang in const ['/memuat', '/masuk', '/verifikasi-email']) {
          expect(_r('$gerbang?ke=%2Fdata-saya%3Fbagian%3Dhapus-akun', profil: profil), '/data-saya?bagian=hapus-akun', reason: gerbang);
        }
        expect(_r('/memuat?ke=%2Fdata-saya-lain', profil: profil), '/lengkapi-profil?ke=%2Fdata-saya-lain');
        expect(_r('/lengkapi-profil?ke=%2Fdata-saya', profil: profil), isNull, reason: 'formulir yang sudah terbuka tidak ditinggalkan');
      }
    });

    test('di /lengkapi-profil tetap di sana; dari /masuk dan /verifikasi-email diteruskan', () {
      expect(_r('/lengkapi-profil', profil: StatusProfil.tidakAda), isNull);
      expect(_r('/lengkapi-profil?ke=%2Fdaftar%2Ftentor', profil: StatusProfil.tidakAda), isNull);
      expect(_r('/masuk?ke=%2Fdaftar%2Ftentor', profil: StatusProfil.tidakAda), '/lengkapi-profil?ke=%2Fdaftar%2Ftentor');
      expect(_r('/verifikasi-email?ke=%2Fdaftar%2Ftentor', profil: StatusProfil.tidakAda), '/lengkapi-profil?ke=%2Fdaftar%2Ftentor');
    });

    test('verifikasi email didahulukan atas profil', () {
      expect(_r('/beranda', verifikasi: true, profil: StatusProfil.tidakAda), '/verifikasi-email?ke=%2Fberanda');
    });

    test('profil sudah lengkap: kembali ke tujuan asli', () {
      expect(_r('/lengkapi-profil?ke=%2Fdaftar%2Ftentor'), '/daftar/tentor');
      expect(_r('/lengkapi-profil'), '/');
    });

    test('tujuan terpelihara lewat masuk, verifikasi, lengkapi profil sampai tujuan', () {
      const asal = '/absen?p=p1&s=A_pu_1&k=abcdefghijklmnop';
      final masuk = _r(asal, auth: StatusAuth.belumMasuk)!;
      final verifikasi = _r(masuk, verifikasi: true)!;
      expect(_jalur(verifikasi), '/verifikasi-email');
      final profil = _r(verifikasi, profil: StatusProfil.tidakAda)!;
      expect(_jalur(profil), '/lengkapi-profil');
      expect(_r(profil), asal);
    });
  });

  group('gerbang lolos: kembali ke ke bila layak', () {
    test('dari /masuk dan /memuat', () {
      expect(_r('/masuk?ke=%2Fjadwal'), '/jadwal');
      expect(_r('/masuk'), '/');
      expect(_r('/memuat?ke=%2Fperpustakaan'), '/perpustakaan');
      expect(_r('/memuat'), '/');
      expect(_r('/masuk?ke=%2Fabsen%3Fp%3Dp1%26s%3DA_pu_1%26k%3Dabc'), '/absen?p=p1&s=A_pu_1&k=abc');
    });

    test('ke dengan karakter khusus didekode sekali: query asli utuh', () {
      const asal = '/program/p1?x=a%20b&y=%26%3D';
      final masuk = _r(asal, auth: StatusAuth.belumMasuk)!;
      expect(_r(masuk), asal);
      // Di dalam ke, "&" dan "=" harus tetap bagian dari ke, bukan parameter baru.
      expect(Uri.parse(masuk).queryParameters.keys, ['ke']);
    });

    test('ke yang menunjuk halaman admin bagi non-admin lanjut dialihkan di putaran berikutnya', () {
      expect(_r('/masuk?ke=%2Fadmin%2Fprogram'), '/admin/program');
      expect(_r('/admin/program'), '/beranda');
    });
  });

  group('open redirect: ke tidak layak jatuh ke /', () {
    const jahat = [
      '//evil.com',
      '///evil.com',
      'https://evil.com',
      'http://evil.com/x',
      'javascript:alert(1)',
      r'/\evil.com',
      r'/\\evil.com',
      '/masuk',
      '/masuk?ke=%2Fjadwal',
      '/memuat',
      '/lengkapi-profil',
      '/verifikasi-email',
      '/verifikasi-email?ke=%2F',
      '',
      'jadwal',
      '/x://evil.com',
      '/\t/evil.com',
      '/\n/evil.com',
      '/%2F%2Fevil.com',
      '/%5Cevil.com',
    ];

    for (final ke in jahat) {
      test('ke="${ke.replaceAll('\n', r'\n').replaceAll('\t', r'\t')}"', () {
        final lokasi = '/masuk?ke=${Uri.encodeComponent(ke)}';
        expect(_r(lokasi), '/');
        expect(_r('/memuat?ke=${Uri.encodeComponent(ke)}'), '/');
        expect(_r('/verifikasi-email?ke=${Uri.encodeComponent(ke)}'), '/');
        expect(_r('/lengkapi-profil?ke=${Uri.encodeComponent(ke)}'), '/');
      });
    }

    test('panjang > 500 ditolak, tepat 500 diterima', () {
      final panjang = '/${'a' * 600}';
      expect(_r('/masuk?ke=${Uri.encodeComponent(panjang)}'), '/');
      final batas = '/${'a' * 499}';
      expect(batas.length, 500);
      expect(_r('/masuk?ke=${Uri.encodeComponent(batas)}'), batas);
      final lebih = '/${'a' * 500}';
      expect(_r('/masuk?ke=${Uri.encodeComponent(lebih)}'), '/');
    });

    test('ke tidak layak tidak ikut terbawa ke gerbang berikutnya', () {
      expect(_r('/masuk?ke=%2F%2Fevil.com', profil: StatusProfil.tidakAda), '/lengkapi-profil');
      expect(_r('/masuk?ke=%2F%2Fevil.com', verifikasi: true), '/verifikasi-email');
    });

    test('layak: tabel langsung', () {
      expect(layak('/beranda'), isTrue);
      expect(layak('/'), isTrue);
      expect(layak('/absen?p=a&s=b&k=c'), isTrue);
      expect(layak('/daftar/tentor'), isTrue);
      expect(layak('/masukkan-data'), isTrue, reason: 'hanya halaman gerbang persis yang ditolak, bukan awalan teks');
      expect(layak(null), isFalse);
      expect(layak(''), isFalse);
      expect(layak('//evil.com'), isFalse);
      expect(layak('/masuk'), isFalse);
      expect(layak('/masuk/'), isFalse);
      expect(layak('/memuat?ke=/x'), isFalse);
      expect(layak('/lengkapi-profil'), isFalse);
      expect(layak('/verifikasi-email'), isFalse);
      expect(layak('/${'a' * 500}'), isFalse);
    });
  });

  group('/ ke beranda menurut peran', () {
    test('admin ke /admin/program, anggota ke /beranda, selain itu /daftar', () {
      expect(_r('/', profil: _admin), '/admin/program');
      expect(_r('/', profil: _admin, konteks: _bukanAnggota), '/admin/program');
      expect(_r('/', konteks: _anggota), '/beranda');
      expect(_r('/', konteks: _bukanAnggota), '/daftar');
    });

    test('/beranda admin ke /admin/program, juga bila terdaftar di program', () {
      expect(_r('/beranda', profil: _admin), '/admin/program');
      expect(_r('/beranda', profil: _admin, konteks: _bukanAnggota), '/admin/program');
      expect(_r('/beranda/', profil: _admin), '/admin/program');
    });
  });

  group('rute admin', () {
    final adminSaja = _lokasiPenting.where((l) => l.startsWith('/admin'));

    test('non-admin anggota dialihkan ke /beranda', () {
      for (final l in adminSaja) {
        expect(_r(l), '/beranda', reason: l);
      }
    });

    test('non-admin bukan anggota dialihkan ke /daftar', () {
      for (final l in adminSaja) {
        expect(_r(l, konteks: _bukanAnggota), '/daftar', reason: l);
      }
    });

    test('admin boleh ke semuanya', () {
      for (final l in adminSaja) {
        expect(_r(l, profil: _admin), isNull, reason: l);
        expect(_r(l, profil: _admin, konteks: _bukanAnggota), isNull, reason: l);
      }
    });

    test('awalan yang mirip /admin bukan rute admin', () {
      expect(_r('/administrasi'), isNull);
    });
  });

  group('rute khusus anggota', () {
    const khusus = [
      '/beranda',
      '/jadwal',
      '/perpustakaan',
      '/peringkat',
      '/soal-saya',
      '/soal-saya/s1',
      '/pertemuan/p1/A_pu_1',
      '/pertemuan/p1/A_pu_1/qr',
      '/pertemuan/p1/A_pu_1/materi',
    ];

    test('/konsultasi terbuka untuk akun tanpa keanggotaan (peserta seminar, A-179); halamannya menjaga sendiri', () {
      expect(_r('/konsultasi', konteks: _bukanAnggota), isNull);
      expect(_r('/konsultasi'), isNull);
      expect(_r('/konsultasi', profil: _admin, konteks: _bukanAnggota), isNull);
    });

    test('bukan anggota non-admin ke /daftar, yang membawa alamat asalnya supaya bisa menjelaskan (A-199)', () {
      expect(_r('/beranda', konteks: _bukanAnggota), '/daftar', reason: 'halaman bawaan, bukan tautan yang diminta orang');
      for (final l in khusus.where((l) => l != '/beranda')) {
        final hasil = _r(l, konteks: _bukanAnggota);
        expect(hasil, '/daftar?ke=${Uri.encodeComponent(l)}', reason: l);
        expect(_r(hasil!, konteks: _bukanAnggota), isNull, reason: 'berhenti di sana: $l');
      }
    });

    test('ganti akun dari /daftar yang membawa alamat asal: akun berikutnya dibawa ke halaman tadi (A-199)', () {
      const dari = '/daftar?ke=%2Fpertemuan%2Fp1%2FA_pu_1';
      const tujuan = '%2Fpertemuan%2Fp1%2FA_pu_1';
      expect(_r(dari, auth: StatusAuth.belumMasuk), '/masuk?ke=$tujuan');
      expect(_r(dari, auth: StatusAuth.memuat), '/memuat?ke=$tujuan');
      expect(_r(dari, verifikasi: true), '/verifikasi-email?ke=$tujuan');
      expect(_r(dari, profil: StatusProfil.tidakAda), '/lengkapi-profil?ke=$tujuan');
      // Dimuat ulang: bila akunnya kini anggota, halamannya terbuka; bila tidak, kembali ke penjelasan yang sama.
      expect(_r(dari, konteks: StatusKonteks.memuat), '/memuat?ke=$tujuan');
      expect(_r('/memuat?ke=$tujuan'), '/pertemuan/p1/A_pu_1');
      expect(_r('/pertemuan/p1/A_pu_1', konteks: _bukanAnggota), dari);
      expect(_r(dari, auth: StatusAuth.belumMasuk, ingatTujuan: false), '/masuk', reason: 'tombol Keluar biasa');
    });

    test('/daftar dengan ke yang tidak layak: ke itu tidak dipakai (A-199)', () {
      final hasil = _r('/daftar?ke=//evil.com', auth: StatusAuth.belumMasuk);
      expect(_jalur(hasil), '/masuk');
      expect(_ke(hasil), '/daftar?ke=//evil.com');
      expect(_r('/daftar?ke=//evil.com', konteks: _bukanAnggota), isNull);
    });

    test('anggota boleh', () {
      for (final l in khusus) {
        expect(_r(l), isNull, reason: l);
      }
    });

    test('admin boleh walau tanpa konteks, kecuali /beranda', () {
      for (final l in khusus.where((l) => l != '/beranda')) {
        expect(_r(l, profil: _admin, konteks: _bukanAnggota), isNull, reason: l);
      }
    });
  });

  group('rute terbuka bagi yang sudah masuk', () {
    const terbuka = [
      '/daftar',
      '/daftar/peserta',
      '/daftar/tentor',
      '/daftar/fasilitator',
      '/program/p1',
      '/program/p1/daftar/tentor',
      '/profil',
      '/data-saya',
      '/ujian',
      '/ujian/u1',
      '/ujian/u1/kerjakan/pu',
      '/ujian/u1/pembahasan',
    ];

    test('anggota, bukan anggota, dan admin', () {
      for (final l in terbuka) {
        expect(_r(l), isNull, reason: 'anggota $l');
        expect(_r(l, konteks: _bukanAnggota), isNull, reason: 'bukan anggota $l');
        expect(_r(l, profil: _admin, konteks: _bukanAnggota), isNull, reason: 'admin $l');
      }
    });

    test('/absen tetap di /absen dengan query utuh', () {
      for (final l in ['/absen', '/absen?p=p1&s=A_pu_1', '/absen?p=p1&s=A_pu_1&k=abcdefghijklmnop']) {
        expect(_r(l), isNull, reason: l);
        expect(_r(l, konteks: _bukanAnggota), isNull, reason: l);
        expect(_r(l, profil: _admin), isNull, reason: l);
      }
    });

    test('rute tidak dikenal tidak dialihkan (ditangani halaman galat)', () {
      expect(_r('/tidak-ada'), isNull);
    });

    test('garis miring penutup diabaikan', () {
      expect(_r('/beranda/', konteks: _bukanAnggota), '/daftar');
      expect(_r('/admin/', profil: _siswa), '/beranda');
    });
  });

  group('/cbt', () {
    test('selalu ke /', () {
      for (final l in ['/cbt', '/cbt/', '/cbt/ujian/1', '/cbt?x=1']) {
        expect(_r(l), '/', reason: l);
        expect(_r(l, auth: StatusAuth.belumMasuk), '/', reason: 'belum masuk $l');
        expect(_r(l, auth: StatusAuth.memuat), '/', reason: 'memuat $l');
        expect(_r(l, profil: _admin), '/', reason: 'admin $l');
      }
    });

    test('awalan yang mirip /cbt bukan /cbt', () {
      expect(_r('/cbtx'), isNull);
    });
  });

  group('/v (verifikasi sertifikat publik)', () {
    test('tidak pernah dialihkan: belum masuk, memuat, tanpa profil, email belum terverifikasi, bukan anggota, admin', () {
      for (final l in ['/v', '/v/', '/v/7K3M-9QX2-HC5V', '/v/7k3m9qx2hc5v', '/v/kode-asal?x=1']) {
        expect(_r(l), isNull, reason: l);
        expect(_r(l, auth: StatusAuth.belumMasuk), isNull, reason: 'belum masuk $l');
        expect(_r(l, auth: StatusAuth.memuat), isNull, reason: 'memuat $l');
        expect(_r(l, profil: StatusProfil.memuat), isNull, reason: 'profil memuat $l');
        expect(_r(l, profil: StatusProfil.tidakAda), isNull, reason: 'tanpa profil $l');
        expect(_r(l, verifikasi: true), isNull, reason: 'email belum terverifikasi $l');
        expect(_r(l, konteks: _bukanAnggota), isNull, reason: 'bukan anggota $l');
        expect(_r(l, profil: _admin), isNull, reason: 'admin $l');
      }
    });

    test('awalan yang mirip /v bukan /v; /sertifikat tetap perlu masuk', () {
      expect(_r('/verifikasi-email', auth: StatusAuth.belumMasuk), isNotNull);
      expect(_r('/vx', auth: StatusAuth.belumMasuk), isNotNull);
      expect(_jalur(_r('/sertifikat', auth: StatusAuth.belumMasuk)), '/masuk');
      expect(_r('/sertifikat', konteks: _bukanAnggota), isNull, reason: 'semua akun berprofil boleh membuka /sertifikat');
    });
  });

  group('tabel lengkap: setiap keadaan x lokasi penting tidak melempar dan tidak berputar', () {
    final auths = StatusAuth.values;
    final profils = [StatusProfil.memuat, StatusProfil.tidakAda, _siswa, _admin];
    final konteksSemua = StatusKonteks.values;

    test('hasil pengalihan, bila diikuti, berakhir paling lama dalam 5 langkah', () {
      for (final auth in auths) {
        for (final verifikasi in [false, true]) {
          for (final profil in profils) {
            for (final konteks in konteksSemua) {
              for (final awal in _lokasiPenting) {
                var lokasi = awal;
                var langkah = 0;
                String? hasil;
                do {
                  hasil = _r(lokasi, auth: auth, verifikasi: verifikasi, profil: profil, konteks: konteks);
                  if (hasil != null) lokasi = hasil;
                  langkah++;
                } while (hasil != null && langkah < 8);
                expect(hasil, isNull, reason: '$awal auth=$auth verif=$verifikasi profil=$profil konteks=$konteks berputar di $lokasi');
                expect(langkah, lessThanOrEqualTo(5), reason: '$awal auth=$auth verif=$verifikasi profil=$profil konteks=$konteks');
              }
            }
          }
        }
      }
    });
  });

  group('keDariAlamat', () {
    test('tujuan terkode utuh', () {
      expect(keDariAlamat(Uri(path: '/masuk', queryParameters: {'ke': '/absen?p=X&s=Y&k=Z'})), '/absen?p=X&s=Y&k=Z');
      expect(keDariAlamat(Uri.parse('/masuk?ke=/beranda')), '/beranda');
      expect(keDariAlamat(Uri.parse('/masuk')), isNull);
    });

    test('alamat tanpa pengodean (dimuat ulang atau disalin): sisa query dikembalikan ke tujuannya', () {
      expect(keDariAlamat(Uri.parse('/masuk?ke=/absen?p=X&s=Y&k=Z')), '/absen?p=X&s=Y&k=Z');
    });

    test('parameter lain tidak ditempelkan ke tujuan tanpa query', () {
      expect(keDariAlamat(Uri.parse('/masuk?ke=/beranda&utm=a')), '/beranda');
    });
  });
}
