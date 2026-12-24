import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_kabar.dart' show OpsiKabar;
import '../../../data/bimbel/model_program.dart';
import '../../../tema.dart';
import '../../../util/bimbel/validasi.dart' show hitungKarakterTeks, normalTeksPanjang;
import '../../../util/template.dart' show idAcak;
import '../../../widget/pertanyaan.dart' show GambarPertanyaan;
import 'widget_program.dart';

/// Satu opsi pertanyaan pilihan yang sedang diedit.
class EditOpsi {
  EditOpsi(this.id, [String label = '']) : label = TextEditingController(text: label);

  final String id;
  final TextEditingController label;
}

/// Satu pertanyaan pendaftaran yang sedang diedit (kontrak A-165). Isian jenis lain (opsi, batas karakter) tetap disimpan di
/// memori saat jenisnya diganti, tetapi tidak ikut dikirim.
class EditTanya {
  EditTanya({required this.id, Pertanyaan? asal})
    : jenis = asal?.jenis ?? JenisPertanyaanDaftar.teks,
      wajib = asal?.wajib ?? false,
      ilustrasi = asal?.ilustrasi,
      label = TextEditingController(text: asal?.label ?? ''),
      keterangan = TextEditingController(text: asal?.keterangan ?? ''),
      maks = TextEditingController(text: '${asal?.maksTeks ?? Kontrak.batasKabarTeksBawaan}'),
      opsi = [for (final o in asal?.opsi ?? const <OpsiKabar>[]) EditOpsi(o.id, o.label)] {
    if (jenis == JenisPertanyaanDaftar.pilihan) _lengkapiOpsi();
  }

  /// Pertanyaan baru dengan id acak.
  EditTanya.baru() : this(id: idAcak('q'));

  final String id;
  JenisPertanyaanDaftar jenis;
  bool wajib;

  /// URL gambar penjelas, atau null.
  String? ilustrasi;

  final TextEditingController label;
  final TextEditingController keterangan;
  final TextEditingController maks;
  final List<EditOpsi> opsi;

  /// Opsi yang dihapus: kolom teksnya baru dibuang bersama pertanyaannya.
  final List<EditOpsi> _opsiDibuang = [];

  /// Gambar sedang dipilih atau diunggah.
  bool mengunggah = false;
  String? galatGambar;

  void _lengkapiOpsi() {
    while (opsi.length < Kontrak.batasKabarOpsiMin) {
      opsi.add(EditOpsi(idAcak('o')));
    }
  }

  void gantiJenis(JenisPertanyaanDaftar baru) {
    jenis = baru;
    if (baru == JenisPertanyaanDaftar.pilihan) _lengkapiOpsi();
  }

  void tambahOpsi() {
    if (opsi.length < Kontrak.batasPendaftaranOpsiMaks) opsi.add(EditOpsi(idAcak('o')));
  }

  void hapusOpsi(int i) => _opsiDibuang.add(opsi.removeAt(i));

  /// Bentuk yang dikirim ke server. Dipanggil hanya setelah [galatDaftarTanya] kosong.
  Pertanyaan hasil() => Pertanyaan(
    id: id,
    label: label.text.trim(),
    keterangan: normalTeksPanjang(keterangan.text),
    jenis: jenis,
    wajib: wajib,
    opsi: jenis == JenisPertanyaanDaftar.pilihan ? [for (final o in opsi) OpsiKabar(id: o.id, label: o.label.text.trim())] : const [],
    maks: jenis == JenisPertanyaanDaftar.teks ? int.parse(maks.text.trim()) : null,
    ilustrasi: ilustrasi,
  );

  void dispose() {
    label.dispose();
    keterangan.dispose();
    maks.dispose();
    for (final o in [...opsi, ..._opsiDibuang]) {
      o.label.dispose();
    }
  }
}

/// Banyak pertanyaan yang jawabannya berupa berkas.
int jumlahUnggahan(Iterable<EditTanya> daftar) => daftar.where((q) => q.jenis.unggahan).length;

