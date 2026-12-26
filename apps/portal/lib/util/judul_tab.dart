import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../konfigurasi.dart';
import 'peramban_stub.dart' if (dart.library.js_interop) 'peramban_web.dart' show aturJudulPeramban;

/// Memasang judul di browser. Sengaja tidak lewat `SystemChrome.setApplicationSwitcherDescription`, yang ikut mengganti warna bilah
/// browser. Tes menggantinya untuk melihat judul yang dikirim.
@visibleForTesting
void Function(String judul) pasangJudulPeramban = aturJudulPeramban;

/// Judul tab browser untuk [alamat], mis. "Jadwal | Portal Ayo Kuliah". Sengaja tanpa nama program, tryout, atau orang:
/// judul tersimpan di riwayat browser, dan harus tampil tanpa menunggu data.
String judulTab(Uri alamat) {
  final nama = _namaHalaman(alamat.pathSegments, alamat.queryParameters['tab']);
  return nama == null ? Konfigurasi.namaPortal : '$nama | ${Konfigurasi.namaPortal}';
}

/// Null (hanya nama portal) untuk `/`, `/memuat`, dan alamat yang tidak dikenal.
String? _namaHalaman(List<String> potongan, String? tab) => switch (potongan) {
  ['masuk'] => 'Masuk',
  ['verifikasi-email'] => 'Verifikasi email',
  ['lengkapi-profil'] => 'Lengkapi profil',
  ['beranda'] => 'Beranda',
  ['jadwal'] => 'Jadwal',
  ['perpustakaan'] => 'Perpustakaan',
  ['peringkat'] => 'Peringkat',
  ['peringkat', 'riwayat'] => 'Riwayat poin',
  ['soal-saya'] || ['soal-saya', _] => 'Soal saya',
  ['konsultasi'] => 'Konsultasi Jurusan',
  ['daftar'] || ['daftar', _] || ['program', _, 'daftar', _] => 'Pendaftaran',
  ['program', _] => 'Program',
  ['program', _, 'peringkat'] => 'Peringkat akhir',
  ['program', _, 'perpustakaan'] => 'Perpustakaan',
  ['absen'] => 'Absen',
  ['pertemuan', _, _] => 'Pertemuan',
  ['pertemuan', _, _, 'qr'] => 'QR absen',
  ['pertemuan', _, _, 'materi'] => 'Kelola materi',
  ['ujian'] || ['ujian', _] => 'Tryout',
  ['ujian', _, 'kerjakan', _] => 'Mengerjakan tryout',
  ['ujian', _, 'pembahasan'] => 'Pembahasan tryout',
  ['profil'] => 'Profil',
  ['data-saya'] => 'Data saya',
  ['kabar'] => 'Kabar',
  ['sertifikat'] => 'Sertifikat',
  ['v'] || ['v', _] => 'Verifikasi sertifikat',
  ['admin', 'program'] => 'Admin: Program',
  ['admin', 'program', _] => 'Admin: ${_langkahProgram[tab] ?? 'Program'}',
  ['admin', 'program', _, 'qr'] => 'QR seminar',
  // Tab editor tryout tidak disebut: alamatnya tidak ikut berganti saat tab diketuk, jadi judulnya bisa salah.
  ['admin', 'ujian'] || ['admin', 'ujian', _] => 'Admin: Tryout',
  ['admin', 'ujian', _, 'soal', _] => 'Admin: Soal tryout',
  ['admin', 'bank-soal'] || ['admin', 'bank-soal', _] => 'Admin: Bank soal',
  ['admin', 'pengguna'] => 'Admin: Pengguna',
  ['admin', 'alumni'] => 'Admin: Alumni',
  ['admin', 'kabar'] => 'Admin: Kabar',
  _ => null,
};

/// Id langkah editor program (query `tab`) dan labelnya. Dijaga sama dengan `editor_program.dart` oleh tesnya.
const Map<String, String> _langkahProgram = {
  'info': 'Info',
  'struktur': 'Struktur',
  'pendaftaran': 'Pendaftaran',
  'pendaftar': 'Pendaftar',
  'absen': 'Absen',
  'penempatan': 'Penempatan',
  'jadwal': 'Jadwal',
  'poin': 'Poin',
  'pemantauan': 'Pemantauan',
  'peringkat': 'Peringkat',
  'hadiah': 'Hadiah',
  'kabar': 'Kabar',
  'sertifikat': 'Sertifikat',
  'lanjutan': 'Lanjutan',
};

/// Judul halaman teratas [router]. Halaman yang dibuka dengan push hanya terlihat di `router.state`, bukan di alamat dasar.
String _judulHalaman(GoRouter router) => router.routerDelegate.currentConfiguration.isEmpty ? Konfigurasi.namaPortal : judulTab(router.state.uri);

/// Dua frame: alamat baru dikirim ke browser sesudah frame pertama, dan browser memberi judul ke entri riwayat yang sedang aktif.
/// Judul yang dipasang lebih awal akan menempel ke halaman sebelumnya.
void _sesudahAlamat(VoidCallback pasang) => WidgetsBinding.instance.addPostFrameCallback((_) {
  WidgetsBinding.instance
    ..addPostFrameCallback((_) => pasang())
    ..scheduleFrame();
});

/// Pasang judul halaman yang tampil sekali lagi, walau halamannya tidak berganti. Begitu Kembali ditekan, browser memakai judul
/// entri yang dituju, tetapi halamannya bisa tetap (Batal, atau hanya lapisannya yang ditutup) atau dialihkan gerbang.
void ulangJudulTab(GoRouter router) => _sesudahAlamat(() {
  // Judul yang sama dengan yang terakhir dipasang diabaikan browser.
  pasangJudulPeramban('');
  pasangJudulPeramban(_judulHalaman(router));
});

/// Ganti judul tab browser setiap kali halaman teratas [router] berganti. Mengembalikan pelepas pendengar.
VoidCallback ikutiJudulTab(GoRouter router) {
  final delegasi = router.routerDelegate;
  var judul = Konfigurasi.namaPortal;
  var hidup = true;

  void pasang() {
    if (!hidup) return;
    final baru = _judulHalaman(router);
    if (baru == judul) return;
    judul = baru;
    pasangJudulPeramban(baru);
  }

  void jadwalkan() => _sesudahAlamat(pasang);

  delegasi.addListener(jadwalkan);
  return () {
    hidup = false;
    delegasi.removeListener(jadwalkan);
  };
}
