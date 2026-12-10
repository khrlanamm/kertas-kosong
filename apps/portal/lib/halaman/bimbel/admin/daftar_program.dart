import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show JenisProgram;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/saring.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/saringan.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'widget_program.dart';

/// Daftar semua program (rute /admin/program): cari, saring menurut status dan jenis, buka, salin, dan buat program baru.
class HalamanDaftarProgram extends ConsumerStatefulWidget {
  const HalamanDaftarProgram({super.key});

  @override
  ConsumerState<HalamanDaftarProgram> createState() => _HalamanDaftarProgramState();
}

class _HalamanDaftarProgramState extends ConsumerState<HalamanDaftarProgram> {
  final _cari = TextEditingController();

  /// Status terpilih; null = semua.
  StatusProgram? _status;

  /// Jenis terpilih; null = semua jenis.
  JenisProgram? _jenis;

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _baru() async {
    final id = await showDialog<String>(context: context, builder: (_) => const _DialogProgramBaru());
    if (id != null && id.isNotEmpty && mounted) context.go('/admin/program/$id');
  }

  void _reset() => setState(() {
    _cari.clear();
    _status = null;
    _jenis = null;
  });

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programAdminProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Program'), actions: const [MenuAkun()]),
      floatingActionButton: FloatingActionButton.extended(onPressed: _baru, icon: const Icon(Icons.add), label: const Text('Program baru')),
      body: program.when(
        loading: () => const Memuat(pesan: 'Memuat program'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programAdminProvider)),
        data: _isi,
      ),
    );
  }

  Widget _isi(List<ProgramBimbel> daftar) {
    final tepi = Jarak.tepi(context);
    if (daftar.isEmpty) {
      return ListView(
        children: [
          Lebar(
            child: Kosong(
              ikon: Icons.app_registration,
              judul: 'Belum ada program',
              pesan: 'Buat program bimbel atau seminar untuk membuka pendaftaran di portal.',
              aksi: FilledButton(onPressed: _baru, child: const Text('Program baru')),
            ),
          ),
        ],
      );
    }
    final nol = DateTime.fromMillisecondsSinceEpoch(0);
    final urut = [...daftar]..sort((a, b) => (b.dibuat ?? nol).compareTo(a.dibuat ?? nol));
    final cocok = [
      for (final p in urut)
        if (cocokCari([p.judul, p.tempat, p.waktuAcara], _cari.text)) p,
    ];
    // Hitungan berfaset: chip status dihitung di dalam jenis terpilih, chip jenis di dalam status terpilih.
    final dalamJenis = [
      for (final p in cocok)
        if (_jenis == null || p.jenis == _jenis) p,
    ];
    final dalamStatus = [
      for (final p in cocok)
        if (_status == null || p.status == _status) p,
    ];
    final hasil = [
      for (final p in dalamJenis)
        if (_status == null || p.status == _status) p,
    ];
    final adaDihapus = daftar.any((p) => p.status == StatusProgram.dihapus) || _status == StatusProgram.dihapus;
    final penuh = daftar.length >= Kontrak.kueriProgramAdmin.limit;

    final kepala = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (penuh) ...[
          Spanduk(
            key: const ValueKey('program-penuh'),
            nada: Nada.peringatan,
            ikon: Icons.warning_amber_rounded,
            pesan: 'Daftar sudah mencapai ${Kontrak.kueriProgramAdmin.limit} program; program di atas batas ini tidak dimuat dan tidak ikut dicari.',
          ),
          const SizedBox(height: Jarak.s4),
        ],
        KolomCari(
          key: const ValueKey('cari-program'),
          controller: _cari,
          label: 'Cari judul, tempat, atau waktu acara',
          padaUbah: () => setState(() {}),
        ),
        const SizedBox(height: Jarak.s3),
        ChipSaring<StatusProgram?>(
          awalanKunci: 'saring-program',
          terpilih: _status,
          padaPilih: (v) => setState(() => _status = v),
          pilihan: [
            PilihanSaring(null, 'Semua', jumlah: dalamJenis.length, kunci: 'semua'),
            for (final s in StatusProgram.values)
              if (s != StatusProgram.dihapus || adaDihapus)
                PilihanSaring(s, s.label, jumlah: dalamJenis.where((p) => p.status == s).length, kunci: s.nilai),
          ],
        ),
        const SizedBox(height: Jarak.s2),
        ChipSaring<JenisProgram?>(
          awalanKunci: 'saring-program',
          terpilih: _jenis,
          padaPilih: (v) => setState(() => _jenis = v),
          pilihan: [
            PilihanSaring(null, 'Semua jenis', jumlah: dalamStatus.length, kunci: 'jenis-semua'),
            for (final j in [JenisProgram.bimbel, JenisProgram.seminar])
              PilihanSaring(j, j.label, jumlah: dalamStatus.where((p) => p.jenis == j).length, kunci: j.name),
          ],
        ),
        const SizedBox(height: Jarak.s2),
        RingkasanSaring(tampil: hasil.length, total: daftar.length, satuan: 'program'),
        const SizedBox(height: Jarak.s3),
        if (hasil.isEmpty) KosongSaring(padaReset: _reset),
      ],
    );

    // Dibangun malas, satu kartu per program, di dalam lebar konten yang sama dengan kepala. Ruang 88 di bawah untuk
    // tombol Program baru yang melayang.
    return ListView.builder(
      itemCount: hasil.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return Lebar(padding: EdgeInsets.fromLTRB(tepi, tepi, tepi, hasil.isEmpty ? 88 : 0), child: kepala);
        final p = hasil[i - 1];
        return Lebar(
          key: ValueKey('program-${p.id}'),
          padding: EdgeInsets.fromLTRB(tepi, 0, tepi, i == hasil.length ? 88 : Jarak.s3),
          child: _KartuProgram(program: p),
        );
      },
    );
  }
}

