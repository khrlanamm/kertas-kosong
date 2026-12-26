import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../widget/bimbel/bersama/baris_jadwal.dart' show KosongFilter;
import '../../../widget/bimbel/bersama/daftar_kehadiran.dart';
import '../../../widget/bimbel/bersama/daftar_materi.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart';
import '../../../widget/bimbel/bersama/latar_program.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/umum.dart';

/// Cara mengelompokkan perpustakaan.
enum KelompokPerpustakaan { mapel, fase }

/// Perpustakaan (`/perpustakaan`): rekaman dan materi SEMUA kelas supaya kelas saling belajar. Daftar pertemuan yang sudah
/// selesai atau sudah punya rekaman, dikelompokkan per mapel atau per fase, dengan filter mapel, kelas, dan fase. Materi dan
/// jumlah hadir dimuat malas hanya untuk pertemuan yang dibuka (bukan semua pertemuan sekaligus). Ketuk judul membuka
/// halaman pertemuan. Tanpa Scaffold sendiri: bilah atas dan menu disediakan `AnggotaShell`.
class HalamanPerpustakaan extends StatelessWidget {
  const HalamanPerpustakaan({super.key});

  @override
  Widget build(BuildContext context) => LatarProgram(pembangun: (context, tampil) => IsiPerpustakaan(tampil: tampil));
}

/// Isi perpustakaan untuk satu program yang sudah dimuat.
class IsiPerpustakaan extends ConsumerStatefulWidget {
  const IsiPerpustakaan({super.key, required this.tampil, this.arsip = false});

  final TampilProgram tampil;

  /// Perpustakaan program lama (`HalamanArsipProgram`): judulnya nama program, dan kartunya tidak membuka halaman pertemuan, yang
  /// khusus anggota. Rekaman dan materinya tetap ada di kartu.
  final bool arsip;

  @override
  ConsumerState<IsiPerpustakaan> createState() => _IsiPerpustakaanState();
}

class _IsiPerpustakaanState extends ConsumerState<IsiPerpustakaan> {
  KelompokPerpustakaan _kelompok = KelompokPerpustakaan.mapel;
  String _kelas = '';
  String _mapel = '';
  int _fase = 0;

  void _hapusFilter() => setState(() {
    _kelas = '';
    _mapel = '';
    _fase = 0;
  });

  @override
  Widget build(BuildContext context) {
    final program = widget.tampil.program;
    final pertemuan = ref.watch(pertemuanProgramProvider(program.id));
    return pertemuan.when(
      loading: () => const Memuat(pesan: 'Memuat perpustakaan'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(pertemuanProgramProvider(program.id))),
      data: (daftar) => _bangun(context, daftar),
    );
  }

