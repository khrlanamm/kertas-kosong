import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../widget/umum.dart' show LabelKolom;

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
  bool galatLangsung = false,
}) => Semantics(
  // Simpul sendiri supaya petunjuk di atas kolom tidak ikut dibacakan sebagai namanya.
  container: true,
  child: TextFormField(
    key: kunci,
    controller: controller,
    enabled: aktif,
    // Untuk galat yang hanya bisa timbul dari ketikan orang itu sendiri (mis. terlalu panjang): langsung terlihat, tanpa menunggu kirim.
    autovalidateMode: galatLangsung ? AutovalidateMode.always : null,
    keyboardType: jenis ?? (maksBaris > 1 ? TextInputType.multiline : TextInputType.text),
    minLines: minBaris,
    maxLines: maksBaris,
    maxLength: batas,
    autofillHints: isiOtomatis,
    decoration: InputDecoration(
      label: LabelKolom(label),
      hintText: petunjuk,
      helperText: bantuan,
      helperMaxLines: 3,
      errorMaxLines: 3,
      counterText: '',
      alignLabelWithHint: maksBaris > 1,
    ),
    validator: validator,
  ),
);

/// Gaya teks galat di bawah isian yang bukan kolom teks (kotak centang, pilihan, foto, mapel): sama dengan galat kolom isian.
TextStyle? gayaGalat(BuildContext context) {
  final tema = Theme.of(context);
  return tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.error);
}

/// Nomor bagian untuk [JudulBagian] di dalam [KartuBagianForm].
class _NomorBagian extends InheritedWidget {
  const _NomorBagian({required this.nomor, required this.jumlah, required super.child});

  final int nomor;
  final int jumlah;

  static _NomorBagian? dari(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_NomorBagian>();

  @override
  bool updateShouldNotify(_NomorBagian lama) => lama.nomor != nomor || lama.jumlah != jumlah;
}

/// Kartu satu bagian formulir. [JudulBagian] utama di dalamnya menjadi kepala kartu: eyebrow "BAGIAN n DARI N", lencana
/// nomor, dan judul. [jumlah] hanya menghitung bagian yang tampil untuk peran dan program ini.
class KartuBagianForm extends StatelessWidget {
  const KartuBagianForm({super.key, required this.nomor, required this.jumlah, required this.child, this.jangkar});

  final int nomor;
  final int jumlah;
  final Widget child;

  /// Kunci titik setinggi nol di tepi atas kartu, sasaran `Scrollable.ensureVisible` saat melompat ke bagian ini. Sasarannya
  /// titik, bukan kartunya: kartu yang lebih tinggi dari layar akan diletakkan dengan kepalanya di luar layar.
  final GlobalKey? jangkar;

  @override
  Widget build(BuildContext context) {
    final tepi = MediaQuery.sizeOf(context).width >= 600 ? Jarak.s6 : Jarak.s4;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(key: jangkar, height: 0),
          Padding(
            padding: EdgeInsets.fromLTRB(tepi, tepi, tepi, tepi - Jarak.s1),
            child: _NomorBagian(nomor: nomor, jumlah: jumlah, child: child),
          ),
        ],
      ),
    );
  }
}

/// Lencana nomor bagian (kotak tinta muda berisi angka), dipakai kepala kartu bagian dan indeks bagian.
class LencanaNomor extends StatelessWidget {
  const LencanaNomor(this.nomor, {super.key, this.ukuran = 32});

  final int nomor;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    // Ikut membesar bersama teks, tetapi dibatasi supaya lencana tidak mendesak judul di layar sempit.
    final skala = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    return ExcludeSemantics(
      child: Container(
        width: ukuran * skala,
        height: ukuran * skala,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: Warna.tinta100, borderRadius: Sudut.rKecil),
        child: Text(
          '$nomor',
          textScaler: TextScaler.linear(skala),
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: Warna.tinta800,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// Judul satu bagian formulir. Di dalam [KartuBagianForm] judul utama tampil bernomor ("BAGIAN 2 DARI 8" dan lencana);
/// [sub] untuk subjudul di dalam bagian (mis. pilihan mapel).
class JudulBagian extends StatelessWidget {
  const JudulBagian(this.judul, {super.key, this.keterangan, this.sub = false});

  final String judul;
  final String? keterangan;
  final bool sub;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    if (sub) {
      return Padding(
        padding: const EdgeInsets.only(top: Jarak.s6, bottom: Jarak.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text(judul, style: tema.titleSmall)),
            if (keterangan != null) ...[const SizedBox(height: Jarak.s1), Text(keterangan!, style: tema.bodySmall)],
          ],
        ),
      );
    }
    final nomor = _NomorBagian.dari(context);
    final kepala = MergeSemantics(
      child: Semantics(
        header: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (nomor != null) ...[
              Text('BAGIAN ${nomor.nomor} DARI ${nomor.jumlah}', style: tema.eyebrow, semanticsLabel: 'Bagian ${nomor.nomor} dari ${nomor.jumlah}.'),
              const SizedBox(height: 2),
            ],
            Text(judul, style: tema.titleMedium),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (nomor == null)
            kepala
          else
            Row(
              children: [
                LencanaNomor(nomor.nomor, ukuran: 36),
                const SizedBox(width: Jarak.s3),
                Expanded(child: kepala),
              ],
            ),
          if (keterangan != null) ...[
            const SizedBox(height: Jarak.s2),
            Text(keterangan!, style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
          ],
        ],
      ),
    );
  }
}

/// Kotak centang persetujuan dengan teks penjelasan dan pesan galat sendiri. Status wajib atau tidak ditulis dengan kata-kata,
/// galat ditampilkan sebagai teks (tidak mengandalkan warna saja) tepat di bawah judulnya: penjelasannya bisa sepanjang layar.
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
    this.jangkar,
    this.sekarang,
  });

  final String judul;
  final String teks;

  /// Keadaan yang sekarang berlaku, untuk pilihan yang tidak wajib: kotaknya selalu mulai kosong.
  final String? sekarang;
  final bool nilai;
  final ValueChanged<bool> padaUbah;
  final bool wajib;
  final String pesanGalat;
  final bool aktif;

  /// Kunci titik setinggi nol di puncak kotak ini, sasaran gulir saat belum dicentang.
  final Key? jangkar;

  @override
  Widget build(BuildContext context) => FormField<bool>(
    initialValue: nilai,
    // Pakai nilai FormField, bukan [nilai]: Form memvalidasi ulang sebelum widget ini dibangun dengan nilai baru.
    validator: (v) => wajib && !(v ?? nilai) ? pesanGalat : null,
    builder: (f) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(key: jangkar, height: 0),
        CheckboxListTile(
          value: nilai,
          isError: f.hasError,
          onChanged: aktif
              ? (v) {
                  f.didChange(v ?? false);
                  padaUbah(v ?? false);
                }
              : null,
          controlAffinity: ListTileControlAffinity.leading,
          titleAlignment: ListTileTitleAlignment.top,
          contentPadding: EdgeInsets.zero,
          title: Text(judul, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: Jarak.s1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (f.hasError)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Jarak.s1),
                    child: Text(f.errorText!, style: gayaGalat(context)),
                  ),
                Text(teks),
                if (sekarang != null) ...[
                  const SizedBox(height: Jarak.s1),
                  Text(sekarang!, style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: Jarak.s1),
                Text(wajib ? 'Wajib dicentang.' : 'Tidak wajib.', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
