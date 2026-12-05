import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/validasi.dart' show hitungKarakterTeks;
import 'isian_form.dart';
import 'kolom.dart';

/// Bagian-bagian isian khusus program di formulir pendaftaran (surat motivasi, kuliah, pertanyaan panitia). Data akun tidak
/// diisi di sini (lihat `ringkasan_akun.dart`). Semuanya stateless: keadaan ada di [IsianForm], dan perubahan memanggil
/// `ubah(...)` supaya layar membangun ulang dan draf tersimpan.

const double _jarak = Jarak.s3;

/// Surat motivasi 100-3000 karakter dengan penghitung.
class BagianMotivasi extends StatelessWidget {
  const BagianMotivasi({super.key, required this.isian, required this.nonaktif});

  final IsianForm isian;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    final n = hitungKarakterTeks(isian.motivasi.text);
    final cukup = n >= Kontrak.batasSuratMotivasiMin && n <= Kontrak.batasSuratMotivasiMaks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(
          BagianForm.motivasi.judul,
          keterangan: 'Ceritakan kenapa kamu ingin ikut dan apa yang ingin kamu capai. Tulis dengan kata-katamu sendiri.',
        ),
        kolomTeks(
          kunci: const ValueKey('isian-motivasi'),
          controller: isian.motivasi,
          label: 'Surat motivasi',
          minBaris: 6,
          maksBaris: 14,
          validator: (_) => isian.cekMotivasi(),
          aktif: !nonaktif,
        ),
        const SizedBox(height: Jarak.s1),
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(left: Jarak.s3),
            child: Text(
              '$n karakter (minimal ${Kontrak.batasSuratMotivasiMin}, maksimal ${Kontrak.batasSuratMotivasiMaks})${cukup ? '. Sudah cukup.' : ''}',
              key: const ValueKey('penghitung-motivasi'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cukup ? Nada.sukses.ikon : Warna.teksRedup, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

/// Kampus, jurusan, angkatan, pilihan mapel 1-3, pengalaman, dan kesanggupan (tentor dan fasilitator).
class BagianStaf extends StatelessWidget {
  const BagianStaf({super.key, required this.isian, required this.program, required this.nonaktif});

  final IsianForm isian;
  final ProgramBimbel program;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    final penuh = isian.pilihanMapel.length >= Kontrak.batasPilihanMapelMaks;
    final peran = isian.peran.label.toLowerCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(BagianForm.kuliah.judul),
        kolomTeks(
          kunci: const ValueKey('isian-kampus'),
          controller: isian.kampus,
          label: 'Kampus',
          petunjuk: 'Contoh: Universitas Airlangga',
          batas: Kontrak.batasKotaMaks,
          validator: (_) => isian.cekKampus(),
          aktif: !nonaktif,
        ),
        const SizedBox(height: _jarak),
        kolomTeks(
          kunci: const ValueKey('isian-jurusan'),
          controller: isian.jurusan,
          label: 'Jurusan',
          batas: Kontrak.batasKotaMaks,
          validator: (_) => isian.cekJurusan(),
          aktif: !nonaktif,
        ),
        const SizedBox(height: _jarak),
        kolomTeks(
          kunci: const ValueKey('isian-angkatan'),
          controller: isian.angkatan,
          label: 'Angkatan',
          petunjuk: 'Contoh: 2023',
          bantuan: 'Tahun masuk kuliah, 4 digit.',
          jenis: TextInputType.number,
          batas: 4,
          validator: (_) => isian.cekAngkatan(),
          aktif: !nonaktif,
        ),
        JudulBagian('Mapel yang kamu pilih', keterangan: 'Pilih 1 sampai ${Kontrak.batasPilihanMapelMaks} mapel yang ingin kamu pegang sebagai $peran.', sub: true),
        FormField<List<String>>(
          key: ValueKey('isian-mapel-${isian.pilihanMapel.join(',')}'),
          initialValue: isian.pilihanMapel,
          validator: (_) => isian.cekMapel(),
          builder: (f) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (program.mapel.isEmpty) const Text('Mapel program belum diatur panitia.'),
              for (final m in program.mapel)
                CheckboxListTile(
                  key: ValueKey('mapel-${m.id}'),
                  value: isian.pilihanMapel.contains(m.id),
                  onChanged: nonaktif || (penuh && !isian.pilihanMapel.contains(m.id))
                      ? null
                      : (v) {
                          isian.pilihMapel(m.id, v ?? false);
                          f.didChange(isian.pilihanMapel);
                        },
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.nama),
                ),
              if (penuh)
                Padding(
                  padding: const EdgeInsets.only(top: Jarak.s1),
                  child: Text('Sudah ${Kontrak.batasPilihanMapelMaks} mapel. Lepas satu untuk memilih yang lain.', style: Theme.of(context).textTheme.bodySmall),
                ),
              if (f.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: Jarak.s1, left: Jarak.s3),
                  child: Text(f.errorText!, style: gayaGalat(context)),
                ),
            ],
          ),
        ),
        const SizedBox(height: Jarak.s5),
        kolomTeks(
          kunci: const ValueKey('isian-pengalaman'),
          controller: isian.pengalaman,
          // Label pendek supaya tidak terpotong di ponsel; cakupannya dijelaskan di teks bantuan.
          label: 'Pengalaman mengajar (tidak wajib)',
          bantuan: 'Termasuk pengalaman mendampingi belajar. Maksimal ${Kontrak.batasPengalamanMaks} karakter.',
          minBaris: 3,
          maksBaris: 8,
          validator: (_) => isian.cekPengalaman(),
          aktif: !nonaktif,
        ),
      ],
    );
  }
}

/// Pertanyaan tambahan dari panitia untuk peran ini.
class BagianTambahan extends StatelessWidget {
  const BagianTambahan({super.key, required this.isian, required this.pertanyaan, required this.nonaktif});

  final IsianForm isian;
  final List<Pertanyaan> pertanyaan;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    if (pertanyaan.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(BagianForm.pertanyaan.judul),
        for (final (i, q) in pertanyaan.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : _jarak),
            child: kolomTeks(
              kunci: ValueKey('isian-tambahan-${q.id}'),
              controller: isian.jawaban(q.id),
              label: q.wajib ? q.label : '${q.label} (tidak wajib)',
              bantuan: 'Maksimal ${q.maks} karakter.',
              batas: q.maks,
              minBaris: 2,
              maksBaris: 6,
              validator: (_) => isian.cekJawaban(q),
              aktif: !nonaktif,
            ),
          ),
      ],
    );
  }
}