String _rentangFase(List<Fase> fase) {
  if (fase.isEmpty) return 'Fase belum diatur';
  final a = fase.first.awal;
  final b = fase.last.akhir;
  if (a == null || b == null) return 'Fase belum diatur';
  return 'Fase ${formatTanggal(a)} sampai ${formatTanggal(b)}';
}

class _KartuProgram extends StatelessWidget {
  const _KartuProgram({required this.program});

  final ProgramBimbel program;

  Future<void> _salin(BuildContext context) async {
    final id = await dialogSalinProgram(context, program);
    if (id != null && id.isNotEmpty && context.mounted) {
      tampilkanPesan(context, 'Program disalin sebagai draf.');
      context.go('/admin/program/$id');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = program;
    final tema = Theme.of(context).textTheme;
    final h = p.penghitung;
    final ringkas = p.bimbel
        ? ['${p.kelas.length} kelas', '${p.mapel.length} mapel', '${p.fase.length} fase']
        : [if (p.waktuAcara.isNotEmpty) p.waktuAcara, if (p.tempat.isNotEmpty) p.tempat];
    final orang = p.bimbel ? '${h.peserta} pendaftar, ${h.tentor} tentor, ${h.fasilitator} fasilitator' : '${h.peserta} pendaftar';
    void buka() => context.go('/admin/program/${p.id}');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: buka,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s4, Jarak.s1, Jarak.s3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.garis)),
                child: Icon(p.bimbel ? Icons.school_outlined : Icons.campaign_outlined, color: Warna.tinta700, size: 22),
              ),
              const SizedBox(width: Jarak.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.judul.isEmpty ? '(tanpa judul)' : p.judul, style: tema.titleMedium),
                    const SizedBox(height: Jarak.s2),
                    Wrap(
                      spacing: Jarak.s2,
                      runSpacing: Jarak.s2,
                      children: [
                        LabelStatusProgram(p.status),
                        Label(p.jenis.label, warna: Warna.tintaTua),
                        if (p.uji) const Label('Uji', nada: Nada.peringatan),
                      ],
                    ),
                    const SizedBox(height: Jarak.s3),
                    if (ringkas.isNotEmpty) _Keterangan(ikon: p.bimbel ? Icons.view_module_outlined : Icons.place_outlined, teks: ringkas.join(' · ')),
                    _Keterangan(ikon: Icons.groups_outlined, teks: orang),
                    if (p.bimbel) _Keterangan(ikon: Icons.date_range_outlined, teks: _rentangFase(p.fase)),
                    const SizedBox(height: Jarak.s2),
                    FilledButton.tonalIcon(onPressed: buka, iconAlignment: IconAlignment.end, icon: const Icon(Icons.arrow_forward), label: const Text('Buka')),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Menu program ${p.judul}',
                onSelected: (v) {
                  if (v == 'buka') buka();
                  if (v == 'salin') _salin(context);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'buka', child: Text('Buka')),
                  if (p.bimbel) const PopupMenuItem(value: 'salin', child: Text('Salin')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Satu baris keterangan kartu program: ikon kecil dan teks redup.
class _Keterangan extends StatelessWidget {
  const _Keterangan({required this.ikon, required this.teks});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s1),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Ikon ikut membesar sedikit bersama teks supaya tetap sebanding pada skala teks besar.
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(ikon, size: MediaQuery.textScalerOf(context).scale(16).clamp(16.0, 24.0), color: Warna.teksRedup),
        ),
        const SizedBox(width: Jarak.s2),
        Expanded(child: Text(teks, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup))),
      ],
    ),
  );
}

