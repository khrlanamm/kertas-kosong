import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_kabar.dart';
import '../../data/bimbel/providers_bimbel.dart';
import '../../data/bimbel/providers_kabar.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../layanan/bimbel/hasil_fungsi.dart';
import '../../layanan/bimbel/pilih_foto.dart';
import '../../layanan/bimbel/tulis_materi.dart' show BerkasPilihan;
import '../../tema.dart';
import '../../util/bimbel/gambar.dart' show masukanMaksByte;
import '../../util/bimbel/kabar.dart';
import '../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../util/waktu.dart';
import '../../widget/bimbel/foto_akun.dart' show perkecilGambar, pesanFotoTerlaluBesar;
import '../../widget/konten.dart';
import '../../widget/pertanyaan.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';

// Formulir kabar untuk anggota: dialog yang sama dipakai popup (dengan tombol Nanti) dan halaman Kabar (Isi formulir dan
// Ubah jawaban). Pertanyaan bersyarat, tanda wajib, dan pesan galat mengikuti server (`putuskanIsian`); server tetap
// memeriksa ulang semuanya.

typedef PemilihBerkasJawaban = Future<BerkasPilihan?> Function();

bool _bernamaPdf(String nama) => nama.toLowerCase().endsWith('.pdf');

/// Pemilih berkas asli (file_picker). Ukuran diperiksa SEBELUM isinya dibaca, jadi berkas besar tidak memenuhi memori: PDF
/// dibatasi 2 MB, berkas lain [masukanMaksByte] karena gambar masih diperkecil.
Future<BerkasPilihan?> pilihBerkasJawaban({List<String> ekstensi = ekstensiBerkasJawaban}) async {
  final hasil = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ekstensi);
  if (hasil.isEmpty) return null;
  final f = hasil.first;
  final ukuran = await f.length() ?? 0;
  if (ukuran > (_bernamaPdf(f.name) ? Kontrak.batasJawabanBerkasMaksByte : masukanMaksByte)) return BerkasPilihan(nama: f.name, ukuran: ukuran);
  final data = await f.readAsBytes();
  return BerkasPilihan(nama: f.name, ukuran: data.length, data: data);
}

/// Pemilih berkas jawaban; diganti di tes.
final pemilihBerkasJawabanProvider = Provider<PemilihBerkasJawaban>((ref) => pilihBerkasJawaban);

/// Berkas yang dipilih lewat [pilih], null bila batal. Isi yang tidak bisa dibaca melempar [FormatException] dengan pesan untuk
/// pengguna.
Future<BerkasPilihan?> bacaPilihanBerkas(PemilihBerkasJawaban pilih) async {
  try {
    return await pilih();
  } catch (_) {
    throw const FormatException(pesanBerkasTidakTerbaca);
  }
}

/// Isi kiriman dari [berkas]: PDF apa adanya, gambar diperkecil dulu dengan [perkecil] seperti di formulir pendaftaran. Melempar
/// [FormatException] berisi sebabnya bila tidak bisa dipakai.
Future<BerkasKirimKabar> siapkanBerkasJawaban(BerkasPilihan berkas, PemerkecilFotoBersisi perkecil) async {
  final data = berkas.data;
  if (data == null) throw FormatException(_bernamaPdf(berkas.nama) ? pesanBerkasTerlaluBesar(berkas.ukuran) : pesanFotoTerlaluBesar);
  final tipe = tipeBerkasJawaban(data);
  if (tipe == null) throw const FormatException(pesanJenisBerkasKabar);
  if (tipe == 'application/pdf') {
    if (berkas.ukuran > Kontrak.batasJawabanBerkasMaksByte) throw FormatException(pesanBerkasTerlaluBesar(berkas.ukuran));
    return BerkasKirimKabar(nama: namaBerkasJawaban(berkas.nama), tipe: tipe, bytes: data);
  }
  final foto = await perkecilGambar(
    (bytes) => perkecil(bytes, sisiMaks: sisiMaksGambarJawaban),
    data,
    pesanBesar: pesanGalatBerkasKabar,
    maksByte: Kontrak.batasJawabanBerkasMaksByte,
  );
  return BerkasKirimKabar(nama: namaGambarJawaban(berkas.nama, foto.tipe), tipe: foto.tipe, bytes: foto.bytes);
}

/// Cara popup formulir ditutup. [lewati]: tombol **Lewati semua**, jadi popup lain yang sedang antre juga ditahan.
enum HasilFormulirKabar { terkirim, nanti, lewati }

