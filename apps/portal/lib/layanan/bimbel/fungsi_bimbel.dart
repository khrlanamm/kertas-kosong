import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';

import '../../data/bimbel/dasar.dart';
import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_kabar.dart' show FormulirKabar, JenisKabar, PertanyaanKabar, SasaranKabar, StatusKabar;
import '../../data/bimbel/model_presensi.dart' show HasilAbsen, KodeAbsen, StatusAbsen, StatusAbstrak, SumberKampanye;
import '../../data/bimbel/model_program.dart' show PeranProgram;
import '../../data/bimbel/model_sertifikat.dart' show IsiSertifikat;
import '../../data/model.dart' show JenisProgram, StatusPendaftar;
import '../../util/bimbel/gambar.dart' show FotoSiap;
import '../panggilan_lambat.dart';
import 'galat_bimbel.dart';
import 'hasil_fungsi.dart';

/// Memanggil satu callable dan mengembalikan `data` jawabannya sebagai peta. [batas] = batas waktu panggilan.
/// Dipisahkan dari Firebase supaya [FungsiBimbel] bisa diuji tanpa jaringan.
typedef PemanggilFungsi = Future<Map<String, Object?>> Function(String nama, Map<String, Object?> data, {Duration? batas});

/// Batas waktu klien per callable (kontrak bagian 8.0): sama dengan batas server atau lebih pendek.
abstract final class BatasWaktu {
  static const Duration absen = Duration(seconds: 20);
  static const Duration kodeAbsen = Duration(seconds: 15);
  static const Duration waktuServer = Duration(seconds: 10);
  static const Duration hapusProgram = Duration(seconds: 540);
  static const Duration kelolaProgram = Duration(seconds: 300);
  static const Duration kelolaPendaftar = Duration(seconds: 300);

  /// Aksi `kelolaProgram` dan `kelolaPendaftar` yang pekerjaannya singkat dan aman diulang. Bila jawabannya hilang di jalan, admin
  /// bisa mencoba lagi sesudah semenit, tidak menunggu batas server lima menit.
  static const Duration kelolaSingkat = Duration(seconds: 60);

  /// Keputusan pendaftar paling banyak sekali kirim yang masih memakai [kelolaSingkat].
  static const int putuskanSingkatMaks = 10;

  static const Duration kelolaPresensi = Duration(seconds: 60);
  static const Duration hitungUlangSkor = Duration(seconds: 120);
  static const Duration kelolaAbstrak = Duration(seconds: 60);
  static const Duration kelolaBankSoal = Duration(seconds: 120);
  static const Duration daftarProgram = Duration(seconds: 120);
  static const Duration batalDaftarProgram = Duration(seconds: 60);
  static const Duration keluarProgram = Duration(seconds: 120);
  static const Duration ambilFoto = Duration(seconds: 60);
  static const Duration laporFoto = Duration(seconds: 20);
  static const Duration kelolaKabar = Duration(seconds: 120);
}

/// Satu keputusan untuk `kelolaPendaftar.putuskan`.
class KeputusanPendaftar {
  const KeputusanPendaftar({required this.uid, required this.status, this.kelas, this.kosongkanKelas = false, this.dariStatus});

  /// Terima peserta ke [kelas] (null bila belum dibagi).
  const KeputusanPendaftar.terima(this.uid, {this.kelas, this.dariStatus}) : status = StatusPendaftar.diterima, kosongkanKelas = false;

  const KeputusanPendaftar.tolak(this.uid, {this.dariStatus}) : status = StatusPendaftar.ditolak, kelas = null, kosongkanKelas = false;

  /// Kembalikan ke menunggu; [kelas] ikut dikosongkan.
  const KeputusanPendaftar.menunggu(this.uid, {this.dariStatus}) : status = StatusPendaftar.menunggu, kelas = null, kosongkanKelas = true;

  final String uid;
  final StatusPendaftar status;
  final String? kelas;

  /// Kirim `kelas: null` secara eksplisit (mengosongkan kelas). Tanpa ini dan tanpa [kelas], kunci `kelas` tidak dikirim.
  final bool kosongkanKelas;

  /// Status yang tampil di layar admin saat ia memutuskan (A-212). Bila admin lain sudah mengubahnya menjadi status yang bukan
  /// [status], server menolak keputusan untuk orang ini saja. Null = tidak diperiksa.
  final StatusPendaftar? dariStatus;

  Map<String, Object?> keMap() => {
    'uid': uid,
    'status': status.name,
    if (kelas != null || kosongkanKelas) 'kelas': kelas,
    if (dariStatus case final s?) 'dasar': {'status': s.name},
  };
}

/// Jam mulai dan selesai satu pertemuan. Null keduanya = jadwalnya kosong.
typedef WaktuJadwal = ({DateTime? mulai, DateTime? selesai});

/// Satu pertemuan pada `kelolaProgram.aturJadwal`. Hanya yang diisi yang dikirim.
class ItemJadwal {
  const ItemJadwal({required this.id, this.waktu, this.judul, this.dasar});

  final String id;

  /// Null = jam tidak diubah.
  final WaktuJadwal? waktu;

  /// Null = judul tidak diubah.
  final String? judul;

  /// Nilai lama kolom yang dikirim, seperti yang dilihat admin saat mulai mengubahnya. Server menolak bila orang lain sudah
  /// mengubahnya sejak itu (A-207).
  final ({WaktuJadwal? waktu, String? judul})? dasar;

  static Map<String, Object?> _kolom(WaktuJadwal? waktu, String? judul) => {
    if (waktu != null) ...{'mulaiMs': keMs(waktu.mulai), 'selesaiMs': keMs(waktu.selesai)},
    'judul': ?judul,
  };

  Map<String, Object?> keMap() => {'id': id, ..._kolom(waktu, judul), if (dasar case final d?) 'dasar': _kolom(d.waktu, d.judul)};
}

/// Satu penerima pada `kelolaPresensi.hadiahAtur`. [poin] MUTLAK (bukan tambahan); 0 = keluarkan dari kampanye.
class ItemHadiah {
  const ItemHadiah({required this.uid, required this.poin, this.catatan = ''});

  final String uid;
  final int poin;
  final String catatan;

  Map<String, Object?> keMap() => {'uid': uid, 'poin': poin, 'catatan': catatan};
}

