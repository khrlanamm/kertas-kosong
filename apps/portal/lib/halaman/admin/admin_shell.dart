import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../widget/merek.dart';
import '../../widget/umum.dart';

class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.lokasi, required this.child});

  final String lokasi;
  final Widget child;

  static const _menu = [
    (ikon: Icons.app_registration, label: 'Program', rute: Rute.adminProgram),
    (ikon: Icons.edit_note, label: 'Tryout', rute: Rute.adminUjian),
    (ikon: Icons.quiz_outlined, label: 'Bank soal', rute: Rute.adminBankSoal),
    (ikon: Icons.people_outline, label: 'Pengguna', rute: Rute.adminPengguna),
    (ikon: Icons.school_outlined, label: 'Alumni', rute: Rute.adminAlumni),
    (ikon: Icons.campaign_outlined, label: 'Kabar', rute: Rute.adminKabar),
  ];

  /// Di bawah lebar ini bilah bawah hanya memuat lima menu pertama: enam label tidak muat satu baris di ponsel (390 dp,
  /// skala teks 1,3). Kabar umum tetap terbuka dari rel di layar lebar, dari bilah bawah di tablet, dan lewat alamatnya.
  static const double lebarEnamMenu = 480;

  static int _terpilih(List<({IconData ikon, String label, String rute})> menu, String lokasi) =>
      menu.indexWhere((m) => lokasi.startsWith(m.rute)).clamp(0, menu.length - 1);

  @override
  Widget build(BuildContext context) {
    final lebarLayar = MediaQuery.sizeOf(context).width;
    final lebar = lebarLayar >= 900;
    if (!lebar) {
      final menu = lebarLayar >= lebarEnamMenu ? _menu : _menu.take(5).toList();
      return Scaffold(
        body: child,
        bottomNavigationBar: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Warna.garis))),
          child: NavigationBar(
            selectedIndex: _terpilih(menu, lokasi),
            onDestinationSelected: (i) => context.go(menu[i].rute),
            destinations: [for (final m in menu) NavigationDestination(icon: Icon(m.ikon), label: m.label)],
          ),
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _terpilih(_menu, lokasi),
            labelType: NavigationRailLabelType.all,
            backgroundColor: Colors.white,
            leading: const Padding(
              padding: EdgeInsets.only(top: Jarak.s1, bottom: Jarak.s6),
              child: Column(
                children: [
                  MerekPortal(ukuran: 32, tampilTeks: false),
                  SizedBox(height: Jarak.s2),
                  Label('Admin', nada: Nada.sorot),
                ],
              ),
            ),
            onDestinationSelected: (i) => context.go(_menu[i].rute),
            destinations: [for (final m in _menu) NavigationRailDestination(icon: Icon(m.ikon), label: Text(m.label))],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}
