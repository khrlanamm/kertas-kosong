import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_kabar.dart';
import '../../data/bimbel/providers_bimbel.dart';
import '../../data/bimbel/providers_kabar.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../layanan/bimbel/hasil_fungsi.dart';
import '../../layanan/bimbel/tulis_materi.dart' show BerkasPilihan;
import '../../tema.dart';
import '../../util/bimbel/kabar.dart';
import '../../util/waktu.dart';
import '../../widget/konten.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';

// Formulir kabar untuk anggota: dialog yang sama dipakai popup (dengan tombol Nanti) dan halaman Kabar (Isi formulir dan
// Ubah jawaban). Pertanyaan bersyarat, tanda wajib, dan pesan galat mengikuti server (`putuskanIsian`); server tetap
// memeriksa ulang semuanya.

typedef PemilihBerkasJawaban = Future<BerkasPilihan?> Function();

/// Pemilih berkas asli (file_picker). Ukuran diperiksa SEBELUM isinya dibaca, jadi berkas besar tidak memenuhi memori.
Future<BerkasPilihan?> pilihBerkasJawaban() async {
  final hasil = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ekstensiBerkasJawaban);
  if (hasil.isEmpty) return null;
  final f = hasil.first;
  final ukuran = await f.length() ?? 0;
  if (ukuran > Kontrak.batasJawabanBerkasMaksByte) return BerkasPilihan(nama: f.name, ukuran: ukuran);
  final data = await f.readAsBytes();
  return BerkasPilihan(nama: f.name, ukuran: data.length, data: data);
}

/// Pemilih berkas jawaban; diganti di tes.
final pemilihBerkasJawabanProvider = Provider<PemilihBerkasJawaban>((ref) => pilihBerkasJawaban);

enum HasilFormulirKabar { terkirim, nanti }

