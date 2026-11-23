import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/providers_bimbel.dart' show keanggotaanSayaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/umum.dart';
import 'penyedia_bank.dart';
import 'tampilan_bank.dart';

/// Soal saya (rute /soal-saya, dalam cangkang anggota): daftar soal buatan tentor sendiri dengan status, saringan status dan
/// mapel, dan tombol soal baru.
class HalamanSoalSaya extends ConsumerStatefulWidget {
  const HalamanSoalSaya({super.key});

  @override
  ConsumerState<HalamanSoalSaya> createState() => _HalamanSoalSayaState();
}

class _HalamanSoalSayaState extends ConsumerState<HalamanSoalSaya> {
  StatusBank? _status;
  String? _mapel;

  @override
  Widget build(BuildContext context) {
    final akses = ref.watch(aksesTentorProvider);
    return akses.when(
      loading: () => const Memuat(pesan: 'Memuat data tentor'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(keanggotaanSayaProvider)),
      data: (a) {
        if (a == null) {
          return const Lebar(
            child: Kosong(
              ikon: Icons.quiz_outlined,
              judul: 'Halaman ini untuk tentor',
              pesan: 'Soal ditulis oleh tentor yang sudah diterima di program.',
            ),
          );
        }
        final soal = ref.watch(bankSoalSayaProvider);
        return soal.when(
          loading: () => const Memuat(pesan: 'Memuat soal'),
          error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSayaProvider)),
          data: (daftar) => _Isi(
            akses: a,
            semua: daftar,
            status: _status,
            mapel: _mapel,
            ubahStatus: (s) => setState(() => _status = s),
            ubahMapel: (m) => setState(() => _mapel = m),
          ),
        );
      },
    );
  }
}

class _Isi extends StatelessWidget {
  const _Isi({required this.akses, required this.semua, required this.status, required this.mapel, required this.ubahStatus, required this.ubahMapel});

  final AksesTentor akses;
  final List<SoalBank> semua;
  final StatusBank? status;
  final String? mapel;
  final ValueChanged<StatusBank?> ubahStatus;
  final ValueChanged<String?> ubahMapel;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    // Urut menurut waktu diperbarui (terbaru dulu); kueri sudah mengurutkan, ini menjaga urutan bila data berubah lokal.
    final nol = DateTime.fromMillisecondsSinceEpoch(0);
    final urut = [...semua]..sort((a, b) => (b.diperbarui ?? nol).compareTo(a.diperbarui ?? nol));
    final idMapel = {...akses.mapel.map((m) => m.id), ...urut.map((s) => s.mapel)}.toList();
    final tampil = [
      for (final s in urut)
        if ((status == null || s.status == status) && (mapel == null || s.mapel == mapel)) s,
    ];
    int hitung(StatusBank? st) => st == null ? urut.length : urut.where((s) => s.status == st).length;

    return ListView(
      children: [
        Lebar(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text('Soal saya', style: tema.textTheme.headlineSmall),
                  FilledButton.icon(
                    onPressed: akses.bisaMenulis ? () => context.push(Rute.soalSayaDetail('baru')) : null,
                    icon: const Icon(Icons.add),
                    label: const Text('Soal baru'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Soal yang kamu tulis diperiksa admin dulu sebelum masuk ke bank soal tryout.', style: tema.textTheme.bodySmall),
              if (!akses.bisaMenulis) ...[
                const SizedBox(height: 12),
                _Info(
                  akses.berakhir
                      ? 'Program sudah selesai, jadi soal hanya bisa dilihat.'
                      : 'Kamu belum punya mapel di slot mana pun. Hubungi panitia untuk menulis soal.',
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final st in [null, ...StatusBank.values])
                    ChoiceChip(
                      label: Text('${st?.label ?? 'Semua'} (${hitung(st)})'),
                      selected: status == st,
                      onSelected: (_) => ubahStatus(st),
                    ),
                ],
              ),
              if (idMapel.length > 1) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  key: ValueKey('mapel-${mapel ?? ''}'),
                  initialValue: idMapel.contains(mapel) ? mapel : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Mapel'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Semua mapel')),
                    for (final id in idMapel)
                      DropdownMenuItem<String?>(
                        value: id,
                        child: Text(akses.namaMapel(id), overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: ubahMapel,
                ),
              ],
              const SizedBox(height: 16),
              if (semua.isEmpty)
                Kosong(
                  ikon: Icons.quiz_outlined,
                  judul: 'Belum ada soal',
                  pesan: 'Tulis soal pertamamu. Simpan sebagai draf dulu, ajukan kalau sudah siap.',
                  aksi: akses.bisaMenulis
                      ? FilledButton(onPressed: () => context.push(Rute.soalSayaDetail('baru')), child: const Text('Soal baru'))
                      : null,
                )
              else if (tampil.isEmpty)
                const Kosong(ikon: Icons.filter_alt_off_outlined, judul: 'Tidak ada soal yang cocok', pesan: 'Ubah saringan status atau mapel.')
              else
                for (final s in tampil)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _KartuSoal(soal: s, namaMapel: akses.namaMapel(s.mapel)),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: Warna.tintaMuda, borderRadius: BorderRadius.circular(12)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, size: 20, color: Warna.tintaTua, semanticLabel: 'Informasi'),
        const SizedBox(width: 10),
        Expanded(child: Text(teks)),
      ],
    ),
  );
}

class _KartuSoal extends StatelessWidget {
  const _KartuSoal({required this.soal, required this.namaMapel});

  final SoalBank soal;
  final String namaMapel;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final diperbarui = soal.diperbarui;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Rute.soalSayaDetail(soal.id)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  LabelStatusBank(soal.status),
                  Text(namaMapel, style: tema.textTheme.labelLarge),
                  Text('· ${soal.tipe.label}', style: tema.textTheme.bodySmall),
                ],
              ),
              const SizedBox(height: 8),
              Text(potonganSoal(soal.soal.teks), style: tema.textTheme.bodyLarge),
              if (diperbarui != null) ...[
                const SizedBox(height: 6),
                Text('Diperbarui ${formatTanggalSingkat(diperbarui)}', style: tema.textTheme.bodySmall),
              ],
              if (soal.status == StatusBank.perluRevisi && soal.catatanAdmin.isNotEmpty) ...[
                const SizedBox(height: 10),
                KotakCatatanAdmin(soal.catatanAdmin),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
