import 'dart:async';
import 'dart:typed_data';

import 'package:portal/data/model.dart';
import 'package:portal/layanan/repo.dart';

// Repo tryout palsu bersama untuk tes halaman admin tryout (editor tryout, editor soal, daftar, hasil). Hanya metode yang
// dipakai halaman tryout yang diisi; panggilan lain gagal lewat noSuchMethod supaya tes tidak diam-diam memakai Firestore.

/// Tryout contoh: satu subtes PK, draf, dibuka Mei 2027.
Ujian ujianContoh({String id = 'u1', Map<String, int> jumlahSoal = const {'pk': 3}}) => Ujian(
  id: id,
  judul: 'Tryout Contoh',
  terbit: false,
  buka: DateTime.utc(2027, 5, 1),
  tutup: DateTime.utc(2027, 5, 2),
  subtes: const [Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200, targetSoal: 20)],
  jumlahSoal: jumlahSoal,
);

class RepoTryoutPalsu implements Repo {
  RepoTryoutPalsu(this.soal, {Ujian? ujian}) : ujian = ujian ?? ujianContoh();

  List<Soal> soal;
  Ujian? ujian;
  List<Ujian> semuaUjian = const [];
  List<Program> program = const [];

  /// Sesi peserta; null = server belum menjawab.
  List<Sesi>? sesi = const [];

  /// Akun menurut uid; yang tidak ada di sini dibaca sebagai akun yang sudah dihapus.
  Map<String, Pengguna> pengguna = const {};
  bool pesertaAda = false;

  /// Galat yang dilempar [adaPeserta], mis. saat luring (null = dijawab [pesertaAda]).
  Object? galatPeserta;

  /// Galat yang dilempar [perbaruiUjian] (null = berhasil).
  Object? galatPerbarui;

  /// Bila diisi, [perbaruiUjian] menunggu ini dulu: tulisan yang belum dijawab server.
  Future<void>? jawabanPerbarui;

  final List<Soal> disimpan = [];

  /// Galat yang dilempar [simpanSoal] sesudah percobaannya dicatat di [disimpan] (null = berhasil).
  Object? galatSoal;
  final List<Map<String, Object?>> pembaruan = [];
  final List<({String ujianId, String tipe, int ukuran})> unggahan = [];

  /// Bila diisi, [unggahGambar] menunggu ini dulu: gambar yang masih dikirim.
  Completer<void>? tahanUnggah;

  /// Galat yang dilempar [unggahGambar] (null = berhasil).
  Object? galatUnggah;
  final StreamController<Ujian?> _ujianBaru = StreamController<Ujian?>.broadcast();

  /// Kirim [u] ke pemantau tryout (mis. setelah disimpan).
  void kirimUjian(Ujian? u) {
    ujian = u;
    _ujianBaru.add(u);
  }

  @override
  Stream<List<Soal>> pantauSoal(String ujianId) => Stream.value(soal);

  @override
  Future<Soal?> ambilSoal(String ujianId, String soalId) async => soal.where((s) => s.id == soalId).firstOrNull;

  @override
  Future<String> simpanSoal(String ujianId, Soal s) async {
    disimpan.add(s);
    if (galatSoal case final g?) throw g;
    return s.id.isEmpty ? 'baru' : s.id;
  }

  @override
  Stream<Ujian?> pantauUjian(String id) async* {
    yield ujian;
    yield* _ujianBaru.stream;
  }

  @override
  Stream<List<Ujian>> pantauSemuaUjian() => Stream.value(semuaUjian);

  @override
  Future<void> perbaruiUjian(String id, Map<String, dynamic> data) async {
    if (galatPerbarui != null) throw galatPerbarui!;
    pembaruan.add(data);
    await jawabanPerbarui;
  }

  /// Daftar subtes tiap panggilan [simpanSubtes].
  final List<List<Subtes>> subtesDisimpan = [];

  @override
  Future<void> simpanSubtes(String id, List<Subtes> subtes) async => subtesDisimpan.add(subtes);

  /// Tiap panggilan [hapusSubtes]: subtes yang tersisa, dan bacaan yang ikut dihapus.
  final List<({List<String> sisa, List<String> bacaan})> subtesDihapus = [];

  @override
  Future<void> hapusSubtes(String ujianId, List<Subtes> sisa, List<String> idBacaan) async =>
      subtesDihapus.add((sisa: [for (final s in sisa) s.id], bacaan: idBacaan));

  /// Tryout yang dibuat lewat [buatUjian].
  final List<({String judul, List<Subtes> subtes, PengaturanUjian pengaturan})> dibuat = [];

  @override
  Future<String> buatUjian({
    required String judul,
    required List<Subtes> subtes,
    required DateTime buka,
    required DateTime tutup,
    required String uid,
    PengaturanUjian pengaturan = const PengaturanUjian(acakOpsi: true),
  }) async {
    dibuat.add((judul: judul, subtes: subtes, pengaturan: pengaturan));
    return 'baru';
  }

  @override
  Future<bool> adaPeserta(String ujianId) async => galatPeserta == null ? pesertaAda : throw galatPeserta!;

  @override
  Stream<Pengguna?> pantauPengguna(String uid) => Stream.value(pengguna[uid]);

  /// Bacaan tryout; null = server belum menjawab.
  List<Stimulus>? stimulus = const [];

  @override
  Stream<List<Stimulus>> pantauStimulus(String ujianId) =>
      Stream.fromFuture(stimulus == null ? Completer<List<Stimulus>>().future : Future.value(stimulus));

  /// Bacaan yang disimpan lewat [simpanStimulus].
  final List<Stimulus> stimulusTersimpan = [];

  /// Galat yang dilempar [simpanStimulus] (null = berhasil).
  Object? galatStimulus;
  int percobaanStimulus = 0;

  @override
  Future<String> simpanStimulus(String ujianId, Stimulus s) async {
    percobaanStimulus++;
    if (galatStimulus case final g?) throw g;
    stimulusTersimpan.add(s);
    return s.id.isEmpty ? 'baru' : s.id;
  }

  @override
  Stream<List<Program>> pantauSemuaProgram() => Stream.value(program);

  @override
  Stream<List<Sesi>> pantauSesiUjian(String ujianId) => Stream.fromFuture(sesi == null ? Completer<List<Sesi>>().future : Future.value(sesi));

  @override
  Future<String> unggahGambar(String ujianId, Uint8List data, String tipe) async {
    unggahan.add((ujianId: ujianId, tipe: tipe, ukuran: data.length));
    final alamat = 'https://kertaskosong.id/soal/$ujianId/gambar-${unggahan.length}.png';
    await tahanUnggah?.future;
    if (galatUnggah case final g?) throw g;
    return alamat;
  }

  Future<void> tutup() => _ujianBaru.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
