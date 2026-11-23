import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_kelas.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../rute_bimbel/rute_path.dart';
import '../../../../widget/umum.dart';
import '../widget_program.dart' show cobaAksi;
import 'baris_pertemuan.dart';
import 'dialog_reset.dart';
import 'hitungan.dart';
import 'penyedia.dart';

/// Waktu tunggu membaca absen satu pertemuan.
const Duration _batasBaca = Duration(seconds: 25);

/// Ambil nilai PERTAMA [aliran] lalu berhenti berlangganan (satu kali baca, bukan stream yang terus didengar). Galat aliran
/// diteruskan; bila tidak ada nilai dalam [batas] melempar [TimeoutException]. Langganan selalu dibatalkan.
Future<T> _bacaSekali<T>(Stream<T> aliran, Duration batas) {
  final selesai = Completer<T>();
  StreamSubscription<T>? langganan;
  void berhenti() {
    langganan?.cancel();
    langganan = null;
  }

  langganan = aliran.listen(
    (nilai) {
      if (!selesai.isCompleted) selesai.complete(nilai);
      berhenti();
    },
    onError: (Object galat, StackTrace jejak) {
      if (!selesai.isCompleted) selesai.completeError(galat, jejak);
      berhenti();
    },
  );
  // Nilai bisa tiba sebelum `listen` kembali.
  if (selesai.isCompleted) berhenti();
  return selesai.future.timeout(batas).whenComplete(berhenti);
}

/// Berapa kegagalan beruntun yang menghentikan "Muat hitungan" (biasanya izin atau jaringan; tidak perlu menunggu 42 kali).
const int _gagalBeruntunMaks = 3;

/// Tabel kehadiran per pertemuan. Hitungan dibaca SATU KALI per pertemuan (bukan stream), berurutan, baik saat barisnya
/// dibuka maupun lewat "Muat hitungan" untuk semua pertemuan yang tampil.
class TabelKehadiran extends ConsumerStatefulWidget {
  const TabelKehadiran({super.key, required this.program, required this.pertemuan, required this.sekarang});

  final ProgramBimbel program;
  final List<Pertemuan> pertemuan;
  final DateTime sekarang;

  @override
  ConsumerState<TabelKehadiran> createState() => _TabelKehadiranState();
}

class _TabelKehadiranState extends ConsumerState<TabelKehadiran> {
  final Map<String, MuatanHitungan> _data = {};
  int? _fase;
  String? _kelas;
  String? _mapel;

  /// "Muat hitungan", ekspor, atau reset sedang berjalan.
  bool _sibuk = false;
  ({int selesai, int total})? _maju;

  String get _pid => widget.program.id;

  List<Pertemuan> get _tampil => [
    for (final p in widget.pertemuan)
      if ((_fase == null || p.fase == _fase) && (_kelas == null || p.kelas == _kelas) && (_mapel == null || p.mapel == _mapel)) p,
  ];

  // ---------------------------------------------------------------------------------------------
  // Memuat hitungan

  /// Baca absen satu pertemuan sekali. Mengembalikan true bila berhasil.
  Future<bool> _muatSatu(Pertemuan p) async {
    if (mounted) setState(() => _data[p.id] = const MuatanMemuat());
    try {
      final daftar = await _bacaSekali(ref.read(repoBimbelProvider).pantauAbsenPertemuan(_pid, p.id), _batasBaca);
      if (mounted) setState(() => _data[p.id] = MuatanSiap(daftar));
      return true;
    } catch (e) {
      if (mounted) setState(() => _data[p.id] = MuatanGagal(GalatBimbel.dari(e).pesan));
      return false;
    }
  }

  void _bukaBaris(Pertemuan p) {
    if (_data[p.id] == null) _muatSatu(p);
  }

