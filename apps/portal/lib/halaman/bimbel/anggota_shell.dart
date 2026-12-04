import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/model_program.dart' show PeranProgram;
import '../../data/bimbel/providers_bimbel.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/merek.dart';

class _ItemMenu {
  const _ItemMenu(this.ikon, this.label, this.rute);

  final IconData ikon;
  final String label;
  final String rute;
}

const _beranda = _ItemMenu(Icons.home_outlined, 'Beranda', Rute.beranda);
const _jadwal = _ItemMenu(Icons.calendar_month_outlined, 'Jadwal', Rute.jadwal);
const _perpustakaan = _ItemMenu(Icons.video_library_outlined, 'Perpustakaan', Rute.perpustakaan);
const _peringkat = _ItemMenu(Icons.leaderboard_outlined, 'Peringkat', Rute.peringkat);
const _tryout = _ItemMenu(Icons.edit_note, 'Tryout', Rute.ujian);
const _soalSaya = _ItemMenu(Icons.quiz_outlined, 'Soal saya', Rute.soalSaya);
const _konsultasi = _ItemMenu(Icons.school_outlined, 'Konsultasi', Rute.konsultasi);

/// Menu menurut peran program. Akun tanpa konteks (admin yang melihat halaman anggota) memakai menu peserta.
const Map<PeranProgram, List<_ItemMenu>> _menuPeran = {
  PeranProgram.peserta: [_beranda, _jadwal, _perpustakaan, _peringkat, _tryout],
  PeranProgram.tentor: [_beranda, _jadwal, _perpustakaan, _soalSaya, _peringkat],
  PeranProgram.fasilitator: [_beranda, _jadwal, _perpustakaan, _peringkat],
};

/// Lebar mulai dari mana menu pindah dari bilah bawah ke rel samping.
const double lebarRelAnggota = 900;

/// Cangkang halaman anggota program: bilah atas kecil (nama program dan menu akun) dan menu per peran, berupa bilah bawah
/// di layar sempit dan rel samping di layar lebar (pola sama dengan `AdminShell`). Rel layar lebar mendapat item tambahan
/// "Konsultasi" bila anggota diterima dan programnya membuka Konsultasi Jurusan; bilah bawah ponsel tetap paling banyak lima
/// item (keputusan pemilik), dan di sana halaman itu dibuka lewat kartu di beranda.
class AnggotaShell extends ConsumerWidget {
  const AnggotaShell({super.key, required this.lokasi, required this.child});

  /// Jalur halaman yang sedang tampil; menentukan item terpilih.
  final String lokasi;
  final Widget child;

  static List<_ItemMenu> _menuUntuk(KonteksSaya? konteks, {required bool lebar}) {
    // Staf yang masih menunggu belum berhak atas menu staf.
    final diterima = konteks != null && konteks.diterima ? konteks : null;
    final menu = _menuPeran[diterima?.peran ?? PeranProgram.peserta]!;
    if (lebar && diterima?.program?.konsultasiTerbuka == true) return [...menu, _konsultasi];
    return menu;
  }

  int _terpilih(List<_ItemMenu> menu) {
    final i = menu.indexWhere((m) => lokasi == m.rute || lokasi.startsWith('${m.rute}/'));
    // Halaman yang tidak ada di menu menyorot Beranda, termasuk /konsultasi di layar sempit (dibuka dari kartu beranda).
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final konteks = ref.watch(konteksSayaProvider).value;
    final lebar = MediaQuery.sizeOf(context).width >= lebarRelAnggota;
    final menu = _menuUntuk(konteks, lebar: lebar);
    final terpilih = _terpilih(menu);
    final judul = konteks?.program?.judul.trim() ?? '';
    // Di layar sempit tanda kertas ada di kiri bilah atas; di layar lebar tanda itu pindah ke puncak rel.
    final bilahAtas = AppBar(
      automaticallyImplyLeading: false,
      leading: lebar
          ? null
          : const Padding(
              padding: EdgeInsetsDirectional.only(start: Jarak.s4),
              child: SizedBox(width: 56, child: Center(child: MerekPortal(ukuran: 28, tampilTeks: false))),
            ),
      leadingWidth: lebar ? null : Jarak.s4 + 56,
      titleSpacing: lebar ? null : Jarak.s2,
      // Ponsel: judul program yang panjang boleh dua baris dengan huruf sedikit lebih kecil, bukan langsung terpotong. Teks yang
      // diperbesar tetap satu baris supaya muat di tinggi bilah.
      title: Text(
        judul.isEmpty ? 'Portal Bimbel' : judul,
        maxLines: !lebar && MediaQuery.textScalerOf(context).scale(1) < 1.3 ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: lebar ? null : Theme.of(context).textTheme.titleMedium?.copyWith(height: 1.2),
      ),
      actions: const [MenuAkun()],
    );
    void pilih(int i) => context.go(menu[i].rute);

    if (!lebar) {
      return Scaffold(
        appBar: bilahAtas,
        body: child,
        bottomNavigationBar: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Warna.garis))),
          child: NavigationBar(
            selectedIndex: terpilih,
            onDestinationSelected: pilih,
            destinations: [
              for (final m in menu) NavigationDestination(icon: Icon(m.ikon), label: m.label, tooltip: m.label),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: terpilih,
            labelType: NavigationRailLabelType.all,
            backgroundColor: Colors.white,
            leading: const Padding(
              padding: EdgeInsets.only(top: Jarak.s1, bottom: Jarak.s6),
              child: MerekPortal(ukuran: 32, tampilTeks: false),
            ),
            onDestinationSelected: pilih,
            destinations: [for (final m in menu) NavigationRailDestination(icon: Icon(m.ikon), label: Text(m.label))],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: Scaffold(appBar: bilahAtas, body: child)),
        ],
      ),
    );
  }
}
