import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/umum.dart';
import 'langkah_info.dart';
import 'langkah_jadwal.dart';
import 'langkah_lanjutan.dart';
import 'langkah_pemantauan.dart';
import 'langkah_pendaftar.dart';
import 'langkah_pendaftaran.dart';
import 'langkah_penempatan.dart';
import 'langkah_peringkat.dart';
import 'langkah_poin.dart';
import 'langkah_struktur.dart';
import 'panel_kesiapan.dart';
import 'widget_program.dart';

class _DefLangkah {
  const _DefLangkah(this.id, this.label, this.ikon);

  final String id;
  final String label;
  final IconData ikon;
}

const _info = _DefLangkah('info', 'Info', Icons.info_outline);
const _struktur = _DefLangkah('struktur', 'Struktur', Icons.account_tree_outlined);
const _pendaftaran = _DefLangkah('pendaftaran', 'Pendaftaran', Icons.how_to_reg_outlined);
const _pendaftar = _DefLangkah('pendaftar', 'Pendaftar', Icons.groups_outlined);
const _penempatan = _DefLangkah('penempatan', 'Penempatan', Icons.grid_view);
const _jadwal = _DefLangkah('jadwal', 'Jadwal', Icons.calendar_month_outlined);
const _poin = _DefLangkah('poin', 'Poin', Icons.emoji_events_outlined);
const _pemantauan = _DefLangkah('pemantauan', 'Pemantauan', Icons.monitor_heart_outlined);
const _peringkat = _DefLangkah('peringkat', 'Peringkat', Icons.leaderboard_outlined);
const _lanjutan = _DefLangkah('lanjutan', 'Lanjutan', Icons.tune);

const List<_DefLangkah> _langkahBimbel = [_info, _struktur, _pendaftaran, _pendaftar, _penempatan, _jadwal, _poin, _pemantauan, _peringkat, _lanjutan];
const List<_DefLangkah> _langkahSeminar = [_info, _pendaftaran, _pendaftar, _lanjutan];

/// Editor satu program (rute `/admin/program/:id?tab=<langkah>`): kerangka dengan navigasi langkah, panel kesiapan,
/// penyimpanan per langkah, dan penjagaan perubahan yang belum disimpan.
class HalamanEditorProgram extends ConsumerStatefulWidget {
  const HalamanEditorProgram({super.key, required this.programId, this.tab});

  final String programId;

  /// Nama langkah dari query `tab`; tidak dikenal atau kosong berarti `info`.
  final String? tab;

  @override
  ConsumerState<HalamanEditorProgram> createState() => _HalamanEditorProgramState();
}

class _HalamanEditorProgramState extends ConsumerState<HalamanEditorProgram> {
  late String _langkah;
  late final PenandaSuntingan _penanda;
  bool _nilaiBerubah = false;

  bool get _berubah => _nilaiBerubah;

  /// Setiap perubahan tanda diteruskan ke penjaga rute (onExit di rute.dart), yang menahan Back peramban dan navigasi lain
  /// di luar tombol kembali halaman ini.
  set _berubah(bool nilai) {
    _nilaiBerubah = nilai;
    _penanda.atur(this, nilai);
  }

  /// Dinaikkan saat "Muat ulang" supaya langkah dibangun ulang dari data terbaru.
  int _versi = 0;

  /// Token konkurensi `simpan`: `diperbarui` program saat dimuat atau setelah simpanan sendiri. Berbeda dengan `diperbarui`
  /// terkini berarti orang lain mengubah program.
  int? _token;
  bool _tokenSiap = false;

