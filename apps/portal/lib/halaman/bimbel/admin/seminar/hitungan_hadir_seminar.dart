// Hitungan, saringan, dan CSV daftar hadir seminar (langkah Absen editor dan layar QR seminar). Murni: tanpa Flutter dan
// tanpa jam. Hanya pendaftar `diterima` yang dihitung hadir; pendaftar `menunggu` tampil di daftar belum hadir dengan
// petunjuk untuk menerimanya dulu.

import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_presensi.dart' show CaraHadir;
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../util/csv.dart';
import '../../../../util/waktu.dart';
import '../pendaftar/saring.dart';

/// Saringan daftar hadir seminar.
enum SaringanHadir {
  belum('Belum hadir'),
  sudah('Sudah hadir');

  const SaringanHadir(this.label);

  final String label;
}

/// Pendaftar ini dihitung hadir: diterima dan punya catatan hadir.
bool sudahHadir(PendaftarProgram d) => d.status == StatusPendaftar.diterima && d.hadir != null;

/// Hitungan hadir seminar dari pendaftar aktif.
class HitunganHadirSeminar {
  const HitunganHadirSeminar({this.diterima = 0, this.hadir = 0, this.qr = 0, this.kode = 0, this.manual = 0, this.menunggu = 0});

  /// Pendaftar diterima (penyebut "X dari Y").
  final int diterima;

  /// Pendaftar diterima yang sudah hadir.
  final int hadir;
  final int qr;
  final int kode;

  /// Dicatat admin.
  final int manual;

  /// Pendaftar yang masih menunggu keputusan (belum bisa ditandai hadir).
  final int menunggu;

  /// Pendaftar diterima yang belum hadir.
  int get belum => diterima - hadir;

  /// Jumlah hadir lewat [cara].
  int lewat(CaraHadir cara) => switch (cara) {
    CaraHadir.qr => qr,
    CaraHadir.kode => kode,
    CaraHadir.manual => manual,
  };

  @override
  bool operator ==(Object other) =>
      other is HitunganHadirSeminar &&
      other.diterima == diterima &&
      other.hadir == hadir &&
      other.qr == qr &&
      other.kode == kode &&
      other.manual == manual &&
      other.menunggu == menunggu;

  @override
  int get hashCode => Object.hash(diterima, hadir, qr, kode, manual, menunggu);

  @override
  String toString() => 'HitunganHadirSeminar(diterima: $diterima, hadir: $hadir, qr: $qr, kode: $kode, manual: $manual, menunggu: $menunggu)';
}

HitunganHadirSeminar hitungHadirSeminar(Iterable<PendaftarProgram> daftar) {
  var diterima = 0, hadir = 0, qr = 0, kode = 0, manual = 0, menunggu = 0;
  for (final d in daftar) {
    if (d.status == StatusPendaftar.menunggu) menunggu++;
    if (d.status != StatusPendaftar.diterima) continue;
    diterima++;
    final h = d.hadir;
    if (h == null) continue;
    hadir++;
    switch (h.cara) {
      case CaraHadir.qr:
        qr++;
      case CaraHadir.kode:
        kode++;
      case CaraHadir.manual:
        manual++;
    }
  }
  return HitunganHadirSeminar(diterima: diterima, hadir: hadir, qr: qr, kode: kode, manual: manual, menunggu: menunggu);
}

/// Kalimat utama statistik, mis. "12 dari 40 peserta sudah hadir".
String teksHadirDari(HitunganHadirSeminar h) => '${h.hadir} dari ${h.diterima} peserta sudah hadir';

int _nama(PendaftarProgram a, PendaftarProgram b) {
  final c = a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
  return c != 0 ? c : a.uid.compareTo(b.uid);
}

/// Baris daftar hadir seminar untuk [saringan], dicari dengan [cari] (nama, email, atau sekolah; lihat `cocokCari`).
/// - [SaringanHadir.belum]: `utama` berisi pendaftar diterima yang belum hadir, dan `menunggu` pendaftar yang masih
///   menunggu keputusan; keduanya urut nama.
/// - [SaringanHadir.sudah]: `utama` berisi yang sudah hadir, terbaru dulu; `menunggu` kosong.
({List<PendaftarProgram> utama, List<PendaftarProgram> menunggu}) saringHadirSeminar(
  Iterable<PendaftarProgram> semua, {
  required SaringanHadir saringan,
  String cari = '',
}) {
  final cocok = [for (final d in semua) if (cocokCari(d, cari)) d];
  if (saringan == SaringanHadir.sudah) {
    final hadir = [for (final d in cocok) if (sudahHadir(d)) d]
      ..sort((a, b) {
        final c = b.hadir!.waktu.compareTo(a.hadir!.waktu);
        return c != 0 ? c : _nama(a, b);
      });
    return (utama: hadir, menunggu: const <PendaftarProgram>[]);
  }
  final belum = [for (final d in cocok) if (d.status == StatusPendaftar.diterima && d.hadir == null) d]..sort(_nama);
  final menunggu = [for (final d in cocok) if (d.status == StatusPendaftar.menunggu) d]..sort(_nama);
  return (utama: belum, menunggu: menunggu);
}

/// Isi CSV daftar hadir seminar: semua pendaftar aktif urut nama. Tujuh kolom pertama adalah kehadiran (status, hadir atau
/// tidak, jam hadir WIB, caranya; hanya pendaftar diterima yang bisa tercatat hadir), disusul data pendaftaran dan jawaban
/// yang sama dengan CSV pendaftar. Memuat data pribadi.
String csvHadirSeminar(Iterable<PendaftarProgram> daftar, {required ProgramBimbel program}) {
  final urut = [...daftar]..sort(_nama);
  final lain = <KolomCsv>[
    ...kolomProfilCsv,
    ...kolomPendaftaranCsv(program, PeranProgram.peserta),
    ...kolomJawabanCsv(urut, program.aturan(PeranProgram.peserta).pertanyaan),
  ];
  return barisCsv([
    ['Nama', 'Email', 'Sekolah atau kampus', 'Status pendaftaran', 'Hadir', 'Waktu hadir', 'Cara hadir', for (final k in lain) k.judul],
    for (final d in urut)
      [
        d.nama,
        d.email,
        sekolahAtauKampus(d),
        d.status.label,
        sudahHadir(d) ? 'Ya' : 'Tidak',
        sudahHadir(d) ? formatTanggalSingkat(d.hadir!.waktu) : '',
        sudahHadir(d) ? d.hadir!.cara.label : '',
        for (final k in lain) k.isi(d),
      ],
  ]);
}

/// Nama berkas CSV daftar hadir: huruf kecil, angka, dan tanda hubung, mis. `hadir-seminar-contoh.csv`.
String namaBerkasHadirSeminar(String judul) {
  final dasar = judul.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return 'hadir-${dasar.isEmpty ? 'seminar' : dasar}.csv'.toLowerCase();
}
