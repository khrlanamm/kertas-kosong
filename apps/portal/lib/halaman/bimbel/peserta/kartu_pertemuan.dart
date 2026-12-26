import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_presensi.dart' show Absen, Abstrak;
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/jendela_meet.dart' show meetAktif;
import '../../../util/bimbel/riwayat_poin.dart' show judulMemuatTempat;
import '../../../util/waktu.dart';
import '../../../widget/bimbel/bersama/baris_jadwal.dart' show TandaJadwalDigeser;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show abstrakSayaProvider;
import '../../../widget/kartu_bagian.dart';
import '../../../widget/latar.dart';
import '../../../widget/umum.dart';
import 'logika_peserta.dart';
import 'provider_peserta.dart';
import 'widget_peserta.dart';

// Bagian beranda peserta tentang pertemuan: kartu utama (pertemuan sekarang atau berikutnya), kelas lain yang sedang berlangsung, dan
// tiga pertemuan terdekat. Semua logika waktu memakai jam server lewat [sekarangServerProvider].

/// Absen dan abstrak sendiri di satu program, untuk memilih pertemuan dan mengganti tombol Absen dengan keterangan.
class _CatatanSaya {
  _CatatanSaya(this.absen, List<Abstrak> abstrak) : tercatat = pertemuanSudahTercatat(absen, abstrak);

  /// Selama dimuat atau gagal dimuat isinya kosong, jadi tombol Absen tetap ada.
  factory _CatatanSaya.pantau(WidgetRef ref, KonteksSaya konteks) {
    final uid = konteks.keanggotaan.uid;
    return _CatatanSaya(
      ref.watch(absenSayaProvider((programId: konteks.programId, uid: uid))).value ?? const [],
      ref.watch(abstrakSayaProvider((pid: konteks.programId, uid: uid))).value ?? const [],
    );
  }

  final List<Absen> absen;

  /// Id pertemuan yang poinnya sudah tercatat, dari absen atau abstrak.
  final Set<String> tercatat;

  /// Tombol Absen atau keterangan penggantinya; null bila tidak ada apa-apa.
  Widget? aksi(String programId, Pertemuan p, DateTime sekarang) {
    final absenku = absen.where((a) => a.pertemuanId == p.id).firstOrNull;
    return aksiAbsen(programId: programId, pertemuan: p, sekarang: sekarang, absen: absenku, abstrakDiterima: absenku == null && tercatat.contains(p.id));
  }

  /// Masih ada yang perlu diabsen di [p].
  bool perluAbsen(Pertemuan p, DateTime sekarang) => p.absenTerbuka(sekarang) && !tercatat.contains(p.id);

  Label labelStatus(Pertemuan p, DateTime sekarang) {
    if (perluAbsen(p, sekarang)) return const Label('Absen terbuka', nada: Nada.sorot);
    if (sedangBerlangsung(p, sekarang)) return const Label('Sedang berlangsung', nada: Nada.sukses);
    return const Label('Terjadwal', nada: Nada.info);
  }
}

/// Lebar isi kartu mulai dari mana tombol pertemuan berikutnya pindah ke kanan keterangan.
const double _lebarTombolSamping = 640;

/// Hitung mundur atau keterangan waktu satu pertemuan.
String teksWaktuPertemuan(Pertemuan p, DateTime sekarang) {
  final a = p.mulai;
  final b = p.selesai;
  if (a == null) return 'Belum dijadwalkan';
  if (sedangBerlangsung(p, sekarang)) return b == null ? 'Sedang berlangsung' : 'Sedang berlangsung, selesai pukul ${formatJam(b)}';
  if (sekarang.isBefore(a)) return 'Mulai dalam ${teksHitungMundur(a.difference(sekarang), formatHitungMundur)}';
  return 'Kelas sudah selesai, absen masih dibuka';
}

/// Judul kartu utama menurut keadaan pertemuannya.
String _judulKartu(Pertemuan p, DateTime sekarang) {
  if (sedangBerlangsung(p, sekarang)) return 'Pertemuan sekarang';
  final mulai = p.mulai;
  final lewat = mulai != null && !sekarang.isBefore(mulai);
  return lewat && p.absenTerbuka(sekarang) ? 'Absen masih dibuka' : 'Pertemuan berikutnya';
}

