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
import '../../../widget/bimbel/bersama/provider_bersama.dart' show abstrakSayaProvider;
import '../../../widget/bimbel/bersama/riwayat_poin.dart';
import '../../../widget/kartu_bagian.dart';
import 'provider_peserta.dart';
import 'widget_peserta.dart';

// Bagian beranda peserta tentang poin: satu kartu ringkas berisi poin dan hadir, posisi dan urutan kelas, lencana, dan
// catatan poin terbaru. Rinciannya (klasemen, deskripsi lencana, ringkasan per sumber) ada di Peringkat dan Riwayat poin.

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

/// Dua ubin sama lebar dan sama tinggi dalam satu baris; bertumpuk bila tiap ubin kurang dari 140 dp (dikali skala teks),
/// supaya angka besar tidak terpotong. Tanpa [kanan], [kiri] memenuhi baris.
class _DuaUbin extends StatelessWidget {
  const _DuaUbin({required this.kiri, this.kanan});

  final Widget kiri;
  final Widget? kanan;

  @override
  Widget build(BuildContext context) {
    final kanan = this.kanan;
    if (kanan == null) return kiri;
    return LayoutBuilder(
      builder: (context, batas) {
        if (batas.maxWidth < 2 * MediaQuery.textScalerOf(context).scale(140) + Jarak.s3) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [kiri, const SizedBox(height: Jarak.s3), kanan]);
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [Expanded(child: kiri), const SizedBox(width: Jarak.s3), Expanded(child: kanan)],
          ),
        );
      },
    );
  }
}

/// Judul kecil satu bagian di dalam kartu poin, dengan aksi opsional di kanan.
class _SubJudul extends StatelessWidget {
  const _SubJudul(this.teks, {this.aksi});

  final String teks;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Semantics(header: true, child: Text(teks, style: Theme.of(context).textTheme.titleSmall))),
      ?aksi,
    ],
  );
}

/// Jumlah catatan poin terbaru di beranda; selebihnya di halaman Riwayat poin.
const int _riwayatBeranda = 3;

/// (c) Satu kartu poin: poin dan hadir, posisi dan urutan kelas (diambil sekali, bisa disegarkan), lencana ringkas, dan
/// catatan poin terbaru. Tiap bagian memuat datanya sendiri; galat satu bagian tidak memblokir bagian lain.
class KartuPoin extends ConsumerWidget {
  const KartuPoin({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tampilAsync(
            skor,
            pesanMemuat: 'Memuat poinmu',
            ulangi: () => ref.invalidate(skorSayaProvider(kunci)),
            data: (s) => _DuaUbin(
              kiri: _Angka(label: 'Poin kamu', nilai: formatAngka(s?.poinTampil ?? 0), keterangan: s == null ? 'Belum ada poin' : null),
              kanan: _Angka(label: 'Hadir', nilai: formatAngka(s?.hadir ?? 0), keterangan: (s?.lintas ?? 0) > 0 ? '${s?.lintas} lintas kelas' : 'pertemuan'),
            ),
          ),
          if (skor.value == null && !skor.isLoading && !skor.hasError)
            const Padding(padding: EdgeInsets.only(top: Jarak.s2), child: Text('Absen di pertemuan pertamamu untuk mulai mengumpulkan poin.')),
          const Divider(height: Jarak.s6),
          _SubJudul(
            'Peringkat',
            aksi: IconButton(
              tooltip: 'Segarkan peringkat',
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: memuatUlang ? null : () => ref.invalidate(peringkatPesertaProvider(konteks.programId)),
              icon: memuatUlang ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh),
            ),
          ),
          tampilAsync(
            peringkat,
            pesanMemuat: 'Memuat peringkat',
            ulangi: () => ref.invalidate(peringkatPesertaProvider(konteks.programId)),
            data: (daftar) => _IsiPeringkat(konteks: konteks, daftar: daftar),
          ),
          const Divider(height: Jarak.s6),
          _BagianLencana(konteks: konteks),
          _BagianRiwayat(konteks: konteks, program: program),
        ],
      ),
    );
  }
}

/// Posisi sendiri dan urutan kelas sendiri menurut total poin kelas. Klasemen lengkap ada di halaman Peringkat.
class _IsiPeringkat extends StatelessWidget {
  const _IsiPeringkat({required this.konteks, required this.daftar});

  final KonteksSaya konteks;
  final List<Skor> daftar;

