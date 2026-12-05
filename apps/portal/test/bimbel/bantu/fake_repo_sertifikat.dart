import 'dart:async';

import 'package:portal/data/bimbel/model_sertifikat.dart';
import 'package:portal/layanan/bimbel/repo_sertifikat.dart';

/// Pengganti [RepoSertifikat] untuk tes. Daftar sertifikat milik sendiri bawaannya kosong (supaya layar yang
/// menampilkannya tidak terus memuat); verifikasi bawaannya "tidak ditemukan". Dipasang lewat `overrideBimbel(sertifikat:)`.
class FakeRepoSertifikat implements RepoSertifikat {
  FakeRepoSertifikat({this.saya = const []});

  /// Sertifikat milik akun yang dipantau; ubah lewat [isiSaya] supaya pemantau ikut menerima.
  List<Sertifikat> saya;
  Object? _galatSaya;
  final StreamController<void> _berubah = StreamController<void>.broadcast(sync: true);

  /// Data verifikasi per kode tersimpan; kode tanpa isian dibaca "tidak ditemukan".
  final Map<String, Verifikasi> verifikasi = {};

  /// Galat untuk bacaan verifikasi berikutnya (mis. jaringan putus).
  Object? galatVerifikasi;

  /// Penyelesai bacaan verifikasi yang ditahan; null = langsung selesai.
  Completer<void>? tahanVerifikasi;

  /// Kode yang dibaca lewat [ambilVerifikasi], berurutan.
  final List<String> verifikasiDibaca = [];

  /// UID yang meminta [pantauSertifikatSaya].
  final List<String> sayaDibaca = [];

  void isiSaya(List<Sertifikat> daftar) {
    saya = daftar;
    _galatSaya = null;
    _berubah.add(null);
  }

  void gagalSaya(Object galat) {
    _galatSaya = galat;
    _berubah.add(null);
  }

  void tutup() => _berubah.close();

  @override
  Stream<List<Sertifikat>> pantauSertifikatSaya(String uid) {
    sayaDibaca.add(uid);
    late final StreamController<List<Sertifikat>> c;
    StreamSubscription<void>? l;
    void kirim() {
      if (c.isClosed) return;
      final g = _galatSaya;
      if (g != null) {
        c.addError(g);
      } else {
        c.add(urutSertifikatTerbaru([
          for (final s in saya)
            if (s.uid.isEmpty || s.uid == uid) s,
        ]));
      }
    }

    c = StreamController<List<Sertifikat>>(
      onListen: () {
        kirim();
        l = _berubah.stream.listen((_) => kirim());
      },
      onCancel: () => l?.cancel(),
    );
    return c.stream;
  }

  @override
  Future<Verifikasi?> ambilVerifikasi(String kode) async {
    verifikasiDibaca.add(kode);
    final t = tahanVerifikasi;
    if (t != null) await t.future;
    final g = galatVerifikasi;
    if (g != null) throw g;
    return verifikasi[kode];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