/// Galat daftar pertanyaan satu peran, dengan aturan yang sama dengan server (A-165). Panjang dihitung seperti di server
/// (`String.length`), jadi emoji dihitung dua.
List<String> galatDaftarTanya(List<EditTanya> daftar) {
  final g = <String>[];
  for (var i = 0; i < daftar.length; i++) {
    final q = daftar[i];
    final n = 'Pertanyaan ${i + 1}';
    final label = q.label.text.trim();
    if (label.isEmpty || label.length > Kontrak.batasKabarLabelMaks) g.add('$n: tulis pertanyaannya, paling banyak ${Kontrak.batasKabarLabelMaks} karakter.');
    if (hitungKarakterTeks(q.keterangan.text) > Kontrak.batasPendaftaranKeteranganMaks) {
      g.add('$n: keterangan paling banyak ${Kontrak.batasPendaftaranKeteranganMaks} karakter.');
    }
    switch (q.jenis) {
      case JenisPertanyaanDaftar.teks:
        final m = int.tryParse(q.maks.text.trim());
        if (m == null || m < 1 || m > Kontrak.batasPendaftaranTeksMaks) g.add('$n: panjang jawaban 1 sampai ${Kontrak.batasPendaftaranTeksMaks} karakter.');
      case JenisPertanyaanDaftar.pilihan:
        if (q.opsi.length < Kontrak.batasKabarOpsiMin || q.opsi.length > Kontrak.batasPendaftaranOpsiMaks) {
          g.add('$n: pertanyaan pilihan butuh ${Kontrak.batasKabarOpsiMin} sampai ${Kontrak.batasPendaftaranOpsiMaks} opsi.');
        }
        for (var k = 0; k < q.opsi.length; k++) {
          final opsi = q.opsi[k].label.text.trim();
          if (opsi.isEmpty) {
            g.add('$n: opsi ${k + 1} masih kosong.');
          } else if (opsi.length > Kontrak.batasKabarOpsiLabelMaks) {
            g.add('$n: opsi ${k + 1} paling banyak ${Kontrak.batasKabarOpsiLabelMaks} karakter.');
          } else if (q.opsi.take(k).any((o) => o.label.text.trim().toLowerCase() == opsi.toLowerCase())) {
            g.add('$n: opsi ${k + 1} sama dengan opsi lain.');
          }
        }
      case JenisPertanyaanDaftar.gambar || JenisPertanyaanDaftar.berkas:
        break;
    }
  }
  if (jumlahUnggahan(daftar) > Kontrak.batasPendaftaranBerkasMaks) g.add('Paling banyak ${Kontrak.batasPendaftaranBerkasMaks} pertanyaan unggahan per peran.');
  return g;
}

/// Kartu satu pertanyaan: jenis, teks, keterangan, gambar, isian khusus jenisnya, dan wajib. [peran] huruf kecil
/// (`peserta`, `tentor`, `fasilitator`), dipakai di label supaya kartu antar peran tidak tertukar.
class KartuTanya extends StatelessWidget {
  const KartuTanya({
    super.key,
    required this.tanya,
    required this.peran,
    required this.nomor,
    required this.jumlah,
    required this.aktif,
    required this.bolehUnggahan,
    required this.padaUbah,
    required this.padaGeser,
    required this.padaHapus,
    required this.padaPilihGambar,
  });

  final EditTanya tanya;
  final String peran;

  /// Urutan mulai dari 1.
  final int nomor;
  final int jumlah;
  final bool aktif;

  /// Masih boleh mengubah pertanyaan lain menjadi pertanyaan unggahan.
  final bool bolehUnggahan;

  /// Dipanggil setelah [tanya] diubah.
  final VoidCallback padaUbah;