/// Teks pemberitahuan setelah Lewati semua.
const String pesanLewatiSemuaKabar = 'Pengumuman lain tetap bisa dibaca di halaman Kabar.';

/// Buka formulir [butir]. [popup] true: dialog tidak bisa ditutup dengan mengetuk luar, dan tombol tutupnya **Nanti**.
/// Setelah ada isian yang berubah, menutup dialog (ketuk luar, Esc, tombol Tutup atau Nanti, Back peramban) meminta konfirmasi dulu.
/// [lewatiSemua] (hanya popup, bila masih ada popup lain di antrean) menambah tombol **Lewati semua**.
Future<HasilFormulirKabar?> bukaFormulirKabar(BuildContext context, ButirKabar butir, {bool popup = false, bool lewatiSemua = false}) =>
    showDialog<HasilFormulirKabar>(
      context: context,
      barrierDismissible: !popup,
      builder: (context) => DialogFormulirKabar(butir: butir, popup: popup, lewatiSemua: popup && lewatiSemua),
    );

/// Label program asal kabar (judul program), atau "Umum" untuk kabar umum.
class LabelProgramKabar extends ConsumerWidget {
  const LabelProgramKabar({super.key, required this.programId});

  final String? programId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pid = programId;
    if (pid == null) return const Label('Umum', ikon: Icons.public);
    final judul = ref.watch(programBimbelProvider(pid)).value?.judul ?? '';
    return Label(judul.isEmpty ? 'Program' : judul, ikon: Icons.school_outlined);
  }
}

/// Label program asal kabar, dengan **Lewati semua** ([onLewati]) di seberangnya bila masih ada popup lain. Bukan di antara tombol
/// dialog: di ponsel tombolnya menjadi tiga baris dan menghabiskan ruang isi.
class _BarisLabelKabar extends StatelessWidget {
  const _BarisLabelKabar({required this.programId, required this.lewatiSemua, required this.onLewati});

  final String? programId;
  final bool lewatiSemua;
  final VoidCallback? onLewati;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: Jarak.s2,
    children: [
      LabelProgramKabar(programId: programId),
      if (lewatiSemua) TextButton(key: const ValueKey('lewati-semua-kabar'), onPressed: onLewati, child: const Text('Lewati semua')),
    ],
  );
}

class DialogFormulirKabar extends ConsumerStatefulWidget {
  const DialogFormulirKabar({super.key, required this.butir, this.popup = false, this.lewatiSemua = false});

  final ButirKabar butir;
  final bool popup;
  final bool lewatiSemua;

  @override
  ConsumerState<DialogFormulirKabar> createState() => _DialogFormulirKabarState();
}

class _DialogFormulirKabarState extends ConsumerState<DialogFormulirKabar> with LaporIsianDialog {
  final Map<String, TextEditingController> _teks = {};
  final Map<String, List<String>> _pilihan = {};
  final Map<String, BerkasKirimKabar> _berkasBaru = {};
  final Map<String, BerkasJawaban> _berkasTersimpan = {};

  /// Pilihan berkas yang ditolak, per pertanyaan yang belum punya berkas; menahan kiriman.
  final Map<String, String> _galatBerkas = {};

  /// Pengganti yang ditolak selagi berkas sebelumnya masih dipakai; tidak menahan kiriman.
  final Map<String, String> _catatanBerkas = {};

  /// Pertanyaan yang gambarnya masih diperkecil.
  final Set<String> _diproses = {};
  Map<String, String> _galat = const {};
  bool _dicoba = false;
  bool _sibuk = false;
  String? _galatKirim;

  /// Tempat bergulir ke tiap pertanyaan.
  final Map<String, GlobalKey> _jangkar = {};

  /// Ada isian yang diubah sejak dialog dibuka; menutup dialog perlu konfirmasi supaya jawaban tidak hilang karena salah ketuk.
  bool _kotor = false;

  /// Kabar yang tampil: mengikuti perubahan panitia selagi dialog terbuka ([_ikuti]), karena server memeriksa formulir terbaru.
  late ButirKabar _butir;

  /// Pertanyaannya berubah selagi dialog terbuka.
  bool _diubahPanitia = false;

  /// Jawaban lain tersimpan selagi isian di sini sudah diubah; mengirimnya mengganti jawaban itu.
  bool _dijawabLain = false;

