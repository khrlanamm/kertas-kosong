import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_anggota.dart' show PendaftarProgram;
import '../../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider, repoBimbelProvider, uidAktifProvider;
import '../../../layanan/bimbel/fungsi_bimbel.dart' show FungsiBimbel;
import '../../../layanan/bimbel/hasil_fungsi.dart' show FotoAkunAdmin;
import '../../../util/admin/data_pengguna.dart' show FilterPengguna;
import '../../../util/bimbel/jam_server.dart' show jamPerangkatProvider;

// Provider menu Pengguna (A-182). Semua bisa di-override di tes.

/// Semua pendaftaran di semua program (dibaca sekali; muat ulang dengan `ref.invalidate`).
final semuaPendaftaranAdminProvider = FutureProvider.autoDispose<List<PendaftarProgram>>(
  (ref) => ref.watch(repoBimbelProvider).ambilSemuaPendaftaran(),
  retry: (_, _) => null,
);

/// Jam perangkat ini saat [semuaPendaftaranAdminProvider] selesai dibaca; null selama dibaca dan bila gagal. Pendaftaran yang masuk
/// sesudahnya tidak datang sendiri, jadi waktunya ditulis di layar.
final waktuBacaPendaftaranProvider = Provider.autoDispose<DateTime?>((ref) {
  final baca = ref.watch(semuaPendaftaranAdminProvider);
  return baca.isLoading || baca.hasError ? null : ref.read(jamPerangkatProvider)();
});

/// Kata cari dan filter menu Pengguna. Diingat selama portal terbuka, supaya daftarnya masih sama sesudah admin membuka satu
/// pendaftaran lalu kembali; kosong lagi sesudah keluar atau berganti akun. Sengaja tidak ditulis di alamat halaman: nama dan
/// email yang dicari akan tersimpan di riwayat browser.
class FilterPenggunaNotifier extends Notifier<FilterPengguna> {
  @override
  FilterPengguna build() {
    ref.watch(uidAktifProvider);
    return const FilterPengguna();
  }

  void atur(FilterPengguna filter) => state = filter;
}

final filterPenggunaProvider = NotifierProvider<FilterPenggunaNotifier, FilterPengguna>(FilterPenggunaNotifier.new);

/// Foto Profil satu akun di cache daftar Pengguna.
class FotoMuat {
  const FotoMuat({this.memuat = false, this.bytes, this.tipe = '', this.gagal = false});

  final bool memuat;
  final Uint8List? bytes;
  final String tipe;
  final bool gagal;

  static const FotoMuat sedang = FotoMuat(memuat: true);
}

/// Cache Foto Profil untuk avatar dan detail di menu Pengguna. [minta] mengantre uid; antrean dikirim berkelompok (paling
/// banyak `Kontrak.batasFotoAkunAdminUidMaks` uid per panggilan `ambilFoto.akunAdmin`). Butir `tunda` diantre lagi, dan
/// kelompok yang gagal dicoba sekali lagi sebelum ditandai [FotoMuat.gagal]. Cache paling banyak [batasCache] foto; yang tertua
/// dibuang lebih dulu. Dilepas saat halaman ditutup.
class FotoPenggunaNotifier extends Notifier<Map<String, FotoMuat>> {
  static const int batasCache = 300;

  /// Jeda sebelum kelompok yang gagal dicoba lagi.
  static const Duration _jedaUlang = Duration(seconds: 2);

  final Set<String> _antre = {};
  bool _jalan = false;
  Timer? _ulang;

  @override
  Map<String, FotoMuat> build() {
    ref.onDispose(() => _ulang?.cancel());
    return const {};
  }

  void minta(String uid) {
    if (state.containsKey(uid) || _antre.contains(uid)) return;
    _antre.add(uid);
    if (_jalan) return;
    _jalan = true;
    Future.microtask(_proses);
  }

  /// Muat ulang satu foto yang gagal.
  void ulangi(String uid) {
    if (state[uid]?.gagal != true) return;
    state = {...state}..remove(uid);
    minta(uid);
  }

  Future<List<FotoAkunAdmin>> _ambil(FungsiBimbel fungsi, List<String> kelompok) async {
    try {
      return await fungsi.ambilFotoAkunAdmin(kelompok);
    } catch (_) {
      final jeda = Completer<void>();
      _ulang = Timer(_jedaUlang, jeda.complete);
      await jeda.future;
    }
    return fungsi.ambilFotoAkunAdmin(kelompok);
  }

