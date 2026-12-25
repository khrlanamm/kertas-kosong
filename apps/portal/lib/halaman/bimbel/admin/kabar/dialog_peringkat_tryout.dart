import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/model.dart' show Ujian;
import '../../../../data/providers.dart' show semuaUjianProvider, sesiUjianProvider;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../widget/konten.dart';
import '../../../../widget/umum.dart';
import '../../../admin/status_tryout.dart' show pesanBelumAdaSkor;
import 'susunan_kabar.dart';

/// Dialog **Sisipkan peringkat tryout**: pilih tryout milik program [programId] dan jumlah teratas (bawaan 10), lalu
/// kembalikan judulnya dan tabel Markdown peringkat, nama singkat, dan skor. Null bila dibatalkan.
Future<String?> tampilkanDialogPeringkatTryout(BuildContext context, {required String programId}) =>
    showDialog<String>(context: context, builder: (_) => _DialogPeringkatTryout(programId: programId));

class _DialogPeringkatTryout extends ConsumerStatefulWidget {
  const _DialogPeringkatTryout({required this.programId});

  final String programId;

  @override
  ConsumerState<_DialogPeringkatTryout> createState() => _DialogPeringkatTryoutState();
}

class _DialogPeringkatTryoutState extends ConsumerState<_DialogPeringkatTryout> {
  final TextEditingController _jumlah = TextEditingController(text: '10');
  String? _ujianId;

  @override
  void dispose() {
    _jumlah.dispose();
    super.dispose();
  }

  int get _n => (int.tryParse(_jumlah.text.trim()) ?? 10).clamp(1, 50);

  @override
  Widget build(BuildContext context) {
    final ujian = ref.watch(semuaUjianProvider);
    final milik = [
      for (final u in ujian.value ?? const <Ujian>[])
        if (u.programId == widget.programId) u,
    ];
    final terpilih = milik.where((u) => u.id == _ujianId).firstOrNull;
    final sesi = terpilih == null ? null : ref.watch(sesiUjianProvider(terpilih.id));
    final daftar = sesi?.value;
    final tabel = daftar == null ? null : peringkatTryoutMarkdown(terpilih!.judul, daftar, _n);
    final adaSkor = daftar != null && daftar.any((s) => s.skorRata != null);
    final Widget isi;
    if (ujian.isLoading && !ujian.hasValue) {
      isi = const Memuat(pesan: 'Memuat tryout');
    } else if (ujian.hasError && !ujian.hasValue) {
      isi = PesanGalat(GalatBimbel.dari(ujian.error!).pesan, ulangi: () => ref.invalidate(semuaUjianProvider));
    } else if (milik.isEmpty) {
      isi = const Kosong(
        ikon: Icons.quiz_outlined,
        judul: 'Belum ada tryout untuk program ini',
        pesan: 'Hubungkan tryout ke program ini di halaman Tryout, lalu coba lagi.',
      );
    } else {
      isi = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _ujianId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Tryout'),
            items: [for (final u in milik) DropdownMenuItem(value: u.id, child: Text(u.judul, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() => _ujianId = v),
          ),
          const SizedBox(height: Jarak.s3),
          TextField(
            controller: _jumlah,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Jumlah teratas', helperText: '1 sampai 50. Nama ditulis singkat (Siti A.).'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Jarak.s3),
          if (sesi != null && sesi.isLoading && !sesi.hasValue)
            const Memuat(pesan: 'Memuat hasil tryout')
          else if (sesi != null && sesi.hasError && !sesi.hasValue)
            PesanGalat(GalatBimbel.dari(sesi.error!).pesan, ulangi: () => ref.invalidate(sesiUjianProvider(terpilih!.id)))
          else if (daftar != null && !adaSkor)
            Kosong(ikon: Icons.calculate_outlined, judul: 'Belum ada skor', pesan: pesanBelumAdaSkor(terpilih!))
          else if (tabel != null) ...[
            if (peringkatTeratasTryout(daftar!, _n).length > _n) ...[
              Text('Termasuk peserta lain yang skornya sama.', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: Jarak.s2),
            ],
            Container(
              padding: const EdgeInsets.all(Jarak.s3),
              decoration: BoxDecoration(borderRadius: Sudut.rSedang, border: Border.all(color: Warna.garis)),
              child: Konten(tabel),
            ),
          ],
        ],
      );
    }
    return AlertDialog(
      title: const Text('Sisipkan peringkat tryout'),
      scrollable: true,
      content: SizedBox(width: 560, child: isi),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(onPressed: tabel != null && adaSkor ? () => Navigator.pop(context, tabel) : null, child: const Text('Sisipkan')),
      ],
    );
  }
}
