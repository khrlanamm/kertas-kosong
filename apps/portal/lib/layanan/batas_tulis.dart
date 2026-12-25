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
}

/// Banyaknya tulisan yang lewat [batasTulis] dan belum dijawab server.
final ValueNotifier<int> tulisanTertunda = ValueNotifier<int>(0);

// Sinkron: tiap hasil diterima tepat sesudah [tulisanTertunda] turun, jadi pendengarnya tahu apakah masih ada yang ditunggu walau
// beberapa jawaban datang bersamaan.
final StreamController<bool> _hasilTertunda = StreamController<bool>.broadcast(sync: true);

/// Satu nilai untuk tiap tulisan tertunda yang akhirnya dijawab server: true bila tersimpan, false bila ditolak.
Stream<bool> get hasilTulisTertunda => _hasilTertunda.stream;

/// Naik setiap kali akunnya keluar ([lupakanTertunda]).
int _babak = 0;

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
      if (babak == _babak) {
        tulisanTertunda.value++;
        unawaited(
          tulisan.then((_) => true, onError: (Object _) => false).then((tersimpan) {
            if (babak != _babak) return;
            tulisanTertunda.value--;
            _hasilTertunda.add(tersimpan);
          }),
        );
      }
      throw GalatTertunda(tulisan);
    },
  );
}

/// Jalankan [kerja]. Bila tulisannya tertunda, panggil [tertunda] sekali lalu tetap menunggu sampai server menjawab, supaya
/// formulirnya terkunci sampai jelas tersimpan atau ditolak. Galat server diteruskan apa adanya.
Future<Object?> tungguTulis(Future<Object?> Function() kerja, {required void Function() tertunda}) async {
  try {
    return await kerja();
  } on GalatTertunda catch (e) {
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
