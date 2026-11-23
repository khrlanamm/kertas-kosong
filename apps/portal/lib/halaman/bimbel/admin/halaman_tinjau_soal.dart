import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show programAdminProvider;
import '../../../data/model.dart' show Stimulus, Ujian;
import '../../../data/providers.dart' show authProvider, semuaUjianProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_bank.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/editor_konten.dart' show BerkasGambar;
import '../../../widget/umum.dart';
import '../../admin/editor_soal.dart' show PratinjauSoal;
import '../banksoal/formulir_bank.dart';
import '../banksoal/penyedia_bank.dart';
import '../banksoal/tampilan_bank.dart';

/// Tinjau satu butir bank soal (rute /admin/bank-soal/:soalId): tampilan seperti peserta dengan kunci dan pembahasan, lalu
/// setujui, minta revisi, kembalikan ke antrean, atau ubah isi.
class HalamanTinjauSoal extends ConsumerStatefulWidget {
  const HalamanTinjauSoal({super.key, required this.soalId});

  final String soalId;

  @override
  ConsumerState<HalamanTinjauSoal> createState() => _HalamanTinjauSoalState();
}

class _HalamanTinjauSoalState extends ConsumerState<HalamanTinjauSoal> {
  /// Terisi saat mode ubah isi.
  KontrolBank? _kontrol;
  bool _sibuk = false;

  @override
  void dispose() {
    _kontrol?.dispose();
    super.dispose();
  }

  void _kembali() => context.canPop() ? context.pop() : context.go(Rute.adminBankSoal);

  void _mulaiUbah(SoalBank soal) {
    final k = KontrolBank()..isiDari(soal);
    k.addListener(_perbarui);
    setState(() => _kontrol = k);
  }

  void _perbarui() {
    if (mounted) setState(() {});
  }

  /// Admin tidak punya izin menulis ke Storage `bank/` (kontrak 4.15), jadi pemilih gambar tidak dibuka sama sekali.
  Future<BerkasGambar?> _tolakUnggah() async {
    tampilkanPesan(context, 'Admin tidak bisa mengunggah gambar ke bank soal. Minta penulis soal yang menggantinya.', galat: true);
    return null;
  }

  void _akhiriUbah() {
    final k = _kontrol;
    setState(() => _kontrol = null);
    // Dibuang setelah bingkai berikutnya supaya formulir yang masih terpasang tidak memakai pengendali yang sudah dibuang.
    WidgetsBinding.instance.addPostFrameCallback((_) => k?.dispose());
  }

  Future<void> _batalUbah() async {
    if (_kontrol?.berubah ?? false) {
      final ya = await konfirmasi(context, judul: 'Buang perubahan?', isi: 'Perubahan pada soal ini belum disimpan.', ya: 'Buang', bahaya: true);
      if (!ya || !mounted) return;
    }
    _akhiriUbah();
  }

