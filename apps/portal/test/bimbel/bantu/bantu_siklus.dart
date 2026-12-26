import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/data/model.dart' show Pengguna, Program, Sesi, Soal, Stimulus, Ujian;
import 'package:portal/data/olahan_skor.dart' show OlahanSkor;
import 'package:portal/data/providers.dart' show authProvider;
import 'package:portal/layanan/bimbel/repo_bimbel.dart' show PembacaPendaftarDitolak;
import 'package:portal/layanan/repo.dart' show Repo;

import 'fake_fungsi_bimbel.dart';
import 'fake_repo_bimbel.dart';
import 'fixture_bimbel.dart' show UserPalsu;

// Pembantu tes siklus hidup provider (pembantu BARU; fake_repo_bimbel.dart tidak diubah). `FakeRepoBimbel` memakai aliran yang
// tidak pernah putus saat akun berganti, jadi galat izin yang menjadi sumber temuan 0 tidak pernah muncul di tes lama. Di sini
// aliran repo dibungkus penjaga yang meniru Firestore dengan rules `portalSah()`:
//   - pendengar yang dibuka tanpa akun langsung ditolak (`permission-denied`) dan berakhir selamanya;
//   - pendengar yang sedang hidup berakhir dengan `permission-denied` saat akun keluar;
//   - pendengar yang berakhir TIDAK pulih sendiri saat akun masuk lagi: hanya pendengar baru yang membaca data.

FirebaseException izinDitolakRules() =>
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied', message: 'Missing or insufficient permissions.');

/// Pencatat dan pemutus pendengar yang menirukan rules.
class PenjagaPendengar {
  /// Ada akun yang masuk (rules mengizinkan pembacaan).
  bool akunMasuk = false;

  /// Nama setiap pendengar yang pernah dibuka (satu entri per langganan), berurutan.
  final List<String> dibuka = [];

  final List<void Function()> _putus = [];

  /// Jumlah pendengar yang sedang hidup.
  int get aktif => _putus.length;

  /// Bungkus aliran [sumber] (dibuat saat langganan pertama) menurut rules.
  Stream<T> jaga<T>(String nama, Stream<T> Function() sumber) {
    late final StreamController<T> pengendali;
    StreamSubscription<T>? langganan;
    void Function()? putus;
    pengendali = StreamController<T>(
      onListen: () {
        dibuka.add(nama);
        if (!akunMasuk) {
          pengendali.addError(izinDitolakRules());
          pengendali.close();
          return;
        }
        langganan = sumber().listen(pengendali.add, onError: pengendali.addError);
        putus = () {
          langganan?.cancel();
          pengendali.addError(izinDitolakRules());
          pengendali.close();
        };
        _putus.add(putus!);
      },
      onCancel: () {
        langganan?.cancel();
        if (putus != null) _putus.remove(putus);
      },
    );
    return pengendali.stream;
  }

  /// Akun keluar: semua pendengar yang hidup berakhir dengan `permission-denied`.
  void keluar() {
    akunMasuk = false;
    for (final p in [..._putus]) {
      p();
    }
    _putus.clear();
  }
}

/// `FakeRepoBimbel` yang aliran bacanya dijaga [penjaga]. Hanya aliran yang dipakai provider data per-akun yang dibungkus.
class RepoPenjagaAkun extends FakeRepoBimbel {
  RepoPenjagaAkun(this.penjaga);

  final PenjagaPendengar penjaga;

  @override
  Stream<Keanggotaan?> pantauKeanggotaan(String uid) => penjaga.jaga('keanggotaan:$uid', () => super.pantauKeanggotaan(uid));

  @override
  Stream<List<ProgramBimbel>> pantauProgramTerbit() => penjaga.jaga('programTerbit', super.pantauProgramTerbit);

  @override
  Stream<List<ProgramBimbel>> pantauProgramAdmin() => penjaga.jaga('programAdmin', super.pantauProgramAdmin);

  @override
  Stream<ProgramBimbel?> pantauProgram(String pid) => penjaga.jaga('program:$pid', () => super.pantauProgram(pid));

  @override
  Stream<List<PendaftarProgram>> pantauPendaftarProgram(String pid) => penjaga.jaga('pendaftar:$pid', () => super.pantauPendaftarProgram(pid));

  @override
  Stream<List<Slot>> pantauSlot(String pid) => penjaga.jaga('slot:$pid', () => super.pantauSlot(pid));

  @override
  Stream<List<Pertemuan>> pantauPertemuan(String pid) => penjaga.jaga('pertemuan:$pid', () => super.pantauPertemuan(pid));

  @override
  Stream<List<Meet>> pantauMeet(String pid) => penjaga.jaga('meet:$pid', () => super.pantauMeet(pid));

  @override
  Stream<List<SoalBank>> pantauBankSoalSemua() => penjaga.jaga('bankSemua', super.pantauBankSoalSemua);

