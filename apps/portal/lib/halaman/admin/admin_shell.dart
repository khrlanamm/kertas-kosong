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
  ];

  int get _terpilih => _menu.indexWhere((m) => lokasi.startsWith(m.rute)).clamp(0, _menu.length - 1);

  @override
  Widget build(BuildContext context) {
    final lebar = MediaQuery.sizeOf(context).width >= 900;
    if (!lebar) {
      return Scaffold(
        body: child,
        bottomNavigationBar: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Warna.garis))),
          child: NavigationBar(
            selectedIndex: _terpilih,
            onDestinationSelected: (i) => context.go(_menu[i].rute),
            destinations: [for (final m in _menu) NavigationDestination(icon: Icon(m.ikon), label: m.label)],
          ),
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _terpilih,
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
