import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart' show pertemuanProgramProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/lencana.dart';
import '../../../util/bimbel/peringkat.dart';
import '../../../util/bimbel/validasi.dart' show namaTampil;
import '../../../util/waktu.dart';
import '../../kartu_bagian.dart';
import '../../umum.dart';
import 'komponen_umum.dart';
import 'provider_bersama.dart';

/// Paling banyak baris yang tampil sebelum "Tampilkan semua"; baris "kamu" di luar batas ini dipin di atas.
const int barisPapanAwal = 50;

/// Nama untuk papan: bentuk menurut `program.tampilNama`, atau "(tanpa nama)".
String namaPapan(ProgramBimbel program, String nama) => labelNama(namaTampil(nama, program.tampilNama.nilai));

/// Skor menjadi baris peringkat (poin mentah supaya urutan dan seri sama dengan server).
List<BarisSkor> barisSkorDari(ProgramBimbel program, List<Skor> data) => [
  for (final s in data) (uid: s.uid, nama: namaPapan(program, s.nama), poin: s.poin, hadir: s.hadir),
];

/// Satu baris papan: peringkat, nama, kelas, poin, dan jumlah hadir. Baris "kamu" disorot dan diberi penanda teks.
class BarisPapan extends StatelessWidget {
  const BarisPapan({super.key, required this.tampilPeringkat, required this.nama, required this.kelas, required this.poin, required this.hadir, this.saya = false});

  /// "1", "12", "300+", atau "-".
  final String tampilPeringkat;
  final String nama;
  final String? kelas;
  final int poin;
  final int hadir;
  final bool saya;

