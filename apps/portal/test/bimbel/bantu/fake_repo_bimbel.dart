import 'dart:async';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:portal/data/bimbel/model_alumni.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Pengguna;
import 'package:portal/layanan/bimbel/repo_bimbel.dart';
import 'package:portal/util/bimbel/kabar.dart' show rapikanDikonfirmasi;

/// Pembangun kunci untuk [FakeRepoBimbel.isi] dan [FakeRepoBimbel.gagal]. Satu kunci = satu kueri atau dokumen.
abstract final class KunciRepo {
  static String keanggotaan(String uid) => 'keanggotaan:$uid';
  static const String programTerbit = 'programTerbit';
  static const String programAdmin = 'programAdmin';
  static String program(String pid) => 'program:$pid';
  static String pendaftarProgram(String pid) => 'pendaftarProgram:$pid';
  static String pendaftarSaya(String pid, String uid) => 'pendaftarSaya:$pid:$uid';
  static String slot(String pid) => 'slot:$pid';
  static String pertemuan(String pid) => 'pertemuan:$pid';
  static String meet(String pid) => 'meet:$pid';
  static String meetPertemuan(String pid, String pertemuanId) => 'meetPertemuan:$pid:$pertemuanId';
  static String materi(String pid, String pertemuanId) => 'materi:$pid:$pertemuanId';
  static String absenSaya(String pid, String uid) => 'absenSaya:$pid:$uid';
  static String absenPertemuan(String pid, String pertemuanId) => 'absenPertemuan:$pid:$pertemuanId';

  /// [kelas] null = Semua.
  static String peringkat(String pid, [String? kelas]) => 'peringkat:$pid:${kelas ?? ''}';
  static String skorSaya(String pid, String uid) => 'skorSaya:$pid:$uid';
  static String koreksiSaya(String pid, String uid) => 'koreksiSaya:$pid:$uid';
  static String hadiahSaya(String pid, String uid) => 'hadiahSaya:$pid:$uid';
  static String kampanye(String pid) => 'kampanye:$pid';
  static String hadiahKampanye(String pid, String idKampanye) => 'hadiahKampanye:$pid:$idKampanye';
  static String abstrakSaya(String pid, String uid) => 'abstrakSaya:$pid:$uid';
  static String abstrakPertemuan(String pid, String pertemuanId) => 'abstrakPertemuan:$pid:$pertemuanId';
  static String bankSoalSaya(String uid) => 'bankSoalSaya:$uid';
  static const String bankSoalSemua = 'bankSoalSemua';
  static String bankSoalSatu(String id) => 'bankSoalSatu:$id';
  static String bankSoalStatus(StatusBank status) => 'bankSoalStatus:${status.nilai}';
  static String bankSoalMapelStatus(String mapel, StatusBank status) => 'bankSoalMapelStatus:$mapel:${status.nilai}';
  static String catatanInternal(String pid, String uid) => 'catatanInternal:$pid:$uid';
  static String semuaCatatanInternal(String pid) => 'semuaCatatanInternal:$pid';
  static const String alumni = 'alumni';
  static String kabarProgram(String pid) => 'kabarProgram:$pid';
  static const String kabarUmum = 'kabarUmum';
  static String kabarProgramAdmin(String pid) => 'kabarProgramAdmin:$pid';
  static const String kabarAdmin = 'kabarAdmin';
  static String jawabanSaya(String pid, String uid) => 'jawabanSaya:$pid:$uid';
  static String jawabanKabar(String pid, String kabarId) => 'jawabanKabar:$pid:$kabarId';
  static String bacaanKabar(String uid) => 'bacaanKabar:$uid';
  static String profilTerbaru(String uid) => 'profilTerbaru:$uid';
  static const String semuaPendaftaran = 'semuaPendaftaran';
}