  /// Kabarnya tidak terlihat lagi: ditarik, dihapus, atau orangnya keluar dari sasaran.
  bool _ditarik = false;

  Kabar get _kabar => _butir.kabar;
  FormulirKabar get _formulir => _kabar.formulir ?? const FormulirKabar();

  /// Kirimannya mengubah jawaban yang sudah ada.
  bool get _mengubah => _butir.sudahDiisi && !_butir.tanpaJawaban;

  @override
  void initState() {
    super.initState();
    _terapkan(widget.butir);
  }

  /// Pakai pertanyaan [butir]. Isian yang masih cocok tetap ada; yang belum pernah tampil diisi dari jawaban tersimpan.
  void _terapkan(ButirKabar butir) {
    _butir = butir;
    final tersimpan = butir.jawaban?.isian ?? const <String, IsianKabar>{};
    _berkasTersimpan.clear();
    for (final p in _formulir.pertanyaan) {
      final isian = tersimpan[p.id];
      switch (p.jenis) {
        case JenisPertanyaan.teks:
          _teks.putIfAbsent(p.id, () => TextEditingController(text: isian?.teks ?? ''));
        case JenisPertanyaan.pilihan:
          final opsi = {for (final o in p.opsi) o.id};
          final dipilih = (_pilihan[p.id] ?? isian?.pilihan ?? const <String>[]).where(opsi.contains);
          _pilihan[p.id] = [...p.banyak ? dipilih : dipilih.take(1)];
        case JenisPertanyaan.berkas:
          if (isian?.berkas case final berkas?) _berkasTersimpan[p.id] = berkas;
      }
    }
    final jenis = {for (final p in _formulir.pertanyaan) p.id: p.jenis};
    _pilihan.removeWhere((id, _) => jenis[id] != JenisPertanyaan.pilihan);
    for (final perBerkas in [_berkasBaru, _galatBerkas, _catatanBerkas]) {
      perBerkas.removeWhere((id, _) => jenis[id] != JenisPertanyaan.berkas);
    }
  }

  /// Ikuti [keadaan] kabar terbaru; null (sedang dimuat atau gagal) diabaikan. Isian yang sudah diubah di layar tidak pernah dibuang.
  /// Mengembalikan benar bila jawaban yang baru tersimpan sama dengan isian di layar.
  bool _ikuti(KeadaanKabar? keadaan) {
    if (keadaan == null) return false;
    final baru = keadaan.butir.where((b) => b.kabar.kunciBacaan == _kabar.kunciBacaan).firstOrNull;
    _ditarik = baru == null;
    if (baru == null) return false;
    final berubah = !pertanyaanSama(baru.kabar.formulir, _kabar.formulir);
    final lama = _butir.jawaban;
    final tersimpan = baru.jawaban;
    final formulir = baru.kabar.formulir ?? const FormulirKabar();
    final jawabanBaru = tersimpan != null && (lama == null || _isiJawaban(formulir, lama) != _isiJawaban(formulir, tersimpan));
    if (jawabanBaru && !_kotor) {
      for (final e in _teks.entries) {
        e.value.text = tersimpan.isian[e.key]?.teks ?? '';
      }
      _pilihan.clear();
    }
    _terapkan(baru);
    final cocok = jawabanBaru && _samaDenganTersimpan(tersimpan);
    if (cocok) {
      // Isian di layar sudah tersimpan, mis. kiriman tadi yang jawaban servernya hilang.
      _berkasBaru.clear();
      _dijawabLain = false;
      _galatKirim = null;
      _kotor = false;
      laporIsian(false);
    } else if (jawabanBaru) {
      _dijawabLain = true;
    }
    if (berubah) {
      _diubahPanitia = !_formulir.konfirmasiSaja;
      _galatKirim = null;
      if (_dicoba) _galat = galatIsianKabar(_formulir, teks: _isiTeks, pilihan: _pilihan, berkasAda: _berkasAda);
    }
    return cocok;
  }

  /// Teks dan pilihan sebagai satu teks yang bisa dibandingkan, disusun seperti yang dikirim ke server.
  static String _isiIsian(FormulirKabar f, Map<String, String> teks, Map<String, List<String>> pilihan) {
    final isi = isianKirimKabar(f, teks: teks, pilihan: pilihan);
    return jsonEncode([isi.teks, isi.pilihan]);
  }

