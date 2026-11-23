import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/model_program.dart' show PeranProgram;
import '../../data/bimbel/providers_bimbel.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../widget/bilah_atas.dart';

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

/// Menu menurut peran program. Akun tanpa konteks (admin yang melihat halaman anggota) memakai menu peserta.
const Map<PeranProgram, List<_ItemMenu>> _menuPeran = {
  PeranProgram.peserta: [_beranda, _jadwal, _perpustakaan, _peringkat, _tryout],
  PeranProgram.tentor: [_beranda, _jadwal, _perpustakaan, _soalSaya, _peringkat],
  PeranProgram.fasilitator: [_beranda, _jadwal, _perpustakaan, _peringkat],
};

/// Lebar mulai dari mana menu pindah dari bilah bawah ke rel samping.
const double lebarRelAnggota = 900;

/// Cangkang halaman anggota program: bilah atas kecil (nama program dan menu akun) dan menu per peran, berupa bilah bawah
/// di layar sempit dan rel samping di layar lebar (pola sama dengan `AdminShell`).
class AnggotaShell extends ConsumerWidget {
  const AnggotaShell({super.key, required this.lokasi, required this.child});

  /// Jalur halaman yang sedang tampil; menentukan item terpilih.
  final String lokasi;
  final Widget child;

  static List<_ItemMenu> _menuUntuk(KonteksSaya? konteks) {
    // Staf yang masih menunggu belum berhak atas menu staf.
    final peran = konteks != null && konteks.diterima ? konteks.peran : PeranProgram.peserta;
    return _menuPeran[peran]!;
  }

  int _terpilih(List<_ItemMenu> menu) {
    final i = menu.indexWhere((m) => lokasi == m.rute || lokasi.startsWith('${m.rute}/'));
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final konteks = ref.watch(konteksSayaProvider).value;
    final menu = _menuUntuk(konteks);
    final terpilih = _terpilih(menu);
    final judul = konteks?.program?.judul.trim() ?? '';
    final bilahAtas = AppBar(
      automaticallyImplyLeading: false,
      title: Text(judul.isEmpty ? 'Portal Bimbel' : judul, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: const [MenuAkun()],
    );
    void pilih(int i) => context.go(menu[i].rute);

    final lebar = MediaQuery.sizeOf(context).width >= lebarRelAnggota;
    if (!lebar) {
      return Scaffold(
        appBar: bilahAtas,
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: terpilih,
          onDestinationSelected: pilih,
          destinations: [
            for (final m in menu) NavigationDestination(icon: Icon(m.ikon), label: m.label, tooltip: m.label),
          ],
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
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Icon(Icons.school_outlined, color: Warna.tinta, size: 32, semanticLabel: 'Portal Bimbel'),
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
