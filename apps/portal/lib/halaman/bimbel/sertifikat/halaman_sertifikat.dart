import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/model_sertifikat.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/bimbel/providers_kabar.dart';
import '../../../data/bimbel/providers_sertifikat.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/kabar.dart';
import '../../../util/bimbel/sertifikat.dart';
import '../../../util/bimbel/tautan.dart' show tautanHttps;
import '../../../util/waktu.dart' show formatTanggal;
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show bukaDenganCadangan;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import '../../../widget/kepala_halaman.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../../kabar/formulir_kabar.dart';

/// Pesan bila survei syarat sertifikat sudah ditutup sebelum diisi (server tetap menahan sertifikat).
const String pesanSurveiDitutup = 'Formulir survei sudah ditutup. Hubungi panitia.';

/// Pesan di kartu untuk survei syarat [judul] yang sudah ditutup sebelum diisi. Panitia bisa memperpanjang waktunya, dan kartunya
/// lalu mengajak mengisi lagi.
String pesanSurveiTertutup(List<String> judul) =>
    'Survei ${judul.map((j) => '"$j"').join(' dan ')} sudah ditutup sebelum kamu mengisinya, jadi sertifikat ini belum bisa dibuka. '
    'Hubungi panitia supaya surveinya dibuka lagi.';

/// Halaman `/sertifikat` untuk semua akun berprofil: sertifikat milik sendiri, terbaru dulu (kontrak 4.20 dan 4.21).
/// Berkas sertifikat dibuka lewat `sertifikatBuka`, setelah survei syarat sertifikat diisi.
class HalamanSertifikat extends ConsumerWidget {
  const HalamanSertifikat({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daftar = ref.watch(sertifikatSayaProvider);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(Rute.akar)),
        title: const Text('Sertifikat saya'),
        actions: const [MenuAkun()],
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Lebar(
            maks: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const KepalaHalaman(
                  judul: 'Sertifikat saya',
                  keterangan: 'Sertifikat dari program yang kamu ikuti. Siapa pun bisa memeriksa keasliannya lewat tautan verifikasi.',
                ),
                switch (daftar) {
                  AsyncValue(:final value?) when value.isEmpty => const Kosong(
                    ikon: Icons.workspace_premium_outlined,
                    judul: 'Belum ada sertifikat',
                    pesan: 'Sertifikat dari program yang kamu ikuti tampil di sini setelah panitia menyiapkannya.',
                  ),
                  AsyncValue(:final value?) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final s in value)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Jarak.s4),
                          child: KartuSertifikat(key: ValueKey('sertifikat-${s.kode}'), sertifikat: s),
                        ),
                    ],
                  ),
                  AsyncValue(:final error?) => PesanGalat(GalatBimbel.dari(error).pesan, ulangi: () => ref.invalidate(sertifikatSayaProvider)),
                  _ => const Memuat(pesan: 'Memuat sertifikat'),
                },
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu sertifikat milik sendiri untuk satu program (halaman program dan Beranda program selesai). Tidak tampil apa pun
/// selama memuat, saat gagal, atau bila belum ada sertifikat: halaman `/sertifikat` yang memberi tahu galatnya.
class SertifikatProgramSaya extends ConsumerWidget {
  const SertifikatProgramSaya({super.key, required this.programId, this.jarakAtas = 0});

  final String programId;
  final double jarakAtas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daftar = [
      for (final s in ref.watch(sertifikatSayaProvider).value ?? const <Sertifikat>[])
        if (s.programId == programId) s,
    ];
    if (daftar.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: jarakAtas),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in daftar)
            Padding(
              padding: const EdgeInsets.only(bottom: Jarak.s3),
              child: KartuSertifikat(key: ValueKey('sertifikat-${s.kode}'), sertifikat: s),
            ),
        ],
      ),
    );
  }
}

/// Satu sertifikat: judul program, nomor, peran, tanggal terbit, kode, tombol **Buka sertifikat** (atau **Isi survei dulu**
/// bila survei syarat sertifikat belum diisi), pesan kunci lain, dan tautan verifikasi publik.
class KartuSertifikat extends ConsumerStatefulWidget {
  const KartuSertifikat({super.key, required this.sertifikat});

  final Sertifikat sertifikat;

  @override
  ConsumerState<KartuSertifikat> createState() => _KartuSertifikatState();
}

