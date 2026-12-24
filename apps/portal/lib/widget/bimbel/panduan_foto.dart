import 'package:material_ui/material_ui.dart';

import '../../tema.dart';
import '../umum.dart' show NamaDialog;

// Panduan foto untuk Foto Profil dan foto alumni: poin singkat di formulir dan dialog "Lihat contoh foto" berisi contoh
// bergambar. Foto contoh berlisensi terbuka (CC0 dan CC BY-SA 4.0) dari Wikimedia Commons; sumber, pembuat, dan
// lisensinya ada di `assets/contoh-foto/SUMBER.txt` dan kreditnya ditampilkan di bawah dialog.

/// Satu foto contoh di panduan.
typedef ContohFoto = ({String aset, String keterangan});

/// Folder aset foto contoh.
const String folderContohFoto = 'assets/contoh-foto';

/// Contoh yang pas: gaya bebas, wajah terlihat, ada ruang di sekitar kepala dan bahu.
const List<ContohFoto> contohFotoPas = [
  (aset: '$folderContohFoto/pas-1.jpg', keterangan: 'Gaya santai di dalam ruangan; latar ramai pun boleh.'),
  (aset: '$folderContohFoto/pas-2.jpg', keterangan: 'Kepala sampai dada terlihat, wajah jelas.'),
  (aset: '$folderContohFoto/pas-3.jpg', keterangan: 'Tidak harus formal: kaos dan jaket pun boleh.'),
  (aset: '$folderContohFoto/pas-4.jpg', keterangan: 'Ada ruang di atas kepala dan di samping untuk diedit.'),
];

/// Contoh yang kurang pas. Dua di antaranya olahan dari foto pas supaya bedanya terlihat.
const List<ContohFoto> contohFotoKurang = [
  (aset: '$folderContohFoto/kurang-dekat.jpg', keterangan: 'Terlalu dekat: dahi dan dagu terpotong, tidak ada ruang untuk diedit.'),
  (aset: '$folderContohFoto/kurang-gelap.jpg', keterangan: 'Gelap dan buram: wajah tidak jelas.'),
  (aset: '$folderContohFoto/kurang-jauh.jpg', keterangan: 'Foto bersama dan terlalu jauh: wajah terlalu kecil.'),
  (aset: '$folderContohFoto/kurang-tertutup.jpg', keterangan: 'Wajah tertutup kacamata hitam dan tangan, membelakangi cahaya.'),
];

/// Kredit foto contoh (pembuat dan lisensi), ditampilkan di bawah dialog. Harus sama dengan `SUMBER.txt`.
const String kreditContohFoto = 'Foto: Roby Pernawan (CC BY-SA 4.0), Lau Keith, Yingchou Han, Warren Wong, Hanny Naibaho, dan Abdiel Ibarra '
    '(CC0), lewat Wikimedia Commons. Contoh gelap dan terlalu dekat adalah olahan dari foto pas yang sama.';

/// Poin panduan foto di formulir dan tombol "Lihat contoh foto". [catatan] ditampilkan di bawah poin (mis. siapa yang
/// bisa melihat foto).
class PoinPanduanFoto extends StatelessWidget {
  const PoinPanduanFoto({super.key, this.catatan});

  final String? catatan;

  static const List<String> poin = [
    'Wajah terlihat jelas: menghadap kamera, terang, tidak buram, tidak tertutup kacamata hitam atau masker.',
    'Gaya bebas, tidak harus formal. Latar tidak harus polos.',
    'Jangan terlalu dekat: kepala sampai dada terlihat, sisakan ruang di atas kepala dan di kiri-kanan untuk diedit.',
    'Foto sendiri, bukan foto bersama, tanpa stiker atau filter berlebihan.',
  ];

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in poin)
          Padding(
            padding: const EdgeInsets.only(bottom: Jarak.s1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: tema.bodySmall),
                Expanded(child: Text(p, style: tema.bodySmall)),
              ],
            ),
          ),
        if (catatan != null) ...[
          const SizedBox(height: Jarak.s1),
          Text(catatan!, style: tema.bodySmall),
        ],
        const SizedBox(height: Jarak.s1),
        TextButton.icon(
          key: const ValueKey('lihat-contoh-foto'),
          onPressed: () => tampilkanPanduanFoto(context),
          icon: const Icon(Icons.photo_library_outlined, size: 18),
          label: const Text('Lihat contoh foto'),
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: Jarak.s2)),
        ),
      ],
    );
  }
}

