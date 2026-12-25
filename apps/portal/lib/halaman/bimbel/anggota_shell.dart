import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/model_program.dart' show PeranProgram;
import '../../data/bimbel/providers_bimbel.dart';
import '../../data/bimbel/providers_konsultasi.dart';
import '../../data/providers.dart' show penggunaProvider;
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/merek.dart';

class _ItemMenu {
  const _ItemMenu(this.ikon, this.label, this.rute);

  final IconData ikon;
  final String label;
  final String rute;
}

const _beranda = _ItemMenu(Icons.home_outlined, 'Beranda', Rute.beranda);
const _jadwal = _ItemMenu(Icons.calendar_month_outlined, 'Jadwal', Rute.jadwal);
const _perpustakaan = _ItemMenu(Icons.video_library_outlined, 'Perpustakaan', Rute.perpustakaan);
const _peringkat = _ItemMenu(Icons.leaderboard_outlined, 'Peringkat', Rute.peringkat);
const _tryout = _ItemMenu(Icons.edit_note, 'Tryout', Rute.ujian);
const _soalSaya = _ItemMenu(Icons.quiz_outlined, 'Soal saya', Rute.soalSaya);
const _konsultasi = _ItemMenu(Icons.school_outlined, 'Konsultasi', Rute.konsultasi);

/// Beranda akun tanpa program adalah `/daftar` (lihat `tentukanRedirect`).
const _berandaTamu = _ItemMenu(Icons.home_outlined, 'Beranda', Rute.daftar);

/// Menu akun yang belum menjadi anggota program: Beranda dan daftar tryout (ditambah Konsultasi di layar lebar bagi peserta
/// seminar yang membukanya, A-179).
const List<_ItemMenu> _menuTamu = [_berandaTamu, _tryout];

/// Menu menurut peran program. Akun tanpa konteks (admin yang melihat halaman anggota) memakai menu peserta.
const Map<PeranProgram, List<_ItemMenu>> _menuPeran = {
  PeranProgram.peserta: [_beranda, _jadwal, _perpustakaan, _peringkat, _tryout],
  PeranProgram.tentor: [_beranda, _jadwal, _perpustakaan, _soalSaya, _peringkat],
  PeranProgram.fasilitator: [_beranda, _jadwal, _perpustakaan, _peringkat],
};

/// Lebar mulai dari mana menu pindah dari bilah bawah ke rel samping.
const double lebarRelAnggota = 900;

/// Cangkang halaman anggota program: bilah atas (merek ke beranda, nama program, dan menu akun) dan menu per peran, berupa bilah bawah
/// di layar sempit dan rel samping di layar lebar (pola sama dengan `AdminShell`). Rel layar lebar mendapat item tambahan
/// "Konsultasi" bila anggota diterima dan programnya membuka Konsultasi Jurusan; bilah bawah ponsel tetap paling banyak lima
/// item (keputusan pemilik), dan di sana halaman itu dibuka lewat kartu di beranda. Pendaftar diterima seminar yang membuka
/// Konsultasi Jurusan (A-179) mendapat item yang sama di rel, dan di ponsel membukanya dari kartu Seminar.
class AnggotaShell extends ConsumerWidget {
  const AnggotaShell({super.key, required this.lokasi, required this.child});

  /// Jalur halaman yang sedang tampil; menentukan item terpilih.
  final String lokasi;
  final Widget child;

  static List<_ItemMenu> _menuUntuk(KonteksSaya? konteks, {required bool lebar, bool tamu = false, bool seminarKonsultasi = false}) {
    if (tamu) return lebar && seminarKonsultasi ? [..._menuTamu, _konsultasi] : _menuTamu;
    // Staf yang masih menunggu belum berhak atas menu staf.
    final diterima = konteks != null && konteks.diterima ? konteks : null;
    final menu = _menuPeran[diterima?.peran ?? PeranProgram.peserta]!;
    if (lebar && (diterima?.program?.konsultasiTerbuka == true || seminarKonsultasi)) return [...menu, _konsultasi];
    return menu;
  }

  int _terpilih(List<_ItemMenu> menu) {
    final i = menu.indexWhere((m) => lokasi == m.rute || lokasi.startsWith('${m.rute}/'));
    // Halaman yang tidak ada di menu menyorot Beranda, termasuk /konsultasi di layar sempit (dibuka dari kartu beranda).
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final konteksAsync = ref.watch(konteksSayaProvider);
    final konteks = konteksAsync.value;
    // Tamu: sudah pasti tanpa program dan bukan admin. Selama konteks atau profil masih dimuat, menu peserta tetap tampil.
    final pengguna = ref.watch(penggunaProvider).value;
    final tamu = konteksAsync.hasValue && konteks == null && pengguna != null && !pengguna.admin;
    final lebarLayar = MediaQuery.sizeOf(context).width;
    final lebar = lebarLayar >= lebarRelAnggota;
    // Seminar hanya dihitung di layar lebar (rel); di ponsel jalannya kartu Seminar, jadi pendengarnya tidak perlu dibuka.
    final seminarKonsultasi = lebar && !(pengguna?.admin ?? false) && ref.watch(seminarKonsultasiSayaProvider).value != null;
    final menu = _menuUntuk(konteks, lebar: lebar, tamu: tamu, seminarKonsultasi: seminarKonsultasi);
    final terpilih = _terpilih(menu);
    final judul = konteks?.program?.judul.trim() ?? '';
    // Satu bilah atas seperti situs: merek bertulisan di kiri (ketuk ke beranda), nama program, lalu menu akun. Di layar
    // lebar bilah ini membentang di atas rel.
    final bilahAtas = AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: Jarak.s2,
      title: JudulBilahAnggota(
        judul: judul.isEmpty ? 'Portal Bimbel' : judul,
        tujuan: tamu ? Rute.daftar : Rute.beranda,
        lebar: lebar,
        paksaRingkas: MediaQuery.textScalerOf(context).scale(1) > 1.3 || lebarLayar < 360,
      ),
      actions: const [MenuAkun()],
    );
    void pilih(int i) => context.go(menu[i].rute);