class _KartuSertifikatState extends ConsumerState<KartuSertifikat> {
  bool _sibuk = false;

  Sertifikat get _s => widget.sertifikat;

  /// Sakelar program: null = tidak diketahui (program belum termuat, sudah dihapus, atau tidak terbaca; server memutuskan).
  bool? _programTerbuka(AsyncValue<ProgramBimbel?> program) {
    final p = program.value;
    if (!program.hasValue || p == null || p.status == StatusProgram.dihapus) return null;
    return p.sertifikat?.terbuka == true;
  }

  /// Formulir syarat sertifikat program ini yang terlihat dan belum diisi. Kosong bila gerbangnya tidak berlaku (sertifikat
  /// tambahan, A-156) atau tidak berlaku lagi (sudah pernah lolos, atau data program sudah dihapus). Dari build pakai [pantau] true; dari callback pakai false
  /// supaya provider dibaca, bukan dipantau.
  List<ButirKabar> _surveiBelum({Set<String>? hanya, bool pantau = false}) {
    final programP = programBimbelProvider(_s.programId);
    final p = (pantau ? ref.watch(programP) : ref.read(programP)).value;
    if (_s.tambahan || _s.syaratTerpenuhi != null || p?.dataDihapus != null || p?.status == StatusProgram.dihapus) return const [];
    final keadaan = (pantau ? ref.watch(keadaanKabarProvider) : ref.read(keadaanKabarProvider)).value;
    if (keadaan == null) return const [];
    return [
      for (final b in keadaan.butir)
        if (b.kabar.programId == _s.programId &&
            b.kabar.berformulir &&
            b.kabar.formulir!.syaratSertifikat &&
            !b.sudahDiisi &&
            (hanya == null || hanya.contains(b.kabar.id)))
          b,
    ];
  }

