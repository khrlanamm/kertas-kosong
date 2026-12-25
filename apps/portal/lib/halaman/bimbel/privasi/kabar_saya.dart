import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kabar.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/kabar.dart' show labelOpsiKabar, namaBerkasJawaban, ukuranBerkasTeks;
import '../../../util/waktu.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../admin/kabar/hasil_kabar.dart' show pengunduhByteProvider;
import 'bagian_data.dart';
import 'data_saya_provider.dart';

// Bagian kabar di "Data saya": jawaban formulir kabar (dengan unduh berkas milik sendiri lewat `kelolaKabar.ambilBerkas`) dan
// status baca kabar (`bacaanKabar/{uid}`).

/// Jawaban formulir kabar milik saya, terbaru di atas. [judulProgram] memberi judul program menurut id bila terbaca.
class IsiJawabanKabar extends StatelessWidget {
  const IsiJawabanKabar({super.key, required this.daftar, required this.judulProgram});

  final List<JawabanKabarSaya> daftar;
  final String? Function(String programId) judulProgram;

  @override
  Widget build(BuildContext context) {
    if (daftar.isEmpty) return const PesanKosong('Belum ada formulir kabar yang kamu isi.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < daftar.length; i++) ...[
          if (i > 0) const Divider(height: Jarak.s8),
          _SatuJawaban(j: daftar[i], judulProgram: judulProgram(daftar[i].programId)),
        ],
      ],
    );
  }
}

class _SatuJawaban extends StatelessWidget {
  const _SatuJawaban({required this.j, this.judulProgram});

  final JawabanKabarSaya j;
  final String? judulProgram;

  /// Urutan pertanyaan: menurut formulir bila kabar terbaca (pertanyaan yang tidak dijawab dilewati), lalu sisa isian
  /// menurut id.
  List<(String, PertanyaanKabar?)> _urut() {
    final isian = j.jawaban.isian;
    final dariFormulir = [
      for (final q in j.kabar?.formulir?.pertanyaan ?? const <PertanyaanKabar>[])
        if (isian.containsKey(q.id)) (q.id, q),
    ];
    final sudah = {for (final e in dariFormulir) e.$1};
    final sisa = [
      for (final id in isian.keys)
        if (!sudah.contains(id)) id,
    ]..sort();
    return [...dariFormulir, for (final id in sisa) (id, null)];
  }

  @override
  Widget build(BuildContext context) {
    final jw = j.jawaban;
    final judul = j.kabar?.judul;
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(judul == null || judul.isEmpty ? 'Formulir ${jw.kabarId}' : judul, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(
            [
              judulProgram ?? teksTanpaNamaProgram,
              if (jw.dikirim != null) 'dikirim ${formatTanggalJam(jw.dikirim!)}',
              if (jw.diperbarui != null && jw.dikirim != null && jw.diperbarui!.isAfter(jw.dikirim!)) 'diubah ${formatTanggalJam(jw.diperbarui!)}',
            ].join(' · '),
            style: const TextStyle(color: Warna.teksRedup),
          ),
          if (j.kabar == null)
            const Padding(
              padding: EdgeInsets.only(top: Jarak.s1),
              child: Text('Kabarnya sudah tidak bisa dibaca, jadi pertanyaan dan pilihan tampil sebagai kode.', style: TextStyle(color: Warna.teksRedup)),
            ),
          for (final (id, q) in _urut()) _isian(id, q, jw.isian[id]!),
        ],
      ),
    );
  }

  Widget _isian(String id, PertanyaanKabar? q, IsianKabar isian) {
    final label = q == null || q.label.isEmpty ? id : q.label;
    final berkas = isian.berkas;
    if (berkas != null) {
      return Padding(
        padding: const EdgeInsets.only(top: Jarak.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BarisData(label, '${berkas.nama.isEmpty ? 'Berkas' : berkas.nama} (${_jenisBerkas(berkas.tipe)}, ${ukuranBerkasTeks(berkas.ukuran)})'),
            TombolBerkasJawabanSaya(key: ValueKey('berkas-jawaban-${j.programId}-${jw.kabarId}-$id'), programId: j.programId, kabarId: jw.kabarId, qid: id, berkas: berkas),
          ],
        ),
      );
    }
    final pilihan = isian.pilihan;
    final nilai = pilihan != null ? [for (final o in pilihan) q == null ? o : labelOpsiKabar(q, o)].join(', ') : (isian.teks ?? '');
    return BarisData(label, nilai);
  }

  JawabanKabar get jw => j.jawaban;
}

