import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../util/bimbel/draf_form.dart';
import 'batas_tulis.dart' show lupakanTertunda;

/// Hasil pengiriman email verifikasi untuk akun yang sedang masuk. [belumTahu]: tidak dikirim dari tab ini.
enum KirimVerifikasi { belumTahu, mengirim, terkirim, gagal }

class LayananAuth {
  LayananAuth(this._auth, {this.penyimpanDraf = const PenyimpanDrafBrowser()});

  final FirebaseAuth _auth;

  /// Tempat draf formulir; bawaannya penyimpanan browser. Dipakai [keluar] dan [perubahan] untuk menghapus
  /// semua draf (isinya data pribadi) begitu tidak ada akun yang masuk.
  final PenyimpanDraf penyimpanDraf;

  /// Perubahan status masuk. Begitu tidak ada akun yang masuk, semua draf formulir di browser ini dihapus juga: sesi bisa
  /// berakhir tanpa tombol Keluar (token dicabut, akun dihapus dari perangkat lain, keluar di tab lain). Begitu ada akun
  /// yang masuk lagi, tanda [baruKeluar] dan [daftarLagi] dihapus.
  Stream<User?> get perubahan => _auth.authStateChanges().asyncMap((akun) async {
    if (akun == null) {
      hapusSemuaDrafForm(penyimpanDraf);
      lupakanTertunda();
      kirimVerifikasiStatus.value = _hasilKirim = KirimVerifikasi.belumTahu;
    } else {
      _baruKeluar = false;
      _akunHilang = false;
      _daftarLagi = false;
      await _selaraskanToken(akun);
    }
    return akun;
  });

  /// Akun email yang baru diverifikasi lewat tautan di email bisa masih memegang token lama (`email_verified` false), yang
  /// ditolak rules. Token diperbarui sekali sebelum portal memakainya.
  Future<void> _selaraskanToken(User akun) async {
    try {
      if (!akun.emailVerified) return;
      final token = await akun.getIdTokenResult();
      if (token.claims?['email_verified'] != true) await akun.getIdToken(true);
    } catch (_) {
      // Token tidak terbaca (mis. luring): halaman yang membacanya punya tombol "Coba lagi" sendiri.
    }
  }

  User? get pengguna => _auth.currentUser;

  Future<void> masukGoogle() async {
    final penyedia = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
    await _auth.signInWithPopup(penyedia);
  }

  Future<void> masukEmail(String email, String sandi) => _auth.signInWithEmailAndPassword(email: email.trim(), password: sandi);

