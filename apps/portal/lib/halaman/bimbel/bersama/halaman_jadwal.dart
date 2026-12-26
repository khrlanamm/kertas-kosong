import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../widget/bimbel/bersama/baris_jadwal.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart';
import '../../../widget/bimbel/bersama/latar_program.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/saringan.dart';
import '../../../widget/umum.dart';

/// Jadwal program (`/jadwal`): pertemuan KEDUA kelas per fase, lalu per mapel. Kelas sendiri disorot, kelas lain berlabel
/// "Lintas kelas, boleh ikut". Filter kelas (peserta mulai dari kelasnya sendiri), mapel, dan chip fase (mulai dari fase
/// yang sedang berjalan). Tombol Meet untuk anggota diterima dan admin (aktif 15 menit
/// sebelum mulai). Tanpa Scaffold sendiri: bilah atas dan menu disediakan `AnggotaShell`. Admin tanpa keanggotaan
/// memilih program lewat pemilih di atas layar dan melihat semua kelas.
class HalamanJadwalProgram extends StatelessWidget {
  const HalamanJadwalProgram({super.key});

  @override
  // Kunci per program: saringan kelas dan fase dimulai ulang saat admin berganti program, jadi tidak menyaring dengan fase
  // yang tidak ada di program baru.
  Widget build(BuildContext context) => LatarProgram(pembangun: (context, tampil) => IsiJadwal(key: ValueKey(tampil.program.id), tampil: tampil));
}

/// Isi jadwal untuk satu program yang sudah dimuat.
class IsiJadwal extends ConsumerStatefulWidget {
  const IsiJadwal({super.key, required this.tampil});

  final TampilProgram tampil;

  @override
  ConsumerState<IsiJadwal> createState() => _IsiJadwalState();
}

class _IsiJadwalState extends ConsumerState<IsiJadwal> {
  // Kosong = semua. Peserta berkelas mulai dari kelasnya sendiri; "Semua kelas" tetap bisa dipilih.
  late String _kelas = _kelasSendiri(widget.tampil);
  String _mapel = '';

  /// Fase pilihan pengguna: null = bawaan (fase yang sedang berjalan bila ada pertemuannya), [_semuaFase] = semua fase.
  int? _fase;

  static const int _semuaFase = 0;

  static String _kelasSendiri(TampilProgram tampil) {
    final k = tampil.kelas ?? '';
    return tampil.program.kelas.length > 1 && tampil.program.kelas.contains(k) ? k : '';
  }

  void _hapusFilter() => setState(() {
    _kelas = '';
    _mapel = '';
    _fase = _semuaFase;
  });

  /// Fase bawaan: fase yang sedang berjalan bila punya pertemuan, selain itu semua fase.
  static int _faseBawaan(ProgramBimbel program, List<Pertemuan> daftar, DateTime sekarang) {
    final berjalan = program.faseBerjalan(sekarang)?.no;
    return berjalan != null && daftar.any((p) => p.fase == berjalan) ? berjalan : _semuaFase;
  }

  @override
  Widget build(BuildContext context) {
    final tampil = widget.tampil;
    final program = tampil.program;
    final pertemuan = ref.watch(pertemuanProgramProvider(program.id));
    return pertemuan.when(
      loading: () => const Memuat(pesan: 'Memuat jadwal'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(pertemuanProgramProvider(program.id))),
      data: (daftar) => _bangun(context, daftar),
    );
  }

