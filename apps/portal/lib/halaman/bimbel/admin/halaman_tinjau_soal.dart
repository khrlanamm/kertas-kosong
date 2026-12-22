import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show programAdminProvider;
import '../../../data/model.dart' show Stimulus, Ujian;
import '../../../data/providers.dart' show authProvider, penggunaProvider, semuaUjianProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_bank.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/editor_konten.dart' show PemilihGambar;
import '../../../widget/umum.dart';
import '../../admin/editor_soal.dart' show PratinjauSoal;
import '../banksoal/formulir_bank.dart';
import '../banksoal/penyedia_bank.dart';
import '../banksoal/tampilan_bank.dart';

/// Tinjau satu butir bank soal (rute /admin/bank-soal/:soalId): tampilan seperti peserta dengan kunci dan pembahasan, lalu
/// setujui, minta revisi, kembalikan ke antrean, atau ubah isi. Id `baru` membuat soal buatan admin (tanpa program), yang
/// disimpan sebagai draf atau langsung disetujui (A-173).
///
/// Soal Diajukan bisa disetujui lalu langsung pindah ke soal berikutnya di antrean Diajukan ("Setujui & berikutnya"), dengan
/// urutan dan saringan [mapel] yang sama dengan tab Diajukan di daftar bank soal.
class HalamanTinjauSoal extends ConsumerStatefulWidget {
  const HalamanTinjauSoal({super.key, required this.soalId, this.mapel});

  final String soalId;

  /// Saringan mapel antrean asal (query `mapel`); null = semua mapel.
  final String? mapel;

  @override
  ConsumerState<HalamanTinjauSoal> createState() => _HalamanTinjauSoalState();
}

class _HalamanTinjauSoalState extends ConsumerState<HalamanTinjauSoal> {
  /// Terisi saat mode ubah isi, dan sejak awal untuk soal baru.
  KontrolBank? _kontrol;
  bool _sibuk = false;

  /// Mapel soal baru.
  String? _mapel;
  late final PenandaSuntingan _penanda;

