import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show StatusPendaftar;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show GalatSebaris;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/konten.dart';
import '../../../widget/umum.dart';
import 'form/baris_peran.dart';
import 'form/kartu_status.dart';
import 'form/penyedia_daftar.dart';

/// Halaman satu program (rute /program/:id), bimbel atau seminar: deskripsi, struktur, kartu peran dengan info dan
/// jendela pendaftaran, panduan peran, status pendaftaran sendiri, dan tombol daftar atau ubah data.
class HalamanProgram extends ConsumerStatefulWidget {
  const HalamanProgram({super.key, required this.programId});

  final String programId;

  @override
  ConsumerState<HalamanProgram> createState() => _HalamanProgramState();
}

class _HalamanProgramState extends ConsumerState<HalamanProgram> {
  bool _membatalkan = false;

  void _kembali() => context.canPop() ? context.pop() : context.go(Rute.daftar);

  Future<void> _batal() async {
    final ya = await konfirmasi(
      context,
      judul: 'Batalkan pendaftaran?',
      isi: 'Pendaftaranmu di program ini akan dihapus. Kamu bisa mendaftar lagi selama pendaftaran masih dibuka.',
      ya: 'Batalkan',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    setState(() => _membatalkan = true);
    try {
      await ref.read(fungsiBimbelProvider).batalDaftarProgram(widget.programId);
      if (mounted) tampilkanPesan(context, 'Pendaftaran dibatalkan.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _membatalkan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programBimbelProvider(widget.programId));
    // Jam menit, bukan detik: yang butuh jam di sini hanya jendela pendaftaran dan program berakhir. Detak per detik
    // membangun ulang seluruh halaman tiap detik (termasuk markdown deskripsi) di ponsel ratusan calon peserta sekaligus.
    final sekarang = ref.watch(sekarangMenitProvider);
    final appBar = AppBar(
      leading: BackButton(onPressed: _kembali),
      title: const Text('Program'),
      actions: const [MenuAkun()],
    );
    Widget tidakAda() => Scaffold(
      appBar: appBar,
      body: ListView(
        children: [
          Lebar(
            maks: 640,
            child: Kosong(
              ikon: Icons.search_off,
              judul: 'Program tidak ditemukan',
              pesan: 'Program ini tidak ada atau belum dibuka.',
              aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program lain')),
            ),
          ),
        ],
      ),
    );

    return program.when(
      loading: () => Scaffold(appBar: appBar, body: const Memuat(pesan: 'Memuat program')),
      error: (e, _) => programTakTerbaca(e)
          ? tidakAda()
          : Scaffold(
              appBar: appBar,
              body: PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(widget.programId))),
            ),
      data: (p) {
        if (p == null) return tidakAda();
        final sayaAsync = ref.watch(pendaftarSayaProvider(p.id));
        final saya = sayaAsync.value;
        return Scaffold(
          appBar: appBar,
          body: ListView(
            children: [
              Lebar(
                maks: 760,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ..._kepala(context, p),
                    // Status pendaftaran yang gagal dimuat bukan "belum mendaftar": diberi tahu dengan "Coba lagi".
                    if (sayaAsync.hasError) ...[
                      const SizedBox(height: 16),
                      GalatSebaris('Status pendaftaranmu belum bisa dimuat.', ulangi: () => ref.invalidate(pendaftarSayaProvider(p.id))),
                    ],
                    if (saya != null) ...[const SizedBox(height: 16), _statusSaya(context, p, saya, sekarang)],
                    const SizedBox(height: 16),
                    if (p.bimbel) ..._isiBimbel(context, p, saya, sekarang) else ..._isiSeminar(context, p, saya, sekarang),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _kepala(BuildContext context, ProgramBimbel p) {
    final tema = Theme.of(context);
    return [
      Align(alignment: Alignment.centerLeft, child: Label(p.jenis.label)),
      const SizedBox(height: 8),
      Text(p.judul, style: tema.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      if (p.deskripsi.trim().isNotEmpty) ...[const SizedBox(height: 12), Konten(p.deskripsi)],
    ];
  }

  Widget _statusSaya(BuildContext context, ProgramBimbel p, PendaftarProgram saya, DateTime sekarang) {
    final aktif = p.terbit && p.aktif(sekarang);
    final dibuka = aktif && keadaanPeran(p, saya.peran, sekarang) == KeadaanPeran.dibuka;
    final bisaUbah = dibuka && saya.status != StatusPendaftar.ditolak;
    final aturan = p.aturan(saya.peran);
    // Menunggu boleh dibatalkan kapan saja; peserta yang langsung diterima (seleksi otomatis) hanya selama pendaftaran dibuka.
    final bisaBatal = aktif && (saya.status == StatusPendaftar.menunggu || (saya.status == StatusPendaftar.diterima && !aturan.seleksiManual && dibuka));
    final anggota = p.bimbel && saya.status != StatusPendaftar.ditolak;
    return KartuStatusDaftar(
      saya: saya,
      jenis: p.jenis,
      aksi: (anggota || bisaUbah || bisaBatal)
          ? Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (anggota) FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Buka beranda')),
                if (bisaUbah)
                  OutlinedButton.icon(
                    onPressed: () => context.push(Rute.formDaftar(p.id, saya.peran)),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Ubah data'),
                  ),
                if (bisaBatal)
                  TextButton(
                    onPressed: _membatalkan ? null : _batal,
                    style: TextButton.styleFrom(foregroundColor: Warna.salah),
                    child: const Text('Batalkan pendaftaran'),
                  ),
              ],
            )
          : null,
    );
  }

  // ---------------------------------------------------------------------------------------------
  // Bimbel

  List<Widget> _isiBimbel(BuildContext context, ProgramBimbel p, PendaftarProgram? saya, DateTime sekarang) {
    final tema = Theme.of(context);
    final aktif = p.terbit && p.aktif(sekarang);
    return [
      _Bagian(judul: 'Struktur program', anak: _Struktur(program: p)),
      const SizedBox(height: 20),
      Text('Peran dan pendaftaran', style: tema.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(
        aktif
            ? 'Pilih satu peran. Satu akun hanya bisa terdaftar di satu program yang sedang berjalan.'
            : 'Program ini sudah tidak membuka pendaftaran.',
      ),
      const SizedBox(height: 12),
      for (final peran in PeranProgram.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _KartuPeran(
            program: p,
            peran: peran,
            sekarang: sekarang,
            saya: saya,
            aktif: aktif,
            padaDaftar: () => context.push(Rute.formDaftar(p.id, peran)),
          ),
        ),
    ];
  }

  // ---------------------------------------------------------------------------------------------
  // Seminar

  List<Widget> _isiSeminar(BuildContext context, ProgramBimbel p, PendaftarProgram? saya, DateTime sekarang) {
    final aktif = p.terbit && p.aktif(sekarang);
    final aturan = p.aturan(PeranProgram.peserta);
    final kuota = teksKuota(p, PeranProgram.peserta);
    final keadaan = keadaanPeran(p, PeranProgram.peserta, sekarang);
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (p.waktuAcara.isNotEmpty) _Baris(Icons.event, p.waktuAcara),
              if (p.tempat.isNotEmpty) _Baris(Icons.place_outlined, p.tempat),
              if (aturan.periodeDiatur)
                _Baris(Icons.how_to_reg, 'Pendaftaran ${formatTanggalSingkat(aturan.buka!)} sampai ${formatTanggalSingkat(aturan.tutup!)}'),
              if (kuota.isNotEmpty) _Baris(Icons.groups_outlined, kuota),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(PeranProgram.peserta.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              if (aturan.info.trim().isNotEmpty) ...[const SizedBox(height: 8), Konten(aturan.info)],
              const SizedBox(height: 8),
              Text(aktif ? teksKeadaanPeran(p, PeranProgram.peserta, sekarang) : 'Pendaftaran sudah ditutup.'),
              if (saya == null && aktif && keadaan == KeadaanPeran.dibuka) ...[
                const SizedBox(height: 12),
                FilledButton(onPressed: () => context.push(Rute.formDaftar(p.id, PeranProgram.peserta)), child: const Text('Daftar seminar')),
              ],
            ],
          ),
        ),
      ),
    ];
  }
}

class _Bagian extends StatelessWidget {
  const _Bagian({required this.judul, required this.anak});

  final String judul;
  final Widget anak;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(judul, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          anak,
        ],
      ),
    ),
  );
}

class _Struktur extends StatelessWidget {
  const _Struktur({required this.program});

