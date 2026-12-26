import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_bank.dart' show PemakaianBank;
import '../../../data/model.dart' show Soal, Ujian;
import '../../../data/providers.dart' show semuaUjianProvider, soalProvider;
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/umum.dart';
import '../../admin/status_tryout.dart';
import 'modul_bank.dart';
import 'penyedia_bank.dart' show bankDiTryoutProvider, bankSoalSatuProvider;

/// Letak satu soal bank di sebuah tryout: subtes dan nomornya di subtes itu.
({String subtes, int nomor})? letakDiTryout(Ujian ujian, List<Soal> soal, String soalId) {
  final s = soal.where((x) => x.id == soalId).firstOrNull;
  if (s == null) return null;
  final subtes = ujian.subtes.where((x) => x.id == s.subtesId).firstOrNull;
  // `soalProvider` sudah mengurutkan menurut `urutan`, sama dengan daftar di tab Subtes & soal.
  final nomor = soal.where((x) => x.subtesId == s.subtesId).toList().indexOf(s) + 1;
  return (subtes: subtes == null ? s.subtesId : (subtes.singkatan.isEmpty ? subtes.nama : subtes.singkatan), nomor: nomor);
}

/// Pemakaian satu soal bank di tryout yang isinya memang masih memuat soal itu. Catatannya (`dipakaiDi`) bisa tertinggal sesudah soalnya
/// dikeluarkan atau tryoutnya dihapus. Selama isi tryoutnya belum termuat, catatannya dianggap berlaku.
final pemakaianBerlakuProvider = Provider.autoDispose.family<List<PemakaianBank>, String>((ref, id) {
  final susunan = ref.watch(susunanBankProvider).value;
  if (susunan == null) return const [];
  final catatan = susunan.cari(id)?.dipakai ?? ref.watch(bankSoalSatuProvider(id)).value?.dipakaiDi ?? const <PemakaianBank>[];
  return [
    for (final p in catatan)
      if (ref.watch(bankDiTryoutProvider(p.ujianId))?.contains(id) ?? true) p,
  ];
});

/// Bagian "Dipakai di" pada halaman soal bank: tryout, subtes, nomor, dan status tryout; tiap baris membuka soal itu di
/// editor tryout. Tryout yang sudah dihapus dan soal yang sudah dikeluarkan dari tryout tidak ditampilkan.
class BagianPemakaian extends ConsumerWidget {
  const BagianPemakaian(this.soal, {super.key});

  final SoalBernomor soal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final daftar = ref.watch(semuaUjianProvider);
    if (soal.sudahDipakai && !daftar.hasValue) {
      if (!daftar.hasError) return Text('Memuat pemakaian di tryout', style: tema.textTheme.bodySmall);
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Daftar tryout belum bisa dimuat, jadi pemakaian soal ini belum diketahui.', style: tema.textTheme.bodySmall),
          TextButton(onPressed: () => ref.invalidate(semuaUjianProvider), child: const Text('Coba lagi')),
        ],
      );
    }
    final ujian = {for (final u in daftar.value ?? const <Ujian>[]) u.id: u};
    final sekarang = ref.watch(sekarangMenitProvider);
    final baris = <({PemakaianBank p, Ujian ujian, String letak})>[];
    var dikeluarkan = false;
    for (final p in soal.dipakai) {
      final u = ujian[p.ujianId];
      if (u == null) continue;
      final isi = ref.watch(soalProvider(p.ujianId));
      final letak = isi.hasValue ? letakDiTryout(u, isi.value!, p.soalId) : null;
      if (isi.hasValue && letak == null) {
        dikeluarkan = true;
        continue;
      }
      baris.add((p: p, ujian: u, letak: letak == null ? '' : '${letak.subtes} nomor ${letak.nomor}'));
    }
    if (baris.isEmpty) {
      // Catatan lama yang tertinggal tetap menjadi titik di kotak nomor; jelaskan supaya tidak tampak bertentangan.
      return Text(
        dikeluarkan ? 'Pernah dipakai, tetapi sudah dikeluarkan dari tryoutnya.' : 'Belum dipakai di tryout mana pun.',
        style: tema.textTheme.bodySmall,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Dipakai di ${baris.length} tryout', style: tema.textTheme.titleSmall),
        const SizedBox(height: Jarak.s2),
        for (final b in baris)
          Padding(
            padding: const EdgeInsets.only(bottom: Jarak.s2),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('pemakaian-${b.p.ujianId}'),
                onTap: () => context.go(Rute.adminUjianSoal(b.p.ujianId, b.p.soalId)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: Jarak.s2,
                          runSpacing: Jarak.s1,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              b.ujian.judul,
                              style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta900),
                            ),
                            if (b.letak.isNotEmpty) Text(b.letak, style: tema.textTheme.bodyMedium),
                            _LabelTryout(statusTryout(b.ujian, sekarang)),
                          ],
                        ),
                      ),
                      const ExcludeSemantics(child: Icon(Icons.chevron_right, color: Warna.teksRedup)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LabelTryout extends StatelessWidget {
  const _LabelTryout(this.status);

  final StatusTryout status;

  @override
  Widget build(BuildContext context) =>
      status.nada == null ? Label(status.labelKartu, warna: Warna.teksRedup) : Label(status.labelKartu, nada: status.nada);
}