/// Satu sumber data: menyimpan nilai atau galat terakhir dan menyiarkannya ke semua pendengar, mirip `snapshots()` Firestore
/// (pendengar baru langsung menerima nilai terakhir). Selama belum diisi, stream tidak mengeluarkan apa pun (keadaan memuat).
class _Sumber {
  Object? _nilai;
  bool _terisi = false;
  Object? _galat;
  StackTrace? _jejak;
  final StreamController<void> _kabar = StreamController<void>.broadcast(sync: true);

  bool get terisi => _terisi;
  Object? get nilai => _nilai;
  Object? get galat => _galat;

  void isi(Object? nilai) {
    _nilai = nilai;
    _terisi = true;
    _galat = null;
    _kabar.add(null);
  }

  void gagal(Object galat) {
    _galat = galat;
    _jejak = StackTrace.current;
    _kabar.add(null);
  }

  Stream<T> alir<T>() {
    late final StreamController<T> pengendali;
    StreamSubscription<void>? langganan;
    void kirim() {
      if (pengendali.isClosed) return;
      final g = _galat;
      if (g != null) {
        pengendali.addError(g, _jejak);
      } else if (_terisi) {
        pengendali.add(_nilai as T);
      }
    }

    pengendali = StreamController<T>(
      onListen: () {
        kirim();
        langganan = _kabar.stream.listen((_) => kirim());
      },
      onCancel: () => langganan?.cancel(),
    );
    return pengendali.stream;
  }

  void tutup() => _kabar.close();
}

/// Pengganti [RepoBimbel] untuk tes. Setiap kueri atau dokumen punya sumber sendiri yang diisi tes lewat `isi...` dan
/// dibuat gagal lewat [gagal]; stream baru langsung menerima nilai terakhir, dan tetap memuat selama belum diisi.
/// Dipakai lewat `repoBimbelProvider.overrideWithValue(fake)`.
///
/// Metode `ambil...` (Future) mengembalikan nilai yang diisi, melempar galat yang diprogram, atau daftar kosong atau null
/// bila belum diisi. Dua tulis admin dicatat di [catatanAdminDitulis] dan [catatanInternalDitulis]; [galatTulis] membuatnya
/// gagal.
class FakeRepoBimbel implements RepoBimbel {
  final Map<String, _Sumber> _sumber = {};

  /// Galat yang dilempar kedua metode tulis bila tidak null.
  Object? galatTulis;
  final List<({String pid, String uid, String teks})> catatanAdminDitulis = [];
  final List<({String pid, String uid, String teks})> catatanInternalDitulis = [];

  /// Dijalankan selama catatan admin sedang ditulis, sebelum tulisannya selesai: Firestore memantulkan tulisan sendiri lewat
  /// alirannya sebelum janji tulisnya selesai.
  Future<void> Function(String teks)? selamaMenulisCatatanAdmin;

  /// Tulisan `bacaanKabar` yang dicatat. [terakhirDilihat] null = waktu server. Isi sumber [KunciRepo.bacaanKabar] ikut
  /// diperbarui supaya layar melihat hasilnya seperti Firestore (waktu server dibaca [jamBacaan]).
  final List<({String uid, DateTime? terakhirDilihat, List<String> dikonfirmasi})> bacaanDitulis = [];

  /// Tulisan penunjuk `konsultasiSeminar` yang dicatat (A-179).
  final List<({String uid, String programId})> tunjukKonsultasiDitulis = [];

  /// Waktu yang dipakai sebagai waktu server untuk tulisan `bacaanKabar` tanpa [DateTime] (bawaan: jam perangkat).
  DateTime Function() jamBacaan = DateTime.now;

  _Sumber _ambil(String kunci) => _sumber.putIfAbsent(kunci, _Sumber.new);

  /// Isi sumber [kunci] (lihat [KunciRepo]) dan siarkan ke pendengar. Tipe nilai harus sama dengan keluaran metode repo.
  void isi(String kunci, Object? nilai) => _ambil(kunci).isi(nilai);

