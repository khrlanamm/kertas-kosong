import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers.dart';
import '../rute_bimbel/rute_path.dart';
import '../tema.dart';
import 'keluar_akun.dart';
import 'lonceng_kabar.dart';

/// Tombol ikon **Ke beranda** untuk `AppBar.leading` halaman tanpa cangkang, hanya bila tidak ada halaman sebelumnya untuk
/// kembali (dibuka dari tautan atau dimuat ulang). Null membuat `AppBar` memakai tombol kembali bawaannya. `/beranda`
/// dialihkan router ke panel admin untuk admin dan ke `/daftar` untuk akun tanpa program.
Widget? tombolBerandaBilaPerlu(BuildContext context, {String tujuan = Rute.beranda}) => context.canPop()
    ? null
    : IconButton(tooltip: 'Ke beranda', icon: const Icon(Icons.home_outlined), onPressed: () => context.go(tujuan));

/// Menu akun di pojok kanan atas, didahului lonceng kabar ([LoncengKabar]). Selain urusan akun, menu ini memuat jalan pulang
/// yang sama dari halaman mana pun: **Beranda** (admin dialihkan router ke panel admin, akun tanpa program ke `/daftar`) dan
/// **Tryout** (tryout umum terbuka untuk semua akun).
class MenuAkun extends ConsumerWidget {
  const MenuAkun({super.key});

  /// Buka halaman akun di atas halaman ini, kecuali halaman itu sendiri yang sedang tampil: halaman kedua yang sama menutupi isian
  /// yang belum disimpan dan membuat Kembali harus ditekan dua kali.
  static void _buka(BuildContext context, String rute) {
    final router = GoRouter.of(context);
    if (router.state.uri.path != rute) router.push(rute);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(mainAxisSize: MainAxisSize.min, children: [const LoncengKabar(), _menu(context, ref)]);

  Widget _menu(BuildContext context, WidgetRef ref) {
    final pengguna = ref.watch(penggunaProvider).value;
    final inisial = (pengguna?.nama.trim().isNotEmpty ?? false) ? pengguna!.nama.trim()[0].toUpperCase() : '?';
    return PopupMenuButton<String>(
      tooltip: 'Akun',
      offset: const Offset(0, 48),
      onSelected: (v) async {
        switch (v) {
          case 'beranda':
            context.go(Rute.beranda);
          case 'tryout':
            context.go(Rute.ujian);
          case 'profil':
            _buka(context, Rute.profil);
          case 'sertifikat':
            _buka(context, Rute.sertifikat);
          case 'dataSaya':
            _buka(context, Rute.dataSaya);
          case 'admin':
            context.go(Rute.adminProgram);
          case 'keluar':
            await keluarAkun(context, ref);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(enabled: false, child: Text(pengguna?.email ?? '', style: const TextStyle(color: Warna.teksRedup))),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'beranda',
          child: ListTile(leading: Icon(Icons.home_outlined), title: Text('Beranda')),
        ),
        const PopupMenuItem(
          value: 'tryout',
          child: ListTile(leading: Icon(Icons.edit_note), title: Text('Tryout')),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'profil',
          child: ListTile(leading: Icon(Icons.person_outline), title: Text('Profil')),
        ),
        const PopupMenuItem(
          value: 'sertifikat',
          child: ListTile(leading: Icon(Icons.workspace_premium_outlined), title: Text('Sertifikat saya')),
        ),
        const PopupMenuItem(
          value: 'dataSaya',
          child: ListTile(leading: Icon(Icons.privacy_tip_outlined), title: Text('Data saya')),
        ),
        if (pengguna?.admin ?? false)
          const PopupMenuItem(
            value: 'admin',
            child: ListTile(leading: Icon(Icons.admin_panel_settings_outlined), title: Text('Panel admin')),
          ),
        const PopupMenuItem(
          value: 'keluar',
          child: ListTile(leading: Icon(Icons.logout), title: Text('Keluar')),
        ),
      ],
      // Sasaran sentuh 48 dp.
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: CircleAvatar(
              radius: 18,
              backgroundColor: Warna.tinta100,
              foregroundColor: Warna.tinta900,
              child: Text(inisial, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }
}
