import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/providers_bimbel.dart' show keanggotaanSayaProvider;
import '../../../data/providers.dart' show authProvider, penggunaProvider;
import '../../../layanan/batas_tulis.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_bank.dart';
import '../../../rute_bimbel/buka_halaman.dart' show tungguTeratas;
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/teks_soal.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/editor_konten.dart' show TungguGambar;
import '../../../widget/spanduk.dart';
import '../../../widget/spanduk_tertunda.dart';
import '../../../widget/umum.dart';
import '../../admin/editor_soal.dart' show PratinjauSoal;
import 'formulir_bank.dart';
import 'penyedia_bank.dart';
import 'tampilan_bank.dart';

/// Editor soal tentor (rute /soal-saya/:soalId; "baru" membuat). Draf dan soal yang perlu revisi bisa diubah, disimpan sebagai
/// draf, atau diajukan; soal yang sudah diajukan atau disetujui hanya bisa dilihat. Tulis dokumen mengikuti firestore.rules.
class HalamanEditorSoalSaya extends ConsumerStatefulWidget {
  const HalamanEditorSoalSaya({super.key, required this.soalId, this.dari});

  final String soalId;

  /// Soal lain milik tentor ini yang mapel, bacaan, dan kelompoknya dipakai lagi di soal baru.
  final String? dari;

  @override
  ConsumerState<HalamanEditorSoalSaya> createState() => _HalamanEditorSoalSayaState();
}

class _HalamanEditorSoalSayaState extends ConsumerState<HalamanEditorSoalSaya> {
  KontrolBank _kontrol = KontrolBank();
  bool _diisi = false;
  bool _sibuk = false;

  /// Simpanannya menunggu koneksi. Formulirnya tetap terkunci ([_sibuk]), tetapi halamannya boleh ditinggalkan.
  bool _tertunda = false;
  String? _mapel;

  /// Isi terakhir soal ini. Dipakai bila soalnya dihapus selagi masih ada isian yang belum disimpan.
  SoalBank? _terakhir;
  late final PenandaSuntingan _penanda;

  bool get _baru => widget.soalId == 'baru';