  /// Buat akun lalu kirim email verifikasinya. Email yang gagal terkirim tidak dilempar, karena akunnya sudah jadi: router sudah
  /// memindahkan orang ke halaman verifikasi, dan di sana kegagalannya tampil lewat [kirimVerifikasiStatus].
  Future<void> daftarEmail(String email, String sandi, {String? lanjutUrl}) async {
    final kredensial = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: sandi);
    final akun = kredensial.user;
    if (akun == null) return;
    try {
      await _kirimVerifikasiKe(akun, lanjutUrl, pertama: true);
    } catch (e) {
      debugPrint('Email verifikasi belum terkirim: $e');
    }
  }

  Future<void> kirimVerifikasi({String? lanjutUrl}) async {
    final akun = _auth.currentUser;
    if (akun != null) await _kirimVerifikasiKe(akun, lanjutUrl, pertama: false);
  }

  /// Didengarkan halaman verifikasi, yang bisa sudah tampil sebelum pengiriman pertama selesai.
  final ValueNotifier<KirimVerifikasi> kirimVerifikasiStatus = ValueNotifier(KirimVerifikasi.belumTahu);

  /// Hasil semua pengiriman yang sudah selesai; tidak pernah [KirimVerifikasi.mengirim].
  KirimVerifikasi _hasilKirim = KirimVerifikasi.belumTahu;

  /// [pertama]: kiriman saat akun dibuat, satu-satunya yang kegagalannya berarti belum ada email sama sekali. Kirim ulang yang
  /// gagal membiarkan hasil sebelumnya, karena tautannya bisa sudah ada di kotak masuk.
  Future<void> _kirimVerifikasiKe(User akun, String? lanjutUrl, {required bool pertama}) async {
    kirimVerifikasiStatus.value = KirimVerifikasi.mengirim;
    try {
      await _kirimEmailVerifikasi(akun, lanjutUrl);
      _hasilKirim = KirimVerifikasi.terkirim;
    } catch (_) {
      if (pertama && _hasilKirim != KirimVerifikasi.terkirim) _hasilKirim = KirimVerifikasi.gagal;
      rethrow;
    } finally {
      kirimVerifikasiStatus.value = _hasilKirim;
    }
  }

  /// Email verifikasi dengan tombol "Lanjutkan" ke [lanjutUrl]. Domain yang belum diizinkan di Firebase Auth tidak boleh
  /// menggagalkan pendaftaran: email dikirim tanpa tautan balik.
  Future<void> _kirimEmailVerifikasi(User akun, String? lanjutUrl) async {
    if (lanjutUrl == null) return akun.sendEmailVerification();
    try {
      await akun.sendEmailVerification(ActionCodeSettings(url: lanjutUrl));
    } on FirebaseAuthException catch (e) {
      if (!const {'unauthorized-continue-uri', 'invalid-continue-uri'}.contains(e.code)) rethrow;
      await akun.sendEmailVerification();
    }
  }

  /// Muat ulang status akun dan perbarui token, supaya server ikut melihat email sudah terverifikasi.
  /// Mengembalikan true jika akun tidak lagi perlu verifikasi.
  Future<bool> muatUlang() async {
    await _auth.currentUser?.reload();
    final akun = _auth.currentUser;
    if (akun == null) return false;
    await akun.getIdToken(true);
    return !perluVerifikasiEmail(akun);
  }

  /// Akun yang sedang masuk masih ada di Firebase Auth? False hanya bila Auth memastikan akunnya sudah dihapus. Galat lain (mis.
  /// luring) dianggap masih ada, supaya koneksi buruk tidak mengeluarkan siapa pun.
  ///
  /// Di web, SDK Auth mengeluarkan akun yang hilang di dalam `reload()`, sebelum galatnya sampai ke sini. Karena itu
  /// [baruKeluar] sudah menyala sejak sebelum bertanya, dan padam lagi hanya bila akunnya ternyata masih ada.
  Future<bool> masihAda() async {
    _akunHilang = true;
    final ada = await _tanyaMasihAda();
    if (ada) _akunHilang = false;
    return ada;
  }

  Future<bool> _tanyaMasihAda() async {
    try {
      await _auth.currentUser?.reload();
      return true;
    } on FirebaseAuthException catch (e) {
      return !const {'user-not-found', 'user-token-expired'}.contains(e.code);
    } catch (_) {
      return true;
    }
  }

  Future<void> aturUlangSandi(String email) => _auth.sendPasswordResetEmail(email: email.trim());

  /// Keluar dari akun. Semua draf formulir di browser ini dihapus lebih dulu: isinya data pribadi (nama, nomor
  /// HP, alamat, data wali) dan komputer bisa dipakai orang berikutnya. Semua jalur keluar lewat sini, jadi satu tempat cukup.
  Future<void> keluar() => _keluar(ingatTujuan: false);

  /// Keluar di tengah pendaftaran: sama dengan [keluar], tetapi router tetap membawa tautan pendaftaran supaya akun berikutnya
  /// sampai di formulir yang sama.
  Future<void> keluarTetapKeTujuan() => _keluar(ingatTujuan: true);

  /// Keluar karena salah menulis email, untuk membuat akun lagi: halaman masuk terbuka di mode Daftar ([daftarLagi]).
  /// [tetapKeTujuan] seperti [keluarTetapKeTujuan].
  Future<void> keluarUntukDaftarLagi({required bool tetapKeTujuan}) async {
    _daftarLagi = true;
    try {
      await _keluar(ingatTujuan: tetapKeTujuan);
    } catch (_) {
      _daftarLagi = false;
      rethrow;
    }
  }

  Future<void> _keluar({required bool ingatTujuan}) async {
    hapusSemuaDrafForm(penyimpanDraf);
    _baruKeluar = !ingatTujuan;
    try {
      await _auth.signOut();
    } catch (_) {
      // Masih masuk: tanda tidak boleh tertinggal untuk pengalihan lain nanti (mis. sesi kedaluwarsa).
      _baruKeluar = false;
      _akunHilang = false;
      rethrow;
    }
  }

  bool _baruKeluar = false;

  /// Akun yang masuk sedang diperiksa, atau sudah dipastikan hilang ([masihAda]).
  bool _akunHilang = false;

  /// True sejak [keluar] berhasil, atau akunnya dipastikan hilang ([masihAda]), sampai akun berikutnya masuk. Router memakainya saat mengalihkan ke halaman masuk:
  /// alamat halaman terakhir tidak dibawa sebagai `ke`, supaya akun berikutnya di perangkat yang sama mulai dari berandanya
  /// sendiri, bukan dari halaman akun sebelumnya. Tanda hanya hidup di tab ini: alamat QR absen yang dibuka sesudah keluar
  /// memuat halaman baru, jadi tujuannya tetap terbawa.
  bool get baruKeluar => _baruKeluar || _akunHilang;

  bool _daftarLagi = false;

  /// True sejak [keluarUntukDaftarLagi] sampai akun berikutnya masuk.
  bool get daftarLagi => _daftarLagi;
}