  final ProgramBimbel program;

  @override
  Widget build(BuildContext context) {
    final p = program;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ringkasanStruktur(p).isNotEmpty) Text(ringkasanStruktur(p)),
        if (p.kelas.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('Kelas', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 4, children: [for (final k in p.kelas) Chip(label: Text('Kelas $k'), visualDensity: VisualDensity.compact)]),
        ],
        if (p.mapel.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('Mapel', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 4, children: [for (final m in p.mapel) Chip(label: Text(m.nama), visualDensity: VisualDensity.compact)]),
        ],
        if (p.fase.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('Fase', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (final f in p.fase)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                f.awal != null && f.akhir != null
                    ? '${f.nama.isEmpty ? 'Fase ${f.no}' : f.nama}: ${formatTanggal(f.awal!)} sampai ${formatTanggal(f.akhir!)}'
                    : (f.nama.isEmpty ? 'Fase ${f.no}' : f.nama),
              ),
            ),
        ],
        if (p.kelas.isEmpty && p.mapel.isEmpty && p.fase.isEmpty) const Text('Struktur program belum diumumkan.'),
      ],
    );
  }
}

class _KartuPeran extends StatelessWidget {
  const _KartuPeran({required this.program, required this.peran, required this.sekarang, required this.saya, required this.aktif, required this.padaDaftar});