/// Satu slot pada `kelolaPendaftar.aturSlot`: uid tentor dan fasilitator. Daftar kosong mengosongkan peran itu; null = tidak
/// diubah.
class ItemSlot {
  const ItemSlot({required this.slotId, this.tentor, this.fasilitator, this.dasar});

  final String slotId;
  final List<String>? tentor;
  final List<String>? fasilitator;

  /// Isi lama peran yang dikirim, seperti yang dilihat admin saat mulai mengubahnya. Server menolak bila orang lain sudah
  /// mengubahnya sejak itu (A-208).
  final ({List<String>? tentor, List<String>? fasilitator})? dasar;

  static Map<String, Object?> _peran(List<String>? tentor, List<String>? fasilitator) => {'tentor': ?tentor, 'fasilitator': ?fasilitator};

  Map<String, Object?> keMap() => {
    'slotId': slotId,
    ..._peran(tentor, fasilitator),
    if (dasar case final d?) 'dasar': _peran(d.tentor, d.fasilitator),
  };
}

/// Satu nilai bonus pada `kelolaPresensi.bonus`. Nilai MUTLAK (0..bonusMaks), bukan selisih.
class BonusPeserta {
  const BonusPeserta({required this.uid, required this.bonus});

  final String uid;
  final int bonus;

  Map<String, Object?> keMap() => {'uid': uid, 'bonus': bonus};
}

/// Semua pemanggilan Cloud Functions fitur bimbel, satu metode berketik per callable atau aksi (kontrak bagian 8).
/// Nama callable dan aksi hanya dari [Kontrak]. Semua galat dibungkus [GalatBimbel]. Klien tidak pernah mengirim jam
/// (`sekarang`, `waktuMs`): jam hanya dari server.
class FungsiBimbel {
  const FungsiBimbel(this._panggil);

  /// Memakai Cloud Functions asli (`httpsCallable`).
  factory FungsiBimbel.firebase(FirebaseFunctions fungsi) => FungsiBimbel((nama, data, {batas}) async {
    final callable = fungsi.httpsCallable(nama, options: HttpsCallableOptions(timeout: batas ?? const Duration(seconds: 120)));
    final hasil = await callable.call<Object?>(data);
    return petaDari(hasil.data);
  });

  final PemanggilFungsi _panggil;