  bool get _baru => widget.soalId == 'baru';
  bool get _berubah => _kontrol?.berubah ?? false;

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    if (_baru) {
      _kontrol = KontrolBank()
        ..siapkanBaru()
        ..addListener(_perbarui);
    }
  }

  @override
  void dispose() {
    _penanda.lepas(this);
    _kontrol?.dispose();
    super.dispose();
  }

  void _keluar() => context.canPop() ? context.pop() : context.go(Rute.adminBankSoal);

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

  void _mulaiUbah(SoalBank soal) {
    final k = KontrolBank()..isiDari(soal);
    k.addListener(_perbarui);
    setState(() => _kontrol = k);
  }

  void _perbarui() {
    // Penjaga rute (onExit di rute.dart) membaca tanda ini untuk Back peramban dan navigasi lain di luar tombol kembali.
    _penanda.atur(this, _berubah, lingkup: Rute.adminBankSoalDetail(widget.soalId));
    if (mounted) setState(() {});
  }

  void _pilihMapel(String? mapel) => setState(() => _mapel = mapel);

  /// Gambar admin masuk ke folder Storage miliknya sendiri (`bank/{uid}/`), juga pada soal tulisan orang lain.
  Future<String> _unggah(Uint8List data, String nama, String mime) async {
    final uid = await _uidAdmin();
    if (uid == null) throw const GalatBimbel(kode: 'unauthenticated', pesan: 'Silakan masuk terlebih dahulu.');
    return ref.read(tulisBankProvider).unggahGambar(uid, data, nama);
  }

  void _akhiriUbah() {
    _penanda.lepas(this);
    final k = _kontrol;
    setState(() => _kontrol = null);
    // Dibuang setelah bingkai berikutnya supaya formulir yang masih terpasang tidak memakai pengendali yang sudah dibuang.
    WidgetsBinding.instance.addPostFrameCallback((_) => k?.dispose());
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

  /// Antrean Diajukan dengan saringan mapel halaman ini (urutan sama dengan tab Diajukan).
  SaringanBank get _saringanAntrean => SaringanBank(status: StatusBank.diajukan, mapel: widget.mapel);

  /// Id soal sesudah [soal] di antrean Diajukan yang sudah termuat: butir sesudahnya, atau butir lain pertama bila [soal]
  /// yang terakhir. Null bila antrean belum termuat atau tidak ada soal lain.
  String? _berikutnya(SoalBank soal, List<SoalBank>? antrean) {
    if (antrean == null) return null;
    final lain = [for (final s in antrean) if (s.id != soal.id) s];
    if (lain.isEmpty) return null;
    final i = antrean.indexWhere((s) => s.id == soal.id);
    final sesudah = i < 0 ? null : antrean.skip(i + 1).firstOrNull;
    return (sesudah ?? lain.first).id;
  }

  /// Setujui [soal]. [lanjut] true: pindah ke soal berikutnya di antrean. Soal diajukan yang merupakan butir terakhir antrean
  /// kembali ke daftar sesudah disetujui.
  Future<void> _setujui(SoalBank soal, {bool lanjut = false}) async {
    final masalah = soal.periksa();
    if (masalah != null) {
      tampilkanPesan(context, 'Soal belum lengkap, jadi belum bisa disetujui. $masalah', galat: true);
      return;
    }
    // Ditentukan sebelum menulis: sesudah disetujui, soal ini keluar dari antrean.
    final antrean = soal.status == StatusBank.diajukan ? ref.read(bankSoalAntreanProvider(_saringanAntrean)).value : null;
    final berikutnya = _berikutnya(soal, antrean);
    final habis = antrean != null && berikutnya == null;
    final uid = await _uidAdmin();
    if (!mounted) return;
    if (uid == null) {
      tampilkanPesan(context, 'Silakan masuk terlebih dahulu.', galat: true);
      return;
    }
    final ok = await _jalankan(
      () => ref.read(tulisBankProvider).setujui(soal.id, uid),
      habis ? 'Soal disetujui. Antrean sudah habis.' : 'Soal disetujui.',
      'Gagal menyetujui',
    );
    if (!ok || !mounted) return;
    if (lanjut && berikutnya != null) {
      context.pushReplacement(Rute.adminBankSoalDetail(berikutnya, mapel: widget.mapel));
    } else if (habis) {
      _keluar();
    }
  }

  Future<void> _mintaRevisi(SoalBank soal) async {
    final catatan = await showDialog<String>(context: context, barrierDismissible: false, builder: (_) => _DialogRevisi(awal: soal.catatanAdmin));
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

  /// Simpan soal baru atau draf buatan admin: tetap `draf`, atau langsung `disetujui` ([setujui] true). Draf boleh setengah
  /// jadi; yang disetujui wajib lengkap. [lama] null berarti soal baru.
  Future<void> _simpanAdmin(SoalBank? lama, {required bool setujui}) async {
    final k = _kontrol;
    if (k == null) return;
    final mapel = lama?.mapel ?? _mapel;
    if (mapel == null) {
      tampilkanPesan(context, 'Pilih mapel soal dulu.', galat: true);
      return;
    }
    final status = setujui ? StatusBank.disetujui : StatusBank.draf;
    final butir = k.bentuk(id: lama?.id ?? '', mapel: mapel, status: status);
    final masalah = periksaSebelumSimpanBank(butir, lengkap: setujui);
    if (masalah != null) {
      tampilkanPesan(context, masalah, galat: true);
      return;
    }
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
      setujui ? 'Soal disimpan dan disetujui.' : (lama == null ? 'Draf tersimpan. Lihat di tab Draf.' : 'Draf tersimpan.'),
      'Gagal menyimpan',
    );
    if (!ok || !mounted) return;
    if (lama != null) {
      _akhiriUbah();
      return;
    }
    k.soal.berubah = false;
    _penanda.lepas(this);
    _keluar();
  }

  Future<void> _hapus(SoalBank soal) async {
    final ya = await konfirmasi(context, judul: 'Hapus soal ini?', isi: 'Soal yang dihapus tidak bisa dikembalikan.', ya: 'Hapus', bahaya: true);
    if (!ya || !mounted) return;
    final ok = await _jalankan(() => ref.read(tulisBankProvider).hapus(soal.id), 'Soal dihapus.', 'Gagal menghapus');
    if (!ok || !mounted) return;
    _kontrol?.soal.berubah = false;
    _penanda.lepas(this);
    _keluar();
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
        actions: [...aksi, const MenuAkun()],
      ),
      body: isi,
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Dipantau sejak awal supaya uid dan nama admin sudah siap saat tombol tindakan ditekan.
    ref.watch(authProvider);
    ref.watch(penggunaProvider);
    final program = ref.watch(programAdminProvider).value ?? const <ProgramBimbel>[];
    final ujian = ref.watch(semuaUjianProvider).value ?? const <Ujian>[];
    final pemilih = ref.watch(pemilihGambarBankProvider);
    List<SoalBank>? antrean;
    Widget badan(SoalBank? soal) =>
        _Isi(state: this, soal: soal, program: program, ujian: ujian, pemilih: pemilih, adaBerikutnya: soal != null && _berikutnya(soal, antrean) != null);
    if (_baru) return _rangka(badan(null));
    final data = ref.watch(bankSoalSemuaProvider);
    final diDaftar = data.value?.where((s) => s.id == widget.soalId).firstOrNull;
    // Daftar hanya memuat 300 butir terbaru; butir lama dibaca sendiri supaya tetap bisa ditinjau.
    final satu = data.hasValue && diDaftar == null ? ref.watch(bankSoalSatuProvider(widget.soalId)) : null;
    final tampil = diDaftar ?? satu?.value;
    // Antrean Diajukan dipantau selama soal ini diajukan, untuk tombol "Setujui & berikutnya".
    if (tampil?.status == StatusBank.diajukan) antrean = ref.watch(bankSoalAntreanProvider(_saringanAntrean)).value;
    return _rangka(
      data.when(
        loading: () => const Memuat(pesan: 'Memuat soal'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSemuaProvider)),
        data: (_) {
          if (tampil != null) return badan(tampil);
          return satu!.when(
            loading: () => const Memuat(pesan: 'Memuat soal'),
            error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSatuProvider(widget.soalId))),
            data: (_) => const PesanGalat('Soal tidak ditemukan.'),
          );
        },
      ),
      aksi: [
        if (tampil != null && tampil.drafAdmin)
          IconButton(tooltip: 'Hapus soal', icon: const Icon(Icons.delete_outline), onPressed: _sibuk ? null : () => _hapus(tampil)),
      ],
    );
  }
}