  /// Ada perubahan yang hilang bila halaman ini ditinggalkan. Yang tertunda tidak hilang: terkirim sendiri.
  bool get _berubah => _kontrol.berubah && !_tertunda;

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    _kontrol.addListener(_perbarui);
  }

  void _perbarui() {
    // Penjaga rute (onExit di rute.dart) membaca tanda ini untuk Back peramban dan navigasi lain di luar tombol kembali.
    _penanda.atur(this, _berubah, lingkup: Rute.soalSayaDetail(widget.soalId));
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _penanda.lepas(this);
    _kontrol
      ..removeListener(_perbarui)
      ..dispose();
    super.dispose();
  }

  /// Isi soalnya berganti selagi terbuka di sini. Selama menyimpan, yang datang adalah tulisan sendiri.
  bool _usang(SoalBank soal) => !_sibuk && _kontrol.usang(soal);

  /// Formulir baru dari isi [soal] yang terbaru; isian yang lama dibuang. Kontrol lamanya dibuang sesudah bingkai ini, karena
  /// formulir yang masih terpasang memakainya.
  void _muatUlang(SoalBank soal) {
    final lama = _kontrol..removeListener(_perbarui);
    WidgetsBinding.instance.addPostFrameCallback((_) => lama.dispose());
    _kontrol = KontrolBank()
      ..isiDari(soal)
      ..addListener(_perbarui);
    _penanda.lepas(this);
  }

  Future<String> _unggah(Uint8List data, String tipe) async {
    final uid = (await ref.read(authProvider.future))?.uid;
    if (uid == null) throw const GalatBimbel(kode: 'unauthenticated', pesan: 'Silakan masuk terlebih dahulu.');
    return ref.read(tulisBankProvider).unggahGambar(uid, data);
  }

  /// Keluar dari editor. Editor yang dibuka dengan push (dari daftar atau beranda) di-pop supaya riwayat dan posisi halaman
  /// sebelumnya utuh; editor yang dibuka langsung lewat tautan tidak punya halaman sebelumnya, jadi menuju daftar.
  void _keluar() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Rute.soalSaya);
    }
  }

  /// True bila editor boleh ditinggalkan: tidak ada perubahan yang belum disimpan, atau pengguna memilih membuangnya.
  Future<bool> _bolehDitinggalkan() async {
    if (!_berubah) return true;
    final ya = await _penanda.tanya(
      () => konfirmasi(
        context,
        judul: 'Buang perubahan?',
        isi: 'Perubahan pada soal ini belum disimpan.',
        ya: 'Buang',
        bahaya: true,
      ),
    );
    if (!ya || !mounted) return false;
    // Sudah dikonfirmasi di sini: penjaga rute tidak perlu bertanya lagi.
    _penanda.lepas(this);
    return true;
  }

  /// Dipakai tombol kembali di bilah atas dan penjaga [PopScope] (tombol kembali sistem, gestur kembali): perubahan yang
  /// belum disimpan tidak dibuang tanpa konfirmasi.
  Future<void> _kembali() async {
    if (await _bolehDitinggalkan() && mounted) _keluar();
  }

  /// Soal baru dengan mapel, bacaan, dan kelompok soal [id]. Menggantikan halaman ini, jadi Back tetap menuju daftar.
  Future<void> _soalLainSebacaan(String id) async {
    if (await _bolehDitinggalkan() && mounted) context.pushReplacement(Rute.soalSayaSebacaan(id));
  }

  /// Simpan sebagai draf, atau ajukan ([ajukan] true). Pemeriksaan lokal mengikuti kontrak; rules tetap penentu akhir.
  Future<void> _simpan(AksesTentor akses, SoalBank? lama, {required bool ajukan}) async {
    final mapel = _baru ? _mapel : lama?.mapel;
    if (mapel == null || mapel.isEmpty) {
      tampilkanPesan(context, 'Pilih mapel soal dulu.', galat: true);
      return;
    }
    final status = ajukan ? StatusBank.diajukan : StatusBank.draf;
    final butir = _kontrol.bentuk(id: lama?.id ?? '', mapel: mapel, status: status);
    final masalah = periksaSebelumSimpanBank(butir, lengkap: ajukan) ?? _kontrol.soal.galatToleransi ?? masalahGambarLuar(butir.semuaIsi);
    if (masalah != null) {
      tampilkanPesan(context, masalah, galat: true);
      return;
    }
    if (ajukan) {
      final kontrol = _kontrol;
      final ya = await konfirmasi(
        context,
        judul: 'Ajukan soal ini?',
        isi:
            '${butir.soal.pembahasan.trim().isEmpty ? 'Pembahasan belum diisi, jadi peserta tidak akan melihat penjelasan soal ini. ' : ''}'
            'Setelah diajukan, soal tidak bisa diubah sampai panitia selesai memeriksanya.',
        ya: 'Ajukan',
      );
      if (!ya || !mounted) return;
      // Pertanyaannya bisa lama tidak dijawab, dan [butir] dibuat sebelum itu.
      final kini = lama == null ? null : ref.read(bankSoalSayaProvider).value?.where((s) => s.id == lama.id).firstOrNull;
      if (lama != null && kini == null) {
        tampilkanPesan(context, 'Soal ini sudah dihapus, jadi tidak bisa diajukan.', galat: true);
        return;
      }
      if (!identical(kontrol, _kontrol) || (kini != null && _usang(kini))) {
        tampilkanPesan(context, 'Soal ini baru saja diubah di tempat lain. Periksa isinya dulu, lalu ajukan lagi.', galat: true);
        return;
      }
    }
    setState(() => _sibuk = true);
    _kontrol.catatKirim(butir);
    try {
      final tulis = ref.read(tulisBankProvider);
      final nama = akses.nama.trim().isEmpty ? ref.read(penggunaProvider).value?.nama.trim() ?? '' : akses.nama.trim();
      await tungguTulis(
        () => lama == null
            ? tulis.buat(uid: akses.uid, nama: nama, programId: akses.programId, mapel: mapel, isi: butir, status: status)
            : tulis.ubahPenulis(lama.id, butir, status),
        tertunda: () {
          if (!mounted) return;
          _tertunda = true;
          _perbarui();
        },
        disampaikan: () => mounted,
      );
      if (!mounted) return;
      _kontrol.soal.berubah = false;
      _penanda.lepas(this);
      setState(() => _tertunda = false);
      tampilkanPesan(context, ajukan ? 'Soal diajukan ke panitia.' : 'Draf tersimpan.');
      if (await tungguTeratas(context) && mounted) context.go(Rute.soalSaya);
    } catch (e) {
      if (!mounted) return;
      final sempatTertunda = _tertunda;
      _sibuk = _tertunda = false;
      _perbarui();
      // Sempat tertunda: jawabannya bisa datang saat halaman ini sedang tidak dilihat.
      tampilkanPesan(context, pesanGagal('Gagal menyimpan', e), galat: true, menetap: sempatTertunda);
    }
  }

  Future<void> _hapus(SoalBank soal) async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus soal ini?',
      isi: 'Soal yang dihapus tidak bisa dikembalikan.',
      ya: 'Hapus',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    setState(() => _sibuk = true);
    try {
      await ref.read(tulisBankProvider).hapus(soal.id);
      if (!mounted) return;
      _kontrol.soal.berubah = false;
      _penanda.lepas(this);
      tampilkanPesan(context, 'Soal dihapus.');
      if (await tungguTeratas(context) && mounted) context.go(Rute.soalSaya);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sibuk = false);
      tampilkanPesan(context, pesanGagal('Gagal menghapus', e), galat: true);
    }
  }

  /// Kerangka halaman. [PopScope] menahan kembali sistem selama ada perubahan yang belum disimpan dan meminta konfirmasi lewat
  /// [_kembali] (pola yang sama dengan editor program admin).
  Widget _rangka(Widget isi, {String judul = 'Soal', List<Widget> aksi = const [], Widget? bawah}) => PopScope(
    canPop: !_berubah,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _kembali();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _kembali),
        title: Text(judul),
        actions: [...aksi, const MenuAkun()],
      ),
      body: HalamanTertunda(tertunda: _tertunda, isian: 'Soal ini', child: isi),
      bottomNavigationBar: bawah,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final akses = ref.watch(aksesTentorProvider);
    return akses.when(
      loading: () => _rangka(const Memuat(pesan: 'Memuat data tentor')),
      error: (e, _) => _rangka(PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(keanggotaanSayaProvider))),
      data: (a) {
        if (a == null) {
          return _rangka(
            const Lebar(
              child: Kosong(
                ikon: Icons.quiz_outlined,
                judul: 'Halaman ini untuk tentor',
                pesan: 'Soal ditulis oleh tentor yang sudah diterima di program.',
              ),
            ),
          );
        }
        if (_baru && widget.dari == null) return _tampilkan(a, null);
        final soal = ref.watch(bankSoalSayaProvider);
        return soal.when(
          loading: () => _rangka(const Memuat(pesan: 'Memuat soal')),
          error: (e, _) => _rangka(PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSayaProvider))),
          data: (daftar) {
            if (_baru) return _tampilkan(a, null, contoh: daftar.where((s) => s.id == widget.dari).firstOrNull);
            final lama = daftar.where((s) => s.id == widget.soalId).firstOrNull;
            if (lama != null) return _tampilkan(a, _terakhir = lama);
            // Isian yang belum disimpan tidak ikut hilang bersama soalnya.
            final terakhir = _terakhir;
            if (terakhir == null || !_kontrol.berubah) return _rangka(const PesanGalat('Soal tidak ditemukan.'));
            return _tampilkan(a, terakhir, dihapus: !_sibuk);
          },
        );
      },
    );
  }

  Widget _tampilkan(AksesTentor akses, SoalBank? lama, {SoalBank? contoh, bool dihapus = false}) {
    if (!_diisi) {
      _diisi = true;
      if (lama == null) {
        _kontrol.siapkanBaru();
        if (akses.mapel.length == 1) _mapel = akses.mapel.first.id;
        if (contoh != null) {
          if (akses.mapel.any((m) => m.id == contoh.mapel)) _mapel = contoh.mapel;
          _kontrol.isiBacaanDari(contoh);
        }
      } else {
        _kontrol.isiDari(lama);
      }
    }
    final bisaUbah = akses.bisaMenulis && (lama == null || lama.bisaDiubahPenulis);
    // Halamannya mengikuti dokumen selama belum ada isian sendiri.
    if (lama != null && _usang(lama) && (!bisaUbah || !_kontrol.berubah)) _muatUlang(lama);
    final usang = lama != null && !dihapus && _usang(lama);
    final mapel = lama?.mapel ?? _mapel;
    final judul = lama == null ? 'Soal baru' : (bisaUbah ? 'Ubah soal' : 'Lihat soal');

    final butir = _kontrol.bentuk(id: lama?.id ?? '', mapel: mapel ?? '');
    final stimulus = butir.stimulus?.keStimulus();
    final pratinjau = bisaUbah
        ? PratinjauSoal(soal: butir.soal, stimulus: stimulus)
        : PratinjauSoal.selebarHalaman(soal: butir.soal, stimulus: stimulus);
    final lebar = MediaQuery.sizeOf(context).width >= 1200;

    final kepala = <Widget>[
      if (lama != null)
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            LabelStatusBank(lama.status),
            Text(akses.namaMapel(lama.mapel), style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Warna.tinta700)),
          ],
        ),
      // Juga sesudah Simpan draf: statusnya menjadi draf, tetapi yang diminta panitia belum tentu selesai dikerjakan.
      if (lama != null && lama.bisaDiubahPenulis && lama.catatanAdmin.isNotEmpty) ...[
        const SizedBox(height: Jarak.s3),
        KotakCatatanAdmin(lama.catatanAdmin),
      ],
      if (lama != null && !bisaUbah) ...[
        const SizedBox(height: Jarak.s3),
        _Banner(
          lama.bisaDiubahPenulis
              ? akses.berakhir
                    ? 'Program sudah selesai, jadi soal ini tidak bisa diubah lagi.'
                    : 'Kamu belum punya mapel di slot mana pun. Hubungi panitia untuk mengubah soal ini.'
              : lama.status == StatusBank.disetujui
              ? 'Soal ini sudah disetujui panitia dan tidak bisa diubah.'
              : 'Soal ini sedang diperiksa panitia dan tidak bisa diubah dulu.',
        ),
      ],
      if (lama != null && !dihapus && lama.stimulus != null && akses.bisaMenulis) ...[
        const SizedBox(height: Jarak.s3),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _sibuk && !_tertunda ? null : () => _soalLainSebacaan(lama.id),
            icon: const Icon(Icons.add),
            label: const Text('Soal lain dengan bacaan ini'),
          ),
        ),
      ],
      if (lama == null && !akses.bisaMenulis) ...[
        _Banner(
          akses.berakhir
              ? 'Program sudah selesai, jadi soal baru tidak bisa dibuat.'
              : 'Kamu belum punya mapel di slot mana pun. Hubungi panitia untuk menulis soal.',
        ),
      ],
      if (lama == null && akses.bisaMenulis) ...[_PilihMapel(akses: akses, nilai: _mapel, ubah: _sibuk ? null : (m) => setState(() => _mapel = m))],
      if (lama != null && usang) ...[
        const SizedBox(height: Jarak.s3),
        SpandukSoalUsang(
          muat: () async {
            if (await _bolehDitinggalkan() && mounted) setState(() => _muatUlang(lama));
          },
          pertahankan: () => _kontrol.pakaiDasar(lama),
        ),
      ],
      if (dihapus) ...[const SizedBox(height: Jarak.s3), const SpandukSoalDihapus()],
      if (bisaUbah) const SizedBox(height: Jarak.s5),
    ];

    final form = bisaUbah
        ? IsianTerkunci(
            terkunci: _sibuk,
            child: FormulirBank(
              key: ObjectKey(_kontrol),
              kontrol: _kontrol,
              unggah: _unggah,
              periksaGambar: periksaGambarBank,
              pemilihGambar: ref.watch(pemilihGambarBankProvider),
            ),
          )
        : null;

    // Pratinjau di layar sempit dan mode baca: panel kertas tipis bersudut, terpisah jelas dari formulir di atasnya.
    final panelPratinjau = Container(
      padding: const EdgeInsets.all(Jarak.s4),
      decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rBesar, border: Border.all(color: Warna.garis)),
      child: pratinjau,
    );

    final Widget isi;
    if (form == null) {
      isi = ListView(
        padding: const EdgeInsets.all(Jarak.s4),
        children: [
          Lebar(
            padding: EdgeInsets.zero,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...kepala, const SizedBox(height: Jarak.s4), panelPratinjau]),
          ),
        ],
      );
    } else if (lebar) {
      // Layar lebar: formulir di kiri, pratinjau 480 dp di kanan sebagai kolom kertas tipis setinggi layar.
      isi = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GulirIsian(
              padding: const EdgeInsets.all(Jarak.s6),
              children: [...kepala, form],
            ),
          ),
          DecoratedBox(
            decoration: const BoxDecoration(
              color: Warna.tinta50,
              border: BorderDirectional(start: BorderSide(color: Warna.garis)),
            ),
            child: SizedBox(
              width: 480,
              child: ListView(padding: const EdgeInsets.all(Jarak.s6), children: [pratinjau]),
            ),
          ),
        ],
      );
    } else {
      isi = GulirIsian(
        padding: const EdgeInsets.all(Jarak.s4),
        children: [...kepala, form, const SizedBox(height: Jarak.s6), RepaintBoundary(child: panelPratinjau), const SizedBox(height: Jarak.s6)],
      );
    }

    final bool bisaHapus = lama != null && bisaUbah && !dihapus;
    final mati = _sibuk || _kontrol.mengunggah || usang || dihapus;
    return _rangka(
      isi,
      judul: judul,
      aksi: [
        if (bisaHapus)
          IconButton(
            tooltip: 'Hapus soal',
            icon: const Icon(Icons.delete_outline),
            onPressed: _sibuk ? null : () => _hapus(lama),
          ),
      ],
      // Bilah aksi bawah: putih dengan garis rambut di atas (bukan bayangan) supaya serasi dengan bilah atas.
      bawah: bisaUbah
          ? Material(
              color: Colors.white,
              shape: const Border(top: BorderSide(color: Warna.garis)),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_sibuk && !_tertunda) const Padding(padding: EdgeInsets.only(bottom: Jarak.s2), child: LinearProgressIndicator()),
                      if (_kontrol.mengunggah) const Padding(padding: EdgeInsets.only(bottom: Jarak.s2), child: TungguGambar()),
                      if (usang || dihapus) Padding(padding: const EdgeInsets.only(bottom: Jarak.s2), child: TungguVersi(dihapus: dihapus)),
                      Wrap(
                        spacing: Jarak.s3,
                        runSpacing: Jarak.s2,
                        alignment: WrapAlignment.end,
                        children: [
                          OutlinedButton(onPressed: mati ? null : () => _simpan(akses, lama, ajukan: false), child: const Text('Simpan draf')),
                          FilledButton(onPressed: mati ? null : () => _simpan(akses, lama, ajukan: true), child: const Text('Ajukan')),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

/// Pemberitahuan hanya baca (ikon gembok dengan label untuk pembaca layar).
class _Banner extends StatelessWidget {
  const _Banner(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Spanduk(ikon: Icons.lock_outline, labelIkon: 'Hanya baca', pesan: teks);
}

/// Pilihan mapel untuk soal baru: dropdown bila lebih dari satu mapel, teks bila hanya satu.
class _PilihMapel extends StatelessWidget {
  const _PilihMapel({required this.akses, required this.nilai, required this.ubah});

  final AksesTentor akses;
  final String? nilai;
  final ValueChanged<String?>? ubah;

  @override
  Widget build(BuildContext context) {
    if (akses.mapel.length == 1) {
      return Text('Mapel: ${akses.mapel.first.nama}', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700));
    }
    return DropdownButtonFormField<String>(
      style: Theme.of(context).textTheme.bodyLarge,
      initialValue: nilai,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Mapel soal', helperText: 'Pilih dari mapel yang kamu ampu. Tidak bisa diubah setelah disimpan.', helperMaxLines: 3),
      items: [
        for (final m in akses.mapel)
          DropdownMenuItem(
            value: m.id,
            child: Text(m.nama, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: ubah,
    );
  }
}
