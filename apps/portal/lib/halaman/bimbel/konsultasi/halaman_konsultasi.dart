import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_alumni.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel, StatusProgram;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/bimbel/providers_kabar.dart' show pendaftaranKabarSayaProvider;
import '../../../data/bimbel/providers_konsultasi.dart';
import '../../../data/providers.dart' show AkunIni, penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/saring_alumni.dart';
import '../../../widget/bimbel/bersama/baris_jadwal.dart' show KosongFilter;
import '../../../widget/bimbel/bersama/komponen_umum.dart';
import '../../../widget/bimbel/bersama/latar_program.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/umum.dart';
import 'kartu_alumni.dart';

const _judul = 'Konsultasi Jurusan';
const _keterangan = 'Tanya langsung ke kakak alumni tentang kampus dan jurusan incaranmu.';

/// Halaman Konsultasi Jurusan untuk anggota (`/konsultasi`): konselor jurusan di atas, alumni di bawah (konselor tidak
/// diulang), dengan pencarian dan saringan kampus dan jurusan. Terbuka untuk anggota DITERIMA (peserta, tentor, fasilitator)
/// program bimbel yang mencentang `konsultasi`, untuk pendaftar DITERIMA seminar yang mencentangnya (A-179, lewat
/// [KonsultasiSeminar]), dan untuk admin (yang tanpa keanggotaan memilih program lewat [LatarProgram]). Pengalih rute
/// meloloskan semua akun berprofil, jadi gerbangnya di sini. Tanpa Scaffold sendiri: bilah atas dan menu disediakan
/// `AnggotaShell`.
class HalamanKonsultasi extends ConsumerWidget {
  const HalamanKonsultasi({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final konteks = ref.watch(konteksSayaProvider);
    // Hanya saat pertama memuat: muat ulang di belakang layar tidak boleh mengganti direktori (dan saringannya) dengan spinner.
    if (konteks.isLoading && !konteks.hasValue) return const Memuat(pesan: 'Memuat programmu');
    final k = konteks.value;
    final admin = ref.watch(penggunaProvider).value?.admin ?? false;
    // Keanggotaan bimbel yang membuka Konsultasi Jurusan dan admin memakai jalur program; selain itu seminar diterima.
    final bimbelTerbuka = k != null && k.diterima && (k.program?.konsultasiTerbuka ?? false);
    if (!bimbelTerbuka && !admin) {
      final seminar = ref.watch(seminarKonsultasiSayaProvider);
      if (seminar.isLoading && !seminar.hasValue) return const Memuat(pesan: 'Memuat programmu');
      if (seminar.value case final program?) return KonsultasiSeminar(program: program);
      final menunggu = k != null && k.programId.isNotEmpty
          ? null
          : seminarKonsultasiMenunggu(ref.watch(programTerbitBimbelProvider).value ?? const [], ref.watch(pendaftaranKabarSayaProvider).akunIni.value ?? const []);
      if (menunggu != null) {
        return _Bingkai(
          anak: [
            Kosong(
              ikon: Icons.hourglass_empty_rounded,
              judul: 'Konsultasi Jurusan belum bisa dibuka',
              pesan: 'Pendaftaranmu di ${menunggu.judul.isEmpty ? 'seminar' : menunggu.judul} masih ditinjau panitia. Halaman ini terbuka setelah kamu diterima.',
              aksi: FilledButton(onPressed: () => context.push(Rute.program(menunggu.id)), child: const Text('Lihat seminar')),
            ),
          ],
        );
      }
    }
    return LatarProgram(pembangun: (context, tampil) => IsiKonsultasi(tampil: tampil));
  }
}

/// Konsultasi Jurusan lewat seminar (A-179): tulis penunjuk `konsultasiSeminar/{uid}` ke [program] dulu, baru baca direktori,
/// karena rules `alumni` memeriksa pendaftaran di seminar yang ditunjuk.
class KonsultasiSeminar extends ConsumerWidget {
  const KonsultasiSeminar({super.key, required this.program});

  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tunjuk = ref.watch(tunjukKonsultasiSeminarProvider(program.id));
    return tunjuk.when(
      loading: () => const Memuat(pesan: 'Membuka Konsultasi Jurusan'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(tunjukKonsultasiSeminarProvider(program.id))),
      data: (_) => DirektoriAlumni(judulProgram: program.judul, peran: 'peserta'),
    );
  }
}

/// Gerbang halaman untuk satu program yang sudah dimuat. Direktori baru dibaca setelah gerbang lolos, supaya akun yang tidak
/// berhak tidak memicu pembacaan yang pasti ditolak rules.
class IsiKonsultasi extends StatelessWidget {
  const IsiKonsultasi({super.key, required this.tampil});