  Future<void> _proses() async {
    final fungsi = ref.read(fungsiBimbelProvider);
    try {
      while (_antre.isNotEmpty) {
        final kelompok = _antre.take(Kontrak.batasFotoAkunAdminUidMaks).toList();
        _antre.removeAll(kelompok);
        state = {...state, for (final u in kelompok) u: FotoMuat.sedang};
        Map<String, FotoMuat> hasil;
        try {
          final foto = await _ambil(fungsi, kelompok);
          hasil = {};
          for (final f in foto) {
            if (f.tunda) {
              _antre.add(f.uid);
            } else {
              hasil[f.uid] = FotoMuat(bytes: f.bytes, tipe: f.tipe);
            }
          }
          for (final u in kelompok) {
            if (!hasil.containsKey(u) && !_antre.contains(u)) hasil[u] = const FotoMuat();
          }
        } catch (_) {
          hasil = {for (final u in kelompok) u: const FotoMuat(gagal: true)};
        }
        if (!ref.mounted) return;
        final baru = {...state, ...hasil};
        for (final u in _antre) {
          baru.remove(u);
        }
        state = _pangkas(baru);
      }
    } finally {
      _jalan = false;
    }
  }

  static Map<String, FotoMuat> _pangkas(Map<String, FotoMuat> m) {
    if (m.length <= batasCache) return m;
    final kunci = m.keys.toList();
    final buang = kunci.take(m.length - batasCache).where((k) => m[k]?.memuat != true).toSet();
    return {for (final k in kunci) if (!buang.contains(k)) k: m[k]!};
  }
}

final fotoPenggunaProvider = NotifierProvider.autoDispose<FotoPenggunaNotifier, Map<String, FotoMuat>>(FotoPenggunaNotifier.new);

/// Jeda sebelum satu kelompok foto ekspor dicoba lagi, sesudah gagal pertama dan kedua.
const List<Duration> _jedaUlangEkspor = [Duration(seconds: 1), Duration(seconds: 3)];

/// Foto satu [kelompok] untuk ekspor, dicoba paling banyak tiga kali. Null bila tetap gagal, atau dibatalkan selagi menunggu.
Future<List<FotoAkunAdmin>?> _ambilKelompok(FungsiBimbel fungsi, List<String> kelompok, bool Function() batal) async {
  for (var i = 0; ; i++) {
    try {
      return await fungsi.ambilFotoAkunAdmin(kelompok);
    } catch (_) {
      if (i == _jedaUlangEkspor.length) return null;
    }
    await Future<void>.delayed(_jedaUlangEkspor[i]);
    if (batal()) return null;
  }
}

/// Ambil Foto Profil terbaru [uids] untuk ekspor, berkelompok. [kemajuan] dipanggil setelah tiap kelompok (selesai, total);
/// [batal] diperiksa sebelum tiap kelompok dan tiap percobaan ulang. Hasilnya `foto` (uid ke byte dan tipe; akun tanpa foto
/// tidak ada di peta) dan `gagal` (uid yang fotonya tidak terambil): galat tidak menggagalkan foto lain.
Future<({Map<String, ({Uint8List bytes, String tipe})> foto, Set<String> gagal})> ambilFotoEkspor(
  FungsiBimbel fungsi,
  List<String> uids, {
  required void Function(int selesai, int total) kemajuan,
  required bool Function() batal,
}) async {
  final foto = <String, ({Uint8List bytes, String tipe})>{};
  final gagal = <String>{};
  final antre = [...uids];
  var gagalBerturut = 0;
  while (antre.isNotEmpty && !batal()) {
    final kelompok = antre.take(Kontrak.batasFotoAkunAdminUidMaks).toList();
    antre.removeRange(0, kelompok.length);
    final terambil = await _ambilKelompok(fungsi, kelompok, batal);
    if (terambil == null) {
      gagal.addAll(kelompok);
      gagalBerturut++;
      if (gagalBerturut == 2) {
        // Koneksinya yang bermasalah: sisanya tidak ditunggu satu per satu.
        gagal.addAll(antre);
        antre.clear();
      }
    } else {
      gagalBerturut = 0;
      for (final f in terambil) {
        if (f.bytes case final b?) foto[f.uid] = (bytes: b, tipe: f.tipe);
      }
      antre.insertAll(0, [for (final f in terambil) if (f.tunda) f.uid]);
    }
    kemajuan(uids.length - antre.length, uids.length);
  }
  return (foto: foto, gagal: gagal);
}