/// Akun email dan kata sandi harus memverifikasi emailnya. Akun Google sudah diverifikasi Google.
bool perluVerifikasiEmail(User akun) => !akun.emailVerified && akun.providerData.any((p) => p.providerId == 'password');

/// Yang sedang dikerjakan orang saat galat autentikasi datang: kode yang sama bisa berarti lain.
enum AksiAuth { masuk, google, daftar, aturUlang, verifikasi }

/// Pesan galat autentikasi [e] dalam bahasa Indonesia, menurut [aksi]. Kodenya hanya ditulis di konsol browser.
String pesanGalatAuth(Object e, {required AksiAuth aksi}) {
  if (e is! FirebaseAuthException) return pesanKodeAuth('', aksi);
  debugPrint('Galat auth saat ${aksi.name}: ${e.code}');
  return pesanKodeAuth(e.code, aksi);
}

/// Kalimat untuk satu kode galat Firebase Auth.
String pesanKodeAuth(String kode, AksiAuth aksi) {
  return switch (kode) {
    'invalid-email' => 'Format email tidak valid.',
    'user-disabled' => 'Akun ini dinonaktifkan.',
    'user-not-found' || 'wrong-password' || 'invalid-credential' when aksi == AksiAuth.masuk =>
      'Email atau kata sandi salah. Kalau akunmu dibuat dengan Google, pakai tombol "Masuk dengan Google".',
    'user-not-found' when aksi == AksiAuth.aturUlang => 'Belum ada akun dengan email ini. Periksa ejaannya, atau tekan Daftar.',
    'user-token-expired' => 'Sesi masukmu sudah berakhir. Masuk lagi.',
    'email-already-in-use' => 'Email ini sudah terdaftar. Silakan masuk.',
    'weak-password' => 'Kata sandi terlalu lemah. Gunakan minimal 8 karakter.',
    'too-many-requests' => 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
    'popup-closed-by-user' || 'cancelled-popup-request' => 'Jendela masuk Google ditutup sebelum selesai.',
    'popup-blocked' => 'Jendela masuk diblokir browser. Izinkan pop-up untuk situs ini.',
    'network-request-failed' => 'Koneksi bermasalah. Periksa internet kamu.',
    'account-exists-with-different-credential' => 'Email ini sudah terdaftar dengan cara masuk lain.',
    _ => 'Belum berhasil. Muat ulang halaman, lalu coba lagi.',
  };
}