  /// Baca berurutan semua pertemuan di [daftar] yang belum terbaca. Berhenti setelah beberapa kegagalan beruntun.
  /// Mengembalikan true bila semuanya terbaca.
  Future<bool> _pastikanTermuat(List<Pertemuan> daftar) async {
    final perlu = [
      for (final p in daftar)
        if (_data[p.id] is! MuatanSiap) p,
    ];
    if (perlu.isEmpty) return true;
    var selesai = 0;
    var gagalBeruntun = 0;
    var semua = true;
    if (mounted) setState(() => _maju = (selesai: 0, total: perlu.length));
    for (final p in perlu) {
      if (!mounted) return false;
      final ok = await _muatSatu(p);
      selesai++;
      gagalBeruntun = ok ? 0 : gagalBeruntun + 1;
      if (!ok) semua = false;
      if (mounted) setState(() => _maju = (selesai: selesai, total: perlu.length));
      if (gagalBeruntun >= _gagalBeruntunMaks) break;
    }
    if (mounted) setState(() => _maju = null);
    return semua && selesai == perlu.length;
  }

  Future<void> _muatSemua() async {
    if (_sibuk) return;
    setState(() => _sibuk = true);
    final lengkap = await _pastikanTermuat(_tampil);
    if (!mounted) return;
    setState(() => _sibuk = false);
    tampilkanPesan(
      context,
      lengkap ? 'Hitungan kehadiran sudah dimuat.' : 'Sebagian hitungan belum bisa dimuat. Buka barisnya lalu pilih "Coba lagi".',
      galat: !lengkap,
    );
  }

  // ---------------------------------------------------------------------------------------------
  // Ekspor

  Future<void> _eksporPertemuan() async {
    if (_sibuk) return;
    final daftar = _tampil;
    setState(() => _sibuk = true);
    final lengkap = await _pastikanTermuat(daftar);
    if (!mounted) return;
    final hitungan = {
      for (final e in _data.entries)
        if (e.value case MuatanSiap(hitungan: final h)) e.key: h,
    };
    final isi = csvPertemuan(widget.program, daftar, hitungan, ref.read(jamServerProvider).sekarang());
    final nama = 'pertemuan-${namaBerkasAman(widget.program.judul)}.csv';
    final ok = await unduhCsv(context, ref, nama, isi);
    if (!mounted) return;
    setState(() => _sibuk = false);
    if (ok && !lengkap) tampilkanPesan(context, 'Berkas diunduh, tetapi hitungan sebagian pertemuan kosong karena belum bisa dimuat.', galat: true);
  }