  static String _isiJawaban(FormulirKabar f, JawabanKabar j) => _isiIsian(
    f,
    {for (final e in j.isian.entries) e.key: ?e.value.teks},
    {for (final e in j.isian.entries) e.key: ?e.value.pilihan},
  );

  bool _samaDenganTersimpan(JawabanKabar j) =>
      _isiIsian(_formulir, _isiTeks, _pilihan) == _isiJawaban(_formulir, j) &&
      _berkasBaru.entries.every((e) => _berkasTersimpan[e.key]?.ukuran == e.value.bytes.length);

  @override
  void dispose() {
    for (final c in _teks.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _isiTeks => {for (final e in _teks.entries) e.key: e.value.text};

  Set<String> get _berkasAda => {..._berkasBaru.keys, ..._berkasTersimpan.keys};

  /// Setelah percobaan kirim pertama, galat diperbarui setiap isian berubah.
  void _berubah() {
    setState(() {
      _kotor = true;
      if (_dicoba) _galat = galatIsianKabar(_formulir, teks: _isiTeks, pilihan: _pilihan, berkasAda: _berkasAda);
    });
    laporIsian(true);
  }

  void _pilihSatu(PertanyaanKabar p, String? opsi) {
    _pilihan[p.id] = opsi == null ? <String>[] : [opsi];
    _berubah();
  }

  void _centang(PertanyaanKabar p, String opsi, bool pilih) {
    final d = [...?_pilihan[p.id]]..remove(opsi);
    if (pilih) d.add(opsi);
    _pilihan[p.id] = d;
    _berubah();
  }

  Future<void> _pilihBerkas(PertanyaanKabar p) async {
    final perkecil = ref.read(siapkanFotoBersisiProvider);
    try {
      final berkas = await bacaPilihanBerkas(ref.read(pemilihBerkasJawabanProvider));
      if (berkas != null && mounted) await _olahBerkas(p, berkas, perkecil);
    } on FormatException catch (e) {
      _tolakBerkas(p, e.message);
    }
  }

  Future<void> _olahBerkas(PertanyaanKabar p, BerkasPilihan berkas, PemerkecilFotoBersisi perkecil) async {
    setState(() => _diproses.add(p.id));
    try {
      final siap = await siapkanBerkasJawaban(berkas, perkecil);
      if (!mounted) return;
      _galatBerkas.remove(p.id);
      _catatanBerkas.remove(p.id);
      _berkasBaru[p.id] = siap;
      _berubah();
    } on FormatException catch (e) {
      _tolakBerkas(p, e.message, nama: berkas.nama);
    } finally {
      if (mounted) setState(() => _diproses.remove(p.id));
    }
  }

  void _tolakBerkas(PertanyaanKabar p, String alasan, {String? nama}) {
    if (!mounted) return;
    setState(() {
      if (_berkasAda.contains(p.id)) {
        _catatanBerkas[p.id] = catatanBerkasDitolak(alasan, nama: nama);
      } else {
        _galatBerkas[p.id] = alasan;
      }
    });
  }

  /// **Batal pilih**: catatan penolakan dulu, dan berkas yang baru dipilih bila tidak ada catatan.
  void _batalBerkas(PertanyaanKabar p) {
    if (_catatanBerkas.containsKey(p.id)) {
      setState(() => _catatanBerkas.remove(p.id));
      return;
    }
    _galatBerkas.remove(p.id);
    _berkasBaru.remove(p.id);
    _berubah();
  }

  static const _pesanPeriksa = 'Periksa lagi jawaban yang ditandai.';

  bool get _masihSalah => _galat.isNotEmpty || _galatBerkas.keys.any(pertanyaanTampil(_formulir, _pilihan).contains);

  Future<void> _kirim() async {
    final pid = _kabar.programId;
    if (pid == null) return;
    final teks = _isiTeks;
    final galat = galatIsianKabar(_formulir, teks: teks, pilihan: _pilihan, berkasAda: _berkasAda);
    setState(() {
      _dicoba = true;
      _galat = galat;
      _galatKirim = null;
    });
    final tampil = pertanyaanTampil(_formulir, _pilihan);
    if (galat.isNotEmpty || _galatBerkas.keys.any(tampil.contains)) {
      setState(() => _galatKirim = _pesanPeriksa);
      final pertama = _formulir.pertanyaan.firstWhere((p) => tampil.contains(p.id) && (galat.containsKey(p.id) || _galatBerkas.containsKey(p.id)));
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(tunjukkanDiLayar(_jangkar[pertama.id]?.currentContext)));
      return;
    }
    final isi = isianKirimKabar(_formulir, teks: teks, pilihan: _pilihan);
    final berkas = {
      for (final e in _berkasBaru.entries)
        if (tampil.contains(e.key)) e.key: e.value,
    };
    setState(() => _sibuk = true);
    try {
      await ref.read(fungsiBimbelProvider).jawabKabar(programId: pid, id: _kabar.id, teks: isi.teks, pilihan: isi.pilihan, berkas: berkas);
      if (!mounted) return;
      tampilkanPesan(
        context,
        _formulir.konfirmasiSaja ? 'Terima kasih, sudah dikonfirmasi.' : (_mengubah ? 'Jawabanmu sudah diperbarui.' : 'Jawabanmu sudah terkirim.'),
      );
      tutupIsian(HasilFormulirKabar.terkirim);
    } catch (e) {
      if (!mounted) return;
      final galat = GalatBimbel.dari(e);
      setState(() {
        _sibuk = false;
        // Perubahan selama pengiriman ditahan sampai di sini; bisa jadi itu sebab penolakannya.
        final tersimpan = _ikuti(ref.read(keadaanKabarProvider).value);
        _galatKirim = tersimpan && galat.jawabanHilang ? null : galat.pesan;
      });
    }
  }

  /// Tutup dialog. Isian yang sudah diubah tidak dibuang tanpa konfirmasi. [lewati]: popup lain yang sedang antre juga ditahan.
  Future<void> _tutup({bool lewati = false}) async {
    if (_kotor && !await tanyaBuangIsian(judul: 'Tutup formulir?', isi: 'Jawaban yang sudah kamu isi belum dikirim dan akan hilang.', ya: 'Tutup')) return;
    if (!mounted) return;
    if (lewati) tampilkanPesan(context, pesanLewatiSemuaKabar);
    tutupIsian(!widget.popup ? null : (lewati ? HasilFormulirKabar.lewati : HasilFormulirKabar.nanti));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(keadaanKabarProvider, (_, baru) {
      if (mounted && !_sibuk) setState(() => _ikuti(baru.value));
    });
    final k = _kabar;
    final terbuka = !_ditarik && formulirTerbuka(k, ref.watch(menitKabarProvider));
    final tampil = pertanyaanTampil(_formulir, _pilihan);
    final adaWajib = _formulir.pertanyaan.any((p) => p.wajib && tampil.contains(p.id));
    final tema = Theme.of(context).textTheme;
    final sampai = k.sampai;
    final belum = belumDijawab(_formulir, _butir.jawaban);
    // Judulnya ikut bergulir di dalam isi: di ponsel judul yang panjang mengambil tempat pertanyaannya.
    final dialog = AlertDialog(
      semanticLabel: k.judul,
      contentPadding: const EdgeInsets.all(Jarak.s6),
      content: IsiDialogBergulir(
        lebar: 560,
        galat: _galatKirim != _pesanPeriksa || _masihSalah ? _galatKirim : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(k.judul, style: Theme.of(context).dialogTheme.titleTextStyle ?? tema.titleLarge)),
            const SizedBox(height: Jarak.s4),
            _BarisLabelKabar(programId: k.programId, lewatiSemua: widget.lewatiSemua, onLewati: _sibuk ? null : () => _tutup(lewati: true)),
            const SizedBox(height: Jarak.s3),
            if (k.isi.trim().isNotEmpty) ...[Konten(k.isi), const SizedBox(height: Jarak.s3)],
            if (sampai != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Jarak.s3),
                child: Text('Dibuka sampai ${formatTanggalJam(sampai)}.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
              ),
            if (_dijawabLain)
              const Padding(
                padding: EdgeInsets.only(bottom: Jarak.s3),
                child: Spanduk(
                  nada: Nada.peringatan,
                  pesan: 'Jawaban lain untuk formulir ini sudah tersimpan, mungkin dari perangkat atau tab lain. Isian di bawah belum terkirim, dan akan '
                      'menggantikannya.',
                  umumkan: true,
                ),
              )
            else if (_butir.sudahDiisi)
              Padding(
                padding: const EdgeInsets.only(bottom: Jarak.s3),
                child: belum > 0
                    ? Spanduk(
                        nada: Nada.info,
                        pesan: 'Kamu sudah menanggapi, tetapi $belum pertanyaan belum kamu jawab. Kamu masih bisa mengisinya selama formulir dibuka.',
                      )
                    : Spanduk(
                        nada: Nada.sukses,
                        pesan: _formulir.konfirmasiSaja
                            ? 'Kamu sudah mengonfirmasi pesan ini.'
                            : 'Kamu sudah mengisi formulir ini. Jawabanmu bisa diubah selama formulir masih dibuka.',
                      ),
              ),
            if (!terbuka)
              const Padding(
                padding: EdgeInsets.only(bottom: Jarak.s3),
                child: Spanduk(nada: Nada.peringatan, pesan: 'Formulir ini sudah ditutup.'),
              ),
            if (_diubahPanitia)
              const Padding(
                padding: EdgeInsets.only(bottom: Jarak.s3),
                child: Spanduk(nada: Nada.info, pesan: 'Panitia baru saja mengubah formulir ini. Periksa lagi jawabanmu.', umumkan: true),
              ),
            if (adaWajib) Text('Tanda * berarti wajib diisi.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
            for (final p in _formulir.pertanyaan)
              if (tampil.contains(p.id)) ...[
                SizedBox(key: _jangkar.putIfAbsent(p.id, GlobalKey.new)),
                Padding(
                  key: ValueKey('pertanyaan-${p.id}'),
                  padding: const EdgeInsets.only(top: Jarak.s4),
                  child: _pertanyaan(context, p, aktif: terbuka && !_sibuk),
                ),
              ],
          ],
        ),
      ),
      actions: [
        TextButton(
          // Escape hanya sampai ke dialog yang memegang fokus. Popup tidak bisa ditutup dengan Escape, jadi fokusnya dibiarkan di awal.
          autofocus: !widget.popup,
          onPressed: _sibuk ? null : _tutup,
          child: Text(widget.popup ? 'Nanti' : 'Tutup'),
        ),
        // Pesan penerimaan berjenis pengumuman (A-183): satu tombol konfirmasi berlabel dari admin, sekali saja.
        if (_formulir.konfirmasiSaja)
          FilledButton(
            key: const ValueKey('konfirmasi-kabar'),
            onPressed: _sibuk || !terbuka || _butir.sudahDiisi ? null : _kirim,
            child: Text(
              _sibuk
                  ? 'Mengirim'
                  : _butir.sudahDiisi
                  ? 'Sudah dikonfirmasi'
                  : (_formulir.labelKonfirmasi.isEmpty ? 'Konfirmasi' : _formulir.labelKonfirmasi),
            ),
          )
        else
          FilledButton(
            onPressed: _sibuk || !terbuka || _diproses.isNotEmpty ? null : _kirim,
            child: Text(_sibuk ? 'Mengirim' : (_mengubah ? 'Simpan perubahan' : 'Kirim jawaban')),
          ),
      ],
    );
    // Ketuk di luar dialog dan Esc lewat maybePop: ditahan selama ada isian yang berubah atau jawaban sedang dikirim.
    return PopScope(
      canPop: !_kotor && !_sibuk,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_sibuk) unawaited(_tutup());
      },
      child: dialog,
    );
  }

  Widget _pertanyaan(BuildContext context, PertanyaanKabar p, {required bool aktif}) {
    final tema = Theme.of(context).textTheme;
    final galat = _galatBerkas[p.id] ?? _galat[p.id];
    final Widget isian = switch (p.jenis) {
      JenisPertanyaan.teks => IsianTeks(
        controller: _teks[p.id],
        aktif: aktif,
        maks: p.maksTeks,
        lipat: Kontrak.batasKabarTeksBawaan,
        galat: galat,
        onChanged: (_) => _berubah(),
      ),
      JenisPertanyaan.pilihan when p.banyak => IsianBanyakPilihan(
        opsi: p.opsi,
        dipilih: _pilihan[p.id] ?? const <String>[],
        aktif: aktif,
        galat: galat,
        onUbah: (opsi, pilih) => _centang(p, opsi, pilih),
      ),
      JenisPertanyaan.pilihan when nilaiSkala5(p) != null => IsianSkala5(
        opsi: p.opsi,
        dipilih: _pilihan[p.id]?.firstOrNull,
        wajib: p.wajib,
        aktif: aktif,
        galat: galat,
        onPilih: (v) => _pilihSatu(p, v),
      ),
      JenisPertanyaan.pilihan => IsianSatuPilihan(
        opsi: p.opsi,
        dipilih: _pilihan[p.id]?.firstOrNull,
        wajib: p.wajib,
        aktif: aktif,
        galat: galat,
        onPilih: (v) => _pilihSatu(p, v),
      ),
      JenisPertanyaan.berkas => _berkas(p, aktif, galat),
    };
    return BlokPertanyaan(
      label: p.label,
      wajib: p.wajib,
      salah: galat != null,
      keterangan: p.keterangan.isEmpty ? null : Text(p.keterangan, style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
      child: isian,
    );
  }

  Widget _berkas(PertanyaanKabar p, bool aktif, String? galat) {
    final baru = _berkasBaru[p.id];
    final tersimpan = _berkasTersimpan[p.id];
    final keterangan = baru != null
        ? 'Akan diunggah: ${baru.nama} (${ukuranBerkasTeks(baru.bytes.length)})'
        : tersimpan != null
        ? 'Berkas sudah diunggah: ${tersimpan.nama}. Pilih berkas lain untuk menggantinya.'
        : 'PDF paling besar 2 MB, atau foto JPG, PNG, atau WebP. Foto diperkecil otomatis sebelum dikirim.';
    return IsianUnggah(
      keterangan: keterangan,
      ada: baru != null || tersimpan != null,
      aktif: aktif,
      memproses: _diproses.contains(p.id),
      catatan: _catatanBerkas[p.id],
      galat: galat,
      onPilih: () => unawaited(_pilihBerkas(p)),
      // Tanpa ini berkas opsional yang ditolak menahan seluruh kiriman.
      onBatal: baru == null && _galatBerkas[p.id] == null && _catatanBerkas[p.id] == null ? null : () => _batalBerkas(p),
    );
  }
}

