import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_presensi.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../layanan/bimbel/hasil_fungsi.dart';
import '../../../../tema.dart';
import '../../../../widget/spanduk.dart' show Spanduk;
import '../../../../widget/umum.dart' show batasDialog;
import '../pemantauan/penyedia.dart';
import '../pendaftar/saring.dart' show IdentitasPeserta;
import 'susunan_peringkat.dart' show keteranganPeserta, namaPeserta, teksPoinAdmin;

/// Dialog "Koreksi poin" satu peserta. Memanggil `koreksiPoin` sendiri dan tetap terbuka bila gagal, supaya admin bisa
/// mencoba lagi dengan id koreksi yang SAMA (idempoten: tidak menerapkan dua kali bila percobaan pertama sebenarnya sampai).
/// Mengembalikan hasil server bila berhasil, null bila dibatalkan. [padaGagal] dipanggil setiap kali kirimannya gagal: bila
/// jawabannya yang hilang, koreksinya mungkin sudah tersimpan walau dialognya lalu dibatalkan.
Future<HasilKoreksi?> tampilkanDialogKoreksi(
  BuildContext context, {
  required String programId,
  required Skor skor,
  required void Function(GalatBimbel galat) padaGagal,
  IdentitasPeserta? identitas,
}) => showDialog<HasilKoreksi>(context: context, builder: (_) => _DialogKoreksi(programId: programId, skor: skor, identitas: identitas, padaGagal: padaGagal));

class _DialogKoreksi extends ConsumerStatefulWidget {
  const _DialogKoreksi({required this.programId, required this.skor, required this.identitas, required this.padaGagal});

  final String programId;
  final Skor skor;
  final void Function(GalatBimbel galat) padaGagal;

  /// Null: yang tampil nama di papannya saja.
  final IdentitasPeserta? identitas;

  @override
  ConsumerState<_DialogKoreksi> createState() => _DialogKoreksiState();
}

class _DialogKoreksiState extends ConsumerState<_DialogKoreksi> {
  final TextEditingController _delta = TextEditingController();
  final TextEditingController _alasan = TextEditingController();
  bool _dicoba = false;
  bool _sibuk = false;
  String? _galatKirim;

  /// Id koreksi untuk semua percobaan di dialog ini, juga bila isinya diubah: kiriman yang jawabannya hilang mungkin sudah
  /// tersimpan, dan hanya dengan id yang sama server bisa menolak menambahkannya sebagai koreksi kedua. Dimulai dari id yang masih
  /// menggantung dari dialog sebelumnya ([koreksiMenggantungProvider]).
  late String? _id = _menggantung[_kunci];

  late final Map<String, String> _menggantung = ref.read(koreksiMenggantungProvider);
  String get _kunci => '${widget.programId}/${widget.skor.uid}';

  /// Koreksi dari dialog sebelumnya belum dijawab server saat dialog ini dibuka.
  late final bool _belumTerjawab = _id != null;

  @override
  void dispose() {
    _delta.dispose();
    _alasan.dispose();
    super.dispose();
  }

  /// Bilangan bulat dari teks ("5", "+5", "-3"), atau null bila bukan bilangan bulat.
  int? get _nilaiDelta {
    final teks = _delta.text.trim();
    if (!RegExp(r'^[+-]?\d{1,6}$').hasMatch(teks)) return null;
    return int.tryParse(teks.startsWith('+') ? teks.substring(1) : teks);
  }

  String? get _galatDelta {
    final n = _nilaiDelta;
    const maks = Kontrak.batasKoreksiDeltaMaks;
    if (n == null) return 'Isi bilangan bulat, mis. 5 atau -3.';
    if (n == 0) return 'Perubahan poin tidak boleh 0.';
    if (n.abs() > maks) return 'Perubahan poin paling banyak $maks (naik atau turun).';
    return null;
  }

  String? get _galatAlasan {
    final panjang = _alasan.text.trim().length;
    if (panjang < Kontrak.batasKoreksiAlasanMin) return 'Alasan minimal ${Kontrak.batasKoreksiAlasanMin} karakter.';
    if (panjang > Kontrak.batasKoreksiAlasanMaks) return 'Alasan maksimal ${Kontrak.batasKoreksiAlasanMaks} karakter.';
    return null;
  }

