import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_program.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/penempatan.dart';

/// Pilih satu kandidat untuk satu sel. [kandidat] sudah disaring ke yang boleh dipilih (diterima, peran cocok, belum dipakai
/// di tempat lain). Mengembalikan uid yang dipilih, atau null bila dibatalkan.
Future<String?> pilihOrangPenempatan(
  BuildContext context, {
  required String judul,
  required String mapelId,
  required ProgramBimbel program,
  required List<KandidatPenempatan> kandidat,
  required String peranLabel,
  required int jumlahMenunggu,
}) => showDialog<String>(
  context: context,
  builder: (_) => _PemilihOrang(judul: judul, mapelId: mapelId, program: program, kandidat: kandidat, peranLabel: peranLabel, jumlahMenunggu: jumlahMenunggu),
);

class _PemilihOrang extends StatefulWidget {
  const _PemilihOrang({required this.judul, required this.mapelId, required this.program, required this.kandidat, required this.peranLabel, required this.jumlahMenunggu});

  final String judul;
  final String mapelId;
  final ProgramBimbel program;
  final List<KandidatPenempatan> kandidat;
  final String peranLabel;
  final int jumlahMenunggu;

  @override
  State<_PemilihOrang> createState() => _PemilihOrangState();
}

class _PemilihOrangState extends State<_PemilihOrang> {
  final TextEditingController _cari = TextEditingController();

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  String _mapelKandidat(KandidatPenempatan k) {
    if (k.pilihanMapel.isEmpty) return 'Belum memilih mapel';
    return 'Memilih: ${k.pilihanMapel.map((m) => widget.program.mapelId(m)?.tampil ?? m).join(', ')}';
  }

  Widget _baris(KandidatPenempatan k) {
    final cocok = cocokPreferensi(k, widget.mapelId);
    final warna = cocok ? Warna.benar : Warna.raguTeks;
    return ListTile(
      key: ValueKey('kandidat-${k.uid}'),
      onTap: () => Navigator.of(context).pop(k.uid),
      title: Text(k.nama, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_mapelKandidat(k)),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(cocok ? Icons.thumb_up_alt_outlined : Icons.info_outline, size: 16, color: warna),
              const SizedBox(width: 4),
              Flexible(
                child: Text(cocok ? 'Cocok preferensi' : 'Bukan pilihan mapel ini', style: TextStyle(color: warna, fontWeight: FontWeight.w600, fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _cari.text.trim().toLowerCase();
    final tampil = [for (final k in widget.kandidat) if (q.isEmpty || k.nama.toLowerCase().contains(q)) k];
    final ukuran = MediaQuery.sizeOf(context);
    final tema = Theme.of(context).textTheme;
    // Bagian yang bisa panjang (judul, daftar, catatan) menggulir sendiri; pencarian dan tombol Batal tetap terlihat.
    final isi = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Semantics(header: true, child: Text(widget.judul, style: tema.titleMedium)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _cari,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Cari nama'),
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(height: 8),
        Flexible(
          flex: 3,
          child: tampil.isEmpty
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    widget.kandidat.isEmpty
                        ? 'Belum ada ${widget.peranLabel.toLowerCase()} yang diterima dan masih bebas. Terima pendaftarnya di langkah Pendaftar.'
                        : 'Tidak ada nama yang cocok dengan pencarian.',
                  ),
                )
              : ListView.builder(shrinkWrap: true, itemCount: tampil.length, itemBuilder: (context, i) => _baris(tampil[i])),
        ),
        if (widget.jumlahMenunggu > 0)
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text('${widget.jumlahMenunggu} pendaftar lain masih menunggu keputusan dan belum bisa dipilih.', style: tema.bodySmall),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal'))),
        ),
      ],
    );
    if (ukuran.width < 600) return Dialog.fullscreen(child: isi);
    return Dialog(
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 480, maxHeight: ukuran.height * 0.85), child: isi),
    );
  }
}