String _jenisBerkas(String tipe) => switch (tipe) {
  'application/pdf' => 'PDF',
  'image/jpeg' => 'JPG',
  'image/png' => 'PNG',
  'image/webp' => 'WebP',
  '' => 'jenis tidak diketahui',
  _ => tipe,
};

/// Unduh berkas jawaban milik sendiri. Berkas diminta dari server saat tombol ditekan dan langsung diunduh, tidak
/// disimpan di halaman ini.
class TombolBerkasJawabanSaya extends ConsumerStatefulWidget {
  const TombolBerkasJawabanSaya({super.key, required this.programId, required this.kabarId, required this.qid, required this.berkas});

  final String programId;
  final String kabarId;
  final String qid;
  final BerkasJawaban berkas;

  @override
  ConsumerState<TombolBerkasJawabanSaya> createState() => _TombolBerkasJawabanSayaState();
}

class _TombolBerkasJawabanSayaState extends ConsumerState<TombolBerkasJawabanSaya> {
  bool _memuat = false;
  String? _galat;

  Future<void> _unduh() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final b = await ref.read(fungsiBimbelProvider).ambilBerkasKabar(programId: widget.programId, id: widget.kabarId, qid: widget.qid);
      final bytes = b.bytes;
      if (bytes == null) {
        if (mounted) setState(() => _galat = 'Berkas tidak bisa dibaca.');
        return;
      }
      final nama = namaBerkasJawaban(b.nama.isNotEmpty ? b.nama : widget.berkas.nama);
      await ref.read(pengunduhByteProvider)(nama, bytes, mime: b.tipe.isNotEmpty ? b.tipe : widget.berkas.tipe);
      if (mounted) tampilkanPesan(context, 'Berkas diunduh.');
    } on UnsupportedError {
      if (mounted) setState(() => _galat = 'Unduh berkas hanya tersedia di versi web.');
    } catch (e) {
      if (mounted) setState(() => _galat = GalatBimbel.dari(e).pesan);
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: _memuat ? null : _unduh,
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
          icon: _memuat ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_outlined),
          label: Text(_memuat ? 'Mengunduh...' : 'Unduh berkas'),
        ),
      ),
      if (_galat != null) ...[
        const SizedBox(height: Jarak.s2),
        Spanduk(nada: Nada.bahaya, umumkan: true, pesan: _galat),
      ],
    ],
  );
}

/// Status baca kabar: kapan halaman Kabar terakhir dibuka dan popup yang sudah dikonfirmasi dengan Mengerti.
class IsiBacaanKabar extends StatelessWidget {
  const IsiBacaanKabar({super.key, required this.bacaan});

  final BacaanKabar? bacaan;

  @override
  Widget build(BuildContext context) {
    final b = bacaan;
    if (b == null) return const PesanKosong('Belum ada catatan baca kabar. Catatan dibuat saat kamu membuka halaman Kabar atau menekan Mengerti.');
    final t = b.terakhirDilihat;
    // Awal epoch dipakai saat popup dikonfirmasi sebelum halaman Kabar pernah dibuka.
    final dibuka = t != null && t.millisecondsSinceEpoch > 0 ? t : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BarisData('Halaman Kabar terakhir dibuka', dibuka == null ? 'Belum pernah' : formatTanggalJam(dibuka)),
        BarisData('Popup kabar yang sudah dikonfirmasi', b.dikonfirmasi.isEmpty ? 'Belum ada' : '${b.dikonfirmasi.length} kabar'),
        BarisData('Kode kabar yang dikonfirmasi', b.dikonfirmasi.join('\n'), tampilBilaKosong: false),
      ],
    );
  }
}