/// (a) Kartu utama: pertemuan sekarang atau berikutnya untuk kelas sendiri. Selama ada pertemuan yang akan datang, ini kartu utama
/// beranda (ditekankan, selebar halaman); saat memuat, galat, atau tanpa pertemuan, kartu biasa.
class KartuPertemuanBerikutnya extends ConsumerWidget {
  const KartuPertemuanBerikutnya({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId));
    final daftar = pertemuan.hasError ? null : pertemuan.value;
    if (daftar == null) {
      return KartuBagian(
        judul: 'Pertemuan berikutnya',
        ikon: Icons.event_outlined,
        jarakBawah: Jarak.s4,
        child: tampilAsync(
          pertemuan,
          pesanMemuat: 'Memuat jadwal',
          ulangi: () => ref.invalidate(pertemuanProgramProvider(konteks.programId)),
          data: (_) => const SizedBox.shrink(),
        ),
      );
    }
    final sekarang = ref.watch(sekarangServerProvider);
    final catatan = _CatatanSaya.pantau(ref, konteks);
    final rencana = rencanaKelasSendiri(daftar, konteks.kelas ?? '', sekarang, sudahAbsen: catatan.tercatat);
    final p = rencana.utama;
    if (p == null) {
      return KartuBagian(
        judul: 'Pertemuan berikutnya',
        ikon: Icons.event_outlined,
        jarakBawah: Jarak.s4,
        child: TeksKosong(
          Icons.event_busy_outlined,
          rencana.adaPertemuan ? 'Semua pertemuan kelasmu sudah selesai. Rekamannya ada di perpustakaan.' : 'Belum ada pertemuan yang dijadwalkan untuk kelasmu.',
        ),
      );
    }
    return KartuBagian(
      judul: _judulKartu(p, sekarang),
      ikon: Icons.event_outlined,
      penekanan: true,
      jarakBawah: Jarak.s4,
      aksi: catatan.labelStatus(p, sekarang),
      child: _IsiPertemuanBerikutnya(konteks: konteks, program: program, p: p, sekarang: sekarang, absen: catatan.aksi(konteks.programId, p, sekarang)),
    );
  }
}

class _IsiPertemuanBerikutnya extends StatelessWidget {
  const _IsiPertemuanBerikutnya({required this.konteks, required this.program, required this.p, required this.sekarang, required this.absen});

  final KonteksSaya konteks;
  final ProgramBimbel program;
  final Pertemuan p;
  final DateTime sekarang;

  /// Tombol Absen atau keterangan penggantinya.
  final Widget? absen;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final keterangan = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TeksStabilo(program.namaMapel(p.mapel), style: tema.headlineSmall),
        const SizedBox(height: Jarak.s1),
        Text(
          judulMemuatTempat(p.judul, fase: p.fase, namaFase: program.faseNomor(p.fase)?.nama, kelas: p.kelas)
              ? p.judul
              : 'Fase ${p.fase}${p.judul.isEmpty ? '' : ': ${p.judul}'} · Kelas ${p.kelas}',
          style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
        const SizedBox(height: Jarak.s3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ExcludeSemantics(child: Icon(Icons.schedule, size: 20, color: Warna.tinta700)),
            const SizedBox(width: Jarak.s2),
            Expanded(child: Text(teksJadwal(p))),
          ],
        ),
        TandaJadwalDigeser(pertemuan: p, jarakAtas: Jarak.s2),
        const SizedBox(height: Jarak.s2),
        Semantics(
          liveRegion: false,
          child: Text(teksWaktuPertemuan(p, sekarang), style: tema.angka.copyWith(color: Warna.tinta800)),
        ),
      ],
    );
    final tombol = Wrap(
      spacing: Jarak.s3,
      runSpacing: Jarak.s3,
      crossAxisAlignment: WrapCrossAlignment.start,
      children: [
        TombolMeet(programId: konteks.programId, pertemuan: p, sekarang: sekarang),
        ?absen,
      ],
    );
    // Tombol di kanan keterangan bila kartunya lebar; di layar sempit atau teks besar tombol turun ke bawahnya.
    return LayoutBuilder(
      builder: (context, batas) {
        if (batas.maxWidth >= _lebarTombolSamping) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: keterangan),
              const SizedBox(width: Jarak.s6),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: tombol),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [keterangan, const SizedBox(height: Jarak.s4), tombol],
        );
      },
    );
  }
}

/// (b) Kelas lain yang sedang berlangsung atau absennya terbuka: satu baris terlipat berhitungan ("2 kelas, absen terbuka")
/// yang dibuka untuk melihat tombol Meet dan Absen tiap kelas. Tidak tampil bila tidak ada, sedang memuat, atau galat (kartu
/// pertemuan berikutnya sudah menampilkan keadaan itu).
class KartuKelasLain extends ConsumerWidget {
  const KartuKelasLain({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daftar = ref.watch(pertemuanProgramProvider(konteks.programId)).value;
    if (daftar == null) return const SizedBox.shrink();
    return _IsiKelasLain(konteks: konteks, program: program, daftar: daftar);
  }
}

class _IsiKelasLain extends ConsumerWidget {
  const _IsiKelasLain({required this.konteks, required this.program, required this.daftar});

