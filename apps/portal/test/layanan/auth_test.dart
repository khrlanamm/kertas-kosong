import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/draf_form.dart';

class _GalatAuth implements FirebaseAuthException {
  const _GalatAuth(this.code);

  @override
  final String code;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Akun baru yang email verifikasinya gagal dikirim selama [galat] terisi.
class _Akun implements User {
  Object? galat;

  @override
  Future<void> sendEmailVerification([ActionCodeSettings? actionCodeSettings]) async {
    if (galat case final g?) throw g;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Kredensial implements UserCredential {
  _Kredensial(this.user);

  @override
  final User user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FirebaseAuthPalsu implements FirebaseAuth {
  final _Akun akun = _Akun();
  final StreamController<User?> perubahan = StreamController<User?>.broadcast();

  @override
  Stream<User?> authStateChanges() => perubahan.stream;

  @override
  User? get currentUser => akun;

  @override
  Future<UserCredential> createUserWithEmailAndPassword({required String email, required String password}) async => _Kredensial(akun);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('pesanKodeAuth', () {
    test('kode yang sama dijelaskan menurut yang sedang dikerjakan', () {
      const salah = 'Email atau kata sandi salah. Kalau akunmu dibuat dengan Google, pakai tombol "Masuk dengan Google".';
      const umum = 'Belum berhasil. Muat ulang halaman, lalu coba lagi.';
      const berakhir = 'Sesi masukmu sudah berakhir. Masuk lagi.';
      for (final (kode, aksi, pesan) in [
        ('user-not-found', AksiAuth.masuk, salah),
        ('wrong-password', AksiAuth.masuk, salah),
        ('invalid-credential', AksiAuth.masuk, salah),
        ('user-not-found', AksiAuth.aturUlang, 'Belum ada akun dengan email ini. Periksa ejaannya, atau tekan Daftar.'),
        ('user-token-expired', AksiAuth.verifikasi, berakhir),
        ('requires-recent-login', AksiAuth.verifikasi, berakhir),
        ('email-already-in-use', AksiAuth.daftar, 'Email ini sudah terdaftar. Silakan masuk.'),
        ('invalid-credential', AksiAuth.google, umum),
        ('invalid-credential', AksiAuth.aturUlang, umum),
        ('internal-error', AksiAuth.masuk, umum),
        ('operation-not-allowed', AksiAuth.daftar, umum),
      ]) {
        expect(pesanKodeAuth(kode, aksi), pesan, reason: '$kode saat ${aksi.name}');
      }
    });

    test('tiap pesan berupa kalimat Indonesia pendek tanpa kode mentah', () {
      const kode = [
        'invalid-email', 'user-disabled', 'user-not-found', 'wrong-password', 'invalid-credential', 'email-already-in-use', 'weak-password',
        'too-many-requests', 'popup-closed-by-user', 'cancelled-popup-request', 'popup-blocked', 'network-request-failed',
        'account-exists-with-different-credential', 'user-token-expired', 'requires-recent-login', 'web-storage-unsupported', 'kode-baru',
      ];
      for (final k in kode) {
        for (final aksi in AksiAuth.values) {
          final pesan = pesanKodeAuth(k, aksi);
          expect(pesan, endsWith('.'), reason: '$k ${aksi.name}');
          expect(pesan, isNot(contains(k)));
          expect(GalatBimbel.pesanIndonesiaPendek(pesan), isTrue, reason: pesan);
        }
      }
    });

    test('pesanGalatAuth membaca kode Firebase; galat lain memakai kalimat umum', () {
      expect(pesanGalatAuth(const _GalatAuth('user-not-found'), aksi: AksiAuth.aturUlang), contains('Belum ada akun'));
      expect(pesanGalatAuth(StateError('x'), aksi: AksiAuth.masuk), pesanKodeAuth('kode-baru', AksiAuth.masuk));
    });
  });

  group('email verifikasi', () {
    LayananAuth layanan(_FirebaseAuthPalsu firebase) => LayananAuth(firebase, penyimpanDraf: PenyimpanDrafMemori({}));

    test('gagal terkirim saat mendaftar: akunnya tetap jadi, statusnya gagal sampai akunnya keluar', () async {
      final firebase = _FirebaseAuthPalsu()..akun.galat = const _GalatAuth('too-many-requests');
      final auth = layanan(firebase);
      final status = <KirimVerifikasi>[];
      auth.kirimVerifikasiStatus.addListener(() => status.add(auth.kirimVerifikasiStatus.value));
      await auth.daftarEmail('budi@contoh.id', 'delapan8');
      expect(status, [KirimVerifikasi.mengirim, KirimVerifikasi.gagal]);

      addTearDown(firebase.perubahan.close);
      final langganan = auth.perubahan.listen((_) {});
      addTearDown(langganan.cancel);
      firebase.perubahan.add(null);
      await pumpEventQueue();
      expect(auth.kirimVerifikasiStatus.value, KirimVerifikasi.belumTahu);
    });

    test('kirim ulang mencatat hasilnya, dan kegagalannya tetap dilempar supaya pesannya tampil', () async {
      final firebase = _FirebaseAuthPalsu();
      final auth = layanan(firebase);
      await auth.kirimVerifikasi();
      expect(auth.kirimVerifikasiStatus.value, KirimVerifikasi.terkirim);
      firebase.akun.galat = const _GalatAuth('network-request-failed');
      await expectLater(auth.kirimVerifikasi(), throwsA(isA<FirebaseAuthException>()));
      expect(auth.kirimVerifikasiStatus.value, KirimVerifikasi.gagal);
    });
  });
}
