import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../data/bimbel/dasar.dart';
import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_alumni.dart';
import '../../data/bimbel/model_anggota.dart';
import '../../data/bimbel/model_bank.dart';
import '../../data/bimbel/model_kabar.dart';
import '../../data/bimbel/model_kelas.dart';
import '../../data/bimbel/model_presensi.dart';
import '../../data/bimbel/model_program.dart';
import '../../data/model.dart' show Json, Pengguna;
import '../../util/bimbel/kabar.dart' show rapikanDikonfirmasi;
import '../aliran_dokumen.dart';
import '../batas_tulis.dart';
import 'galat_bimbel.dart';
import 'pelaksana_kueri.dart';

/// Catatan seleksi internal (`program/{pid}/catatanInternal/{uid}`). Hanya admin; tidak terlihat pendaftar.
class CatatanInternal {
  const CatatanInternal({required this.uid, this.teks = '', this.diperbarui});

  final String uid;
  final String teks;
  final DateTime? diperbarui;

  factory CatatanInternal.dariDok(DocumentSnapshot<Json> d) => CatatanInternal.dariMap(d.id, d.data());

  factory CatatanInternal.dariMap(String id, Object? data) {
    final m = petaDari(data);
    return CatatanInternal(uid: id, teks: teksDari(m['teks']), diperbarui: waktuDari(m['diperbarui']));
  }
}

/// Akses baca Firestore fitur bimbel, ditambah dua tulis admin (`catatanAdmin` dan `catatanInternal`). Semua kueri daftar
/// dibangun [PelaksanaKueri] dari registri `KueriKlien`, jadi `limit` selalu terpasang. Stream meneruskan galat Firestore
/// apa adanya; layar memutuskan tampilannya (`GalatBimbel.dari`). Tulis klien lain (pertemuan, meet, materi, bank soal,
/// Storage) ditambahkan di milestone M4 dan M6.
///
/// Hasil daftar yang tidak punya urutan di registri diurutkan di klien supaya tampilannya stabil: slot menurut kelas lalu
/// mapel, pertemuan menurut fase, kelas, mapel, materi menurut nomor, pendaftar menurut waktu daftar.
class RepoBimbel {
  RepoBimbel(FirebaseFirestore db, this.storage) : _kueri = PelaksanaKueri(db);

  final PelaksanaKueri _kueri;

  /// Disimpan untuk tulis berkas milestone M6 (materi dan gambar bank soal); repo ini belum memakainya.
  final FirebaseStorage storage;

  static String get _program => Kontrak.koleksiProgram;

  // Jalur anak program dengan placeholder {pid}.
  static String _anak(String koleksi) => '$_program/{pid}/$koleksi';

  DocumentReference<Json> _dokumenAnak(String pid, String koleksi, String id) => _kueri.dokumen(_anak(koleksi), id, {'pid': pid});

  Stream<T?> _pantauDokumen<T>(DocumentReference<Json> ref, T Function(DocumentSnapshot<Json> d) ubah) =>
      pantauDokumen(ref).map((d) => d.exists ? ubah(d) : null);

  Future<T?> _ambilDokumen<T>(DocumentReference<Json> ref, T Function(DocumentSnapshot<Json> d) ubah) async {
    final d = await ref.get();
    return d.exists ? ubah(d) : null;
  }

  // ---------------------------------------------------------------------------------------------
  // Keanggotaan

  DocumentReference<Json> _keanggotaan(String uid) => _kueri.dokumen(Kontrak.koleksiKeanggotaan, uid);

  /// `keanggotaan/{uid}`; null bila belum ada. Rules mengizinkan pemilik membaca walau dokumennya belum ada.
  Stream<Keanggotaan?> pantauKeanggotaan(String uid) => _pantauDokumen(_keanggotaan(uid), Keanggotaan.dariDok);

  Future<Keanggotaan?> ambilKeanggotaan(String uid) => _ambilDokumen(_keanggotaan(uid), Keanggotaan.dariDok);

  // ---------------------------------------------------------------------------------------------
  // Program

  static const List<Object?> _statusTerlihat = [Kontrak.statusProgramTerbit, Kontrak.statusProgramSelesai];