  /// Isi sumber [kunci] dengan [nilai] hanya bila belum pernah diisi dan tidak sedang gagal, untuk isian bawaan yang tidak boleh
  /// menimpa data atau galat yang sudah diatur tes. Tipe nilai harus sama dengan keluaran metode repo, jadi pakai daftar
  /// bertipe (mis. `const <Slot>[]`), bukan `const []`.
  void isiBilaBelum(String kunci, Object? nilai) {
    final s = _ambil(kunci);
    if (!s.terisi && s.galat == null) s.isi(nilai);
  }

  /// Buat sumber [kunci] mengeluarkan galat (mis. `FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')`).
  void gagal(String kunci, Object galat) => _ambil(kunci).gagal(galat);

  /// Tutup semua siaran; panggil di `addTearDown`.
  void tutup() {
    for (final s in _sumber.values) {
      s.tutup();
    }
  }

  Stream<T> _alir<T>(String kunci) => _ambil(kunci).alir<T>();

  /// Kunci [KunciRepo] yang dibaca lewat metode `ambil...`, urut waktu.
  final List<String> diambil = [];

  /// Pembacaan `ambil...` untuk kunci ini menunggu completer-nya (keadaan memuat).
  final Map<String, Completer<void>> tahanAmbil = {};

  Future<T> _ambilNilai<T>(String kunci, T bawaan) async {
    diambil.add(kunci);
    await tahanAmbil[kunci]?.future;
    final s = _ambil(kunci);
    final g = s.galat;
    if (g != null) throw g;
    return s.terisi ? s.nilai as T : bawaan;
  }

  // Pengisi bertipe, satu per metode repo.

