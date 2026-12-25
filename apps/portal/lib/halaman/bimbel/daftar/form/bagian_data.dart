import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../tema.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart';
import 'isian_form.dart';
import 'kolom.dart';

/// Isian khusus tentor dan fasilitator: pilihan mapel 1-3 dan pengalaman. Urutan centang adalah urutan prioritas
/// (`pilihanMapel[0]` = Pilihan 1); tiap mapel yang dicentang diberi tanda nomornya. Data kuliah diambil dari profil (lihat
/// `ringkasan_akun.dart`), pertanyaan panitia di `bagian_pertanyaan.dart`. Keadaan ada di [IsianForm].
class BagianStaf extends StatelessWidget {
  const BagianStaf({super.key, required this.isian, required this.program, required this.mapelDibuang, required this.nonaktif});

  final IsianForm isian;
  final ProgramBimbel program;

  /// Ada pilihan yang dibuang karena mapelnya sudah dihapus panitia.
  final bool mapelDibuang;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    final penuh = isian.pilihanMapel.length >= Kontrak.batasPilihanMapelMaks;
    final peran = isian.peran.label.toLowerCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(BagianForm.staf.judul),
        Text('Pilih 1 sampai ${Kontrak.batasPilihanMapelMaks} mapel yang ingin kamu pegang sebagai $peran.', style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: Jarak.s3),
        const Spanduk(
          key: ValueKey('info-urutan-mapel'),
          ikon: Icons.format_list_numbered,
          judul: 'Urutan pilihan menentukan prioritas',
          pesan:
              'Kalau memilih lebih dari satu, urutan centang menjadi Pilihan 1, 2, dan 3. Pilihan 1 adalah pilihan utamamu, '
              'dan panitia mengutamakan pilihanmu sesuai urutan ini. Untuk mengubah urutan, lepas centang lalu centang lagi.',
        ),
        const SizedBox(height: Jarak.s2),
        SizedBox(key: isian.jangkar('mapel'), height: 0),
        if (mapelDibuang) ...[
          const Spanduk(
            key: ValueKey('mapel-dibuang'),
            nada: Nada.peringatan,
            umumkan: true,
            judul: 'Mapel yang pernah kamu pilih sudah tidak ada di program ini.',
            pesan: 'Pilih lagi bila perlu.',
          ),
          const SizedBox(height: Jarak.s2),
        ],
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
                  secondary: isian.pilihanMapel.contains(m.id)
                      ? Label('Pilihan ${isian.pilihanMapel.indexOf(m.id) + 1}', key: ValueKey('nomor-mapel-${m.id}'), nada: Nada.info)
                      : null,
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
        SizedBox(key: isian.jangkar('pengalaman'), height: 0),
        kolomTeks(
          kunci: const ValueKey('isian-pengalaman'),
          controller: isian.pengalaman,
          // Label pendek supaya tidak terpotong di ponsel; cakupannya dijelaskan di teks bantuan.
          label: 'Pengalaman mengajar (tidak wajib)',
          bantuan: 'Termasuk pengalaman mendampingi belajar. Maksimal ${Kontrak.batasPengalamanMaks} karakter.',
          minBaris: 3,
          maksBaris: 8,
          validator: (_) => isian.cekPengalaman(),
          galatLangsung: true,
          aktif: !nonaktif,
        ),
      ],
    );
  }
}
