import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_presensi.dart' show KodeAbsen;
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../layanan/bimbel/fungsi_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart' show HasilBukaAbsen;

// Sumber absen layar QR: satu pertemuan bimbel atau satu seminar. Layar QR bimbel dan seminar memakai logika kode yang sama
// (lihat `kendali_qr_absen.dart`); yang berbeda hanya dokumen yang memuat keadaan absen dan callable buka, tutup, dan kode.

/// Keadaan absen menurut dokumen yang dipantau layar: dokumen pertemuan bimbel, atau cermin absen di dokumen program seminar.
class CerminAbsen {
  const CerminAbsen({required this.dibuka, required this.sampai, required this.bukaKe});

  CerminAbsen.pertemuan(Pertemuan p) : this(dibuka: p.absenDibuka, sampai: p.absenSampai, bukaKe: p.bukaKe);

  /// Cermin absen seminar di dokumen program (hanya ditulis server).
  CerminAbsen.seminar(ProgramBimbel p) : this(dibuka: p.absenDibuka, sampai: p.absenSampai, bukaKe: p.bukaKe);

  final bool dibuka;
  final DateTime? sampai;

  /// Berapa kali absen dibuka (0 = belum pernah).
  final int bukaKe;

  /// Terbuka pada [sekarang]: dibuka dan [sekarang] sebelum [sampai]. [sampai] yang lewat atau null berarti tertutup.
  bool terbukaPada(DateTime sekarang) {
    final s = sampai;
    return dibuka && s != null && sekarang.isBefore(s);
  }
}

/// Hasil terakhir `buka` atau `tutup` yang sudah berhasil tetapi belum tercermin di stream dokumen.
class AbsenLokal {
  const AbsenLokal({required this.bukaKe, required this.terbuka, this.sampai});

  final int bukaKe;
  final bool terbuka;
  final DateTime? sampai;
}

/// Hasil buka atau tutup lokal [l] belum tercermin di dokumen [c].
/// - Buka: belum, selama `bukaKe` dokumen lebih kecil. `bukaKe` yang sama atau lebih besar berarti pembukaan itu sudah
///   terlihat, jadi `dibuka == false` di sana berarti sudah ditutup sesudahnya (mis. dari perangkat lain).
/// - Tutup: belum, selama `bukaKe` dokumen lebih kecil, atau sama tetapi dokumen masih dibuka.
bool lokalBelumTersusul(CerminAbsen c, AbsenLokal l) => c.bukaKe < l.bukaKe || (c.bukaKe == l.bukaKe && !l.terbuka && c.dibuka);

/// Keadaan absen yang berlaku pada [sekarang]: dokumen [c], kecuali hasil buka atau tutup terbaru [lokal] belum sampai di
/// stream. [lokal] di hasil null berarti dokumen sudah menyusul: pemanggil membuang hasil lokalnya, karena sejak itu
/// dokumen yang benar, termasuk bila ditutup dari perangkat lain.
({bool terbuka, int bukaKe, AbsenLokal? lokal}) keadaanAbsen(CerminAbsen c, AbsenLokal? lokal, DateTime sekarang) {
  if (lokal != null && lokalBelumTersusul(c, lokal)) {
    final sampai = lokal.sampai;
    return (terbuka: lokal.terbuka && (sampai == null || sekarang.isBefore(sampai)), bukaKe: lokal.bukaKe, lokal: lokal);
  }
  return (terbuka: c.terbukaPada(sekarang), bukaKe: c.bukaKe, lokal: null);
}

/// Batas absen untuk ditampilkan: dari hasil buka lokal selama dokumen belum menyusul pembukaan itu, selain itu dari dokumen.
DateTime? sampaiAbsen(CerminAbsen c, AbsenLokal? l, int bukaKe) {
  if (l != null && l.bukaKe == bukaKe && l.terbuka && c.bukaKe < l.bukaKe) return l.sampai;
  return c.sampai;
}

/// Tempat absen dibuka, ditutup, dan kodenya diambil: satu pertemuan bimbel ([SumberAbsenPertemuan]) atau satu seminar
/// ([SumberAbsenSeminar], tanpa pertemuan).
sealed class SumberAbsen {
  const SumberAbsen(this.programId);

  final String programId;

  /// Pertemuan; null untuk seminar (URL QR tanpa `s`).
  String? get pertemuanId;

  /// Kata untuk teks layar: "absensi" (pertemuan bimbel) atau "absen" (seminar), mis. "Tutup absensi?".
  String get kata;

  /// Daftar kode QR dan 6 digit untuk jendela sekarang dan berikutnya.
  Future<KodeAbsen> ambilKode(FungsiBimbel f) => f.kodeAbsen(programId, pertemuanId);

  /// Buka absen, atau putar rahasianya bila [rotasi].
  Future<HasilBukaAbsen> buka(FungsiBimbel f, {required bool rotasi});

  /// Tutup absen (idempoten).
  Future<void> tutup(FungsiBimbel f);
}

class SumberAbsenPertemuan extends SumberAbsen {
  const SumberAbsenPertemuan(super.programId, this.pertemuanId);

  @override
  final String pertemuanId;

  @override
  String get kata => 'absensi';

  @override
  Future<HasilBukaAbsen> buka(FungsiBimbel f, {required bool rotasi}) => f.bukaAbsen(programId, pertemuanId, rotasi: rotasi ? true : null);

  @override
  Future<void> tutup(FungsiBimbel f) => f.tutupAbsen(programId, pertemuanId);
}

class SumberAbsenSeminar extends SumberAbsen {
  const SumberAbsenSeminar(super.programId);

  @override
  String? get pertemuanId => null;

  @override
  String get kata => 'absen';

  @override
  Future<HasilBukaAbsen> buka(FungsiBimbel f, {required bool rotasi}) => f.bukaAbsenSeminar(programId: programId, rotasi: rotasi ? true : null);

  @override
  Future<void> tutup(FungsiBimbel f) => f.tutupAbsenSeminar(programId);
}
