import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../data/bimbel/kontrak.dart' show Kontrak;
import '../../../../data/bimbel/model_anggota.dart' show PendaftarProgram;
import '../../../../data/bimbel/model_kelas.dart';
import '../../../../data/bimbel/model_presensi.dart' show Absen, Skor;
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../rute_bimbel/rute_path.dart';
import '../../../../widget/bimbel/bersama/komponen_umum.dart' show BarisFilter;
import '../../../../widget/umum.dart';
import '../pendaftar/saring.dart' show IdentitasPeserta, identitasPeserta;
import '../widget_program.dart' show cobaAksi;
import 'baris_pertemuan.dart';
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

/// Isi kolom "Nama di papan" untuk yang pernah hadir tetapi pendaftarannya tidak lagi diterima, sama dengan tandanya di layar QR.
const String _labelBukanPeserta = 'Bukan peserta lagi';

/// Berapa kegagalan beruntun yang menghentikan "Muat hitungan" (biasanya izin atau jaringan; tidak perlu menunggu 42 kali).
const int _gagalBeruntunMaks = 3;

/// Tabel kehadiran per pertemuan, yang berlangsung dan hari ini di atas ([urutkanPemantauan]). Hitungan dibaca SATU KALI per
/// pertemuan (bukan stream), berurutan, baik saat barisnya dibuka maupun lewat "Muat hitungan" untuk semua pertemuan yang tampil.
///
/// Saringan fase dimulai di fase yang mencakup hari ini (tanggal WIB dari [sekarang], jam server) bila fase itu punya
/// pertemuan; selain itu semua fase. Pilihan admin sesudahnya tidak ditimpa.
class TabelKehadiran extends ConsumerStatefulWidget {
  const TabelKehadiran({super.key, required this.program, required this.pertemuan, required this.sekarang, required this.adaMeet});

  final ProgramBimbel program;
  final List<Pertemuan> pertemuan;
  final DateTime sekarang;

  /// Id pertemuan yang tautan Meet-nya terisi; null bila belum terbaca atau programnya sudah berakhir.
  final Set<String>? adaMeet;

  @override
  ConsumerState<TabelKehadiran> createState() => _TabelKehadiranState();
}

class _TabelKehadiranState extends ConsumerState<TabelKehadiran> {
  final Map<String, MuatanHitungan> _data = {};
  late int? _fase = _faseAwal();
  String? _kelas;
  String? _mapel;

  /// Hanya yang belum lengkap ([kurangPertemuan]).
  bool _hanyaKurang = false;

  /// "Muat hitungan", ekspor, atau reset sedang berjalan.
  bool _sibuk = false;
  ({int selesai, int total})? _maju;

  /// Berhenti menunggu kepulangan dari layar QR ([_bukaQr]); null bila tidak ada yang ditunggu.
  VoidCallback? _berhentiMenungguQr;

  @override
  void dispose() {
    _berhentiMenungguQr?.call();
    super.dispose();
  }

  String get _pid => widget.program.id;

  /// Fase hari ini (WIB) bila punya pertemuan di tabel ini; null = semua fase.
  int? _faseAwal() {
    final no = widget.program.faseBerjalan(widget.sekarang)?.no;
    return no != null && widget.pertemuan.any((p) => p.fase == no) ? no : null;
  }

  /// Yang cocok dengan filter fase, kelas, dan mapel.
  List<Pertemuan> get _tersaring => [
    for (final p in widget.pertemuan)
      if ((_fase == null || p.fase == _fase) && (_kelas == null || p.kelas == _kelas) && (_mapel == null || p.mapel == _mapel)) p,
  ];

  List<String> _kurang(Pertemuan p) =>
      kurangPertemuan(p, adaMeet: widget.adaMeet, sekarang: widget.sekarang, rekamanDiturunkan: widget.program.rekamanDiturunkan != null);

  List<Pertemuan> get _tampil =>
      urutkanPemantauan([for (final p in _tersaring) if (!_hanyaKurang || _kurang(p).isNotEmpty) p], widget.program, widget.sekarang);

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