  /// Tiga besar mendapat lencana angka berwarna (stabilo untuk peringkat 1, tinta muda untuk 2 dan 3). Peringkatnya tetap
  /// terbaca dari angkanya; warna hanya penegas.
  Color? get _latarPodium => switch (tampilPeringkat) {
    '1' => Warna.stabilo,
    '2' || '3' => Warna.tinta100,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final rincian = [if (kelas != null) 'Kelas ${labelKelas(kelas!)}', '$hadir hadir'].join(' · ');
    final podium = _latarPodium;
    final angka = Text(
      tampilPeringkat,
      textAlign: TextAlign.center,
      maxLines: 1,
      softWrap: false,
      style: tema.angka.copyWith(fontSize: tema.titleMedium?.fontSize, color: Warna.tinta900),
    );
    return Semantics(
      container: true,
      label: '${saya ? 'Kamu, ' : ''}peringkat $tampilPeringkat, $nama, ${poin < 0 ? 0 : poin} poin, $rincian',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: sasaranSentuh),
        padding: const EdgeInsets.symmetric(horizontal: Jarak.s3, vertical: 10),
        decoration: BoxDecoration(
          color: saya ? Warna.tinta50 : Colors.white,
          borderRadius: Sudut.rSedang,
          border: Border.all(color: saya ? Warna.tinta600 : Warna.tinta100, width: saya ? 2 : 1),
        ),
        child: Row(
          children: [
            // Lebar minimal 48 dp yang ikut melebar bersama teks: kotak lebar tetap membuat "300+" pecah per karakter pada skala teks
            // besar. Lencana tiga besar ada DI DALAM kotak ini (tanpa batas ukuran sendiri) supaya lebar minimalnya tetap berlaku.
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48),
              child: podium == null
                  ? angka
                  : Center(
                      widthFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: podium, borderRadius: Sudut.rPil),
                        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3), child: angka),
                      ),
                    ),
            ),
            const SizedBox(width: Jarak.s2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: Jarak.s2,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(nama, style: tema.titleSmall),
                      if (saya) const Label('Kamu', nada: Nada.info),
                    ],
                  ),
                  Text(rincian, style: tema.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: Jarak.s2),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(formatAngka(poin < 0 ? 0 : poin), style: tema.angka.copyWith(fontSize: tema.titleMedium?.fontSize)),
                Text('poin', style: tema.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Papan peringkat satu daftar skor (Semua atau satu kelas). [uidSaya] null berarti tanpa baris "kamu" (tentor, fasilitator,
/// admin). Menampilkan [barisPapanAwal] teratas; "Tampilkan semua" membuka sampai 300 baris. Baris "kamu" yang di luar
/// yang tampil dipin di atas daftar; peringkat di luar 300 tampil "300+".
class PapanPeringkat extends StatelessWidget {
  const PapanPeringkat({super.key, required this.program, required this.data, required this.uidSaya, required this.semuaTampil, required this.padaToggle});

  final ProgramBimbel program;
  final List<Skor> data;
  final String? uidSaya;
  final bool semuaTampil;
  final VoidCallback padaToggle;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return const Kosong(
        ikon: Icons.leaderboard_outlined,
        judul: 'Belum ada peringkat',
        pesan: 'Peringkat muncul setelah ada peserta yang hadir di pertemuan.',
      );
    }
    final skorPerUid = {for (final s in data) s.uid: s};
    final baris = barisSkorDari(program, data);
    final urut = hitungPeringkat(baris);
    final tampilkan = semuaTampil ? urut : urut.take(barisPapanAwal).toList();
    final saya = uidSaya;

    Widget? disematkan;
    if (saya != null) {
      final posisi = posisiSaya(baris, saya);
      final indeks = urut.indexWhere((b) => b.uid == saya);
      if (indeks < 0) {
        // Belum punya skor, atau di luar 300 teratas.
        final s = skorPerUid[saya];
        disematkan = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BarisPapan(tampilPeringkat: posisi.tampil, nama: 'Kamu', kelas: s?.kelas, poin: s?.poin ?? 0, hadir: s?.hadir ?? 0, saya: true),
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s1, left: Jarak.s1),
              child: Text(
                posisi.tampil == '-'
                    ? 'Kamu belum punya poin. Hadir di pertemuan untuk masuk peringkat.'
                    : 'Peringkatmu di luar ${posisi.total} teratas yang ditampilkan.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        );
      } else if (indeks >= tampilkan.length) {
        final b = urut[indeks];
        final s = skorPerUid[saya];
        disematkan = BarisPapan(tampilPeringkat: posisi.tampil, nama: b.nama, kelas: s?.kelas, poin: b.poin, hadir: b.hadir, saya: true);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (disematkan != null) ...[
          Semantics(header: true, child: Text('Posisimu', style: Theme.of(context).textTheme.titleSmall)),
          const SizedBox(height: 6),
          disematkan,
          const SizedBox(height: Jarak.s4),
        ],
        for (final b in tampilkan) ...[
          BarisPapan(
            tampilPeringkat: '${b.peringkat}',
            nama: b.nama,
            kelas: skorPerUid[b.uid]?.kelas,
            poin: b.poin,
            hadir: b.hadir,
            saya: saya != null && b.uid == saya,
          ),
          const SizedBox(height: 6),
        ],
        if (urut.length > barisPapanAwal)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
              onPressed: padaToggle,
              icon: Icon(semuaTampil ? Icons.expand_less : Icons.expand_more),
              label: Text(semuaTampil ? 'Tampilkan $barisPapanAwal teratas saja' : 'Tampilkan semua (${urut.length})'),
            ),
          ),
        if (data.length >= batasPeringkat)
          Padding(
            padding: const EdgeInsets.only(top: Jarak.s1),
            child: Text('Peringkat menampilkan 300 teratas.', style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }
}

/// Klasemen kelas dari skor semua peserta: jumlah peserta, total poin, dan rata-rata per kelas program.
class KartuKlasemen extends StatelessWidget {
  const KartuKlasemen({super.key, required this.program, required this.data, required this.kelasSaya});

  final ProgramBimbel program;
  final List<Skor> data;

  /// Kelas peserta ini (disorot), atau null.
  final String? kelasSaya;

  @override
  Widget build(BuildContext context) {
    final hitung = klasemenKelas([
      for (final s in data) (uid: s.uid, nama: s.nama, kelas: s.kelas ?? '', poin: s.poinTampil, hadir: s.hadir),
    ]);
    final peta = {for (final k in hitung) k.kelas: k};
    final kelas = [
      for (final k in program.kelas) (kelas: k, jumlah: peta[k]?.jumlah ?? 0, total: peta[k]?.totalPoin ?? 0),
    ];
    final tertinggi = kelas.fold<int>(0, (m, k) => k.total > m ? k.total : m);
    final pemimpin = tertinggi > 0 && kelas.where((k) => k.total == tertinggi).length == 1 ? kelas.firstWhere((k) => k.total == tertinggi).kelas : null;
    return KartuBagian(
      judul: 'Klasemen kelas',
      ikon: Icons.emoji_events_outlined,
      keterangan: 'Kelas mana yang paling rajin? Poin semua peserta dijumlahkan.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BarisFilter(
            anak: [
              for (final k in kelas)
                _KartuKelas(
                  kelas: k.kelas,
                  jumlah: k.jumlah,
                  total: k.total,
                  memimpin: k.kelas == pemimpin,
                  milikku: k.kelas == kelasSaya,
                ),
            ],
          ),
          if (data.length >= batasPeringkat)
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s2),
              child: Text('Dihitung dari 300 skor teratas.', style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}

class _KartuKelas extends StatelessWidget {
  const _KartuKelas({required this.kelas, required this.jumlah, required this.total, required this.memimpin, required this.milikku});

  final String kelas;
  final int jumlah;
  final int total;
  final bool memimpin;
  final bool milikku;

  @override
  Widget build(BuildContext context) {
    final rata = jumlah == 0 ? 0 : total / jumlah;
    final tema = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(Jarak.s3),
      decoration: BoxDecoration(
        color: milikku ? Warna.tinta50 : Colors.white,
        borderRadius: Sudut.rSedang,
        border: Border.all(color: milikku ? Warna.tinta600 : Warna.tinta100, width: milikku ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Kelas $kelas', style: tema.titleMedium),
              if (memimpin) const Label('Memimpin', nada: Nada.sukses),
              if (milikku) const Label('Kelasmu', nada: Nada.info),
            ],
          ),
          const SizedBox(height: Jarak.s2),
          Text('${formatAngka(total)} poin', style: tema.angka),
          // Yang dihitung hanya peserta yang ada di papan: peserta yang belum punya catatan poin tidak ada di sini.
          Text('$jumlah peserta di papan peringkat', style: tema.bodySmall),
          Text('Rata-rata ${formatAngka(rata, desimal: 1)} poin per peserta di papan', style: tema.bodySmall),
        ],
      ),
    );
  }
}