/// Popup kabar info: tampil sampai ditekan **Mengerti**, lalu konfirmasinya disimpan di `bacaanKabar`.
class DialogInfoKabar extends ConsumerWidget {
  const DialogInfoKabar({super.key, required this.butir, this.lewatiSemua = false});

  final ButirKabar butir;

  /// Masih ada popup lain di antrean: tombol **Lewati semua** menutup yang ini tanpa konfirmasi (hasil dialog true) dan menahan
  /// sisanya.
  final bool lewatiSemua;

  void _lewati(BuildContext context) {
    tampilkanPesan(context, pesanLewatiSemuaKabar);
    Navigator.of(context).pop(true);
  }

  void _mengerti(BuildContext context, WidgetRef ref) {
    final k = butir.kabar;
    final uid = ref.read(uidAktifProvider);
    final bacaan = ref.read(bacaanKabarProvider);
    final repo = ref.read(repoBimbelProvider);
    ref.read(kabarDitundaProvider.notifier).tunda(k.kunciTerbit);
    Navigator.of(context).pop();
    // Bacaan yang belum termuat tidak ditimpa (daftar konfirmasi lama bisa hilang); popup cukup ditunda selama sesi ini.
    if (uid == null || !bacaan.hasValue) return;
    unawaited(konfirmasiKabar(repo, uid, bacaan.value, k).catchError((Object _) {}));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = butir.kabar;
    return AlertDialog(
      title: Text(k.judul),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BarisLabelKabar(programId: k.programId, lewatiSemua: lewatiSemua, onLewati: () => _lewati(context)),
            if (k.isi.trim().isNotEmpty) ...[const SizedBox(height: Jarak.s3), Konten(k.isi)],
          ],
        ),
      ),
      actions: [
        FilledButton(onPressed: () => _mengerti(context, ref), child: const Text('Mengerti')),
      ],
    );
  }
}

/// Tampilkan satu popup kabar di [context] (konteks navigator akar) dan tunggu sampai ditutup. [sisa] = jumlah popup lain
/// yang masih mengantre; bila ada, dialog memberi tombol **Lewati semua**. Hasilnya true bila tombol itu yang ditekan.
Future<bool> tampilkanPopupKabar(BuildContext context, ButirKabar butir, {int sisa = 0}) async {
  if (butir.kabar.jenis == JenisKabar.formulir) {
    return await bukaFormulirKabar(context, butir, popup: true, lewatiSemua: sisa > 0) == HasilFormulirKabar.lewati;
  }
  final lewati = await showDialog<bool>(context: context, barrierDismissible: false, builder: (context) => DialogInfoKabar(butir: butir, lewatiSemua: sisa > 0));
  return lewati ?? false;
}