  /// Program berstatus terbit atau selesai (semua akun portal sah), paling banyak 100. Termasuk seminar; layar menyaring
  /// `ProgramBimbel.bimbel`.
  Stream<List<ProgramBimbel>> pantauProgramTerbit() =>
      _kueri.pantau(Kontrak.kueriProgramTerbit, ProgramBimbel.dariDok, nilai: const [_statusTerlihat]);

  Future<List<ProgramBimbel>> ambilProgramTerbit() => _kueri.ambil(Kontrak.kueriProgramTerbit, ProgramBimbel.dariDok, nilai: const [_statusTerlihat]);

  /// Semua program termasuk draf (hanya admin), paling banyak 200. Urutannya di `programAdminProvider`.
  Stream<List<ProgramBimbel>> pantauProgramAdmin() => _kueri.pantau(Kontrak.kueriProgramAdmin, ProgramBimbel.dariDok);

  /// Semua pendaftaran di semua program (admin, menu Pengguna, A-182): collection group `pendaftar` tanpa saringan, dibaca
  /// sekali, paling banyak `Kontrak.batasPendaftarSemuaMaks`.
  Future<List<PendaftarProgram>> ambilSemuaPendaftaran() => _kueri.ambilGrup(Kontrak.kueriPendaftarSemuaAdmin, PendaftarProgram.dariDok);

  Future<List<ProgramBimbel>> ambilProgramAdmin() => _kueri.ambil(Kontrak.kueriProgramAdmin, ProgramBimbel.dariDok);

  /// Satu program; null bila tidak ada. Non-admin hanya boleh membaca yang terbit atau selesai (selain itu galat izin).
  Stream<ProgramBimbel?> pantauProgram(String pid) => _pantauDokumen(_kueri.dokumen(_program, pid), ProgramBimbel.dariDok);

  Future<ProgramBimbel?> ambilProgram(String pid) => _ambilDokumen(_kueri.dokumen(_program, pid), ProgramBimbel.dariDok);

  // ---------------------------------------------------------------------------------------------
  // Pendaftar

  /// Status pendaftar yang dihitung kuota: isi filter `in` kueri `pendaftarAktif`.
  static const List<Object?> statusPendaftarAktif = [Kontrak.statusPendaftarMenunggu, Kontrak.statusPendaftarDiterima];

  /// Profil TERBARU satu akun (`pengguna/{uid}`; admin, A-181), untuk dibandingkan dengan salinan saat mendaftar.
  Stream<Pengguna?> pantauProfilTerbaru(String uid) => _pantauDokumen(_kueri.dokumen(Kontrak.koleksiPengguna, uid), Pengguna.dariDok);

  /// Pendaftar AKTIF program (hanya admin): `menunggu` dan `diterima`, paling banyak 3000 (A-212), menurut waktu daftar.
  /// Pendaftar `ditolak` tidak ada di sini: jumlahnya tidak dibatasi kuota, jadi dibaca terpisah oleh [PembacaPendaftarDitolak]
  /// dan tidak mengisi batas ini. Hasil sebanyak batas berarti sisanya tidak terbaca, dan yang tidak terbaca bukan yang terakhir
  /// mendaftar (kuerinya tidak berurutan).
  Stream<List<PendaftarProgram>> pantauPendaftarProgram(String pid) =>
      _kueri.pantau(Kontrak.kueriPendaftarAktif, PendaftarProgram.dariDok, parameter: {'pid': pid}, nilai: const [statusPendaftarAktif]).map(_urutPendaftar);

  Future<List<PendaftarProgram>> ambilPendaftarProgram(String pid) async =>
      _urutPendaftar(await _kueri.ambil(Kontrak.kueriPendaftarAktif, PendaftarProgram.dariDok, parameter: {'pid': pid}, nilai: const [statusPendaftarAktif]));

  static List<PendaftarProgram> _urutPendaftar(List<PendaftarProgram> daftar) {
    final salinan = [...daftar];
    salinan.sort((a, b) {
      final c = (a.dibuat?.millisecondsSinceEpoch ?? 0).compareTo(b.dibuat?.millisecondsSinceEpoch ?? 0);
      return c != 0 ? c : a.uid.compareTo(b.uid);
    });
    return salinan;
  }

