import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../tema.dart';
import '../../util/saring.dart';
import '../../util/template.dart';
import '../../util/waktu.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/saringan.dart';
import '../../widget/umum.dart';

/// Status tryout untuk saringan dan label kartu. Diturunkan dari terbit, waktu buka, dan waktu tutup.
enum _StatusTryout {
  draf('Draf', 'Draf'),
  belumDibuka('Belum dibuka', 'Terbit · belum dibuka'),
  berlangsung('Berlangsung', 'Sedang berlangsung'),
  ditutup('Ditutup', 'Ditutup');

  const _StatusTryout(this.labelChip, this.labelKartu);

  /// Label chip saringan (pendek).
  final String labelChip;

  /// Label status di kartu tryout.
  final String labelKartu;

  Nada? get nada => switch (this) {
    draf => null,
    belumDibuka => Nada.info,
    berlangsung => Nada.sukses,
    ditutup => null,
  };
}

_StatusTryout _statusTryout(Ujian u, DateTime sekarang) => !u.terbit
    ? _StatusTryout.draf
    : u.belumDibuka(sekarang)
    ? _StatusTryout.belumDibuka
    : u.sedangBuka(sekarang)
    ? _StatusTryout.berlangsung
    : _StatusTryout.ditutup;

/// Daftar semua tryout (rute /admin/ujian): cari judul, saring menurut status, buka, dan buat tryout baru.
class HalamanDaftarUjian extends ConsumerStatefulWidget {
  const HalamanDaftarUjian({super.key});

  @override
  ConsumerState<HalamanDaftarUjian> createState() => _HalamanDaftarUjianState();
}

class _HalamanDaftarUjianState extends ConsumerState<HalamanDaftarUjian> {
  final _cari = TextEditingController();

  /// Status terpilih; null = semua.
  _StatusTryout? _status;

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _buat() async {
    final hasil = await showDialog<({String judul, bool template})>(context: context, builder: (_) => const _DialogBuat());
    if (hasil == null || !mounted) return;
    final uid = ref.read(authProvider).value?.uid ?? '';
    final besok = keWib(DateTime.now()).add(const Duration(days: 7));
    final buka = dariWib(DateTime(besok.year, besok.month, besok.day), const TimeOfDay(hour: 8, minute: 0));
    try {
      final id = await ref
          .read(repoProvider)
          .buatUjian(
            judul: hasil.judul,
            subtes: hasil.template ? templateUtbk : const [],
            buka: buka,
            tutup: buka.add(const Duration(days: 2)),
            uid: uid,
          );
      if (mounted) context.go('/admin/ujian/$id');
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Gagal membuat tryout: ${GalatBimbel.dari(e).pesan}', galat: true);
    }
  }

  void _reset() => setState(() {
    _cari.clear();
    _status = null;
  });

