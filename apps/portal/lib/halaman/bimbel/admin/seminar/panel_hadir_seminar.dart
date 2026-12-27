import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_presensi.dart' show CaraHadir, StatusAbsen;
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../util/waktu.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart';
import '../pendaftar/saring.dart' show pesanPendaftarTerpotong, sekolahAtauKampus;
import 'hitungan_hadir_seminar.dart';

/// Hadir seminar boleh dicatat atau dihapus: program terbit atau selesai (kontrak `hadirSeminar`), dan datanya belum dihapus.
bool bolehUbahHadirSeminar(ProgramBimbel p) => (p.terbit || p.status == StatusProgram.selesai) && p.dataDihapus == null;

/// Statistik dan daftar hadir seminar, dipakai langkah Absen di editor dan layar QR seminar: "X dari Y peserta sudah hadir",
/// sisa yang belum hadir, rincian cara hadir, dan jumlah yang masih menunggu; lalu saringan **Belum hadir** dan **Sudah
/// hadir**, pencarian nama, dan tombol **Tandai hadir** atau **Hapus hadir** per baris.
///
/// Semua angka dan baris datang langsung dari aliran pendaftar aktif (paling banyak 3000), jadi berubah tanpa muat ulang.
/// Memuat nama dan sekolah pendaftar: jangan ditampilkan di proyektor. [kepala] tampil di atas statistik dan ikut tergulir
/// bersama daftar; barisnya dibangun malas, jadi panel ini adalah daerah gulir itu sendiri.
class PanelHadirSeminar extends ConsumerStatefulWidget {
  const PanelHadirSeminar({super.key, required this.program, this.kepala = const [], this.maks = 1000, this.padding});

  final ProgramBimbel program;
  final List<Widget> kepala;

  /// Lebar isi paling besar.
  final double maks;

  /// Jarak di sekeliling isi; bawaannya jarak tepi layar di kiri, kanan, dan atas, dan lega di bawah.
  final EdgeInsets? padding;

  @override
  ConsumerState<PanelHadirSeminar> createState() => _PanelHadirSeminarState();
}

class _PanelHadirSeminarState extends ConsumerState<PanelHadirSeminar> {
  final TextEditingController _cari = TextEditingController();
  SaringanHadir _saringan = SaringanHadir.belum;

  /// Uid yang sedang diproses (tandai atau hapus hadir).
  final Set<String> _sibuk = {};

  ProgramBimbel get _p => widget.program;

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  String _namaTampil(PendaftarProgram d) => d.nama.trim().isEmpty ? 'Tanpa nama' : d.nama.trim();