  final TampilProgram tampil;

  @override
  Widget build(BuildContext context) {
    if (!tampil.diterima && !tampil.admin) {
      return _Bingkai(
        anak: [
          Kosong(
            ikon: Icons.lock_outline,
            judul: 'Konsultasi Jurusan belum bisa dibuka',
            pesan: 'Halaman ini terbuka untuk peserta, tentor, dan fasilitator yang pendaftarannya sudah diterima panitia.',
            aksi: FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Kembali ke beranda')),
          ),
        ],
      );
    }
    if (!tampil.program.konsultasiTerbuka) {
      final selesai = tampil.program.status == StatusProgram.selesai && !tampil.admin;
      return _Bingkai(
        anak: [
          Kosong(
            ikon: Icons.school_outlined,
            judul: selesai ? 'Konsultasi Jurusan sudah ditutup' : 'Konsultasi Jurusan belum dibuka untuk program ini',
            pesan: tampil.admin
                ? 'Buka Konsultasi Jurusan lewat pengaturan program di panel admin supaya anggota bisa melihat halaman ini.'
                : selesai
                ? 'Program ini sudah selesai, dan halaman ini tidak dibuka lagi untuk anggotanya.'
                : 'Panitia belum membuka Konsultasi Jurusan untuk programmu. Cek lagi nanti ya.',
          ),
        ],
      );
    }
    return DirektoriAlumni(
      judulProgram: tampil.program.judul,
      // Admin tanpa keanggotaan diterima memperkenalkan diri sebagai panitia.
      peran: tampil.peran?.label.toLowerCase() ?? 'panitia',
      namaAnggota: tampil.anggota?.nama ?? '',
    );
  }
}

/// Kepala halaman dan isinya dalam satu daftar bergulir selebar konten beranda.
class _Bingkai extends StatelessWidget {
  const _Bingkai({required this.anak});

  final List<Widget> anak;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      Lebar(
        maks: 1100,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const KepalaHalaman(judul: _judul, keterangan: _keterangan, jarakBawah: Jarak.s4),
            ...anak,
          ],
        ),
      ),
    ],
  );
}

/// Direktori alumni dengan pencarian dan saringan. Keadaan saringan hanya hidup selama halaman terbuka.
class DirektoriAlumni extends ConsumerStatefulWidget {
  const DirektoriAlumni({super.key, required this.judulProgram, required this.peran, this.namaAnggota = ''});

  /// Judul program atau seminar di pesan pembuka WhatsApp.
  final String judulProgram;

  /// Peran pemanggil di pesan pembuka (huruf kecil), mis. `peserta` atau `panitia`.
  final String peran;

  /// Nama di keanggotaan, dipakai bila profil belum punya nama.
  final String namaAnggota;

  @override
  ConsumerState<DirektoriAlumni> createState() => _DirektoriAlumniState();
}

class _DirektoriAlumniState extends ConsumerState<DirektoriAlumni> {
  final _cari = TextEditingController();

  /// Null = semua kampus atau semua jurusan.
  String? _kampus;
  String? _jurusan;

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  /// Ejaan [nilai] di [opsi] (tanpa membedakan huruf besar-kecil), atau null bila tidak ada lagi.
  static String? _dalam(String? nilai, List<String> opsi) {
    if (nilai == null) return null;
    final n = normalAlumni(nilai);
    for (final o in opsi) {
      if (normalAlumni(o) == n) return o;
    }
    return null;
  }

  /// Ganti kampus; jurusan terpilih yang tidak ada di kampus baru ikut dikosongkan.
  void _ubahKampus(String v, List<Alumni> semua) => setState(() {
    _kampus = v.isEmpty ? null : v;
    _jurusan = _dalam(_jurusan, pilihanJurusan(semua, kampus: _kampus));
  });

  void _hapusFilter() => setState(() {
    _cari.clear();
    _kampus = null;
    _jurusan = null;
  });

  @override
  Widget build(BuildContext context) {
    final alumni = ref.watch(alumniProvider);
    return alumni.when(
      loading: () => const Memuat(pesan: 'Memuat daftar alumni'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(alumniProvider)),
      data: (semua) => _bangun(context, semua),
    );
  }

