import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/model.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/admin/data_pengguna.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart' show LapisanDialog;
import '../../../util/profil.dart' show inisialNama;
import '../../../util/waktu.dart' show formatTanggalSingkat;
import '../../../widget/ringkasan_profil.dart' show barisProfil;
import '../../../widget/umum.dart';
import 'penyedia_pengguna.dart';

/// Buka detail satu akun (A-182): Foto Profil terbaru, profil lengkap, dan semua pendaftarannya. Dialog di layar lebar,
/// layar penuh di ponsel.
Future<void> tampilkanDetailPengguna(BuildContext context, BarisPengguna baris) {
  final sempit = MediaQuery.sizeOf(context).width < 600;
  final nama = baris.pengguna.nama;
  final judul = nama.isEmpty ? 'Detail pengguna' : nama;
  return showDialog<void>(
    context: context,
    builder: (context) => sempit
        ? Dialog.fullscreen(
            child: NamaDialog(
              judul: judul,
              child: LapisanDialog(tutup: () => Navigator.of(context).pop(), child: DetailPengguna(baris: baris)),
            ),
          )
        : Dialog(
            child: NamaDialog(
              judul: judul,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760), child: DetailPengguna(baris: baris)),
            ),
          ),
  );
}

class DetailPengguna extends ConsumerWidget {
  const DetailPengguna({super.key, required this.baris});

  final BarisPengguna baris;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = baris.pengguna;
    final tema = Theme.of(context).textTheme;
    final profil = barisProfil(p.isiProfil);
    final fotoGagal = ref.watch(fotoPenggunaProvider.select((m) => m[p.uid]?.gagal ?? false));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Jarak.s5, Jarak.s3, Jarak.s2, Jarak.s2),
          child: Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text(p.nama.isEmpty ? '(tanpa nama)' : p.nama, style: tema.titleLarge, maxLines: 3, overflow: TextOverflow.ellipsis)),
              ),
              IconButton(tooltip: 'Tutup', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        const Divider(height: 1),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Jarak.s5, Jarak.s4, Jarak.s5, Jarak.s6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: AvatarPengguna(pengguna: p, ukuran: 160, besar: true)),
                if (fotoGagal)
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Foto gagal dimuat.'),
                      TextButton(onPressed: () => ref.read(fotoPenggunaProvider.notifier).ulangi(p.uid), child: const Text('Coba lagi')),
                    ],
                  ),
                const SizedBox(height: Jarak.s4),
                Wrap(
                  spacing: Jarak.s2,
                  runSpacing: Jarak.s2,
                  alignment: WrapAlignment.center,
                  children: [
                    Label(p.admin ? 'Admin' : 'Siswa', warna: Warna.tintaTua),
                    if (!p.adaFoto) const Label('Belum ada foto profil', warna: Warna.teksRedup),
                  ],
                ),
                const SizedBox(height: Jarak.s4),
                Semantics(header: true, child: Text('Profil', style: tema.titleSmall)),
                const SizedBox(height: Jarak.s2),
                _Baris(label: 'Email', isi: p.email),
                for (final b in profil) _Baris(label: b.label, isi: b.nilai),
                const SizedBox(height: Jarak.s4),
                Semantics(header: true, child: Text('Pendaftaran (${baris.pendaftaran.length})', style: tema.titleSmall)),
                const SizedBox(height: Jarak.s2),
                if (baris.pendaftaran.isEmpty) const Text('Belum pernah mendaftar program.'),
                for (final d in baris.pendaftaran)
                  Card(
                    margin: const EdgeInsets.only(bottom: Jarak.s2),
                    child: ListTile(
                      title: Text(d.judul),
                      subtitle: Text(
                        [
                          d.jenis.label,
                          if (d.jenis == JenisProgram.bimbel) d.peran.label,
                          d.status.label,
                          if (d.pendaftar.kelas != null) 'Kelas ${d.pendaftar.kelas}',
                          if (d.pendaftar.dibuat != null) 'Mendaftar ${formatTanggalSingkat(d.pendaftar.dibuat!)}',
                        ].join(' · '),
                      ),
                      trailing: d.program == null ? null : const Icon(Icons.chevron_right),
                      onTap: d.program == null
                          ? null
                          : () {
                              Navigator.of(context).pop();
                              context.go(Rute.adminProgramEditor(d.programId, langkah: 'pendaftar', bagian: '${d.peran.nilai}/${p.uid}'));
                            },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Baris extends StatelessWidget {
  const _Baris({required this.label, required this.isi});

  final String label;
  final String isi;

  @override
  Widget build(BuildContext context) {
    final teks = isi.trim().isEmpty ? '-' : isi;
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600, color: Warna.teksRedup)),
          const SizedBox(height: 2),
          SelectableText(teks, semanticsLabel: teks, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// Avatar akun: Foto Profil terbaru dari [fotoPenggunaProvider] (dimuat saat pertama tampil, hanya bila `adaFoto`), atau
/// inisial. Foto yang gagal dimuat diberi tanda, supaya tidak dikira belum berfoto. [besar] memakai sudut membulat, bukan
/// lingkaran.
class AvatarPengguna extends ConsumerWidget {
  const AvatarPengguna({super.key, required this.pengguna, this.ukuran = 40, this.besar = false});

  final Pengguna pengguna;
  final double ukuran;
  final bool besar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = pengguna;
    final foto = p.adaFoto ? ref.watch(fotoPenggunaProvider.select((m) => m[p.uid])) : null;
    if (p.adaFoto && foto == null) {
      // Minta setelah frame supaya tidak mengubah provider saat build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) ref.read(fotoPenggunaProvider.notifier).minta(p.uid);
      });
    }
    final bytes = foto?.bytes;
    final Widget isi;
    if (bytes != null) {
      isi = Image.memory(
        bytes,
        width: ukuran,
        height: ukuran,
        fit: BoxFit.cover,
        cacheWidth: (ukuran * MediaQuery.devicePixelRatioOf(context)).round(),
        semanticLabel: 'Foto profil ${p.nama}',
        errorBuilder: (context, error, stack) => _inisial(),
      );
    } else if (foto?.memuat ?? false) {
      isi = Container(width: ukuran, height: ukuran, color: Warna.tintaMuda, alignment: Alignment.center, child: const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)));
    } else {
      isi = _inisial();
    }
    final gambar = SizedBox(
      width: ukuran,
      height: ukuran,
      child: besar ? ClipRRect(borderRadius: Sudut.rSedang, child: isi) : ClipOval(child: isi),
    );
    if (foto?.gagal != true) return gambar;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: 'Foto ${p.nama} gagal dimuat',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          gambar,
          Positioned(
            right: -4,
            bottom: -4,
            child: DecoratedBox(
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: Icon(Icons.sync_problem, size: besar ? 32 : 20, color: Warna.salah),
            ),
          ),
        ],
      ),
    );
  }

  Widget _inisial() => Container(
    width: ukuran,
    height: ukuran,
    color: pengguna.admin ? Warna.tinta : Warna.tintaMuda,
    alignment: Alignment.center,
    child: Text(
      inisialNama(pengguna.nama),
      style: TextStyle(color: pengguna.admin ? Colors.white : Warna.tintaTua, fontSize: ukuran * 0.4),
    ),
  );
}