  /// Jalankan satu tindakan tulis dengan penanganan sibuk dan galat; mengembalikan true bila berhasil.
  Future<bool> _jalankan(Future<void> Function() kerja, String sukses, String gagal) async {
    setState(() => _sibuk = true);
    try {
      await kerja();
      if (!mounted) return true;
      setState(() => _sibuk = false);
      tampilkanPesan(context, sukses);
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() => _sibuk = false);
      tampilkanPesan(context, '$gagal: ${GalatBimbel.dari(e).pesan}', galat: true);
      return false;
    }
  }

  /// Uid admin yang sedang masuk; menunggu status login bila belum diketahui.
  Future<String?> _uidAdmin() async => (await ref.read(authProvider.future))?.uid;

  Future<void> _setujui(SoalBank soal) async {
    final masalah = soal.periksa();
    if (masalah != null) {
      tampilkanPesan(context, 'Soal belum lengkap, jadi belum bisa disetujui. $masalah', galat: true);
      return;
    }
    final uid = await _uidAdmin();
    if (!mounted) return;
    if (uid == null) {
      tampilkanPesan(context, 'Silakan masuk terlebih dahulu.', galat: true);
      return;
    }
    await _jalankan(() => ref.read(tulisBankProvider).setujui(soal.id, uid), 'Soal disetujui.', 'Gagal menyetujui');
  }

  Future<void> _mintaRevisi(SoalBank soal) async {
    final catatan = await showDialog<String>(context: context, builder: (_) => _DialogRevisi(awal: soal.catatanAdmin));
    if (catatan == null || !mounted) return;
    final uid = await _uidAdmin();
    if (!mounted) return;
    if (uid == null) {
      tampilkanPesan(context, 'Silakan masuk terlebih dahulu.', galat: true);
      return;
    }
    await _jalankan(() => ref.read(tulisBankProvider).mintaRevisi(soal.id, uid, catatan), 'Permintaan revisi dikirim ke penulis.', 'Gagal meminta revisi');
  }

  Future<void> _kembalikan(SoalBank soal) async {
    final ya = await konfirmasi(
      context,
      judul: 'Kembalikan ke antrean?',
      isi: soal.dipakaiDi.isEmpty
          ? 'Status soal menjadi Diajukan lagi.'
          : 'Soal ini sudah dipakai di ${soal.dipakaiDi.length} tryout. Salinan di tryout tidak berubah. Status soal menjadi Diajukan lagi.',
      ya: 'Kembalikan',
    );
    if (!ya || !mounted) return;
    await _jalankan(() => ref.read(tulisBankProvider).kembalikanKeDiajukan(soal.id), 'Soal dikembalikan ke antrean.', 'Gagal mengembalikan');
  }

  Future<void> _simpanUbah(SoalBank soal) async {
    final k = _kontrol;
    if (k == null) return;
    final butir = k.bentuk(id: soal.id, mapel: soal.mapel, status: soal.status);
    final masalah = periksaSebelumSimpanBank(butir, lengkap: true);
    if (masalah != null) {
      tampilkanPesan(context, masalah, galat: true);
      return;
    }
    final ok = await _jalankan(() => ref.read(tulisBankProvider).ubahAdmin(soal.id, butir), 'Perubahan soal tersimpan.', 'Gagal menyimpan');
    if (ok && mounted) _akhiriUbah();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(bankSoalSemuaProvider);
    // Dipantau sejak awal supaya uid peninjau sudah siap saat tombol tindakan ditekan.
    ref.watch(authProvider);
    final program = ref.watch(programAdminProvider).value ?? const <ProgramBimbel>[];
    final ujian = ref.watch(semuaUjianProvider).value ?? const <Ujian>[];
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _kembali),
        title: const Text('Tinjau soal'),
        actions: const [MenuAkun()],
      ),
      body: data.when(
        loading: () => const Memuat(pesan: 'Memuat soal'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSemuaProvider)),
        data: (daftar) {
          final soal = daftar.where((s) => s.id == widget.soalId).firstOrNull;
          if (soal == null) return const PesanGalat('Soal tidak ditemukan.');
          return _Isi(state: this, soal: soal, program: program, ujian: ujian);
        },
      ),
    );
  }
}

class _Isi extends StatelessWidget {
  const _Isi({required this.state, required this.soal, required this.program, required this.ujian});

  final _HalamanTinjauSoalState state;
  final SoalBank soal;
  final List<ProgramBimbel> program;
  final List<Ujian> ujian;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final k = state._kontrol;
    final sibuk = state._sibuk;
    final mengubah = k != null;
    final penulis = soal.penulisNama.trim().isEmpty ? 'Penulis tidak diketahui' : soal.penulisNama;
    String judulUjian(String id) => ujian.where((u) => u.id == id).firstOrNull?.judul ?? id;
    final pemakaian = {for (final p in soal.dipakaiDi) p.ujianId};

    final butir = mengubah ? k.bentuk(id: soal.id, mapel: soal.mapel, status: soal.status) : soal;
    final stimulus = butir.stimulus == null ? null : Stimulus(id: '', subtesId: '', judul: butir.stimulus!.judul, teks: butir.stimulus!.teks);