  Widget _bangun(BuildContext context, List<Pertemuan> daftar) {
    final program = widget.tampil.program;
    final sekarang = ref.watch(sekarangMenitProvider);
    final nomorFase = <int>{for (final f in program.fase) f.no, for (final p in daftar) p.fase}.toList()..sort();

    // Hanya pertemuan yang sudah selesai atau punya rekaman. Materi tidak dimuat di sini (malas per pertemuan).
    final layak = [
      for (final p in daftar)
        if (pertemuanSelesai(p, sekarang) || p.adaRekaman) p,
    ];
    final tersaring = [
      for (final p in layak)
        if ((_kelas.isEmpty || p.kelas == _kelas) && (_mapel.isEmpty || p.mapel == _mapel) && (_fase == 0 || p.fase == _fase)) p,
    ];

    final anak = <Widget>[
      KepalaHalaman(
        judul: widget.arsip ? program.judul : 'Perpustakaan',
        keterangan: 'Rekaman dan materi dari semua kelas. Kamu boleh belajar dari kelas mana pun.',
        jarakBawah: Jarak.s4,
      ),
      BarisFilter(
        rapat: true,
        anak: [
          DropdownFilter<KelompokPerpustakaan>(
            label: 'Kelompokkan',
            nilai: _kelompok,
            opsi: const [(KelompokPerpustakaan.mapel, 'Per mapel'), (KelompokPerpustakaan.fase, 'Per fase')],
            padaUbah: (v) => setState(() => _kelompok = v),
          ),
          if (program.mapel.length > 1)
            DropdownFilter<String>(
              label: 'Mapel',
              nilai: program.mapel.any((m) => m.id == _mapel) ? _mapel : '',
              opsi: [('', 'Semua mapel'), for (final m in program.mapel) (m.id, m.nama)],
              padaUbah: (v) => setState(() => _mapel = v),
            ),
          if (program.kelas.length > 1)
            DropdownFilter<String>(
              label: 'Kelas',
              nilai: program.kelas.contains(_kelas) ? _kelas : '',
              opsi: [('', 'Semua kelas'), for (final k in program.kelas) (k, 'Kelas $k')],
              padaUbah: (v) => setState(() => _kelas = v),
            ),
          if (nomorFase.length > 1)
            DropdownFilter<int>(
              label: 'Fase',
              nilai: nomorFase.contains(_fase) ? _fase : 0,
              opsi: [
                (0, 'Semua fase'),
                for (final no in nomorFase) (no, _namaFase(program, no)),
              ],
              padaUbah: (v) => setState(() => _fase = v),
            ),
        ],
      ),
      const SizedBox(height: Jarak.s6),
    ];

    if (layak.isEmpty) {
      anak.add(
        const Kosong(
          ikon: Icons.video_library_outlined,
          judul: 'Belum ada rekaman',
          pesan: 'Rekaman dan materi muncul di sini setelah pertemuan selesai. Cek lagi nanti ya.',
        ),
      );
    } else if (tersaring.isEmpty) {
      anak.add(KosongFilter(padaHapus: _hapusFilter));
    } else {
      anak.addAll(_kelompokan(context, program, tersaring));
    }

    return ListView(
      children: [
        Lebar(
          maks: 960,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: anak),
        ),
      ],
    );
  }

  static String _namaFase(ProgramBimbel program, int no) {
    final f = program.faseNomor(no);
    return f == null || f.nama.trim().isEmpty ? 'Fase $no' : f.nama.trim();
  }

  List<Widget> _kelompokan(BuildContext context, ProgramBimbel program, List<Pertemuan> daftar) {
    final urutMapel = [for (final m in program.mapel) m.id];
    int indeksMapel(String id) {
      final i = urutMapel.indexOf(id);
      return i < 0 ? urutMapel.length : i;
    }

    int banding(Pertemuan a, Pertemuan b) {
      var c = _kelompok == KelompokPerpustakaan.mapel ? a.fase.compareTo(b.fase) : indeksMapel(a.mapel).compareTo(indeksMapel(b.mapel));
      if (c == 0) c = a.kelas.compareTo(b.kelas);
      if (c == 0) c = a.mapel.compareTo(b.mapel);
      return c;
    }

    final Map<String, List<Pertemuan>> grup = {};
    final Map<String, String> judul = {};
    final urutan = <String>[];
    final kunciUrut = <String, int>{};
    for (final p in daftar) {
      final String kunci;
      final String nama;
      final int urut;
      if (_kelompok == KelompokPerpustakaan.mapel) {
        kunci = 'm:${p.mapel}';
        nama = program.namaMapel(p.mapel);
        urut = indeksMapel(p.mapel);
      } else {
        kunci = 'f:${p.fase}';
        nama = _namaFase(program, p.fase);
        urut = p.fase;
      }
      if (!grup.containsKey(kunci)) {
        urutan.add(kunci);
        judul[kunci] = nama;
        kunciUrut[kunci] = urut;
      }
      grup.putIfAbsent(kunci, () => []).add(p);
    }
    urutan.sort((a, b) {
      final c = kunciUrut[a]!.compareTo(kunciUrut[b]!);
      return c != 0 ? c : judul[a]!.compareTo(judul[b]!);
    });

    final hasil = <Widget>[];
    for (final k in urutan) {
      final baris = grup[k]!..sort(banding);
      hasil.add(JudulBagian('${judul[k]} (${baris.length})', ikon: _kelompok == KelompokPerpustakaan.mapel ? Icons.menu_book_outlined : Icons.calendar_month_outlined));
      hasil.add(const SizedBox(height: Jarak.s3));
      for (final p in baris) {
        hasil.add(
          BarisPerpustakaan(
            key: ValueKey(p.id),
            program: program,
            pertemuan: p,
            tampilkanMapel: _kelompok == KelompokPerpustakaan.fase,
            bukaPertemuan: !widget.arsip,
          ),
        );
        hasil.add(const SizedBox(height: Jarak.s3));
      }
      hasil.add(const SizedBox(height: Jarak.s3));
    }
    return hasil;
  }
}