  Future<void> _tandai(PendaftarProgram d) async {
    final nama = _namaTampil(d);
    setState(() => _sibuk.add(d.uid));
    try {
      final status = await ref.read(fungsiBimbelProvider).hadirSeminar(_p.id, d.uid);
      if (!mounted) return;
      tampilkanPesan(context, status == StatusAbsen.berhasil ? '$nama dicatat hadir.' : '$nama sudah tercatat hadir.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk.remove(d.uid));
    }
  }

  Future<void> _hapus(PendaftarProgram d) async {
    final nama = _namaTampil(d);
    // Sekolah membedakan dua orang bernama sama. Sertifikat sengaja tidak ikut dicabut: pencabutannya tidak bisa dibatalkan,
    // sedangkan hadir bisa ditandai lagi.
    final sekolah = sekolahAtauKampus(d);
    final ya = await konfirmasi(
      context,
      judul: 'Hapus hadir $nama?',
      isi: '$nama${sekolah.isEmpty ? '' : ' ($sekolah)'} akan tercatat belum hadir di seminar ini. Kamu bisa menandainya hadir lagi nanti. '
          'Sertifikat yang sudah disiapkan untuknya tidak ikut dicabut. Cabut di langkah Sertifikat bila ia memang tidak hadir.',
      ya: 'Hapus hadir',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    setState(() => _sibuk.add(d.uid));
    try {
      final ada = await ref.read(fungsiBimbelProvider).hapusHadirSeminar(_p.id, d.uid);
      if (!mounted) return;
      tampilkanPesan(context, ada ? 'Hadir $nama dihapus.' : 'Hadir $nama sudah tidak ada.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk.remove(d.uid));
    }
  }

  EdgeInsets _padding(BuildContext context) {
    final tepi = Jarak.tepi(context);
    return widget.padding ?? EdgeInsets.fromLTRB(tepi, tepi, tepi, Jarak.s10);
  }

  /// Satu potong isi selebar kolom, dengan jarak kiri dan kanan panel.
  Widget _kolom(BuildContext context, Widget anak) {
    final pad = _padding(context);
    return Lebar(maks: widget.maks, padding: EdgeInsets.only(left: pad.left, right: pad.right), child: anak);
  }

  @override
  Widget build(BuildContext context) {
    final pendaftar = ref.watch(pendaftarProgramProvider(_p.id));
    final pad = _padding(context);
    final atas = <Widget>[SizedBox(height: pad.top), ...widget.kepala];
    Widget satuKotak(List<Widget> isi) => CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _kolom(context, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...isi, SizedBox(height: pad.bottom)])),
        ),
      ],
    );
    return pendaftar.when(
      skipLoadingOnReload: true,
      loading: () => satuKotak([...atas, const Padding(padding: EdgeInsets.symmetric(vertical: Jarak.s8), child: Memuat(pesan: 'Memuat pendaftar...'))]),
      error: (e, _) => satuKotak([
        ...atas,
        PesanGalat('Daftar hadir belum bisa dimuat. ${GalatBimbel.dari(e).pesan}', ulangi: () => ref.invalidate(pendaftarProgramProvider(_p.id))),
      ]),
      data: (semua) => _isi(context, atas, semua),
    );
  }

  Widget _isi(BuildContext context, List<Widget> atas, List<PendaftarProgram> semua) {
    final pad = _padding(context);
    final tema = Theme.of(context).textTheme;
    final h = hitungHadirSeminar(semua);
    final baris = saringHadirSeminar(semua, saringan: _saringan, cari: _cari.text);
    final bisaUbah = bolehUbahHadirSeminar(_p);
    final adaCari = _cari.text.trim().isNotEmpty;
    final kosong = baris.utama.isEmpty && baris.menunggu.isEmpty;

    final kepala = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...atas,
        if (semua.length >= Kontrak.kueriPendaftarAktif.limit) ...[
          Spanduk(
            key: const ValueKey('terpotong-hadir'),
            ikon: Icons.warning_amber_rounded,
            nada: Nada.peringatan,
            pesan: pesanPendaftarTerpotong,
          ),
          const SizedBox(height: Jarak.s3),
        ],
        StatistikHadirSeminar(hitungan: h),
        const SizedBox(height: Jarak.s4),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            for (final s in SaringanHadir.values)
              ChoiceChip(
                key: ValueKey('saring-hadir-${s.name}'),
                label: Text('${s.label} (${s == SaringanHadir.belum ? h.belum : h.hadir})'),
                selected: s == _saringan,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => setState(() => _saringan = s),
              ),
          ],
        ),
        const SizedBox(height: Jarak.s3),
        TextField(
          key: const ValueKey('cari-hadir'),
          controller: _cari,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Cari nama, sekolah, atau kampus'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Jarak.s3),
        if (!bisaUbah) ...[
          const Spanduk(ikon: Icons.lock_outline, pesan: 'Daftar hadir hanya bisa dibaca. Hadir bisa dicatat saat program terbit atau selesai.'),
          const SizedBox(height: Jarak.s3),
        ],
        if (kosong)
          _kosong(h, adaCari)
        else if (baris.utama.isEmpty && _saringan == SaringanHadir.belum)
          Padding(
            padding: const EdgeInsets.only(bottom: Jarak.s3),
            child: Text(adaCari ? 'Tidak ada peserta diterima yang cocok.' : 'Semua peserta yang diterima sudah hadir.', style: tema.bodyMedium),
          ),
      ],
    );

    // Baris dibangun malas: satu sliver untuk kepala, satu per baris, dan judul kecil sebelum pendaftar menunggu.
    final item = <Widget Function()>[
      for (final d in baris.utama) () => _baris(d, bisaUbah),
      if (baris.menunggu.isNotEmpty) ...[
        () => Padding(
          padding: const EdgeInsets.only(top: Jarak.s4, bottom: Jarak.s2),
          child: Semantics(header: true, child: Text('Masih menunggu keputusan (${baris.menunggu.length})', style: tema.titleSmall)),
        ),
        for (final d in baris.menunggu) () => _baris(d, bisaUbah),
      ],
    ];
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _kolom(context, kepala)),
        SliverList.builder(itemCount: item.length, itemBuilder: (context, i) => _kolom(context, item[i]())),
        SliverToBoxAdapter(child: SizedBox(height: pad.bottom)),
      ],
    );
  }

  Widget _kosong(HitunganHadirSeminar h, bool adaCari) {
    if (adaCari) return const Kosong(ikon: Icons.search_off, judul: 'Tidak ada yang cocok', pesan: 'Ubah kata kunci untuk melihat peserta lain.');
    if (_saringan == SaringanHadir.sudah) {
      return const Kosong(ikon: Icons.how_to_reg_outlined, judul: 'Belum ada yang hadir', pesan: 'Peserta yang absen muncul di sini secara langsung.');
    }
    if (h.diterima == 0) {
      return const Kosong(ikon: Icons.groups_outlined, judul: 'Belum ada peserta diterima', pesan: 'Pendaftar yang diterima di langkah Pendaftar muncul di sini.');
    }
    return const Kosong(ikon: Icons.task_alt, judul: 'Semua sudah hadir', pesan: 'Semua peserta yang diterima sudah tercatat hadir.');
  }

  Widget _baris(PendaftarProgram d, bool bisaUbah) => Padding(
    key: ValueKey('hadir-${d.uid}'),
    padding: const EdgeInsets.only(bottom: Jarak.s2),
    child: _BarisHadirSeminar(
      pendaftar: d,
      nama: _namaTampil(d),
      bisaUbah: bisaUbah,
      sibuk: _sibuk.contains(d.uid),
      padaTandai: () => _tandai(d),
      padaHapus: () => _hapus(d),
    ),
  );
}

