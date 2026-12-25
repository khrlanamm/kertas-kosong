import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'widget_program.dart';

/// Langkah "Info": judul, deskripsi, nama tampil, tanggal berakhir, fitur tambahan (bimbel dan seminar), dan kolom khusus seminar.
class LangkahInfo extends ConsumerStatefulWidget {
  const LangkahInfo({super.key, required this.konteks});

  final KonteksLangkah konteks;

  @override
  ConsumerState<LangkahInfo> createState() => _LangkahInfoState();
}

class _LangkahInfoState extends ConsumerState<LangkahInfo> {
  late final TextEditingController _judul;
  late final TextEditingController _deskripsi;
  late final TextEditingController _waktuAcara;
  late final TextEditingController _tempat;
  late TampilNama _tampilNama;
  DateTime? _berakhir;
  late bool _konsultasi;

  /// Tujuan gulir saat Simpan ditolak.
  final GlobalKey _kunciJudul = GlobalKey();
  final GlobalKey _kunciBerakhir = GlobalKey();
  final FocusNode _fokusJudul = FocusNode();

  bool _berubah = false;
  bool _sibuk = false;

  ProgramBimbel get _p => widget.konteks.program;
  bool get _aktif => !widget.konteks.bacaSaja && !_sibuk;

  @override
  void initState() {
    super.initState();
    _judul = TextEditingController(text: _p.judul);
    _deskripsi = TextEditingController(text: _p.deskripsi);
    _waktuAcara = TextEditingController(text: _p.waktuAcara);
    _tempat = TextEditingController(text: _p.tempat);
    _tampilNama = _p.tampilNama;
    _berakhir = _p.berakhir ?? batasBerakhirMinimal(_p.fase, _p.poin.abstrakHari);
    _konsultasi = _p.konsultasi;
  }

  /// Program selesai menyimpan centang Konsultasi Jurusan langsung, jadi yang tampil harus yang tersimpan: juga bila jawaban
  /// server hilang, atau admin lain yang mengubahnya.
  @override
  void didUpdateWidget(LangkahInfo lama) {
    super.didUpdateWidget(lama);
    final k = lama.konteks;
    if (widget.konteks.bacaSaja && (!k.bacaSaja || k.program.konsultasi != _p.konsultasi)) _konsultasi = _p.konsultasi;
  }

  @override
  void dispose() {
    for (final c in [_judul, _deskripsi, _waktuAcara, _tempat]) {
      c.dispose();
    }
    _fokusJudul.dispose();
    super.dispose();
  }

  void _tandai() {
    if (_berubah) {
      setState(() {});
      return;
    }
    setState(() => _berubah = true);
    widget.konteks.padaBerubah(true);
  }

  /// Galat berakhir; null bila sah atau tidak berlaku.
  String? _galatBerakhir() {
    final b = _berakhir;
    final min = batasBerakhirMinimal(_p.fase, _p.poin.abstrakHari);
    if (!_p.bimbel || b == null || min == null || !b.isBefore(min)) return null;
    return 'Tanggal berakhir harus minimal ${formatTanggal(min)}.';
  }

  String? _galatJudul() {
    final j = _judul.text.trim();
    if (j.isEmpty) return 'Judul wajib diisi.';
    if (j.length > Kontrak.batasJudulProgramMaks) return 'Judul maksimal ${Kontrak.batasJudulProgramMaks} karakter.';
    return null;
  }