/// Satu pertemuan di perpustakaan. Bagian materi dan kehadiran baru memuat data setelah dibuka.
class BarisPerpustakaan extends ConsumerStatefulWidget {
  const BarisPerpustakaan({super.key, required this.program, required this.pertemuan, required this.tampilkanMapel, this.bukaPertemuan = true});

  final ProgramBimbel program;
  final Pertemuan pertemuan;

  /// Tampilkan nama mapel di keterangan (saat dikelompokkan per fase).
  final bool tampilkanMapel;

  /// Judulnya membuka halaman pertemuan.
  final bool bukaPertemuan;

  @override
  ConsumerState<BarisPerpustakaan> createState() => _BarisPerpustakaanState();
}

class _BarisPerpustakaanState extends ConsumerState<BarisPerpustakaan> {
  bool _terbuka = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.pertemuan;
    final program = widget.program;
    final rincian = [
      if (widget.tampilkanMapel) program.namaMapel(p.mapel) else 'Fase ${p.fase}',
      'Kelas ${p.kelas}',
      if (p.mulai != null) teksWaktuPertemuan(p),
    ].join(' · ');
    final tema = Theme.of(context).textTheme;
    final nama = namaPertemuanLengkap(program, p);
    final tombolMateri = _terbuka ? 'Tutup materi dan kehadiran' : 'Materi dan kehadiran';
    final kepala = InkWell(
      onTap: widget.bukaPertemuan ? () => context.push(Rute.pertemuan(program.id, p.id)) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s4, Jarak.s3, Jarak.s2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judulPertemuan(program, p), style: tema.titleMedium),
                  const SizedBox(height: 2),
                  Text(rincian, style: tema.bodySmall),
                ],
              ),
            ),
            if (widget.bukaPertemuan) const ExcludeSemantics(child: Icon(Icons.chevron_right, color: Warna.teksRedup)),
          ],
        ),
      ),
    );
    return Card(
      // Judul yang bisa ditekan, tombol, dan isi yang dibuka dibacakan sendiri-sendiri, bukan sebagai satu kartu.
      semanticContainer: false,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.bukaPertemuan) Semantics(container: true, button: true, child: kepala) else kepala,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Jarak.s4),
            child: Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TombolRekaman(url: p.linkRekaman, untuk: nama),
                // Keadaan terbuka milik tombolnya, bukan milik kartunya.
                MergeSemantics(
                  child: Semantics(
                    expanded: _terbuka,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
                      onPressed: () => setState(() => _terbuka = !_terbuka),
                      icon: Icon(_terbuka ? Icons.expand_less : Icons.expand_more),
                      label: Text(tombolMateri, semanticsLabel: '$tombolMateri, $nama'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_terbuka)
            // Bagian yang dibuka berlatar tinta paling muda supaya jelas terpisah dari kepala kartu.
            Container(
              margin: const EdgeInsets.only(top: Jarak.s2),
              padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s4, Jarak.s4),
              decoration: const BoxDecoration(color: Warna.tinta50, border: Border(top: BorderSide(color: Warna.tinta100))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  JumlahHadir(pid: program.id, pertemuanId: p.id),
                  const SizedBox(height: Jarak.s3),
                  DaftarMateri(pid: program.id, pertemuanId: p.id),
                ],
              ),
            )
          else
            const SizedBox(height: Jarak.s2),
        ],
      ),
    );
  }
}
