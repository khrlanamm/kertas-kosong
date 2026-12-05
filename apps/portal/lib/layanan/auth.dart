import 'package:firebase_auth/firebase_auth.dart';

import '../util/bimbel/draf_form.dart';

class LayananAuth {
  LayananAuth(this._auth, {this.penyimpanDraf = const PenyimpanDrafBrowser()});

  final FirebaseAuth _auth;

  /// Tempat draf formulir pendaftaran; bawaannya `localStorage` browser. Dipakai [keluar] dan [perubahan] untuk menghapus
  /// semua draf (isinya data pribadi) begitu tidak ada akun yang masuk.
  final PenyimpanDraf penyimpanDraf;

  /// Perubahan status masuk. Begitu tidak ada akun yang masuk, semua draf formulir di browser ini dihapus juga: sesi bisa
  /// berakhir tanpa tombol Keluar (token dicabut, akun dihapus dari perangkat lain, keluar di tab lain). Begitu ada akun
  /// yang masuk lagi, tanda [baruKeluar] dihapus.
  Stream<User?> get perubahan => _auth.authStateChanges().map((akun) {
    if (akun == null) {
      hapusSemuaDrafForm(penyimpanDraf);
    } else {
      _baruKeluar = false;
    }
    return akun;
  });

  User? get pengguna => _auth.currentUser;

  Future<void> masukGoogle() async {
    final penyedia = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
    await _auth.signInWithPopup(penyedia);
  }

  Future<void> masukEmail(String email, String sandi) => _auth.signInWithEmailAndPassword(email: email.trim(), password: sandi);

  Future<void> daftarEmail(String email, String sandi) async {
    final kredensial = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: sandi);
    await kredensial.user?.sendEmailVerification();
  }

  Future<void> kirimVerifikasi() async => _auth.currentUser?.sendEmailVerification();

  /// Muat ulang status akun dan perbarui token, supaya server ikut melihat email sudah terverifikasi.
  /// Mengembalikan true jika akun tidak lagi perlu verifikasi.
  Future<bool> muatUlang() async {
    await _auth.currentUser?.reload();
    final akun = _auth.currentUser;
    if (akun == null) return false;
    await akun.getIdToken(true);
    return !perluVerifikasiEmail(akun);
  }

  Future<void> aturUlangSandi(String email) => _auth.sendPasswordResetEmail(email: email.trim());

  /// Keluar dari akun. Semua draf formulir pendaftaran di browser ini dihapus lebih dulu: isinya data pribadi (nama, nomor
  /// HP, alamat, data wali) dan komputer bisa dipakai orang berikutnya. Semua jalur keluar lewat sini, jadi satu tempat cukup.
  Future<void> keluar() async {
    hapusSemuaDrafForm(penyimpanDraf);
    _baruKeluar = true;
    try {
      await _auth.signOut();
    } catch (_) {
      // Masih masuk: tanda tidak boleh tertinggal untuk pengalihan lain nanti (mis. sesi kedaluwarsa).
      _baruKeluar = false;
      rethrow;
    }
  }

  bool _baruKeluar = false;

  /// True sejak [keluar] berhasil sampai akun berikutnya masuk. Router memakainya saat mengalihkan ke halaman masuk:
  /// alamat halaman terakhir tidak dibawa sebagai `ke`, supaya akun berikutnya di perangkat yang sama mulai dari berandanya
  /// sendiri, bukan dari halaman akun sebelumnya. Tanda hanya hidup di tab ini: alamat QR absen yang dibuka sesudah keluar
  /// memuat halaman baru, jadi tujuannya tetap terbawa.
  bool get baruKeluar => _baruKeluar;
}

/// Akun email dan kata sandi harus memverifikasi emailnya. Akun Google sudah diverifikasi Google.
bool perluVerifikasiEmail(User akun) => !akun.emailVerified && akun.providerData.any((p) => p.providerId == 'password');

/// Pesan galat autentikasi dalam bahasa Indonesia.
String pesanGalatAuth(Object e) {
  if (e is! FirebaseAuthException) return 'Terjadi kesalahan. Coba lagi.';
  return switch (e.code) {
    'invalid-email' => 'Format email tidak valid.',
    'user-disabled' => 'Akun ini dinonaktifkan.',
    'user-not-found' || 'wrong-password' || 'invalid-credential' => 'Email atau kata sandi salah.',
    'email-already-in-use' => 'Email ini sudah terdaftar. Silakan masuk.',
    'weak-password' => 'Kata sandi terlalu lemah. Gunakan minimal 8 karakter.',
    'too-many-requests' => 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
    'popup-closed-by-user' || 'cancelled-popup-request' => 'Jendela masuk Google ditutup sebelum selesai.',
    'popup-blocked' => 'Jendela masuk diblokir browser. Izinkan pop-up untuk situs ini.',
    'network-request-failed' => 'Koneksi bermasalah. Periksa internet kamu.',
    'account-exists-with-different-credential' => 'Email ini sudah terdaftar dengan cara masuk lain.',
    _ => 'Gagal masuk (${e.code}).',
  };
}
