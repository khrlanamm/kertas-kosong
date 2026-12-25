import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/util/bimbel/sebutan_id.dart';

const _program = ProgramBimbel(
  id: 'p',
  kelas: ['A', 'B'],
  mapel: [
    Mapel(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU'),
    Mapel(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK'),
    Mapel(id: 'lbe', nama: 'Literasi Bahasa Inggris', singkatan: 'LBE'),
    Mapel(id: 'mtk', nama: 'Matematika'),
  ],
  fase: [Fase(no: 1, nama: 'Fase 1'), Fase(no: 2, nama: 'Simulasi'), Fase(no: 10, nama: 'Fase 10')],
);

void main() {
  String ramah(String pesan) => pesanRamah(pesan, _program);

  test('daftar slot memakai singkatan mapel dan kelasnya', () {
    expect(ramah('2 slot belum punya tentor: A_pu, B_pu.'), '2 slot belum punya tentor: PU kelas A, PU kelas B.');
    expect(ramah('Budi ditempatkan di 2 slot (A_pu, B_mtk).'), 'Budi ditempatkan di 2 slot (PU kelas A, Matematika kelas B).');
  });

  test('daftar pertemuan menyebut nama fasenya, atau nomornya bila fasenya tidak ada lagi', () {
    expect(
      ramah('14 pertemuan fase 1 belum punya tautan Meet: A_lbe_1, B_pu_2, A_pu_3 dan 11 lainnya.'),
      '14 pertemuan fase 1 belum punya tautan Meet: LBE kelas A Fase 1, PU kelas B Simulasi, PU kelas A fase 3 dan 11 lainnya.',
    );
    expect(ramah('1 pertemuan terjadwal: A_pu_10.'), '1 pertemuan terjadwal: PU kelas A Fase 10.');
  });

  test('kata Slot atau Pertemuan tepat sebelum id ikut dibuang', () {
    expect(ramah('Slot A_pu tidak bisa dihapus karena masih punya tentor atau fasilitator.'), 'PU kelas A tidak bisa dihapus karena masih punya tentor atau fasilitator.');
    expect(ramah('Dikeluarkan dari slot A_pu, B_pu.'), 'Dikeluarkan dari PU kelas A, PU kelas B.');
    expect(ramah('Pertemuan A_lbe_1 tidak bisa dihapus karena sudah punya data.'), 'LBE kelas A Fase 1 tidak bisa dihapus karena sudah punya data.');
  });

  test('id mapel dalam kurung dan di awal kalimat ikut diganti', () {
    expect(ramah('Eka memegang 2 mapel (pk, pu); biasanya satu fasilitator untuk satu mapel.'), 'Eka memegang 2 mapel (PK, PU); biasanya satu fasilitator untuk satu mapel.');
    expect(ramah('pk bukan pilihan mapel Citra.'), 'PK bukan pilihan mapel Citra.');
  });

  test('mapel yang tidak dikenal dan teks biasa tidak berubah', () {
    for (final pesan in [
      'Slot A_kim belum punya tentor.',
      'Pertemuan A_kim_1 tidak bisa dihapus karena sudah punya data.',
      'Eka memegang 2 mapel (kim, pu); biasanya satu fasilitator untuk satu mapel.',
      'kim bukan pilihan mapel Citra.',
      'Slot atau pertemuan belum sesuai struktur. Tekan Selaraskan pertemuan di langkah Struktur.',
      'Pertemuan belum dibuat dari struktur program.',
      'Panduan untuk peserta belum diisi.',
    ]) {
      expect(ramah(pesan), pesan);
    }
  });
}