    final kepala = <Widget>[
      Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          LabelStatusBank(soal.status),
          Text(namaMapelBank(soal.mapel, program), style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          Text('· ${soal.tipe.label}', style: tema.textTheme.bodySmall),
        ],
      ),
      const SizedBox(height: 8),
      Text('Penulis: $penulis', style: tema.textTheme.bodyMedium),
      if (soal.diperbarui != null) Text('Diperbarui ${formatTanggalSingkat(soal.diperbarui!)}', style: tema.textTheme.bodySmall),
      if (soal.ditinjauPada != null) Text('Ditinjau ${formatTanggalSingkat(soal.ditinjauPada!)}', style: tema.textTheme.bodySmall),
      if (soal.kelompok.isNotEmpty || soal.tingkat.isNotEmpty)
        Text(
          [if (soal.kelompok.isNotEmpty) 'Kelompok: ${soal.kelompok}', if (soal.tingkat.isNotEmpty) 'Tingkat: ${soal.tingkat}'].join(' · '),
          style: tema.textTheme.bodySmall,
        ),
      if (pemakaian.isNotEmpty) ...[
        const SizedBox(height: 8),
        Label('Sudah dipakai di ${pemakaian.length} tryout: ${pemakaian.map(judulUjian).join(', ')}', warna: Warna.tintaTua),
      ],
      if (soal.catatanAdmin.isNotEmpty) ...[const SizedBox(height: 12), KotakCatatanAdmin(soal.catatanAdmin)],
      const SizedBox(height: 16),
    ];

    final Widget isi;
    if (mengubah) {
      isi = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Lebar(
            padding: EdgeInsets.zero,
            maks: 960,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...kepala,
                const _Catatan('Admin bebas mengubah isi soal. Gambar baru tidak bisa diunggah dari sini; minta penulis menggantinya bila perlu.'),
                const SizedBox(height: 16),
                FormulirBank(kontrol: k, pemilihGambar: () => state._tolakUnggah()),
                const SizedBox(height: 24),
                PratinjauSoal(soal: butir.soal, stimulus: stimulus),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      );
    } else {
      isi = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Lebar(
            padding: EdgeInsets.zero,
            maks: 960,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...kepala,
                PratinjauSoal(soal: soal.soal, stimulus: stimulus, judul: 'Tampilan peserta (dengan kunci dan pembahasan)'),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      );
    }

    final tombol = mengubah
        ? [
            OutlinedButton(onPressed: sibuk ? null : state._batalUbah, child: const Text('Batal')),
            FilledButton(onPressed: sibuk ? null : () => state._simpanUbah(soal), child: const Text('Simpan perubahan')),
          ]
        : [
            OutlinedButton.icon(onPressed: sibuk ? null : () => state._mulaiUbah(soal), icon: const Icon(Icons.edit_outlined), label: const Text('Ubah isi')),
            if (soal.status == StatusBank.perluRevisi || soal.status == StatusBank.disetujui)
              OutlinedButton(onPressed: sibuk ? null : () => state._kembalikan(soal), child: const Text('Kembalikan ke diajukan')),
            if (soal.status == StatusBank.diajukan || soal.status == StatusBank.disetujui)
              OutlinedButton(onPressed: sibuk ? null : () => state._mintaRevisi(soal), child: const Text('Minta revisi')),
            if (soal.status == StatusBank.diajukan) FilledButton(onPressed: sibuk ? null : () => state._setujui(soal), child: const Text('Setujui')),
          ];

    return Column(
      children: [
        Expanded(child: isi),
        Material(
          elevation: 8,
          color: tema.colorScheme.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (sibuk) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
                  Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.end, children: tombol),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Catatan extends StatelessWidget {
  const _Catatan(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: Warna.tintaMuda, borderRadius: BorderRadius.circular(12)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, size: 20, color: Warna.tintaTua, semanticLabel: 'Informasi'),
        const SizedBox(width: 10),
        Expanded(child: Text(teks)),
      ],
    ),
  );
}

/// Dialog catatan revisi: catatan wajib diisi dan paling banyak `Kontrak.batasCatatanAdminMaks` karakter.
class _DialogRevisi extends StatefulWidget {
  const _DialogRevisi({required this.awal});

  final String awal;

  @override
  State<_DialogRevisi> createState() => _DialogRevisiState();
}

class _DialogRevisiState extends State<_DialogRevisi> {
  late final TextEditingController _catatan = TextEditingController(text: widget.awal);
  String? _galat;

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  void _kirim() {
    final c = _catatan.text.trim();
    if (c.isEmpty) {
      setState(() => _galat = 'Catatan revisi wajib diisi.');
      return;
    }
    if (c.length > Kontrak.batasCatatanAdminMaks) {
      setState(() => _galat = 'Catatan terlalu panjang (maksimal ${Kontrak.batasCatatanAdminMaks} karakter).');
      return;
    }
    Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Minta revisi'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Tulis bagian yang perlu diperbaiki. Penulis akan membaca catatan ini.'),
            const SizedBox(height: 12),
            TextField(
              controller: _catatan,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(labelText: 'Catatan revisi', alignLabelWithHint: true, errorText: _galat),
              onChanged: (_) {
                if (_galat != null) setState(() => _galat = null);
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: _kirim, child: const Text('Kirim revisi')),
    ],
  );
}
