import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../widget/merek.dart';
import '../../widget/umum.dart';

typedef _Menu = ({IconData ikon, String label, String rute});

/// Kerangka panel admin dengan enam menu: rel samping mulai 900 dp di bawah [BilahMerekAdmin], bilah bawah di bawahnya. Bilah bawah memuat keenam menu
/// mulai [lebarEnamMenu]; di ponsel hanya empat menu pertama ditambah **Lainnya**, yang membuka lembar bawah berisi sisanya
/// (Alumni dan Kabar). Di dalam editor satu program, bilah bawah tidak tampil di ponsel dan bilah merek tidak tampil di layar
/// pendek ([tinggiPendek]): editor itu punya tombol Kembali sendiri, dan ruangnya dipakai isian.
class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.lokasi, required this.child});

  final String lokasi;
  final Widget child;

  static const List<_Menu> _menu = [
    (ikon: Icons.app_registration, label: 'Program', rute: Rute.adminProgram),
    (ikon: Icons.edit_note, label: 'Tryout', rute: Rute.adminUjian),
    (ikon: Icons.quiz_outlined, label: 'Bank soal', rute: Rute.adminBankSoal),
    (ikon: Icons.people_outline, label: 'Pengguna', rute: Rute.adminPengguna),
    (ikon: Icons.school_outlined, label: 'Alumni', rute: Rute.adminAlumni),
    (ikon: Icons.campaign_outlined, label: 'Kabar', rute: Rute.adminKabar),
  ];

  /// Di bawah lebar ini enam label tidak muat satu baris di bilah bawah (390 dp, skala teks besar), jadi bilah bawah memuat
  /// [_menuPonsel] menu pertama dan item **Lainnya** untuk sisanya.
  static const double lebarEnamMenu = 480;

  /// Di bawah tinggi ini (ponsel mendatar, atau jendela laptop yang diperbesar) bilah yang tidak penting menyingkir dari editor
  /// program supaya isiannya terlihat.
  static const double tinggiPendek = 480;

  /// Jumlah menu yang langsung tampil di bilah bawah ponsel; item kelima adalah **Lainnya**.
  static const int _menuPonsel = 4;

  /// Indeks menu untuk [lokasi] (halaman menu itu atau anaknya), atau null bila tidak ada menu yang cocok.
  static int? _terpilih(String lokasi) {
    final i = _menu.indexWhere((m) => lokasi == m.rute || lokasi.startsWith('${m.rute}/'));
    return i < 0 ? null : i;
  }

  @override
  Widget build(BuildContext context) {
    final Size(width: lebarLayar, height: tinggiLayar) = MediaQuery.sizeOf(context);
    final dalamProgram = lokasi.startsWith('${Rute.adminProgram}/');
    final pendek = tinggiLayar < tinggiPendek;
    final terpilih = _terpilih(lokasi);
    if (lebarLayar < 900) {
      final enam = lebarLayar >= lebarEnamMenu;
      final utama = enam ? _menu : _menu.sublist(0, _menuPonsel);
      final lainnya = enam ? const <_Menu>[] : _menu.sublist(_menuPonsel);
      // Halaman menu di dalam Lainnya menyorot item Lainnya.
      final indeks = terpilih == null ? null : (terpilih < utama.length ? terpilih : utama.length);
      // Label terpanjang: "Pengguna".
      final gayaLabel = gayaLabelBilah(context, lebarItem: lebarLayar / (utama.length + (lainnya.isEmpty ? 0 : 1)), lebarLabel: 58);
      Widget bilah = NavigationBar(
        labelTextStyle: indeks == null ? WidgetStatePropertyAll(gayaLabel.resolve(const {})) : gayaLabel,
        selectedIndex: indeks ?? 0,
        onDestinationSelected: (i) {
          if (i < utama.length) {
            context.go(utama[i].rute);
          } else {
            _bukaLainnya(context, lainnya, terpilih);
          }
        },
        destinations: [
          for (final m in utama) NavigationDestination(icon: Icon(m.ikon), label: m.label),
          if (lainnya.isNotEmpty) const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'Lainnya'),
        ],
      );
      if (indeks == null) {
        // NavigationBar selalu memilih satu item. Halaman di luar menu (saat ini tidak ada) tidak boleh tampak sebagai
        // halaman Program, jadi semua item digambar seperti tidak terpilih.
        final tema = NavigationBarTheme.of(context);
        bilah = NavigationBarTheme(
          data: tema.copyWith(
            indicatorColor: Colors.transparent,
            iconTheme: WidgetStatePropertyAll(tema.iconTheme?.resolve(const {})),
          ),
          child: bilah,
        );
      }
      // Satu Scaffold untuk kedua keadaan: isian yang belum disimpan tidak hilang saat ponsel diputar.
      return Scaffold(
        body: child,
        bottomNavigationBar: dalamProgram && (pendek || lebarLayar < 600)
            ? null
            : DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Warna.garis))),
                child: bilah,
              ),
      );
    }
    return Scaffold(
      appBar: dalamProgram && pendek ? null : const BilahMerekAdmin(),
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: terpilih,
            // Ponsel besar mendatar: enam butir lebih tinggi daripada layarnya.
            scrollable: true,
            labelType: NavigationRailLabelType.all,
            backgroundColor: Colors.white,
            onDestinationSelected: (i) => context.go(_menu[i].rute),
            destinations: [for (final m in _menu) NavigationRailDestination(icon: Icon(m.ikon), label: Text(m.label))],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }

  /// Lembar bawah **Lainnya**: menu yang tidak muat di bilah bawah ponsel. Bisa digulir bila teks diperbesar.
  void _bukaLainnya(BuildContext context, List<_Menu> menu, int? terpilih) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (lembar) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(Jarak.s2, 0, Jarak.s2, Jarak.s4),
          children: [
            for (final m in menu)
              ListTile(
                leading: Icon(m.ikon),
                title: Text(m.label),
                selected: terpilih != null && _menu[terpilih] == m,
                onTap: () {
                  Navigator.pop(lembar);
                  context.go(m.rute);
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Bilah merek panel admin di layar lebar (56 dp), di atas rel dan halaman: merek bertulisan yang membuka daftar Program,
/// lalu label **Admin**. Teks yang diperbesar di atas 1,3 memakai tanda kertas saja supaya muat di tinggi bilah.
class BilahMerekAdmin extends StatelessWidget implements PreferredSizeWidget {
  const BilahMerekAdmin({super.key});

  static const double tinggi = 56;

  @override
  Size get preferredSize => const Size.fromHeight(tinggi);

  @override
  Widget build(BuildContext context) {
    final ringkas = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Material(
      color: Colors.white,
      shape: const Border(bottom: BorderSide(color: Warna.garis)),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: tinggi,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Jarak.s2),
            child: Row(
              children: [
                MerekTautan(tujuan: Rute.adminProgram, ukuran: 32, ringkas: ringkas),
                const SizedBox(width: Jarak.s2),
                const Label('Admin', nada: Nada.sorot),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