/// Statistik hadir seminar: kalimat utama dan batang kemajuan, lalu label sisa, cara hadir, dan pendaftar menunggu.
class StatistikHadirSeminar extends StatelessWidget {
  const StatistikHadirSeminar({super.key, required this.hitungan});

  final HitunganHadirSeminar hitungan;

  @override
  Widget build(BuildContext context) {
    final h = hitungan;
    final tema = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(teksHadirDari(h), style: tema.titleLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ),
            const SizedBox(height: Jarak.s3),
            ClipRRect(
              borderRadius: Sudut.rPil,
              child: LinearProgressIndicator(
                value: h.diterima == 0 ? 0 : h.hadir / h.diterima,
                minHeight: 8,
                backgroundColor: Warna.tinta100,
                color: Nada.sukses.ikon,
                semanticsLabel: 'Kehadiran',
              ),
            ),
            const SizedBox(height: Jarak.s3),
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                Label('${h.belum} belum hadir', warna: Warna.tintaTua),
                for (final c in CaraHadir.values) Label('${c.label} ${h.lewat(c)}', nada: Nada.info),
                if (h.menunggu > 0) Label('${h.menunggu} menunggu keputusan', nada: Nada.peringatan),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu baris daftar hadir seminar. Belum hadir: nama, sekolah, dan **Tandai hadir**. Sudah hadir: nama, jam, cara, sekolah,
/// dan **Hapus hadir**. Menunggu keputusan: nama, sekolah, dan petunjuk untuk menerimanya dulu (tidak bisa ditandai).
class _BarisHadirSeminar extends StatelessWidget {
  const _BarisHadirSeminar({
    required this.pendaftar,
    required this.nama,
    required this.bisaUbah,
    required this.sibuk,
    required this.padaTandai,
    required this.padaHapus,
  });

  final PendaftarProgram pendaftar;
  final String nama;
  final bool bisaUbah;
  final bool sibuk;
  final VoidCallback padaTandai;
  final VoidCallback padaHapus;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final d = pendaftar;
    final menunggu = d.status == StatusPendaftar.menunggu;
    final hadir = sudahHadir(d) ? d.hadir : null;
    final sekolah = sekolahAtauKampus(d);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(nama, style: tema.titleSmall),
        const SizedBox(height: Jarak.s1),
        Wrap(
          spacing: Jarak.s3,
          runSpacing: Jarak.s1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (hadir != null) ...[
              _Keterangan(ikon: Icons.schedule, teks: 'Hadir ${formatTanggalSingkat(hadir.waktu)}'),
              Label(hadir.cara.label, nada: hadir.cara == CaraHadir.manual ? Nada.info : Nada.sukses),
            ],
            if (sekolah.isNotEmpty) _Keterangan(ikon: Icons.school_outlined, teks: sekolah),
            if (menunggu) const Label('Menunggu', nada: Nada.peringatan),
          ],
        ),
        if (menunggu) ...[
          const SizedBox(height: Jarak.s1),
          Text('Terima dulu di langkah Pendaftar', style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
        ],
      ],
    );
    Widget? aksi;
    if (bisaUbah && !menunggu) {
      aksi = sibuk
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
          : hadir == null
          ? OutlinedButton.icon(onPressed: padaTandai, icon: const Icon(Icons.how_to_reg_outlined), label: Text('Tandai hadir', semanticsLabel: 'Tandai hadir $nama'))
          : TextButton.icon(
              onPressed: padaHapus,
              icon: const Icon(Icons.delete_outline),
              label: Text('Hapus hadir', semanticsLabel: 'Hapus hadir $nama'),
              style: TextButton.styleFrom(foregroundColor: Warna.salah, minimumSize: const Size(48, 48)),
            );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s3, Jarak.s3),
        // Cukup lebar: nama di kiri dan tombol di kanan. Sempit atau huruf besar: tombol turun ke bawah nama.
        child: LayoutBuilder(
          builder: (context, box) {
            if (aksi == null) return SizedBox(width: double.infinity, child: info);
            if (box.maxWidth >= MediaQuery.textScalerOf(context).scale(420)) {
              return Row(children: [Expanded(child: info), const SizedBox(width: Jarak.s3), aksi]);
            }
            return SizedBox(
              width: double.infinity,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [info, const SizedBox(height: Jarak.s2), aksi]),
            );
          },
        ),
      ),
    );
  }
}

/// Satu keterangan kecil berikon dalam baris redup.
class _Keterangan extends StatelessWidget {
  const _Keterangan({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(child: Icon(ikon, size: 14, color: Warna.teksRedup)),
      const SizedBox(width: Jarak.s1),
      Flexible(child: Text(teks, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}
