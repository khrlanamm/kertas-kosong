import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/fungsi.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../rute_bimbel/tentukan_redirect.dart' show layak;
import '../../tema.dart';
import '../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../util/profil.dart' show labelJenjang;
import '../../util/versi_portal.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/form_profil.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';

/// Halaman Profil (rute `/profil`): tempat mengubah profil dan foto profil yang dipakai setiap pendaftaran. Query [ke] (mis. formulir pendaftaran beserta query-nya) menampilkan tombol "Kembali ke formulir" dan membuat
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

  /// Isian profil berbeda dari yang tersimpan. Kembali lewat tombol, gestur, atau rute lain (onExit di rute.dart) bertanya dulu.
  bool _berubah = false;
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

  void _aturBerubah(bool berubah) {
    _penanda.atur(this, berubah, lingkup: Rute.profil);
    if (mounted && berubah != _berubah) setState(() => _berubah = berubah);
  }

  /// Keluar dari halaman lewat [pergi]; perubahan yang belum disimpan dibuang hanya sesudah dikonfirmasi.
  Future<void> _tinggalkan(VoidCallback pergi) async {
    if (_berubah) {
      final buang = await konfirmasi(
        context,
        judul: 'Buang perubahan?',
        isi: 'Perubahan profil yang belum disimpan akan hilang.',
        ya: 'Buang',
        bahaya: true,
      );
      if (!buang || !mounted) return;
      _penanda.lepas(this);
      setState(() => _berubah = false);
    }
    pergi();
  }

  /// Tujuan kembali yang aman, atau null.
  String? get _ke => layak(widget.ke) ? widget.ke : null;

  /// Kembali ke formulir: tutup halaman ini bila dibuka di atas formulir (isian formulir yang belum terkirim tetap ada),
  /// selain itu buka [ke].
  void _kembaliKe(String ke) => context.canPop() ? context.pop() : context.go(ke);

  void _kembali() => context.canPop() ? context.pop() : context.go(_ke ?? Rute.beranda);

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
    return PopScope(
      canPop: !_berubah,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _tinggalkan(_kembali);
      },
      child: _rangka(context, p, ke),
    );
  }

  Widget _rangka(BuildContext context, Pengguna? p, String? ke) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => _tinggalkan(_kembali)),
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
                          onPressed: _sibuk ? null : () => _tinggalkan(() => _kembaliKe(ke)),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Kembali ke formulir'),
                        ),
                      ),
                      const SizedBox(height: Jarak.s4),
                    ],
                    _KepalaProfil(p),
                    const SizedBox(height: Jarak.s6),
                    Card(
                      child: Padding(
                        padding: EdgeInsets.all(Jarak.tepi(context)),
                        child: FormProfil(
                          // Akun lain tidak boleh mewarisi isian formulir ini.
                          key: ValueKey('form-profil-${p.uid}'),
                          uid: p.uid,
                          email: p.email,
                          awal: p,
                          tombol: 'Simpan perubahan',
                          validasiAwal: ke != null,
                          onTersimpan: ke == null ? null : () => _kembaliKe(ke),
                          onBerubah: _aturBerubah,
                        ),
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
              Label(p.admin ? 'Admin' : (labelJenjang[p.jenjang] ?? 'Siswa'), nada: p.admin ? Nada.sorot : Nada.info),
            ],
          ),
        ),
      ],
    );
  }
}
