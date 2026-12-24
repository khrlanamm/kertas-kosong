import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'umum.dart' show Kosong, LabelKolom;

/// Satu pilihan saringan: nilai, label, dan jumlah butir yang cocok (null = tanpa hitungan). [kunci] membentuk Key chip
/// (`'$awalanKunci-$kunci'`); null memakai `'$nilai'`.
class PilihanSaring<T> {
  const PilihanSaring(this.nilai, this.label, {this.jumlah, this.kunci});

  final T nilai;
  final String label;
  final int? jumlah;
  final String? kunci;
}

/// Deretan ChoiceChip satu pilihan, berlabel "Label (n)". Pola sama dengan saringan halaman Alumni.
class ChipSaring<T> extends StatelessWidget {
  const ChipSaring({super.key, required this.pilihan, required this.terpilih, required this.padaPilih, this.awalanKunci = 'saring', this.aktif = true});

  final List<PilihanSaring<T>> pilihan;
  final T terpilih;
  final ValueChanged<T> padaPilih;
  final String awalanKunci;
  final bool aktif;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Jarak.s2,
    // Sasaran sentuh chip sudah memberi 8 dp di atas dan bawahnya.
    runSpacing: 0,
    children: [
      for (final p in pilihan)
        ChoiceChip(
          key: ValueKey('$awalanKunci-${p.kunci ?? p.nilai}'),
          label: Text(p.jumlah == null ? p.label : '${p.label} (${p.jumlah})'),
          selected: p.nilai == terpilih,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onSelected: aktif ? (_) => padaPilih(p.nilai) : null,
        ),
    ],
  );
}

/// Kolom cari dengan ikon kaca pembesar dan tombol hapus yang muncul saat kolom berisi.
///
/// Simpul semantik sendiri: kolom isian yang sendirian di dalam kartu menyatu dengan teks di sekitarnya, sehingga pembaca layar
/// membacakan ringkasan daftar sebagai nama kolom dan kotaknya menutupi filter di bawahnya.
class KolomCari extends StatelessWidget {
  const KolomCari({super.key, required this.controller, required this.label, required this.padaUbah});

  final TextEditingController controller;
  final String label;

  /// Dipanggil setiap isi berubah, termasuk saat dihapus dengan tombol hapus.
  final VoidCallback padaUbah;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Semantics(
      container: true,
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          label: LabelKolom(label),
          prefixIcon: const Icon(Icons.search),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Hapus pencarian',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    controller.clear();
                    padaUbah();
                  },
                ),
        ),
        onChanged: (_) => padaUbah(),
      ),
    ),
  );
}

/// Baris kecil "Menampilkan X dari Y satuan." di bawah daftar yang disaring.
class RingkasanSaring extends StatelessWidget {
  const RingkasanSaring({super.key, required this.tampil, required this.total, required this.satuan});

  final int tampil;
  final int total;
  final String satuan;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Text('Menampilkan $tampil dari $total $satuan.', style: Theme.of(context).textTheme.bodySmall),
  );
}

/// Keadaan kosong saat saringan atau pencarian tidak menemukan apa pun, dengan tombol kembali ke semua.
class KosongSaring extends StatelessWidget {
  const KosongSaring({super.key, required this.padaReset, this.pesan = 'Coba kata lain atau pilih Semua.'});

  final VoidCallback padaReset;
  final String pesan;

  @override
  Widget build(BuildContext context) => Kosong(
    ikon: Icons.search_off,
    judul: 'Tidak ada yang cocok',
    pesan: pesan,
    aksi: OutlinedButton(onPressed: padaReset, child: const Text('Tampilkan semua')),
  );
}
