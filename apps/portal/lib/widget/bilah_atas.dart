import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers.dart';
import '../rute_bimbel/rute_path.dart';
import '../tema.dart';
import 'lonceng_kabar.dart';

/// Menu akun di pojok kanan atas, didahului lonceng kabar ([LoncengKabar]).
class MenuAkun extends ConsumerWidget {
  const MenuAkun({super.key});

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
          case 'profil':
            context.push(Rute.profil);
          case 'sertifikat':
            context.push(Rute.sertifikat);
          case 'dataSaya':
            context.push(Rute.dataSaya);
          case 'anggota':
            context.go(Rute.beranda);
          case 'admin':
            context.go(Rute.adminProgram);
          case 'keluar':
            await ref.read(layananAuthProvider).keluar();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(enabled: false, child: Text(pengguna?.email ?? '', style: const TextStyle(color: Warna.teksRedup))),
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
        if (pengguna?.admin ?? false) ...[
          const PopupMenuItem(
            value: 'admin',
            child: ListTile(leading: Icon(Icons.admin_panel_settings_outlined), title: Text('Panel admin')),
          ),
          const PopupMenuItem(
            value: 'anggota',
            child: ListTile(leading: Icon(Icons.school_outlined), title: Text('Tampilan anggota')),
          ),
        ],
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
