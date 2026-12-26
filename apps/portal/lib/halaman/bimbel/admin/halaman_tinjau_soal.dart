import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show programAdminProvider;
import '../../../data/providers.dart' show authProvider, penggunaProvider;
import '../../../layanan/batas_tulis.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_bank.dart';
import '../../../rute_bimbel/buka_halaman.dart' show tungguTeratas;
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/teks_soal.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bilah_nomor.dart';
import '../../../widget/editor_konten.dart' show PemilihGambar, TungguGambar;
import '../../../widget/spanduk.dart';
import '../../../widget/spanduk_tertunda.dart';
import '../../../widget/umum.dart';
import '../../admin/editor_soal.dart' show PratinjauSoal;
import '../banksoal/formulir_bank.dart';
import '../banksoal/modul_bank.dart';
import '../banksoal/pemakaian_bank.dart';
import '../banksoal/panel_bank.dart';
import '../banksoal/penyedia_bank.dart';
import '../banksoal/tampilan_bank.dart';

/// Tinjau satu butir bank soal (rute /admin/bank-soal/:soalId): tampilan seperti peserta dengan kunci dan pembahasan, lalu
/// setujui, minta revisi, kembalikan ke antrean, atau ubah isi. Id `baru` membuat soal buatan admin (tanpa program), yang
/// disimpan sebagai draf atau langsung disetujui (A-173).
///
/// Soal lain dibuka lewat panel nomor (menempel di layar lebar, lembar bawah di ponsel), tombol Sebelumnya dan Berikutnya, atau
/// tombol panah keyboard; urutannya mengikuti [filter]. "Setujui & berikutnya" pindah ke soal berikutnya yang masih menunggu
/// keputusan admin (Diajukan atau Draf) dan cocok dengan filter (A-188).
class HalamanTinjauSoal extends ConsumerStatefulWidget {
  const HalamanTinjauSoal({super.key, required this.soalId, this.mapel, this.filter = const FilterBank()});

  final String soalId;

  /// Mapel yang sudah terpilih untuk soal baru (query `mapel`).
  final String? mapel;

  /// Filter nomor dari halaman asal (query `status` dan `pakai`).
  final FilterBank filter;

  @override
  ConsumerState<HalamanTinjauSoal> createState() => _HalamanTinjauSoalState();
}

class _HalamanTinjauSoalState extends ConsumerState<HalamanTinjauSoal> {
  /// Terisi saat mode ubah isi, dan sejak awal untuk soal baru.
  KontrolBank? _kontrol;
  bool _sibuk = false;

  /// Soal baru yang simpanannya menunggu koneksi. Formulirnya tetap terkunci ([_sibuk]), tetapi halamannya boleh ditinggalkan.
  bool _tertunda = false;

  /// Mapel soal baru.
  late String? _mapel = widget.mapel;

  /// Filter nomor yang berlaku; bisa diganti di panel nomor.
  late FilterBank _filter = widget.filter;
  late final PenandaSuntingan _penanda;

  /// Isi terakhir soal yang dibuka. Dipakai bila soalnya dihapus selagi masih ada isian yang belum disimpan.
  SoalBank? _terakhir;

  /// Bertambah tiap kali soal yang dibuka berganti. Tulisan yang baru selesai sesudah itu tidak boleh menyentuh soal yang baru.
  int _giliran = 0;

  /// Soal baru saja berganti, dan "Setujui & berikutnya" ada di tempat yang sama. Selama pewaktu ini berjalan, ketukan pada
  /// tombol setujui dianggap ketukan kedua untuk soal sebelumnya: belum ada yang sempat membaca soal yang baru.
  Timer? _baruPindah;

  /// Penerima tombol panah keyboard.
  final _fokus = FocusNode(debugLabel: 'pindah soal');

  /// Bilah tombol di dasar halaman. Pesan tampil di atasnya: menyetujui banyak soal berturut-turut tidak perlu menunggu pesan
  /// hilang dulu.
  final _kunciBilah = GlobalKey();

  void _pesan(String teks, {bool galat = false, bool pergi = false, bool menetap = false}) =>
      tampilkanPesan(context, teks, galat: galat, diAtas: pergi ? 0 : _kunciBilah.currentContext?.size?.height ?? 0, menetap: menetap);

  bool get _baru => widget.soalId == 'baru';

