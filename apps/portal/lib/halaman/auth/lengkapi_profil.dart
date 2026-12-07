import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../konfigurasi.dart';
import '../../rute_bimbel/tujuan_daftar.dart';
import '../../tema.dart';
import '../../widget/form_profil.dart';
import '../../widget/umum.dart';
import 'kerangka_gerbang.dart';
import 'langkah_daftar.dart';

class HalamanLengkapiProfil extends ConsumerStatefulWidget {
  const HalamanLengkapiProfil({super.key, this.ke});

  /// Tujuan sesudah gerbang; tautan pendaftaran dibawa terus.
  final String? ke;

  @override
  ConsumerState<HalamanLengkapiProfil> createState() => _HalamanLengkapiProfilState();
}

class _HalamanLengkapiProfilState extends ConsumerState<HalamanLengkapiProfil> {
  bool _sibuk = false;

  Future<void> _simpan(DataProfil d) async {
    final user = ref.read(authProvider).value;
    if (user == null) return;
    setState(() => _sibuk = true);
    try {
      await ref
          .read(repoProvider)
          .simpanProfilBaru(
            uid: user.uid,
            email: user.email ?? '',
            nama: d.nama,
            sekolah: d.sekolah,
            kelas: d.kelas,
            kota: d.kota,
            noHp: d.noHp,
          );
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Gagal menyimpan profil: $e', galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).value;
    final tema = Theme.of(context).textTheme;
    final tujuan = tujuanDaftar(widget.ke);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lengkapi profil'),
        actions: [
          TextButton(
            onPressed: () {
              final auth = ref.read(layananAuthProvider);
              tujuan == null ? auth.keluar() : auth.keluarTetapKeTujuan();
            },
            child: const Text('Keluar'),
          ),
        ],
      ),
      body: KerangkaGerbang(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (tujuan != null) ...[LangkahDaftar(tujuan: tujuan, langkah: 2), const SizedBox(height: Jarak.s5)],
            Semantics(header: true, child: Text('Halo! Isi data diri kamu dulu.', style: tema.headlineSmall)),
            const SizedBox(height: Jarak.s1),
            Text('Masuk sebagai ${user?.email ?? '-'}', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
            const SizedBox(height: Jarak.s6),
            FormProfil(
              nama: user?.displayName ?? '',
              tombol: 'Simpan dan lanjutkan',
              sibuk: _sibuk,
              mintaPersetujuan: true,
              urlPrivasi: '${Konfigurasi.urlWebsite}/privasi',
              onSimpan: _simpan,
            ),
          ],
        ),
      ),
    );
  }
}