  /// Pendaftaran milik [uid] di program [pid]; null bila belum mendaftar.
  Stream<PendaftarProgram?> pantauPendaftarSaya(String pid, String uid) =>
      _pantauDokumen(_dokumenAnak(pid, Kontrak.koleksiPendaftar, uid), PendaftarProgram.dariDok);

  Future<PendaftarProgram?> ambilPendaftarSaya(String pid, String uid) =>
      _ambilDokumen(_dokumenAnak(pid, Kontrak.koleksiPendaftar, uid), PendaftarProgram.dariDok);

  // ---------------------------------------------------------------------------------------------
  // Slot, pertemuan, meet, materi

  /// Slot program (maks. 40), menurut kelas lalu mapel.
  Stream<List<Slot>> pantauSlot(String pid) => _kueri.pantau(Kontrak.kueriSlotProgram, Slot.dariDok, parameter: {'pid': pid}).map(_urutSlot);

  Future<List<Slot>> ambilSlot(String pid) async => _urutSlot(await _kueri.ambil(Kontrak.kueriSlotProgram, Slot.dariDok, parameter: {'pid': pid}));

  static List<Slot> _urutSlot(List<Slot> daftar) => [...daftar]..sort((a, b) {
    final c = a.kelas.compareTo(b.kelas);
    return c != 0 ? c : a.mapel.compareTo(b.mapel);
  });

  /// Pertemuan program (maks. 100), menurut fase, kelas, lalu mapel.
  Stream<List<Pertemuan>> pantauPertemuan(String pid) =>
      _kueri.pantau(Kontrak.kueriPertemuanProgram, Pertemuan.dariDok, parameter: {'pid': pid}).map(_urutPertemuan);

  Future<List<Pertemuan>> ambilPertemuan(String pid) async =>
      _urutPertemuan(await _kueri.ambil(Kontrak.kueriPertemuanProgram, Pertemuan.dariDok, parameter: {'pid': pid}));

  static List<Pertemuan> _urutPertemuan(List<Pertemuan> daftar) => [...daftar]..sort((a, b) {
    var c = a.fase.compareTo(b.fase);
    if (c == 0) c = a.kelas.compareTo(b.kelas);
    return c != 0 ? c : a.mapel.compareTo(b.mapel);
  });

  /// Tautan rapat semua pertemuan (anggota diterima dan admin), maks. 100.
  Stream<List<Meet>> pantauMeet(String pid) => _kueri.pantau(Kontrak.kueriMeetProgram, Meet.dariDok, parameter: {'pid': pid});

  /// Tautan rapat satu pertemuan; null bila belum diisi.
  Stream<Meet?> pantauMeetPertemuan(String pid, String pertemuanId) => _pantauDokumen(_dokumenAnak(pid, Kontrak.koleksiMeet, pertemuanId), Meet.dariDok);

  /// Materi satu pertemuan (maks. 100), menurut nomor.
  Stream<List<Materi>> pantauMateri(String pid, String pertemuanId) => _kueri
      .pantau(Kontrak.kueriMateriPertemuan, Materi.dariDok, parameter: {'pid': pid}, nilai: [pertemuanId])
      .map((d) => [...d]..sort((a, b) => (a.nomor ?? 0).compareTo(b.nomor ?? 0)));

  // ---------------------------------------------------------------------------------------------
  // Absen, skor, koreksi, abstrak

  /// Absen milik [uid] di program (maks. 100).
  Stream<List<Absen>> pantauAbsenSaya(String pid, String uid) =>
      _kueri.pantau(Kontrak.kueriAbsenSaya, Absen.dariDok, parameter: {'pid': pid}, nilai: [uid]);

  /// Semua absen satu pertemuan (maks. 300), untuk layar fasilitator.
  Stream<List<Absen>> pantauAbsenPertemuan(String pid, String pertemuanId) =>
      _kueri.pantau(Kontrak.kueriAbsenPertemuan, Absen.dariDok, parameter: {'pid': pid}, nilai: [pertemuanId]);