  /// Ada perubahan yang hilang bila halaman ini ditinggalkan. Yang tertunda tidak hilang: terkirim sendiri.
  bool get _berubah => !_tertunda && (_kontrol?.berubah ?? false);

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    _siapkan();
  }

  void _siapkan() {
    if (!_baru) return;
    _kontrol = KontrolBank()
      ..siapkanBaru()
      ..addListener(_perbarui);
  }

  @override
  void didUpdateWidget(HalamanTinjauSoal lama) {
    super.didUpdateWidget(lama);
    if (widget.filter != lama.filter) _filter = widget.filter;
    if (widget.soalId == lama.soalId) return;
    // Pindah nomor memakai State yang sama: buang keadaan soal sebelumnya.
    _penanda.lepas(this);
    _buangNanti(_kontrol);
    _kontrol = null;
    _sibuk = _tertunda = false;
    _giliran++;
    _baruPindah?.cancel();
    _baruPindah = Timer(const Duration(milliseconds: 700), () => _baruPindah = null);
    _mapel = widget.mapel;
    _siapkan();
    _fokusNanti();
  }

  @override
  void dispose() {
    _penanda.lepas(this);
    _baruPindah?.cancel();
    _kontrol?.dispose();
    _fokus.dispose();
    super.dispose();
  }

  void _keluar() => context.canPop() ? context.pop() : context.go(Rute.adminBankSoal);

  /// Tutup halaman ini sesudah tulisannya selesai. Halaman yang sementara itu dibuka di atasnya tidak ikut tertutup, dan soal lain yang
  /// sudah menggantikan soal ini juga tidak.
  Future<void> _tutupSelesai() async {
    final giliran = _giliran;
    if (await tungguTeratas(context) && mounted && giliran == _giliran) _keluar();
  }

  /// Dipakai tombol kembali di bilah atas dan [PopScope]: perubahan yang belum disimpan tidak dibuang tanpa konfirmasi.
  Future<void> _kembali() async {
    if (_berubah) {
      final ya = await _penanda.tanya(
        () => konfirmasi(context, judul: 'Buang perubahan?', isi: 'Perubahan pada soal ini belum disimpan.', ya: 'Buang', bahaya: true),
      );
      if (!ya || !mounted) return;
      // Sudah dikonfirmasi di sini: penjaga rute tidak perlu bertanya lagi.
      _penanda.lepas(this);
    }
    _keluar();
  }

  KontrolBank _kontrolDari(SoalBank soal) => KontrolBank()
    ..isiDari(soal)
    ..addListener(_perbarui);

  void _mulaiUbah(SoalBank soal) => setState(() => _kontrol = _kontrolDari(soal));

  /// Formulir baru dari isi [soal] yang terbaru; isian yang lama dibuang.
  void _muatUlang(SoalBank soal) {
    _buangNanti(_kontrol?..removeListener(_perbarui));
    _kontrol = _kontrolDari(soal);
    _penanda.lepas(this);
  }

  /// Seperti [_muatUlang], atas permintaan admin yang masih punya isian sendiri.
  Future<void> _pilihVersiTerbaru(SoalBank soal) async {
    final ya = await _penanda.tanya(
      () => konfirmasi(context, judul: 'Buang perubahan?', isi: 'Perubahan pada soal ini belum disimpan.', ya: 'Buang', bahaya: true),
    );
    if (ya && mounted && widget.soalId == soal.id) setState(() => _muatUlang(soal));
  }

  void _perbarui() {
    // Penjaga rute (onExit di rute.dart) membaca tanda ini untuk Back peramban dan navigasi lain di luar tombol kembali.
    _penanda.atur(this, _berubah, lingkup: Rute.adminBankSoalDetail(widget.soalId));
    if (mounted) setState(() {});
  }

  /// Isi soalnya berganti selagi diubah di sini. Selama menyimpan, yang datang adalah tulisan sendiri.
  bool _usang(SoalBank soal) => !_sibuk && (_kontrol?.usang(soal) ?? false);

  void _pilihMapel(String? mapel) => setState(() => _mapel = mapel);

  /// Gambar admin masuk ke folder Storage miliknya sendiri (`bank/{uid}/`), juga pada soal tulisan orang lain.
  Future<String> _unggah(Uint8List data, String tipe) async {
    final uid = await _uidAdmin();
    if (uid == null) throw const GalatBimbel(kode: 'unauthenticated', pesan: 'Silakan masuk terlebih dahulu.');
    return ref.read(tulisBankProvider).unggahGambar(uid, data);
  }

  void _akhiriUbah() {
    _penanda.lepas(this);
    _buangNanti(_kontrol);
    setState(() => _kontrol = null);
    _fokusNanti();
  }

  /// Kembalikan fokus ke halaman supaya tombol panah jalan lagi. Fokus yang masih ada di dalamnya (mis. tombol "Berikutnya")
  /// tidak diganggu.
  void _fokusNanti() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && !_fokus.hasFocus) _fokus.requestFocus();
  });

  /// Dibuang setelah bingkai berikutnya supaya formulir yang masih terpasang tidak memakai pengendali yang sudah dibuang.
  void _buangNanti(KontrolBank? k) {
    if (k != null) WidgetsBinding.instance.addPostFrameCallback((_) => k.dispose());
  }

  /// Buka soal [id] di halaman yang sama. Perubahan yang belum disimpan ditanyakan dulu.
  Future<void> _pindah(String id) async {
    if (_sibuk || id == widget.soalId) return;
    if (_berubah) {
      final ya = await _penanda.tanya(
        () => konfirmasi(context, judul: 'Buang perubahan?', isi: 'Perubahan pada soal ini belum disimpan.', ya: 'Buang', bahaya: true),
      );
      if (!ya || !mounted) return;
      // Sudah dikonfirmasi di sini: penjaga rute tidak perlu bertanya lagi.
      _penanda.lepas(this);
    }
    context.replace(Rute.adminBankSoalDetail(id, status: _filter.status?.kunci, pakai: _filter.kunciPakai));
  }

  void _gantiFilter(FilterBank f) => setState(() => _filter = f);

  /// Panel nomor sebagai lembar bawah (layar yang tidak cukup lebar untuk panel samping, dan selama mengubah isi).
  Future<void> _bukaPanel() async {
    if (_sibuk) return;
    final id = await showModalBottomSheet<String>(
      context: context,
      // Navigator akar ditutup otomatis saat Back peramban mengganti soal (tutupPopupSaatPindah).
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (_, gulir) => StatefulBuilder(
          builder: (konteks, segarkan) => Consumer(
            builder: (konteks, ref, _) {
              final susunan = ref.watch(susunanBankProvider).value;
              final aktif = susunan?.cari(widget.soalId);
              if (susunan == null || aktif == null) return const Memuat(pesan: 'Memuat soal');
              return PanelNomorBank(
                susunan: susunan,
                aktif: aktif,
                filter: _filter,
                program: ref.watch(programAdminProvider).value ?? const <ProgramBimbel>[],
                pengendali: gulir,
                padaPilih: (s) => Navigator.pop(konteks, s.id),
                padaFilter: (f) => segarkan(() => _gantiFilter(f)),
              );
            },
          ),
        ),
      ),
    );
    if (id != null && mounted) await _pindah(id);
  }

  Future<void> _batalUbah() async {
    if (_kontrol?.berubah ?? false) {
      final ya = await _penanda.tanya(
        () => konfirmasi(context, judul: 'Buang perubahan?', isi: 'Perubahan pada soal ini belum disimpan.', ya: 'Buang', bahaya: true),
      );
      if (!ya || !mounted) return;
    }
    _akhiriUbah();
  }

  /// Jalankan satu tindakan tulis dengan penanganan sibuk dan galat. True bila berhasil dan soal yang sama masih terbuka: Back
  /// peramban bisa mengganti soal selagi menunggu, dan pemanggil tidak boleh menutup atau memindahkan soal yang lain. [pergi]:
  /// pemanggil menutup halaman ini setelahnya ([_tutupSelesai]), jadi tombolnya tetap mati. [tunggu]: tetap terkunci bila koneksinya
  /// terputus ([_tertunda]), untuk tulisan yang membuat dokumen baru; tindakan lain aman diulang. [ditolak]: penerima pesan galatnya
  /// bila tulisannya tidak jadi, untuk dialog yang dibuka lagi; tanpa itu, dan bila tulisannya masih tertunda, pesannya tampil di
  /// bawah layar.
  Future<bool> _jalankan(
    Future<void> Function() kerja,
    String sukses,
    String gagal, {
    bool pergi = false,
    bool tunggu = false,
    void Function(String pesan)? ditolak,
  }) async {
    if (_sibuk) return false;
    final giliran = _giliran;
    setState(() => _sibuk = true);
    try {
      if (tunggu) {
        await tungguTulis(
          kerja,
          tertunda: () {
            if (!mounted || giliran != _giliran) return;
            _tertunda = true;
            _perbarui();
          },
          disampaikan: () => mounted,
        );
      } else {
        await kerja();
      }
      if (!mounted) return false;
      final masih = giliran == _giliran;
      if (masih) {
        setState(() {
          _sibuk = pergi;
          _tertunda = false;
        });
      }
      _pesan(sukses, pergi: pergi && masih);
      return masih;
    } catch (e) {
      if (!mounted) return false;
      final sempatTertunda = _tertunda;
      if (giliran == _giliran) {
        _sibuk = _tertunda = false;
        _perbarui();
        if (ditolak != null && e is! GalatTertunda) {
          ditolak(pesanGagal(gagal, e));
          return false;
        }
      }
      // Sempat tertunda: jawabannya bisa datang saat halaman ini sedang tidak dilihat.
      _pesan(pesanGagal(gagal, e), galat: true, menetap: sempatTertunda);
      return false;
    }
  }

  /// Uid admin yang sedang masuk; menunggu status login bila belum diketahui.
  Future<String?> _uidAdmin() async => (await ref.read(authProvider.future))?.uid;

  /// Setujui [soal]. [lanjut] true: pindah ke soal berikutnya yang menunggu keputusan. Bila tidak ada lagi, kembali ke daftar.
  Future<void> _setujui(SoalBank soal, {bool lanjut = false}) async {
    if (_baruPindah != null) return;
    final masalah = soal.periksa() ?? masalahGambarLuar(soal.semuaIsi);
    if (masalah != null) {
      _pesan('Soal ini belum bisa disetujui. $masalah', galat: true);
      return;
    }
    final susunan = ref.read(susunanBankProvider).value;
    final berikutnya = susunan?.berikutnyaDitinjau(soal.id, _filter);
    final habis = susunan != null && berikutnya == null;
    // Halamannya langsung berganti: sebut soal mana yang disetujui, supaya yang keliru mudah dicari.
    final nomor = susunan?.cari(soal.id)?.nomor;
    final program = ref.read(programAdminProvider).value ?? const <ProgramBimbel>[];
    final disetujui = '${nomor == null ? 'Soal' : '${singkatanMapelBank(soal.mapel, program)} $nomor'} disetujui.';
    final uid = await _uidAdmin();
    if (!mounted) return;
    if (uid == null) {
      _pesan('Silakan masuk terlebih dahulu.', galat: true);
      return;
    }
    final ok = await _jalankan(
      () => ref.read(tulisBankProvider).setujui(soal.id, uid),
      habis ? '$disetujui Tidak ada lagi soal yang menunggu${_filter.kosong ? '' : ' di filter ini'}.' : disetujui,
      'Gagal menyetujui',
      pergi: habis,
    );
    if (!ok || !mounted) return;
    if (lanjut && berikutnya != null) {
      await _pindah(berikutnya.id);
    } else if (habis) {
      await _tutupSelesai();
    }
  }

  /// Dialognya terbuka lagi dengan catatan yang baru diketik selama server menolaknya.
  Future<void> _mintaRevisi(SoalBank soal) async {
    final giliran = _giliran;
    final ditolak = <String>[];
    String? ketikan;
    while (true) {
      final catatan = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _DialogRevisi(tersimpan: soal.catatanAdmin, ketikan: ketikan, galat: ditolak.lastOrNull),
      );
      if (catatan == null || !mounted) return;
      final uid = await _uidAdmin();
      if (!mounted) return;
      if (uid == null) {
        _pesan('Silakan masuk terlebih dahulu.', galat: true);
        return;
      }
      ditolak.clear();
      await _jalankan(
        () => ref.read(tulisBankProvider).mintaRevisi(soal.id, uid, catatan),
        'Permintaan revisi dikirim ke penulis.',
        'Gagal meminta revisi',
        ditolak: ditolak.add,
      );
      if (ditolak.isEmpty || !mounted || giliran != _giliran) return;
      ketikan = catatan;
    }
  }

  /// Banyaknya tryout yang masih memuat [soal]. Penyedianya dipantau [build], jadi isi tryoutnya sudah dimuat sebelum tombolnya ditekan.
  int _pakai(SoalBank soal) => ref.read(pemakaianBerlakuProvider(soal.id)).length;

  Future<void> _kembalikan(SoalBank soal) async {
    final pakai = _pakai(soal);
    final ya = await konfirmasi(
      context,
      judul: 'Kembalikan ke antrean?',
      isi: pakai == 0
          ? 'Status soal menjadi Diajukan lagi.'
          : 'Soal ini sudah dipakai di $pakai tryout. Salinan di tryout tidak berubah. Status soal menjadi Diajukan lagi.',
      ya: 'Kembalikan',
    );
    if (!ya || !mounted) return;
    await _jalankan(() => ref.read(tulisBankProvider).kembalikanKeDiajukan(soal.id), 'Soal dikembalikan ke antrean.', 'Gagal mengembalikan');
  }

  Future<void> _simpanUbah(SoalBank soal) async {
    final k = _kontrol;
    if (k == null) return;
    final butir = k.bentuk(id: soal.id, mapel: soal.mapel, status: soal.status);
    final masalah = periksaSebelumSimpanBank(butir, lengkap: true) ?? k.soal.galatToleransi ?? masalahGambarLuar(butir.semuaIsi);
    if (masalah != null) {
      _pesan(masalah, galat: true);
      return;
    }
    final pakai = _pakai(soal);
    k.catatKirim(butir);
    final ok = await _jalankan(
      () => ref.read(tulisBankProvider).ubahAdmin(soal.id, butir),
      'Perubahan soal tersimpan.${pakai > 0 ? ' Salinan di $pakai tryout belum berubah.' : ''}',
      'Gagal menyimpan',
    );
    if (ok && mounted) _akhiriUbah();
  }

  /// Simpan soal baru atau draf buatan admin: tetap `draf`, atau langsung `disetujui` ([setujui] true). Draf boleh setengah
  /// jadi; yang disetujui wajib lengkap. [lama] null berarti soal baru.
  Future<void> _simpanAdmin(SoalBank? lama, {required bool setujui}) async {
    final k = _kontrol;
    if (k == null) return;
    final mapel = lama?.mapel ?? _mapel;
    if (mapel == null) {
      _pesan('Pilih mapel soal dulu.', galat: true);
      return;
    }
    final status = setujui ? StatusBank.disetujui : StatusBank.draf;
    final butir = k.bentuk(id: lama?.id ?? '', mapel: mapel, status: status);
    final masalah = periksaSebelumSimpanBank(butir, lengkap: setujui) ?? k.soal.galatToleransi ?? masalahGambarLuar(butir.semuaIsi);
    if (masalah != null) {
      _pesan(masalah, galat: true);
      return;
    }
    k.catatKirim(butir);
    final ok = await _jalankan(
      () async {
        final uid = await _uidAdmin();
        if (uid == null) throw const GalatBimbel(kode: 'unauthenticated', pesan: 'Silakan masuk terlebih dahulu.');
        final tulis = ref.read(tulisBankProvider);
        if (lama == null) {
          final nama = ref.read(penggunaProvider).value?.nama.trim() ?? '';
          await tulis.buat(uid: uid, nama: nama, programId: null, mapel: mapel, isi: butir, status: status);
        } else {
          await tulis.ubahAdmin(lama.id, butir, disetujuiOleh: setujui ? uid : null);
        }
      },
      setujui ? 'Soal disimpan dan disetujui.' : (lama == null ? 'Draf tersimpan di bank soal.' : 'Draf tersimpan.'),
      'Gagal menyimpan',
      pergi: lama == null,
      tunggu: lama == null,
    );
    if (!ok || !mounted) return;
    if (lama != null) {
      _akhiriUbah();
      return;
    }
    k.soal.berubah = false;
    _penanda.lepas(this);
    await _tutupSelesai();
  }

  Future<void> _hapus(SoalBank soal) async {
    final pakai = _pakai(soal);
    if (pakai > 0) {
      _pesan('Soal ini sudah dipakai di $pakai tryout, jadi tidak bisa dihapus.', galat: true);
      return;
    }
    final penulis = soal.penulisNama.trim().isEmpty ? 'tentor' : soal.penulisNama.trim();
    final ya = await konfirmasi(
      context,
      judul: 'Hapus soal ini?',
      isi: soal.adaTentor
          ? 'Soal ini ditulis $penulis. Soal juga hilang dari Soal saya miliknya dan tidak bisa dikembalikan.'
          : 'Soal yang dihapus tidak bisa dikembalikan.',
      ya: 'Hapus',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    final ok = await _jalankan(() => ref.read(tulisBankProvider).hapus(soal.id), 'Soal dihapus.', 'Gagal menghapus', pergi: true);
    if (!ok || !mounted) return;
    _kontrol?.soal.berubah = false;
    _penanda.lepas(this);
    await _tutupSelesai();
  }

  /// Kerangka halaman. [PopScope] menahan kembali sistem selama ada perubahan yang belum disimpan.
  Widget _rangka(Widget isi, {List<Widget> aksi = const []}) => PopScope(
    canPop: !_berubah,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _kembali();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _kembali),
        title: Text(_baru ? 'Soal baru' : 'Tinjau soal'),
        // Bawaan Apple menengahkan judul bila tindakannya satu: judul melompat saat pindah antara draf (ada Hapus) dan soal lain.
        centerTitle: false,
        actions: [...aksi, const MenuAkun()],
      ),
      body: HalamanTertunda(tertunda: _tertunda, isian: 'Soal ini', child: isi),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Dipantau sejak awal supaya uid dan nama admin sudah siap saat tombol tindakan ditekan.
    ref.watch(authProvider);
    ref.watch(penggunaProvider);
    final program = ref.watch(programAdminProvider).value ?? const <ProgramBimbel>[];
    final pemilih = ref.watch(pemilihGambarBankProvider);
    if (_baru) return _rangka(_Isi(state: this, soal: null, program: program, pemilih: pemilih));
    final data = ref.watch(bankSoalSemuaProvider);
    final susunan = ref.watch(susunanBankProvider).value;
    final bernomor = susunan?.cari(widget.soalId);
    // Daftar dibatasi kuerinya; butir lama di luar batas dibaca sendiri supaya tetap bisa ditinjau (tanpa nomor).
    final satu = data.hasValue && bernomor == null ? ref.watch(bankSoalSatuProvider(widget.soalId)) : null;
    final tampil = bernomor?.butir ?? satu?.value;
    // Selama belum ada isian sendiri, formulirnya mengikuti dokumen: admin lain bisa mengubah soal yang sama.
    if (tampil != null && _usang(tampil) && !_kontrol!.berubah) _muatUlang(tampil);
    if (tampil != null) _terakhir = tampil;
    ref.watch(pemakaianBerlakuProvider(widget.soalId));
    return _rangka(
      data.when(
        loading: () => const Memuat(pesan: 'Memuat soal'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSemuaProvider)),
        data: (_) {
          if (tampil == null) {
            // Isian yang belum disimpan tidak ikut hilang bersama soalnya.
            if (_terakhir case final akhir? when akhir.id == widget.soalId && (_kontrol?.berubah ?? false)) {
              return _Isi(state: this, soal: akhir, program: program, pemilih: pemilih, dihapus: !_sibuk && satu!.hasValue);
            }
            return satu!.when(
              loading: () => const Memuat(pesan: 'Memuat soal'),
              error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSatuProvider(widget.soalId))),
              data: (_) => const PesanGalat('Soal tidak ditemukan.'),
            );
          }
          final isi = _Isi(
            state: this,
            soal: tampil,
            bernomor: bernomor,
            program: program,
            pemilih: pemilih,
            adaBerikutnya: susunan?.berikutnyaDitinjau(tampil.id, _filter) != null,
          );
          return susunan == null || bernomor == null ? isi : _denganNomor(susunan, bernomor, program, isi);
        },
      ),
      aksi: [
        if (tampil != null && tampil.bisaDihapusAdmin)
          IconButton(tooltip: 'Hapus soal', icon: const Icon(Icons.delete_outline), onPressed: _sibuk ? null : () => _hapus(tampil)),
      ],
    );
  }

  /// [isi] dengan bilah nomor di atasnya, panel nomor di kiri bila cukup lebar, dan tombol panah keyboard. Selama mengubah isi,
  /// panah dipakai kolom teks dan panel samping disembunyikan: formulir dan pratinjau perlu seluruh lebar.
  Widget _denganNomor(SusunanBank susunan, SoalBernomor soal, List<ProgramBimbel> program, Widget isi) {
    final sebelum = susunan.tetangga(soal.id, _filter, -1);
    final sesudah = susunan.tetangga(soal.id, _filter, 1);
    final jumlah = susunan.modulMapel(soal.butir.mapel)?.soal.length ?? 0;
    final mengubah = _kontrol != null;
    return CallbackShortcuts(
      bindings: mengubah
          ? const {}
          : {
              if (sebelum != null) const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _pindah(sebelum.id),
              if (sesudah != null) const SingleActivator(LogicalKeyboardKey.arrowRight): () => _pindah(sesudah.id),
            },
      child: Focus(
        focusNode: _fokus,
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, c) {
            final samping = !mengubah && c.maxWidth >= 900;
            final kolom = Column(
              children: [
                BilahNomor(
                  letak: '${namaMapelBank(soal.butir.mapel, program)}, nomor ${soal.nomor} dari $jumlah',
                  letakPendek: '${singkatanMapelBank(soal.butir.mapel, program)} ${soal.nomor} dari $jumlah',
                  keterangan: _filter.kosong ? null : 'Filter: ${_filter.keterangan}',
                  sebelumnya: _sibuk || sebelum == null ? null : () => _pindah(sebelum.id),
                  berikutnya: _sibuk || sesudah == null ? null : () => _pindah(sesudah.id),
                  bukaPanel: samping ? null : _bukaPanel,
                ),
                Expanded(child: isi),
              ],
            );
            if (!samping) return kolom;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 340,
                  child: PanelNomorBank(
                    susunan: susunan,
                    aktif: soal,
                    filter: _filter,
                    program: program,
                    padaPilih: _sibuk ? null : (s) => _pindah(s.id),
                    padaFilter: _gantiFilter,
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: kolom),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Isi extends StatelessWidget {
  const _Isi({
    required this.state,
    required this.soal,
    this.bernomor,
    required this.program,
    required this.pemilih,
    this.adaBerikutnya = false,
    this.dihapus = false,
  });

  /// Ada soal lain yang menunggu keputusan: tampilkan "Setujui & berikutnya".
  final bool adaBerikutnya;

  /// Soalnya sudah tidak ada, tetapi isiannya belum disimpan.
  final bool dihapus;

  final _HalamanTinjauSoalState state;

  /// Null untuk soal baru.
  final SoalBank? soal;

  /// Null untuk soal baru dan soal di luar batas daftar.
  final SoalBernomor? bernomor;
  final List<ProgramBimbel> program;
  final PemilihGambar? pemilih;

  /// Kepala soal yang sudah ada: status, mapel, penulis, waktu, pemakaian, dan catatan.
  List<Widget> _kepalaSoal(BuildContext context, SoalBank soal) {
    final tema = Theme.of(context);
    final penulis = soal.penulisNama.trim().isEmpty ? 'Penulis tidak diketahui' : soal.penulisNama;
    final asal = asalSoal(soal.id);
    final jenis = JenisSoal.dari(soal);
    final pemakaian = bernomor ?? SoalBernomor(nomor: 0, butir: soal, dipakai: soal.dipakaiDi);
    return [
      Wrap(
        spacing: Jarak.s2,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Label(jenis.label, nada: nadaJenis(jenis), ikon: ikonJenis(jenis)),
          Text(namaMapelBank(soal.mapel, program), style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          Text('· ${soal.tipe.label}', style: tema.textTheme.bodySmall),
        ],
      ),
      const SizedBox(height: Jarak.s2),
      if (jenis == JenisSoal.drafTentor) ...[
        Text('Belum diajukan. Kamu bisa menyetujuinya sesudah penulisnya menekan Ajukan.', style: tema.textTheme.bodySmall),
        const SizedBox(height: Jarak.s2),
      ],
      Text('Penulis: $penulis', style: tema.textTheme.bodyMedium),
      if (soal.diperbarui != null) Text('Diperbarui ${formatTanggalSingkat(soal.diperbarui!)}', style: tema.textTheme.bodySmall),
      if (soal.ditinjauPada != null) Text('Ditinjau ${formatTanggalSingkat(soal.ditinjauPada!)}', style: tema.textTheme.bodySmall),
      if (soal.kelompok.isNotEmpty || soal.tingkat.isNotEmpty)
        Text(
          [if (soal.kelompok.isNotEmpty) 'Kelompok: ${soal.kelompok}', if (soal.tingkat.isNotEmpty) 'Tingkat: ${soal.tingkat}'].join(' · '),
          style: tema.textTheme.bodySmall,
        ),
      if (asal != null) Text('Asal: $asal', style: tema.textTheme.bodySmall),
      const SizedBox(height: Jarak.s3),
      BagianPemakaian(pemakaian),
      if (state._kontrol != null && state._pakai(soal) > 0) ...[
        const SizedBox(height: Jarak.s3),
        const Spanduk(
          nada: Nada.peringatan,
          labelIkon: 'Peringatan',
          pesan: 'Salinan soal ini di tryout tidak ikut berubah. Sesudah menyimpan di sini, buka tiap tryout di atas dan betulkan juga di sana.',
        ),
      ],
      if (soal.catatanAdmin.isNotEmpty) ...[const SizedBox(height: Jarak.s3), KotakCatatanAdmin(soal.catatanAdmin)],
      if (dihapus) ...[const SizedBox(height: Jarak.s3), const SpandukSoalDihapus()] else if (state._usang(soal)) ...[
        const SizedBox(height: Jarak.s3),
        SpandukSoalUsang(muat: () => state._pilihVersiTerbaru(soal), pertahankan: () => state._kontrol?.pakaiDasar(soal)),
      ],
      const SizedBox(height: Jarak.s4),
    ];
  }

  /// Kepala soal baru: pilihan mapel.
  List<Widget> _kepalaBaru(BuildContext context) => [
    DropdownButtonFormField<String>(
      style: Theme.of(context).textTheme.bodyLarge,
      initialValue: state._mapel,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Mapel soal', helperText: 'Tidak bisa diubah setelah disimpan.', helperMaxLines: 3),
      items: [
        for (final i in idMapelBank(program))
          DropdownMenuItem(
            value: i,
            child: Text(namaMapelBank(i, program), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: state._sibuk ? null : state._pilihMapel,
    ),
    const SizedBox(height: Jarak.s5),
  ];

  /// Peringatan di bawah soal yang belum punya pembahasan; null bila sudah ada, atau bila tentornya masih menulis.
  String? _tanpaPembahasan(SoalBank s) {
    final jenis = JenisSoal.dari(s);
    if (s.soal.pembahasan.trim().isNotEmpty || jenis == JenisSoal.drafTentor) return null;
    return 'Belum ada pembahasan. ${!jenis.bisaDisetujui
        ? 'Kamu bisa menambahkannya lewat Ubah isi.'
        : s.adaTentor
        ? 'Kamu tetap bisa menyetujui soal ini, atau minta revisi supaya penulisnya melengkapi.'
        : 'Kamu tetap bisa menyetujui soal ini, atau menambahkannya lewat Ubah isi.'}';
  }

  /// Tombol tinjau. Di ponsel hanya Ubah isi dan satu tombol utama yang tampil; sisanya di menu, supaya bilah tetap satu baris.
  Widget _aksiTinjau(BuildContext context, SoalBank s) {
    final sibuk = state._sibuk;
    final bisaSetujui = JenisSoal.dari(s).bisaDisetujui;
    final lain = <({String teks, VoidCallback tekan})>[
      if (s.status == StatusBank.perluRevisi || s.status == StatusBank.disetujui)
        (teks: 'Kembalikan ke diajukan', tekan: () => state._kembalikan(s)),
      if (s.adaTentor && (s.status == StatusBank.diajukan || s.status == StatusBank.disetujui))
        (teks: 'Minta revisi', tekan: () => state._mintaRevisi(s)),
      if (bisaSetujui && adaBerikutnya) (teks: 'Setujui', tekan: () => state._setujui(s)),
    ];
    final ubah = OutlinedButton.icon(
      onPressed: sibuk ? null : () => state._mulaiUbah(s),
      icon: const Icon(Icons.edit_outlined),
      label: const Text('Ubah isi'),
    );
    final utama = !bisaSetujui
        ? null
        : FilledButton(
            onPressed: sibuk ? null : () => state._setujui(s, lanjut: adaBerikutnya),
            child: Text(adaBerikutnya ? 'Setujui & berikutnya' : 'Setujui', textAlign: TextAlign.center),
          );
    if (MediaQuery.sizeOf(context).width >= 600) {
      return Wrap(
        spacing: Jarak.s3,
        runSpacing: Jarak.s2,
        alignment: WrapAlignment.end,
        children: [ubah, for (final a in lain) OutlinedButton(onPressed: sibuk ? null : a.tekan, child: Text(a.teks)), ?utama],
      );
    }
    return Row(
      children: [
        if (lain.isNotEmpty)
          PopupMenuButton<VoidCallback>(
            tooltip: 'Tindakan lain',
            enabled: !sibuk,
            // Seperti lembar nomor: ikut tertutup saat Back peramban mengganti soal, supaya keputusan tidak jatuh ke soal lain.
            useRootNavigator: true,
            onSelected: (tekan) => tekan(),
            itemBuilder: (_) => [for (final a in lain) PopupMenuItem(value: a.tekan, child: Text(a.teks))],
          ),
        if (utama == null) Expanded(child: ubah) else ...[
          IconButton(tooltip: 'Ubah isi', onPressed: sibuk ? null : () => state._mulaiUbah(s), icon: const Icon(Icons.edit_outlined)),
          const SizedBox(width: Jarak.s2),
          Expanded(child: utama),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soal = this.soal;
    final k = state._kontrol;
    final sibuk = state._sibuk;
    final mengubah = k != null;
    // Soal baru dan draf buatan admin disimpan sebagai draf atau langsung disetujui.
    final milikAdmin = soal == null || soal.drafAdmin;

    final butir = mengubah ? k.bentuk(id: soal?.id ?? '', mapel: soal?.mapel ?? state._mapel ?? '', status: soal?.status ?? StatusBank.draf) : soal!;
    final stimulus = butir.stimulus?.keStimulus();

    final kepala = soal == null ? _kepalaBaru(context) : _kepalaSoal(context, soal);

    final form = IsianTerkunci(
      terkunci: sibuk,
      child: k == null
          ? const SizedBox.shrink()
          : FormulirBank(key: ObjectKey(k), kontrol: k, unggah: state._unggah, periksaGambar: periksaGambarBank, pemilihGambar: pemilih),
    );

    final Widget isi;
    // Layar lebar: formulir dan pratinjau berdampingan, seperti editor soal tryout.
    final berdampingan = MediaQuery.sizeOf(context).width >= 1200;
    if (mengubah && berdampingan) {
      isi = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: GulirIsian(
              padding: const EdgeInsets.all(Jarak.s5),
              children: [
                ...kepala,
                form,
                const SizedBox(height: Jarak.s6),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          SizedBox(
            width: 480,
            child: ListView(
              padding: const EdgeInsets.all(Jarak.s5),
              children: [PratinjauSoal(soal: butir.soal, stimulus: stimulus)],
            ),
          ),
        ],
      );
    } else if (mengubah) {
      isi = GulirIsian(
        padding: const EdgeInsets.all(Jarak.s4),
        children: [
          Lebar(
            padding: EdgeInsets.zero,
            maks: 960,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...kepala,
                form,
                const SizedBox(height: Jarak.s6),
                RepaintBoundary(child: PratinjauSoal(soal: butir.soal, stimulus: stimulus)),
                const SizedBox(height: Jarak.s6),
              ],
            ),
          ),
        ],
      );
    } else {
      isi = ListView(
        // Pindah nomor memulai soal berikutnya dari atas.
        key: ValueKey('isi-${soal?.id}'),
        padding: const EdgeInsets.all(Jarak.s4),
        children: [
          Lebar(
            padding: EdgeInsets.zero,
            maks: 960,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...kepala,
                PratinjauSoal.selebarHalaman(soal: butir.soal, stimulus: stimulus),
                if (_tanpaPembahasan(butir) case final teks?) ...[
                  const SizedBox(height: Jarak.s4),
                  Spanduk(nada: Nada.peringatan, labelIkon: 'Peringatan', pesan: teks),
                ],
                const SizedBox(height: Jarak.s6),
              ],
            ),
          ),
        ],
      );
    }

    final Widget aksi;
    final usang = soal != null && !dihapus && state._usang(soal);
    final mati = sibuk || usang || dihapus || (k?.mengunggah ?? false);
    if (mengubah) {
      aksi = Wrap(
        spacing: Jarak.s3,
        runSpacing: Jarak.s2,
        alignment: WrapAlignment.end,
        children: [
          if (soal != null) OutlinedButton(onPressed: sibuk ? null : state._batalUbah, child: const Text('Batal')),
          if (milikAdmin) ...[
            OutlinedButton(onPressed: mati ? null : () => state._simpanAdmin(soal, setujui: false), child: const Text('Simpan draf')),
            FilledButton(onPressed: mati ? null : () => state._simpanAdmin(soal, setujui: true), child: const Text('Simpan dan setujui')),
          ] else
            FilledButton(onPressed: mati ? null : () => state._simpanUbah(soal), child: const Text('Simpan perubahan')),
        ],
      );
    } else {
      aksi = _aksiTinjau(context, butir);
    }

    return Column(
      children: [
        Expanded(child: isi),
        // Bilah aksi rata (tanpa bayangan) dengan garis tipis di atasnya, seperti bilah bawah lain di portal.
        Material(
          key: state._kunciBilah,
          color: tema.colorScheme.surface,
          shape: const Border(top: BorderSide(color: Warna.garis)),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (sibuk && !state._tertunda) const Padding(padding: EdgeInsets.only(bottom: Jarak.s2), child: LinearProgressIndicator()),
                  if (k?.mengunggah ?? false) const Padding(padding: EdgeInsets.only(bottom: Jarak.s2), child: TungguGambar()),
                  if (usang || dihapus) Padding(padding: const EdgeInsets.only(bottom: Jarak.s2), child: TungguVersi(dihapus: dihapus)),
                  aksi,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Dialog catatan revisi: catatan wajib diisi dan paling banyak `Kontrak.batasCatatanAdminMaks` karakter.
class _DialogRevisi extends ConsumerStatefulWidget {
  const _DialogRevisi({required this.tersimpan, this.ketikan, this.galat});

  /// Catatan yang sekarang tersimpan di soalnya.
  final String tersimpan;

  /// Catatan yang tadi ditolak server, dan pesannya.
  final String? ketikan;
  final String? galat;

  @override
  ConsumerState<_DialogRevisi> createState() => _DialogRevisiState();
}

class _DialogRevisiState extends ConsumerState<_DialogRevisi> with LaporIsianDialog {
  late final TextEditingController _catatan = TextEditingController(text: widget.ketikan ?? widget.tersimpan);
  late String? _galat = widget.galat;

  bool get _berubah => _catatan.text.trim() != widget.tersimpan.trim();

  @override
  void initState() {
    super.initState();
    _catatan.addListener(_lapor);
    laporIsian(_berubah);
  }

  void _lapor() {
    setState(() {});
    laporIsian(_berubah);
  }

  /// Batal dan tombol mundur: catatan yang belum dikirim ditanyakan dulu.
  Future<void> _batal() async {
    if (_berubah && !await tanyaBuangIsian(isi: 'Catatan revisi yang belum dikirim akan hilang.')) return;
    if (mounted) tutupIsian();
  }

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
    tutupIsian(c);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_berubah,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_batal());
    },
    child: _dialog(context),
  );

  Widget _dialog(BuildContext context) => AlertDialog(
    title: const Text('Minta revisi'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Tulis bagian yang perlu diperbaiki. Penulis akan membaca catatan ini.'),
            const SizedBox(height: Jarak.s3),
            TextField(
              controller: _catatan,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(labelText: 'Catatan revisi', alignLabelWithHint: true, errorText: _galat, errorMaxLines: 5),
              onChanged: (_) {
                if (_galat != null) setState(() => _galat = null);
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: _batal, child: const Text('Batal')),
      FilledButton(onPressed: _kirim, child: const Text('Kirim revisi')),
    ],
  );
}
