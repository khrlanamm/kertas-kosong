import 'dart:async';

import 'package:flutter/foundation.dart';

import 'bimbel/galat_bimbel.dart';

/// Berapa lama layar menunggu satu tulisan Firestore.
const Duration batasTulis = Duration(seconds: 12);

/// Tulisan sudah diantre, tetapi server belum menjawab dalam [batasTulis]. Yang dilempar [batasiTulis] adalah [GalatTertunda] dengan
/// kode dan pesan ini.
const GalatBimbel galatTulisTertunda = GalatBimbel(
  kode: 'tertunda',
  pesan: 'Koneksi terputus. Perubahan ini terkirim sendiri setelah tersambung lagi. Jangan simpan ulang dan jangan tutup tab ini.',
);

/// [galatTulisTertunda] beserta tulisannya: [selesai] berakhir saat server akhirnya menjawab, dengan galat server apa adanya bila
/// ditolak. Lihat [tungguTulis].
class GalatTertunda extends GalatBimbel {
  GalatTertunda(this.selesai) : super(kode: galatTulisTertunda.kode, pesan: galatTulisTertunda.pesan) {
    // Tidak semua pemakai menunggu jawabannya; penolakan yang tidak ditunggu bukan galat aplikasi.
    selesai.ignore();
  }

  final Future<Object?> selesai;

  /// Diisi [tungguTulis]: true selama layar yang menunggu [selesai] masih tampil dan mengabarkan hasilnya sendiri.
  bool Function()? _disampaikan;
}

/// Banyaknya tulisan yang lewat [batasTulis] dan belum dijawab server.
final ValueNotifier<int> tulisanTertunda = ValueNotifier<int>(0);

/// Jawaban server untuk tulisan yang tertunda. [jawabanDitolak]: jawaban tryout yang ditolak ([titipTulisan]), yang tidak bisa disimpan
/// ulang. [disampaikan]: hasilnya sudah dikabarkan layarnya sendiri, atau tidak perlu dikabarkan.
enum HasilTertunda { tersimpan, ditolak, jawabanDitolak, disampaikan }

// Sinkron: tiap hasil diterima tepat sesudah [tulisanTertunda] turun, jadi pendengarnya tahu apakah masih ada yang ditunggu walau
// beberapa jawaban datang bersamaan.
final StreamController<HasilTertunda> _hasilTertunda = StreamController<HasilTertunda>.broadcast(sync: true);

/// Satu nilai untuk tiap tulisan tertunda yang akhirnya dijawab server.
Stream<HasilTertunda> get hasilTulisTertunda => _hasilTertunda.stream;

/// Naik setiap kali akunnya keluar ([lupakanTertunda]).
int _babak = 0;
int get babakTulis => _babak;

/// Akunnya keluar: tulisannya yang masih mengantre tidak dikirim lagi dan tidak pernah dijawab, jadi berhenti dihitung. Tanpa ini
/// akun berikutnya di tab yang sama terus ditanya soal perubahan yang bukan miliknya.
void lupakanTertunda() {
  _babak++;
  tulisanTertunda.value = 0;
}

/// Batasi lama menunggu [tulisan]. SDK web tidak pernah menggagalkan tulisan saat luring: `set()` dan `update()` menunggu
/// sampai tersambung, sehingga dialog yang mematikan tombolnya selama menyimpan terkunci tanpa jalan keluar. Tulisannya sendiri
/// tidak dibatalkan (tetap di antrean SDK), jadi pesannya melarang menyimpan ulang: itu membuat dokumen ganda. Jawaban yang datang
/// sesudahnya dikabarkan lewat [hasilTulisTertunda], karena layarnya mungkin sudah ditutup.
Future<T> batasiTulis<T>(Future<T> tulisan) {
  final babak = _babak;
  return tulisan.timeout(
    batasTulis,
    onTimeout: () {
      final galat = GalatTertunda(tulisan);
      if (babak == _babak) _hitung(tulisan, (hasil) => galat._disampaikan?.call() ?? false ? HasilTertunda.disampaikan : hasil);
      throw galat;
    },
  );
}

/// Hitung [tulisan] di [tulisanTertunda] sampai server menjawab, lalu kabarkan hasilnya lewat [kabar].
void _hitung(Future<Object?> tulisan, HasilTertunda Function(HasilTertunda hasil) kabar) {
  final babak = _babak;
  tulisanTertunda.value++;
  unawaited(
    tulisan.then((_) => HasilTertunda.tersimpan, onError: (Object _) => HasilTertunda.ditolak).then((hasil) {
      if (babak != _babak) return;
      tulisanTertunda.value--;
      _hasilTertunda.add(kabar(hasil));
    }),
  );
}

/// Titipkan [tulisan] jawaban tryout yang masih di jalan saat subtesnya ditinggalkan: dihitung di [tulisanTertunda], jadi tab, **Muat
/// ulang**, dan **Keluar** menunggunya seperti tulisan yang tertunda. Hanya penolakannya yang dikabarkan; tulisan ini biasanya sampai
/// saat itu juga.
/// [babak]: [babakTulis] saat tulisannya dikirim. Yang dikirim sebelum akunnya keluar tidak dihitung.
void titipTulisan(Future<Object?> tulisan, {required int babak}) {
  if (babak == _babak) _hitung(tulisan, (hasil) => hasil == HasilTertunda.ditolak ? HasilTertunda.jawabanDitolak : HasilTertunda.disampaikan);
}

/// Tunggu sampai semua [tulisanTertunda] dijawab server, paling lama [batas]; tanpa batas bila kosong.
Future<void> tungguTertunda([Duration? batas]) async {
  if (tulisanTertunda.value == 0) return;
  final selesai = Completer<void>();
  void periksa() {
    if (tulisanTertunda.value == 0 && !selesai.isCompleted) selesai.complete();
  }

  tulisanTertunda.addListener(periksa);
  try {
    await (batas == null ? selesai.future : selesai.future.timeout(batas, onTimeout: () {}));
  } finally {
    tulisanTertunda.removeListener(periksa);
  }
}

/// Jalankan [kerja]. Bila tulisannya tertunda, panggil [tertunda] sekali lalu tetap menunggu sampai server menjawab, supaya
/// formulirnya terkunci sampai jelas tersimpan atau ditolak. Galat server diteruskan apa adanya, jadi tampilkan lewat
/// [GalatBimbel.dari].
///
/// [disampaikan]: formulirnya masih tampil saat server menjawab, jadi ia mengabarkan hasilnya sendiri. Tanpa ini `PenjagaTulis`
/// mengabarkan hasil yang sama, dan kedua pesannya saling mengganti.
Future<Object?> tungguTulis(Future<Object?> Function() kerja, {required void Function() tertunda, bool Function()? disampaikan}) async {
  try {
    return await kerja();
  } on GalatTertunda catch (e) {
    e._disampaikan = disampaikan;
    tertunda();
    return await e.selesai;
  }
}

/// Pesan untuk simpanan yang tidak selesai: "[gagal]: sebabnya". [GalatTertunda] belum gagal, jadi pesannya tampil tanpa [gagal]:
/// orang yang membaca "Gagal menyimpan" mengulang simpanan yang sebenarnya akan terkirim sendiri.
String pesanGagal(String gagal, Object e) {
  final pesan = GalatBimbel.dari(e).pesan;
  return e is GalatTertunda ? pesan : '$gagal: $pesan';
}
