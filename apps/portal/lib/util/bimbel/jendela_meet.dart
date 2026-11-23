import '../../data/bimbel/model_kelas.dart';

// Satu-satunya aturan jendela Meet, dipakai beranda peserta, jadwal, dan halaman pertemuan. Murni: waktunya (jam server)
// dioper pemanggil, tanpa jam perangkat dan tanpa Flutter.
//
// Aturan (rencana induk "Meet aktif 15 menit sebelum mulai"): Meet aktif dari `mulai - 15 menit` (termasuk) sampai `selesai`
// (tidak termasuk). Yang menentukan hanya jadwal. Absen yang dibuka lagi sesudah `selesai` TIDAK membuka Meet lagi:
// kelasnya sudah bubar, dan absen susulan dikerjakan lewat kode atau QR, bukan lewat rapat.

/// Tombol Meet aktif mulai sekian menit sebelum kelas dimulai.
const Duration jendelaMeetSebelum = Duration(minutes: 15);

/// Posisi sebuah waktu terhadap jendela Meet satu pertemuan.
enum JendelaMeet {
  /// Jadwal belum lengkap (`mulai` atau `selesai` kosong): jendelanya tidak bisa dihitung.
  tanpaJadwal,

  /// Sebelum `mulai - 15 menit`.
  belumDibuka,

  /// Dari `mulai - 15 menit` sampai sebelum `selesai`.
  terbuka,

  /// `selesai` atau sesudahnya, walau absen dibuka lagi.
  selesai,
}

/// Awal jendela Meet (`mulai - 15 menit`), atau null tanpa jadwal.
DateTime? awalMeet(Pertemuan p) => p.mulai?.subtract(jendelaMeetSebelum);

/// Posisi [sekarang] terhadap jendela Meet [p].
JendelaMeet jendelaMeet(Pertemuan p, DateTime sekarang) {
  final awal = awalMeet(p);
  final akhir = p.selesai;
  if (awal == null || akhir == null) return JendelaMeet.tanpaJadwal;
  if (sekarang.isBefore(awal)) return JendelaMeet.belumDibuka;
  return sekarang.isBefore(akhir) ? JendelaMeet.terbuka : JendelaMeet.selesai;
}

/// Tombol Meet boleh dipakai: [sekarang] ada di dalam jendela Meet [p].
bool meetAktif(Pertemuan p, DateTime sekarang) => jendelaMeet(p, sekarang) == JendelaMeet.terbuka;
