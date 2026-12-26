import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_anggota.dart';
import '../../data/bimbel/model_program.dart';
import '../../data/model.dart';
import '../bimbel/validasi.dart' show buangPemisahNoHp;
import '../profil.dart' show labelJenjang;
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

final RegExp _angkaNomor = RegExp(r'^\+?\d{6,}$');

/// Nomor telepon di [kueri] dalam bentuk yang sekarang tersimpan di profil: "+62 812-3456-7890" menjadi "081234567890", nomor negara
/// lain tetap diawali "+". Null bila kuerinya bukan nomor atau kurang dari enam angka ("62", "2027").
String? nomorDariKueri(String kueri) {
  final n = buangPemisahNoHp(kueri);
  if (!_angkaNomor.hasMatch(n)) return null;
  if (n.startsWith('+62')) return '0${n.substring(3)}';
  if (n.startsWith('62')) return '0${n.substring(2)}';
  return n;
}

/// Akun [p] cocok dengan kata cari: nama, sekolah, kampus dan prodi (S1 dan S2), kota (juga kota di luar negeri), dan negara;
/// serta kontaknya, yaitu email, nomor WhatsApp dalam bentuk apa pun, dan Instagram dengan atau tanpa "@". Status pendidikan
/// ("Siswa SMA") hanya cocok bila seluruh kuerinya ada di situ: bila digabung dengan kolom lain, kata "SMA" di "SMA Negeri 1
/// Gresik" cocok dengan siswa SMK juga.
bool cocokCariAkun(Pengguna p, String cari) {
  if (cocokCari([labelJenjang[p.jenjang]], cari)) return true;
  bool cocok(String kueri) => cocokCari(
    [p.nama, p.sekolah, p.s1?.kampus, p.s1?.prodi, p.s2?.kampus, p.s2?.prodi, p.kota, p.kotaLuar, p.negara],
    kueri,
    // Akun lama bisa menyimpan nomornya seperti yang diketik ("0812-3456-7890"), jadi bentuknya disamakan dulu.
    kontak: [p.email, nomorDariKueri(p.noHp) ?? p.noHp, p.instagram],
  );
  final nomor = nomorDariKueri(cari);
  if (nomor == null) return cocok(cari);
  // Dicari utuh, bukan per kata: potongan "0812 0000 0001" juga ada di nomor orang lain. Angka seperti yang diketik ikut dicari,
  // karena email kampus sering berisi nomor induk yang berawalan 62.
  return cocok(nomor) || cocok(buangPemisahNoHp(cari));
}

/// Isi profil [isi] cocok dengan [pilihan] filter: null berarti semua, kosong berarti belum diisi. Nilai lama yang tidak ada di
/// [dikenal] ikut dihitung belum diisi, jadi angka semua pilihan selalu menjumlah ke semua akun.
bool _pilihanCocok(String? pilihan, String isi, List<String> dikenal) => pilihan == null || (pilihan.isEmpty ? !dikenal.contains(isi) : isi == pilihan);

