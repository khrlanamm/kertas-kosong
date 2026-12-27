import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show Pengguna, StatusPendaftar;
import '../../../data/providers.dart' show AkunIni, authProvider, penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../rute_bimbel/tentukan_redirect.dart' show layak;
import '../../../tema.dart';
import '../../../util/bimbel/draf_form.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/kepala_halaman.dart';
import '../../../widget/konten.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/tautan_instagram.dart';
import '../../../widget/umum.dart';
import 'form/bagian_data.dart';
import 'form/bagian_persetujuan.dart';
import 'form/bagian_pertanyaan.dart';
import 'form/isian_form.dart';
import 'form/kartu_status.dart';
import 'form/kolom.dart';
import 'form/layar_sukses.dart';
import 'form/penyedia_daftar.dart';
import 'form/ringkasan_akun.dart';

/// Formulir pendaftaran (rute /program/:id/daftar/:peran): satu widget dengan bagian per peran (peserta, tentor,
/// fasilitator) dan untuk seminar. Mode ubah bila akun sudah mendaftar: judul "Perbarui pendaftaran", tombol "Simpan
/// perubahan". Pendaftaran yang ditolak hanya menampilkan alasannya. Pendaftar baru yang statusnya tidak diterima peran itu
/// melihat alasannya dan tombol ke Profil.
///
/// Data akun dan Foto Profil dibaca dari profil dan hanya bisa diubah di halaman Profil: kartu "Data dari profil" membuka
/// `/profil?ke=<formulir ini>`, dan Profil kembali ke sini setelah disimpan. Isian formulir yang belum terkirim tetap ada
/// karena Profil dibuka di atas formulir (push).
///
/// Seminar yang absennya sedang dibuka menerima pendaftar baru walau periode pendaftaran sudah lewat (daftar di tempat;
/// kuota tetap berlaku). Query [ke] (mis. `/absen?p=<id>`) adalah tujuan setelah pendaftaran terkirim; hanya dipakai bila
/// lolos pemeriksaan yang sama dengan `ke` router ([layak]: jalur dalam portal, tidak terlalu panjang).
class HalamanFormDaftar extends ConsumerStatefulWidget {
  const HalamanFormDaftar({super.key, required this.programId, required this.peran, this.ke});

  final String programId;
  final String peran;
  final String? ke;

  @override
  ConsumerState<HalamanFormDaftar> createState() => _HalamanFormDaftarState();
}

class _HalamanFormDaftarState extends ConsumerState<HalamanFormDaftar> {
  /// Naik saat pendaftaran yang tampil ternyata sudah tidak ada: salinan di browser bisa datang lebih dulu daripada jawaban server.
  /// Formulirnya lalu dibuka lagi dari awal sebagai pendaftaran baru.
  int _babak = 0;

  void _kembali(BuildContext context) => context.canPop() ? context.pop() : context.go(Rute.program(widget.programId));

