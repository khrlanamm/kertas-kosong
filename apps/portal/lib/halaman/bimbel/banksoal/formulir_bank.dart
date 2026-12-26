import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_bank.dart';
import '../../../widget/editor_konten.dart';
import '../../admin/editor_soal.dart' show FormulirSoal, KontrolSoal;

/// Keadaan formulir butir bank: isi soal ([soal], dipakai bersama editor tryout) ditambah bacaan, kelompok, dan tingkat yang
/// hanya ada di bank. Pemilik wajib memanggil [dispose].
class KontrolBank extends ChangeNotifier {
  KontrolBank() {
    soal.addListener(notifyListeners);
  }

  final soal = KontrolSoal();
  final judulBacaan = TextEditingController();
  final teksBacaan = TextEditingController();
  final kelompok = TextEditingController();
  final tingkat = TextEditingController();

  /// Ada perubahan sejak dimuat atau terakhir disimpan.
  bool get berubah => soal.berubah;

  /// Lihat [KontrolSoal.mengunggah]; gambar di bacaan ikut dihitung.
  bool get mengunggah => soal.mengunggah;

  /// Tandai berubah dan beri tahu pendengar.
  void tandai() => soal.tandai();

  void siapkanBaru() => soal.siapkanBaru();

  /// Isi dari butir yang sudah ada tanpa menandai perubahan.
  void isiDari(SoalBank b) {
    soal.isiDari(b.soal);
    judulBacaan.text = b.stimulus?.judul ?? '';
    teksBacaan.text = b.stimulus?.teks ?? '';
    kelompok.text = b.kelompok;
    tingkat.text = b.tingkat;
  }

  /// Bacaan dan kelompok dari soal lain, untuk soal baru dengan bacaan yang sama. Tidak menandai perubahan.
  void isiBacaanDari(SoalBank b) {
    judulBacaan.text = b.stimulus?.judul ?? '';
    teksBacaan.text = b.stimulus?.teks ?? '';
    kelompok.text = b.kelompok;
  }

  /// Butir dari isi formulir. [mapel] ditentukan pemilik; bacaan kosong menjadi null.
  SoalBank bentuk({String id = '', required String mapel, StatusBank status = StatusBank.draf, String? penulisUid, String penulisNama = '', String? programId}) {
    final judul = judulBacaan.text.trim();
    final teks = teksBacaan.text.trim();
    return SoalBank(
      id: id,
      soal: soal.bentuk(id: id, subtesId: mapel, urutan: 0),
      status: status,
      stimulus: judul.isEmpty && teks.isEmpty ? null : StimulusBank(judul: judul, teks: teks),
      kelompok: kelompok.text.trim(),
      tingkat: tingkat.text.trim(),
      penulisUid: penulisUid,
      penulisNama: penulisNama,
      programId: programId,
    );
  }

  @override
  void dispose() {
    soal.removeListener(notifyListeners);
    soal.dispose();
    for (final c in [judulBacaan, teksBacaan, kelompok, tingkat]) {
      c.dispose();
    }
    super.dispose();
  }
}

/// Formulir butir bank: formulir soal bersama ditambah bacaan, kelompok, dan tingkat.
class FormulirBank extends StatelessWidget {
  const FormulirBank({super.key, required this.kontrol, this.unggah, this.periksaGambar, this.pemilihGambar});

  final KontrolBank kontrol;
  final UnggahGambar? unggah;
  final PeriksaGambar? periksaGambar;
  final PemilihGambar? pemilihGambar;

  @override
  Widget build(BuildContext context) {
    final judulBagian = Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    final bacaan = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Bacaan (opsional)', style: judulBagian),
        const SizedBox(height: 4),
        Text('Isi bila soal ini memakai teks bacaan, tabel, atau gambar pendukung.', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        TextField(
          controller: kontrol.judulBacaan,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Judul bacaan'),
          onChanged: (_) => kontrol.tandai(),
        ),
        const SizedBox(height: 8),
        EditorKonten(
          controller: kontrol.teksBacaan,
          label: 'Isi bacaan',
          minBaris: 5,
          onChanged: kontrol.tandai,
          onUnggah: kontrol.soal.catatUnggahan,
          unggah: unggah,
          periksa: periksaGambar,
          pemilih: pemilihGambar,
          sasaranBesar: true,
        ),
      ],
    );
    final tambahan = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Pengelompokan', style: judulBagian),
        const SizedBox(height: 8),
        TextField(
          controller: kontrol.kelompok,
          maxLength: 100,
          decoration: const InputDecoration(
            labelText: 'Kelompok (opsional)',
            helperText: 'Beri nama yang sama untuk soal yang memakai bacaan yang sama.',
            helperMaxLines: 3,
          ),
          onChanged: (_) => kontrol.tandai(),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: kontrol.tingkat,
          maxLength: 50,
          decoration: const InputDecoration(labelText: 'Tingkat kesulitan (opsional)', helperText: 'Contoh: mudah, sedang, sulit.'),
          onChanged: (_) => kontrol.tandai(),
        ),
      ],
    );
    return FormulirSoal(
      kontrol: kontrol.soal,
      bagianBacaan: bacaan,
      bagianTambahan: tambahan,
      labelPembahasan: 'Pembahasan',
      unggah: unggah,
      periksaGambar: periksaGambar,
      pemilihGambar: pemilihGambar,
      sasaranBesar: true,
    );
  }
}