/// Ikon lencana menurut kode.
IconData ikonLencana(String kode) => switch (kode) {
  KodeLencana.hadirPerdana => Icons.flag_outlined,
  KodeLencana.lengkapMapel => Icons.menu_book_outlined,
  KodeLencana.faseSatuPenuh => Icons.event_available_outlined,
  KodeLencana.penjelajah => Icons.explore_outlined,
  KodeLencana.lintasKelas => Icons.swap_horiz,
  KodeLencana.dapatBonus => Icons.card_giftcard_outlined,
  KodeLencana.abstrakDiterima => Icons.edit_note,
  _ => Icons.military_tech_outlined,
};

/// Lencana milik peserta, dihitung dari absen sendiri, pertemuan kelas, dan abstrak yang diterima. Hanya untuk peserta
/// berkelas; selain itu tidak menampilkan apa-apa.
class PanelLencana extends ConsumerWidget {
  const PanelLencana({super.key, required this.tampil});

  final TampilProgram tampil;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kelas = tampil.kelas;
    if (!tampil.peserta || kelas == null) return const SizedBox.shrink();
    final kunci = (pid: tampil.programId, uid: tampil.uid);
    final absen = ref.watch(absenSayaProvider(kunci));
    final abstrak = ref.watch(abstrakSayaProvider(kunci));
    final pertemuan = ref.watch(pertemuanProgramProvider(tampil.programId));

    Widget isi;
    final galat = absen.error ?? abstrak.error ?? pertemuan.error;
    if (galat != null) {
      isi = PesanGalat(
        GalatBimbel.dari(galat).pesan,
        ulangi: () {
          ref.invalidate(absenSayaProvider(kunci));
          ref.invalidate(abstrakSayaProvider(kunci));
          ref.invalidate(pertemuanProgramProvider(tampil.programId));
        },
      );
    } else if (!absen.hasValue || !abstrak.hasValue || !pertemuan.hasValue) {
      isi = const Padding(padding: EdgeInsets.all(Jarak.s4), child: Memuat(pesan: 'Memuat lencana'));
    } else {
      final daftar = hitungLencana(
        [for (final a in absen.requireValue) (pertemuanId: a.pertemuanId, mapel: a.mapel, fase: a.fase, lintas: a.lintasKelas, bonus: a.poinBonus)],
        pertemuan: [for (final p in pertemuan.requireValue) (id: p.id, mapel: p.mapel, fase: p.fase, kelas: p.kelas)],
        kelasSaya: kelas,
        abstrakDiterima: abstrak.requireValue.where((a) => a.status == StatusAbstrak.diterima).length,
      );
      isi = KisiLencana(daftar: daftar);
    }
    return KartuBagian(judul: 'Lencanamu', ikon: Icons.military_tech_outlined, child: isi);
  }
}