  @override
  Widget build(BuildContext context) {
    final ujian = ref.watch(semuaUjianProvider);
    final sekarang = ref.watch(detakProvider).value ?? DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Tryout'), actions: const [MenuAkun()]),
      floatingActionButton: FloatingActionButton.extended(onPressed: _buat, icon: const Icon(Icons.add), label: const Text('Buat tryout')),
      body: ujian.when(
        loading: () => const Memuat(pesan: 'Memuat tryout'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(semuaUjianProvider)),
        data: (daftar) => _isi(daftar, sekarang),
      ),
    );
  }

  Widget _isi(List<Ujian> daftar, DateTime sekarang) {
    if (daftar.isEmpty) {
      return ListView(
        children: [
          Lebar(
            child: Kosong(
              ikon: Icons.edit_note,
              judul: 'Belum ada tryout',
              pesan: 'Buat tryout pertama dengan templat UTBK-SNBT: 7 subtes, 150 soal, 195 menit.',
              aksi: FilledButton(onPressed: _buat, child: const Text('Buat tryout')),
            ),
          ),
        ],
      );
    }
    final tepi = Jarak.tepi(context);
    final status = {for (final u in daftar) u.id: _statusTryout(u, sekarang)};
    final cocok = [
      for (final u in daftar)
        if (cocokCari([u.judul], _cari.text)) u,
    ];
    final hasil = [
      for (final u in cocok)
        if (_status == null || status[u.id] == _status) u,
    ];
    final kepala = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KolomCari(key: const ValueKey('cari-tryout'), controller: _cari, label: 'Cari judul tryout', padaUbah: () => setState(() {})),
        const SizedBox(height: Jarak.s3),
        ChipSaring<_StatusTryout?>(
          awalanKunci: 'saring-tryout',
          terpilih: _status,
          padaPilih: (v) => setState(() => _status = v),
          pilihan: [
            PilihanSaring(null, 'Semua', jumlah: cocok.length, kunci: 'semua'),
            for (final s in _StatusTryout.values)
              PilihanSaring(s, s.labelChip, jumlah: cocok.where((u) => status[u.id] == s).length, kunci: s.name),
          ],
        ),
        const SizedBox(height: Jarak.s2),
        RingkasanSaring(tampil: hasil.length, total: daftar.length, satuan: 'tryout'),
        const SizedBox(height: Jarak.s3),
        if (hasil.isEmpty) KosongSaring(padaReset: _reset),
      ],
    );
    // Dibangun malas, satu kartu per tryout. Ruang 88 di bawah untuk tombol Buat tryout yang melayang.
    return ListView.builder(
      itemCount: hasil.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return Lebar(padding: EdgeInsets.fromLTRB(tepi, tepi, tepi, hasil.isEmpty ? 88 : 0), child: kepala);
        final u = hasil[i - 1];
        return Lebar(
          key: ValueKey('tryout-${u.id}'),
          padding: EdgeInsets.fromLTRB(tepi, 0, tepi, i == hasil.length ? 88 : Jarak.s3),
          child: _KartuUjianAdmin(ujian: u, status: status[u.id]!),
        );
      },
    );
  }
}

class _KartuUjianAdmin extends StatelessWidget {
  const _KartuUjianAdmin({required this.ujian, required this.status});

  final Ujian ujian;
  final _StatusTryout status;

  @override
  Widget build(BuildContext context) {
    final target = ujian.subtes.fold(0, (s, t) => s + t.targetSoal);
    final label = status.labelKartu;
    final nada = status.nada;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s2),
        onTap: () => context.go('/admin/ujian/${ujian.id}'),
        title: Text(ujian.judul, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(formatRentangSingkat(ujian.buka, ujian.tutup)),
              Text(
                '${ujian.subtes.length} subtes · ${ujian.totalSoal}${target > 0 ? '/$target' : ''} soal · ${formatDurasi(ujian.totalDetik)}',
              ),
              const SizedBox(height: 6),
              nada == null ? Label(label, warna: Warna.teksRedup) : Label(label, nada: nada),
            ],
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

class _DialogBuat extends StatefulWidget {
  const _DialogBuat();

  @override
  State<_DialogBuat> createState() => _DialogBuatState();
}

class _DialogBuatState extends State<_DialogBuat> {
  final _judul = TextEditingController(text: 'Tryout ');
  bool _template = true;
  bool _dicoba = false;

  @override
  void dispose() {
    _judul.dispose();
    super.dispose();
  }

  void _buat() {
    final judul = _judul.text.trim();
    if (judul.isEmpty) {
      setState(() => _dicoba = true);
      return;
    }
    Navigator.pop(context, (judul: judul, template: _template));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Buat tryout'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _judul,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _buat(),
            decoration: InputDecoration(
              labelText: 'Judul',
              hintText: 'Contoh: Tryout 1 Bimbel Ayo Kuliah 2027',
              errorText: _dicoba && _judul.text.trim().isEmpty ? 'Judul tryout wajib diisi.' : null,
            ),
          ),
          const SizedBox(height: 16),
          RadioGroup<bool>(
            groupValue: _template,
            onChanged: (v) => setState(() => _template = v ?? true),
            child: const Column(
              children: [
                RadioListTile(
                  value: true,
                  title: Text('Templat UTBK-SNBT'),
                  subtitle: Text('PU, PPU, PBM, PK, Literasi Ilmu Pengetahuan, Literasi Inggris, Penalaran Matematika'),
                ),
                RadioListTile(value: false, title: Text('Kosong'), subtitle: Text('Atur subtes sendiri')),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(
        onPressed: _buat,
        child: const Text('Buat'),
      ),
    ],
  );
}