  /// Peringkat diambil SEKALI (bukan stream): skor menurut poin menurun, maks. 300 baris. [kelas] null = Semua.
  /// Peringkat sendiri dan klasemen kelas dihitung di klien (util/bimbel/peringkat.dart); di atas 300 tampil "300+".
  Future<List<Skor>> ambilPeringkat(String pid, {String? kelas}) => kelas == null
      ? _kueri.ambil(Kontrak.kueriPeringkatSemua, Skor.dariDok, parameter: {'pid': pid})
      : _kueri.ambil(Kontrak.kueriPeringkatKelas, Skor.dariDok, parameter: {'pid': pid}, nilai: [kelas]);

  /// Skor milik [uid]; null bila belum punya (belum absen atau belum ada koreksi).
  Stream<Skor?> pantauSkorSaya(String pid, String uid) => _pantauDokumen(_dokumenAnak(pid, Kontrak.koleksiSkor, uid), Skor.dariDok);

  Future<Skor?> ambilSkorSaya(String pid, String uid) => _ambilDokumen(_dokumenAnak(pid, Kontrak.koleksiSkor, uid), Skor.dariDok);

  /// Koreksi poin milik [uid] (maks. 300).
  Stream<List<Koreksi>> pantauKoreksiSaya(String pid, String uid) =>
      _kueri.pantau(Kontrak.kueriKoreksiSaya, Koreksi.dariDok, parameter: {'pid': pid}, nilai: [uid]);

  /// Hadiah poin milik [uid] dari semua kampanye (maks. 300).
  Stream<List<Hadiah>> pantauHadiahSaya(String pid, String uid) =>
      _kueri.pantau(Kontrak.kueriHadiahSaya, Hadiah.dariDok, parameter: {'pid': pid}, nilai: [uid]);

  /// Semua kampanye poin program (admin; maks. 100).
  Stream<List<Kampanye>> pantauKampanye(String pid) => _kueri.pantau(Kontrak.kueriKampanyeProgram, Kampanye.dariDok, parameter: {'pid': pid});

  /// Penerima satu kampanye (admin; maks. 300).
  Stream<List<Hadiah>> pantauHadiahKampanye(String pid, String idKampanye) =>
      _kueri.pantau(Kontrak.kueriHadiahKampanye, Hadiah.dariDok, parameter: {'pid': pid}, nilai: [idKampanye]);

  /// Abstrak milik [uid] (maks. 300).
  Stream<List<Abstrak>> pantauAbstrakSaya(String pid, String uid) =>
      _kueri.pantau(Kontrak.kueriAbstrakSaya, Abstrak.dariDok, parameter: {'pid': pid}, nilai: [uid]);

  /// Semua abstrak satu pertemuan (maks. 300), untuk peninjau (fasilitator slot dan admin).
  Stream<List<Abstrak>> pantauAbstrakPertemuan(String pid, String pertemuanId) =>
      _kueri.pantau(Kontrak.kueriAbstrakPertemuan, Abstrak.dariDok, parameter: {'pid': pid}, nilai: [pertemuanId]);

  // ---------------------------------------------------------------------------------------------
  // Kabar (kontrak bagian 4.17 sampai 4.19). Anggota hanya membaca kabar terbit; sasaran disaring di tampilan.

  static const List<Object?> _kabarTerbit = [Kontrak.statusKabarTerbit];

  /// Kabar program yang terbit (anggota diterima; maks. 100), terbaru menurut waktu mulai.
  Stream<List<Kabar>> pantauKabarProgram(String pid) =>
      _kueri.pantau(Kontrak.kueriKabarProgram, (d) => Kabar.dariDok(d, programId: pid), parameter: {'pid': pid}, nilai: _kabarTerbit);

  /// Kabar umum yang terbit (semua akun sah; maks. 100).
  Stream<List<Kabar>> pantauKabarUmum() => _kueri.pantau(Kontrak.kueriKabarUmum, Kabar.dariDok, nilai: _kabarTerbit);

  /// Semua kabar program termasuk draf dan yang ditarik (admin; maks. 100).
  Stream<List<Kabar>> pantauKabarProgramAdmin(String pid) =>
      _kueri.pantau(Kontrak.kueriKabarProgramAdmin, (d) => Kabar.dariDok(d, programId: pid), parameter: {'pid': pid});

