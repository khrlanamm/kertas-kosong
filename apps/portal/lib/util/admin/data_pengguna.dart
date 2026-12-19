import '../../data/bimbel/model_anggota.dart';
import '../../data/bimbel/model_program.dart';
import '../../data/model.dart';
import '../profil.dart' show instansi, labelJenjang;
import '../saring.dart';

// Data menu Pengguna (A-182) sebagai logika murni: menggabungkan akun dengan pendaftarannya di semua program, lalu
// menyaringnya. Dipakai daftar, detail, dan ekspor; diuji tanpa Firebase.

/// Satu pendaftaran akun di satu program, beserta programnya (null bila program sudah tidak ada di daftar admin).
class PendaftaranPengguna {
  const PendaftaranPengguna({required this.pendaftar, this.program});

  final PendaftarProgram pendaftar;
  final ProgramBimbel? program;

  String get programId => pendaftar.programId;
  String get judul => program?.judul ?? '(program tidak ditemukan)';
  JenisProgram get jenis => program?.jenis ?? pendaftar.jenis;

  /// Peran program; seminar selalu peserta.
  PeranProgram get peran => jenis == JenisProgram.seminar ? PeranProgram.peserta : pendaftar.peran;
  StatusPendaftar get status => pendaftar.status;

  /// "Bimbel UTBK 2027 · Fasilitator · Diterima".
  String get ringkas => [judul, if (jenis == JenisProgram.bimbel) peran.label else 'Seminar', status.label].join(' · ');
}

/// Satu akun beserta semua pendaftarannya, terbaru dulu.
class BarisPengguna {
  const BarisPengguna({required this.pengguna, this.pendaftaran = const []});

  final Pengguna pengguna;
  final List<PendaftaranPengguna> pendaftaran;

  String get uid => pengguna.uid;
}

/// Gabungkan [pengguna] dengan [pendaftar] (semua program) menurut uid. Pendaftaran yang akunnya tidak ada di [pengguna]
/// dilewati (akun sudah dihapus). Urutan akun tetap; pendaftaran per akun terbaru dulu.
List<BarisPengguna> gabungPengguna(List<Pengguna> pengguna, List<PendaftarProgram> pendaftar, List<ProgramBimbel> program) {
  final programMenurutId = {for (final p in program) p.id: p};
  final perUid = <String, List<PendaftaranPengguna>>{};
  for (final d in pendaftar) {
    perUid.putIfAbsent(d.uid, () => []).add(PendaftaranPengguna(pendaftar: d, program: programMenurutId[d.programId]));
  }
  for (final daftar in perUid.values) {
    daftar.sort((a, b) => (b.pendaftar.dibuat ?? DateTime(0)).compareTo(a.pendaftar.dibuat ?? DateTime(0)));
  }
  return [for (final p in pengguna) BarisPengguna(pengguna: p, pendaftaran: perUid[p.uid] ?? const [])];
}

/// Saringan menu Pengguna. Saringan pendaftaran ([programId], [jenis], [peran], [status]) berlaku bersama pada SATU
/// pendaftaran: akun cocok bila punya setidaknya satu pendaftaran yang memenuhi semuanya. Saringan akun ([peranAkun],
/// [jenjang], [jenisKelamin], [adaFoto], [cari]) memeriksa profil akun.
class SaringanPengguna {
  const SaringanPengguna({
    this.cari = '',
    this.peranAkun,
    this.programId,
    this.jenis,
    this.peran,
    this.status,
    this.jenjang,
    this.jenisKelamin,
    this.adaFoto,
  });

  final String cari;
  final Peran? peranAkun;
  final String? programId;
  final JenisProgram? jenis;
  final PeranProgram? peran;
  final StatusPendaftar? status;
  final String? jenjang;
  final String? jenisKelamin;
  final bool? adaFoto;

  /// Ada saringan pendaftaran yang aktif.
  bool get adaSaringPendaftaran => programId != null || jenis != null || peran != null || status != null;

  /// Jumlah saringan selain [cari] dan [peranAkun] yang aktif (untuk lencana tombol Saring).
  int get jumlahAktif => [programId, jenis, peran, status, jenjang, jenisKelamin, adaFoto].where((v) => v != null).length;

  SaringanPengguna salin({
    String? cari,
    Peran? Function()? peranAkun,
    String? Function()? programId,
    JenisProgram? Function()? jenis,
    PeranProgram? Function()? peran,
    StatusPendaftar? Function()? status,
    String? Function()? jenjang,
    String? Function()? jenisKelamin,
    bool? Function()? adaFoto,
  }) => SaringanPengguna(
    cari: cari ?? this.cari,
    peranAkun: peranAkun == null ? this.peranAkun : peranAkun(),
    programId: programId == null ? this.programId : programId(),
    jenis: jenis == null ? this.jenis : jenis(),
    peran: peran == null ? this.peran : peran(),
    status: status == null ? this.status : status(),
    jenjang: jenjang == null ? this.jenjang : jenjang(),
    jenisKelamin: jenisKelamin == null ? this.jenisKelamin : jenisKelamin(),
    adaFoto: adaFoto == null ? this.adaFoto : adaFoto(),
  );

  /// Pendaftaran [d] memenuhi semua saringan pendaftaran.
  bool pendaftaranCocok(PendaftaranPengguna d) =>
      (programId == null || d.programId == programId) &&
      (jenis == null || d.jenis == jenis) &&
      (peran == null || d.peran == peran) &&
      (status == null || d.status == status);

  bool akunCocok(Pengguna p) =>
      (peranAkun == null || p.peran == peranAkun) &&
      (jenjang == null || p.jenjang == jenjang) &&
      (jenisKelamin == null || p.jenisKelamin == jenisKelamin) &&
      (adaFoto == null || p.adaFoto == adaFoto) &&
      cocokCari([p.nama, p.email, p.noHp, labelJenjang[p.jenjang], instansi(p.isiProfil), p.kota, p.negara, p.instagram], cari);

  bool cocok(BarisPengguna b) => akunCocok(b.pengguna) && (!adaSaringPendaftaran || b.pendaftaran.any(pendaftaranCocok));

  /// Pendaftaran [b] yang ikut ditampilkan dan diekspor: yang cocok saringan pendaftaran, atau semuanya bila tidak ada.
  List<PendaftaranPengguna> pendaftaranTampil(BarisPengguna b) => adaSaringPendaftaran ? b.pendaftaran.where(pendaftaranCocok).toList() : b.pendaftaran;

  List<BarisPengguna> terapkan(List<BarisPengguna> semua) => semua.where(cocok).toList();
}
