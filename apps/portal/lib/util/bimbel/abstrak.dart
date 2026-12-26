import '../../data/bimbel/model_kelas.dart';
import '../../data/bimbel/model_program.dart';

// Syarat dan batas waktu kirim abstrak (kontrak 8.7 `kirim`), dipakai kartu abstrak di halaman pertemuan, kartu "Kelas yang bisa
// kamu kejar" di beranda, dan daftar tinjauan fasilitator. Murni: waktunya (jam server) dioper pemanggil, tanpa jam perangkat dan
// tanpa Flutter.

/// Batas terakhir kirim abstrak: `selesai` + `poin.abstrakHari` hari, atau saat program berakhir bila itu lebih dulu. Null bila
/// pertemuan belum punya jam selesai.
DateTime? batasKirimAbstrak(ProgramBimbel program, Pertemuan pertemuan) {
  final batas = pertemuan.selesai?.add(Duration(days: program.poin.abstrakHari));
  final berakhir = program.berakhir;
  return batas != null && berakhir != null && berakhir.isBefore(batas) ? berakhir : batas;
}

/// Abstrak [pertemuan] tidak bisa dikirim atau diperbaiki lagi oleh siapa pun: batasnya lewat atau programnya berakhir.
bool batasAbstrakLewat(ProgramBimbel program, Pertemuan pertemuan, DateTime sekarang) =>
    !program.aktif(sekarang) || (batasKirimAbstrak(program, pertemuan)?.isBefore(sekarang) ?? false);

/// Kenapa abstrak tidak bisa dikirim atau dikirim ulang. Urutannya dari yang paling menetap, jadi [rekamanKosong] berarti semua
/// syarat lain sudah terpenuhi.
enum SebabTidakBisaKirim { kelasLain, sudahHadir, programBerakhir, batasLewat, belumSelesai, rekamanKosong }

/// Null bila peserta kelas [kelas] boleh mengirim abstrak untuk [pertemuan], atau mengirim ulang yang belum diterima: pertemuan
/// kelasnya sendiri, belum ada absen untuk pertemuan itu, program masih aktif, belum lewat [batasKirimAbstrak], pertemuan sudah
/// selesai, dan `linkRekaman` terisi (menurut [sekarang]). [pertemuanDihadiri] = id pertemuan yang sudah diabsen akun ini.
SebabTidakBisaKirim? alasanTidakBisaKirim({
  required ProgramBimbel program,
  required String? kelas,
  required Pertemuan pertemuan,
  required Iterable<String> pertemuanDihadiri,
  required DateTime sekarang,
}) {
  if (kelas == null || kelas != pertemuan.kelas) return SebabTidakBisaKirim.kelasLain;
  if (pertemuanDihadiri.contains(pertemuan.id)) return SebabTidakBisaKirim.sudahHadir;
  if (!program.aktif(sekarang)) return SebabTidakBisaKirim.programBerakhir;
  if (batasAbstrakLewat(program, pertemuan, sekarang)) return SebabTidakBisaKirim.batasLewat;
  final selesai = pertemuan.selesai;
  if (selesai == null || sekarang.isBefore(selesai)) return SebabTidakBisaKirim.belumSelesai;
  return pertemuan.adaRekaman ? null : SebabTidakBisaKirim.rekamanKosong;
}

/// [alasanTidakBisaKirim] tidak menemukan halangan.
bool bolehKirimAbstrak({
  required ProgramBimbel program,
  required String? kelas,
  required Pertemuan pertemuan,
  required Iterable<String> pertemuanDihadiri,
  required DateTime sekarang,
}) =>
    alasanTidakBisaKirim(program: program, kelas: kelas, pertemuan: pertemuan, pertemuanDihadiri: pertemuanDihadiri, sekarang: sekarang) == null;