/// Kisi lencana dengan kemajuan. Yang sudah diraih diberi tanda centang dan teks "Diraih"; yang belum menampilkan persen.
class KisiLencana extends StatelessWidget {
  const KisiLencana({super.key, required this.daftar});

  final List<Lencana> daftar;

  @override
  Widget build(BuildContext context) => BarisFilter(
    anak: [for (final l in daftar) _KartuLencana(lencana: l)],
  );
}

class _KartuLencana extends StatelessWidget {
  const _KartuLencana({required this.lencana});

  final Lencana lencana;

  @override
  Widget build(BuildContext context) {
    final persen = (lencana.kemajuan * 100).round();
    final diraih = lencana.diraih;
    final status = diraih ? 'Diraih' : 'Belum diraih, $persen persen';
    final tema = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: '${lencana.judul}. ${lencana.deskripsi} $status',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(Jarak.s3),
        decoration: BoxDecoration(
          color: diraih ? Nada.sukses.latar : Colors.white,
          borderRadius: Sudut.rSedang,
          border: Border.all(color: diraih ? Nada.sukses.garis : Warna.tinta100),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: diraih ? Warna.benar : Warna.tinta50, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Icon(diraih ? Icons.check : ikonLencana(lencana.kode), size: 18, color: diraih ? Colors.white : Warna.tinta600),
                ),
                const SizedBox(width: Jarak.s2),
                Expanded(child: Text(lencana.judul, style: tema.titleSmall)),
              ],
            ),
            const SizedBox(height: Jarak.s2),
            Text(lencana.deskripsi, style: tema.bodySmall),
            const SizedBox(height: Jarak.s2),
            LinearProgressIndicator(
              value: lencana.kemajuan,
              minHeight: 6,
              borderRadius: Sudut.rPil,
              color: diraih ? Warna.benar : Warna.tinta600,
              backgroundColor: diraih ? Nada.sukses.garis : Warna.tinta100,
            ),
            const SizedBox(height: Jarak.s1),
            Text(
              diraih ? 'Diraih' : '$persen%',
              style: tema.labelMedium?.copyWith(color: diraih ? Nada.sukses.teks : Warna.teksRedup, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

/// Penjelasan singkat cara poin dihitung, dari `program.poin`.
class PenjelasanPoin extends StatelessWidget {
  const PenjelasanPoin({super.key, required this.program});

  final ProgramBimbel program;

  @override
  Widget build(BuildContext context) {
    final p = program.poin;
    final butir = [
      'Hadir di pertemuan: +${p.hadir} poin.',
      p.lintasKelas > 0
          ? 'Hadir di kelas lain: tambahan +${p.lintasKelas} poin, jadi total +${p.hadir + p.lintasKelas}.'
          : 'Hadir di kelas lain tetap dapat poin hadir yang sama.',
      'Bonus dari fasilitator: sampai +${p.bonusMaks} poin per pertemuan.',
      'Abstrak yang diterima: +${p.abstrak} poin (kirim paling lambat ${p.abstrakHari} hari setelah pertemuan).',
      'Hadiah dari panitia, misalnya untuk nilai tryout tertinggi: poinnya tercatat di riwayat poin dengan nama hadiahnya.',
      'Panitia bisa mengoreksi poin bila ada yang keliru.',
      'Poin yang sama berbagi peringkat yang sama (1, 2, 2, 4). Di antara yang seri, yang lebih sering hadir tampil lebih dulu.',
    ];
    return KartuBagian(
      judul: 'Cara poin dihitung',
      ikon: Icons.info_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final b in butir)
            Padding(
              padding: const EdgeInsets.only(bottom: Jarak.s1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• ', style: TextStyle(color: Warna.tinta600, fontWeight: FontWeight.w700)),
                  Expanded(child: Text(b)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
