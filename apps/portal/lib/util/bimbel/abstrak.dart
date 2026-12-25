import '../../data/bimbel/model_kelas.dart';
import '../../data/bimbel/model_program.dart';

// Syarat dan batas waktu kirim abstrak (kontrak 8.7 `kirim`), dipakai kartu abstrak di halaman pertemuan dan kartu "Kelas yang bisa
// kamu kejar" di beranda. Murni: waktunya (jam server) dioper pemanggil, tanpa jam perangkat dan tanpa Flutter.

/// Batas terakhir kirim abstrak: `selesai` + `poin.abstrakHari` hari; null bila pertemuan belum punya jam selesai.
DateTime? batasKirimAbstrak(ProgramBimbel program, Pertemuan pertemuan) => pertemuan.selesai?.add(Duration(days: program.poin.abstrakHari));

/// Peserta kelas [kelas] boleh mengirim abstrak untuk [pertemuan], atau mengirim ulang yang belum diterima: pertemuan kelasnya sendiri,
/// program masih aktif, pertemuan sudah selesai, `linkRekaman` terisi, belum ada absen untuk pertemuan itu, dan masih dalam
/// `poin.abstrakHari` hari sejak `selesai` (menurut [sekarang]). [pertemuanDihadiri] = id pertemuan yang sudah diabsen akun ini.
bool bolehKirimAbstrak({
  required ProgramBimbel program,
  required String? kelas,
  required Pertemuan pertemuan,
  required Iterable<String> pertemuanDihadiri,
  required DateTime sekarang,
}) {
  if (kelas == null || kelas != pertemuan.kelas) return false;
  if (!program.aktif(sekarang)) return false;
  final selesai = pertemuan.selesai;
  if (selesai == null || sekarang.isBefore(selesai)) return false;
  if (!pertemuan.adaRekaman) return false;
  if (pertemuanDihadiri.contains(pertemuan.id)) return false;
  return !sekarang.isAfter(batasKirimAbstrak(program, pertemuan)!);
}
