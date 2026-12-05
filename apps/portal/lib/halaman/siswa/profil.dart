import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/fungsi.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../rute_bimbel/tentukan_redirect.dart' show layak;
import '../../tema.dart';
import '../../util/bimbel/jam_server.dart' show jamServerProvider;
import '../../util/versi_portal.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/bimbel/foto_akun.dart';
import '../../widget/form_profil.dart';
import '../../widget/kartu_bagian.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';

/// Halaman Profil (rute `/profil`): satu-satunya tempat mengubah data akun dan foto formal yang dipakai formulir
/// pendaftaran. Query [ke] (mis. formulir pendaftaran beserta query-nya) menampilkan tombol "Kembali ke formulir" dan membuat
/// halaman kembali ke sana setelah "Simpan perubahan" berhasil. [ke] hanya dipakai bila lolos pemeriksaan yang sama dengan
/// `ke` router ([layak]: jalur dalam portal); selain itu diabaikan.
class HalamanProfil extends ConsumerStatefulWidget {
  const HalamanProfil({super.key, this.ke});

  final String? ke;

  @override
  ConsumerState<HalamanProfil> createState() => _HalamanProfilState();
}

class _HalamanProfilState extends ConsumerState<HalamanProfil> {
  bool _sibuk = false;

  /// Tujuan kembali yang aman, atau null.
  String? get _ke => layak(widget.ke) ? widget.ke : null;

  /// Kembali ke formulir: tutup halaman ini bila dibuka di atas formulir (isian formulir yang belum terkirim tetap ada),
  /// selain itu buka [ke].
  void _kembaliKe(String ke) => context.canPop() ? context.pop() : context.go(ke);

  Future<void> _simpan(DataProfil d) async {
    final p = ref.read(penggunaProvider).value;
    if (p == null) return;
    setState(() => _sibuk = true);
    try {
      await ref.read(repoProvider).perbaruiProfil(
        p.uid,
        nama: d.nama,
        sekolah: d.sekolah,
        kelas: d.kelas,
        kota: d.kota,
        noHp: d.noHp,
        alamat: d.alamat,
        tanggalLahir: d.tanggalLahir,
        minat: d.minat,
        eligibleSnbp: d.eligibleSnbp,
        nomorSnbp: d.nomorSnbp,
        wali: d.wali,
      );
      if (!mounted) return;
      tampilkanPesan(context, 'Profil tersimpan.');
      final ke = _ke;
      if (ke != null) _kembaliKe(ke);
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
    final ke = _ke;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(ke ?? Rute.beranda)),
        title: const Text('Profil'),
        actions: const [MenuAkun()],
      ),
      body: p == null
          ? const Memuat()
          : SingleChildScrollView(
              child: Lebar(
                maks: 600,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (ke != null) ...[
                      Spanduk(
                        key: const ValueKey('kembali-formulir'),
                        ikon: Icons.assignment_outlined,
                        judul: 'Data ini dipakai formulir pendaftaranmu.',
                        pesan: 'Lengkapi atau ubah datanya, lalu tekan "Simpan perubahan". Kamu otomatis kembali ke formulir.',
                        aksi: OutlinedButton.icon(
                          key: const ValueKey('tombol-kembali-formulir'),
                          onPressed: _sibuk ? null : () => _kembaliKe(ke),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Kembali ke formulir'),
                        ),
                      ),
                      const SizedBox(height: Jarak.s4),
                    ],
                    _KepalaProfil(p),
                    const SizedBox(height: Jarak.s6),
                    const KartuBagian(judul: 'Foto formal', ikon: Icons.portrait_outlined, child: BagianFotoAkun()),
                    const SizedBox(height: Jarak.s4),
                    KartuBagian(
                      judul: 'Data diri',
                      ikon: Icons.badge_outlined,
                      child: FormProfil(
                        nama: p.nama,
                        sekolah: p.sekolah,
                        kelas: p.kelas,
                        kota: p.kota,
                        noHp: p.noHp,
                        alamat: p.alamat,
                        tanggalLahir: p.tanggalLahir,
                        minat: p.minat,
                        eligibleSnbp: p.eligibleSnbp,
                        nomorSnbp: p.nomorSnbp,
                        wali: p.wali,
                        lengkap: true,
                        sekarang: () => ref.read(jamServerProvider).sekarang(),
                        validasiAwal: ke != null,
                        tombol: 'Simpan perubahan',
                        sibuk: _sibuk,
                        onSimpan: _simpan,
                      ),
                    ),
                    const SizedBox(height: Jarak.s4),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s1),
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: const Text('Data saya'),
                        subtitle: const Text('Lihat, unduh, atau hapus data yang tersimpan tentangmu'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push(Rute.dataSaya),
                      ),
                    ),
                    const SizedBox(height: Jarak.s4),
                    OutlinedButton.icon(
                      onPressed: () => ref.read(layananAuthProvider).keluar(),
                      icon: const Icon(Icons.logout),
                      label: const Text('Keluar'),
                    ),
                    if (!p.admin) ...[
                      const SizedBox(height: Jarak.s8),
                      Spanduk(
                        nada: Nada.bahaya,
                        ikon: Icons.delete_outline,
                        judul: 'Hapus akun',
                        pesan: 'Akun dan semua datamu dihapus permanen. Tindakan ini tidak bisa dibatalkan.',
                        aksi: TextButton.icon(
                          onPressed: _sibuk ? null : _hapusAkun,
                          style: TextButton.styleFrom(
                            foregroundColor: Warna.salah,
                            backgroundColor: Colors.white,
                            shape: StadiumBorder(side: BorderSide(color: Nada.bahaya.garis)),
                          ),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Hapus akun dan data saya'),
                        ),
                      ),
                    ],
                    const SizedBox(height: Jarak.s6),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.info_outline, color: Warna.teksRedup),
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

/// Kepala halaman profil: inisial besar, nama, email, dan jenis akun.
class _KepalaProfil extends StatelessWidget {
  const _KepalaProfil(this.p);

  final Pengguna p;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final nama = p.nama.trim();
    return Row(
      children: [
        ExcludeSemantics(
          child: CircleAvatar(
            radius: 32,
            backgroundColor: Warna.tinta100,
            foregroundColor: Warna.tinta900,
            child: Text(nama.isEmpty ? '?' : nama[0].toUpperCase(), style: tema.headlineSmall?.copyWith(color: Warna.tinta900)),
          ),
        ),
        const SizedBox(width: Jarak.s4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (nama.isNotEmpty) ...[
                Semantics(header: true, child: Text(nama, style: tema.titleLarge)),
                const SizedBox(height: 2),
              ],
              Text(p.email, style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
              const SizedBox(height: Jarak.s2),
              Label(p.admin ? 'Admin' : 'Siswa', nada: p.admin ? Nada.sorot : Nada.info),
            ],
          ),
        ),
      ],
    );
  }
}