  /// -1 naik, 1 turun.
  final ValueChanged<int> padaGeser;
  final VoidCallback padaHapus;
  final VoidCallback padaPilihGambar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final q = tanya;
    // Material (bukan Container berwarna) supaya warna dan percikan SwitchListTile di dalamnya tetap terlihat.
    return Material(
      color: Warna.tinta50,
      shape: RoundedRectangleBorder(borderRadius: Sudut.rSedang, side: const BorderSide(color: Warna.garis)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s1, Jarak.s1, Jarak.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Pertanyaan $nomor', style: tema.titleSmall)),
                IconButton(
                  tooltip: 'Naikkan pertanyaan $nomor untuk $peran',
                  onPressed: aktif && nomor > 1 ? () => padaGeser(-1) : null,
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  tooltip: 'Turunkan pertanyaan $nomor untuk $peran',
                  onPressed: aktif && nomor < jumlah ? () => padaGeser(1) : null,
                  icon: const Icon(Icons.arrow_downward),
                ),
                IconButton(tooltip: 'Hapus pertanyaan $nomor untuk $peran', onPressed: aktif ? padaHapus : null, icon: const Icon(Icons.delete_outline)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: Jarak.s2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<JenisPertanyaanDaftar>(
                    key: ValueKey('jenis-$peran-${q.id}'),
                    initialValue: q.jenis,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Jenis jawaban'),
                    items: [
                      for (final j in JenisPertanyaanDaftar.values)
                        DropdownMenuItem(
                          value: j,
                          enabled: !j.unggahan || q.jenis.unggahan || bolehUnggahan,
                          child: Text(!j.unggahan || q.jenis.unggahan || bolehUnggahan ? j.label : '${j.label} (sudah ${Kontrak.batasPendaftaranBerkasMaks})'),
                        ),
                    ],
                    onChanged: aktif
                        ? (v) {
                            if (v == null || v == q.jenis) return;
                            q.gantiJenis(v);
                            padaUbah();
                          }
                        : null,
                  ),
                  const SizedBox(height: Jarak.s2),
                  TextField(
                    controller: q.label,
                    enabled: aktif,
                    minLines: 1,
                    maxLines: 3,
                    maxLength: Kontrak.batasKabarLabelMaks,
                    maxLengthEnforcement: MaxLengthEnforcement.none,
                    decoration: InputDecoration(
                      labelText: 'Pertanyaan $peran $nomor',
                      counterText: '',
                      errorText: teksKelebihan(q.label.text, Kontrak.batasKabarLabelMaks),
                      errorMaxLines: 3,
                    ),
                    onChanged: (_) => padaUbah(),
                  ),
                  const SizedBox(height: Jarak.s2),
                  TextField(
                    controller: q.keterangan,
                    enabled: aktif,
                    keyboardType: TextInputType.multiline,
                    minLines: 2,
                    maxLines: 8,
                    maxLength: Kontrak.batasPendaftaranKeteranganMaks,
                    decoration: InputDecoration(
                      labelText: 'Keterangan $peran $nomor (opsional)',
                      alignLabelWithHint: true,
                      helperText: 'Alamat web di sini bisa diketuk pendaftar.',
                      helperMaxLines: 2,
                    ),
                    onChanged: (_) => padaUbah(),
                  ),
                  const SizedBox(height: Jarak.s2),
                  ..._gambar(context),
                  ..._isianJenis(context),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: q.wajib,
                    onChanged: aktif
                        ? (v) {
                            q.wajib = v;
                            padaUbah();
                          }
                        : null,
                    title: Text('Wajib dijawab (pertanyaan $peran $nomor)'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _gambar(BuildContext context) {
    final q = tanya;
    final url = q.ilustrasi;
    final bisa = aktif && !q.mengunggah;
    return [
      if (url != null) ...[
        Text('Gambar penjelas terpasang.', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: Jarak.s2),
        GambarPertanyaan(url),
        const SizedBox(height: Jarak.s2),
      ],
      Wrap(
        spacing: Jarak.s2,
        runSpacing: Jarak.s2,
        children: [
          OutlinedButton.icon(
            key: ValueKey('gambar-$peran-$nomor'),
            onPressed: bisa ? padaPilihGambar : null,
            icon: const Icon(Icons.image_outlined),
            label: Text(url == null ? 'Tambah gambar' : 'Ganti gambar'),
          ),
          if (url != null)
            TextButton.icon(
              key: ValueKey('hapus-gambar-$peran-$nomor'),
              onPressed: bisa
                  ? () {
                      q.ilustrasi = null;
                      padaUbah();
                    }
                  : null,
              icon: const Icon(Icons.close),
              label: const Text('Hapus gambar'),
            ),
        ],
      ),
      if (q.mengunggah) ...[
        const SizedBox(height: Jarak.s2),
        const LinearProgressIndicator(semanticsLabel: 'Mengunggah gambar'),
      ],
      if (q.galatGambar != null) ...[
        const SizedBox(height: Jarak.s2),
        DaftarGalat([q.galatGambar!]),
      ],
      const SizedBox(height: Jarak.s3),
    ];
  }

  List<Widget> _isianJenis(BuildContext context) {
    final q = tanya;
    final redup = Theme.of(context).textTheme.bodySmall;
    return switch (q.jenis) {
      JenisPertanyaanDaftar.teks => [
        KolomAngka(controller: q.maks, label: 'Batas karakter (pertanyaan $nomor)', aktif: aktif, padaUbah: padaUbah, bantuan: '1 sampai ${Kontrak.batasPendaftaranTeksMaks} karakter'),
      ],
      JenisPertanyaanDaftar.pilihan => [
        for (var k = 0; k < q.opsi.length; k++)
          Padding(
            key: ValueKey('opsi-$peran-${q.id}-${q.opsi[k].id}'),
            padding: const EdgeInsets.only(bottom: Jarak.s3),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: q.opsi[k].label,
                    enabled: aktif,
                    maxLength: Kontrak.batasKabarOpsiLabelMaks,
                    maxLengthEnforcement: MaxLengthEnforcement.none,
                    decoration: InputDecoration(
                      labelText: 'Opsi ${k + 1} pertanyaan $nomor',
                      counterText: '',
                      errorText: teksKelebihan(q.opsi[k].label.text, Kontrak.batasKabarOpsiLabelMaks),
                      errorMaxLines: 3,
                    ),
                    onChanged: (_) => padaUbah(),
                  ),
                ),
                IconButton(
                  tooltip: 'Hapus opsi ${k + 1} pertanyaan $nomor untuk $peran',
                  onPressed: aktif && q.opsi.length > Kontrak.batasKabarOpsiMin
                      ? () {
                          q.hapusOpsi(k);
                          padaUbah();
                        }
                      : null,
                  icon: const Icon(Icons.close),
                ),
                ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: aktif && q.opsi.length < Kontrak.batasPendaftaranOpsiMaks
                ? () {
                    q.tambahOpsi();
                    padaUbah();
                  }
                : null,
            icon: const Icon(Icons.add),
            label: const Text('Tambah opsi'),
          ),
        ),
        Text('Pendaftar memilih satu. ${Kontrak.batasKabarOpsiMin} sampai ${Kontrak.batasPendaftaranOpsiMaks} opsi.', style: redup),
      ],
      JenisPertanyaanDaftar.gambar => [Text('Pendaftar mengunggah satu gambar (JPG, PNG, atau WebP).', style: redup)],
      JenisPertanyaanDaftar.berkas => [Text('Pendaftar mengunggah satu berkas PDF, paling besar 2 MB.', style: redup)],
    };
  }
}