  Future<void> _ambil() async {
    setState(() => _sibuk = true);
    try {
      final url = await ref.read(fungsiBimbelProvider).sertifikatBuka(_s.kode);
      if (!mounted) return;
      if (!tautanHttps(url)) {
        tampilkanPesan(context, pesanSertifikatBelumAdaBerkas, galat: true);
      } else {
        final buka = ref.read(pembukaTautanProvider);
        bukaDenganCadangan(context, () => buka(url), benda: 'Sertifikat');
      }
    } catch (e) {
      if (!mounted) return;
      final g = GalatBimbel.dari(e);
      if (kunciDariAlasan(g.alasanTeks) == KunciSertifikat.survei) {
        final ids = {for (final v in g.rincian['kabar'] is List ? g.rincian['kabar'] as List : const []) '$v'};
        await _isiSurvei(hanya: ids.isEmpty ? null : ids, pesanServer: g.pesan);
      } else {
        tampilkanPesan(context, g.pesan, galat: true);
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  /// Buka formulir survei yang belum diisi satu per satu. Berhenti bila satu formulir ditutup tanpa dikirim.
  Future<void> _isiSurvei({Set<String>? hanya, String? pesanServer}) async {
    final sekarang = ref.read(menitKabarProvider);
    final belum = _surveiBelum(hanya: hanya);
    final terbuka = [
      for (final b in belum)
        if (formulirTerbuka(b.kabar, sekarang)) b,
    ];
    if (terbuka.isEmpty) {
      tampilkanPesan(context, belum.isEmpty && pesanServer != null ? pesanServer : pesanSurveiDitutup, galat: true);
      return;
    }
    for (final b in terbuka) {
      if (!mounted) return;
      final hasil = await bukaFormulirKabar(context, b);
      if (hasil != HasilFormulirKabar.terkirim) return;
    }
    if (!mounted) return;
    // Survei lain yang sudah ditutup tetap menahan sertifikatnya; kartunya menjelaskan.
    final sisa = belum.length > terbuka.length;
    tampilkanPesan(context, 'Terima kasih sudah mengisi survei.${sisa ? '' : ' Sekarang tekan Buka sertifikat.'}');
  }

  Future<void> _salin() async {
    await Clipboard.setData(ClipboardData(text: urlVerifikasiSertifikat(_s.kode)));
    if (mounted) tampilkanPesan(context, 'Tautan verifikasi disalin.');
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final tema = Theme.of(context).textTheme;
    final program = ref.watch(programBimbelProvider(s.programId));
    final survei = _surveiBelum(pantau: true);
    final kunci = kunciSertifikat(s, programTerbuka: _programTerbuka(program), surveiBelum: survei.isNotEmpty);
    // Hanya selama ada survei yang belum diisi: kartu lain tidak perlu digambar ulang setiap menit.
    final sekarang = survei.isEmpty ? null : ref.watch(menitKabarProvider);
    final terbuka = [for (final b in survei) if (formulirTerbuka(b.kabar, sekarang!)) b];
    final tertutup = [for (final b in survei) if (!terbuka.contains(b)) b.kabar.judul];
    final dicabut = s.dicabutPada;
    final baris = <(String, String)>[
      ('Nomor', s.nomor),
      ('Peran', s.peranLabel),
      if (s.keterangan.isNotEmpty) ('Keterangan', s.keterangan),
      ('Tanggal terbit', tanggalTerbitPanjang(s.terbit)),
      ('Kode', formatKodeSertifikat(s.kode)),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ExcludeSemantics(child: UbinIkon(Icons.workspace_premium_outlined)),
                const SizedBox(width: Jarak.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.judulProgram.isEmpty ? 'Sertifikat' : s.judulProgram, style: tema.titleMedium),
                      const SizedBox(height: Jarak.s1),
                      Text(s.nama, style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
                    ],
                  ),
                ),
                const SizedBox(width: Jarak.s2),
                Label(s.status.label, nada: s.aktif ? Nada.sukses : Nada.bahaya),
              ],
            ),
            const SizedBox(height: Jarak.s4),
            LayoutBuilder(
              builder: (context, batas) => Wrap(
                spacing: Jarak.s5,
                runSpacing: Jarak.s3,
                children: [
                  for (final (label, isi) in baris)
                    SizedBox(
                      // Kartu sempit: dua kolom sama lebar supaya isinya sejajar. Kartu lebar: selebar isinya, satu baris.
                      width: batas.maxWidth >= 560
                          ? null
                          : label == 'Keterangan'
                          ? batas.maxWidth
                          : (batas.maxWidth - Jarak.s5) / 2,
                      child: MergeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(label, style: tema.labelSmall?.copyWith(color: Warna.teksRedup)),
                            Text(isi, style: tema.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (kunci != null && kunci != KunciSertifikat.survei) ...[
              const SizedBox(height: Jarak.s4),
              Spanduk(
                nada: kunci == KunciSertifikat.dicabut ? Nada.bahaya : Nada.info,
                pesan: [
                  pesanKunciSertifikat(kunci),
                  if (kunci == KunciSertifikat.dicabut && dicabut != null) 'Dicabut ${formatTanggal(dicabut)}.',
                  if (kunci == KunciSertifikat.dicabut && (s.alasanCabut ?? '').isNotEmpty) 'Alasan: ${s.alasanCabut}',
                ].join(' '),
              ),
            ],
            if (kunci == KunciSertifikat.survei) ...[
              const SizedBox(height: Jarak.s4),
              Spanduk(
                nada: Nada.peringatan,
                pesan: tertutup.isEmpty
                    ? '$pesanSertifikatSurvei Jawabanmu membantu panitia memperbaiki program berikutnya.'
                    : pesanSurveiTertutup(tertutup),
              ),
            ],
            const SizedBox(height: Jarak.s4),
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                if (kunci == KunciSertifikat.survei && terbuka.isNotEmpty)
                  FilledButton.icon(
                    onPressed: _sibuk ? null : () => _isiSurvei(),
                    icon: const Icon(Icons.assignment_outlined),
                    label: const Text('Isi survei dulu'),
                  )
                else if (kunci == null || kunci == KunciSertifikat.belumAdaBerkas || kunci == KunciSertifikat.belumTerbuka)
                  FilledButton.icon(
                    onPressed: _sibuk || kunci != null ? null : _ambil,
                    icon: _sibuk
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.open_in_new),
                    label: const Text('Buka sertifikat'),
                  ),
                if (s.aktif)
                  OutlinedButton.icon(onPressed: _salin, icon: const Icon(Icons.link), label: const Text('Salin tautan verifikasi')),
                TextButton.icon(
                  onPressed: () => context.push(Rute.verifikasiKode(formatKodeSertifikat(s.kode))),
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text('Lihat halaman verifikasi'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