    if (!lebar) {
      // Label terpanjang ("Perpustakaan") butuh 78 dp pada ukuran huruf tema. Di tujuan yang lebih sempit hurufnya mengecil, juga
      // bila teks ponsel diperbesar (NavigationBar membatasinya 1,3), supaya katanya tidak patah dan ikonnya tetap sejajar.
      final skala = math.min(MediaQuery.textScalerOf(context).scale(11.5) / 11.5, 1.3);
      final pasLabel = math.min(1.0, lebarLayar / menu.length / (78 * skala));
      return Scaffold(
        appBar: bilahAtas,
        body: child,
        bottomNavigationBar: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Warna.garis))),
          child: NavigationBar(
            labelTextStyle: WidgetStateProperty.resolveWith((s) {
              final gaya = Theme.of(context).navigationBarTheme.labelTextStyle?.resolve(s);
              return gaya?.copyWith(fontSize: (gaya.fontSize ?? 11.5) * pasLabel);
            }),
            selectedIndex: terpilih,
            onDestinationSelected: pilih,
            destinations: [
              for (final m in menu) NavigationDestination(icon: Icon(m.ikon), label: m.label, tooltip: m.label),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: bilahAtas,
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: terpilih,
            // Ponsel besar mendatar: enam butir lebih tinggi daripada layarnya.
            scrollable: true,
            labelType: NavigationRailLabelType.all,
            backgroundColor: Colors.white,
            onDestinationSelected: pilih,
            destinations: [for (final m in menu) NavigationRailDestination(icon: Icon(m.ikon), label: Text(m.label))],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Isi bilah atas anggota: merek yang bisa diketuk ke beranda, lalu nama program.
///
/// Merek bertulisan didahulukan (permintaan pemilik). Bila nama program tidak lagi punya ruang yang layak di sampingnya
/// (ponsel umumnya), nama program disembunyikan di ponsel karena beranda sudah menampilkannya; di layar lebar merek yang
/// mengalah menjadi tanda kertas saja. [paksaRingkas] (teks diperbesar di atas 1,3 atau layar di bawah 360 dp) selalu
/// memakai tanda kertas saja supaya muat di tinggi bilah, dan nama program tetap tampil.
class JudulBilahAnggota extends StatelessWidget {
  const JudulBilahAnggota({super.key, required this.judul, required this.lebar, required this.paksaRingkas, this.tujuan = Rute.beranda});

  final String judul;

  /// Beranda akun ini: `/beranda` (admin dialihkan router ke panel admin) atau `/daftar` bagi akun tanpa program.
  final String tujuan;
  final bool lebar;
  final bool paksaRingkas;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, batas) {
      final ukuran = lebar ? 32.0 : 28.0;
      final skala = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3);
      final ruangJudul = batas.maxWidth - MerekTautan.lebarAlami(context, ukuran: ukuran) - Jarak.s3 - 1;
      final muatBerdua = !paksaRingkas && ruangJudul >= (lebar ? 160 : 112) * skala;
      final muatMerek = !paksaRingkas && batas.maxWidth >= MerekTautan.lebarAlami(context, ukuran: ukuran);
      final ringkas = !(muatBerdua || (!lebar && muatMerek));
      final tampilJudul = muatBerdua || ringkas;
      return Row(
        children: [
          MerekTautan(tujuan: tujuan, ukuran: ukuran, ringkas: ringkas),
          if (tampilJudul) ...[
            if (!ringkas)
              Container(width: 1, height: 24, margin: const EdgeInsets.only(left: Jarak.s1), color: Warna.garis),
            const SizedBox(width: Jarak.s2),
            Expanded(
              // Ponsel: judul program yang panjang boleh dua baris dengan huruf sedikit lebih kecil, bukan langsung terpotong.
              // Teks yang diperbesar tetap satu baris supaya muat di tinggi bilah.
              child: Text(
                judul,
                maxLines: !lebar && MediaQuery.textScalerOf(context).scale(1) < 1.3 ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(height: 1.2),
              ),
            ),
          ],
        ],
      );
    },
  );
}