  @override
  Stream<List<SoalBank>> pantauBankSoalStatus(StatusBank status) =>
      penjaga.jaga('bankStatus:${status.nilai}', () => super.pantauBankSoalStatus(status));

  @override
  Stream<List<SoalBank>> pantauBankSoalMapelStatus(String mapel, StatusBank status) =>
      penjaga.jaga('bankMapelStatus:$mapel:${status.nilai}', () => super.pantauBankSoalMapelStatus(mapel, status));
}

/// Repo portal CBT yang alirannya dijaga [penjaga]: hanya aliran yang dibuka dari layar admin dan siswa. Isinya kosong, karena yang
/// diuji adalah pendengarnya.
class RepoCbtDijaga implements Repo {
  RepoCbtDijaga(this.penjaga);

  final PenjagaPendengar penjaga;

  /// Seperti pendengar Firestore: satu jawaban, lalu tetap terbuka.
  Stream<T> _buka<T>(String nama, T isi) => penjaga.jaga(nama, () async* {
    yield isi;
    yield* StreamController<T>().stream;
  });

  @override
  Stream<List<Ujian>> pantauSemuaUjian() => _buka('semuaUjian', const []);

  @override
  Stream<Ujian?> pantauUjian(String id) => _buka('ujian:$id', null);

  @override
  Stream<List<Soal>> pantauSoal(String ujianId) => _buka('soal:$ujianId', const []);

  @override
  Stream<List<Stimulus>> pantauStimulus(String ujianId) => _buka('stimulus:$ujianId', const []);

  @override
  Stream<List<Sesi>> pantauSesiUjian(String ujianId) => _buka('sesi:$ujianId', const []);

  @override
  Stream<OlahanSkor?> pantauOlahanSkor(String ujianId) => _buka('olahan:$ujianId', null);

  @override
  Stream<List<Program>> pantauSemuaProgram() => _buka('semuaProgram', const []);

  @override
  Stream<List<Pengguna>> pantauSemuaPengguna() => _buka('semuaPengguna', const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pembaca pendaftar ditolak palsu yang dijaga [penjaga]. Datanya diisi lewat [isi].
class PembacaDitolakPalsu implements PembacaPendaftarDitolak {
  PembacaDitolakPalsu(this.penjaga);

  final PenjagaPendengar penjaga;
  final FakeRepoBimbel _sumber = FakeRepoBimbel();

  /// Isi daftar ditolak program [pid] dan siarkan ke pendengar.
  void isi(String pid, List<PendaftarProgram> daftar) => _sumber.isiPendaftarProgram(pid, daftar);

  /// Buat pembacaan [pid] gagal dengan [galat].
  void gagal(String pid, Object galat) => _sumber.gagal(KunciRepo.pendaftarProgram(pid), galat);

  /// Tutup semua siaran; panggil di `addTearDown`.
  void tutup() => _sumber.tutup();

  @override
  Stream<List<PendaftarProgram>> pantau(String pid) => penjaga.jaga('ditolak:$pid', () => _sumber.pantauPendaftarProgram(pid));
}

/// Dunia satu tes: akun yang bisa masuk dan keluar, repo penjaga, dan pembaca ditolak penjaga.
class DuniaAkun {
  DuniaAkun() {
    repo = RepoPenjagaAkun(penjaga);
    ditolak = PembacaDitolakPalsu(penjaga);
  }

  final PenjagaPendengar penjaga = PenjagaPendengar();
  late final RepoPenjagaAkun repo;
  late final PembacaDitolakPalsu ditolak;
  final FakeFungsiBimbel fungsi = FakeFungsiBimbel();
  final StreamController<User?> _auth = StreamController<User?>.broadcast();
  User? _akun;

  List<Override> get overrides => [
    repoBimbelProvider.overrideWithValue(repo),
    pembacaPendaftarDitolakProvider.overrideWithValue(ditolak),
    fungsiBimbelProvider.overrideWithValue(fungsi),
    authProvider.overrideWith((ref) async* {
      yield _akun;
      yield* _auth.stream;
    }),
  ];

  /// Masuk sebagai [uid]: rules mulai mengizinkan, lalu aliran login mengeluarkan akunnya.
  void masuk(String uid) {
    penjaga.akunMasuk = true;
    _akun = UserPalsu(uid);
    _auth.add(_akun);
  }

  /// Keluar. Secara bawaan Firestore mematikan pendengar lebih dulu, lalu aliran login mengeluarkan null; [authDulu] true
  /// membalik urutannya (aliran login null lebih dulu, pendengar mati sesudahnya).
  void keluar({bool authDulu = false}) {
    _akun = null;
    if (authDulu) {
      _auth.add(null);
      penjaga.keluar();
    } else {
      penjaga.keluar();
      _auth.add(null);
    }
  }

  /// Tutup semua siaran; panggil di `addTearDown`.
  Future<void> tutup() async {
    repo.tutup();
    ditolak.tutup();
    await _auth.close();
  }
}