  Widget _bangun(BuildContext context, List<Alumni> semua) {
    if (semua.isEmpty) {
      return const _Bingkai(
        anak: [
          Kosong(
            ikon: Icons.groups_outlined,
            judul: 'Daftar alumni belum diisi panitia',
            pesan: 'Kakak alumni dan konselor jurusan tampil di sini setelah panitia menambahkannya. Cek lagi nanti ya.',
          ),
        ],
      );
    }

    final pengguna = ref.watch(penggunaProvider).value?.nama.trim() ?? '';
    final namaSaya = pengguna.isNotEmpty ? pengguna : widget.namaAnggota.trim();
    final peran = widget.peran;
    final judulProgram = widget.judulProgram.trim();

    final opsiKampus = pilihanKampus(semua);
    final kampus = _dalam(_kampus, opsiKampus);
    final opsiJurusan = pilihanJurusan(semua, kampus: kampus);
    final jurusan = _dalam(_jurusan, opsiJurusan);
    final bagian = bagiAlumni(semua, SaringanAlumni(kueri: _cari.text, kampus: kampus, jurusan: jurusan));

    Widget kartu(Alumni a) => KartuAlumni(key: ValueKey(a.id), alumni: a, namaSaya: namaSaya, peran: peran, judulProgram: judulProgram);

    return _Bingkai(
      anak: [
        TextField(
          controller: _cari,
          decoration: InputDecoration(
            hintText: 'Cari nama, kampus, jurusan, atau prodi',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _cari.text.isEmpty
                ? null
                : IconButton(tooltip: 'Hapus pencarian', icon: const Icon(Icons.clear), onPressed: () => setState(_cari.clear)),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Jarak.s3),
        BarisFilter(
          anak: [
            DropdownFilter<String>(
              label: 'Kampus',
              nilai: kampus ?? '',
              opsi: [('', 'Semua kampus'), for (final k in opsiKampus) (k, k)],
              padaUbah: (v) => _ubahKampus(v, semua),
            ),
            DropdownFilter<String>(
              label: 'Jurusan',
              nilai: jurusan ?? '',
              opsi: [('', 'Semua jurusan'), for (final j in opsiJurusan) (j, j)],
              padaUbah: (v) => setState(() => _jurusan = v.isEmpty ? null : v),
            ),
          ],
        ),
        const SizedBox(height: Jarak.s6),
        // Bagian yang kosong setelah disaring disembunyikan selama bagian lain masih berisi; keduanya kosong = tidak ada yang cocok.
        if (bagian.kosong)
          KosongFilter(padaHapus: _hapusFilter)
        else ...[
          if (bagian.konselor.isNotEmpty)
            KartuBagian(
              judul: 'Konselor jurusan (${bagian.konselor.length})',
              keterangan: 'Siap membantumu memilih kampus dan jurusan.',
              ikon: Icons.verified_outlined,
              jarakBawah: Jarak.s4,
              child: _Kisi(anak: [for (final a in bagian.konselor) kartu(a)]),
            ),
          if (bagian.alumni.isNotEmpty)
            KartuBagian(
              judul: 'Alumni (${bagian.alumni.length})',
              keterangan: 'Kakak alumni yang bisa kamu tanya tentang kampus dan jurusannya.',
              ikon: Icons.groups_outlined,
              jarakBawah: Jarak.s4,
              child: _Kisi(anak: [for (final a in bagian.alumni) kartu(a)]),
            ),
        ],
      ],
    );
  }
}

/// Kisi kartu yang menyesuaikan lebar: satu kolom di ponsel, dua mulai sekitar 720 dp layar, tiga mulai sekitar 1100 dp.
/// Lebar kartu minimal ikut membesar bersama skala teks, jadi teks besar mendapat kolom lebih sedikit. Kartu dalam satu baris
/// disamakan tingginya supaya tombol WhatsApp sejajar.
class _Kisi extends StatelessWidget {
  const _Kisi({required this.anak});

  final List<Widget> anak;

  static const double _jarak = Jarak.s3;
  static const double _lebarMin = 300;

  @override
  Widget build(BuildContext context) {
    final skala = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    return LayoutBuilder(
      builder: (context, batas) {
        final lebarMin = _lebarMin * skala;
        final kolom = ((batas.maxWidth + _jarak) / (lebarMin + _jarak)).floor().clamp(1, 3);
        if (kolom == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < anak.length; i++) ...[if (i > 0) const SizedBox(height: _jarak), anak[i]],
            ],
          );
        }
        final baris = <Widget>[];
        for (var i = 0; i < anak.length; i += kolom) {
          if (i > 0) baris.add(const SizedBox(height: _jarak));
          baris.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < kolom; j++) ...[
                    if (j > 0) const SizedBox(width: _jarak),
                    Expanded(child: i + j < anak.length ? anak[i + j] : const SizedBox.shrink()),
                  ],
                ],
              ),
            ),
          );
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: baris);
      },
    );
  }
}