  @override
  Widget build(BuildContext context) {
    final HalamanFormDaftar(:programId, :peran, :ke) = widget;
    ref.listen(pendaftarSayaProvider(programId), (lama, baru) {
      final kini = baru.akunIni;
      if (lama?.akunIni.value != null && kini.hasValue && kini.value == null) setState(() => _babak++);
    });
    AppBar bar(String judul) => AppBar(leading: BackButton(onPressed: () => _kembali(context)), title: JudulBilah(judul), actions: const [MenuAkun()]);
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
        final saya = ref.watch(pendaftarSayaProvider(programId)).akunIni;
        final profil = ref.watch(penggunaProvider);
        if (saya.hasError && !saya.hasValue) {
          return halaman('Daftar', PesanGalat(GalatBimbel.dari(saya.error!).pesan, ulangi: () => ref.invalidate(pendaftarSayaProvider(programId))));
        }
        if (saya.isLoading || (profil.isLoading && !profil.hasValue)) return halaman('Daftar', const Memuat(pesan: 'Memuat formulir'));
        final user = ref.watch(authProvider).value;
        return _FormDaftarIsi(
          key: ValueKey('form-$programId-${dikenal.nilai}-$_babak'),
          program: p,
          peran: dikenal,
          saya: saya.value,
          profil: profil.value,
          uid: user?.uid ?? '',
          email: user?.email ?? profil.value?.email ?? '',
          ke: layak(ke) ? ke : null,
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
  const _FormDaftarIsi({
    super.key,
    required this.program,
    required this.peran,
    required this.saya,
    required this.profil,
    required this.uid,
    required this.email,
    this.ke,
  });

  final ProgramBimbel program;
  final PeranProgram peran;
  final PendaftarProgram? saya;
  final Pengguna? profil;
  final String uid;
  final String email;

  /// Tujuan setelah pendaftaran terkirim (sudah diperiksa [layak]); null = layar sukses biasa.
  final String? ke;

  @override
  ConsumerState<_FormDaftarIsi> createState() => _FormDaftarIsiState();
}

/// Layar selebar ini atau lebih menampilkan indeks bagian di kanan formulir.
const double lebarIndeksBagian = 1000;

class _FormDaftarIsiState extends ConsumerState<_FormDaftarIsi> {
  final _form = GlobalKey<FormState>();
  late final IsianForm _isian;

  /// Jangkar tiap bagian (tepi atas kartunya), untuk menggulir ke bagian yang dipilih di indeks.
  final Map<BagianForm, GlobalKey> _kunciBagian = {for (final b in BagianForm.values) b: GlobalKey(debugLabel: 'bagian-${b.name}')};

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

  /// Sudah pernah menekan kirim. Sejak itu tanda merah di isian, ringkasan galat, dan tanda di indeks bagian mengikuti isian terkini.
  bool _sudahKirim = false;

  /// Layar lebar: Scrollable formulir, untuk menentukan bagian yang sedang dibaca.
  final _kunciGulir = GlobalKey(debugLabel: 'gulir-formulir');

  /// Bagian yang sedang dibaca, disorot di indeks bagian; null berarti bagian pertama.
  BagianForm? _bagianAktif;

  /// Bagian dipilih lewat indeks: sorotan tetap di sana selama gulir otomatis, sampai pengguna menggulir sendiri.
  bool _aktifDisematkan = false;
  String? _galatServer;
  StatusPendaftar? _hasil;

  /// Pilihan mapel yang tersisa sesudah [_buangMapelHilang]; null bila tidak ada yang dibuang atau pilihannya sudah diubah lagi.
  List<String>? _mapelSisa;

  ProgramBimbel get _program => widget.program;

  @override
  void initState() {
    super.initState();
    final saya = widget.saya;
    _seminar = !_program.bimbel;
    _ubah = saya != null && saya.status != StatusPendaftar.ditolak && (_seminar || saya.peran == widget.peran);
    _isian = IsianForm(peran: widget.peran, seminar: _seminar, sekarang: () => ref.read(jamServerProvider).sekarang(), akun: widget.profil);
    _isian.pertanyaan = _program.aturan(widget.peran).pertanyaan;

    // Kapan data tersimpan terakhir dikirim. `diperbarui` ikut berubah saat panitia menulis catatan atau memutuskan, jadi hanya cadangan.
    DateTime? dikirim;
    if (_ubah && saya != null) {
      _isian.isiDariPendaftar(saya);
      dikirim = saya.data.setuju.pada ?? saya.diperbarui;
    }

    _kunciDraf = kunciDrafForm(uid: widget.uid, programId: _program.id, peran: widget.peran.nilai);
    final draf = bacaDrafForm(ref.read(penyimpanDrafProvider), _kunciDraf, sekarang: _sekarang, sesudah: dikirim);
    if (draf != null && _isian.daripadaDraf(draf, timpa: _ubah)) {
      _drafDipulihkan = true;
      _adaDraf = true;
    }
    _buangMapelHilang();

    _isian.mulaiPantau();
    _isian.addListener(_berubah);
  }

  @override
  void didUpdateWidget(covariant _FormDaftarIsi lama) {
    super.didUpdateWidget(lama);
    // Profil berubah (mis. baru disimpan di halaman Profil) atau panitia mengubah pertanyaan: formulir ikut yang terbaru.
    _isian.akun = widget.profil;
    _isian.pertanyaan = widget.program.aturan(widget.peran).pertanyaan;
    _buangMapelHilang();
    if (_sudahKirim) periksaUlangIsian(_form);
  }

  /// Buang pilihan mapel yang sudah dihapus panitia dari program. Mapel itu tidak ada di daftar centang, jadi pendaftar tidak bisa
  /// melepasnya sendiri, sedangkan server menolak kiriman yang memuatnya.
  void _buangMapelHilang() {
    final semula = _isian.pilihanMapel.length;
    _isian.pilihanMapel.removeWhere((id) => _program.mapelId(id) == null);
    if (_isian.pilihanMapel.length < semula) _mapelSisa = List.of(_isian.pilihanMapel);
  }

  /// Buka Profil di atas formulir ini; Profil kembali ke sini (pop) setelah disimpan.
  void _keProfil() => context.push(Rute.profilKe(Rute.formDaftar(_program.id, widget.peran, ke: widget.ke)));

  /// Jam server: stempel dan umur draf memakai jam yang sama dengan hitungan usia di formulir.
  DateTime get _sekarang => ref.read(jamServerProvider).sekarang();

  void _berubah() {
    if (!mounted) return;
    if (_hasil == null) _adaDraf = tulisDrafForm(ref.read(penyimpanDrafProvider), _kunciDraf, _isian.keDraf(), sekarang: _sekarang);
    if (!listEquals(_mapelSisa, _isian.pilihanMapel)) _mapelSisa = null;
    setState(() {});
    if (_sudahKirim) periksaUlangIsian(_form);
  }

  @override
  void dispose() {
    _isian.removeListener(_berubah);
    _isian.dispose();
    super.dispose();
  }

  void _hapusDraf() {
    final tersimpan = _ubah ? widget.saya : null;
    if (tersimpan != null) {
      // Sebelum drafnya dihapus: setiap perubahan isian menulis draf lagi.
      _isian.kembaliKe(tersimpan);
      _buangMapelHilang();
    }
    hapusDrafForm(ref.read(penyimpanDrafProvider), _kunciDraf);
    _isian.berkasHilang.clear();
    setState(() {
      _adaDraf = false;
      _drafDipulihkan = false;
    });
    tampilkanPesan(context, tersimpan == null ? 'Draf dihapus dari browser ini.' : 'Draf dihapus. Isian kembali ke data yang terakhir tersimpan.');
  }

  Future<void> _kirim() async {
    if (_sibuk) return;
    // Mengirim sekarang akan berhasil tanpa gambar yang baru dipilih.
    if (_isian.gambarDiproses.isNotEmpty) {
      tampilkanPesan(context, pesanGambarMasihDiproses, galat: true);
      return;
    }
    _isian.pertanyaan = _program.aturan(widget.peran).pertanyaan;
    final okForm = _form.currentState?.validate() ?? false;
    final galat = _isian.ringkasanGalatPerBagian();
    if (!okForm || galat.isNotEmpty) {
      setState(() {
        _sudahKirim = true;
        _galatServer = null;
      });
      // Bawa ke isian pertama yang salah setelah pesan galat di kolom-kolomnya selesai dibangun.
      if (galat.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _keKolom(galat.first));
      tampilkanPesan(
        context,
        galat.isEmpty
            ? 'Masih ada isian yang belum lengkap atau belum benar.'
            : 'Ada ${galat.length} isian yang perlu diperbaiki. Daftarnya ada di atas tombol $_labelKirim.',
        galat: true,
      );
      return;
    }
    setState(() {
      _sudahKirim = true;
      _galatServer = null;
      _sibuk = true;
    });
    try {
      // Data akun dan foto tidak dikirim: server menyalinnya dari profil.
      final status = await ref
          .read(fungsiBimbelProvider)
          .daftarProgram(
            programId: _program.id,
            peran: _seminar ? PeranProgram.peserta : widget.peran,
            data: _isian.buatData(),
            isian: _isian.buatIsian(),
            berkas: _isian.buatBerkas(),
            hapusBerkas: _isian.buatHapusBerkas(),
          );
      hapusDrafForm(ref.read(penyimpanDrafProvider), _kunciDraf);
      _adaDraf = false;
      if (!mounted) return;
      final ke = widget.ke;
      if (ke != null) {
        // Daftar di tempat: langsung kembali ke tujuan (mis. halaman absen seminar) tanpa layar sukses.
        tampilkanPesan(context, status == StatusPendaftar.diterima ? 'Pendaftaranmu terkirim. Kamu sudah terdaftar.' : 'Pendaftaranmu terkirim dan menunggu panitia.');
        context.go(ke);
        return;
      }
      setState(() => _hasil = status);
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      if (mounted) {
        setState(() => _galatServer = galat.pesan);
        // Pendaftarannya ternyata tersimpan: layar menawarkan absen, jadi jangan menyuruh mencoba lagi.
        if (!_tinggalAbsen(_sekarang)) tampilkanPesan(context, galat.pesan, galat: true);
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  /// Gulir sampai tepi atas kartu [bagian] berada sedikit di bawah tepi atas layar.
  void _keBagian(BagianForm bagian) {
    _sorotBagian(bagian);
    tunjukkanDiLayar(_kunciBagian[bagian]?.currentContext, posisi: 0.05);
  }

  /// Gulir ke isian yang salah. Fokus ketik tidak dipindah: di ponsel keyboardnya akan menutup separuh layar tepat saat orang perlu
  /// membaca apa yang salah.
  void _keKolom(GalatBagian g) {
    if (!mounted) return;
    _sorotBagian(g.bagian);
    tunjukkanDiLayar(_isian.jangkar(g.kolom).currentContext ?? _kunciBagian[g.bagian]?.currentContext);
  }

  void _sorotBagian(BagianForm bagian) => setState(() {
    _bagianAktif = bagian;
    _aktifDisematkan = true;
  });

  /// Bagian aktif = bagian terakhir yang tepi atasnya sudah melewati seperempat atas layar formulir. Di ujung bawah gulir,
  /// bagian terakhir yang terlihat, supaya bagian pendek di akhir formulir tetap bisa aktif.
  bool _saatGulir(ScrollNotification n, List<BagianForm> tampil) {
    if (n is UserScrollNotification) _aktifDisematkan = false;
    if (_aktifDisematkan || n.depth != 0 || tampil.isEmpty) return false;
    final layar = _kunciGulir.currentContext?.findRenderObject();
    if (layar is! RenderBox || !layar.attached) return false;
    final atas = layar.localToGlobal(Offset.zero).dy;
    final tinggi = layar.size.height;
    final diUjung = n.metrics.extentAfter <= 1;
    var aktif = tampil.first;
    for (final b in tampil) {
      final kotak = _kunciBagian[b]?.currentContext?.findRenderObject();
      if (kotak is! RenderBox || !kotak.attached) continue;
      final y = kotak.localToGlobal(Offset.zero).dy - atas;
      if (y <= tinggi * 0.25 || (diUjung && y < tinggi)) aktif = b;
    }
    if (aktif != _bagianAktif) setState(() => _bagianAktif = aktif);
    return false;
  }

  String get _labelKirim => _ubah ? 'Simpan perubahan' : (_seminar ? 'Daftar seminar' : 'Kirim pendaftaran');

  String get _judul => _ubah ? 'Perbarui pendaftaran' : (_seminar ? 'Daftar seminar' : 'Daftar sebagai ${widget.peran.label}');

  void _kembali() => context.canPop() ? context.pop() : context.go(Rute.program(_program.id));

  Widget _kerangka(String judul, Widget isi) => Scaffold(
    appBar: AppBar(leading: BackButton(onPressed: _kembali), title: JudulBilah(judul), actions: const [MenuAkun()]),
    body: isi,
  );

  /// Daftar di tempat: pendaftar BARU seminar yang absennya sedang dibuka boleh mendaftar di luar periode pendaftaran
  /// (kontrak `daftarProgram`). Kirim ulang tetap mengikuti periode biasa.
  bool _diTempat(DateTime sekarang) => _seminar && widget.saya == null && _program.terbit && _program.absenSeminarTerbukaPada(sekarang);

  /// Sudah terdaftar di seminar yang absennya sedang dibuka di luar periode pendaftaran: tidak ada yang bisa diubah lagi, ia tinggal
  /// absen. Termasuk pendaftar di tempat yang pendaftarannya tersimpan tetapi jawaban servernya tidak sampai.
  bool _tinggalAbsen(DateTime sekarang) {
    final saya = widget.saya;
    if (!_seminar || saya == null || saya.status == StatusPendaftar.ditolak || saya.hadir != null) return false;
    return _program.absenSeminarTerbukaPada(sekarang) && keadaanPeran(_program, PeranProgram.peserta, sekarang, baru: false) != KeadaanPeran.dibuka;
  }

  /// Keadaan yang menghalangi pengisian formulir, atau null bila formulir boleh tampil.
  Widget? _halangan(BuildContext context, DateTime sekarang) {
    final p = _program;
    final saya = widget.saya;
    final peran = widget.peran;
    final nama = peran.label.toLowerCase();
    Widget blok(String judul, String? pesan, {List<Widget> aksi = const []}) => _Blok(judul: judul, pesan: pesan, aksi: aksi);
    final keProgram = OutlinedButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program lain'));
    final keBeranda = FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda'));

    if (_seminar && peran != PeranProgram.peserta) {
      return blok('Seminar hanya untuk peserta', 'Seminar tidak membuka pendaftaran $nama.', aksi: [keProgram]);
    }
    if (saya != null && saya.status == StatusPendaftar.ditolak) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KepalaHalaman(judul: p.judul, jarakBawah: Jarak.s4),
          KartuStatusDaftar(saya: saya, jenis: p.jenis),
          const SizedBox(height: Jarak.s4),
          Align(alignment: Alignment.centerLeft, child: keProgram),
        ],
      );
    }
    if (saya != null && !_seminar && saya.peran != peran) return _peranLain(saya, sekarang);
    if (p.status == StatusProgram.draf) {
      return blok(
        'Program masih draf',
        'Formulir ini baru bisa dibuka setelah program diterbitkan. Untuk mencobanya lebih dulu, buat program uji.',
        aksi: [keProgram],
      );
    }
    if (!(p.terbit && p.aktif(sekarang))) {
      return blok('Pendaftaran sudah ditutup', 'Program ini sudah tidak membuka pendaftaran.', aksi: [keProgram]);
    }
    final alasan = saya == null ? alasanJenjang(p, peran, widget.profil?.jenjang ?? '') : null;
    final Widget? tolakJenjang = alasan == null
        ? null
        : blok(
            'Pendaftaran ini bukan untuk statusmu',
            '$alasan Kalau statusmu sudah berubah, perbarui di Profil.',
            aksi: [FilledButton(key: const ValueKey('tombol-buka-profil'), onPressed: _keProfil, child: const Text('Buka profil')), keProgram],
          );
    if (_diTempat(sekarang)) {
      // Di luar periode pendaftaran pun boleh, tetapi kuota dan syarat jenjang tetap berlaku.
      if (p.aturan(peran).penuh(p.penghitung.untuk(peran))) {
        return blok('Kuota pendaftaran sudah penuh.', 'Kuota seminar ini sudah terisi semua. Minta bantuan panitia di lokasi.', aksi: [keProgram]);
      }
      if (p.aturan(peran).jenjang.isNotEmpty) return tolakJenjang;
    }
    if (_tinggalAbsen(sekarang)) {
      final diterima = saya?.status == StatusPendaftar.diterima;
      return blok(
        'Kamu sudah terdaftar di seminar ini.',
        diterima ? 'Absen sedang dibuka. Lanjutkan dengan absen.' : 'Pendaftaranmu menunggu panitia. Minta bantuan panitia di lokasi.',
        aksi: [
          if (diterima)
            FilledButton(onPressed: () => context.go(widget.ke ?? Rute.absen(programId: p.id)), child: const Text('Absen sekarang'))
          else
            keBeranda,
        ],
      );
    }
    final keadaan = keadaanPeran(p, peran, sekarang, baru: saya == null);
    if (keadaan == KeadaanPeran.belumBuka || keadaan == KeadaanPeran.belumDiatur) {
      return blok(
        'Pendaftaran $nama belum dibuka',
        keadaan == KeadaanPeran.belumBuka ? 'Pendaftaran dibuka ${formatTanggalSingkat(p.aturan(peran).buka!)}.' : null,
        aksi: [if (keadaan != KeadaanPeran.belumBuka) const TautanInstagram(teks: 'Pantau Instagram kami untuk kabar terbaru'), keProgram],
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
    return tolakJenjang ?? _terdaftarDiLain(sekarang);
  }

  /// Pendaftar baru yang masih terdaftar di bimbel lain yang sedang berjalan pasti ditolak server, jadi diberi tahu sebelum mengisi
  /// apa pun. Diperiksa paling akhir: keluar dari sana hanya disarankan bila di sini memang bisa mendaftar. Program lama yang tidak
  /// terbaca tidak menghalangi, server yang menentukan.
  Widget? _terdaftarDiLain(DateTime sekarang) {
    if (_seminar || widget.saya != null) return null;
    final konteks = ref.watch(konteksSayaProvider).value;
    final lain = konteks?.program;
    if (konteks == null || lain == null || konteks.programId == _program.id || !lain.aktif(sekarang)) return null;
    return _Blok(
      judul: 'Kamu masih terdaftar di ${lain.judul}',
      pesan: 'Satu akun hanya bisa terdaftar di satu program bimbel yang sedang berjalan. Untuk pindah, keluar dulu dari program itu di Data saya.',
      aksi: [
        FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')),
        OutlinedButton(onPressed: () => context.push(Rute.dataSaya), child: const Text('Buka Data saya')),
      ],
    );
  }

  /// Judul program lama yang masih ditunjuk keanggotaan pendaftar baru bimbel, atau null. Begitu pendaftaran terkirim, keanggotaannya
  /// berpindah ke program ini, juga bila pendaftarannya nanti batal atau ditolak, jadi ia diberi tahu sebelum mengirim.
  String? _programSebelumnya() {
    if (_seminar || widget.saya != null) return null;
    final konteks = ref.watch(konteksSayaProvider).value;
    return konteks == null || !konteks.diterima || konteks.programId == _program.id ? null : konteks.program?.judul;
  }

  /// Pendaftar yang membuka formulir peran lain. Ganti peran berarti melepas pendaftaran [saya] (dan datanya, bila sudah
  /// diterima), jadi hanya disarankan bila akun ini memang bisa mendaftar di peran yang dituju.
  Widget _peranLain(PendaftarProgram saya, DateTime sekarang) {
    final p = _program;
    final nama = widget.peran.label.toLowerCase();
    final menunggu = saya.status == StatusPendaftar.menunggu;
    final keadaan = p.terbit && p.aktif(sekarang) ? keadaanPeran(p, widget.peran, sekarang) : KeadaanPeran.ditutup;
    final alasan = alasanJenjang(p, widget.peran, widget.profil?.jenjang ?? '');
    final bisaGanti = keadaan == KeadaanPeran.dibuka && alasan == null;
    const satuPeran = 'Satu akun hanya punya satu peran di program ini';
    return _Blok(
      judul: 'Kamu sudah mendaftar sebagai ${saya.peran.label.toLowerCase()}',
      pesan: switch (keadaan) {
        KeadaanPeran.dibuka when alasan != null => '$satuPeran. $alasan',
        KeadaanPeran.dibuka when menunggu => '$satuPeran. Untuk ganti peran, batalkan dulu pendaftaran ini, lalu daftar lagi sebagai $nama.',
        KeadaanPeran.dibuka => '$satuPeran. Untuk ganti peran, keluar dulu dari program lewat Data saya, lalu daftar lagi sebagai $nama. Semua datamu di program ini ikut terhapus.',
        KeadaanPeran.penuh => '$satuPeran, dan kuota $nama sudah penuh.',
        _ => '$satuPeran, dan pendaftaran $nama sedang tidak dibuka.',
      },
      aksi: [
        if (!bisaGanti)
          FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda'))
        else if (menunggu)
          FilledButton(onPressed: () => context.go(Rute.program(p.id)), child: const Text('Buka pendaftaranku'))
        else ...[
          // `push`: tombol kembali membawa ke sini lagi bila tidak jadi keluar. Sesudah keluar, Data saya membuka daftar program.
          FilledButton(onPressed: () => context.push(Rute.dataSaya), child: const Text('Buka Data saya')),
          OutlinedButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')),
        ],
      ],
    );
  }

  Widget _bannerGalat(BuildContext context, String pesan) {
    final kecil = pesan.toLowerCase();
    final Widget? aksi = kecil.contains('profil')
        ? FilledButton(onPressed: _keProfil, child: const Text('Buka profil'))
        : kecil.contains('program lain') || kecil.contains('sudah mendaftar sebagai') || kecil.contains('tidak diterima')
        ? FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda'))
        : (kecil.contains('kuota') ? OutlinedButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program lain')) : null);
    return Spanduk(key: const ValueKey('galat-server'), nada: Nada.bahaya, umumkan: true, labelIkon: 'Galat', judul: pesan, aksi: aksi);
  }

  /// Ringkasan galat tepat di atas tombol kirim. Tiap baris adalah tombol yang membawa ke isiannya. Tidak dibacakan sendiri: jumlahnya
  /// sudah disebut pesan bawah saat kirim ditolak, dan ringkasan ini berubah setiap kali satu isian dibetulkan.
  Widget _ringkasanGalat(BuildContext context, List<GalatBagian> galat) {
    final gaya = TextButton.styleFrom(
      alignment: Alignment.centerLeft,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: Jarak.s2, vertical: Jarak.s2),
      foregroundColor: Nada.bahaya.teks,
      textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
      shape: const RoundedRectangleBorder(borderRadius: Sudut.rKecil),
    );
    return Spanduk(
      key: const ValueKey('ringkasan-galat'),
      nada: Nada.bahaya,
      judul: galat.length == 1 ? 'Ada 1 isian yang perlu diperbaiki:' : 'Ada ${galat.length} isian yang perlu diperbaiki:',
      isi: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final g in galat)
            TextButton(
              style: gaya,
              onPressed: () => _keKolom(g),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.arrow_upward_rounded, size: 16, color: Nada.bahaya.ikon),
                  ),
                  const SizedBox(width: Jarak.s2),
                  Expanded(child: Text(g.pesan)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _program;
    // Mengikuti jam server per menit: formulir yang menunggu waktu buka terbuka sendiri, dan ikut betul sesudah jam selaras.
    final sekarang = ref.watch(sekarangMenitProvider);
    final hasil = _hasil;
    if (hasil != null) {
      return _kerangka(
        _ubah ? 'Perubahan tersimpan' : 'Pendaftaran terkirim',
        SingleChildScrollView(
          child: LayarSukses(
            programId: p.id,
            status: hasil,
            ubah: _ubah,
            seminar: _seminar,
            namaTim: _isian.tampilTimTersimpan == null || _isian.tampilTimTersimpan == _isian.setujuTampilTim ? null : _isian.setujuTampilTim,
            padaLanjut: () => _seminar ? context.go(Rute.program(p.id)) : context.go(Rute.beranda),
          ),
        ),
      );
    }

    // Selama mengirim, formulirnya tetap tampil: pendaftaran yang tersimpan bisa terbaca lebih dulu daripada jawaban servernya.
    final halangan = _sibuk ? null : _halangan(context, sekarang);
    if (halangan != null) return _kerangka(_judul, SingleChildScrollView(child: Lebar(maks: 640, child: halangan)));

    final aturan = p.aturan(widget.peran);
    final untuk = teksUntukJenjang(p, widget.peran);
    final tema = Theme.of(context);
    final nonaktif = _sibuk;
    final saya = widget.saya;
    final sebelumnya = _programSebelumnya();
    final tampil = _isian.bagianTampil;
    final galat = _sudahKirim ? _isian.ringkasanGalatPerBagian() : const <GalatBagian>[];
    // Yang tidak masuk draf harus diisi lagi sesudah isian dipulihkan; disebut hanya selama memang belum diisi lagi.
    final isiLagi = !_drafDipulihkan
        ? ''
        : switch ((_isian.berkasPerluDipilihLagi, !_isian.persetujuanLengkap)) {
            (true, true) => 'Berkas yang tadi dipilih dan centang persetujuan tidak ikut tersimpan, jadi isi lagi. ',
            (true, false) => 'Berkas yang tadi dipilih tidak ikut tersimpan, jadi pilih lagi. ',
            (false, true) => 'Centang persetujuan tidak ikut tersimpan, jadi centang lagi. ',
            (false, false) => '',
          };
    final isiBagian = <BagianForm, Widget Function()>{
      BagianForm.akun: () => BagianDataAkun(isian: _isian, email: widget.email, keProfil: _keProfil, nonaktif: nonaktif),
      BagianForm.staf: () => BagianStaf(isian: _isian, program: p, mapelDibuang: _mapelSisa != null, nonaktif: nonaktif),
      BagianForm.pertanyaan: () => BagianPertanyaan(isian: _isian, programId: p.id, nonaktif: nonaktif),
      BagianForm.persetujuan: () => BagianPersetujuan(isian: _isian, tampilNama: p.tampilNama, nonaktif: nonaktif),
    };

    final formulir = Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KepalaHalaman(
            judul: p.judul,
            keterangan: _seminar
                ? (p.absenSeminarTerbukaPada(sekarang) && keadaanPeran(p, PeranProgram.peserta, sekarang, baru: saya == null) != KeadaanPeran.dibuka
                      ? 'Daftar di tempat. Absen seminar sedang dibuka, jadi kamu masih bisa mendaftar.'
                      : 'Pendaftaran seminar. ${teksKeadaanPeran(p, PeranProgram.peserta, sekarang, baru: saya == null)}')
                : 'Peran: ${widget.peran.label}. ${teksKeadaanPeran(p, widget.peran, sekarang, baru: saya == null)}',
            jarakBawah: Jarak.s4,
          ),
          if (untuk.isNotEmpty) ...[Text(untuk, style: tema.textTheme.titleSmall), const SizedBox(height: Jarak.s2)],
          if (aturan.info.trim().isNotEmpty) ...[Konten(aturan.info, style: tema.textTheme.bodyMedium?.copyWith(height: 1.5)), const SizedBox(height: Jarak.s2)],
          if (_ubah && saya != null) ...[KartuStatusDaftar(saya: saya, jenis: p.jenis), const SizedBox(height: Jarak.s4)],
          Text(
            'Data diri diambil dari profilmu dan hanya bisa diubah di Profil. Isi bagian lainnya sebelum mengirim.',
            style: tema.textTheme.bodyMedium?.copyWith(color: Warna.teksRedup),
          ),
          if (_adaDraf) ...[
            const SizedBox(height: Jarak.s4),
            Spanduk(
              key: const ValueKey('banner-draf'),
              ikon: Icons.save_outlined,
              judul: _drafDipulihkan ? 'Isian terakhirmu dipulihkan dari draf di browser ini.' : 'Draf disimpan di browser ini.',
              pesan:
                  '${isiLagi}Hapus draf bila kamu memakai komputer bersama. Draf juga hilang saat kamu keluar dari akun, dan otomatis setelah ${umurDrafMaks.inDays} hari.',
              aksi: TextButton(onPressed: nonaktif ? null : _hapusDraf, child: const Text('Hapus draf')),
            ),
          ],
          const SizedBox(height: Jarak.s6),
          // Kunci per bagian: bagian yang muncul atau hilang tidak menggeser keadaan kartu lain.
          for (final b in tampil)
            Padding(
              key: ValueKey(b),
              padding: const EdgeInsets.only(bottom: Jarak.s4),
              child: KartuBagianForm(jangkar: _kunciBagian[b], nomor: tampil.indexOf(b) + 1, jumlah: tampil.length, child: isiBagian[b]!()),
            ),
          const SizedBox(height: Jarak.s2),
          if (sebelumnya != null) ...[
            Spanduk(
              key: const ValueKey('spanduk-pindah-program'),
              pesan:
                  'Sesudah mendaftar, beranda, jadwal, peringkat, dan perpustakaanmu berpindah ke program ini. '
                  'Peringkat akhir dan perpustakaan $sebelumnya tetap bisa dibuka dari halaman programnya.',
            ),
            const SizedBox(height: Jarak.s3),
          ],
          if (galat.isNotEmpty) ...[_ringkasanGalat(context, galat), const SizedBox(height: Jarak.s3)],
          if (_galatServer != null) ...[_bannerGalat(context, _galatServer!), const SizedBox(height: Jarak.s3)],
          FilledButton(
            key: const ValueKey('tombol-kirim'),
            onPressed: _sibuk ? null : _kirim,
            child: _sibuk
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: Jarak.s3),
                      Text('Mengirim'),
                    ],
                  )
                : Text(_labelKirim),
          ),
          const SizedBox(height: Jarak.s10),
        ],
      ),
    );

    // Layar lebar: indeks bagian di kanan, di luar Scrollable formulir supaya selalu terlihat dan formulir tetap Scrollable
    // pertama. Formulir dan indeks diletakkan bersama di tengah layar.
    if (MediaQuery.sizeOf(context).width >= lebarIndeksBagian && tampil.length > 1) {
      return _kerangka(
        _judul,
        LayoutBuilder(
          builder: (context, batas) {
            const lebarIsi = 712.0, celah = Jarak.s10, lebarIndeks = 240.0;
            final tepi = math.max(Jarak.s6, (batas.maxWidth - lebarIsi - celah - lebarIndeks) / 2);
            final jumlahGalat = <BagianForm, int>{};
            for (final g in galat) {
              jumlahGalat[g.bagian] = (jumlahGalat[g.bagian] ?? 0) + 1;
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) => _saatGulir(n, tampil),
                    child: SingleChildScrollView(
                      key: _kunciGulir,
                      padding: EdgeInsets.fromLTRB(tepi, Jarak.s6, celah, 0),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: lebarIsi), child: formulir),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: lebarIndeks,
                  child: IndeksBagian(
                    key: const ValueKey('indeks-bagian'),
                    bagian: tampil,
                    aktif: tampil.contains(_bagianAktif) ? _bagianAktif! : tampil.first,
                    galat: _sudahKirim ? jumlahGalat : null,
                    padaPilih: _keBagian,
                  ),
                ),
                SizedBox(width: tepi),
              ],
            );
          },
        ),
      );
    }
    return _kerangka(_judul, SingleChildScrollView(child: Lebar(maks: 760, child: formulir)));
  }
}