  Future<void> _eksporKehadiran() async {
    if (_sibuk) return;
    final daftar = _tampil;
    setState(() => _sibuk = true);
    final lengkap = await _pastikanTermuat(daftar);
    if (!mounted) return;
    var namaTersedia = true;
    final nama = <String, String>{};
    try {
      for (final s in await ref.read(repoBimbelProvider).ambilPeringkat(_pid)) {
        nama[s.uid] = s.nama;
      }
    } catch (_) {
      namaTersedia = false;
    }
    if (!mounted) return;
    final absen = {
      for (final p in daftar)
        if (_data[p.id] case MuatanSiap(absen: final daftarAbsen)) p.id: daftarAbsen,
    };
    if (absen.values.every((a) => a.isEmpty)) {
      setState(() => _sibuk = false);
      tampilkanPesan(context, 'Belum ada kehadiran untuk diekspor.', galat: !lengkap);
      return;
    }
    final isi = csvKehadiranPeserta(widget.program, daftar, absen, nama);
    final ok = await unduhCsv(context, ref, 'kehadiran-${namaBerkasAman(widget.program.judul)}.csv', isi);
    if (!mounted) return;
    setState(() => _sibuk = false);
    if (ok && (!lengkap || !namaTersedia)) {
      tampilkanPesan(
        context,
        !namaTersedia ? 'Berkas diunduh, tetapi nama peserta belum bisa dimuat.' : 'Berkas diunduh, tetapi sebagian pertemuan belum bisa dimuat.',
        galat: true,
      );
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Reset kunci percobaan

  Future<void> _reset(Pertemuan p) async {
    if (_sibuk) return;
    final uid = await tampilkanDialogReset(context, namaPertemuan: namaBaris(widget.program, p));
    if (uid == null || !mounted) return;
    setState(() => _sibuk = true);
    final n = await cobaAksi(context, () => ref.read(fungsiBimbelProvider).resetCoba(_pid, p.id, uid: uid.isEmpty ? null : uid));
    if (!mounted) return;
    setState(() => _sibuk = false);
    if (n != null) {
      tampilkanPesan(context, n == 0 ? 'Tidak ada kunci percobaan yang perlu direset.' : '$n kunci percobaan direset.');
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  Widget _saring() {
    final fase = {for (final p in widget.pertemuan) p.fase}.toList()..sort();
    final kelas = {for (final p in widget.pertemuan) p.kelas}.toList()..sort();
    final mapel = {for (final p in widget.pertemuan) p.mapel}.toList()..sort();
    Widget kolom(double lebar, Widget anak) => SizedBox(width: lebar, child: anak);
    return LayoutBuilder(
      builder: (context, c) {
        final lebar = c.maxWidth < 560 ? c.maxWidth : (c.maxWidth - 24) / 3;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            kolom(
              lebar,
              DropdownButtonFormField<int?>(
                key: ValueKey('saring-fase-$_fase'),
                isExpanded: true,
                initialValue: _fase,
                decoration: const InputDecoration(labelText: 'Fase'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Semua fase')),
                  for (final f in fase) DropdownMenuItem<int?>(value: f, child: Text('Fase $f', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _fase = v),
              ),
            ),
            kolom(
              lebar,
              DropdownButtonFormField<String?>(
                key: ValueKey('saring-kelas-$_kelas'),
                isExpanded: true,
                initialValue: _kelas,
                decoration: const InputDecoration(labelText: 'Kelas'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Semua kelas')),
                  for (final k in kelas) DropdownMenuItem<String?>(value: k, child: Text('Kelas $k', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _kelas = v),
              ),
            ),
            kolom(
              lebar,
              DropdownButtonFormField<String?>(
                key: ValueKey('saring-mapel-$_mapel'),
                isExpanded: true,
                initialValue: _mapel,
                decoration: const InputDecoration(labelText: 'Mapel'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Semua mapel')),
                  for (final m in mapel)
                    DropdownMenuItem<String?>(value: m, child: Text(widget.program.namaMapel(m), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _mapel = v),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tampil = _tampil;
    final maju = _maju;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Kehadiran per pertemuan', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text('Buka satu baris untuk melihat hitungannya, atau muat semuanya sekaligus.'),
        const SizedBox(height: 12),
        _saring(),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _sibuk || tampil.isEmpty ? null : _muatSemua,
              icon: const Icon(Icons.downloading),
              label: const Text('Muat hitungan'),
            ),
            OutlinedButton.icon(
              onPressed: _sibuk || tampil.isEmpty ? null : _eksporPertemuan,
              icon: const Icon(Icons.download),
              label: const Text('Ekspor CSV pertemuan'),
            ),
            OutlinedButton.icon(
              onPressed: _sibuk || tampil.isEmpty ? null : _eksporKehadiran,
              icon: const Icon(Icons.groups_outlined),
              label: const Text('Ekspor kehadiran'),
            ),
          ],
        ),
        if (maju != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: maju.total == 0 ? null : maju.selesai / maju.total),
                const SizedBox(height: 4),
                Text('Memuat hitungan: ${maju.selesai} dari ${maju.total} pertemuan'),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (tampil.isEmpty)
          const Kosong(ikon: Icons.filter_alt_off, judul: 'Tidak ada pertemuan yang cocok', pesan: 'Ubah penyaring fase, kelas, atau mapel.')
        else
          for (final p in tampil)
            BarisPertemuan(
              key: ValueKey('pertemuan-${p.id}'),
              program: widget.program,
              pertemuan: p,
              sekarang: widget.sekarang,
              muatan: _data[p.id],
              sibuk: _sibuk,
              padaBuka: () => _bukaBaris(p),
              padaMuatUlang: () => _muatSatu(p),
              padaReset: () => _reset(p),
              padaBukaQr: () => context.push(Rute.qrAbsen(_pid, p.id)),
            ),
      ],
    );
  }
}