/// Filter menu Pengguna. Filter pendaftaran berlaku bersama pada SATU pendaftaran: akun cocok bila punya setidaknya satu
/// pendaftaran yang memenuhi semuanya. Lingkupnya satu dari empat, dijaga oleh [denganProgram], [denganJenis], dan
/// [denganBelumMendaftar] supaya kombinasinya selalu masuk akal:
/// - semua program ([programId] dan [jenis] null),
/// - semua program satu jenis ([jenis] terisi, [programId] null),
/// - satu program ([programId] terisi; [jenis] mengikuti jenis program itu),
/// - akun yang belum mendaftar program apa pun ([belumMendaftar]; filter pendaftaran lain kosong).
/// [peran] hanya ada di lingkup bimbel (seminar selalu peserta); memilih peran saat lingkupnya semua program mempersempit
/// lingkup ke semua bimbel. Filter akun ([peranAkun], [jenjang], [jenisKelamin],
/// [adaFoto], [cari]) memeriksa profil akun; [jenjang] dan [jenisKelamin] yang kosong ('') berarti belum diisi.
class FilterPengguna {
  const FilterPengguna({
    this.cari = '',
    this.peranAkun,
    this.programId,
    this.jenis,
    this.peran,
    this.status,
    this.belumMendaftar = false,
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
  final bool belumMendaftar;
  final String? jenjang;
  final String? jenisKelamin;
  final bool? adaFoto;

  /// Ada filter pendaftaran yang aktif (selain [belumMendaftar]).
  bool get adaFilterPendaftaran => programId != null || jenis != null || peran != null || status != null;

  /// Filter peran program tersedia di lingkup bimbel, dan di lingkup semua program (lalu menyempit ke bimbel).
  bool get peranTersedia => !belumMendaftar && jenis != JenisProgram.seminar;

  /// Filter status pendaftaran tidak berarti untuk akun yang belum mendaftar.
  bool get statusTersedia => !belumMendaftar;

  /// Jumlah filter aktif selain [cari]. Program dan jenisnya dihitung satu.
  int get jumlahAktif => [
    peranAkun,
    programId ?? jenis ?? (belumMendaftar ? true : null),
    peran,
    status,
    jenjang,
    jenisKelamin,
    adaFoto,
  ].where((v) => v != null).length;

  FilterPengguna _ganti({
    String? cari,
    Peran? Function()? peranAkun,
    String? Function()? programId,
    JenisProgram? Function()? jenis,
    PeranProgram? Function()? peran,
    StatusPendaftar? Function()? status,
    bool? belumMendaftar,
    String? Function()? jenjang,
    String? Function()? jenisKelamin,
    bool? Function()? adaFoto,
  }) => FilterPengguna(
    cari: cari ?? this.cari,
    peranAkun: peranAkun == null ? this.peranAkun : peranAkun(),
    programId: programId == null ? this.programId : programId(),
    jenis: jenis == null ? this.jenis : jenis(),
    peran: peran == null ? this.peran : peran(),
    status: status == null ? this.status : status(),
    belumMendaftar: belumMendaftar ?? this.belumMendaftar,
    jenjang: jenjang == null ? this.jenjang : jenjang(),
    jenisKelamin: jenisKelamin == null ? this.jenisKelamin : jenisKelamin(),
    adaFoto: adaFoto == null ? this.adaFoto : adaFoto(),
  );

  FilterPengguna denganCari(String v) => _ganti(cari: v);
  FilterPengguna denganPeranAkun(Peran? v) => _ganti(peranAkun: () => v);
  FilterPengguna denganJenjang(String? v) => _ganti(jenjang: () => v);
  FilterPengguna denganJenisKelamin(String? v) => _ganti(jenisKelamin: () => v);
  FilterPengguna denganAdaFoto(bool? v) => _ganti(adaFoto: () => v);
  FilterPengguna denganStatus(StatusPendaftar? v) => statusTersedia ? _ganti(status: () => v) : this;
  FilterPengguna denganPeran(PeranProgram? v) {
    if (v == null) return _ganti(peran: () => null);
    if (!peranTersedia) return this;
    return _ganti(peran: () => v, jenis: () => JenisProgram.bimbel);
  }

  /// Lingkup satu program. Jenis mengikuti program; peran dihapus bila program itu seminar.
  FilterPengguna denganProgram(ProgramBimbel p) => _ganti(
    programId: () => p.id,
    jenis: () => p.jenis,
    peran: () => p.jenis == JenisProgram.bimbel ? peran : null,
    belumMendaftar: false,
  );

  /// Lingkup semua program satu jenis, atau semua program bila [j] null. Peran tetap hanya bila lingkupnya bimbel.
  FilterPengguna denganJenis(JenisProgram? j) => _ganti(
    programId: () => null,
    jenis: () => j,
    peran: () => j == JenisProgram.bimbel ? peran : null,
    belumMendaftar: false,
  );

  /// Lingkup akun yang belum mendaftar program apa pun; filter pendaftaran lain dikosongkan.
  FilterPengguna denganBelumMendaftar() =>
      _ganti(programId: () => null, jenis: () => null, peran: () => null, status: () => null, belumMendaftar: true);

  /// Hapus semua filter kecuali [cari].
  FilterPengguna get kosong => FilterPengguna(cari: cari);

  /// Pendaftaran [d] memenuhi semua filter pendaftaran.
  bool pendaftaranCocok(PendaftaranPengguna d) =>
      (programId == null || d.programId == programId) &&
      (jenis == null || d.jenis == jenis) &&
      (peran == null || d.peran == peran) &&
      (status == null || d.status == status);

  bool akunCocok(Pengguna p) =>
      (peranAkun == null || p.peran == peranAkun) &&
      _pilihanCocok(jenjang, p.jenjang, Kontrak.daftarJenjang) &&
      _pilihanCocok(jenisKelamin, p.jenisKelamin, Kontrak.daftarJenisKelamin) &&
      (adaFoto == null || p.adaFoto == adaFoto) &&
      cocokCariAkun(p, cari);

  bool cocok(BarisPengguna b) =>
      akunCocok(b.pengguna) &&
      (belumMendaftar ? b.pendaftaran.isEmpty : !adaFilterPendaftaran || b.pendaftaran.any(pendaftaranCocok));

  /// Pendaftaran [b] yang ikut ditampilkan dan diekspor: yang cocok filter pendaftaran, atau semuanya bila tidak ada.
  List<PendaftaranPengguna> pendaftaranTampil(BarisPengguna b) => adaFilterPendaftaran ? b.pendaftaran.where(pendaftaranCocok).toList() : b.pendaftaran;

  List<BarisPengguna> terapkan(List<BarisPengguna> semua) => semua.where(cocok).toList();

  /// Banyak akun di [semua] yang cocok dengan filter ini. Untuk angka di tiap pilihan filter: panggil pada filter yang
  /// sudah diganti satu pilihannya, dengan [semua] yang sudah disaring kata cari (lihat [tanpaCari]).
  int hitung(List<BarisPengguna> semua) => semua.where(cocok).length;

  /// Filter yang sama tanpa kata cari, untuk menghitung angka pilihan pada daftar yang sudah dicari sekali.
  FilterPengguna get tanpaCari => _ganti(cari: '');
}