  @override
  Widget build(BuildContext context) {
    final baris = [for (final s in daftar) (uid: s.uid, nama: s.nama, poin: s.poin, hadir: s.hadir)];
    final posisi = posisiSaya(baris, konteks.keanggotaan.uid);
    // Sama dengan KartuKlasemen di halaman Peringkat: poin tampil, dan hanya kelas program.
    final kelasProgram = {...?konteks.program?.kelas};
    final klasemen = klasemenKelas([
      for (final s in daftar)
        if (kelasProgram.contains(s.kelas)) (uid: s.uid, nama: s.nama, kelas: s.kelas!, poin: s.poinTampil, hadir: s.hadir),
    ]);
    final kelasSaya = (konteks.kelas ?? '').trim();
    final milikku = klasemen.where((k) => k.kelas == kelasSaya).firstOrNull;
    final terpotong = daftar.length >= batasPeringkat;
    // Urutan kelas hanya berarti bila ada lebih dari satu kelas berpoin. Kelas dengan total sama berbagi urutan.
    final urutanKelas = milikku == null || klasemen.length < 2 ? null : 1 + klasemen.where((k) => k.totalPoin > milikku.totalPoin).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DuaUbin(
          kiri: _Angka(
            label: 'Posisimu',
            nilai: posisi.peringkat == null && posisi.tampil == '-' ? 'Belum ada' : posisi.tampil,
            keterangan: posisi.total == 0 ? 'belum ada peserta berpoin' : 'dari ${terpotong ? '$batasPeringkat+' : posisi.total} peserta di papan',
          ),
          kanan: urutanKelas == null
              ? null
              : _Angka(label: 'Urutan kelas ${milikku!.label}', nilai: '$urutanKelas', keterangan: 'dari ${klasemen.length} kelas · ${_poin(milikku.totalPoin)}'),
        ),
        if (terpotong)
          Padding(
            padding: const EdgeInsets.only(top: Jarak.s1),
            child: Text('Dihitung dari $batasPeringkat skor teratas.', style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }
}

/// Lencana ringkas: jumlah yang diraih, satu baris ikon (judul dan status di tooltip dan pembaca layar), dan lencana yang
/// paling dekat diraih. Deskripsi dan kemajuan tiap lencana ada di panel Lencanamu di halaman Peringkat.
class _BagianLencana extends ConsumerWidget {
  const _BagianLencana({required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kunci = (programId: konteks.programId, uid: konteks.keanggotaan.uid);
    final absen = ref.watch(absenSayaProvider(kunci));
    final kunciAbstrak = (pid: konteks.programId, uid: konteks.keanggotaan.uid);
    final abstrak = ref.watch(abstrakSayaProvider(kunciAbstrak));
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId));
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SubJudul('Lencana'),
        const SizedBox(height: Jarak.s1),
        tampilAsync(
          absen,
          pesanMemuat: 'Memuat lencana',
          ulangi: () => ref.invalidate(absenSayaProvider(kunci)),
          data: (daftarAbsen) => tampilAsync(
            abstrak,
            pesanMemuat: 'Memuat lencana',
            ulangi: () => ref.invalidate(abstrakSayaProvider(kunciAbstrak)),
            data: (daftarAbstrak) => tampilAsync(
              pertemuan,
              pesanMemuat: 'Memuat lencana',
              ulangi: () => ref.invalidate(pertemuanProgramProvider(konteks.programId)),
              data: (daftarPertemuan) {
                final lencana = hitungLencana(
                  [for (final a in daftarAbsen) (pertemuanId: a.pertemuanId, mapel: a.mapel, fase: a.fase, lintas: a.lintasKelas, bonus: a.poinBonus)],
                  pertemuan: [for (final p in daftarPertemuan) (id: p.id, mapel: p.mapel, fase: p.fase, kelas: p.kelas)],
                  kelasSaya: konteks.kelas ?? '',
                  // Dihitung dari abstraknya, sama dengan panel Lencanamu: poin abstrak program boleh 0.
                  abstrakDiterima: daftarAbstrak.where((a) => a.status == StatusAbstrak.diterima).length,
                );
                final diraih = lencana.where((l) => l.diraih).length;
                final belum = lencana.where((l) => !l.diraih && l.kemajuan > 0).toList()..sort((a, b) => b.kemajuan.compareTo(a.kemajuan));
                final dekat = belum.firstOrNull;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$diraih dari ${lencana.length} lencana diraih.', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
                    const SizedBox(height: Jarak.s2),
                    Wrap(spacing: Jarak.s2, runSpacing: Jarak.s2, children: [for (final l in lencana) _IkonLencana(lencana: l)]),
                    if (dekat != null) ...[
                      const SizedBox(height: Jarak.s2),
                      Text('Paling dekat: ${dekat.judul}, kemajuan ${(dekat.kemajuan * 100).round()}%.', style: tema.bodySmall),
                    ],
                    TextButton(style: gayaTombolTeks, onPressed: () => context.go(Rute.peringkat), child: const Text('Lihat semua lencana')),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Satu lencana sebagai ikon bulat. Yang sudah diraih berlatar hijau dengan tanda centang; judul dan status ada di tooltip
/// dan label pembaca layar, jadi statusnya tidak hanya dibedakan dengan warna.
class _IkonLencana extends StatelessWidget {
  const _IkonLencana({required this.lencana});

  final Lencana lencana;

  @override
  Widget build(BuildContext context) {
    final persen = (lencana.kemajuan * 100).round();
    final status = lencana.diraih ? 'Diraih' : (persen == 0 ? 'Belum diraih' : 'Kemajuan $persen%');
    final diraih = lencana.diraih;
    return Tooltip(
      message: '${lencana.judul}: $status',
      excludeFromSemantics: true,
      child: Semantics(
        label: '${lencana.judul}. $status.',
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: diraih ? Warna.benar : Warna.tinta50,
            shape: BoxShape.circle,
            border: Border.all(color: diraih ? Warna.benar : Warna.tinta100),
          ),
          alignment: Alignment.center,
          child: Icon(diraih ? Icons.check : _ikonLencana(lencana.kode), size: 20, color: diraih ? Colors.white : Warna.tinta600),
        ),
      ),
    );
  }
}

/// Catatan poin terbaru dan tautan ke halaman Riwayat poin. Tanpa catatan, bagian ini tidak tampil (ajakan absen sudah ada
/// di bagian poin).
class _BagianRiwayat extends ConsumerWidget {
  const _BagianRiwayat({required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kunci = (pid: konteks.programId, uid: konteks.keanggotaan.uid);
    final riwayat = ref.watch(riwayatPoinSayaProvider(kunci));
    if (riwayat.hasValue && !riwayat.isLoading && riwayat.requireValue.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: Jarak.s6),
        const _SubJudul('Poin terbaru'),
        tampilAsync(
          riwayat,
          pesanMemuat: 'Memuat riwayat',
          ulangi: () => segarkanRiwayatPoin(ref, kunci),
          data: (semua) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
          ),
        ),
      ],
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