  /// Semua kabar umum termasuk draf dan yang ditarik (admin; maks. 200).
  Stream<List<Kabar>> pantauKabarAdmin() => _kueri.pantau(Kontrak.kueriKabarAdmin, Kabar.dariDok);

  /// Jawaban formulir milik [uid] di satu program (maks. 100).
  Stream<List<JawabanKabar>> pantauJawabanSaya(String pid, String uid) =>
      _kueri.pantau(Kontrak.kueriJawabanSaya, JawabanKabar.dariDok, parameter: {'pid': pid}, nilai: [uid]);

  /// Jawaban satu kabar (admin; maks. 900).
  Stream<List<JawabanKabar>> pantauJawabanKabar(String pid, String kabarId) =>
      _kueri.pantau(Kontrak.kueriJawabanKabar, JawabanKabar.dariDok, parameter: {'pid': pid}, nilai: [kabarId]);

  DocumentReference<Json> _bacaanKabar(String uid) => _kueri.dokumen(Kontrak.koleksiBacaanKabar, uid);

  /// `bacaanKabar/{uid}`; null bila belum ada. Rules mengizinkan pemilik membaca walau dokumennya belum ada.
  Stream<BacaanKabar?> pantauBacaanKabar(String uid) => _pantauDokumen(_bacaanKabar(uid), BacaanKabar.dariDok);