class _Isi extends StatelessWidget {
  const _Isi({required this.state, required this.soal, required this.program, required this.ujian, required this.pemilih, this.adaBerikutnya = false});

  /// Ada soal lain di antrean Diajukan: tampilkan "Setujui & berikutnya".
  final bool adaBerikutnya;

  final _HalamanTinjauSoalState state;

  /// Null untuk soal baru.
  final SoalBank? soal;
  final List<ProgramBimbel> program;
  final List<Ujian> ujian;
  final PemilihGambar? pemilih;

  /// Kepala soal yang sudah ada: status, mapel, penulis, waktu, pemakaian, dan catatan.
  List<Widget> _kepalaSoal(BuildContext context, SoalBank soal) {
    final tema = Theme.of(context);
    final penulis = soal.penulisNama.trim().isEmpty ? 'Penulis tidak diketahui' : soal.penulisNama;
    String judulUjian(String id) => ujian.where((u) => u.id == id).firstOrNull?.judul ?? id;
    final pemakaian = {for (final p in soal.dipakaiDi) p.ujianId};
    return [
      Wrap(
        spacing: Jarak.s2,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          LabelStatusBank(soal.status),
          Text(namaMapelBank(soal.mapel, program), style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          Text('· ${soal.tipe.label}', style: tema.textTheme.bodySmall),
        ],
      ),
      const SizedBox(height: Jarak.s2),
      Text('Penulis: $penulis', style: tema.textTheme.bodyMedium),
      if (soal.diperbarui != null) Text('Diperbarui ${formatTanggalSingkat(soal.diperbarui!)}', style: tema.textTheme.bodySmall),
      if (soal.ditinjauPada != null) Text('Ditinjau ${formatTanggalSingkat(soal.ditinjauPada!)}', style: tema.textTheme.bodySmall),
      if (soal.kelompok.isNotEmpty || soal.tingkat.isNotEmpty)
        Text(
          [if (soal.kelompok.isNotEmpty) 'Kelompok: ${soal.kelompok}', if (soal.tingkat.isNotEmpty) 'Tingkat: ${soal.tingkat}'].join(' · '),
          style: tema.textTheme.bodySmall,
        ),
      if (pemakaian.isNotEmpty) ...[
        const SizedBox(height: Jarak.s2),
        Label('Sudah dipakai di ${pemakaian.length} tryout: ${pemakaian.map(judulUjian).join(', ')}', warna: Warna.tintaTua),
      ],
      if (soal.catatanAdmin.isNotEmpty) ...[const SizedBox(height: Jarak.s3), KotakCatatanAdmin(soal.catatanAdmin)],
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
      onChanged: state._pilihMapel,
    ),
    const SizedBox(height: Jarak.s5),
  ];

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
    final stimulus = butir.stimulus == null ? null : Stimulus(id: '', subtesId: '', judul: butir.stimulus!.judul, teks: butir.stimulus!.teks);