  Future<void> _simpan() async {
    final galatJudul = _galatJudul();
    final galat = galatJudul ?? _galatBerakhir();
    if (galat != null) {
      tampilkanPesan(context, galat, galat: true);
      return galatJudul != null
          ? tunjukkanDiLayar(_kunciJudul.currentContext, fokus: _fokusJudul)
          : tunjukkanDiLayar(_kunciBerakhir.currentContext);
    }
    setState(() => _sibuk = true);
    final perubahan = <String, Object?>{
      'judul': _judul.text.trim(),
      'deskripsi': _deskripsi.text.trim(),
      if (_p.bimbel) 'tampilNama': _tampilNama.nilai,
      if (_p.bimbel && _berakhir != null) 'berakhir': _berakhir!.millisecondsSinceEpoch,
      'konsultasi': _konsultasi,
      if (!_p.bimbel) 'waktuAcara': _waktuAcara.text.trim(),
      if (!_p.bimbel) 'tempat': _tempat.text.trim(),
    };
    final hasil = await widget.konteks.simpan(perubahan);
    if (!mounted) return;
    setState(() {
      _sibuk = false;
      if (hasil == null) _berubah = false;
    });
    if (hasil == null) widget.konteks.padaBerubah(false);
  }

  /// Program selesai: hanya pilihan ini yang masih bisa diubah, dan langsung disimpan karena bilah Simpan tidak ada. Mematikannya menutup
  /// akses saat itu juga, jadi bertanya dulu.
  Future<void> _ubahKonsultasiSelesai(bool nilai) async {
    if (!nilai) {
      final ya = await konfirmasi(
        context,
        judul: 'Tutup Konsultasi Jurusan?',
        isi: '${_p.bimbel ? 'Anggota' : 'Peserta'} program ini langsung tidak bisa membuka Konsultasi Jurusan lagi.',
        ya: 'Tutup konsultasi',
      );
      if (!ya || !mounted) return;
    }
    setState(() {
      _sibuk = true;
      _konsultasi = nilai;
    });
    final galat = await widget.konteks.simpan({'konsultasi': nilai});
    if (!mounted) return;
    setState(() {
      _sibuk = false;
      if (galat != null) _konsultasi = _p.konsultasi;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bimbel = _p.bimbel;
    final galatJudul = _berubah ? _galatJudul() : null;
    final galatBerakhir = _galatBerakhir();
    final batas = tanggalBatasBerakhir(_p.fase, _p.poin.abstrakHari);
    return ListView(
      children: [
        Lebar(
          maks: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const KepalaLangkah(),
              if (_p.uji) ...[
                const Spanduk(ikon: Icons.science_outlined, nada: Nada.peringatan, pesan: 'Ini program uji coba. Datanya bisa dihapus bersih dari langkah Lanjutan.'),
                const SizedBox(height: Jarak.s4),
              ],
              KartuBagian(
                judul: 'Judul dan deskripsi',
                ikon: Icons.short_text,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: _kunciJudul,
                      controller: _judul,
                      focusNode: _fokusJudul,
                      enabled: _aktif,
                      maxLength: Kontrak.batasJudulProgramMaks,
                      decoration: InputDecoration(labelText: 'Judul', errorText: galatJudul),
                      onChanged: (_) => _tandai(),
                    ),
                    const SizedBox(height: Jarak.s3),
                    EditorMarkdown(controller: _deskripsi, label: 'Deskripsi dan syarat', maks: Kontrak.batasDeskripsiMaks, aktif: _aktif, padaUbah: _tandai, minBaris: 5),
                  ],
                ),
              ),
              if (!bimbel) ...[
                const SizedBox(height: Jarak.s4),
                KartuBagian(
                  judul: 'Acara',
                  ikon: Icons.event_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _waktuAcara,
                        enabled: _aktif,
                        maxLength: 500,
                        decoration: const InputDecoration(labelText: 'Waktu acara', hintText: 'Sabtu, 23 Januari 2027, 08.00-12.00 WIB'),
                        onChanged: (_) => _tandai(),
                      ),
                      const SizedBox(height: Jarak.s3),
                      TextField(
                        controller: _tempat,
                        enabled: _aktif,
                        maxLength: 500,
                        decoration: const InputDecoration(labelText: 'Tempat', hintText: 'Aula SMAN 1 Dukun, Gresik'),
                        onChanged: (_) => _tandai(),
                      ),
                    ],
                  ),
                ),
              ],
              if (bimbel) ...[
                const SizedBox(height: Jarak.s4),
                KartuBagian(
                  judul: 'Nama di papan peringkat',
                  ikon: Icons.badge_outlined,
                  keterangan: 'Menentukan cara nama peserta tampil ke sesama peserta.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RadioGroup<TampilNama>(
                        groupValue: _tampilNama,
                        onChanged: (v) {
                          if (!_aktif || v == null) return;
                          _tampilNama = v;
                          _tandai();
                        },
                        child: Column(
                          children: [
                            for (final t in TampilNama.values) RadioListTile<TampilNama>(value: t, enabled: _aktif, title: Text(t.label), contentPadding: EdgeInsets.zero),
                          ],
                        ),
                      ),
                      if (_tampilNama != _p.tampilNama)
                        const Spanduk(nada: Nada.peringatan, ikon: Icons.info_outline, pesan: 'Mengubah ini perlu hitung ulang peringkat setelah disimpan.'),
                    ],
                  ),
                ),
                const SizedBox(height: Jarak.s4),
                KartuBagian(
                  key: _kunciBerakhir,
                  judul: 'Program berakhir',
                  ikon: Icons.event_available_outlined,
                  keterangan: batas == null
                      ? 'Tanggal berakhir dihitung setelah fase diatur di langkah Struktur.'
                      : 'Setelah tanggal ini program tidak lagi aktif. Paling cepat ${tanggalIndonesia(batas)} (akhir fase terakhir ditambah masa abstrak, minimal ${Kontrak.batasBerakhirMinHari} hari).',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: Jarak.s2,
                        runSpacing: Jarak.s2,
                        children: [
                          TombolTanggal(
                            label: 'Berakhir',
                            nilai: _berakhir == null ? null : teksTanggalWib(keWib(_berakhir!)),
                            aktif: _aktif,
                            padaPilih: () async {
                              final t = await pilihTanggalWib(context, awal: _berakhir == null ? null : teksTanggalWib(keWib(_berakhir!)), bantuan: 'Berakhir');
                              if (t == null || !mounted) return;
                              _berakhir = dariWib(Fase.tanggal(t)!, const TimeOfDay(hour: 23, minute: 59));
                              _tandai();
                            },
                          ),
                          if (batas != null)
                            TextButton(
                              onPressed: _aktif
                                  ? () {
                                      _berakhir = batasBerakhirMinimal(_p.fase, _p.poin.abstrakHari);
                                      _tandai();
                                    }
                                  : null,
                              child: const Text('Pakai bawaan'),
                            ),
                        ],
                      ),
                      if (galatBerakhir != null) ...[
                        const SizedBox(height: Jarak.s3),
                        DaftarGalat([galatBerakhir]),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Jarak.s4),
              KartuBagian(
                judul: 'Fitur tambahan',
                ikon: Icons.extension_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CheckboxListTile(
                      value: _konsultasi,
                      onChanged: _aktif
                          ? (v) {
                              _konsultasi = v ?? false;
                              _tandai();
                            }
                          : _p.status == StatusProgram.selesai && !_sibuk
                          ? (v) => _ubahKonsultasiSelesai(v ?? false)
                          : null,
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Aktifkan Konsultasi Jurusan'),
                      subtitle: Text(teksKonsultasiProgram(bimbel: bimbel)),
                    ),
                    // Daftar alumni berlaku untuk semua program, jadi diisi di menu tersendiri.
                    TextButton.icon(
                      onPressed: () => context.go(Rute.adminAlumni),
                      icon: const Icon(Icons.arrow_forward),
                      iconAlignment: IconAlignment.end,
                      label: const Text('Isi daftar alumni di menu Alumni.'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Jarak.s5),
              BarisSimpan(berubah: _berubah, sibuk: _sibuk, bacaSaja: widget.konteks.bacaSaja, padaSimpan: _simpan),
              const SizedBox(height: Jarak.s10),
            ],
          ),
        ),
      ],
    );
  }
}