  /// Tulis `bacaanKabar/{uid}` utuh. Rules: kunci tepat `terakhirDilihat`, `dikonfirmasi` (list <= 200), dan `diperbarui`
  /// (waktu server); `terakhirDilihat` tidak boleh di masa depan. [terakhirDilihat] null = waktu server sekarang (semua kabar
  /// ditandai sudah dilihat). [dikonfirmasi] dirapikan dulu: kunci tak sah dan duplikat dibuang, yang tertua dibuang bila
  /// lebih dari 200.
  Future<void> tulisBacaanKabar(String uid, {DateTime? terakhirDilihat, required List<String> dikonfirmasi}) async {
    try {
      await _bacaanKabar(uid).set({
        'terakhirDilihat': terakhirDilihat == null ? FieldValue.serverTimestamp() : Timestamp.fromDate(terakhirDilihat),
        'dikonfirmasi': rapikanDikonfirmasi(dikonfirmasi),
        'diperbarui': FieldValue.serverTimestamp(),
      });
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }

  /// Tulis penunjuk seminar Konsultasi Jurusan `konsultasiSeminar/{uid}` (A-179) ke [programId]. Rules: kunci tepat
  /// `programId` (id aman) dan `diperbarui` (waktu server), hanya pemilik berprofil. Penunjuk hanya petunjuk: rules `alumni`
  /// memeriksa ulang pendaftaran `diterima` dan centang `konsultasi` seminar itu.
  Future<void> tunjukKonsultasiSeminar(String uid, String programId) async {
    try {
      await _kueri.dokumen(Kontrak.koleksiKonsultasiSeminar, uid).set({'programId': programId, 'diperbarui': FieldValue.serverTimestamp()});
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Konsultasi Jurusan (direktori global, maks. 300 orang; urut nama di klien)

  /// Semua orang di direktori alumni, diurutkan menurut nama (tanpa membedakan huruf besar-kecil).
  Stream<List<Alumni>> pantauAlumni() => _kueri.pantau(Kontrak.kueriAlumniSemua, Alumni.dariDok).map(urutAlumni);

  // ---------------------------------------------------------------------------------------------
  // Bank soal (empat kueri, maks. 300 butir, terbaru dulu)

  /// Butir milik penulis [uid] (tentor).
  Stream<List<SoalBank>> pantauBankSoalSaya(String uid) => _kueri.pantau(Kontrak.kueriBankSoalSaya, SoalBank.dariDok, nilai: [uid]);

  /// Semua butir (admin).
  Stream<List<SoalBank>> pantauBankSoalSemua() => _kueri.pantau(Kontrak.kueriBankSoalSemua, SoalBank.dariDok);

  /// Satu butir (admin): butir lama di luar 300 terbaru tidak ada di [pantauBankSoalSemua].
  Stream<SoalBank?> pantauBankSoalSatu(String id) => _pantauDokumen(_kueri.dokumen(Kontrak.koleksiBankSoal, id), SoalBank.dariDok);

  /// Butir menurut status (admin).
  Stream<List<SoalBank>> pantauBankSoalStatus(StatusBank status) => _kueri.pantau(Kontrak.kueriBankSoalStatus, SoalBank.dariDok, nilai: [status.nilai]);

  /// Butir menurut mapel dan status (admin).
  Stream<List<SoalBank>> pantauBankSoalMapelStatus(String mapel, StatusBank status) =>
      _kueri.pantau(Kontrak.kueriBankSoalMapelStatus, SoalBank.dariDok, nilai: [mapel, status.nilai]);

  // ---------------------------------------------------------------------------------------------
  // Catatan admin (terlihat pendaftar) dan catatan internal (hanya admin)

  /// Catatan seleksi internal satu pendaftar; null bila belum ada. Hanya admin.
  Stream<CatatanInternal?> pantauCatatanInternal(String pid, String uid) =>
      _pantauDokumen(_dokumenAnak(pid, Kontrak.koleksiCatatanInternal, uid), CatatanInternal.dariDok);

  /// Semua catatan internal program (hanya admin; tidak lebih banyak dari jumlah pendaftar).
  Stream<List<CatatanInternal>> pantauSemuaCatatanInternal(String pid) =>
      pantauKueri(_kueri.koleksi(_anak(Kontrak.koleksiCatatanInternal), {'pid': pid})).map((s) => [for (final d in s.docs) CatatanInternal.dariDok(d)]);

  /// Tulis `catatanAdmin` pendaftar (terlihat pendaftar; maks. 500 karakter). Rules: hanya kunci `catatanAdmin` dan
  /// `diperbarui`, dan `diperbarui` harus waktu server.
  Future<void> tulisCatatanAdmin(String pid, String uid, String teks) async {
    _periksaPanjang(teks, Kontrak.batasCatatanAdminMaks);
    try {
      await batasiTulis(
        _dokumenAnak(pid, Kontrak.koleksiPendaftar, uid).update({'catatanAdmin': teks, 'diperbarui': FieldValue.serverTimestamp()}),
      );
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }

  /// Tulis catatan internal (maks. 2000 karakter). Rules: kunci persis `uid`, `teks`, `diperbarui` (waktu server).
  Future<void> tulisCatatanInternal(String pid, String uid, String teks) async {
    _periksaPanjang(teks, Kontrak.batasCatatanInternalMaks);
    try {
      await batasiTulis(
        _dokumenAnak(pid, Kontrak.koleksiCatatanInternal, uid).set({'uid': uid, 'teks': teks, 'diperbarui': FieldValue.serverTimestamp()}),
      );
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }

  static void _periksaPanjang(String teks, int maks) {
    if (teks.length > maks) throw GalatBimbel(kode: 'invalid-argument', pesan: 'Catatan terlalu panjang (maksimal $maks karakter).');
  }
}

/// Pendaftar program yang DITOLAK (hanya admin), paling banyak 300 (kueri `pendaftarDitolak`), menurut waktu daftar. Hasil
/// sebanyak batas berarti sisanya tidak terbaca.
///
/// Dipisah dari [RepoBimbel.pantauPendaftarProgram] (pendaftar aktif) karena `ditolak` tidak dihitung kuota dan menetap sampai
/// retensi, jadi jumlahnya bisa besar dan hanya dibaca saat dibutuhkan (saringan "Tidak diterima" dibuka). Berdiri sendiri
/// supaya pengganti [RepoBimbel] di tes tetap sah; tes mengganti `pembacaPendaftarDitolakProvider`.
class PembacaPendaftarDitolak {
  PembacaPendaftarDitolak(FirebaseFirestore db) : _kueri = PelaksanaKueri(db);

  final PelaksanaKueri _kueri;

  Stream<List<PendaftarProgram>> pantau(String pid) => _kueri
      .pantau(Kontrak.kueriPendaftarDitolak, PendaftarProgram.dariDok, parameter: {'pid': pid}, nilai: const [Kontrak.statusPendaftarDitolak])
      .map(RepoBimbel._urutPendaftar);
}