/// Indeks bagian formulir di layar lebar: nomor dan judul tiap bagian; setelah mencoba mengirim, jumlah galat atau tanda
/// centang. Bagian yang sedang dibaca disorot. Mengetuk satu baris menggulir formulir ke bagian itu.
class IndeksBagian extends StatelessWidget {
  const IndeksBagian({super.key, required this.bagian, required this.aktif, required this.galat, required this.padaPilih});

  final List<BagianForm> bagian;

  /// Bagian yang sedang dibaca.
  final BagianForm aktif;

  /// Jumlah galat per bagian (bagian tanpa galat boleh tidak ada); null sebelum pengguna mencoba mengirim.
  final Map<BagianForm, int>? galat;
  final ValueChanged<BagianForm> padaPilih;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final g = galat;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: Jarak.s6),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(Jarak.s2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Jarak.s2, Jarak.s2, Jarak.s2, Jarak.s1),
                child: Text('BAGIAN FORMULIR', style: tema.eyebrow, semanticsLabel: 'Bagian formulir'),
              ),
              for (final (i, b) in bagian.indexed)
                _BarisIndeks(nomor: i + 1, bagian: b, aktif: b == aktif, galat: g == null ? null : (g[b] ?? 0), padaPilih: padaPilih),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarisIndeks extends StatelessWidget {
  const _BarisIndeks({required this.nomor, required this.bagian, required this.aktif, required this.galat, required this.padaPilih});

  final int nomor;
  final BagianForm bagian;
  final bool aktif;

  /// Jumlah galat di bagian ini; null sebelum mencoba mengirim.
  final int? galat;
  final ValueChanged<BagianForm> padaPilih;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final n = galat;
    final keadaan = n == null ? '' : (n == 0 ? ', tidak ada galat' : ', $n isian perlu diperbaiki');
    return Semantics(
      container: true,
      button: true,
      selected: aktif,
      label: 'Bagian $nomor: ${bagian.judul}$keadaan',
      // Sorotan bagian aktif: latar tinta muda dan garis tepi (bukan warna saja), judul lebih tebal.
      child: InkWell(
        key: ValueKey('indeks-${bagian.name}'),
        onTap: () => padaPilih(bagian),
        borderRadius: Sudut.rSedang,
        child: ExcludeSemantics(
          child: Ink(
            decoration: BoxDecoration(
              color: aktif ? Warna.tinta50 : null,
              borderRadius: Sudut.rSedang,
              border: Border.all(color: aktif ? Warna.tinta300 : Colors.transparent),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.all(Jarak.s2),
                child: Row(
                  children: [
                    LencanaNomor(nomor, ukuran: 28),
                    const SizedBox(width: Jarak.s3),
                    Expanded(
                      child: Text(
                        bagian.judul,
                        style: tema.bodyMedium?.copyWith(
                          fontWeight: aktif ? FontWeight.w800 : FontWeight.w600,
                          color: aktif ? Warna.tinta950 : Warna.tinta900,
                        ),
                      ),
                    ),
                    if (n != null) ...[
                      const SizedBox(width: Jarak.s2),
                      if (n == 0)
                        Icon(Icons.check_circle, size: 20, color: Nada.sukses.ikon)
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: Jarak.s2, vertical: 2),
                          decoration: BoxDecoration(
                            color: Nada.bahaya.latar,
                            borderRadius: Sudut.rPil,
                            border: Border.all(color: Nada.bahaya.garis),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.error_outline, size: 14, color: Nada.bahaya.ikon),
                              const SizedBox(width: 2),
                              Text('$n', style: tema.labelMedium?.copyWith(color: Nada.bahaya.teks, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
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
  final String? pesan;
  final List<Widget> aksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('blok-form'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Jarak.s6, vertical: Jarak.s8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(color: Warna.tinta100, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const Icon(Icons.info_outline, size: 32, color: Warna.tinta700),
              ),
            ),
            const SizedBox(height: Jarak.s4),
            Text(judul, textAlign: TextAlign.center, style: tema.titleMedium),
            if (pesan != null) ...[
              const SizedBox(height: Jarak.s2),
              Text(pesan!, textAlign: TextAlign.center, style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
            ],
            if (aksi.isNotEmpty) ...[
              const SizedBox(height: Jarak.s5),
              Wrap(alignment: WrapAlignment.center, spacing: Jarak.s2, runSpacing: Jarak.s2, children: aksi),
            ],
          ],
        ),
      ),
    );
  }
}
