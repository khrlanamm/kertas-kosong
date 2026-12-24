import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../rute_bimbel/tujuan_daftar.dart';
import '../../tema.dart';
import '../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../widget/form_profil.dart';
import '../../widget/keluar_akun.dart';
import '../../widget/umum.dart';
import 'kerangka_gerbang.dart';
import 'langkah_daftar.dart';

/// Gerbang profil (`/lengkapi-profil`): akun yang belum punya profil lengkap ditahan di sini (kecuali admin). Router
/// membawa pengguna ke tujuan aslinya ([ke]) begitu profilnya lengkap.
class HalamanLengkapiProfil extends ConsumerStatefulWidget {
  const HalamanLengkapiProfil({super.key, this.ke});

  /// Tujuan sesudah gerbang; tautan pendaftaran dibawa terus.
  final String? ke;

  @override
  ConsumerState<HalamanLengkapiProfil> createState() => _HalamanLengkapiProfilState();
}

class _HalamanLengkapiProfilState extends ConsumerState<HalamanLengkapiProfil> {
  /// Sudah punya dokumen profil saat halaman dibuka. Dicatat sekali supaya judul tidak berubah di tengah penyimpanan.
  bool? _sudahPunya;
  late final PenandaSuntingan _penanda;

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
  }

  @override
  void dispose() {
    _penanda.lepas(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).value;
    final pengguna = ref.watch(penggunaProvider);
    final tema = Theme.of(context).textTheme;
    final tujuan = tujuanDaftar(widget.ke);
    final memuat = user == null || (pengguna.isLoading && !pengguna.hasValue);
    if (!memuat) _sudahPunya ??= pengguna.value != null;
    final punya = _sudahPunya ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lengkapi profil'),
        actions: [
          TextButton(
            onPressed: () => keluarAkun(context, ref, tetapKeTujuan: tujuan != null),
            child: const Text('Keluar'),
          ),
        ],
      ),
      body: memuat
          ? const Memuat(pesan: 'Memuat profil')
          : KerangkaGerbang(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (tujuan != null) ...[LangkahDaftar(tujuan: tujuan, langkah: 2), const SizedBox(height: Jarak.s5)],
                  Semantics(header: true, child: Text(punya ? 'Lengkapi profilmu dulu.' : 'Halo! Isi data diri kamu dulu.', style: tema.headlineSmall)),
                  const SizedBox(height: Jarak.s1),
                  Text('Masuk sebagai ${user.email ?? '-'}', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
                  const SizedBox(height: Jarak.s2),
                  Text(
                    punya
                        ? 'Ada data wajib yang belum lengkap. Kolom yang kurang ditandai merah.'
                        : 'Semua kolom wajib diisi. Data ini dipakai untuk setiap pendaftaran, jadi cukup diisi sekali.',
                    style: tema.bodyMedium,
                  ),
                  const SizedBox(height: Jarak.s6),
                  FormProfil(
                    uid: user.uid,
                    email: user.email ?? '',
                    awal: pengguna.value,
                    namaAwal: user.displayName ?? '',
                    tombol: 'Simpan dan lanjutkan',
                    validasiAwal: punya,
                    onBerubah: (berubah) => _penanda.atur(this, berubah, lingkup: Rute.lengkapiProfil),
                  ),
                  const SizedBox(height: Jarak.s4),
                  // Tanpa mengisi apa pun lagi, data yang sudah tersimpan bisa dilihat dan diunduh, dan akunnya bisa dihapus.
                  TextButton.icon(
                    key: const ValueKey('gerbang-data-saya'),
                    onPressed: () => context.push(punya ? Rute.dataSaya : Rute.dataSayaBagian('hapus-akun')),
                    icon: Icon(punya ? Icons.privacy_tip_outlined : Icons.delete_outline, size: 18),
                    label: Text(punya ? 'Lihat, unduh, atau hapus data saya' : 'Tidak jadi memakai portal? Hapus akun ini', textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
    );
  }
}
