import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_program.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/penempatan.dart';
import '../../../../widget/umum.dart' show NamaDialog;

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
    return 'Memilih: ${teksPilihanMapel(k.pilihanMapel, (m) => widget.program.mapelId(m)?.tampil ?? m)}';
  }

  Widget _baris(KandidatPenempatan k) {
    final nomor = nomorPilihan(k, widget.mapelId);
    final cocok = nomor != null;
    final warna = (cocok ? Nada.sukses : Nada.peringatan).ikon;
    return ListTile(
      key: ValueKey('kandidat-${k.uid}'),
      onTap: () => Navigator.of(context).pop(k.uid),
      title: Text(k.nama, style: Theme.of(context).textTheme.titleSmall),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_mapelKandidat(k)),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(cocok ? Icons.thumb_up_alt_outlined : Icons.info_outline, size: 16, color: warna),
              const SizedBox(width: Jarak.s1),
              Flexible(
                child: Text(teksPreferensi(nomor), style: Theme.of(context).textTheme.labelMedium?.copyWith(color: warna, fontWeight: FontWeight.w600)),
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
            padding: const EdgeInsets.fromLTRB(Jarak.s5, Jarak.s4, Jarak.s5, Jarak.s2),
            child: Semantics(header: true, child: Text(widget.judul, style: tema.titleMedium)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Jarak.s5),
          child: TextField(
            controller: _cari,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Cari nama'),
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(height: Jarak.s2),
        Flexible(
          flex: 3,
          child: tampil.isEmpty
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(Jarak.s5),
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
              padding: const EdgeInsets.fromLTRB(Jarak.s5, Jarak.s1, Jarak.s5, 0),
              child: Text('${widget.jumlahMenunggu} pendaftar lain masih menunggu keputusan dan belum bisa dipilih.', style: tema.bodySmall),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s1, Jarak.s3, Jarak.s2),
          child: Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal'))),
        ),
      ],
    );
    if (ukuran.width < 600) return Dialog.fullscreen(child: NamaDialog(judul: widget.judul, child: isi));
    return Dialog(
      child: NamaDialog(
        judul: widget.judul,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 480, maxHeight: ukuran.height * 0.85), child: isi),
      ),
    );
  }
}
