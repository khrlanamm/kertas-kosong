import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/lencana.dart';
import '../../../util/bimbel/peringkat.dart';
import '../../../util/waktu.dart';
import '../../../util/bimbel/riwayat_poin.dart' show ringkasSumber;
import '../../../widget/bimbel/bersama/riwayat_poin.dart';
import '../../../widget/kartu_bagian.dart';
import 'provider_peserta.dart';
import 'widget_peserta.dart';

// Bagian beranda peserta tentang poin: poin dan peringkat, lencana, dan riwayat poin.

String _poin(int n) => '${formatAngka(n)} poin';

/// Satu angka besar dengan keterangan (poin, peringkat, jumlah hadir), di dalam ubin tinta muda.
class _Angka extends StatelessWidget {
  const _Angka({required this.label, required this.nilai, this.keterangan});

  final String label;
  final String nilai;
  final String? keterangan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 120),
      padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s4, Jarak.s3),
      decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.tinta100)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: tema.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
          Text(nilai, style: tema.angka.copyWith(fontSize: tema.headlineMedium?.fontSize, height: 1.2)),
          if (keterangan != null) Text(keterangan!, style: tema.bodySmall),
        ],
      ),
    );
  }
}

/// (c) Poin sendiri, peringkat (diambil sekali, bisa disegarkan), klasemen kelas ringkas, dan tautan ke peringkat penuh.
class KartuPoin extends ConsumerWidget {
  const KartuPoin({super.key, required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kunci = (programId: konteks.programId, uid: konteks.keanggotaan.uid);
    final skor = ref.watch(skorSayaProvider(kunci));
    final peringkat = ref.watch(peringkatPesertaProvider(konteks.programId));
    final memuatUlang = peringkat.isLoading;
    return KartuBagian(
      judul: 'Poin dan peringkat',
      ikon: Icons.leaderboard_outlined,
      jarakBawah: Jarak.s4,
      tautan: TextButton.icon(
        style: gayaTombolTeks,
        onPressed: () => context.go(Rute.peringkat),
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Lihat peringkat'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tampilAsync(
            skor,
            pesanMemuat: 'Memuat poinmu',
            ulangi: () => ref.invalidate(skorSayaProvider(kunci)),
            data: (s) {
              final poin = _Angka(label: 'Poin kamu', nilai: formatAngka(s?.poinTampil ?? 0), keterangan: s == null ? 'Belum ada poin' : null);
              final hadir = _Angka(label: 'Hadir', nilai: formatAngka(s?.hadir ?? 0), keterangan: (s?.lintas ?? 0) > 0 ? '${s?.lintas} lintas kelas' : 'pertemuan');
              // Dua ubin sama lebar dan sama tinggi mengisi baris; bertumpuk bila tiap ubin kurang dari 140 dp (dikali skala
              // teks), supaya angka besar tidak terpotong.
              return LayoutBuilder(
                builder: (context, batas) {
                  if (batas.maxWidth < 2 * MediaQuery.textScalerOf(context).scale(140) + Jarak.s3) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [poin, const SizedBox(height: Jarak.s3), hadir]);
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [Expanded(child: poin), const SizedBox(width: Jarak.s3), Expanded(child: hadir)],
                    ),
                  );
                },
              );
            },
          ),
          if (skor.value == null && !skor.isLoading && !skor.hasError)
            const Padding(padding: EdgeInsets.only(top: Jarak.s2), child: Text('Absen di pertemuan pertamamu untuk mulai mengumpulkan poin.')),
          const Divider(height: Jarak.s8),
          Row(
            children: [
              Expanded(child: Text('Peringkat', style: Theme.of(context).textTheme.titleSmall)),
              IconButton(
                tooltip: 'Segarkan peringkat',
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: memuatUlang ? null : () => ref.invalidate(peringkatPesertaProvider(konteks.programId)),
                icon: memuatUlang ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh),
              ),
            ],
          ),
          tampilAsync(
            peringkat,
            pesanMemuat: 'Memuat peringkat',
            ulangi: () => ref.invalidate(peringkatPesertaProvider(konteks.programId)),
            data: (daftar) => _IsiPeringkat(konteks: konteks, daftar: daftar),
          ),
        ],
      ),
    );
  }
}

class _IsiPeringkat extends StatelessWidget {
  const _IsiPeringkat({required this.konteks, required this.daftar});

  final KonteksSaya konteks;
  final List<Skor> daftar;

