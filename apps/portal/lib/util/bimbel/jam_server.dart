import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../layanan/bimbel/galat_bimbel.dart';

// Jam server untuk semua logika waktu fitur bimbel (kontrak bagian 8.9 dan A-37): `DateTime.now() + selisih`, dengan selisih
// diukur lewat callable `waktuServer`. Jam perangkat peserta tidak dipercaya untuk absen, hitung mundur, dan jendela buka.

/// Selisih antara jam server dan jam perangkat. [sekarang] = jam perangkat + [selisih].
class JamServer {
  JamServer(DateTime Function() jam, {Duration selisihAwal = Duration.zero})
    : _jam = jam,
      _selisih = selisihAwal;

  final DateTime Function() _jam;
  Duration _selisih;
  bool _selaras = false;

  /// Jam server dikurangi jam perangkat. Nol sebelum penyelarasan pertama berhasil.
  Duration get selisih => _selisih;

  /// Sudah pernah berhasil diselaraskan dengan server.
  bool get sudahSelaras => _selaras;

  /// Jam server saat ini menurut perkiraan.
  DateTime sekarang() => _jam().add(_selisih);

  int get sekarangMs => sekarang().millisecondsSinceEpoch;

  /// Jam perangkat mentah (milidetik), tanpa selisih: titik ukur putaran jaringan.
  int get perangkatMs => _jam().millisecondsSinceEpoch;

  /// Terapkan satu ukuran. Putaran jaringan dianggap simetris: jam server ([serverMs]) dibaca di titik tengah antara
  /// [t0Ms] (jam perangkat sebelum kirim) dan [t1Ms] (setelah terima), jadi `selisih = server - (t0 + t1) / 2`.
  void terapkanUkuran({required int serverMs, required int t0Ms, required int t1Ms}) {
    _selisih = Duration(milliseconds: (serverMs - (t0Ms + t1Ms) / 2).round());
    _selaras = true;
  }

  /// Ukur selisih dengan [ambilSekarangMs] (jam server dalam milidetik), lihat [terapkanUkuran]. Galat dari
  /// [ambilSekarangMs] diteruskan dan selisih lama dipertahankan.
  Future<void> selaraskan(Future<int> Function() ambilSekarangMs) async {
    final t0 = perangkatMs;
    final server = await ambilSekarangMs();
    terapkanUkuran(serverMs: server, t0Ms: t0, t1Ms: perangkatMs);
  }
}

/// Seberapa sering jam diselaraskan ulang selama semuanya lancar.
const Duration jedaSelarasJam = Duration(minutes: 10);

/// Jeda sebelum mencoba lagi bila penyelarasan gagal: 5, 15, lalu 30 detik (seterusnya 30 detik) sampai berhasil.
/// Sesudah berhasil jadwalnya kembali ke [jedaSelarasJam]. Tanpa ini satu kegagalan awal (cold start fungsi, jaringan
/// buruk) membiarkan jam perangkat yang meleset dipakai sampai 10 menit. Jawaban `unauthenticated` tidak memakai jeda ini:
/// tab yang sudah keluar akun akan ditolak terus, jadi ia ikut [jedaSelarasJam], dan `PortalApp` menyelaraskan begitu ada
/// akun yang masuk.
const List<Duration> jedaUlangSelarasJam = [Duration(seconds: 5), Duration(seconds: 15), Duration(seconds: 30)];

/// Jam perangkat; diganti di tes.
final jamPerangkatProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Jam yang hanya maju: tidak ikut berubah saat jam perangkat diatur ulang. Diganti di tes.
final jamMonotonProvider = Provider<Duration Function()>((ref) {
  final jam = Stopwatch()..start();
  return () => jam.elapsed;
});

/// Mengetahui bahwa jam perangkat meloncat (diubah pemiliknya, atau membetulkan diri lewat jaringan): majunya tidak sama lagi dengan
/// jam yang hanya maju. Selisih di [JamServer] sesudah itu salah sampai diukur ulang. Di beberapa browser jam yang hanya maju
/// berhenti selama perangkat tidur; itu terbaca sebagai loncatan juga, dan akibatnya hanya satu pengukuran tambahan.
class PendeteksiLoncatan {
  PendeteksiLoncatan(this._perangkat, this._monoton) {
    _catat();
  }

  /// Perbedaan yang masih wajar di antara dua jam yang dibaca berurutan.
  static const Duration toleransi = Duration(seconds: 3);

  final DateTime Function() _perangkat;
  final Duration Function() _monoton;
  late DateTime _perangkatLalu;
  late Duration _monotonLalu;

  void _catat() {
    _perangkatLalu = _perangkat();
    _monotonLalu = _monoton();
  }

  /// Benar satu kali untuk setiap loncatan sejak dibuat atau sejak loncatan sebelumnya.
  bool terjadi() {
    final beda = _perangkat().difference(_perangkatLalu) - (_monoton() - _monotonLalu);
    if (beda.abs() <= toleransi) return false;
    _catat();
    return true;
  }
}

