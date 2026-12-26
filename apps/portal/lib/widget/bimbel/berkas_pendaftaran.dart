import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../halaman/bimbel/admin/kabar/hasil_kabar.dart' show pengunduhByteProvider;
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../layanan/bimbel/hasil_fungsi.dart' show BerkasKabar;
import '../../tema.dart';
import '../../util/bimbel/kabar.dart' show namaBerkasJawaban, namaUnduhBerkas;
import '../spanduk.dart';
import '../umum.dart';

// Berkas jawaban pertanyaan pendaftaran (`ambilFoto` aksi `jawaban`), dipakai formulir pendaftaran, Data saya, dan detail
// pendaftar.

/// Tombol yang membuka berkas satu jawaban unggahan. Berkas baru diminta dari server saat tombol ditekan.
class TombolBerkasPendaftaran extends StatelessWidget {
  const TombolBerkasPendaftaran({
    super.key,
    required this.programId,
    required this.qid,
    required this.judul,
    this.uid,
    this.pengirim = '',
    this.label = 'Lihat berkas',
  });

  final String programId;
  final String qid;

  /// Label pertanyaannya, di atas berkasnya di dalam dialog.
  final String judul;

  /// Pemilik berkas bila yang membuka admin; null untuk berkas sendiri.
  final String? uid;

  /// Nama pemilik berkas untuk nama unduhannya bila yang membuka admin; kosong untuk berkas sendiri.
  final String pengirim;
  final String label;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: ValueKey('lihat-berkas-$qid'),
    onPressed: () => unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => DialogBerkasPendaftaran(programId: programId, qid: qid, uid: uid, judul: judul, pengirim: pengirim),
      ),
    ),
    icon: const Icon(Icons.attach_file),
    label: Text(label, semanticsLabel: '$label $judul'),
  );
}

/// Dialog berkas jawaban: gambar dipratinjau, keduanya bisa diunduh.
class DialogBerkasPendaftaran extends ConsumerStatefulWidget {
  const DialogBerkasPendaftaran({super.key, required this.programId, required this.qid, required this.judul, this.uid, this.pengirim = ''});

  final String programId;
  final String qid;
  final String judul;
  final String? uid;
  final String pengirim;

  @override
  ConsumerState<DialogBerkasPendaftaran> createState() => _DialogBerkasPendaftaranState();
}

class _DialogBerkasPendaftaranState extends ConsumerState<DialogBerkasPendaftaran> {
  late final Future<BerkasKabar> _berkas = ref.read(fungsiBimbelProvider).ambilBerkasPendaftaran(widget.programId, widget.qid, uid: widget.uid);

  /// Unduhan yang gagal. Tampil di dalam dialog, karena pesan bawah tertutup tirainya.
  String? _galat;

  void _gagal(String pesan) {
    if (mounted) setState(() => _galat = pesan);
  }

  Future<void> _unduh(BerkasKabar b, Uint8List data) async {
    setState(() => _galat = null);
    try {
      await ref.read(pengunduhByteProvider)(namaUnduhBerkas(widget.pengirim, namaBerkasJawaban(b.nama)), data, mime: b.tipe);
    } on UnsupportedError {
      _gagal('Unduh berkas hanya tersedia di versi web.');
    } catch (_) {
      _gagal('Berkas belum bisa diunduh. Coba lagi.');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<BerkasKabar>(
    future: _berkas,
    builder: (context, snap) {
      final b = snap.data;
      final data = b?.bytes;
      final Widget isi;
      if (snap.hasError) {
        isi = Spanduk(nada: Nada.bahaya, pesan: GalatBimbel.dari(snap.error!).pesan);
      } else if (b == null) {
        isi = const Memuat(pesan: 'Memuat berkas', lambat: false);
      } else if (data == null) {
        isi = const Spanduk(nada: Nada.bahaya, pesan: 'Berkas tidak bisa dibaca.');
      } else if (b.gambar) {
        isi = ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 520),
          child: Image.memory(
            data,
            fit: BoxFit.contain,
            semanticLabel: b.nama,
            errorBuilder: (context, error, stack) => const Text('Gambar tidak bisa ditampilkan. Unduh untuk membukanya.'),
          ),
        );
      } else {
        isi = Text('${b.nama} berupa PDF. Unduh untuk membukanya.');
      }
      return AlertDialog(
        title: const Text('Berkas jawaban'),
        content: IsiDialogBergulir(
          lebar: 560,
          galat: _galat,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            // Pertanyaannya bisa 200 huruf: di judul dialog, yang tidak bergulir, ia menghabiskan tinggi layar ponsel.
            children: [
              Text(widget.judul, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: Jarak.s3),
              isi,
            ],
          ),
        ),
        actions: [
          if (b != null && data != null) OutlinedButton.icon(onPressed: () => unawaited(_unduh(b, data)), icon: const Icon(Icons.download), label: const Text('Unduh')),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tutup')),
        ],
      );
    },
  );
}