  void isiKeanggotaan(String uid, Keanggotaan? k) => isi(KunciRepo.keanggotaan(uid), k);
  void isiProgramTerbit(List<ProgramBimbel> daftar) => isi(KunciRepo.programTerbit, daftar);
  void isiProgramAdmin(List<ProgramBimbel> daftar) => isi(KunciRepo.programAdmin, daftar);
  void isiProgram(String pid, ProgramBimbel? p) => isi(KunciRepo.program(pid), p);
  void isiPendaftarProgram(String pid, List<PendaftarProgram> daftar) => isi(KunciRepo.pendaftarProgram(pid), daftar);
  void isiPendaftarSaya(String pid, String uid, PendaftarProgram? p) => isi(KunciRepo.pendaftarSaya(pid, uid), p);
  void isiSlot(String pid, List<Slot> daftar) => isi(KunciRepo.slot(pid), daftar);
  void isiPertemuan(String pid, List<Pertemuan> daftar) => isi(KunciRepo.pertemuan(pid), daftar);
  void isiMeet(String pid, List<Meet> daftar) => isi(KunciRepo.meet(pid), daftar);
  void isiMeetPertemuan(String pid, String pertemuanId, Meet? m) => isi(KunciRepo.meetPertemuan(pid, pertemuanId), m);
  void isiMateri(String pid, String pertemuanId, List<Materi> daftar) => isi(KunciRepo.materi(pid, pertemuanId), daftar);
  void isiAbsenSaya(String pid, String uid, List<Absen> daftar) => isi(KunciRepo.absenSaya(pid, uid), daftar);
  void isiAbsenPertemuan(String pid, String pertemuanId, List<Absen> daftar) => isi(KunciRepo.absenPertemuan(pid, pertemuanId), daftar);
  void isiPeringkat(String pid, List<Skor> daftar, {String? kelas}) => isi(KunciRepo.peringkat(pid, kelas), daftar);
  void isiSkorSaya(String pid, String uid, Skor? s) => isi(KunciRepo.skorSaya(pid, uid), s);
  void isiKoreksiSaya(String pid, String uid, List<Koreksi> daftar) => isi(KunciRepo.koreksiSaya(pid, uid), daftar);
  void isiHadiahSaya(String pid, String uid, List<Hadiah> daftar) => isi(KunciRepo.hadiahSaya(pid, uid), daftar);
  void isiKampanye(String pid, List<Kampanye> daftar) => isi(KunciRepo.kampanye(pid), daftar);
  void isiHadiahKampanye(String pid, String idKampanye, List<Hadiah> daftar) => isi(KunciRepo.hadiahKampanye(pid, idKampanye), daftar);
  void isiAbstrakSaya(String pid, String uid, List<Abstrak> daftar) => isi(KunciRepo.abstrakSaya(pid, uid), daftar);
  void isiAbstrakPertemuan(String pid, String pertemuanId, List<Abstrak> daftar) => isi(KunciRepo.abstrakPertemuan(pid, pertemuanId), daftar);
  void isiBankSoalSaya(String uid, List<SoalBank> daftar) => isi(KunciRepo.bankSoalSaya(uid), daftar);
  void isiBankSoalSemua(List<SoalBank> daftar) => isi(KunciRepo.bankSoalSemua, daftar);
  void isiBankSoalSatu(String id, SoalBank? soal) => isi(KunciRepo.bankSoalSatu(id), soal);
  void isiBankSoalStatus(StatusBank status, List<SoalBank> daftar) => isi(KunciRepo.bankSoalStatus(status), daftar);
  void isiBankSoalMapelStatus(String mapel, StatusBank status, List<SoalBank> daftar) => isi(KunciRepo.bankSoalMapelStatus(mapel, status), daftar);
  void isiCatatanInternal(String pid, String uid, CatatanInternal? c) => isi(KunciRepo.catatanInternal(pid, uid), c);
  void isiSemuaCatatanInternal(String pid, List<CatatanInternal> daftar) => isi(KunciRepo.semuaCatatanInternal(pid), daftar);
  void isiAlumni(List<Alumni> daftar) => isi(KunciRepo.alumni, urutAlumni(daftar));
  void isiKabarProgram(String pid, List<Kabar> daftar) => isi(KunciRepo.kabarProgram(pid), daftar);
  void isiKabarUmum(List<Kabar> daftar) => isi(KunciRepo.kabarUmum, daftar);
  void isiKabarProgramAdmin(String pid, List<Kabar> daftar) => isi(KunciRepo.kabarProgramAdmin(pid), daftar);
  void isiKabarAdmin(List<Kabar> daftar) => isi(KunciRepo.kabarAdmin, daftar);
  void isiJawabanSaya(String pid, String uid, List<JawabanKabar> daftar) => isi(KunciRepo.jawabanSaya(pid, uid), daftar);
  void isiJawabanKabar(String pid, String kabarId, List<JawabanKabar> daftar) => isi(KunciRepo.jawabanKabar(pid, kabarId), daftar);
  void isiBacaanKabar(String uid, BacaanKabar? b) => isi(KunciRepo.bacaanKabar(uid), b);
  void isiProfilTerbaru(String uid, Pengguna? p) => isi(KunciRepo.profilTerbaru(uid), p);

  // Implementasi RepoBimbel.

  @override
  FirebaseStorage get storage => throw UnimplementedError('FakeRepoBimbel tidak punya Storage.');

  @override
  Stream<Keanggotaan?> pantauKeanggotaan(String uid) => _alir(KunciRepo.keanggotaan(uid));

  @override
  Future<Keanggotaan?> ambilKeanggotaan(String uid) => _ambilNilai<Keanggotaan?>(KunciRepo.keanggotaan(uid), null);

  @override
  Stream<List<ProgramBimbel>> pantauProgramTerbit() => _alir(KunciRepo.programTerbit);

  @override
  Future<List<ProgramBimbel>> ambilProgramTerbit() => _ambilNilai<List<ProgramBimbel>>(KunciRepo.programTerbit, const []);

  @override
  Stream<List<ProgramBimbel>> pantauProgramAdmin() => _alir(KunciRepo.programAdmin);

  @override
  Future<List<ProgramBimbel>> ambilProgramAdmin() => _ambilNilai<List<ProgramBimbel>>(KunciRepo.programAdmin, const []);

  @override
  Stream<ProgramBimbel?> pantauProgram(String pid) => _alir(KunciRepo.program(pid));

