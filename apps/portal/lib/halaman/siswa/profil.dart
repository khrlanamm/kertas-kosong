import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../layanan/fungsi.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../util/versi_portal.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/form_profil.dart';
import '../../widget/umum.dart';

class HalamanProfil extends ConsumerStatefulWidget {
  const HalamanProfil({super.key});

  @override
  ConsumerState<HalamanProfil> createState() => _HalamanProfilState();
}

class _HalamanProfilState extends ConsumerState<HalamanProfil> {
  bool _sibuk = false;

  Future<void> _simpan(DataProfil d) async {
    final p = ref.read(penggunaProvider).value;
    if (p == null) return;
    setState(() => _sibuk = true);
    try {
      await ref.read(repoProvider).perbaruiProfil(p.uid, nama: d.nama, sekolah: d.sekolah, kelas: d.kelas, kota: d.kota, noHp: d.noHp);
      if (mounted) tampilkanPesan(context, 'Profil tersimpan.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Gagal menyimpan: $e', galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _hapusAkun() async {
    final ya = await konfirmasiKetik(
      context,
      judul: 'Hapus akun?',
      isi: 'Profil, pendaftaran, dan hasil tryout kamu akan dihapus permanen dan tidak bisa dikembalikan.',
      ya: 'Hapus akun',
    );
    if (!ya || !mounted) return;
    final fungsi = ref.read(fungsiProvider);
    final auth = ref.read(layananAuthProvider);
    setState(() => _sibuk = true);
    try {
      await fungsi.hapusAkunSaya();
      await auth.keluar();
    } catch (e) {
      if (mounted) {
        setState(() => _sibuk = false);
        tampilkanPesan(context, pesanGalat(e), galat: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(penggunaProvider).value;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(Rute.beranda)),
        title: const Text('Profil'),
        actions: const [MenuAkun()],
      ),
      body: p == null
          ? const Memuat()
          : SingleChildScrollView(
              child: Lebar(
                maks: 560,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.mail_outline),
                      title: Text(p.email),
                      subtitle: Text(p.admin ? 'Admin' : 'Siswa'),
                    ),
                    const SizedBox(height: 12),
                    FormProfil(
                      nama: p.nama,
                      sekolah: p.sekolah,
                      kelas: p.kelas,
                      kota: p.kota,
                      noHp: p.noHp,
                      tombol: 'Simpan perubahan',
                      sibuk: _sibuk,
                      onSimpan: _simpan,
                    ),
                    const SizedBox(height: 24),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: const Text('Data saya'),
                        subtitle: const Text('Lihat, unduh, atau hapus data yang tersimpan tentangmu'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push(Rute.dataSaya),
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => ref.read(layananAuthProvider).keluar(),
                      icon: const Icon(Icons.logout),
                      label: const Text('Keluar'),
                    ),
                    if (!p.admin) ...[
                      const SizedBox(height: 32),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _sibuk ? null : _hapusAkun,
                          style: TextButton.styleFrom(foregroundColor: Warna.salah),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Hapus akun dan data saya'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.info_outline),
                      title: const Text('Versi portal'),
                      subtitle: const Text(versiPortal),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