  final ProgramBimbel program;
  final PeranProgram peran;
  final DateTime sekarang;
  final PendaftarProgram? saya;
  final bool aktif;
  final VoidCallback padaDaftar;

  @override
  Widget build(BuildContext context) {
    final aturan = program.aturan(peran);
    final panduan = program.panduan(peran);
    final dibuka = aktif && keadaanPeran(program, peran, sekarang) == KeadaanPeran.dibuka;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExcludeSemantics(child: Icon(ikonPeran(peran), color: Warna.tinta)),
                const SizedBox(width: 10),
                Expanded(child: Text(peran.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
              ],
            ),
            if (aturan.info.trim().isNotEmpty) ...[const SizedBox(height: 8), Konten(aturan.info)],
            const SizedBox(height: 8),
            if (aktif) Text(teksKeadaanPeran(program, peran, sekarang), style: const TextStyle(fontWeight: FontWeight.w600)) else const Text('Pendaftaran sudah ditutup.'),
            if (teksKuota(program, peran).isNotEmpty && aktif) Text(teksKuota(program, peran)),
            if (panduan.trim().isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                title: Text('Panduan ${peran.label.toLowerCase()}', style: const TextStyle(fontWeight: FontWeight.w700)),
                children: [Align(alignment: Alignment.centerLeft, child: Konten(panduan))],
              ),
            if (dibuka && saya == null) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: padaDaftar, child: Text('Daftar sebagai ${peran.label}'))),
            ],
            if (dibuka && saya != null && saya!.peran == peran && saya!.status != StatusPendaftar.ditolak) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: padaDaftar, child: const Text('Ubah data'))),
            ],
          ],
        ),
      ),
    );
  }
}

class _Baris extends StatelessWidget {
  const _Baris(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(ikon, size: 18, color: Warna.tinta)),
        const SizedBox(width: 8),
        Expanded(child: Text(teks)),
      ],
    ),
  );
}