  @override
  Future<ProgramBimbel?> ambilProgram(String pid) => _ambilNilai<ProgramBimbel?>(KunciRepo.program(pid), null);

  @override
  Stream<Pengguna?> pantauProfilTerbaru(String uid) => _alir(KunciRepo.profilTerbaru(uid));

  @override
  Future<List<PendaftarProgram>> ambilSemuaPendaftaran() => _ambilNilai(KunciRepo.semuaPendaftaran, const <PendaftarProgram>[]);

  @override
  Stream<List<PendaftarProgram>> pantauPendaftarProgram(String pid) => _alir(KunciRepo.pendaftarProgram(pid));

  @override
  Future<List<PendaftarProgram>> ambilPendaftarProgram(String pid) => _ambilNilai<List<PendaftarProgram>>(KunciRepo.pendaftarProgram(pid), const []);

  /// Uid yang pendaftarannya dipantau sendiri-sendiri lewat [pantauPendaftarSaya], urut waktu.
  final List<String> pendaftarDipantau = [];

  @override
  Stream<PendaftarProgram?> pantauPendaftarSaya(String pid, String uid) {
    pendaftarDipantau.add(uid);
    return _alir(KunciRepo.pendaftarSaya(pid, uid));
  }

  @override
  Future<PendaftarProgram?> ambilPendaftarSaya(String pid, String uid) => _ambilNilai<PendaftarProgram?>(KunciRepo.pendaftarSaya(pid, uid), null);

  @override
  Stream<List<Slot>> pantauSlot(String pid) => _alir(KunciRepo.slot(pid));

  @override
  Future<List<Slot>> ambilSlot(String pid) => _ambilNilai<List<Slot>>(KunciRepo.slot(pid), const []);

  @override
  Stream<List<Pertemuan>> pantauPertemuan(String pid) => _alir(KunciRepo.pertemuan(pid));

  @override
  Future<List<Pertemuan>> ambilPertemuan(String pid) => _ambilNilai<List<Pertemuan>>(KunciRepo.pertemuan(pid), const []);

  @override
  Stream<List<Meet>> pantauMeet(String pid) => _alir(KunciRepo.meet(pid));

  @override
  Stream<Meet?> pantauMeetPertemuan(String pid, String pertemuanId) => _alir(KunciRepo.meetPertemuan(pid, pertemuanId));

  @override
  Stream<List<Materi>> pantauMateri(String pid, String pertemuanId) => _alir(KunciRepo.materi(pid, pertemuanId));

  @override
  Stream<List<Absen>> pantauAbsenSaya(String pid, String uid) => _alir(KunciRepo.absenSaya(pid, uid));

  @override
  Stream<List<Absen>> pantauAbsenPertemuan(String pid, String pertemuanId) => _alir(KunciRepo.absenPertemuan(pid, pertemuanId));

  @override
  Future<List<Skor>> ambilPeringkat(String pid, {String? kelas}) => _ambilNilai<List<Skor>>(KunciRepo.peringkat(pid, kelas), const []);

  /// Uid yang skornya dipantau sendiri-sendiri lewat [pantauSkorSaya], urut waktu.
  final List<String> skorDipantau = [];

  @override
  Stream<Skor?> pantauSkorSaya(String pid, String uid) {
    skorDipantau.add(uid);
    return _alir(KunciRepo.skorSaya(pid, uid));
  }

  @override
  Stream<List<Koreksi>> pantauKoreksiSaya(String pid, String uid) => _alir(KunciRepo.koreksiSaya(pid, uid));

  @override
  Stream<List<Hadiah>> pantauHadiahSaya(String pid, String uid) => _alir(KunciRepo.hadiahSaya(pid, uid));

  @override
  Stream<List<Kampanye>> pantauKampanye(String pid) => _alir(KunciRepo.kampanye(pid));

  @override
  Stream<List<Hadiah>> pantauHadiahKampanye(String pid, String idKampanye) => _alir(KunciRepo.hadiahKampanye(pid, idKampanye));

