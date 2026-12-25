import 'package:material_ui/material_ui.dart' show BuildContext;

import '../../../../data/bimbel/model_program.dart';
import '../../../../util/waktu.dart';
import '../../../../widget/umum.dart' show konfirmasi;
import 'penyedia_daftar.dart';

/// Apakah orang yang membatalkan (atau menghapus) pendaftarannya sebagai [peran] masih bisa mendaftar lagi, dalam satu kalimat untuk
/// dialog konfirmasinya. Sesudah batal ia dihitung sebagai pendaftar baru, jadi kuota ikut menentukan. [program] null bila tidak terbaca.
String teksDaftarLagi(ProgramBimbel? program, PeranProgram peran, DateTime sekarang) {
  const ditutup = 'Pendaftaran sudah ditutup, jadi kamu tidak bisa mendaftar lagi di program ini.';
  if (program == null) return 'Kamu bisa mendaftar lagi hanya selama pendaftaran masih dibuka.';
  if (!program.terbit || !program.aktif(sekarang)) return ditutup;
  return switch (keadaanPeran(program, peran, sekarang)) {
    KeadaanPeran.dibuka => 'Kamu bisa mendaftar lagi sampai ${formatTanggalSingkat(program.aturan(peran).tutup!)}.',
    KeadaanPeran.penuh => 'Kuota sudah penuh, jadi tempatmu bisa langsung diisi orang lain.',
    KeadaanPeran.ditutup => ditutup,
    KeadaanPeran.belumBuka || KeadaanPeran.belumDiatur => 'Pendaftaran sedang tidak dibuka, jadi kamu belum bisa mendaftar lagi.',
  };
}

/// Dialog **Batalkan pendaftaran?** di beranda dan halaman program: apa yang ikut terhapus, dan apakah masih bisa mendaftar lagi.
Future<bool> konfirmasiBatalDaftar(
  BuildContext context, {
  required ProgramBimbel? program,
  required PeranProgram peran,
  required DateTime sekarang,
}) => konfirmasi(
  context,
  judul: 'Batalkan pendaftaran?',
  isi: 'Pendaftaranmu beserta jawaban dan berkas yang sudah kamu kirim akan dihapus. ${teksDaftarLagi(program, peran, sekarang)}',
  ya: 'Ya, batalkan',
  tidak: 'Tidak',
  bahaya: true,
);