  /// [diam]: lihat [pantauPanggilan].
  Future<Map<String, Object?>> _kirim(String nama, Map<String, Object?> data, Duration batas, {bool diam = false}) async {
    try {
      return await pantauPanggilan(() => _panggil(nama, data, batas: batas), diam: diam);
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }

  Future<Map<String, Object?>> _program(String aksi, Map<String, Object?> data, {Duration batas = BatasWaktu.kelolaProgram}) =>
      _kirim(Kontrak.callableKelolaProgram, {'aksi': aksi, ...data}, batas);

  Future<Map<String, Object?>> _pendaftar(String aksi, Map<String, Object?> data, {Duration batas = BatasWaktu.kelolaPendaftar}) =>
      _kirim(Kontrak.callableKelolaPendaftar, {'aksi': aksi, ...data}, batas);

  Future<Map<String, Object?>> _presensi(String aksi, Map<String, Object?> data) =>
      _kirim(Kontrak.callableKelolaPresensi, {'aksi': aksi, ...data}, BatasWaktu.kelolaPresensi);

  Future<Map<String, Object?>> _kabar(String aksi, Map<String, Object?> data) =>
      _kirim(Kontrak.callableKelolaKabar, {'aksi': aksi, ...data}, BatasWaktu.kelolaKabar);

  static GalatBimbel _tolakArgumen(String pesan) => GalatBimbel(kode: 'invalid-argument', pesan: pesan);

  // ---------------------------------------------------------------------------------------------
  // Pendaftaran (8.1, 8.2)

  /// Daftar atau perbarui pendaftaran. Data akun dan foto diambil server dari profil, jadi yang dikirim hanya [data]
  /// (`setuju`, dan untuk staf `pilihanMapel`, `pengalaman`, `kesanggupan`), jawaban teks dan pilihan ([isian], bentuk
  /// `{qid: {teks}|{pilihan}}`), berkas baru per pertanyaan unggahan ([berkas]), dan id pertanyaan yang berkas
  /// tersimpannya dihapus ([hapusBerkas]).
  Future<StatusPendaftar> daftarProgram({
    required String programId,
    required PeranProgram peran,
    required Map<String, Object?> data,
    Map<String, Object?> isian = const {},
    Map<String, BerkasKirimKabar> berkas = const {},
    List<String> hapusBerkas = const [],
  }) async {
    final d = await _kirim(Kontrak.callableDaftarProgram, {
      'programId': programId,
      'peran': peran.nilai,
      'data': data,
      if (isian.isNotEmpty) 'isian': isian,
      if (berkas.isNotEmpty) 'berkas': {for (final e in berkas.entries) e.key: e.value.keMap()},
      if (hapusBerkas.isNotEmpty) 'hapusBerkas': hapusBerkas,
    }, BatasWaktu.daftarProgram);
    return StatusPendaftar.dari(d['status']);
  }

  static Map<String, Object?> _berkas(FotoSiap f) => {'tipe': f.tipe, 'base64': base64Encode(f.bytes)};

  /// Batalkan pendaftaran sendiri. True bila server membatalkan.
  Future<bool> batalDaftarProgram(String programId) async {
    final d = await _kirim(Kontrak.callableBatalDaftarProgram, {'programId': programId}, BatasWaktu.batalDaftarProgram);
    return boolDari(d['dibatalkan']);
  }

  /// Keluar dari program (semua peran, walau sudah diterima). Idempoten.
  Future<bool> keluarProgram(String programId) async {
    final d = await _kirim(Kontrak.callableKeluarProgram, {'programId': programId}, BatasWaktu.keluarProgram);
    return boolDari(d['keluar']);
  }

  // ---------------------------------------------------------------------------------------------
  // kelolaProgram (8.3, admin)

  /// Buat (tanpa [programId]) atau ubah program. [perubahan] hanya boleh berisi kunci `Kontrak.daftarKunciPerubahanProgram`
  /// (waktu sebagai milidetik atau null). [diperbaruiMs] = `ProgramBimbel.tokenKonkurensi`. [konfirmasi] = judul, untuk `selesai`.
  Future<HasilSimpanProgram> simpanProgram({
    String? programId,
    JenisProgram? jenis,
    required Map<String, Object?> perubahan,
    int? diperbaruiMs,
    String? konfirmasi,
  }) async {
    final asing = [for (final k in perubahan.keys) if (!Kontrak.daftarKunciPerubahanProgram.contains(k)) k];
    if (asing.isNotEmpty) throw _tolakArgumen('Kolom ${asing.join(', ')} tidak bisa diubah.');
    final d = await _program(Kontrak.aksiKelolaProgramSimpan, {
      'programId': ?programId,
      if (jenis != null) 'jenis': jenis.name,
      'perubahan': perubahan,
      'diperbaruiMs': ?diperbaruiMs,
      'konfirmasi': ?konfirmasi,
    }, batas: BatasWaktu.kelolaSingkat);
    return HasilSimpanProgram.dariMap(d);
  }

  /// Salin program ke angkatan baru; mengembalikan id program baru. [salinJadwal] dan [uji] yang null tidak dikirim
  /// (server memakai bawaan: jadwal disalin, bukan program uji).
  Future<String> salinProgram({
    required String sumberId,
    required String judul,
    required String mulaiFase1Baru,
    bool? salinJadwal,
    bool? uji,
  }) async {
    final d = await _program(Kontrak.aksiKelolaProgramSalin, {
      'sumberId': sumberId,
      'judul': judul,
      'mulaiFase1Baru': mulaiFase1Baru,
      'salinJadwal': ?salinJadwal,
      'uji': ?uji,
    });
    return teksDari(d['programId']);
  }

  /// Hitungan data yang akan terhapus bersama program (hanya baca).
  Future<HasilPratinjauHapus> pratinjauHapus(String programId) async =>
      HasilPratinjauHapus.dariMap(await _program(Kontrak.aksiKelolaProgramPratinjauHapus, {'programId': programId}, batas: BatasWaktu.kelolaSingkat));

  /// Sinkronkan slot dan pertemuan dari struktur program (idempoten).
  Future<HasilBuatPertemuan> buatPertemuan(String programId) async =>
      HasilBuatPertemuan.dariMap(await _program(Kontrak.aksiKelolaProgramBuatPertemuan, {'programId': programId}));

  /// Atur jadwal banyak pertemuan sekaligus (1..100). Bentrok hanya peringatan.
  Future<HasilAturJadwal> aturJadwal(String programId, List<ItemJadwal> pertemuan) async => HasilAturJadwal.dariMap(
    await _program(Kontrak.aksiKelolaProgramAturJadwal, {
      'programId': programId,
      'pertemuan': [for (final p in pertemuan) p.keMap()],
    }, batas: BatasWaktu.kelolaSingkat),
  );

  /// Kesiapan program menurut tahap (hanya baca).
  Future<HasilKesiapan> kesiapan(String programId) async =>
      hasilKesiapanDariPeta(await _program(Kontrak.aksiKelolaProgramKesiapan, {'programId': programId}, batas: BatasWaktu.kelolaSingkat));

  /// Isi program uji dengan pendaftar palsu; mengembalikan jumlah yang dibuat.
  Future<int> isiDataUji(String programId, {int? jumlah}) async {
    final d = await _program(Kontrak.aksiKelolaProgramIsiDataUji, {'programId': programId, 'jumlah': ?jumlah});
    return intDari(d['dibuat']);
  }

  /// Kosongkan tautan rekaman satu pertemuan atau seluruh program; mengembalikan jumlah yang diturunkan.
  Future<int> turunkanRekaman(String programId, {String? pertemuanId}) async {
    final d = await _program(Kontrak.aksiKelolaProgramTurunkanRekaman, {'programId': programId, 'pertemuanId': ?pertemuanId});
    return intDari(d['diturunkan']);
  }

  /// Hapus program beserta datanya (8.4). [konfirmasi] harus sama dengan judul. Hanya id di [hapusUjianIds] yang dihapus
  /// tryout-nya; sisanya dilepas dari program.
  Future<HasilHapusProgram> hapusProgram({required String programId, required String konfirmasi, List<String>? hapusUjianIds}) async =>
      HasilHapusProgram.dariMap(
        await _kirim(
          Kontrak.callableHapusProgram,
          {'programId': programId, 'konfirmasi': konfirmasi, 'hapusUjianIds': ?hapusUjianIds},
          BatasWaktu.hapusProgram,
          diam: true,
        ),
      );

  // ---------------------------------------------------------------------------------------------
  // kelolaPendaftar (8.5, admin)

  /// Putuskan banyak pendaftar sekaligus (1..300). Tiap uid punya hasil sendiri; sebagian boleh gagal.
  Future<HasilPutuskan> putuskan(String programId, List<KeputusanPendaftar> keputusan) async => HasilPutuskan.dariMap(
    await _pendaftar(
      Kontrak.aksiKelolaPendaftarPutuskan,
      {'programId': programId, 'keputusan': [for (final k in keputusan) k.keMap()]},
      batas: keputusan.length <= BatasWaktu.putuskanSingkatMaks ? BatasWaktu.kelolaSingkat : BatasWaktu.kelolaPendaftar,
    ),
  );

  /// Bagi peserta diterima yang belum berkelas secara seimbang; mengembalikan jumlah yang dibagi.
  Future<int> bagiKelas(String programId) async {
    final d = await _pendaftar(Kontrak.aksiKelolaPendaftarBagiKelas, {'programId': programId});
    return intDari(d['dibagi']);
  }

  /// Hapus seluruh data satu orang di program (kaskade per uid).
  Future<bool> hapusPendaftar(String programId, String uid) async {
    final d = await _pendaftar(Kontrak.aksiKelolaPendaftarHapus, {'programId': programId, 'uid': uid}, batas: BatasWaktu.kelolaSingkat);
    return boolDari(d['dihapus']);
  }

  /// Tulis tim tentor dan fasilitator banyak slot (1..40, semua-atau-tidak).
  Future<HasilAturSlot> aturSlot(String programId, List<ItemSlot> slot) async => HasilAturSlot.dariMap(
    await _pendaftar(Kontrak.aksiKelolaPendaftarAturSlot, {
      'programId': programId,
      'slot': [for (final s in slot) s.keMap()],
    }, batas: BatasWaktu.kelolaSingkat),
  );

  // ---------------------------------------------------------------------------------------------
  // Presensi (8.6)

  /// Buka absen satu pertemuan (fasilitator slot atau admin). [rotasi] true memutar rahasia walau sudah terbuka.
  Future<HasilBukaAbsen> bukaAbsen(String programId, String pertemuanId, {bool? rotasi}) async => HasilBukaAbsen.dariMap(
    await _presensi(Kontrak.aksiKelolaPresensiBuka, {'programId': programId, 'pertemuanId': pertemuanId, 'rotasi': ?rotasi}),
  );

  Future<bool> tutupAbsen(String programId, String pertemuanId) async {
    final d = await _presensi(Kontrak.aksiKelolaPresensiTutup, {'programId': programId, 'pertemuanId': pertemuanId});
    return boolDari(d['ditutup']);
  }

  /// Atur bonus banyak peserta (1..100, nilai mutlak); mengembalikan jumlah yang diperbarui.
  Future<int> beriBonus(String programId, String pertemuanId, List<BonusPeserta> daftar) async {
    final d = await _presensi(Kontrak.aksiKelolaPresensiBonus, {
      'programId': programId,
      'pertemuanId': pertemuanId,
      'daftar': [for (final b in daftar) b.keMap()],
    });
    return intDari(d['diperbarui']);
  }

  /// Catat hadir secara manual untuk satu peserta.
  Future<HasilAbsen> absenManual(String programId, String pertemuanId, String uid) async =>
      HasilAbsen.dariMap(await _presensi(Kontrak.aksiKelolaPresensiManual, {'programId': programId, 'pertemuanId': pertemuanId, 'uid': uid}));

  /// Hapus catatan hadir satu peserta; true bila ada yang dihapus.
  Future<bool> hapusHadir(String programId, String pertemuanId, String uid) async {
    final d = await _presensi(Kontrak.aksiKelolaPresensiHapusHadir, {'programId': programId, 'pertemuanId': pertemuanId, 'uid': uid});
    return boolDari(d['dihapus']);
  }

  /// Cari peserta menurut awalan nama tampil ([kueri] minimal 2 karakter); paling banyak 20 hasil.
  Future<List<PesertaCari>> cariPeserta(String programId, String kueri) async {
    final d = await _presensi(Kontrak.aksiKelolaPresensiCariPeserta, {'programId': programId, 'kueri': kueri});
    return daftarDari(d['hasil'], PesertaCari.dariMap);
  }

  /// Koreksi poin oleh admin. [idKoreksi] dibuat klien sebagai kunci idempoten: kirim ulang dengan id sama tidak
  /// menerapkan dua kali (`sudah` true).
  Future<HasilKoreksi> koreksiPoin({
    required String programId,
    required String uid,
    required int delta,
    required String alasan,
    required String idKoreksi,
  }) async => HasilKoreksi.dariMap(
    await _presensi(Kontrak.aksiKelolaPresensiKoreksi, {'programId': programId, 'uid': uid, 'delta': delta, 'alasan': alasan, 'idKoreksi': idKoreksi}),
  );

  /// Buat kampanye poin (admin; [idKampanye] dibuat klien, kunci idempoten) atau ubah judul, keterangan, dan sumbernya.
  /// [sumber] null tidak mengubah sumber, kecuali [hapusSumber] (mengosongkannya). True bila kampanye baru dibuat.
  Future<bool> simpanKampanye({
    required String programId,
    required String idKampanye,
    required String judul,
    required String keterangan,
    SumberKampanye? sumber,
    bool hapusSumber = false,
  }) async {
    final d = await _presensi(Kontrak.aksiKelolaPresensiKampanyeSimpan, {
      'programId': programId,
      'idKampanye': idKampanye,
      'judul': judul,
      'keterangan': keterangan,
      if (sumber != null) 'sumber': {'ujianId': sumber.ujianId, 'judulUjian': sumber.judulUjian} else if (hapusSumber) 'sumber': null,
    });
    return boolDari(d['dibuat']);
  }

  /// Atur hadiah satu kampanye untuk 1..`Kontrak.batasHadiahDaftarMaks` penerima (nilai mutlak; poin 0 = keluarkan).
  /// Satu panggilan; untuk daftar panjang dan pengulangan otomatis pakai [aturHadiahSemua].
  Future<HasilAturHadiah> aturHadiah(String programId, String idKampanye, List<ItemHadiah> daftar) async => HasilAturHadiah.dariMap(
    await _presensi(Kontrak.aksiKelolaPresensiHadiahAtur, {'programId': programId, 'idKampanye': idKampanye, 'daftar': [for (final h in daftar) h.keMap()]}),
  );

  /// [aturHadiah] per potongan `Kontrak.batasHadiahDaftarMaks`. Potongan yang kena `deadline-exceeded` dikirim ulang
  /// (nilainya mutlak, jadi aman) paling banyak [ulangMaks] kali; galat lain menghentikan proses. Hasil dijumlahkan.
  Future<HasilAturHadiah> aturHadiahSemua(String programId, String idKampanye, List<ItemHadiah> daftar, {int ulangMaks = 2}) async {
    var diperbarui = 0;
    final dilewati = <HadiahDilewati>[];
    for (var i = 0; i < daftar.length; i += Kontrak.batasHadiahDaftarMaks) {
      final potongan = daftar.sublist(i, (i + Kontrak.batasHadiahDaftarMaks).clamp(0, daftar.length));
      for (var coba = 0; ; coba++) {
        try {
          final h = await aturHadiah(programId, idKampanye, potongan);
          diperbarui += h.diperbarui;
          dilewati.addAll(h.dilewati);
          break;
        } on GalatBimbel catch (g) {
          if (g.kode != 'deadline-exceeded' || coba >= ulangMaks) rethrow;
        }
      }
    }
    return HasilAturHadiah(diperbarui: diperbarui, dilewati: dilewati);
  }

  /// Batalkan kampanye (admin; final) dan tarik hadiahnya. Satu panggilan; [batalkanKampanyeSemua] mengulang sampai selesai.
  Future<HasilBatalKampanye> batalkanKampanye(String programId, String idKampanye) async => HasilBatalKampanye.dariMap(
    await _presensi(Kontrak.aksiKelolaPresensiKampanyeBatal, {'programId': programId, 'idKampanye': idKampanye}),
  );

  /// Ulangi [batalkanKampanye] sampai `selesai` (paling banyak [putaranMaks] kali) dan jumlahkan `ditarik`.
  Future<HasilBatalKampanye> batalkanKampanyeSemua(String programId, String idKampanye, {int putaranMaks = 20}) async {
    var ditarik = 0;
    for (var i = 0; i < putaranMaks; i++) {
      final h = await batalkanKampanye(programId, idKampanye);
      ditarik += h.ditarik;
      if (h.selesai) return HasilBatalKampanye(ditarik: ditarik, selesai: true);
    }
    return HasilBatalKampanye(ditarik: ditarik);
  }

  /// Geser jadwal SATU pertemuan dengan [alasan] (fasilitator slot atau admin; kontrak 8.6, A-122). Server memangkas alasan,
  /// memeriksa batas fasilitator, dan mencatat riwayatnya; bentrok hanya peringatan.
  Future<HasilGeserJadwal> geserJadwal({
    required String programId,
    required String pertemuanId,
    required DateTime mulai,
    required DateTime selesai,
    required String alasan,
  }) async => HasilGeserJadwal.dariMap(
    await _presensi(Kontrak.aksiKelolaPresensiGeserJadwal, {
      'programId': programId,
      'pertemuanId': pertemuanId,
      'mulaiMs': mulai.millisecondsSinceEpoch,
      'selesaiMs': selesai.millisecondsSinceEpoch,
      'alasan': alasan,
    }),
  );

  /// Hapus kunci percobaan kode satu peserta atau semua; mengembalikan jumlah yang direset.
  Future<int> resetCoba(String programId, String pertemuanId, {String? uid}) async {
    final d = await _presensi(Kontrak.aksiKelolaPresensiResetCoba, {'programId': programId, 'pertemuanId': pertemuanId, 'uid': ?uid});
    return intDari(d['direset']);
  }

  /// Buka absen seminar (admin; satu absen per program, tanpa pertemuan) selama `Kontrak.batasAbsenSeminarMenit`.
  /// Sudah terbuka dan belum lewat, tanpa [rotasi]: keadaan sekarang dikembalikan tanpa memutar rahasia (aman diklik dua
  /// kali). Keluarannya sama bentuknya dengan [bukaAbsen].
  Future<HasilBukaAbsen> bukaAbsenSeminar({required String programId, bool? rotasi}) async =>
      HasilBukaAbsen.dariMap(await _presensi(Kontrak.aksiKelolaPresensiBukaSeminar, {'programId': programId, 'rotasi': ?rotasi}));

  /// Tutup absen seminar (admin; idempoten). True bila server mengonfirmasi ditutup.
  Future<bool> tutupAbsenSeminar(String programId) async {
    final d = await _presensi(Kontrak.aksiKelolaPresensiTutupSeminar, {'programId': programId});
    return boolDari(d['ditutup']);
  }

  /// Catat hadir seminar secara manual untuk pendaftar [uid] yang sudah diterima (admin; idempoten). Status tidak dikenal
  /// dibaca sebagai [StatusAbsen.sudahAbsen].
  Future<StatusAbsen> hadirSeminar(String programId, String uid) async {
    final d = await _presensi(Kontrak.aksiKelolaPresensiHadirSeminar, {'programId': programId, 'uid': uid});
    return StatusAbsen.dari(d['status']) ?? StatusAbsen.sudahAbsen;
  }

  /// Hapus kehadiran seminar pendaftar [uid] (admin; idempoten); true bila ada yang dihapus.
  Future<bool> hapusHadirSeminar(String programId, String uid) async {
    final d = await _presensi(Kontrak.aksiKelolaPresensiHapusHadirSeminar, {'programId': programId, 'uid': uid});
    return boolDari(d['dihapus']);
  }

  /// Hitung ulang skor satu halaman (40 peserta). Ulangi dengan `setelahUid: hasil.lanjut` sampai `selesai`.
  Future<HasilHitungUlang> hitungUlangSkor(String programId, {String? setelahUid}) async => HasilHitungUlang.dariMap(
    await _kirim(Kontrak.callableHitungUlangSkor, {'programId': programId, 'setelahUid': ?setelahUid}, BatasWaktu.hitungUlangSkor, diam: true),
  );

  /// Ulangi [hitungUlangSkor] sampai selesai dan jumlahkan hasilnya. [saatHalaman] dipanggil setelah tiap halaman
  /// (untuk indikator kemajuan). Halaman yang gagal menghentikan proses dengan [GalatBimbel].
  Future<HasilHitungUlang> hitungUlangSkorSemua(String programId, {void Function(HasilHitungUlang halaman)? saatHalaman}) async {
    var diperiksa = 0;
    var diperbaiki = 0;
    String? setelah;
    final terlihat = <String>{};
    while (true) {
      final h = await hitungUlangSkor(programId, setelahUid: setelah);
      diperiksa += h.diperiksa;
      diperbaiki += h.diperbaiki;
      saatHalaman?.call(h);
      final lanjut = h.lanjut;
      // Pelindung: kursor yang berulang berarti server tidak maju; hentikan daripada berputar tanpa akhir.
      if (lanjut == null || !terlihat.add(lanjut)) break;
      setelah = lanjut;
    }
    return HasilHitungUlang(diperiksa: diperiksa, diperbaiki: diperbaiki);
  }

  /// Kode QR dan kode 6 digit untuk jendela sekarang dan lima berikutnya (absen harus terbuka). [pertemuanId] null:
  /// kode absen seminar (admin saja); kuncinya tidak dikirim sama sekali (server menolak `null`).
  Future<KodeAbsen> kodeAbsen(String programId, String? pertemuanId) async => KodeAbsen.dariMap(
    await _kirim(Kontrak.callableKodeAbsen, {'programId': programId, 'pertemuanId': ?pertemuanId}, BatasWaktu.kodeAbsen, diam: true),
  );

  /// Absen peserta dengan tepat satu dari [token] (QR) atau [kode] (6 digit; spasi dan strip dibuang server).
  /// [pertemuanId] null: absen seminar (kuncinya tidak dikirim); hasilnya [HasilAbsen.seminar] tanpa poin dan peringkat.
  Future<HasilAbsen> absen({required String programId, String? pertemuanId, String? token, String? kode}) async {
    if ((token == null) == (kode == null)) throw _tolakArgumen('Isi kode absen dari layar fasilitator.');
    return HasilAbsen.dariMap(
      await _kirim(
        Kontrak.callableAbsen,
        {'programId': programId, 'pertemuanId': ?pertemuanId, 'token': ?token, 'kode': ?kode},
        BatasWaktu.absen,
        diam: true,
      ),
    );
  }

  // ---------------------------------------------------------------------------------------------
  // Abstrak, bank soal, foto, jam (8.7 sampai 8.9)

  /// Kirim atau ubah abstrak (peserta yang tidak hadir). Mengembalikan status abstrak.
  Future<StatusAbstrak> kirimAbstrak({required String programId, required String pertemuanId, required String teks, String? tautan}) async {
    final d = await _kirim(Kontrak.callableKelolaAbstrak, {
      'aksi': Kontrak.aksiKelolaAbstrakKirim,
      'programId': programId,
      'pertemuanId': pertemuanId,
      'teks': teks,
      'tautan': ?tautan,
    }, BatasWaktu.kelolaAbstrak);
    return StatusAbstrak.dari(d['status']);
  }

  /// Tinjau abstrak: [status] hanya `diterima` atau `ditolak`. Mengembalikan poin yang diberikan.
  Future<int> tinjauAbstrak({
    required String programId,
    required String pertemuanId,
    required String uid,
    required StatusAbstrak status,
    String? catatan,
  }) async {
    if (status == StatusAbstrak.diajukan) throw _tolakArgumen('Pilih diterima atau ditolak.');
    final d = await _kirim(Kontrak.callableKelolaAbstrak, {
      'aksi': Kontrak.aksiKelolaAbstrakTinjau,
      'programId': programId,
      'pertemuanId': pertemuanId,
      'uid': uid,
      'status': status.nilai,
      'catatan': ?catatan,
    }, BatasWaktu.kelolaAbstrak);
    return intDari(d['poin']);
  }

  /// Salin butir bank soal yang disetujui ke subtes tryout (maks. 100 butir).
  Future<HasilSalinKeTryout> salinKeTryout({required String ujianId, required String subtesId, required List<String> soalIds}) async => HasilSalinKeTryout.dariMap(
    await _kirim(Kontrak.callableKelolaBankSoal, {
      'aksi': Kontrak.aksiKelolaBankSoalSalinKeTryout,
      'ujianId': ujianId,
      'subtesId': subtesId,
      'soalIds': soalIds,
    }, BatasWaktu.kelolaBankSoal),
  );

  /// Foto formal satu pendaftaran bimbel (pemilik sendiri, atau admin dengan [uid]).
  Future<FotoFormal> ambilFoto(String programId, {String? uid}) async =>
      FotoFormal.dariMap(await _kirim(Kontrak.callableAmbilFoto, {'programId': programId, 'uid': ?uid}, BatasWaktu.ambilFoto, diam: true));

  /// Berkas jawaban satu pertanyaan unggahan pada pendaftaran (pemilik sendiri, atau admin dengan [uid]).
  Future<BerkasKabar> ambilBerkasPendaftaran(String programId, String qid, {String? uid}) async => BerkasKabar.dariMap(
    await _kirim(
      Kontrak.callableAmbilFoto,
      {'aksi': Kontrak.aksiAmbilFotoJawaban, 'programId': programId, 'uid': ?uid, 'qid': qid},
      BatasWaktu.ambilFoto,
    ),
  );

  /// Foto Profil terbaru beberapa akun (admin saja, A-181; paling banyak [Kontrak.batasFotoAkunAdminUidMaks] uid). Urutan
  /// keluaran sama dengan [uids]; butir `tunda` diminta lagi oleh pemanggil.
  Future<List<FotoAkunAdmin>> ambilFotoAkunAdmin(List<String> uids) async => daftarDari(
    (await _kirim(Kontrak.callableAmbilFoto, {'aksi': Kontrak.aksiAmbilFotoAkunAdmin, 'uids': uids}, BatasWaktu.ambilFoto, diam: true))['foto'],
    FotoAkunAdmin.dariMap,
  );

  /// Foto Profil akun sendiri (A-141).
  Future<FotoAkun> ambilFotoAkun() async =>
      FotoAkun.dariMap(await _kirim(Kontrak.callableAmbilFoto, {'aksi': Kontrak.aksiAmbilFotoAkun}, BatasWaktu.ambilFoto, diam: true));

  /// Unggah atau ganti Foto Profil (sudah diperkecil di browser); dokumen profil harus sudah ada. Server ikut menyalinnya
  /// ke pendaftaran yang masih berjalan; mengembalikan jumlah pendaftaran yang disinkronkan.
  Future<int> simpanFotoAkun(FotoSiap foto) async =>
      intDari((await _kirim(Kontrak.callableAmbilFoto, {'aksi': Kontrak.aksiAmbilFotoAkunSimpan, 'foto': _berkas(foto)}, BatasWaktu.ambilFoto))['disinkron']);

  /// Laporkan unggah Foto Profil yang gagal di browser (A-187). Dipakai lewat `PelaporFoto`, bukan langsung dari layar.
  Future<bool> laporFotoGagal({
    required String tahap,
    required String kode,
    required int ukuran,
    required int percobaan,
    required Duration lama,
    required Duration tunda,
  }) async => boolDari(
    (await _kirim(Kontrak.callableAmbilFoto, {
      'aksi': Kontrak.aksiAmbilFotoLaporGagal,
      'tahap': tahap,
      'kode': kode,
      'ukuran': ukuran,
      'percobaan': percobaan,
      'lamaMs': lama.inMilliseconds,
      'tundaMs': tunda.inMilliseconds,
    }, BatasWaktu.laporFoto, diam: true))['dicatat'],
  );

  // ---------------------------------------------------------------------------------------------
  // kelolaKabar (8.13): admin menyimpan, menerbitkan, menarik, menghapus, dan melihat hasil; anggota menjawab formulir.

  /// Buat atau ubah kabar (admin). [programId] null = kabar umum (hanya info, tanpa sasaran dan formulir). Waktu dikirim
  /// sebagai milidetik; [sampai] null = tanpa batas. True bila kabar baru dibuat.
  Future<bool> simpanKabar({
    required String? programId,
    required String id,
    required String judul,
    required String isi,
    required JenisKabar jenis,
    required bool popup,
    required DateTime mulai,
    DateTime? sampai,
    SasaranKabar sasaran = const SasaranKabar(),
    FormulirKabar? formulir,
  }) async {
    final d = await _kabar(Kontrak.aksiKelolaKabarSimpan, {
      'programId': programId,
      'id': id,
      'judul': judul,
      'isi': isi,
      'jenis': jenis.nilai,
      'popup': popup,
      'mulaiMs': mulai.millisecondsSinceEpoch,
      'sampaiMs': sampai?.millisecondsSinceEpoch,
      'sasaran': sasaran.keMap(),
      'formulir': formulir?.keMapSimpan(),
    });
    return boolDari(d['dibuat']);
  }

  /// Simpan pesan penerimaan satu peran (admin, A-183). [pertanyaan] kosong = pengumuman dengan tombol [labelKonfirmasi];
  /// berisi = formulir (label diabaikan). Mengembalikan id kabar (`penerimaan-<peran>`).
  Future<String> simpanPenerimaan({
    required String programId,
    required String peran,
    required String judul,
    required String isi,
    List<PertanyaanKabar> pertanyaan = const [],
    String labelKonfirmasi = '',
  }) async {
    final d = await _kabar(Kontrak.aksiKelolaKabarPenerimaanSimpan, {
      'programId': programId,
      'peran': peran,
      'judul': judul,
      'isi': isi,
      'pertanyaan': [for (final p in pertanyaan) p.keMapSimpan()],
      'labelKonfirmasi': pertanyaan.isEmpty ? labelKonfirmasi : null,
    });
    return teksDari(d['id']);
  }

  /// Terbitkan kabar (admin). Mengembalikan status baru.
  Future<StatusKabar> terbitkanKabar(String? programId, String id) async =>
      StatusKabar.dari((await _kabar(Kontrak.aksiKelolaKabarTerbit, {'programId': programId, 'id': id}))['status']);

  /// Tarik kabar yang sudah terbit (admin): tidak tampil lagi ke anggota, jawaban tetap tersimpan.
  Future<StatusKabar> tarikKabar(String? programId, String id) async =>
      StatusKabar.dari((await _kabar(Kontrak.aksiKelolaKabarTarik, {'programId': programId, 'id': id}))['status']);

  /// Hapus kabar yang belum dijawab (admin). True bila dihapus.
  Future<bool> hapusKabar(String? programId, String id) async {
    final d = await _kabar(Kontrak.aksiKelolaKabarHapus, {'programId': programId, 'id': id});
    return boolDari(d['dihapus']);
  }

  /// Jawaban formulir dan anggota sasaran yang belum mengisi (admin; kabar program).
  Future<HasilKabar> hasilKabar(String programId, String id) async =>
      HasilKabar.dariMap(await _kabar(Kontrak.aksiKelolaKabarHasil, {'programId': programId, 'id': id}));

  /// Berkas jawaban seseorang (admin).
  Future<BerkasKabar> ambilBerkasJawabanKabar({required String programId, required String id, required String uid, required String qid}) async =>
      BerkasKabar.dariMap(await _kabar(Kontrak.aksiKelolaKabarAmbilBerkasJawaban, {'programId': programId, 'id': id, 'uid': uid, 'qid': qid}));

  /// Kirim atau ubah jawaban formulir (anggota). [teks] dan [pilihan] per id pertanyaan; [berkas] hanya berkas BARU
  /// (pertanyaan berkas tanpa berkas baru mempertahankan berkas tersimpan). Kunci `berkas` tidak dikirim bila kosong.
  Future<HasilJawabKabar> jawabKabar({
    required String programId,
    required String id,
    Map<String, String> teks = const {},
    Map<String, List<String>> pilihan = const {},
    Map<String, BerkasKirimKabar> berkas = const {},
  }) async => HasilJawabKabar.dariMap(
    await _kabar(Kontrak.aksiKelolaKabarJawab, {
      'programId': programId,
      'id': id,
      'isian': {
        for (final e in teks.entries) e.key: {'teks': e.value},
        for (final e in pilihan.entries) e.key: {'pilihan': e.value},
      },
      if (berkas.isNotEmpty) 'berkas': {for (final e in berkas.entries) e.key: e.value.keMap()},
    }),
  );

  /// Berkas jawaban milik sendiri (anggota).
  Future<BerkasKabar> ambilBerkasKabar({required String programId, required String id, required String qid}) async =>
      BerkasKabar.dariMap(await _kabar(Kontrak.aksiKelolaKabarAmbilBerkas, {'programId': programId, 'id': id, 'qid': qid}));

  // ---------------------------------------------------------------------------------------------
  // kelolaKabar: sertifikat (8.13, A-151, A-152). Kode selalu bentuk tersimpan 12 karakter tanpa strip.

  /// Calon penerima sertifikat program (admin): pendaftar diterima dengan jumlah hadir dan sertifikat aktifnya.
  Future<HasilCalonSertifikat> sertifikatCalon(String programId) async =>
      HasilCalonSertifikat.dariMap(await _kabar(Kontrak.aksiKelolaKabarSertifikatCalon, {'programId': programId}));

  /// Siapkan sertifikat (admin) untuk 1..`Kontrak.batasSertifikatSiapkanMaks` orang dengan tanggal [terbit] `YYYY-MM-DD`.
  /// Untuk daftar panjang pakai [sertifikatSiapkanSemua].
  Future<HasilSiapkanSertifikat> sertifikatSiapkan({required String programId, required String terbit, required List<IsiSertifikat> daftar}) async =>
      HasilSiapkanSertifikat.dariMap(
        await _kabar(Kontrak.aksiKelolaKabarSertifikatSiapkan, {
          'programId': programId,
          'terbit': terbit,
          'daftar': [for (final i in daftar) i.keMapSiapkan()],
        }),
      );

  /// [sertifikatSiapkan] per potongan `Kontrak.batasSertifikatSiapkanMaks`; hasil dijumlahkan. Galat menghentikan proses
  /// (potongan sebelumnya sudah tersimpan; mengirim ulang aman karena yang sudah ada dilewati `sudahAda`).
  Future<HasilSiapkanSertifikat> sertifikatSiapkanSemua({required String programId, required String terbit, required List<IsiSertifikat> daftar}) async {
    var dibuat = 0;
    final sertifikat = <SertifikatDibuat>[];
    final dilewati = <SertifikatDilewati>[];
    for (var i = 0; i < daftar.length; i += Kontrak.batasSertifikatSiapkanMaks) {
      final potongan = daftar.sublist(i, (i + Kontrak.batasSertifikatSiapkanMaks).clamp(0, daftar.length));
      final h = await sertifikatSiapkan(programId: programId, terbit: terbit, daftar: potongan);
      dibuat += h.dibuat;
      sertifikat.addAll(h.sertifikat);
      dilewati.addAll(h.dilewati);
    }
    return HasilSiapkanSertifikat(dibuat: dibuat, sertifikat: sertifikat, dilewati: dilewati);
  }

  /// Ubah isian satu sertifikat aktif (admin). True bila ada yang berubah.
  Future<bool> sertifikatUbah({required String kode, required IsiSertifikat isi, required String terbit}) async {
    final d = await _kabar(Kontrak.aksiKelolaKabarSertifikatUbah, {
      'kode': kode,
      'nomor': isi.nomor,
      'nama': isi.nama,
      'peranLabel': isi.peranLabel,
      'keterangan': isi.keterangan,
      'terbit': terbit,
    });
    return boolDari(d['diubah']);
  }

  /// Simpan atau hapus (url null) tautan berkas 1..`Kontrak.batasSertifikatTautanMaks` sertifikat (admin).
  Future<HasilTautanSertifikat> sertifikatTautan(List<({String kode, String? url})> daftar) async => HasilTautanSertifikat.dariMap(
    await _kabar(Kontrak.aksiKelolaKabarSertifikatTautan, {
      'daftar': [for (final t in daftar) {'kode': t.kode, 'url': t.url}],
    }),
  );

  /// [sertifikatTautan] per potongan `Kontrak.batasSertifikatTautanMaks`; hasil dijumlahkan (idempoten, aman diulang).
  Future<HasilTautanSertifikat> sertifikatTautanSemua(List<({String kode, String? url})> daftar) async {
    var disimpan = 0;
    final dilewati = <SertifikatDilewati>[];
    for (var i = 0; i < daftar.length; i += Kontrak.batasSertifikatTautanMaks) {
      final h = await sertifikatTautan(daftar.sublist(i, (i + Kontrak.batasSertifikatTautanMaks).clamp(0, daftar.length)));
      disimpan += h.disimpan;
      dilewati.addAll(h.dilewati);
    }
    return HasilTautanSertifikat(disimpan: disimpan, dilewati: dilewati);
  }

  /// Cabut satu sertifikat dengan [alasan] (admin; idempoten). Mengembalikan status baru (`dicabut`).
  Future<String> sertifikatCabut(String kode, String alasan) async =>
      teksDari((await _kabar(Kontrak.aksiKelolaKabarSertifikatCabut, {'kode': kode, 'alasan': alasan}))['status']);

  /// Semua sertifikat program beserta tautan berkasnya (admin).
  Future<HasilDaftarSertifikat> sertifikatDaftar(String programId) async =>
      HasilDaftarSertifikat.dariMap(await _kabar(Kontrak.aksiKelolaKabarSertifikatDaftar, {'programId': programId}));

  /// Buat satu sertifikat tambahan (admin, A-157) untuk orang yang tidak terdaftar di program. [uid] = akun portal yang
  /// disambungkan, atau null. [setujuTampil] harus true: admin menyatakan orang itu setuju namanya tampil di halaman
  /// verifikasi. Mengembalikan kode dan nomornya.
  Future<({String kode, String nomor})> sertifikatTambahan({
    required String programId,
    required String terbit,
    required IsiSertifikat isi,
    String? uid,
    required bool setujuTampil,
  }) async {
    final d = await _kabar(Kontrak.aksiKelolaKabarSertifikatTambahan, {
      'programId': programId,
      'terbit': terbit,
      'nomor': isi.nomor,
      'nama': isi.nama,
      'peranLabel': isi.peranLabel,
      'keterangan': isi.keterangan,
      'uid': uid,
      'setujuTampil': setujuTampil,
    });
    return (kode: teksDari(d['kode']), nomor: teksDari(d['nomor']));
  }

  /// Sambungkan sertifikat tambahan ke akun [uid], atau putuskan (null). True bila ada yang berubah.
  Future<bool> sertifikatSambung(String kode, String? uid) async =>
      boolDari((await _kabar(Kontrak.aksiKelolaKabarSertifikatSambung, {'kode': kode, 'uid': uid}))['diubah']);

  /// Hapus sertifikat tambahan beserta halaman verifikasinya. False bila kodenya sudah tidak ada.
  Future<bool> sertifikatHapus(String kode) async => boolDari((await _kabar(Kontrak.aksiKelolaKabarSertifikatHapus, {'kode': kode}))['dihapus']);

  /// Tautan berkas sertifikat milik sendiri (pemegang). Galat `failed-precondition` membawa `details.alasan` (lihat
  /// `Kontrak.daftarAlasanSertifikat`) dan, untuk survei, `details.kabar` (id formulir yang belum diisi).
  Future<String> sertifikatBuka(String kode) async => teksDari((await _kabar(Kontrak.aksiKelolaKabarSertifikatBuka, {'kode': kode}))['url']);

  /// Jam server dalam milidetik sejak epoch. Jawaban tanpa angka dianggap rusak dan dilempar sebagai [GalatBimbel]
  /// supaya jam klien tidak diselaraskan ke nilai palsu.
  Future<int> waktuServer() async {
    final d = await _kirim(Kontrak.callableWaktuServer, <String, Object?>{}, BatasWaktu.waktuServer, diam: true);
    final ms = intAtauNull(d['sekarangMs']);
    if (ms == null) throw const GalatBimbel(kode: 'internal', pesan: 'Terjadi kesalahan di server. Coba lagi.');
    return ms;
  }
}