  @override
  Widget build(BuildContext context) {
    final baris = [for (final s in daftar) (uid: s.uid, nama: s.nama, poin: s.poin, hadir: s.hadir)];
    final posisi = posisiSaya(baris, konteks.keanggotaan.uid);
    final klasemen = klasemenKelas([for (final s in daftar) (uid: s.uid, nama: s.nama, kelas: s.kelas ?? '', poin: s.poin, hadir: s.hadir)]);
    final kelasSaya = (konteks.kelas ?? '').trim();
    final terpotong = daftar.length >= batasPeringkat;
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Angka(
          label: 'Posisimu',
          nilai: posisi.peringkat == null && posisi.tampil == '-' ? 'Belum ada' : posisi.tampil,
          keterangan: posisi.total == 0 ? 'belum ada peserta berpoin' : 'dari ${terpotong ? '$batasPeringkat+' : posisi.total} peserta',
        ),
        if (klasemen.isNotEmpty) ...[
          const SizedBox(height: Jarak.s4),
          Text('Klasemen kelas', style: tema.titleSmall),
          const SizedBox(height: Jarak.s1),
          for (final k in klasemen)
            Container(
              margin: const EdgeInsets.only(top: Jarak.s1),
              padding: const EdgeInsets.symmetric(horizontal: Jarak.s3, vertical: Jarak.s2),
              // Kelas sendiri disorot dengan latar dan teks "(kelasmu)", bukan warna saja.
              decoration: BoxDecoration(color: k.kelas == kelasSaya ? Warna.tinta50 : null, borderRadius: Sudut.rKecil),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      k.kelas == kelasSaya ? 'Kelas ${k.label} (kelasmu)' : 'Kelas ${k.label}',
                      style: TextStyle(fontWeight: k.kelas == kelasSaya ? FontWeight.w700 : FontWeight.w400),
                    ),
                  ),
                  const SizedBox(width: Jarak.s2),
                  Flexible(
                    child: Text(
                      '${k.jumlah} peserta · ${_poin(k.totalPoin)}',
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ),
                ],
              ),
            ),
          if (terpotong) Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: Text('Dihitung dari $batasPeringkat skor teratas.', style: tema.bodySmall)),
        ],
      ],
    );
  }
}

