import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/halaman/bimbel/fasilitator/penyedia_fasilitator.dart';
import 'package:portal/layanan/bimbel/tulis_pertemuan.dart';
import 'package:portal/util/bimbel/layar_nyala.dart' show layarNyalaProvider;

import '../fasilitator/bantu_fasilitator.dart';
import 'fake_repo_bimbel.dart';
import 'fixture_bimbel.dart';

// Pembantu tes layar QR fasilitator yang lebih mirip keadaan nyata daripada LingkunganUji bawaan:
// - repo yang menutup stream sesudah galat (seperti listener Firestore, yang tidak menyala lagi sampai dibuka ulang), sehingga
//   "Coba lagi" yang tidak membuka ulang sumbernya tidak bisa lolos begitu saja;
// - notifier jam server asli dengan jam perangkat yang meleset, supaya kalibrasi jam dari jawaban kodeAbsen ikut teruji.
// Berkas ini milik tes layar QR; LingkunganUji dan fake bersama tidak diubah.

/// Stream yang berakhir sesudah galat pertama, seperti `snapshots()` Firestore: galat diteruskan lalu stream ditutup dan
/// langganan ke [asal] dilepas. Memakai StreamController biasa (bukan `async*`) supaya pengirimannya mengikuti `pump` seperti
/// stream fake lain.
Stream<T> putusSetelahGalat<T>(Stream<T> asal) {
  late final StreamController<T> pengendali;
  StreamSubscription<T>? langganan;
  pengendali = StreamController<T>(
    onListen: () {
      langganan = asal.listen(
        pengendali.add,
        onError: (Object galat, StackTrace jejak) {
          pengendali.addError(galat, jejak);
          unawaited(langganan?.cancel());
          unawaited(pengendali.close());
        },
        onDone: () => unawaited(pengendali.close()),
      );
    },
    onCancel: () => langganan?.cancel(),
  );
  return pengendali.stream;
}

/// [FakeRepoBimbel] yang meniru perilaku Firestore sesudah galat pada sumber yang dipakai layar QR: stream yang sudah galat
/// tidak pernah mengeluarkan nilai lagi. Hanya langganan baru (hasil `ref.invalidate`) yang membaca nilai terbaru.
class RepoMeniruFirestore extends FakeRepoBimbel {
  @override
  Stream<Keanggotaan?> pantauKeanggotaan(String uid) => putusSetelahGalat(super.pantauKeanggotaan(uid));

  @override
  Stream<ProgramBimbel?> pantauProgram(String pid) => putusSetelahGalat(super.pantauProgram(pid));

  @override
  Stream<List<Slot>> pantauSlot(String pid) => putusSetelahGalat(super.pantauSlot(pid));

  @override
  Stream<List<Pertemuan>> pantauPertemuan(String pid) => putusSetelahGalat(super.pantauPertemuan(pid));

  @override
  Stream<List<Absen>> pantauAbsenPertemuan(String pid, String pertemuanId) => putusSetelahGalat(super.pantauAbsenPertemuan(pid, pertemuanId));

  @override
  Stream<List<Abstrak>> pantauAbstrakPertemuan(String pid, String pertemuanId) => putusSetelahGalat(super.pantauAbstrakPertemuan(pid, pertemuanId));
}

/// [LingkunganUji] dengan [RepoMeniruFirestore], dan bila [jamAsli] true memakai `JamServerNotifier` asli (bukan
/// `JamServerTetap`) dengan jam perangkat = jam server tes + [selisihPerangkat]. Detak per detik tetap digerakkan tes
/// lewat [maju], dan membaca jam server asli seperti `detakDetikProvider` sungguhan. `waktuServer` diprogram lewat [fungsi].
class LingkunganQrKhusus extends LingkunganUji {
  LingkunganQrKhusus({super.sekarang, this.jamAsli = false, this.selisihPerangkat = Duration.zero});

  final bool jamAsli;

  /// Jam perangkat dikurangi jam server tes; positif berarti perangkat di depan. Diubah di tengah tes: jam perangkatnya meloncat.
  Duration selisihPerangkat;

  final RepoMeniruFirestore _repoTiruan = RepoMeniruFirestore();

  @override
  RepoMeniruFirestore get repo => _repoTiruan;

  final StreamController<DateTime> _detakJamAsli = StreamController<DateTime>.broadcast();

  @override
  List<Override> overrides({required String uid, bool admin = false}) {
    if (!jamAsli) return super.overrides(uid: uid, admin: admin);
    return [
      ...overrideBimbel(repo: repo, fungsi: fungsi, uid: uid),
      penggunaPalsu(uid, admin: admin),
      jamPerangkatProvider.overrideWithValue(() => jam.sekarang.add(selisihPerangkat)),
      detakDetikProvider.overrideWith((ref) async* {
        final j = ref.read(jamServerProvider);
        yield j.sekarang();
        yield* _detakJamAsli.stream.map((_) => j.sekarang());
      }),
      penulisPertemuanProvider.overrideWithValue(penulis),
      layarNyalaProvider.overrideWithValue(layar),
      asalAplikasiProvider.overrideWithValue(asalUji),
    ];
  }

  @override
  Future<void> maju(WidgetTester tester, Duration d) async {
    if (!jamAsli) return super.maju(tester, d);
    jam.sekarang = jam.sekarang.add(d);
    _detakJamAsli.add(jam.sekarang);
    await tester.pump();
    await tester.pump();
  }

  @override
  Future<void> pasang(
    WidgetTester tester, {
    String lokasi = '/pertemuan/$idProgramContoh/A_pu_1/qr',
    String uid = uidFasilitatorContoh,
    bool admin = false,
    double lebar = 390,
    double tinggi = 844,
    double skala = 1.0,
    bool tunggu = true,
  }) {
    addTearDown(_detakJamAsli.close);
    return super.pasang(tester, lokasi: lokasi, uid: uid, admin: admin, lebar: lebar, tinggi: tinggi, skala: skala, tunggu: tunggu);
  }
}
