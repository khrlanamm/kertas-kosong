import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/umum.dart';
import 'tab_hasil.dart';
import 'tab_pengaturan.dart';
import 'tab_soal.dart';

/// Editor satu tryout: tab Pengaturan, Subtes & soal, dan Hasil. Query `tab` (soal, hasil) memilih tab; `subtes` memilih
/// subtes di tab soal.
class HalamanEditorUjian extends ConsumerStatefulWidget {
  const HalamanEditorUjian({super.key, required this.ujianId, this.tab, this.subtes});

  final String ujianId;
  final String? tab;
  final String? subtes;

  @override
  ConsumerState<HalamanEditorUjian> createState() => _HalamanEditorUjianState();
}

class _HalamanEditorUjianState extends ConsumerState<HalamanEditorUjian> with SingleTickerProviderStateMixin {
  // TabController milik halaman, bukan DefaultTabController berkunci tab: mengganti kunci membangun ulang semua tab dan
  // membuang suntingan Pengaturan yang belum disimpan.
  // Dibuat di initState, bukan malas di build: halaman yang gagal memuat tidak pernah membaca `_tab`, dan pembuatan malas
  // di dispose meminta ticker dari elemen yang sudah dilepas.
  late final TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this, initialIndex: _indeks(widget.tab));
  }

  static int _indeks(String? tab) => switch (tab) {
    'soal' => 1,
    'hasil' => 2,
    _ => 0,
  };

  @override
  void didUpdateWidget(HalamanEditorUjian lama) {
    super.didUpdateWidget(lama);
    // `?tab=` berubah, mis. kembali dari editor soal ke `?tab=soal`. Selama editor soal (rute anak) terbuka di atas
    // halaman ini, query halaman ini ikut berganti; itu bukan permintaan pindah tab.
    if (widget.tab != lama.tab && (ModalRoute.isCurrentOf(context) ?? true)) {
      final i = _indeks(widget.tab);
      if (_tab.index != i) _tab.animateTo(i);
    }
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  void _keDaftar() => context.go(Rute.adminUjian);

  @override
  Widget build(BuildContext context) {
    final ujian = ref.watch(ujianProvider(widget.ujianId));
    return ujian.when(
      loading: () => const Scaffold(body: Memuat(pesan: 'Memuat tryout')),
      error: (e, _) => Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: _keDaftar)),
        body: PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(ujianProvider(widget.ujianId))),
      ),
      data: (Ujian? u) {
        if (u == null) {
          return Scaffold(
            appBar: AppBar(leading: BackButton(onPressed: _keDaftar)),
            body: const PesanGalat('Tryout tidak ditemukan.'),
          );
        }
        void coba() => context.push('/ujian/${u.id}');
        // Di ponsel tombol berlabel memakan seluruh bilah atas (judul hilang, aksi meluap): cukup ikon bertooltip.
        final sempit = MediaQuery.sizeOf(context).width < 600;
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: _keDaftar),
            title: JudulBilah(u.judul),
            actions: [
              if (sempit)
                IconButton(onPressed: coba, tooltip: 'Coba sebagai peserta', icon: const Icon(Icons.play_circle_outline))
              else
                TextButton.icon(onPressed: coba, icon: const Icon(Icons.play_circle_outline), label: const Text('Coba sebagai peserta')),
              const MenuAkun(),
            ],
            bottom: TabBar(
              controller: _tab,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: const [
                Tab(text: 'Pengaturan'),
                Tab(text: 'Subtes & soal'),
                Tab(text: 'Hasil'),
              ],
            ),
          ),
          body: TabBarView(
            controller: _tab,
            children: [
              // Berkunci tryout: halaman ini dipakai ulang saat berpindah langsung antar tryout, suntingannya tidak boleh ikut.
              TabPengaturan(key: ValueKey(u.id), ujian: u),
              TabSoal(ujian: u, subtesAwal: widget.subtes),
              TabHasil(ujian: u),
            ],
          ),
        );
      },
    );
  }
}