/// Buka formulir [butir]. [popup] true: dialog tidak bisa ditutup dengan mengetuk luar, dan tombol tutupnya **Nanti**.
Future<HasilFormulirKabar?> bukaFormulirKabar(BuildContext context, ButirKabar butir, {bool popup = false}) => showDialog<HasilFormulirKabar>(
  context: context,
  barrierDismissible: !popup,
  builder: (context) => DialogFormulirKabar(butir: butir, popup: popup),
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

class DialogFormulirKabar extends ConsumerStatefulWidget {
  const DialogFormulirKabar({super.key, required this.butir, this.popup = false});

  final ButirKabar butir;
  final bool popup;

  @override
  ConsumerState<DialogFormulirKabar> createState() => _DialogFormulirKabarState();
}

class _DialogFormulirKabarState extends ConsumerState<DialogFormulirKabar> {
  final Map<String, TextEditingController> _teks = {};
  final Map<String, List<String>> _pilihan = {};
  final Map<String, BerkasKirimKabar> _berkasBaru = {};
  final Map<String, BerkasJawaban> _berkasTersimpan = {};
  final Map<String, String> _galatBerkas = {};
  Map<String, String> _galat = const {};
  bool _dicoba = false;
  bool _sibuk = false;
  String? _galatKirim;

  Kabar get _kabar => widget.butir.kabar;
  FormulirKabar get _formulir => _kabar.formulir ?? const FormulirKabar();

  @override
  void initState() {
    super.initState();
    final lama = widget.butir.jawaban?.isian ?? const <String, IsianKabar>{};
    for (final p in _formulir.pertanyaan) {
      final isian = lama[p.id];
      switch (p.jenis) {
        case JenisPertanyaan.teks:
          _teks[p.id] = TextEditingController(text: isian?.teks ?? '');
        case JenisPertanyaan.pilihan:
          _pilihan[p.id] = [...?isian?.pilihan];
        case JenisPertanyaan.berkas:
          final tersimpan = isian?.berkas;
          if (tersimpan != null) _berkasTersimpan[p.id] = tersimpan;
      }
    }
  }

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
      if (_dicoba) _galat = galatIsianKabar(_formulir, teks: _isiTeks, pilihan: _pilihan, berkasAda: _berkasAda);
    });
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
    final berkas = await ref.read(pemilihBerkasJawabanProvider)();
    if (berkas == null || !mounted) return;
    final data = berkas.data;
    final tipe = data == null || berkas.ukuran > Kontrak.batasJawabanBerkasMaksByte ? null : tipeBerkasJawaban(data);
    if (data == null || tipe == null) {
      setState(() => _galatBerkas[p.id] = pesanGalatBerkasKabar);
      return;
    }
    _galatBerkas.remove(p.id);
    _berkasBaru[p.id] = BerkasKirimKabar(nama: namaBerkasJawaban(berkas.nama), tipe: tipe, bytes: data);
    _berubah();
  }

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
      setState(() => _galatKirim = 'Periksa lagi jawaban yang ditandai.');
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
      tampilkanPesan(context, widget.butir.sudahDiisi ? 'Jawabanmu sudah diperbarui.' : 'Jawabanmu sudah terkirim.');
      Navigator.of(context).pop(HasilFormulirKabar.terkirim);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sibuk = false;
        _galatKirim = GalatBimbel.dari(e).pesan;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = _kabar;
    final terbuka = formulirTerbuka(k, ref.watch(menitKabarProvider));
    final tampil = pertanyaanTampil(_formulir, _pilihan);
    final adaWajib = _formulir.pertanyaan.any((p) => p.wajib && tampil.contains(p.id));
    final tema = Theme.of(context).textTheme;
    final sampai = k.sampai;
    return AlertDialog(
      title: Text(k.judul),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: LabelProgramKabar(programId: k.programId)),
            const SizedBox(height: Jarak.s3),
            if (k.isi.trim().isNotEmpty) ...[Konten(k.isi), const SizedBox(height: Jarak.s3)],
            if (sampai != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Jarak.s3),
                child: Text('Dibuka sampai ${formatTanggalJam(sampai)}.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
              ),
            if (widget.butir.sudahDiisi)
              const Padding(
                padding: EdgeInsets.only(bottom: Jarak.s3),
                child: Spanduk(nada: Nada.sukses, pesan: 'Kamu sudah mengisi formulir ini. Jawabanmu bisa diubah selama formulir masih dibuka.'),
              ),
            if (!terbuka)
              const Padding(
                padding: EdgeInsets.only(bottom: Jarak.s3),
                child: Spanduk(nada: Nada.peringatan, pesan: 'Formulir ini sudah ditutup.'),
              ),
            if (adaWajib) Text('Tanda * berarti wajib diisi.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
            for (final p in _formulir.pertanyaan)
              if (tampil.contains(p.id))
                Padding(
                  key: ValueKey('pertanyaan-${p.id}'),
                  padding: const EdgeInsets.only(top: Jarak.s4),
                  child: _pertanyaan(context, p, aktif: terbuka && !_sibuk),
                ),
            if (_galatKirim != null) ...[
              const SizedBox(height: Jarak.s4),
              Spanduk(nada: Nada.bahaya, pesan: _galatKirim!, umumkan: true),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sibuk ? null : () => Navigator.of(context).pop(widget.popup ? HasilFormulirKabar.nanti : null),
          child: Text(widget.popup ? 'Nanti' : 'Tutup'),
        ),
        FilledButton(
          onPressed: _sibuk || !terbuka ? null : _kirim,
          child: Text(_sibuk ? 'Mengirim' : (widget.butir.sudahDiisi ? 'Simpan perubahan' : 'Kirim jawaban')),
        ),
      ],
    );
  }

  Widget _pertanyaan(BuildContext context, PertanyaanKabar p, {required bool aktif}) {
    final tema = Theme.of(context).textTheme;
    final galat = _galat[p.id] ?? _galatBerkas[p.id];
    final kepala = <Widget>[
      Text(p.wajib ? '${p.label} *' : p.label, style: tema.titleSmall),
      if (p.keterangan.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(p.keterangan, style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
        ),
      const SizedBox(height: Jarak.s2),
    ];
    final Widget isian = switch (p.jenis) {
      JenisPertanyaan.teks => TextField(
        controller: _teks[p.id],
        enabled: aktif,
        maxLength: p.maksTeks,
        minLines: p.maksTeks > Kontrak.batasKabarTeksBawaan ? 3 : 1,
        maxLines: p.maksTeks > Kontrak.batasKabarTeksBawaan ? 8 : 3,
        decoration: InputDecoration(hintText: 'Jawabanmu', errorText: galat, errorMaxLines: 3),
        onChanged: (_) => _berubah(),
      ),
      JenisPertanyaan.pilihan when p.banyak => _pilihanBanyak(p, aktif, galat),
      JenisPertanyaan.pilihan => _pilihanSatu(p, aktif, galat),
      JenisPertanyaan.berkas => _berkas(context, p, aktif, galat),
    };
    return Semantics(
      container: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...kepala, isian]),
    );
  }

  Widget _teksGalat(String? galat) => galat == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: Jarak.s1),
          child: Text(galat, style: const TextStyle(color: Warna.salah)),
        );

  Widget _pilihanSatu(PertanyaanKabar p, bool aktif, String? galat) {
    final d = _pilihan[p.id] ?? const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioGroup<String>(
          groupValue: d.isEmpty ? null : d.first,
          onChanged: (v) {
            if (aktif) _pilihSatu(p, v);
          },
          child: Column(
            children: [
              for (final o in p.opsi) RadioListTile<String>(value: o.id, enabled: aktif, title: Text(o.label), contentPadding: EdgeInsets.zero),
            ],
          ),
        ),
        if (!p.wajib && d.isNotEmpty && aktif)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => _pilihSatu(p, null), child: const Text('Kosongkan pilihan')),
          ),
        _teksGalat(galat),
      ],
    );
  }

  Widget _pilihanBanyak(PertanyaanKabar p, bool aktif, String? galat) {
    final d = _pilihan[p.id] ?? const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Boleh pilih lebih dari satu.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup)),
        for (final o in p.opsi)
          CheckboxListTile(
            value: d.contains(o.id),
            enabled: aktif,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(o.label),
            onChanged: (v) => _centang(p, o.id, v ?? false),
          ),
        _teksGalat(galat),
      ],
    );
  }

  Widget _berkas(BuildContext context, PertanyaanKabar p, bool aktif, String? galat) {
    final baru = _berkasBaru[p.id];
    final tersimpan = _berkasTersimpan[p.id];
    final keterangan = baru != null
        ? 'Akan diunggah: ${baru.nama} (${ukuranBerkasTeks(baru.bytes.length)})'
        : tersimpan != null
        ? 'Berkas sudah diunggah: ${tersimpan.nama}. Pilih berkas lain untuk menggantinya.'
        : 'PDF, JPG, PNG, atau WebP, paling besar 2 MB.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(keterangan, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup)),
        const SizedBox(height: Jarak.s2),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: aktif ? () => unawaited(_pilihBerkas(p)) : null,
            icon: const Icon(Icons.upload_file),
            label: Text(baru != null || tersimpan != null ? 'Ganti berkas' : 'Pilih berkas'),
          ),
        ),
        _teksGalat(galat),
      ],
    );
  }
}

