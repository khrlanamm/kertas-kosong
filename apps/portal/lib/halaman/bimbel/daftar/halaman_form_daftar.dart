import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show Pengguna, StatusPendaftar;
import '../../../data/providers.dart' show authProvider, penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/draf_form.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/konten.dart';
import '../../../widget/umum.dart';
import 'form/bagian_data.dart';
import 'form/bagian_foto.dart';
import 'form/bagian_persetujuan.dart';
import 'form/isian_form.dart';
import 'form/kartu_status.dart';
import 'form/layar_sukses.dart';
import 'form/penyedia_daftar.dart';

/// Formulir pendaftaran (rute /program/:id/daftar/:peran): satu widget dengan bagian per peran (peserta, tentor,
/// fasilitator) dan bentuk lama untuk seminar. Mode ubah bila akun sudah mendaftar: judul "Perbarui pendaftaran", foto
/// opsional, tombol "Simpan perubahan". Pendaftaran yang ditolak hanya menampilkan alasannya.
class HalamanFormDaftar extends ConsumerWidget {
  const HalamanFormDaftar({super.key, required this.programId, required this.peran});

  final String programId;
  final String peran;

  void _kembali(BuildContext context) => context.canPop() ? context.pop() : context.go(Rute.program(programId));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    AppBar bar(String judul) => AppBar(leading: BackButton(onPressed: () => _kembali(context)), title: Text(judul), actions: const [MenuAkun()]);
    Widget halaman(String judul, Widget isi) => Scaffold(appBar: bar(judul), body: isi);
    Widget kartu(Widget kosong) => ListView(children: [Lebar(maks: 640, child: kosong)]);

    final dikenal = PeranProgram.dariTepat(peran);
    if (dikenal == null) {
      return halaman(
        'Daftar',
        kartu(
          Kosong(
            ikon: Icons.help_outline,
            judul: 'Peran tidak dikenal',
            pesan: 'Peran yang kamu buka tidak ada. Pilih program dan peran dari daftar.',
            aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat semua program')),
          ),
        ),
      );
    }

    final program = ref.watch(programBimbelProvider(programId));
    return program.when(
      loading: () => halaman('Daftar', const Memuat(pesan: 'Memuat formulir')),
      error: (e, _) => programTakTerbaca(e)
          ? halaman('Daftar', kartu(_programTidakAda(context)))
          : halaman('Daftar', PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(programId)))),
      data: (p) {
        if (p == null) return halaman('Daftar', kartu(_programTidakAda(context)));
        final saya = ref.watch(pendaftarSayaProvider(programId));
        final profil = ref.watch(penggunaProvider);
        if (saya.hasError && !saya.hasValue) {
          return halaman('Daftar', PesanGalat(GalatBimbel.dari(saya.error!).pesan, ulangi: () => ref.invalidate(pendaftarSayaProvider(programId))));
        }
        if (saya.isLoading || (profil.isLoading && !profil.hasValue)) return halaman('Daftar', const Memuat(pesan: 'Memuat formulir'));
        final user = ref.watch(authProvider).value;
        return _FormDaftarIsi(
          key: ValueKey('form-$programId-${dikenal.nilai}'),
          program: p,
          peran: dikenal,
          saya: saya.value,
          profil: profil.value,
          uid: user?.uid ?? '',
          email: user?.email ?? profil.value?.email ?? '',
        );
      },
    );
  }

  Widget _programTidakAda(BuildContext context) => Kosong(
    ikon: Icons.search_off,
    judul: 'Program tidak ditemukan',
    pesan: 'Program ini tidak ada atau belum dibuka.',
    aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program lain')),
  );
}

class _FormDaftarIsi extends ConsumerStatefulWidget {
  const _FormDaftarIsi({super.key, required this.program, required this.peran, required this.saya, required this.profil, required this.uid, required this.email});

  final ProgramBimbel program;
  final PeranProgram peran;
  final PendaftarProgram? saya;
  final Pengguna? profil;
  final String uid;
  final String email;

  @override
  ConsumerState<_FormDaftarIsi> createState() => _FormDaftarIsiState();
}

class _FormDaftarIsiState extends ConsumerState<_FormDaftarIsi> {
  final _form = GlobalKey<FormState>();
  late final IsianForm _isian;

  /// Ditetapkan sekali saat dibuka: pendaftaran yang baru terkirim tidak mengubah judul layar menjadi "Perbarui".
  late final bool _ubah;
  late final bool _seminar;
  late final String _kunciDraf;