/// Lencana dengan kemajuan, dihitung dari absen sendiri.
class KartuLencana extends ConsumerWidget {
  const KartuLencana({super.key, required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kunci = (programId: konteks.programId, uid: konteks.keanggotaan.uid);
    final absen = ref.watch(absenSayaProvider(kunci));
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId));
    final skor = ref.watch(skorSayaProvider(kunci)).value;
    return KartuBagian(
      judul: 'Lencana',
      ikon: Icons.emoji_events_outlined,
      jarakBawah: Jarak.s4,
      child: tampilAsync(
        absen,
        pesanMemuat: 'Memuat lencana',
        ulangi: () => ref.invalidate(absenSayaProvider(kunci)),
        data: (daftarAbsen) => tampilAsync(
          pertemuan,
          pesanMemuat: 'Memuat lencana',
          ulangi: () => ref.invalidate(pertemuanProgramProvider(konteks.programId)),
          data: (daftarPertemuan) {
            final lencana = hitungLencana(
              [for (final a in daftarAbsen) (pertemuanId: a.pertemuanId, mapel: a.mapel, fase: a.fase, lintas: a.lintasKelas, bonus: a.poinBonus)],
              pertemuan: [for (final p in daftarPertemuan) (id: p.id, mapel: p.mapel, fase: p.fase, kelas: p.kelas)],
              kelasSaya: konteks.kelas ?? '',
              // Poin abstrak lebih dari nol hanya ada bila ada abstrak yang diterima.
              abstrakDiterima: (skor?.abstrak ?? 0) > 0 ? 1 : 0,
            );
            final diraih = lencana.where((l) => l.diraih).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$diraih dari ${lencana.length} lencana diraih.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
                const SizedBox(height: Jarak.s3),
                // Kisi dua kolom bila kartunya cukup lebar, satu kolom di ponsel atau teks besar.
                LayoutBuilder(
                  builder: (context, batas) {
                    final kolom = batas.maxWidth >= _lebarDuaKolomLencana ? 2 : 1;
                    final lebar = (batas.maxWidth - Jarak.s2 * (kolom - 1)) / kolom;
                    return Wrap(
                      spacing: Jarak.s2,
                      runSpacing: Jarak.s2,
                      children: [for (final l in lencana) SizedBox(width: lebar, child: _BarisLencana(lencana: l))],
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

IconData _ikonLencana(String kode) => switch (kode) {
  KodeLencana.hadirPerdana => Icons.flag_outlined,
  KodeLencana.lengkapMapel => Icons.menu_book_outlined,
  KodeLencana.faseSatuPenuh => Icons.event_available_outlined,
  KodeLencana.penjelajah => Icons.explore_outlined,
  KodeLencana.lintasKelas => Icons.swap_horiz,
  KodeLencana.dapatBonus => Icons.star_outline,
  KodeLencana.abstrakDiterima => Icons.edit_note,
  _ => Icons.emoji_events_outlined,
};

/// Lebar isi kartu lencana mulai dari mana lencana disusun dua kolom.
const double _lebarDuaKolomLencana = 440;

/// Satu lencana: ikon dalam lingkaran, judul, deskripsi, kemajuan, dan status tertulis. Yang sudah diraih berlatar hijau
/// muda dengan tanda centang dan kata "Diraih" (tidak hanya warna).
class _BarisLencana extends StatelessWidget {
  const _BarisLencana({required this.lencana});

  final Lencana lencana;

  @override
  Widget build(BuildContext context) {
    final persen = (lencana.kemajuan * 100).round();
    final status = lencana.diraih ? 'Diraih' : (persen == 0 ? 'Belum diraih' : 'Kemajuan $persen%');
    final tema = Theme.of(context).textTheme;
    final diraih = lencana.diraih;
    return Semantics(
      container: true,
      label: '${lencana.judul}. ${lencana.deskripsi} $status.',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(Jarak.s3),
          decoration: BoxDecoration(
            color: diraih ? Nada.sukses.latar : Colors.white,
            borderRadius: Sudut.rSedang,
            border: Border.all(color: diraih ? Nada.sukses.garis : Warna.tinta100),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: diraih ? Warna.benar : Warna.tinta50, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Icon(diraih ? Icons.check : _ikonLencana(lencana.kode), size: 20, color: diraih ? Colors.white : Warna.tinta600),
              ),
              const SizedBox(width: Jarak.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lencana.judul, style: tema.titleSmall),
                    Text(lencana.deskripsi, style: tema.bodySmall),
                    const SizedBox(height: Jarak.s2),
                    if (!diraih) ...[
                      LinearProgressIndicator(value: lencana.kemajuan, minHeight: 6, borderRadius: BorderRadius.circular(3)),
                      const SizedBox(height: Jarak.s1),
                    ],
                    Text(status, style: tema.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: diraih ? Nada.sukses.teks : Warna.teksRedup)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Jumlah catatan terbaru di kartu beranda; selebihnya di halaman Riwayat poin.
const int _riwayatBeranda = 5;

/// (g) Riwayat poin: ringkasan per sumber (kehadiran, bonus, abstrak, hadiah, koreksi), catatan terbaru, dan tautan ke
/// halaman Riwayat poin.
class KartuRiwayat extends ConsumerWidget {
  const KartuRiwayat({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kunci = (pid: konteks.programId, uid: konteks.keanggotaan.uid);
    final riwayat = ref.watch(riwayatPoinSayaProvider(kunci));
    final tema = Theme.of(context).textTheme;
    return KartuBagian(
      judul: 'Riwayat poin',
      ikon: Icons.history,
      jarakBawah: Jarak.s4,
      child: tampilAsync(
        riwayat,
        pesanMemuat: 'Memuat riwayat',
        ulangi: () => segarkanRiwayatPoin(ref, kunci),
        data: (semua) {
          if (semua.isEmpty) {
            return const TeksKosong(Icons.history_toggle_off, 'Belum ada poin. Poin dari absen, abstrak, hadiah, dan koreksi akan muncul di sini.');
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RingkasanSumberPoin(ringkasan: ringkasSumber(semua)),
              const Divider(height: Jarak.s6),
              Text('Terbaru', style: tema.titleSmall),
              for (final e in semua.take(_riwayatBeranda)) BarisEntriPoin(entri: e, program: program),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: gayaTombolTeks,
                  onPressed: () => context.go(Rute.riwayatPoin),
                  child: Text(semua.length > _riwayatBeranda ? 'Lihat semua riwayat (${semua.length})' : 'Lihat rincian riwayat'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