/// Popup kabar info: tampil sampai ditekan **Mengerti**, lalu konfirmasinya disimpan di `bacaanKabar`.
class DialogInfoKabar extends ConsumerWidget {
  const DialogInfoKabar({super.key, required this.butir});

  final ButirKabar butir;

  void _mengerti(BuildContext context, WidgetRef ref) {
    final kunci = butir.kabar.kunciBacaan;
    final uid = ref.read(uidAktifProvider);
    final bacaan = ref.read(bacaanKabarProvider);
    final repo = ref.read(repoBimbelProvider);
    ref.read(kabarDitundaProvider.notifier).tunda(kunci);
    Navigator.of(context).pop();
    // Bacaan yang belum termuat tidak ditimpa (daftar konfirmasi lama bisa hilang); popup cukup ditunda selama sesi ini.
    if (uid == null || !bacaan.hasValue) return;
    unawaited(konfirmasiKabar(repo, uid, bacaan.value, kunci).catchError((Object _) {}));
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
            Align(alignment: Alignment.centerLeft, child: LabelProgramKabar(programId: k.programId)),
            if (k.isi.trim().isNotEmpty) ...[const SizedBox(height: Jarak.s3), Konten(k.isi)],
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => _mengerti(context, ref), child: const Text('Mengerti'))],
    );
  }
}

/// Tampilkan satu popup kabar di [context] (konteks navigator akar) dan tunggu sampai ditutup.
Future<void> tampilkanPopupKabar(BuildContext context, ButirKabar butir) async {
  if (butir.kabar.jenis == JenisKabar.formulir) {
    await bukaFormulirKabar(context, butir, popup: true);
  } else {
    await showDialog<void>(context: context, barrierDismissible: false, builder: (context) => DialogInfoKabar(butir: butir));
  }
}
