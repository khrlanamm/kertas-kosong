import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/bimbel/layar_nyala.dart';
import 'package:portal/util/bimbel/layar_nyala_logika.dart';

/// Kunci palsu: mencatat berapa kali dilepas dan bisa dibuat "dilepas peramban".
class _KunciPalsu implements KunciLayar {
  _KunciPalsu(this.nomor);

  final int nomor;
  int dilepasKali = 0;
  Object? galatLepas;

  @override
  bool dilepas = false;

  @override
  Future<void> lepas() async {
    dilepasKali++;
    dilepas = true;
    if (galatLepas != null) throw galatLepas!;
  }
}

/// Penyedia kunci palsu: tiap permintaan ditahan sampai tes menyelesaikannya.
class _PenyediaPalsu {
  final List<Completer<KunciLayar>> menunggu = [];
  final List<_KunciPalsu> dibuat = [];

  int get permintaan => menunggu.length;

  Future<KunciLayar> minta() {
    final c = Completer<KunciLayar>();
    menunggu.add(c);
    return c.future;
  }

  /// Selesaikan permintaan ke-[i] dengan kunci baru dan kembalikan kunci itu.
  _KunciPalsu beri([int? i]) {
    final kunci = _KunciPalsu(dibuat.length + 1);
    dibuat.add(kunci);
    menunggu[i ?? menunggu.length - 1].complete(kunci);
    return kunci;
  }

  void tolak([int? i]) => menunggu[i ?? menunggu.length - 1].completeError(StateError('izin ditolak'));
}

void main() {
  test('di luar browser wake lock tidak berbuat apa-apa dan tidak melempar', () async {
    final layar = buatLayarNyala();
    expect(await layar.nyalakan(), isFalse);
    expect(await layar.nyalakan(), isFalse);
    await layar.matikan();
    await layar.matikan();
  });

  group('PengelolaLayarNyala (logika wake lock web, diuji dengan penyedia kunci palsu)', () {
    late _PenyediaPalsu penyedia;
    late PengelolaLayarNyala pengelola;

    setUp(() {
      penyedia = _PenyediaPalsu();
      pengelola = PengelolaLayarNyala(penyedia.minta);
    });

    test('nyalakan meminta kunci sekali dan aman diulang', () async {
      final hasil = pengelola.nyalakan();
      expect(penyedia.permintaan, 1);
      penyedia.beri();
      expect(await hasil, isTrue);
      expect(pengelola.memegangKunci, isTrue);
      expect(await pengelola.nyalakan(), isTrue);
      expect(await pengelola.pulihkan(), isTrue);
      expect(penyedia.permintaan, 1, reason: 'kunci masih dipegang: tidak meminta lagi');
    });

    test('permintaan diserialkan: nyalakan dan dua pemulihan beruntun sebelum selesai berbagi satu permintaan', () async {
      final a = pengelola.nyalakan();
      final b = pengelola.pulihkan();
      final c = pengelola.pulihkan();
      expect(penyedia.permintaan, 1, reason: 'dua visibilitychange berurutan tidak boleh membuat kunci kedua');
      final kunci = penyedia.beri();
      expect(await Future.wait([a, b, c]), [true, true, true]);
      expect(kunci.dilepasKali, 0);
      await pengelola.matikan();
      expect(kunci.dilepasKali, 1);
      expect(pengelola.memegangKunci, isFalse);
      expect(penyedia.dibuat, hasLength(1), reason: 'tidak ada kunci yatim yang tak pernah dilepas');
    });

    test('matikan sebelum permintaan selesai: kunci yang baru tiba langsung dilepas', () async {
      final hasil = pengelola.nyalakan();
      await pengelola.matikan();
      final kunci = penyedia.beri();
      expect(await hasil, isFalse);
      expect(kunci.dilepasKali, 1, reason: 'halaman sudah ditutup: layar tidak boleh tertahan menyala');
      expect(pengelola.memegangKunci, isFalse);
      expect(await pengelola.pulihkan(), isFalse);
      expect(penyedia.permintaan, 1, reason: 'sudah dimatikan: tidak meminta lagi');
    });

    test('matikan lalu nyalakan lagi selagi permintaan berjalan: kunci dipertahankan', () async {
      final a = pengelola.nyalakan();
      await pengelola.matikan();
      final b = pengelola.nyalakan();
      expect(penyedia.permintaan, 1);
      final kunci = penyedia.beri();
      expect(await a, isTrue);
      expect(await b, isTrue);
      expect(kunci.dilepasKali, 0);
      expect(pengelola.memegangKunci, isTrue);
    });

    test('matikan melepas kunci yang dipegang dan menelan galat lepas', () async {
      final hasil = pengelola.nyalakan();
      final kunci = penyedia.beri()..galatLepas = StateError('gagal lepas');
      await hasil;
      await pengelola.matikan();
      expect(kunci.dilepasKali, 1);
      await pengelola.matikan();
      expect(kunci.dilepasKali, 1, reason: 'sudah dilepas: tidak dilepas dua kali');
    });

    test('kunci yang dilepas peramban diminta ulang saat pulihkan', () async {
      final hasil = pengelola.nyalakan();
      final pertama = penyedia.beri();
      await hasil;
      pertama.dilepas = true; // tab tersembunyi: peramban melepas sendiri
      expect(pengelola.memegangKunci, isFalse);

      final pulih = pengelola.pulihkan();
      expect(penyedia.permintaan, 2);
      final kedua = penyedia.beri();
      expect(await pulih, isTrue);
      expect(pengelola.memegangKunci, isTrue);
      await pengelola.matikan();
      expect(kedua.dilepasKali, 1);
      expect(pertama.dilepasKali, 0, reason: 'kunci lama sudah dilepas peramban');
    });

    test('permintaan ditolak mengembalikan false dan bisa dicoba lagi', () async {
      final hasil = pengelola.nyalakan();
      penyedia.tolak();
      expect(await hasil, isFalse);
      expect(pengelola.memegangKunci, isFalse);

      final lagi = pengelola.pulihkan();
      expect(penyedia.permintaan, 2, reason: 'kegagalan tidak membuat permintaan macet');
      penyedia.beri();
      expect(await lagi, isTrue);
    });

    test('pulihkan sebelum nyalakan tidak meminta apa pun', () async {
      expect(await pengelola.pulihkan(), isFalse);
      expect(penyedia.permintaan, 0);
    });
  });
}
