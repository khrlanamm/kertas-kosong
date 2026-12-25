import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/daftar/form/batal_daftar.dart';

import 'bantu_daftar.dart';

// Akibat membatalkan pendaftaran: apakah orangnya masih bisa mendaftar lagi. Sesudah batal ia dihitung sebagai pendaftar baru, jadi
// kuota ikut menentukan. Program contoh: pendaftaran peserta 5 Januari sampai 20 Februari 2027 pukul 23.59 WIB, kuota 200.

const String _ditutup = 'Pendaftaran sudah ditutup, jadi kamu tidak bisa mendaftar lagi di program ini.';
const String _belumDibuka = 'Pendaftaran sedang tidak dibuka, jadi kamu belum bisa mendaftar lagi.';

void main() {
  setUpAll(siapkanLokal);

  final tutup = programDaftar().aturan(PeranProgram.peserta).tutup!;

  for (final (nama, program, waktu, teks) in <(String, ProgramBimbel?, DateTime, String)>[
    ('dibuka', programDaftar(), waktuBuka, 'Kamu bisa mendaftar lagi sampai 20 Feb 2027, 23.59 WIB.'),
    ('sedetik sebelum tutup', programDaftar(), tutup.subtract(const Duration(seconds: 1)), 'Kamu bisa mendaftar lagi sampai 20 Feb 2027, 23.59 WIB.'),
    ('tepat pada jam tutup', programDaftar(), tutup, _ditutup),
    ('sesudah tutup', programDaftar(), waktuSesudahTutup, _ditutup),
    ('kuota penuh', programDaftar(timpa: {'jumlahPendaftar': 200}), waktuBuka, 'Kuota sudah penuh, jadi tempatmu bisa langsung diisi orang lain.'),
    ('kuota penuh dan sudah ditutup', programDaftar(timpa: {'jumlahPendaftar': 200}), waktuSesudahTutup, _ditutup),
    ('belum dibuka', programDaftar(), waktuSebelumBuka, _belumDibuka),
    ('periode dikosongkan panitia', programDaftar(timpa: {'buka': null, 'tutup': null}), waktuBuka, _belumDibuka),
    ('program selesai', programDaftar(timpa: {'status': 'selesai'}), waktuBuka, _ditutup),
    ('lewat batas berakhir', programDaftar(timpa: {'berakhir': waktuBuka}), waktuBuka, _ditutup),
    ('program tidak terbaca', null, waktuBuka, 'Kamu bisa mendaftar lagi hanya selama pendaftaran masih dibuka.'),
  ]) {
    test('teksDaftarLagi: $nama', () => expect(teksDaftarLagi(program, PeranProgram.peserta, waktu), teks));
  }

  test('teksDaftarLagi mengikuti periode perannya sendiri', () {
    final p = programJendela(tutupTentor: DateTime.utc(2027, 1, 20, 1));
    expect(teksDaftarLagi(p, PeranProgram.tentor, waktuBuka), _ditutup);
    expect(teksDaftarLagi(p, PeranProgram.fasilitator, waktuBuka), 'Kamu bisa mendaftar lagi sampai 20 Feb 2027, 23.59 WIB.');
  });
}