  /// Baru menyimpan: ambil token dari kemunculan data berikutnya (itu hasil simpanan kita sendiri).
  bool _adopsi = false;
  bool _konflik = false;
  List<String> _peringatan = const [];

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    _langkah = widget.tab ?? 'info';
  }

  @override
  void dispose() {
    _penanda.lepas(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(HalamanEditorProgram lama) {
    super.didUpdateWidget(lama);
    if (lama.programId != widget.programId) {
      _berubah = false;
      _versi = 0;
      _tokenSiap = false;
      _adopsi = false;
      _konflik = false;
      _peringatan = const [];
      _langkah = widget.tab ?? 'info';
    } else if (lama.tab != widget.tab && widget.tab != null && widget.tab != _langkah) {
      _langkah = widget.tab!;
    }
  }

  List<_DefLangkah> _daftar(ProgramBimbel p) => p.bimbel ? _langkahBimbel : _langkahSeminar;

  String _langkahAktif(ProgramBimbel p) {
    final daftar = _daftar(p);
    return daftar.any((d) => d.id == _langkah) ? _langkah : 'info';
  }

  void _ke(String path) {
    final router = GoRouter.maybeOf(context);
    if (router != null) router.go(path);
  }

  Future<bool> _bolehBuang(String judul, String ya) async {
    if (!_berubah) return true;
    return konfirmasi(context, judul: judul, isi: 'Perubahan di langkah ini belum disimpan dan akan hilang.', ya: ya, bahaya: true);
  }

  Future<void> _pilih(ProgramBimbel p, String id) async {
    if (id == _langkahAktif(p) || !_daftar(p).any((d) => d.id == id)) return;
    if (!await _bolehBuang('Pindah langkah?', 'Buang dan pindah') || !mounted) return;
    setState(() {
      _langkah = id;
      _berubah = false;
      _peringatan = const [];
    });
    _ke('/admin/program/${widget.programId}?tab=$id');
  }

  Future<void> _kembali() async {
    if (!await _bolehBuang('Tinggalkan halaman?', 'Buang dan keluar') || !mounted) return;
    setState(() => _berubah = false);
    _ke('/admin/program');
  }

  Future<void> _muatUlang() async {
    if (!await _bolehBuang('Muat ulang program?', 'Buang dan muat ulang') || !mounted) return;
    setState(() {
      _versi++;
      _berubah = false;
      _konflik = false;
      _tokenSiap = false;
      _adopsi = false;
      _peringatan = const [];
    });
  }

  /// Kirim satu langkah ke `kelolaProgram.simpan` dengan token konkurensi. Null bila berhasil, selain itu pesan galat.
  Future<String?> _simpan(Map<String, Object?> perubahan, {String? konfirmasi, bool diam = false}) async {
    try {
      final hasil = await ref
          .read(fungsiBimbelProvider)
          .simpanProgram(programId: widget.programId, perubahan: perubahan, diperbaruiMs: _token, konfirmasi: konfirmasi);
      if (!mounted) return null;
      setState(() {
        _adopsi = true;
        _konflik = false;
        _peringatan = hasil.peringatan;
      });
      if (!diam) tampilkanPesan(context, 'Perubahan disimpan.');
      if (hasil.perluHitungUlang) _hitungUlang();
      return null;
    } catch (e) {
      final pesan = GalatBimbel.dari(e).pesan;
      if (mounted) {
        if (pesan == pesanKonflikSimpan) setState(() => _konflik = true);
        if (!diam) tampilkanPesan(context, pesan, galat: true);
      }
      return pesan;
    }
  }

  /// Nama tampil berubah: hitung ulang skor sampai selesai (kontrak bagian 8.3).
  Future<void> _hitungUlang() async {
    if (mounted) tampilkanPesan(context, 'Perubahan disimpan. Menghitung ulang nama di peringkat.');
    try {
      await ref.read(fungsiBimbelProvider).hitungUlangSkorSemua(widget.programId);
      if (mounted) tampilkanPesan(context, 'Nama di peringkat sudah diperbarui.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Perubahan tersimpan, tetapi peringkat belum dihitung ulang: ${GalatBimbel.dari(e).pesan}', galat: true);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  Widget _isi(ProgramBimbel p, String id) {
    final konteks = KonteksLangkah(
      program: p,
      bacaSaja: programBacaSaja(p),
      simpan: _simpan,
      padaBerubah: (b) {
        if (mounted && _berubah != b) setState(() => _berubah = b);
      },
    );
    final kunci = ValueKey('$id-$_versi');
    return switch (id) {
      'struktur' => LangkahStruktur(key: kunci, konteks: konteks),
      'pendaftaran' => LangkahPendaftaran(key: kunci, konteks: konteks),
      'jadwal' => LangkahJadwal(key: kunci, programId: p.id),
      'poin' => LangkahPoin(key: kunci, konteks: konteks),
      'lanjutan' => LangkahLanjutan(key: kunci, konteks: konteks),
      'pendaftar' => LangkahPendaftar(key: kunci, programId: p.id),
      'penempatan' => LangkahPenempatan(key: kunci, programId: p.id),
      'pemantauan' => LangkahPemantauan(key: kunci, programId: p.id),
      'peringkat' => LangkahPeringkat(key: kunci, programId: p.id),
      _ => LangkahInfo(key: kunci, konteks: konteks),
    };
  }

  Widget _navigasi(ProgramBimbel p, String aktif, {required bool rail}) {
    final daftar = _daftar(p);
    if (rail) {
      return SizedBox(
        width: 232,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (final d in daftar)
              ListTile(
                key: ValueKey('langkah-${d.id}'),
                selected: d.id == aktif,
                selectedTileColor: Warna.tintaMuda,
                leading: Icon(d.ikon),
                title: Text(d.label),
                onTap: () => _pilih(p, d.id),
              ),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          for (final d in daftar)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                key: ValueKey('langkah-${d.id}'),
                label: Text(d.label),
                avatar: Icon(d.ikon, size: 18),
                selected: d.id == aktif,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => _pilih(p, d.id),
              ),
            ),
        ],
      ),
    );
  }

  /// Header editor: status dan penanda "Belum disimpan", lalu spanduk dan panel kesiapan. [ringkas] (layar sempit saat keyboard
  /// terbuka) hanya menampilkan baris status: sisanya disembunyikan tetapi tetap hidup, jadi panel kesiapan tidak kehilangan
  /// keadaan buka-tutupnya dan datanya tidak dimuat ulang tiap keyboard muncul.
  Widget _bagianAtas(ProgramBimbel p, {required bool diubahLain, required bool ringkas}) {
    final selesai = p.status == StatusProgram.selesai;
    final dihapus = p.status == StatusProgram.dihapus;
    final bentrok = _konflik || diubahLain;
    return Lebar(
      maks: 1100,
      padding: ringkas ? const EdgeInsets.fromLTRB(16, 4, 16, 4) : const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              LabelStatusProgram(p.status),
              Label(p.jenis.label, warna: Warna.tintaTua),
              if (p.uji) const Label('Uji', warna: Warna.raguTeks),
              if (_berubah)
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.edit_note, size: 20, color: Warna.raguTeks),
                    SizedBox(width: 4),
                    Flexible(child: Text('Belum disimpan', style: TextStyle(color: Warna.raguTeks, fontWeight: FontWeight.w600))),
                  ],
                ),
            ],
          ),
          Offstage(
            offstage: ringkas,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (selesai || dihapus) ...[
                  const SizedBox(height: 8),
                  SpandukPesan(
                    ikon: Icons.lock_outline,
                    pesan: selesai ? 'Program ini sudah selesai dan tidak bisa diubah lagi. Semua isian hanya bisa dibaca.' : 'Program sedang dihapus. Isian tidak bisa diubah.',
                  ),
                ],
                if (bentrok) ...[
                  const SizedBox(height: 8),
                  SpandukPesan(
                    ikon: Icons.sync_problem,
                    warna: Warna.salah,
                    pesan: _konflik ? pesanKonflikSimpan : 'Program ini baru saja diubah orang lain. Muat ulang untuk melihat versi terbaru.',
                    aksi: OutlinedButton.icon(onPressed: _muatUlang, icon: const Icon(Icons.refresh), label: const Text('Muat ulang')),
                  ),
                ],
                if (_peringatan.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SpandukPesan(
                    ikon: Icons.warning_amber_rounded,
                    warna: Warna.raguTeks,
                    pesan: 'Tersimpan, dengan catatan dari server:\n${_peringatan.map((e) => '• $e').join('\n')}',
                    aksi: TextButton(onPressed: () => setState(() => _peringatan = const []), child: const Text('Tutup catatan')),
                  ),
                ],
                if (!selesai && !dihapus) PanelKesiapan(programId: p.id, padaLangkah: (l) => _pilih(p, l)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kerangka(ProgramBimbel p) {
    // Token: diambil saat pertama dimuat, dan setelah simpanan sendiri bila data berikutnya sudah masuk.
    if (!_tokenSiap) {
      _token = p.tokenKonkurensi;
      _tokenSiap = true;
    } else if (_adopsi && p.tokenKonkurensi != _token) {
      _token = p.tokenKonkurensi;
      _adopsi = false;
    }
    final diubahLain = !_adopsi && p.tokenKonkurensi != _token;
    final aktif = _langkahAktif(p);
    final ukuran = MediaQuery.sizeOf(context);
    final lebar = ukuran.width >= 900;
    // Body Scaffold mengecil saat keyboard layar terbuka, tetapi MediaQuery.sizeOf tidak. Di ponsel header yang tinggi
    // (spanduk dan panel kesiapan) menghabiskan ruang isian, jadi saat mengetik header diciutkan ke baris status dan batas
    // tingginya dihitung dari ruang yang tersisa di atas keyboard.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final ringkas = !lebar && keyboard > 0;
    final tinggiHeaderMaks = (ukuran.height - keyboard) * (ringkas ? 0.2 : 0.4);
    final isi = _isi(p, aktif);
    return PopScope(
      canPop: !_berubah,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _kembali();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _kembali),
          title: Text(p.judul.isEmpty ? '(tanpa judul)' : p.judul, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              tooltip: 'Lihat sebagai siswa',
              onPressed: () {
                final router = GoRouter.maybeOf(context);
                if (router != null) router.push('/program/${p.id}');
              },
              icon: const Icon(Icons.visibility_outlined),
            ),
            const MenuAkun(),
          ],
        ),
        body: Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: tinggiHeaderMaks),
              child: SingleChildScrollView(child: _bagianAtas(p, diubahLain: diubahLain, ringkas: ringkas)),
            ),
            if (!lebar) _navigasi(p, aktif, rail: false),
            const Divider(height: 1),
            Expanded(
              child: lebar
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _navigasi(p, aktif, rail: true),
                        const VerticalDivider(width: 1),
                        Expanded(child: isi),
                      ],
                    )
                  : isi,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programBimbelProvider(widget.programId));
    return program.when(
      loading: () => Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: () => _ke('/admin/program'))),
        body: const Memuat(pesan: 'Memuat program'),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: () => _ke('/admin/program'))),
        body: PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(widget.programId))),
      ),
      data: (p) {
        if (p == null) {
          return Scaffold(
            appBar: AppBar(leading: BackButton(onPressed: () => _ke('/admin/program'))),
            body: const PesanGalat('Program tidak ditemukan.'),
          );
        }
        return _kerangka(p);
      },
    );
  }
}