/// Menyelaraskan ulang jam saat tab atau aplikasi kembali aktif: selama tersembunyi timer ditahan peramban, dan jam
/// perangkat bisa melompat (tidur, sinkron NTP).
class _PemantauSiklus with WidgetsBindingObserver {
  _PemantauSiklus(this._saatKembali);

  final void Function() _saatKembali;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _saatKembali();
  }
}

/// Menyimpan [JamServer] dan menyelaraskannya sekali saat pertama dibaca, lalu tiap [jedaSelarasJam]. Penyelarasan yang
/// gagal diulang dengan [jedaUlangSelarasJam] sampai berhasil, dan diulang juga saat tab kembali aktif. Satu
/// penyelarasan berjalan pada satu waktu. Timer dibatalkan saat provider dibuang.
///
/// State-nya satu objek [JamServer] yang berubah di tempat, jadi `ref.read(jamServerProvider).sekarang()` selalu terkini.
/// Setelah tiap penyelarasan berhasil pendengar diberi tahu (`ref.notifyListeners`): pembaca yang memakai `ref.watch`
/// membangun ulang dengan selisih yang baru, bukan membeku di jam perangkat yang belum selaras.
class JamServerNotifier extends Notifier<JamServer> {
  Timer? _timer;
  Future<void>? _sedangJalan;
  int _gagalBerturut = 0;

  @override
  JamServer build() {
    final jam = JamServer(ref.read(jamPerangkatProvider));
    ref.onDispose(() => _timer?.cancel());
    _pantauSiklus();
    unawaited(_selaraskan(jam));
    return jam;
  }

  void _pantauSiklus() {
    try {
      final pemantau = _PemantauSiklus(() => unawaited(selaraskanSekarang()));
      WidgetsBinding.instance.addObserver(pemantau);
      ref.onDispose(() => WidgetsBinding.instance.removeObserver(pemantau));
    } catch (_) {
      // Tanpa binding Flutter (uji unit murni) tidak ada siklus hidup yang perlu dipantau.
    }
  }

  Future<void> _selaraskan(JamServer jam) => _sedangJalan ??= _kerjakan(jam).whenComplete(() => _sedangJalan = null);

  Future<void> _kerjakan(JamServer jam) async {
    var berhasil = false;
    try {
      await jam.selaraskan(() => ref.read(fungsiBimbelProvider).waktuServer());
      berhasil = true;
      _gagalBerturut = 0;
    } catch (e) {
      // Pertahankan selisih lama dan coba lagi menurut [jedaUlangSelarasJam].
      _gagalBerturut = GalatBimbel.dari(e).kode == 'unauthenticated' ? 0 : _gagalBerturut + 1;
    }
    if (!ref.mounted) return;
    if (berhasil) ref.notifyListeners();
    _jadwalkan();
  }

  void _jadwalkan() {
    _timer?.cancel();
    final jeda = _gagalBerturut == 0 ? jedaSelarasJam : jedaUlangSelarasJam[math.min(_gagalBerturut, jedaUlangSelarasJam.length) - 1];
    _timer = Timer(jeda, () => unawaited(_selaraskan(state)));
  }

  /// Selaraskan sekarang juga (mis. setelah koneksi pulih atau tab kembali aktif). Tidak melempar. Dipanggil saat
  /// penyelarasan sedang berjalan: menunggu yang itu, tidak mengirim permintaan kedua.
  Future<void> selaraskanSekarang() => _selaraskan(state);

  /// Ukur ulang karena sesuatu baru saja berubah: ada akun yang masuk, atau jam perangkat meloncat. Penyelarasan yang sedang
  /// berjalan mungkin berangkat sebelum perubahan itu, jadi hasilnya tidak berlaku: ditunggu, lalu diulang. Tidak melempar.
  Future<void> selaraskanUlang() async {
    await _sedangJalan;
    if (ref.mounted) await _selaraskan(state);
  }

  /// Panggil [panggil], lalu bila jawabannya memuat jam server ([jamServerMs] > 0) pakai itu menyelaraskan jam dengan
  /// cara yang sama seperti `waktuServer`. Berguna untuk callable yang jawabannya sudah membawa jam server (mis. `kodeAbsen`):
  /// kalibrasi tanpa panggilan tambahan. Galat dari [panggil] diteruskan dan selisih lama dipertahankan.
  Future<T> ukurDari<T>(Future<T> Function() panggil, int Function(T hasil) jamServerMs) async {
    final jam = state;
    final t0 = jam.perangkatMs;
    final hasil = await panggil();
    final ms = jamServerMs(hasil);
    if (ms > 0 && ref.mounted) {
      jam.terapkanUkuran(serverMs: ms, t0Ms: t0, t1Ms: jam.perangkatMs);
      ref.notifyListeners();
    }
    return hasil;
  }
}

final jamServerProvider = NotifierProvider<JamServerNotifier, JamServer>(JamServerNotifier.new);

/// Detak tiap detik berbasis jam server, untuk hitung mundur. Langsung mengeluarkan nilai pertama.
final detakDetikProvider = StreamProvider<DateTime>((ref) async* {
  final jam = ref.read(jamServerProvider);
  yield jam.sekarang();
  yield* Stream.periodic(const Duration(seconds: 1), (_) => jam.sekarang());
}, retry: (_, _) => null);