  @override
  Stream<List<Abstrak>> pantauAbstrakSaya(String pid, String uid) => _alir(KunciRepo.abstrakSaya(pid, uid));

  @override
  Stream<List<Abstrak>> pantauAbstrakPertemuan(String pid, String pertemuanId) => _alir(KunciRepo.abstrakPertemuan(pid, pertemuanId));

  @override
  Stream<List<SoalBank>> pantauBankSoalSaya(String uid) => _alir(KunciRepo.bankSoalSaya(uid));

  @override
  Stream<List<SoalBank>> pantauBankSoalSemua() => _alir(KunciRepo.bankSoalSemua);

  @override
  Stream<SoalBank?> pantauBankSoalSatu(String id) => _alir(KunciRepo.bankSoalSatu(id));

  @override
  Stream<List<Alumni>> pantauAlumni() => _alir(KunciRepo.alumni);

  @override
  Stream<List<SoalBank>> pantauBankSoalStatus(StatusBank status) => _alir(KunciRepo.bankSoalStatus(status));

  @override
  Stream<List<SoalBank>> pantauBankSoalMapelStatus(String mapel, StatusBank status) => _alir(KunciRepo.bankSoalMapelStatus(mapel, status));

  @override
  Stream<CatatanInternal?> pantauCatatanInternal(String pid, String uid) => _alir(KunciRepo.catatanInternal(pid, uid));

  @override
  Stream<List<CatatanInternal>> pantauSemuaCatatanInternal(String pid) => _alir(KunciRepo.semuaCatatanInternal(pid));

  @override
  Stream<List<Kabar>> pantauKabarProgram(String pid) => _alir(KunciRepo.kabarProgram(pid));

  @override
  Stream<List<Kabar>> pantauKabarUmum() => _alir(KunciRepo.kabarUmum);

  @override
  Stream<List<Kabar>> pantauKabarProgramAdmin(String pid) => _alir(KunciRepo.kabarProgramAdmin(pid));

  @override
  Stream<List<Kabar>> pantauKabarAdmin() => _alir(KunciRepo.kabarAdmin);

  @override
  Stream<List<JawabanKabar>> pantauJawabanSaya(String pid, String uid) => _alir(KunciRepo.jawabanSaya(pid, uid));

  @override
  Stream<List<JawabanKabar>> pantauJawabanKabar(String pid, String kabarId) => _alir(KunciRepo.jawabanKabar(pid, kabarId));

  @override
  Stream<BacaanKabar?> pantauBacaanKabar(String uid) => _alir(KunciRepo.bacaanKabar(uid));

  @override
  Future<void> tulisBacaanKabar(String uid, {DateTime? terakhirDilihat, required List<String> dikonfirmasi}) async {
    final g = galatTulis;
    if (g != null) throw g;
    final rapi = rapikanDikonfirmasi(dikonfirmasi);
    bacaanDitulis.add((uid: uid, terakhirDilihat: terakhirDilihat, dikonfirmasi: rapi));
    isi(KunciRepo.bacaanKabar(uid), BacaanKabar(terakhirDilihat: terakhirDilihat ?? jamBacaan(), dikonfirmasi: rapi));
  }

  @override
  Future<void> tunjukKonsultasiSeminar(String uid, String programId) async {
    final g = galatTulis;
    if (g != null) throw g;
    tunjukKonsultasiDitulis.add((uid: uid, programId: programId));
  }

  @override
  Future<void> tulisCatatanAdmin(String pid, String uid, String teks) async {
    final g = galatTulis;
    if (g != null) throw g;
    catatanAdminDitulis.add((pid: pid, uid: uid, teks: teks));
    await selamaMenulisCatatanAdmin?.call(teks);
  }

  @override
  Future<void> tulisCatatanInternal(String pid, String uid, String teks) async {
    final g = galatTulis;
    if (g != null) throw g;
    catatanInternalDitulis.add((pid: pid, uid: uid, teks: teks));
  }
}
