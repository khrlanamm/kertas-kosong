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

/// Akun baru yang email verifikasinya gagal dikirim selama [galat] terisi, atau tertahan sampai [tahan] selesai.
class _Akun implements User {
  Object? galat;
  Completer<void>? tahan;

  @override
  Future<void> sendEmailVerification([ActionCodeSettings? actionCodeSettings]) async {
    if (tahan case final t?) return t.future;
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
      for (final (kode, aksi, pesan) in [
        ('user-not-found', AksiAuth.masuk, salah),
        ('wrong-password', AksiAuth.masuk, salah),
        ('invalid-credential', AksiAuth.masuk, salah),
        ('user-not-found', AksiAuth.aturUlang, 'Belum ada akun dengan email ini. Periksa ejaannya, atau tekan Daftar.'),
        ('user-token-expired', AksiAuth.verifikasi, 'Sesi masukmu sudah berakhir. Masuk lagi.'),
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
        'account-exists-with-different-credential', 'user-token-expired', 'web-storage-unsupported', 'kode-baru',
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

    /// Kirim ulang yang ditolak Firebase. Galatnya tetap dilempar, supaya pesannya tampil.
    Future<void> kirimUlangGagal(_FirebaseAuthPalsu firebase, LayananAuth auth) async {
      firebase.akun.galat = const _GalatAuth('too-many-requests');
      await expectLater(auth.kirimVerifikasi(), throwsA(isA<FirebaseAuthException>()));
      firebase.akun.galat = null;
    }

    test('kirim ulang yang gagal tidak menghapus petunjuk untuk email yang sudah atau mungkin sudah terkirim', () async {
      final firebase = _FirebaseAuthPalsu();
      final auth = layanan(firebase);
      await kirimUlangGagal(firebase, auth);
      expect(auth.kirimVerifikasiStatus.value, KirimVerifikasi.belumTahu, reason: 'emailnya bisa terkirim di kunjungan sebelumnya');
      await auth.kirimVerifikasi();
      expect(auth.kirimVerifikasiStatus.value, KirimVerifikasi.terkirim);
      await kirimUlangGagal(firebase, auth);
      expect(auth.kirimVerifikasiStatus.value, KirimVerifikasi.terkirim);
    });

    test('kiriman pertama gagal: tetap gagal sampai satu kirim ulang berhasil', () async {
      final firebase = _FirebaseAuthPalsu()..akun.galat = const _GalatAuth('network-request-failed');
      final auth = layanan(firebase);
      await auth.daftarEmail('budi@contoh.id', 'delapan8');
      await kirimUlangGagal(firebase, auth);
      expect(auth.kirimVerifikasiStatus.value, KirimVerifikasi.gagal);
      await auth.kirimVerifikasi();
      expect(auth.kirimVerifikasiStatus.value, KirimVerifikasi.terkirim);
    });

    test('kirim ulang ditekan selagi kiriman pertama berjalan: satu yang berhasil sudah cukup', () async {
      for (final (ulangBerhasil, pertamaBerhasil, akhir) in [
        (false, false, KirimVerifikasi.gagal),
        (false, true, KirimVerifikasi.terkirim),
        (true, false, KirimVerifikasi.terkirim),
      ]) {
        final firebase = _FirebaseAuthPalsu();
        final auth = layanan(firebase);
        final pertama = Completer<void>();
        firebase.akun.tahan = pertama;
        final daftar = auth.daftarEmail('budi@contoh.id', 'delapan8');
        await pumpEventQueue();
        firebase.akun.tahan = null;
        ulangBerhasil ? await auth.kirimVerifikasi() : await kirimUlangGagal(firebase, auth);
        expect(auth.kirimVerifikasiStatus.value, isNot(KirimVerifikasi.gagal));
        pertamaBerhasil ? pertama.complete() : pertama.completeError(const _GalatAuth('network-request-failed'));
        await daftar;
        expect(auth.kirimVerifikasiStatus.value, akhir, reason: 'kirim ulang berhasil: $ulangBerhasil, kiriman pertama berhasil: $pertamaBerhasil');
      }
    });
  });
}
