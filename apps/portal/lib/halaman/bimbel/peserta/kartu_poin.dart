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
import '../../../widget/umum.dart';
import 'provider_peserta.dart';
import 'widget_peserta.dart';

// Bagian beranda peserta tentang poin: poin dan peringkat, lencana, dan riwayat poin.

String _poin(int n) => '${formatAngka(n)} poin';

/// Satu angka besar dengan keterangan (poin, peringkat, jumlah hadir).
class _Angka extends StatelessWidget {
  const _Angka({required this.label, required this.nilai, this.keterangan});

  final String label;
  final String nilai;
  final String? keterangan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: tema.labelMedium),
          Text(nilai, style: tema.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: Warna.tintaTua)),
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
            data: (s) => Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _Angka(label: 'Poin kamu', nilai: formatAngka(s?.poinTampil ?? 0), keterangan: s == null ? 'Belum ada poin' : null),
                _Angka(label: 'Hadir', nilai: formatAngka(s?.hadir ?? 0), keterangan: (s?.lintas ?? 0) > 0 ? '${s?.lintas} lintas kelas' : 'pertemuan'),
              ],
            ),
          ),
          if (skor.value == null && !skor.isLoading && !skor.hasError)
            const Padding(padding: EdgeInsets.only(top: 8), child: Text('Absen di pertemuan pertamamu untuk mulai mengumpulkan poin.')),
          const Divider(height: 32),
          Row(
            children: [
              Expanded(child: Text('Peringkat', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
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
        Wrap(
          spacing: 24,
          runSpacing: 12,
          children: [
            _Angka(
              label: 'Posisimu',
              nilai: posisi.peringkat == null && posisi.tampil == '-' ? 'Belum ada' : posisi.tampil,
              keterangan: posisi.total == 0 ? 'belum ada peserta berpoin' : 'dari ${terpotong ? '$batasPeringkat+' : posisi.total} peserta',
            ),
          ],
        ),
        if (klasemen.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Klasemen kelas', style: tema.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (final k in klasemen)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      k.kelas == kelasSaya ? 'Kelas ${k.label} (kelasmu)' : 'Kelas ${k.label}',
                      style: TextStyle(fontWeight: k.kelas == kelasSaya ? FontWeight.w700 : FontWeight.w400),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: Text('${k.jumlah} peserta · ${_poin(k.totalPoin)}', textAlign: TextAlign.end)),
                ],
              ),
            ),
          if (terpotong) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Dihitung dari $batasPeringkat skor teratas.', style: tema.bodySmall)),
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
                Text('$diraih dari ${lencana.length} lencana diraih.'),
                const SizedBox(height: 8),
                for (final l in lencana) _BarisLencana(lencana: l),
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

class _BarisLencana extends StatelessWidget {
  const _BarisLencana({required this.lencana});

  final Lencana lencana;

  @override
  Widget build(BuildContext context) {
    final persen = (lencana.kemajuan * 100).round();
    final status = lencana.diraih ? 'Diraih' : (persen == 0 ? 'Belum diraih' : 'Kemajuan $persen%');
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Semantics(
        container: true,
        label: '${lencana.judul}. ${lencana.deskripsi} $status.',
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(lencana.diraih ? Icons.check_circle : _ikonLencana(lencana.kode), color: lencana.diraih ? Warna.benar : Warna.tinta),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lencana.judul, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(lencana.deskripsi, style: tema.bodySmall),
                    const SizedBox(height: 4),
                    if (!lencana.diraih) ...[
                      LinearProgressIndicator(value: lencana.kemajuan, minHeight: 6, borderRadius: BorderRadius.circular(3)),
                      const SizedBox(height: 2),
                    ],
                    Text(status, style: tema.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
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

/// Daftar yang awalnya dipotong sampai [batas] baris dengan tombol "Tampilkan semua".
class _DaftarTerbatas<T> extends StatefulWidget {
  const _DaftarTerbatas({required this.item, required this.batas, required this.bangun});

  final List<T> item;
  final int batas;
  final Widget Function(T item) bangun;

  @override
  State<_DaftarTerbatas<T>> createState() => _DaftarTerbatasState<T>();
}

class _DaftarTerbatasState<T> extends State<_DaftarTerbatas<T>> {
  bool _semua = false;

  @override
  Widget build(BuildContext context) {
    final tampil = _semua ? widget.item : widget.item.take(widget.batas).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final i in tampil) widget.bangun(i),
        if (!_semua && widget.item.length > widget.batas)
          TextButton(style: gayaTombolTeks, onPressed: () => setState(() => _semua = true), child: Text('Tampilkan semua (${widget.item.length})')),
      ],
    );
  }
}

/// (g) Riwayat poin dari absen sendiri dan koreksi poin.
class KartuRiwayat extends ConsumerWidget {
  const KartuRiwayat({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kunci = (programId: konteks.programId, uid: konteks.keanggotaan.uid);
    final absen = ref.watch(absenSayaProvider(kunci));
    final koreksi = ref.watch(koreksiSayaProvider(kunci));
    final tema = Theme.of(context).textTheme;
    return KartuBagian(
      judul: 'Riwayat poin',
      ikon: Icons.history,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tampilAsync(
            absen,
            pesanMemuat: 'Memuat riwayat',
            ulangi: () => ref.invalidate(absenSayaProvider(kunci)),
            data: (daftar) {
              if (daftar.isEmpty) return const TeksKosong(Icons.history_toggle_off, 'Belum ada kehadiran. Poin dari absen akan muncul di sini.');
              final urut = [...daftar]..sort((a, b) => (b.waktu?.millisecondsSinceEpoch ?? 0).compareTo(a.waktu?.millisecondsSinceEpoch ?? 0));
              return _DaftarTerbatas<Absen>(item: urut, batas: 10, bangun: (a) => _BarisAbsen(absen: a, program: program));
            },
          ),
          const Divider(height: 32),
          Text('Koreksi poin', style: tema.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          tampilAsync(
            koreksi,
            pesanMemuat: 'Memuat koreksi',
            ulangi: () => ref.invalidate(koreksiSayaProvider(kunci)),
            data: (daftar) {
              if (daftar.isEmpty) return const TeksKosong(Icons.rule, 'Tidak ada koreksi poin.');
              final urut = [...daftar]..sort((a, b) => (b.waktu?.millisecondsSinceEpoch ?? 0).compareTo(a.waktu?.millisecondsSinceEpoch ?? 0));
              return _DaftarTerbatas<Koreksi>(item: urut, batas: 5, bangun: (k) => _BarisKoreksi(koreksi: k));
            },
          ),
        ],
      ),
    );
  }
}

class _BarisAbsen extends StatelessWidget {
  const _BarisAbsen({required this.absen, required this.program});

  final Absen absen;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final rincian = absen.poinBonus > 0 ? '${absen.poinDasar} dasar + ${absen.poinBonus} bonus' : '${absen.poinDasar} dasar';
    final tempat = 'Fase ${absen.fase} · Kelas ${absen.kelasPertemuan.isEmpty ? absen.kelasAsal : absen.kelasPertemuan}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(program.namaMapel(absen.mapel), style: const TextStyle(fontWeight: FontWeight.w600)),
              if (absen.lintasKelas) const Label('lintas kelas'),
              if (absen.manual) const Label('dicatat fasilitator'),
            ],
          ),
          Text(tempat, style: tema.bodySmall),
          if (absen.waktu != null) Text(formatTanggalSingkat(absen.waktu!), style: tema.bodySmall),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('+${absen.poin}', style: tema.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: Warna.benar)),
              Text(rincian, style: tema.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarisKoreksi extends StatelessWidget {
  const _BarisKoreksi({required this.koreksi});

  final Koreksi koreksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final positif = koreksi.delta > 0;
    final teks = '${positif ? '+' : ''}${koreksi.delta}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(koreksi.alasan.isEmpty ? 'Koreksi poin' : koreksi.alasan),
                if (koreksi.waktu != null) Text(formatTanggalSingkat(koreksi.waktu!), style: tema.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Semantics(
            label: 'Koreksi ${positif ? 'tambah' : 'kurang'} ${koreksi.delta.abs()} poin',
            child: ExcludeSemantics(
              child: Text(teks, style: tema.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: positif ? Warna.benar : Warna.salah)),
            ),
          ),
        ],
      ),
    );
  }
}
