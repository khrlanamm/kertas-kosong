import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';

/// Pembantu tampilan formulir pendaftaran: kolom teks, kotak centang persetujuan, dan judul bagian.

/// Kolom teks standar. [batas] membatasi panjang ketikan tanpa menampilkan penghitung bawaan (penghitung tampil lewat [bantuan]).
Widget kolomTeks({
  required Key kunci,
  required TextEditingController controller,
  required String label,
  String? Function(String?)? validator,
  String? petunjuk,
  String? bantuan,
  int? batas,
  TextInputType? jenis,
  int minBaris = 1,
  int maksBaris = 1,
  Iterable<String>? isiOtomatis,
  bool aktif = true,
}) => TextFormField(
  key: kunci,
  controller: controller,
  enabled: aktif,
  keyboardType: jenis ?? (maksBaris > 1 ? TextInputType.multiline : TextInputType.text),
  minLines: minBaris,
  maxLines: maksBaris,
  maxLength: batas,
  autofillHints: isiOtomatis,
  decoration: InputDecoration(
    labelText: label,
    hintText: petunjuk,
    helperText: bantuan,
    helperMaxLines: 3,
    errorMaxLines: 3,
    counterText: '',
    alignLabelWithHint: maksBaris > 1,
  ),
  validator: validator,
);

/// Judul satu bagian formulir.
class JudulBagian extends StatelessWidget {
  const JudulBagian(this.judul, {super.key, this.keterangan});

  final String judul;
  final String? keterangan;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(judul, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ),
        if (keterangan != null) ...[const SizedBox(height: 4), Text(keterangan!)],
      ],
    ),
  );
}

/// Kotak centang persetujuan dengan teks penjelasan dan pesan galat sendiri. Status wajib atau tidak ditulis dengan kata-kata,
/// galat ditampilkan sebagai teks (tidak mengandalkan warna saja).
class KotakSetuju extends StatelessWidget {
  const KotakSetuju({
    super.key,
    required this.judul,
    required this.teks,
    required this.nilai,
    required this.padaUbah,
    this.wajib = true,
    this.pesanGalat = 'Semua persetujuan wajib dicentang.',
    this.aktif = true,
  });

  final String judul;
  final String teks;
  final bool nilai;
  final ValueChanged<bool> padaUbah;
  final bool wajib;
  final String pesanGalat;
  final bool aktif;

  @override
  Widget build(BuildContext context) => FormField<bool>(
    initialValue: nilai,
    validator: (_) => wajib && !nilai ? pesanGalat : null,
    builder: (f) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          value: nilai,
          onChanged: aktif
              ? (v) {
                  f.didChange(v ?? false);
                  padaUbah(v ?? false);
                }
              : null,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(judul, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(teks),
                const SizedBox(height: 4),
                Text(wajib ? 'Wajib dicentang.' : 'Tidak wajib.', style: const TextStyle(fontStyle: FontStyle.italic)),
              ],
            ),
          ),
        ),
        if (f.hasError)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(f.errorText!, style: const TextStyle(color: Warna.salah, fontSize: 12)),
          ),
      ],
    ),
  );
}