class _DialogProgramBaru extends ConsumerStatefulWidget {
  const _DialogProgramBaru();

  @override
  ConsumerState<_DialogProgramBaru> createState() => _DialogProgramBaruState();
}

class _DialogProgramBaruState extends ConsumerState<_DialogProgramBaru> {
  final _judul = TextEditingController();
  JenisProgram _jenis = JenisProgram.bimbel;
  bool _uji = false;

  /// Hanya berlaku untuk bimbel; seminar tidak pernah mengirimnya.
  bool _konsultasi = false;
  bool _sibuk = false;
  String? _galat;

  @override
  void dispose() {
    _judul.dispose();
    super.dispose();
  }

  Future<void> _buat() async {
    final judul = _judul.text.trim();
    if (judul.isEmpty || judul.length > Kontrak.batasJudulProgramMaks) {
      setState(() => _galat = 'Judul harus 1 sampai ${Kontrak.batasJudulProgramMaks} karakter.');
      return;
    }
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      final perubahan = {'judul': judul, 'uji': _uji, if (_jenis == JenisProgram.bimbel) 'konsultasi': _konsultasi};
      final hasil = await ref.read(fungsiBimbelProvider).simpanProgram(jenis: _jenis, perubahan: perubahan);
      if (mounted) Navigator.pop(context, hasil.programId);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sibuk = false;
          _galat = GalatBimbel.dari(e).pesan;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Program baru'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RadioGroup<JenisProgram>(
            groupValue: _jenis,
            onChanged: (v) => setState(() => _jenis = v ?? _jenis),
            child: Column(
              children: [
                RadioListTile<JenisProgram>(
                  value: JenisProgram.bimbel,
                  enabled: !_sibuk,
                  title: const Text('Bimbel'),
                  subtitle: const Text('Beberapa kelas, mapel, dan fase dengan presensi QR'),
                ),
                RadioListTile<JenisProgram>(
                  value: JenisProgram.seminar,
                  enabled: !_sibuk,
                  title: const Text('Seminar'),
                  subtitle: const Text('Satu acara dengan pendaftaran sederhana'),
                ),
              ],
            ),
          ),
          const SizedBox(height: Jarak.s2),
          TextField(
            controller: _judul,
            enabled: !_sibuk,
            autofocus: true,
            maxLength: Kontrak.batasJudulProgramMaks,
            decoration: InputDecoration(labelText: 'Judul', hintText: _jenis == JenisProgram.bimbel ? 'Bimbel Ayo Kuliah 2027' : 'Seminar Ayo Kuliah 2027'),
          ),
          CheckboxListTile(
            value: _uji,
            onChanged: _sibuk ? null : (v) => setState(() => _uji = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('Program uji coba (bisa dihapus bersih)'),
            subtitle: const Text('Pilihan ini tidak bisa diubah setelah program dibuat.'),
          ),
          if (_jenis == JenisProgram.bimbel)
            CheckboxListTile(
              value: _konsultasi,
              onChanged: _sibuk ? null : (v) => setState(() => _konsultasi = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text('Aktifkan Konsultasi Jurusan'),
              subtitle: const Text('Anggota yang diterima bisa melihat daftar konselor jurusan dan alumni beserta nomor WhatsApp-nya.'),
            ),
          if (_galat != null) ...[
            const SizedBox(height: Jarak.s2),
            Spanduk(nada: Nada.bahaya, pesan: _galat!, umumkan: true),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _sibuk ? null : () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: _sibuk ? null : _buat, child: Text(_sibuk ? 'Membuat' : 'Buat')),
    ],
  );
}
