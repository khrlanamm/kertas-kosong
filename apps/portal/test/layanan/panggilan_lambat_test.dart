import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart' show PeranProgram;
import 'package:portal/data/model.dart' show AksiPengerjaan;
import 'package:portal/layanan/bimbel/fungsi_bimbel.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/layanan/panggilan_lambat.dart';

/// `FirebaseFunctions` palsu: mencatat batas waktu tiap callable dan menahan semua jawaban sampai [jawab] selesai.
class _Functions implements FirebaseFunctions {
  final Map<String, Duration> batas = {};
  final Completer<void> jawab = Completer<void>();

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) {
    batas[name] = options!.timeout;
    return _Callable(jawab.future);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Callable implements HttpsCallable {
  _Callable(this._jawab);

  final Future<void> _jawab;

  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    await _jawab;
    return _Hasil<T>();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Hasil<T> implements HttpsCallableResult<T> {
  @override
  T get data => const <Object?, Object?>{} as T;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => expect(panggilanLambat.value, 0, reason: 'sisa tes sebelumnya'));

  group('pantauPanggilan', () {
    testWidgets('dihitung sesudah 15 detik tanpa jawaban, sampai jawabannya datang', (tester) async {
      final server = Completer<int>();
      final hasil = pantauPanggilan(() => server.future);
      await tester.pump(const Duration(seconds: 14));
      expect(panggilanLambat.value, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(panggilanLambat.value, 1);
      server.complete(7);
      expect(await hasil, 7);
      expect(panggilanLambat.value, 0);
    });

    testWidgets('galat diteruskan dan hitungannya kembali', (tester) async {
      final server = Completer<int>();
      Object? galat;
      unawaited(pantauPanggilan(() => server.future).then<void>((_) {}, onError: (Object e) => galat = e));
      await tester.pump(const Duration(seconds: 16));
      expect(panggilanLambat.value, 1);
      server.completeError(const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await tester.pump();
      expect(galat, isA<GalatBimbel>());
      expect(panggilanLambat.value, 0);
    });

    testWidgets('dijawab atau ditolak tepat waktu: tidak pernah dihitung', (tester) async {
      expect(await pantauPanggilan(() async => 7), 7);
      await expectLater(pantauPanggilan<int>(() async => throw StateError('ditolak')), throwsStateError);
      await tester.pump(const Duration(minutes: 1));
      expect(panggilanLambat.value, 0);
    });

    testWidgets('dua panggilan bersamaan dihitung dua', (tester) async {
      final satu = Completer<void>();
      final dua = Completer<void>();
      unawaited(pantauPanggilan(() => satu.future));
      unawaited(pantauPanggilan(() => dua.future));
      await tester.pump(const Duration(seconds: 16));
      expect(panggilanLambat.value, 2);
      satu.complete();
      await tester.pump();
      expect(panggilanLambat.value, 1);
      dua.complete();
      await tester.pump();
      expect(panggilanLambat.value, 0);
    });

    testWidgets('panggilan diam tidak pernah dihitung', (tester) async {
      final server = Completer<void>();
      unawaited(pantauPanggilan(() => server.future, diam: true));
      await tester.pump(const Duration(minutes: 5));
      expect(panggilanLambat.value, 0);
      server.complete();
      await tester.pump();
      expect(panggilanLambat.value, 0);
    });
  });

  group('panggilan fungsi', () {
    /// Penghitung sesudah 16 detik tanpa jawaban untuk satu panggilan; jawabannya lalu dikirim.
    Future<int> lambat(WidgetTester tester, Completer<void> jawab, Future<Object?> panggilan) async {
      unawaited(panggilan.then<void>((_) {}, onError: (Object _) {}));
      await tester.pump(const Duration(seconds: 16));
      final n = panggilanLambat.value;
      jawab.complete();
      await tester.pump();
      expect(panggilanLambat.value, 0);
      return n;
    }

    Future<int> lambatBimbel(WidgetTester tester, Future<Object?> Function(FungsiBimbel f) panggil) {
      final jawab = Completer<void>();
      final fungsi = FungsiBimbel((nama, data, {batas}) async {
        await jawab.future;
        return const {};
      });
      return lambat(tester, jawab, panggil(fungsi));
    }

    final foto = (bytes: Uint8List(0), lebar: 1, tinggi: 1, tipe: 'image/jpeg');

    testWidgets('FungsiBimbel: yang ditunggu pemakai dihitung', (tester) async {
      for (final (nama, panggil) in <(String, Future<Object?> Function(FungsiBimbel))>[
        ('simpanProgram', (f) => f.simpanProgram(programId: 'p', perubahan: {'judul': 'x'})),
        ('putuskan', (f) => f.putuskan('p', [const KeputusanPendaftar.terima('u')])),
        ('daftarProgram', (f) => f.daftarProgram(programId: 'p', peran: PeranProgram.peserta, data: {})),
        ('simpanFotoAkun', (f) => f.simpanFotoAkun(foto)),
        ('ambilBerkasPendaftaran', (f) => f.ambilBerkasPendaftaran('p', 'q1')),
        ('ambilBerkasJawabanKabar', (f) => f.ambilBerkasJawabanKabar(programId: 'p', id: 'k', uid: 'u', qid: 'q1')),
        ('hasilKabar', (f) => f.hasilKabar('p', 'k')),
        ('sertifikatCalon', (f) => f.sertifikatCalon('p')),
        ('sertifikatDaftar', (f) => f.sertifikatDaftar('p')),
      ]) {
        expect(await lambatBimbel(tester, panggil), 1, reason: nama);
      }
    });

    testWidgets('FungsiBimbel: panggilan latar dan yang layarnya punya kalimat sendiri tidak dihitung', (tester) async {
      for (final (nama, panggil) in <(String, Future<Object?> Function(FungsiBimbel))>[
        ('waktuServer', (f) => f.waktuServer()),
        ('kodeAbsen', (f) => f.kodeAbsen('p', 'A_pu_1')),
        ('absen', (f) => f.absen(programId: 'p', pertemuanId: 'A_pu_1', kode: '123456')),
        ('ambilFoto', (f) => f.ambilFoto('p')),
        ('ambilFotoAkun', (f) => f.ambilFotoAkun()),
        ('ambilFotoAkunAdmin', (f) => f.ambilFotoAkunAdmin(['u'])),
        (
          'laporFotoGagal',
          (f) => f.laporFotoGagal(tahap: Kontrak.tahapFotoKirim, kode: 'x', ukuran: 1, percobaan: 1, lama: Duration.zero, tunda: Duration.zero),
        ),
        ('hapusProgram', (f) => f.hapusProgram(programId: 'p', konfirmasi: 'x')),
        ('hitungUlangSkor', (f) => f.hitungUlangSkor('p')),
      ]) {
        expect(await lambatBimbel(tester, panggil), 0, reason: nama);
      }
    });

    testWidgets('LayananFungsi: dihitung kecuali mulaiSubtes, dan mengumpulkan subtes ditunggu 30 detik saja', (tester) async {
      final kumpul = _Functions();
      expect(await lambat(tester, kumpul.jawab, LayananFungsi(kumpul).kumpulkanSubtes('u1', 'pu')), 1);
      expect(kumpul.batas, {'kumpulkanSubtes': const Duration(seconds: 30)});

      // Halaman pengerjaan mengulang sendiri dan punya kalimatnya sendiri, jadi panggilannya tidak dihitung.
      final mulai = _Functions();
      expect(await lambat(tester, mulai.jawab, LayananFungsi(mulai).mulaiSubtes('u1', 'pu', batas: const Duration(seconds: 15))), 0);
      expect(mulai.batas, {'mulaiSubtes': const Duration(seconds: 15)});

      final bahas = _Functions();
      expect(await lambat(tester, bahas.jawab, LayananFungsi(bahas).pembahasan('u1')), 1);

      // Tambah waktu tidak aman diulang, jadi batasnya tetap sama dengan sebelumnya.
      final atur = _Functions();
      expect(await lambat(tester, atur.jawab, LayananFungsi(atur).aturPengerjaan(ujianId: 'u1', uid: 'x', subtesId: 'pu', aksi: AksiPengerjaan.values.first)), 1);
      expect(atur.batas, {'aturPengerjaan': const Duration(seconds: 120)});

      // Menghapus tryout menunggu sampai server (300 detik) menjawab, supaya galatnya yang tampil.
      final hapus = _Functions();
      expect(await lambat(tester, hapus.jawab, LayananFungsi(hapus).hapusTryout('u1')), 1);
      expect(hapus.batas, {'aturPengerjaan': const Duration(seconds: 310)});
    });
  });
}