  final KonteksSaya konteks;
  final ProgramBimbel program;
  final List<Pertemuan> daftar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sekarang = ref.watch(sekarangServerProvider);
    final catatan = _CatatanSaya.pantau(ref, konteks);
    final lain = kelasLainBerlangsung(daftar, konteks.kelas ?? '', sekarang, sudahAbsen: catatan.tercatat);
    if (lain.isEmpty) return const SizedBox.shrink();
    final tema = Theme.of(context).textTheme;
    final adaAbsen = lain.any((p) => catatan.perluAbsen(p, sekarang));
    // Satu baris terlipat dengan hitungan supaya beranda tidak didominasi kelas yang bukan kelasnya; isinya sama seperti dulu.
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s4),
      child: Card(
        key: const ValueKey('kelas-lain'),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s1),
          childrenPadding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s4),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          leading: const UbinIkon(Icons.swap_horiz),
          title: Text('Kelas lain sedang berlangsung', style: tema.titleMedium),
          subtitle: Text('${lain.length} kelas${adaAbsen ? ', absen terbuka' : ''}', style: tema.bodySmall),
          children: [
            Text('Kamu boleh ikut dan absen di kelas lain. Poinnya tetap masuk, ditandai lintas kelas.', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
            for (final p in lain) ...[
              const Divider(height: Jarak.s6),
              Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${program.namaMapel(p.mapel)} · Kelas ${p.kelas}', style: tema.titleSmall),
                  const Label('Lintas kelas', nada: Nada.info),
                  catatan.labelStatus(p, sekarang),
                ],
              ),
              const SizedBox(height: Jarak.s1),
              Text(teksJadwal(p), style: tema.bodySmall),
              const SizedBox(height: Jarak.s3),
              Wrap(
                spacing: Jarak.s3,
                runSpacing: Jarak.s3,
                crossAxisAlignment: WrapCrossAlignment.start,
                children: [
                  if (meetAktif(p, sekarang)) TombolMeet(programId: konteks.programId, pertemuan: p, sekarang: sekarang, label: 'Ikut kelas ini'),
                  ?catatan.aksi(konteks.programId, p, sekarang),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// (d) Tiga pertemuan terdekat berikutnya dan tautan ke jadwal lengkap.
class KartuJadwalTerdekat extends ConsumerWidget {
  const KartuJadwalTerdekat({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId));
    return KartuBagian(
      judul: 'Jadwal terdekat',
      ikon: Icons.calendar_month_outlined,
      jarakBawah: Jarak.s4,
      tautan: TextButton.icon(
        style: gayaTombolTeks,
        onPressed: () => context.go(Rute.jadwal),
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Jadwal lengkap'),
      ),
      child: tampilAsync(
        pertemuan,
        pesanMemuat: 'Memuat jadwal',
        ulangi: () => ref.invalidate(pertemuanProgramProvider(konteks.programId)),
        data: (daftar) => _IsiJadwalTerdekat(konteks: konteks, program: program, daftar: daftar),
      ),
    );
  }
}

class _IsiJadwalTerdekat extends ConsumerWidget {
  const _IsiJadwalTerdekat({required this.konteks, required this.program, required this.daftar});

  final KonteksSaya konteks;
  final ProgramBimbel program;
  final List<Pertemuan> daftar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sekarang = ref.watch(sekarangServerProvider);
    final catatan = _CatatanSaya.pantau(ref, konteks);
    final berikutnya = rencanaKelasSendiri(daftar, konteks.kelas ?? '', sekarang, sudahAbsen: catatan.tercatat).berikutnya;
    if (berikutnya.isEmpty) return const TeksKosong(Icons.event_available_outlined, 'Belum ada pertemuan lain yang dijadwalkan.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < berikutnya.length; i++) ...[
          if (i > 0) const Divider(height: Jarak.s2),
          _BarisJadwal(
            programId: konteks.programId,
            p: berikutnya[i],
            program: program,
            status: catatan.labelStatus(berikutnya[i], sekarang),
            absen: catatan.aksi(konteks.programId, berikutnya[i], sekarang),
          ),
        ],
      ],
    );
  }
}

class _BarisJadwal extends StatelessWidget {
  const _BarisJadwal({required this.programId, required this.p, required this.program, required this.status, required this.absen});

  final String programId;
  final Pertemuan p;
  final ProgramBimbel program;
  final Label status;

  /// Tombol Absen atau keterangan penggantinya.
  final Widget? absen;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MergeSemantics(
          child: Semantics(
            container: true,
            button: true,
            child: InkWell(
              borderRadius: Sudut.rKecil,
              onTap: () => context.push(Rute.pertemuan(programId, p.id)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(judulPertemuan(p, program.namaMapel), style: tema.titleSmall),
                            const SizedBox(height: 2),
                            Text(teksJadwal(p), style: tema.bodySmall),
                            const SizedBox(height: Jarak.s1),
                            status,
                            TandaJadwalDigeser(pertemuan: p, jarakAtas: Jarak.s1),
                          ],
                        ),
                      ),
                      const ExcludeSemantics(child: Icon(Icons.chevron_right, color: Warna.teksRedup)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (absen != null) Padding(padding: const EdgeInsets.only(bottom: Jarak.s2), child: absen),
      ],
    );
  }
}