/// Dialog contoh foto: "Contoh yang pas" dan "Kurang pas".
Future<void> tampilkanPanduanFoto(BuildContext context) => showDialog<void>(context: context, builder: (_) => const DialogPanduanFoto());

class DialogPanduanFoto extends StatelessWidget {
  const DialogPanduanFoto({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    const judul = 'Contoh foto';
    return Dialog(
      child: NamaDialog(
        judul: judul,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Jarak.s5, Jarak.s5, Jarak.s5, Jarak.s2),
                child: Semantics(header: true, child: Text(judul, style: tema.titleLarge)),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: Jarak.s5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Foto dipotong persegi saat diunggah. Gaya bebas asal wajah terlihat jelas, dan jangan terlalu dekat supaya masih '
                        'ada ruang untuk diedit menjadi postingan.',
                        style: tema.bodySmall,
                      ),
                      const SizedBox(height: Jarak.s4),
                      const _BagianContoh(judul: 'Contoh yang pas', contoh: contohFotoPas, pas: true),
                      const SizedBox(height: Jarak.s4),
                      const _BagianContoh(judul: 'Kurang pas', contoh: contohFotoKurang, pas: false),
                      const SizedBox(height: Jarak.s3),
                      Text(kreditContohFoto, key: const ValueKey('kredit-contoh-foto'), style: tema.labelSmall?.copyWith(color: Warna.teksRedup)),
                      const SizedBox(height: Jarak.s3),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Jarak.s5, Jarak.s2, Jarak.s5, Jarak.s4),
                child: Align(
                  alignment: Alignment.centerRight,
                  // Fokus di dalam dialog supaya Escape sampai ke sana, juga saat pembaca layar menyala.
                  child: FilledButton(autofocus: true, key: const ValueKey('tutup-contoh-foto'), onPressed: () => Navigator.pop(context), child: const Text('Mengerti')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BagianContoh extends StatelessWidget {
  const _BagianContoh({required this.judul, required this.contoh, required this.pas});

  final String judul;
  final List<ContohFoto> contoh;
  final bool pas;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final warna = pas ? Warna.benar : Warna.salah;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(pas ? Icons.check_circle : Icons.cancel, color: warna, size: 20),
            const SizedBox(width: Jarak.s2),
            Text(judul, style: tema.titleSmall?.copyWith(color: warna)),
          ],
        ),
        const SizedBox(height: Jarak.s2),
        LayoutBuilder(
          builder: (context, batas) {
            // Dua kolom di ponsel, empat di layar lebar.
            final kolom = batas.maxWidth >= 480 ? 4 : 2;
            final lebar = (batas.maxWidth - Jarak.s3 * (kolom - 1)) / kolom;
            return Wrap(
              spacing: Jarak.s3,
              runSpacing: Jarak.s3,
              children: [
                for (final c in contoh)
                  SizedBox(
                    width: lebar,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: Sudut.rKecil,
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Image.asset(
                              c.aset,
                              key: ValueKey('contoh-${c.aset.split('/').last}'),
                              fit: BoxFit.cover,
                              semanticLabel: '${pas ? 'Contoh pas' : 'Contoh kurang pas'}: ${c.keterangan}',
                              errorBuilder: (context, error, stack) => const ColoredBox(color: Warna.tintaMuda),
                            ),
                          ),
                        ),
                        const SizedBox(height: Jarak.s1),
                        Text(c.keterangan, style: tema.bodySmall),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