    final kepala = soal == null ? _kepalaBaru(context) : _kepalaSoal(context, soal);

    final Widget isi;
    // Layar lebar: formulir dan pratinjau berdampingan, seperti editor soal tryout.
    final berdampingan = MediaQuery.sizeOf(context).width >= 1200;
    if (mengubah && berdampingan) {
      isi = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(Jarak.s5),
              children: [
                ...kepala,
                FormulirBank(kontrol: k, unggah: state._unggah, periksaGambar: periksaGambarBank, pemilihGambar: pemilih),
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
      isi = ListView(
        padding: const EdgeInsets.all(Jarak.s4),
        children: [
          Lebar(
            padding: EdgeInsets.zero,
            maks: 960,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...kepala,
                FormulirBank(kontrol: k, unggah: state._unggah, periksaGambar: periksaGambarBank, pemilihGambar: pemilih),
                const SizedBox(height: Jarak.s6),
                PratinjauSoal(soal: butir.soal, stimulus: stimulus),
                const SizedBox(height: Jarak.s6),
              ],
            ),
          ),
        ],
      );
    } else {
      isi = ListView(
        padding: const EdgeInsets.all(Jarak.s4),
        children: [
          Lebar(
            padding: EdgeInsets.zero,
            maks: 960,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...kepala,
                PratinjauSoal(soal: butir.soal, stimulus: stimulus, judul: 'Tampilan peserta (dengan kunci dan pembahasan)'),
                const SizedBox(height: Jarak.s6),
              ],
            ),
          ),
        ],
      );
    }

    final List<Widget> tombol;
    if (mengubah) {
      tombol = [
        if (soal != null) OutlinedButton(onPressed: sibuk ? null : state._batalUbah, child: const Text('Batal')),
        if (milikAdmin) ...[
          OutlinedButton(onPressed: sibuk ? null : () => state._simpanAdmin(soal, setujui: false), child: const Text('Simpan draf')),
          FilledButton(onPressed: sibuk ? null : () => state._simpanAdmin(soal, setujui: true), child: const Text('Simpan dan setujui')),
        ] else
          FilledButton(onPressed: sibuk ? null : () => state._simpanUbah(soal), child: const Text('Simpan perubahan')),
      ];
    } else {
      final s = butir;
      tombol = [
        OutlinedButton.icon(onPressed: sibuk ? null : () => state._mulaiUbah(s), icon: const Icon(Icons.edit_outlined), label: const Text('Ubah isi')),
        if (s.status == StatusBank.perluRevisi || s.status == StatusBank.disetujui)
          OutlinedButton(onPressed: sibuk ? null : () => state._kembalikan(s), child: const Text('Kembalikan ke diajukan')),
        if (s.status == StatusBank.diajukan || s.status == StatusBank.disetujui)
          OutlinedButton(onPressed: sibuk ? null : () => state._mintaRevisi(s), child: const Text('Minta revisi')),
        if ((s.status == StatusBank.diajukan || s.drafAdmin) && adaBerikutnya) ...[
          OutlinedButton(onPressed: sibuk ? null : () => state._setujui(s), child: const Text('Setujui')),
          FilledButton(onPressed: sibuk ? null : () => state._setujui(s, lanjut: true), child: const Text('Setujui & berikutnya')),
        ] else if (s.status == StatusBank.diajukan || s.drafAdmin)
          FilledButton(onPressed: sibuk ? null : () => state._setujui(s), child: const Text('Setujui')),
      ];
    }

    return Column(
      children: [
        Expanded(child: isi),
        // Bilah aksi rata (tanpa bayangan) dengan garis tipis di atasnya, seperti bilah bawah lain di portal.
        Material(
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
                  if (sibuk) const Padding(padding: EdgeInsets.only(bottom: Jarak.s2), child: LinearProgressIndicator()),
                  Wrap(spacing: Jarak.s3, runSpacing: Jarak.s2, alignment: WrapAlignment.end, children: tombol),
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
            const SizedBox(height: Jarak.s3),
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