  bool _sibuk = false;

  /// Ada draf tersimpan di browser untuk formulir ini (dipulihkan saat dibuka, atau baru diketik). Catatan dan tombol
  /// "Hapus draf" tampil selama ini true.
  bool _adaDraf = false;

  /// Draf itu sudah ada sebelum formulir dibuka dan isinya dipulihkan.
  bool _drafDipulihkan = false;
  List<String> _ringkasan = const [];
  String? _galatServer;
  StatusPendaftar? _hasil;

  ProgramBimbel get _program => widget.program;

  @override
  void initState() {
    super.initState();
    final saya = widget.saya;
    _seminar = !_program.bimbel;
    _ubah = saya != null && saya.status != StatusPendaftar.ditolak && (_seminar || saya.peran == widget.peran);
    _isian = IsianForm(peran: widget.peran, seminar: _seminar, sekarang: () => ref.read(jamServerProvider).sekarang());
    _isian.pertanyaan = _program.aturan(widget.peran).pertanyaan;
    _isian.fotoWajib = !_seminar && !_ubah;

    final profil = widget.profil;
    if (profil != null) _isian.isiDariProfil(profil);
    if (_ubah && saya != null) _isian.isiDariPendaftar(saya);

    _kunciDraf = kunciDrafForm(uid: widget.uid, programId: _program.id, peran: widget.peran.nilai);
    final draf = bacaDrafForm(ref.read(penyimpanDrafProvider), _kunciDraf, sekarang: _sekarang);
    if (draf != null && _isian.daripadaDraf(draf)) {
      _drafDipulihkan = true;
      _adaDraf = true;
      _isian.pilihanMapel.removeWhere((id) => _program.mapelId(id) == null);
    }

    _isian.mulaiPantau();
    _isian.addListener(_berubah);
  }

  /// Jam server: stempel dan umur draf memakai jam yang sama dengan hitungan usia di formulir.
  DateTime get _sekarang => ref.read(jamServerProvider).sekarang();

  void _berubah() {
    if (!mounted) return;
    if (_hasil == null) _adaDraf = tulisDrafForm(ref.read(penyimpanDrafProvider), _kunciDraf, _isian.keDraf(), sekarang: _sekarang);
    setState(() {});
  }

  @override
  void dispose() {
    _isian.removeListener(_berubah);
    _isian.dispose();
    super.dispose();
  }

  void _hapusDraf() {
    hapusDrafForm(ref.read(penyimpanDrafProvider), _kunciDraf);
    setState(() {
      _adaDraf = false;
      _drafDipulihkan = false;
    });
    tampilkanPesan(context, 'Draf dihapus dari browser ini.');
  }