  Future<void> _kirim() async {
    if (_sibuk) return;
    setState(() => _dicoba = true);
    if (_galatDelta != null || _galatAlasan != null) return;
    final delta = _nilaiDelta!;
    final alasan = _alasan.text.trim();
    final id = _id ??= ref.read(pembuatIdKoreksiProvider)();
    setState(() {
      _sibuk = true;
      _galatKirim = null;
    });
    try {
      final hasil = await ref.read(fungsiBimbelProvider).koreksiPoin(
        programId: widget.programId,
        uid: widget.skor.uid,
        delta: delta,
        alasan: alasan,
        idKoreksi: id,
      );
      _menggantung.remove(_kunci);
      if (mounted) Navigator.pop(context, hasil);
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      widget.padaGagal(galat);
      // Id ini sudah tersimpan dengan isi lain: kiriman sebelumnya sampai. Simpan berikutnya koreksi tersendiri.
      final sudahAda = galat.kode == 'already-exists';
      if (galat.jawabanHilang) _menggantung[_kunci] = id;
      if (sudahAda) _menggantung.remove(_kunci);
      if (!mounted) return;
      setState(() {
        _sibuk = false;
        if (sudahAda) _id = null;
        _galatKirim = sudahAda
            ? _pesanSudahAda
            : galat.jawabanHilang
            ? '${galat.pesan} $_pesanMungkinTersimpan'
            : galat.pesan;
      });
    }
  }

  static const String _pesanMungkinTersimpan =
      'Koreksi ini mungkin sudah tersimpan. Tekan Simpan koreksi lagi untuk memastikannya: poinnya tidak akan berubah dua kali.';
  static const String _pesanBelumTerjawab =
      'Koreksi terakhir untuk peserta ini belum dijawab server, jadi poin di atas mungkin belum terbaru. Bila koreksi itu ternyata sudah '
      'tersimpan, poinnya tidak akan berubah dua kali.';
  static const String _pesanSudahAda =
      'Koreksi yang tadi dikirim ternyata sudah tersimpan, jadi isian ini belum dikirim. Tekan Batal untuk melihat poin terbarunya, atau '
      'tekan Simpan koreksi bila ini memang koreksi tambahan.';

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return PopScope(
      canPop: !_sibuk,
      child: AlertDialog(
        constraints: batasDialog,
        title: const Text('Koreksi poin'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(namaPeserta(widget.skor, widget.identitas), style: tema.titleSmall),
            Text(keteranganPeserta(widget.skor, widget.identitas), style: tema.bodySmall),
            const SizedBox(height: Jarak.s2),
            Text('Poin sekarang: ${teksPoinAdmin(widget.skor.poin)}'),
            if (_belumTerjawab) ...[
              const SizedBox(height: Jarak.s2),
              const Spanduk(nada: Nada.peringatan, pesan: _pesanBelumTerjawab),
            ],
            const SizedBox(height: Jarak.s1),
            const Text('Koreksi tercatat, dan peserta membaca alasannya di Riwayat poin. Koreksi tidak boleh membuat poin peserta menjadi negatif.'),
            const SizedBox(height: Jarak.s4),
            TextField(
              controller: _delta,
              enabled: !_sibuk,
              // Papan angka iPhone tidak punya tanda minus. Koma dan titik dibiarkan terketik lalu ditolak, seperti `formatterAngka`.
              keyboardType: TextInputType.text,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+,.\-]'))],
              decoration: InputDecoration(
                labelText: 'Perubahan poin',
                helperText: 'Bilangan bulat selain 0, paling banyak ${Kontrak.batasKoreksiDeltaMaks}. Contoh: 5 atau -3.',
                helperMaxLines: 3,
                errorText: _dicoba ? _galatDelta : null,
                errorMaxLines: 3,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Jarak.s3),
            TextField(
              controller: _alasan,
              enabled: !_sibuk,
              minLines: 2,
              maxLines: 4,
              maxLength: Kontrak.batasKoreksiAlasanMaks,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Alasan',
                helperText: 'Minimal ${Kontrak.batasKoreksiAlasanMin} karakter. Peserta membaca alasan ini.',
                helperMaxLines: 3,
                errorText: _dicoba ? _galatAlasan : null,
                errorMaxLines: 3,
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_galatKirim != null) ...[
              const SizedBox(height: Jarak.s2),
              Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline, size: 20, color: Warna.salah),
                    const SizedBox(width: Jarak.s2),
                    Expanded(
                      child: Text(_galatKirim!, style: const TextStyle(color: Warna.salah)),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          // Fokus awal supaya Escape langsung sampai ke dialog.
          TextButton(autofocus: true, onPressed: _sibuk ? null : () => Navigator.pop(context), child: const Text('Batal')),
          FilledButton(onPressed: _sibuk ? null : _kirim, child: Text(_sibuk ? 'Menyimpan...' : 'Simpan koreksi')),
        ],
      ),
    );
  }
}