  Widget _bangun(BuildContext context, List<Pertemuan> daftar) {
    final tampil = widget.tampil;
    final program = tampil.program;
    final sekarang = ref.watch(sekarangMenitProvider);

    final bolehMeet = tampil.bolehMeetPada(sekarang);
    final meet = bolehMeet ? ref.watch(meetProgramProvider(program.id)) : const AsyncData<List<Meet>>([]);
    final petaMeet = {for (final m in meet.value ?? const <Meet>[]) m.id: m};
    // Galat dibedakan dari kosong: daftar Meet yang gagal dimuat bukan "tautan belum diisi", dan slot yang gagal dimuat bukan
    // "bukan kelas yang kamu ampu". Keduanya diberi tahu dengan "Coba lagi" yang membuka langganan baru ke sumbernya.
    final meetGagal = bolehMeet && meet.hasError;
    final slotAsync = tampil.staf ? ref.watch(slotProgramProvider(program.id)) : null;
    final slotGagal = slotAsync?.hasError ?? false;
    final slot = slotAsync?.value ?? const <Slot>[];
    final idSlotSaya = {
      for (final s in slot)
        if (s.memuat(tampil.uid)) s.id,
    };
    // Baris jadwal menampilkan tombol Meet bila `bolehMeetPada`; selama daftar Meet gagal dimuat tombolnya disembunyikan.
    final tampilBaris = meetGagal ? tampil.denganMeetGagalDimuat() : tampil;

    final nomorFase = {for (final p in daftar) p.fase}.toList()..sort();
    final fase = _fase ?? _faseBawaan(program, daftar, sekarang);
    final tersaring = [
      for (final p in daftar)
        if ((_kelas.isEmpty || p.kelas == _kelas) && (_mapel.isEmpty || p.mapel == _mapel) && (fase == _semuaFase || p.fase == fase)) p,
    ];

    final anak = <Widget>[
      KepalaHalaman(
        judul: 'Jadwal',
        keterangan: _keterangan(tampil, sekarang),
        jarakBawah: Jarak.s4,
      ),
      BarisFilter(
        rapat: true,
        anak: [
          if (program.kelas.length > 1)
            DropdownFilter<String>(
              label: 'Kelas',
              nilai: program.kelas.contains(_kelas) ? _kelas : '',
              opsi: [('', 'Semua kelas'), for (final k in program.kelas) (k, 'Kelas $k')],
              padaUbah: (v) => setState(() => _kelas = v),
            ),
          if (program.mapel.length > 1)
            DropdownFilter<String>(
              label: 'Mapel',
              nilai: program.mapel.any((m) => m.id == _mapel) ? _mapel : '',
              opsi: [('', 'Semua mapel'), for (final m in program.mapel) (m.id, m.nama)],
              padaUbah: (v) => setState(() => _mapel = v),
            ),
        ],
      ),
      // Chip fase: mulai di fase yang sedang berjalan supaya pertemuan terdekat langsung terlihat.
      if (nomorFase.length > 1) ...[
        const SizedBox(height: Jarak.s3),
        ChipSaring<int>(
          awalanKunci: 'fase',
          pilihan: [
            const PilihanSaring(_semuaFase, 'Semua fase', kunci: 'semua'),
            for (final no in nomorFase) PilihanSaring(no, Fase.label(no, program.faseNomor(no)?.nama ?? '')),
          ],
          terpilih: nomorFase.contains(fase) ? fase : _semuaFase,
          padaPilih: (v) => setState(() => _fase = v),
        ),
      ],
      if (meetGagal) ...[
        const SizedBox(height: Jarak.s3),
        GalatSebaris('Tautan Meet belum bisa dimuat.', ulangi: () => ref.invalidate(meetProgramProvider(program.id))),
      ],
      if (slotGagal) ...[
        const SizedBox(height: Jarak.s3),
        GalatSebaris('Daftar slot belum bisa dimuat, jadi kelas yang kamu ampu belum ditandai.', ulangi: () => ref.invalidate(slotProgramProvider(program.id))),
      ],
      const SizedBox(height: Jarak.s6),
    ];

    if (daftar.isEmpty) {
      anak.add(const Kosong(ikon: Icons.event_note_outlined, judul: 'Jadwal belum tersedia', pesan: 'Panitia belum membuat jadwal. Cek lagi nanti.'));
    } else if (tersaring.isEmpty) {
      anak.add(KosongFilter(padaHapus: _hapusFilter));
    } else {
      anak.addAll(_bagianFase(context, tampilBaris, tersaring, sekarang, petaMeet, idSlotSaya));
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

  static String _keterangan(TampilProgram tampil, DateTime sekarang) {
    final program = tampil.program;
    if (!program.aktif(sekarang)) {
      // Rekaman diturunkan otomatis 12 bulan setelah program berakhir.
      return 'Program ini sudah selesai. ${program.rekamanDiturunkan == null ? 'Jadwal, materi, dan rekamannya' : 'Jadwal dan materinya'} masih bisa dibuka.';
    }
    final untukku = tampil.peserta
        ? ' Kamu boleh ikut kelas lain; kehadiranmu tetap dihitung.'
        : tampil.staf
        ? ' Kelas yang kamu ampu diberi tanda.'
        : tampil.anggota != null && !tampil.admin
        ? ' Kamu bisa ikut setelah pendaftaranmu diterima.'
        : '';
    return 'Jadwal semua kelas per fase.$untukku';
  }

  /// Kartu mapel per fase. Mapel urut menurut pertemuan paling awal yang lolos filter, jadi peserta yang melihat kelasnya sendiri
  /// membaca jadwalnya urut tanggal; yang belum dijadwalkan di akhir, dan yang sama waktunya menurut urutan mapel di program.
  List<Widget> _bagianFase(BuildContext context, TampilProgram tampil, List<Pertemuan> semua, DateTime sekarang, Map<String, Meet> petaMeet, Set<String> idSlotSaya) {
    final program = tampil.program;
    final nomorFase = <int>{for (final f in program.fase) f.no, for (final p in semua) p.fase}.toList()..sort();
    final urutMapel = [for (final m in program.mapel) m.id];
    final urutKelas = program.kelas;

    int indeks(List<String> urut, String id) {
      final i = urut.indexOf(id);
      return i < 0 ? urut.length : i;
    }

    final hasil = <Widget>[];
    for (final no in nomorFase) {
      final dalamFase = [
        for (final p in semua)
          if (p.fase == no) p,
      ];
      if (dalamFase.isEmpty) continue;
      final fase = program.faseNomor(no);
      final judul = fase == null || fase.nama.trim().isEmpty ? 'Fase $no' : fase.nama.trim();
      final rentang = fase == null ? '' : rentangFase(fase);
      final berjalan = fase != null && fase.mencakup(sekarang);
      final keterangan = [if (rentang.isNotEmpty) rentang, if (berjalan) 'Sedang berjalan'].join(' · ');

      final paling = <String, DateTime?>{};
      for (final p in dalamFase) {
        final (lama, mulai) = (paling[p.mapel], p.mulai);
        paling[p.mapel] = lama == null || (mulai != null && mulai.isBefore(lama)) ? mulai : lama;
      }
      final idMapel = paling.keys.toList()
        ..sort((a, b) {
          final (ma, mb) = (paling[a], paling[b]);
          if ((ma == null) != (mb == null)) return ma == null ? 1 : -1;
          final w = ma == null ? 0 : ma.compareTo(mb!);
          if (w != 0) return w;
          final c = indeks(urutMapel, a).compareTo(indeks(urutMapel, b));
          return c != 0 ? c : a.compareTo(b);
        });

      hasil.add(JudulBagian(judul, ikon: Icons.calendar_month_outlined, keterangan: keterangan.isEmpty ? null : keterangan));
      hasil.add(const SizedBox(height: Jarak.s3));
      for (final mapel in idMapel) {
        final dalamMapel = [
          for (final p in dalamFase)
            if (p.mapel == mapel) p,
        ];
        dalamMapel.sort((a, b) {
          // Kelas sendiri lebih dulu, lalu urutan kelas program.
          final sa = BarisJadwal.milikSaya(tampil, a, idSlotSaya) ? 0 : 1;
          final sb = BarisJadwal.milikSaya(tampil, b, idSlotSaya) ? 0 : 1;
          if (sa != sb) return sa.compareTo(sb);
          final c = indeks(urutKelas, a.kelas).compareTo(indeks(urutKelas, b.kelas));
          return c != 0 ? c : a.kelas.compareTo(b.kelas);
        });
        hasil.add(
          KartuMapelFase(
            judul: program.namaMapel(mapel),
            baris: [
              for (final p in dalamMapel)
                BarisJadwal(
                  program: program,
                  pertemuan: p,
                  tampil: tampil,
                  meet: petaMeet[p.id],
                  sekarang: sekarang,
                  idSlotSaya: idSlotSaya,
                  ringkas: _kelas.isNotEmpty,
                  padaBuka: () => context.push(Rute.pertemuan(program.id, p.id)),
                ),
            ],
          ),
        );
        hasil.add(const SizedBox(height: Jarak.s3));
      }
      hasil.add(const SizedBox(height: Jarak.s5));
    }
    return hasil;
  }
}
