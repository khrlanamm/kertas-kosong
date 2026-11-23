import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;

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

  /// Ukur selisih dengan [ambilSekarangMs] (jam server dalam milidetik). Putaran jaringan diukur dan dianggap simetris: jam
  /// server dibaca di titik tengah antara t0 (sebelum kirim) dan t1 (setelah terima), jadi
  /// `selisih = server - (t0 + t1) / 2`. Galat dari [ambilSekarangMs] diteruskan dan selisih lama dipertahankan.
  Future<void> selaraskan(Future<int> Function() ambilSekarangMs) async {
    final t0 = _jam().millisecondsSinceEpoch;
    final server = await ambilSekarangMs();
    final t1 = _jam().millisecondsSinceEpoch;
    _selisih = Duration(milliseconds: (server - (t0 + t1) / 2).round());
    _selaras = true;
  }
}

/// Seberapa sering jam diselaraskan ulang.
const Duration jedaSelarasJam = Duration(minutes: 10);

/// Jam perangkat; diganti di tes.
final jamPerangkatProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Menyimpan [JamServer] dan menyelaraskannya sekali saat pertama dibaca, lalu tiap [jedaSelarasJam]. Galat jaringan
/// menjaga selisih lama (dicoba lagi pada putaran berikut). Timer dibatalkan saat provider dibuang.
///
/// State-nya satu objek [JamServer] yang berubah di tempat; pembaca memanggil `sekarang()` pada saat dipakai, jadi tidak perlu
/// membangun ulang saat selisih berubah. `ref.read(jamServerProvider).sekarang()` selalu terkini.
class JamServerNotifier extends Notifier<JamServer> {
  Timer? _timer;

  @override
  JamServer build() {
    final jam = JamServer(ref.read(jamPerangkatProvider));
    ref.onDispose(() => _timer?.cancel());
    _timer = Timer.periodic(jedaSelarasJam, (_) => _selaraskan(jam));
    _selaraskan(jam);
    return jam;
  }

  Future<void> _selaraskan(JamServer jam) async {
    try {
      await jam.selaraskan(() => ref.read(fungsiBimbelProvider).waktuServer());
    } catch (_) {
      // Jaringan putus atau server menolak: pertahankan selisih lama, coba lagi pada putaran berikutnya.
    }
  }

  /// Selaraskan sekarang juga (mis. setelah koneksi pulih). Tidak melempar.
  Future<void> selaraskanSekarang() => _selaraskan(state);
}

final jamServerProvider = NotifierProvider<JamServerNotifier, JamServer>(JamServerNotifier.new);

/// Detak tiap detik berbasis jam server, untuk hitung mundur. Langsung mengeluarkan nilai pertama.
final detakDetikProvider = StreamProvider<DateTime>((ref) async* {
  final jam = ref.read(jamServerProvider);
  yield jam.sekarang();
  yield* Stream.periodic(const Duration(seconds: 1), (_) => jam.sekarang());
}, retry: (_, _) => null);