  Future<void> _kirim() async {
    if (_sibuk) return;
    _isian.pertanyaan = _program.aturan(widget.peran).pertanyaan;
    final okForm = _form.currentState?.validate() ?? false;
    final ringkasan = _isian.ringkasanGalat();
    if (!okForm || ringkasan.isNotEmpty) {
      setState(() {
        _ringkasan = ringkasan;
        _galatServer = null;
      });
      return;
    }
    setState(() {
      _ringkasan = const [];
      _galatServer = null;
      _sibuk = true;
    });
    final fungsi = ref.read(fungsiBimbelProvider);
    try {
      final StatusPendaftar status;
      if (_seminar) {
        status = await fungsi.daftarProgramPeta(programId: _program.id, peran: PeranProgram.peserta, data: _isian.buatSeminar());
      } else if (_isian.staf) {
        status = await fungsi.daftarProgram(programId: _program.id, data: _isian.buatStaf(), foto: _isian.foto);
      } else {
        status = await fungsi.daftarProgram(programId: _program.id, data: _isian.buatPeserta(), foto: _isian.foto);
      }
      hapusDrafForm(ref.read(penyimpanDrafProvider), _kunciDraf);
      _adaDraf = false;
      if (mounted) setState(() => _hasil = status);
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      if (mounted) {
        setState(() => _galatServer = galat.pesan);
        tampilkanPesan(context, galat.pesan, galat: true);
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  String get _judul => _ubah ? 'Perbarui pendaftaran' : (_seminar ? 'Daftar seminar' : 'Daftar sebagai ${widget.peran.label}');

  void _kembali() => context.canPop() ? context.pop() : context.go(Rute.program(_program.id));

  Widget _kerangka(String judul, Widget isi) => Scaffold(
    appBar: AppBar(leading: BackButton(onPressed: _kembali), title: Text(judul), actions: const [MenuAkun()]),
    body: isi,
  );

  /// Keadaan yang menghalangi pengisian formulir, atau null bila formulir boleh tampil.
  Widget? _halangan(BuildContext context, DateTime sekarang) {
    final p = _program;
    final saya = widget.saya;
    final peran = widget.peran;
    final nama = peran.label.toLowerCase();
    Widget blok(String judul, String pesan, {List<Widget> aksi = const []}) => _Blok(judul: judul, pesan: pesan, aksi: aksi);
    final keProgram = OutlinedButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program lain'));
    final keBeranda = FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda'));

    if (_seminar && peran != PeranProgram.peserta) {
      return blok('Seminar hanya untuk peserta', 'Seminar tidak membuka pendaftaran $nama.', aksi: [keProgram]);
    }
    if (saya != null && !_seminar && saya.peran != peran) {
      return blok(
        'Kamu sudah mendaftar sebagai ${saya.peran.label.toLowerCase()}',
        'Satu akun hanya bisa mendaftar dengan satu peran di program ini. Untuk mengubahnya, hubungi panitia.',
        aksi: [keBeranda],
      );
    }
    if (saya != null && saya.status == StatusPendaftar.ditolak) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(p.judul, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          KartuStatusDaftar(saya: saya, jenis: p.jenis),
          const SizedBox(height: 16),
          Align(alignment: Alignment.centerLeft, child: keProgram),
        ],
      );
    }
    if (!(p.terbit && p.aktif(sekarang))) {
      return blok('Pendaftaran sudah ditutup', 'Program ini sudah tidak membuka pendaftaran.', aksi: [keProgram]);
    }
    final keadaan = keadaanPeran(p, peran, sekarang);
    if (keadaan == KeadaanPeran.belumBuka || keadaan == KeadaanPeran.belumDiatur) {
      return blok(
        'Pendaftaran $nama belum dibuka',
        keadaan == KeadaanPeran.belumBuka ? 'Pendaftaran dibuka ${formatTanggalSingkat(p.aturan(peran).buka!)}.' : 'Pantau Instagram kami untuk kabar terbaru.',
        aksi: [keProgram],
      );
    }
    if (keadaan == KeadaanPeran.ditutup) {
      return blok(
        'Pendaftaran $nama sudah ditutup',
        saya == null ? 'Kamu tidak bisa mendaftar lagi untuk peran ini.' : 'Data pendaftaranmu tidak bisa diubah lagi. Hubungi panitia bila ada yang perlu diperbaiki.',
        aksi: [if (saya != null) keBeranda, keProgram],
      );
    }
    if (keadaan == KeadaanPeran.penuh && saya == null) {
      return blok('Kuota pendaftaran sudah penuh.', 'Kuota $nama di program ini sudah terisi semua. Lihat program lain yang masih dibuka.', aksi: [keProgram]);
    }
    return null;
  }

  Widget _bannerGalat(BuildContext context, String pesan) {
    final kecil = pesan.toLowerCase();
    final Widget? aksi = kecil.contains('program lain') || kecil.contains('sudah mendaftar sebagai') || kecil.contains('tidak diterima')
        ? FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda'))
        : (kecil.contains('kuota') ? OutlinedButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program lain')) : null);
    return Card(
      key: const ValueKey('galat-server'),
      color: Color.alphaBlend(Warna.salah.withValues(alpha: 0.07), Colors.white),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, color: Warna.salah, semanticLabel: 'Galat'),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(pesan, style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (aksi != null) ...[const SizedBox(height: 12), aksi],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ringkasanGalat(List<String> galat) => Card(
    key: const ValueKey('ringkasan-galat'),
    color: Color.alphaBlend(Warna.salah.withValues(alpha: 0.07), Colors.white),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              galat.length == 1 ? 'Ada 1 isian yang perlu diperbaiki:' : 'Ada ${galat.length} isian yang perlu diperbaiki:',
              style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.salah),
            ),
          ),
          const SizedBox(height: 8),
          for (final g in galat)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [const Text('• '), Expanded(child: Text(g))],
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = _program;
    final sekarang = ref.read(jamServerProvider).sekarang();
    final hasil = _hasil;
    if (hasil != null) {
      return _kerangka(
        _ubah ? 'Perubahan tersimpan' : 'Pendaftaran terkirim',
        SingleChildScrollView(
          child: LayarSukses(
            status: hasil,
            ubah: _ubah,
            seminar: _seminar,
            padaLanjut: () => _seminar ? context.go(Rute.program(p.id)) : context.go(Rute.beranda),
          ),
        ),
      );
    }

    final halangan = _halangan(context, sekarang);
    if (halangan != null) return _kerangka(_judul, SingleChildScrollView(child: Lebar(maks: 640, child: halangan)));

    final aturan = p.aturan(widget.peran);
    final tema = Theme.of(context);
    final nonaktif = _sibuk;
    final saya = widget.saya;
    return _kerangka(
      _judul,
      SingleChildScrollView(
        child: Lebar(
          maks: 760,
          child: Form(
            key: _form,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(p.judul, style: tema.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  _seminar
                      ? 'Pendaftaran seminar. ${teksKeadaanPeran(p, PeranProgram.peserta, sekarang)}'
                      : 'Peran: ${widget.peran.label}. ${teksKeadaanPeran(p, widget.peran, sekarang)}',
                ),
                if (aturan.info.trim().isNotEmpty) ...[const SizedBox(height: 12), Konten(aturan.info)],
                if (_ubah && saya != null) ...[const SizedBox(height: 16), KartuStatusDaftar(saya: saya, jenis: p.jenis)],
                const SizedBox(height: 12),
                const Text('Data diisi otomatis dari profil atau pendaftaran sebelumnya. Periksa dan lengkapi sebelum mengirim.'),
                if (_adaDraf) ...[
                  const SizedBox(height: 12),
                  Card(
                    key: const ValueKey('banner-draf'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _drafDipulihkan ? 'Isian terakhirmu dipulihkan dari draf di browser ini.' : 'Draf disimpan di browser ini.',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Hapus draf bila kamu memakai komputer bersama. Draf juga hilang saat kamu keluar dari akun, dan otomatis setelah ${umurDrafMaks.inDays} hari.',
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(onPressed: nonaktif ? null : _hapusDraf, child: const Text('Hapus draf')),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (!_seminar) BagianFoto(isian: _isian, ubah: _ubah, nonaktif: nonaktif),
                BagianDataDiri(isian: _isian, email: widget.email, nonaktif: nonaktif),
                if (_isian.peserta || _seminar) BagianSekolahMinat(isian: _isian, nonaktif: nonaktif),
                if (_isian.peserta) ...[
                  BagianPelengkap(isian: _isian, nonaktif: nonaktif),
                  BagianWali(isian: _isian, nonaktif: nonaktif),
                  BagianMotivasi(isian: _isian, nonaktif: nonaktif),
                ],
                if (_isian.staf) BagianStaf(isian: _isian, program: p, nonaktif: nonaktif),
                if (!_seminar) BagianTambahan(isian: _isian, pertanyaan: aturan.pertanyaan, nonaktif: nonaktif),
                if (!_seminar) BagianPersetujuan(isian: _isian, tampilNama: p.tampilNama, nonaktif: nonaktif),
                const SizedBox(height: 24),
                if (_ringkasan.isNotEmpty) ...[_ringkasanGalat(_ringkasan), const SizedBox(height: 12)],
                if (_galatServer != null) ...[_bannerGalat(context, _galatServer!), const SizedBox(height: 12)],
                FilledButton(
                  key: const ValueKey('tombol-kirim'),
                  onPressed: _sibuk ? null : _kirim,
                  child: _sibuk
                      ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 12), Text('Mengirim')],
                        )
                      : Text(_ubah ? 'Simpan perubahan' : (_seminar ? 'Daftar seminar' : 'Kirim pendaftaran')),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu penghalang: alasan formulir tidak ditampilkan, dengan tindakan lanjutan.
class _Blok extends StatelessWidget {
  const _Blok({required this.judul, required this.pesan, required this.aksi});

  final String judul;
  final String pesan;
  final List<Widget> aksi;

  @override
  Widget build(BuildContext context) => Card(
    key: const ValueKey('blok-form'),
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.info_outline, size: 40, color: Warna.tinta),
          const SizedBox(height: 12),
          Text(judul, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(pesan, textAlign: TextAlign.center),
          if (aksi.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: aksi),
          ],
        ],
      ),
    ),
  );
}