  /// Baca berurutan semua pertemuan di [daftar], juga yang sudah terbaca: tab ini bisa terbuka seharian, dan ekspor tidak boleh
  /// diam-diam memakai hitungan pagi. Yang belum mulai dan sudah terbaca dilewati. Berhenti setelah beberapa kegagalan beruntun.
  /// Mengembalikan true bila semuanya terbaca.
  Future<bool> _pastikanTermuat(List<Pertemuan> daftar) async {
    final sekarang = ref.read(jamServerProvider).sekarang();
    final perlu = [
      for (final p in daftar)
        if (_data[p.id] is! MuatanSiap || (p.mulai != null && sekarang.isAfter(p.mulai!.subtract(const Duration(minutes: Kontrak.batasBukaAbsenSebelumMenit))))) p,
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
    final daftar = urutkanWaktu(_tampil, widget.program);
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

  /// Nama di papan dan pengenal peserta di [absen]. Yang pernah hadir lalu ditolak atau dikembalikan ke Menunggu tetap punya pengenal
  /// (A-217): skornya sudah dihapus, jadi di kolom Nama di papan tertulis [_labelBukanPeserta]. Pendaftar yang ditolak hanya dibaca bila
  /// masih ada yang belum dikenal. `lengkap` false bila salah satunya gagal dibaca; isinya lalu kosong.
  Future<({Map<String, String> papan, Map<String, IdentitasPeserta> identitas, bool lengkap})> _bacaNama(Iterable<Absen> absen) async {
    final repo = ref.read(repoBimbelProvider);
    Future<List<T>?> coba<T>(Future<List<T>> bacaan) => bacaan.timeout(_batasBaca).then<List<T>?>((v) => v, onError: (_) => null);
    final (skor, aktif) = await (coba(repo.ambilPeringkat(_pid)), coba(repo.ambilPendaftarProgram(_pid))).wait;
    final dikenal = {for (final d in aktif ?? const <PendaftarProgram>[]) d.uid};
    final perluDitolak = mounted && aktif != null && absen.any((a) => !a.uji && !dikenal.contains(a.uid));
    final ditolak = perluDitolak ? await coba(_bacaSekali(ref.read(pembacaPendaftarDitolakProvider).pantau(_pid), _batasBaca)) : const <PendaftarProgram>[];
    final pendaftar = [...?aktif, ...?ditolak];
    return (
      papan: {
        for (final s in skor ?? const <Skor>[]) s.uid: s.nama,
        for (final d in pendaftar)
          if (!d.diterima) d.uid: _labelBukanPeserta,
      },
      identitas: identitasPeserta(pendaftar, semuaStatus: true),
      lengkap: skor != null && aktif != null && ditolak != null,
    );
  }

  Future<void> _eksporKehadiran() async {
    if (_sibuk) return;
    final daftar = urutkanWaktu(_tampil, widget.program);
    setState(() => _sibuk = true);
    final lengkap = await _pastikanTermuat(daftar);
    if (!mounted) return;
    final absen = {
      for (final p in daftar)
        if (_data[p.id] case MuatanSiap(absen: final daftarAbsen)) p.id: daftarAbsen,
    };
    if (absen.values.every((a) => a.isEmpty)) {
      setState(() => _sibuk = false);
      tampilkanPesan(context, 'Belum ada kehadiran untuk diunduh.', galat: !lengkap);
      return;
    }
    final nama = await _bacaNama(absen.values.expand((a) => a));
    if (!mounted) return;
    final isi = csvKehadiranPeserta(widget.program, daftar, absen, namaPapan: nama.papan, identitas: nama.identitas);
    final ok = await unduhCsv(context, ref, 'kehadiran-${namaBerkasAman(widget.program.judul)}.csv', isi);
    if (!mounted) return;
    setState(() => _sibuk = false);
    if (ok && (!lengkap || !nama.lengkap)) {
      tampilkanPesan(context, nama.lengkap ? 'Berkas diunduh, tetapi sebagian pertemuan belum bisa dimuat.' : pesanNamaBelumDimuat, galat: true);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Layar QR dan reset kunci percobaan

  /// Sepulang dari layar QR kehadirannya bisa sudah berubah, jadi hitungan yang sudah tampil dibaca lagi. Yang didengar alamat yang
  /// tampil, bukan hasil `push`: hasil itu tidak pernah tiba bila adminnya kembali lewat tombol Back browser (A-217).
  void _bukaQr(Pertemuan p) {
    final router = GoRouter.of(context);
    final alamat = Rute.qrAbsen(_pid, p.id);
    var terbuka = false;
    void periksa() {
      if (router.state.uri.path == alamat) {
        terbuka = true;
      } else if (terbuka) {
        _berhentiMenungguQr?.call();
        // Tidak langsung: router bisa memberi tahu di tengah pembangunan layar.
        scheduleMicrotask(() {
          if (mounted && _data[p.id] is MuatanSiap) unawaited(_muatSatu(p));
        });
      }
    }

    _berhentiMenungguQr?.call();
    router.routerDelegate.addListener(periksa);
    _berhentiMenungguQr = () {
      router.routerDelegate.removeListener(periksa);
      _berhentiMenungguQr = null;
    };
    router.push<void>(alamat);
  }

  Future<void> _reset(Pertemuan p) async {
    if (_sibuk) return;
    final ya = await konfirmasi(
      context,
      judul: 'Reset kunci percobaan?',
      isi: '${namaBaris(widget.program, p)}. Semua peserta yang terkunci karena terlalu banyak salah memasukkan kode bisa langsung mencoba lagi.',
      ya: 'Reset kunci',
    );
    if (!ya || !mounted) return;
    setState(() => _sibuk = true);
    final n = await cobaAksi(context, () => ref.read(fungsiBimbelProvider).resetCoba(_pid, p.id));
    if (!mounted) return;
    setState(() => _sibuk = false);
    if (n != null) {
      // Tanpa jumlah: server juga menghitung peserta yang salah memasukkan kode tetapi belum terkunci.
      tampilkanPesan(context, n == 0 ? 'Tidak ada kunci percobaan yang perlu direset.' : 'Kunci percobaan direset. Peserta yang terkunci bisa mencoba lagi.');
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  Widget _saring() {
    final fase = {for (final p in widget.pertemuan) p.fase}.toList()..sort();
    final hariIni = widget.program.faseBerjalan(widget.sekarang)?.no;
    final kelas = {for (final p in widget.pertemuan) p.kelas}.toList()..sort();
    final adaMapel = {for (final p in widget.pertemuan) p.mapel};
    final mapel = {for (final m in widget.program.mapel) if (adaMapel.contains(m.id)) m.id, ...adaMapel};
    return BarisFilter(
      anak: [
        DropdownButtonFormField<int?>(
          style: Theme.of(context).textTheme.bodyLarge,
          key: ValueKey('saring-fase-$_fase'),
          isExpanded: true,
          initialValue: _fase,
          decoration: const InputDecoration(labelText: 'Fase'),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('Semua fase')),
            for (final f in fase)
              DropdownMenuItem<int?>(value: f, child: Text(f == hariIni ? 'Fase $f (hari ini)' : 'Fase $f', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _fase = v),
        ),
        DropdownButtonFormField<String?>(
          style: Theme.of(context).textTheme.bodyLarge,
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
        DropdownButtonFormField<String?>(
          style: Theme.of(context).textTheme.bodyLarge,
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
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tampil = _tampil;
    final jumlahKurang = _tersaring.where((p) => _kurang(p).isNotEmpty).length;
    final maju = _maju;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text('Kehadiran per pertemuan', style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: Jarak.s1),
        Text('Buka satu baris untuk melihat hitungannya, atau muat semuanya sekaligus.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
        const SizedBox(height: Jarak.s3),
        _saring(),
        const SizedBox(height: Jarak.s2),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilterChip(
            label: Text('Belum lengkap ($jumlahKurang)'),
            selected: _hanyaKurang,
            onSelected: (v) => setState(() => _hanyaKurang = v),
          ),
        ),
        const SizedBox(height: Jarak.s2),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            FilledButton.icon(
              onPressed: _sibuk || tampil.isEmpty ? null : _muatSemua,
              icon: const Icon(Icons.downloading),
              label: const Text('Muat hitungan'),
            ),
            OutlinedButton.icon(
              onPressed: _sibuk || tampil.isEmpty ? null : _eksporPertemuan,
              icon: const Icon(Icons.download),
              label: const Text('Unduh CSV pertemuan'),
            ),
            OutlinedButton.icon(
              onPressed: _sibuk || tampil.isEmpty ? null : _eksporKehadiran,
              icon: const Icon(Icons.groups_outlined),
              label: const Text('Unduh CSV kehadiran'),
            ),
          ],
        ),
        if (maju != null) ...[
          const SizedBox(height: Jarak.s3),
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: maju.total == 0 ? null : maju.selesai / maju.total),
                const SizedBox(height: Jarak.s1),
                Text('Memuat hitungan: ${maju.selesai} dari ${maju.total} pertemuan'),
              ],
            ),
          ),
        ],
        const SizedBox(height: Jarak.s3),
        if (tampil.isEmpty)
          Kosong(
            ikon: Icons.filter_alt_off,
            judul: 'Tidak ada pertemuan yang cocok',
            pesan: _hanyaKurang ? 'Matikan filter Belum lengkap, atau ubah filter fase, kelas, atau mapel.' : 'Ubah filter fase, kelas, atau mapel.',
          )
        else
          for (final p in tampil)
            BarisPertemuan(
              key: ValueKey('pertemuan-${p.id}'),
              program: widget.program,
              pertemuan: p,
              sekarang: widget.sekarang,
              kurang: _kurang(p),
              muatan: _data[p.id],
              sibuk: _sibuk,
              padaBuka: () => _bukaBaris(p),
              padaMuatUlang: () => _muatSatu(p),
              padaReset: () => _reset(p),
              padaBukaQr: () => _bukaQr(p),
              padaLihat: () => context.push(Rute.pertemuan(_pid, p.id)),
              padaKelolaMateri: () => context.push(Rute.kelolaMateri(_pid, p.id)),
            ),
      ],
    );
  }
}
