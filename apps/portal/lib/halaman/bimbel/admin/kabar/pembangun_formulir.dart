import 'dart:async';

import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_kabar.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/kabar.dart' show GalatFormulir, galatSyaratTampil, periksaFormulirEditor, rujukanSyaratTampil;
import '../../../../widget/umum.dart' show Label, konfirmasi, tunjukkanDiLayar;
import 'susunan_kabar.dart';

/// Pembangun pertanyaan formulir kabar. [awal] dibaca sekali saat dipasang; setiap perubahan dikirim lewat [padaUbah].
///
/// [terkunci] = banyak pertanyaan awal yang sudah dijawab anggota: urutan, jenis, wajib, pilihan ganda, batas karakter,
/// syarat tampil, dan opsinya tidak bisa diubah (label, keterangan, dan label opsi masih boleh). Selama ada pertanyaan
/// terkunci, urutan tidak bisa diubah. [sudahDijawab] = kabarnya sudah dijawab, jadi pertanyaan baru tidak boleh wajib. Bawaannya
/// mengikuti [terkunci]; pengumuman yang sudah ditanggapi tidak punya pertanyaan terkunci. Paling banyak 20 pertanyaan dan 2 unggah
/// berkas. Pertanyaan pilihan bisa memakai opsi siap pakai Ya/Tidak atau Skala 1-5 (pilihan tunggal, lihat [opsiSkala5]).
///
/// Tiap kartu pertanyaan bisa diciutkan menjadi satu baris (nomor, jenis, dan teks pertanyaan) supaya formulir panjang
/// mudah ditelusuri; "Ciutkan semua" dan "Buka semua" berlaku untuk semuanya. Isian yang diciutkan tidak hilang.
///
/// Syarat tampil yang tidak berlaku lagi (rujukannya pindah, dihapus, atau berganti jenis) tetap tersimpan dan ditandai sampai admin
/// membetulkannya. Isian lain yang salah baru ditandai selama [tampilkanGalat]; [PembangunFormulirState.tunjukkan] menggulir ke sana.
class PembangunFormulir extends StatefulWidget {
  const PembangunFormulir({
    super.key,
    required this.awal,
    required this.padaUbah,
    this.terkunci = 0,
    bool? sudahDijawab,
    this.tampilkanGalat = false,
    this.aktif = true,
  }) : sudahDijawab = sudahDijawab ?? terkunci > 0;

  final List<PertanyaanKabar> awal;
  final ValueChanged<List<PertanyaanKabar>> padaUbah;
  final int terkunci;
  final bool sudahDijawab;
  final bool tampilkanGalat;
  final bool aktif;

  @override
  State<PembangunFormulir> createState() => PembangunFormulirState();
}

class PembangunFormulirState extends State<PembangunFormulir> {
  late List<PertanyaanKabar> _p = [...widget.awal];
  final Map<String, TextEditingController> _kendali = {};

  /// Id pertanyaan yang sedang diciutkan.
  final Set<String> _ciut = {};

  /// Tempat bergulir ke tiap bagian kartu, berkunci `{id pertanyaan}/{bagian}` ([GalatFormulir]).
  final Map<String, GlobalKey> _jangkar = {};

  GlobalKey _j(String id, String bagian) => _jangkar.putIfAbsent('$id/$bagian', GlobalKey.new);

  List<GalatFormulir> _galatPertanyaan(String id) => [
    for (final g in periksaFormulirEditor(FormulirKabar(pertanyaan: _p)))
      if (g.id == id) g,
  ];

  /// Galat satu bagian kartu sebagai kalimat di bawah isiannya, tanpa "Pertanyaan 2: "; null selama tidak perlu ditandai.
  String? _galat(String id, String bagian) {
    if (!widget.tampilkanGalat) return null;
    final pesan = _galatPertanyaan(id).where((g) => g.bagian == bagian).firstOrNull?.pesan;
    return pesan == null ? null : _kalimat(pesan.substring(pesan.indexOf(': ') + 2));
  }

  static String _kalimat(String s) => s[0].toUpperCase() + s.substring(1);

  /// Buka kartu pertanyaan [id] bila diciutkan, lalu gulir ke bagiannya yang pertama salah.
  void tunjukkan(String id) {
    setState(() => _ciut.remove(id));
    final bagian = _galatPertanyaan(id).firstOrNull?.bagian ?? 'label';
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(tunjukkanDiLayar(_jangkar['$id/$bagian']?.currentContext, posisi: 0.3)));
  }

  void _lipat(String id) => setState(() => _ciut.contains(id) ? _ciut.remove(id) : _ciut.add(id));

  @override
  void dispose() {
    for (final c in _kendali.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _c(String kunci, String awal) => _kendali.putIfAbsent(kunci, () => TextEditingController(text: awal));

  void _ubah(List<PertanyaanKabar> baru) {
    setState(() => _p = baru);
    widget.padaUbah(_p);
  }

  void _ganti(int i, PertanyaanKabar p) => _ubah([..._p]..[i] = p);

  /// Letak pertanyaan [id] sesudah sebuah dialog ditutup; null bila sudah tidak ada atau baru saja terkunci.
  int? _letakUbah(String id) {
    final i = _p.indexWhere((q) => q.id == id);
    return i < widget.terkunci ? null : i;
  }

  /// Ganti jenis pertanyaan ke-[i]. Opsi dan batas karakternya kembali ke bawaan, jadi kolomnya juga dimulai lagi.
  void _gantiJenis(int i, JenisPertanyaan jenis) {
    final p = _p[i];
    if (jenis == p.jenis) return;
    for (final k in [
      for (final k in _kendali.keys)
        if (k == '${p.id}/maks' || k.startsWith('${p.id}/opsi/')) k,
    ]) {
      _kendali.remove(k)?.dispose();
    }
    _ganti(i, gantiJenisPertanyaan(p, jenis));
  }

  void _tambah(JenisPertanyaan jenis, {bool skala = false}) {
    final id = idBaruKabar('p', [..._p.map((p) => p.id), ..._kendali.keys.map((k) => k.split('/').first)]);
    final baru = pertanyaanBaru(id, jenis);
    _ubah([..._p, if (skala) jadikanSkala5(baru) else baru]);
  }

  /// Ganti opsi pertanyaan ke-[i] dengan opsi siap pakai [opsi] ([sebutan] di pertanyaannya). Opsi yang sudah ditulis admin
  /// ditanyakan dulu. Pengendali teks opsi yang sama id-nya dibuang supaya kolomnya menampilkan label baru.
  Future<void> _pakaiOpsi(int i, List<OpsiKabar> opsi, {required String sebutan, bool tunggal = false}) async {
    final id = _p[i].id;
    if (!opsiSiapPakai(_p[i].opsi)) {
      final ya = await konfirmasi(
        context,
        judul: 'Ganti semua opsi?',
        isi: '${_p[i].opsi.length} opsi yang sudah kamu tulis diganti dengan $sebutan.',
        ya: 'Ganti',
      );
      if (!ya || !mounted) return;
    }
    final kini = _letakUbah(id);
    if (kini == null) return;
    for (final o in opsi) {
      _kendali.remove('$id/opsi/${o.id}')?.dispose();
    }
    _ganti(kini, tunggal ? _p[kini].salin(opsi: opsi, banyak: false) : _p[kini].salin(opsi: opsi));
  }

  /// Hapus pertanyaan ke-[i]. Yang sudah berisi ditanyakan dulu.
  Future<void> _hapus(int i) async {
    final p = _p[i];
    if (p.label.trim().isNotEmpty || p.keterangan.trim().isNotEmpty || !opsiSiapPakai(p.opsi)) {
      final ya = await konfirmasi(
        context,
        judul: 'Hapus pertanyaan ini?',
        isi: 'Pertanyaan ${i + 1} dan semua isinya dihapus dari formulir.',
        ya: 'Hapus',
        bahaya: true,
      );
      if (!ya || !mounted) return;
    }
    final kini = _letakUbah(p.id);
    if (kini != null) _ubah([..._p]..removeAt(kini));
  }

  void _geser(int i, int arah) {
    final j = i + arah;
    if (j < 0 || j >= _p.length) return;
    final baru = [..._p];
    final x = baru[i];
    baru[i] = baru[j];
    baru[j] = x;
    _ubah(baru);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final jumlahBerkas = _p.where((p) => p.jenis == JenisPertanyaan.berkas).length;
    final bisaTambah = widget.aktif && bisaTambahPertanyaan(_p);
    final semuaCiut = _p.isNotEmpty && _p.every((p) => _ciut.contains(p.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_p.length > 1)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('lipat-semua-pertanyaan'),
              onPressed: () => setState(() => semuaCiut ? _ciut.clear() : _ciut.addAll(_p.map((p) => p.id))),
              icon: Icon(semuaCiut ? Icons.unfold_more : Icons.unfold_less),
              label: Text(semuaCiut ? 'Buka semua' : 'Ciutkan semua'),
            ),
          ),
        for (var i = 0; i < _p.length; i++)
          Padding(
            key: ValueKey('pertanyaan-${_p[i].id}'),
            padding: const EdgeInsets.only(bottom: Jarak.s3),
            child: _kartu(context, i),
          ),
        if (_p.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Jarak.s3),
            child: Text('Belum ada pertanyaan. Tambahkan minimal satu.', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
          ),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            OutlinedButton.icon(
              onPressed: bisaTambah ? () => _tambah(JenisPertanyaan.pilihan) : null,
              icon: const Icon(Icons.radio_button_checked),
              label: const Text('Tambah pilihan'),
            ),
            OutlinedButton.icon(
              onPressed: bisaTambah ? () => _tambah(JenisPertanyaan.pilihan, skala: true) : null,
              icon: const Icon(Icons.linear_scale),
              label: const Text('Tambah skala 1-5'),
            ),
            OutlinedButton.icon(
              onPressed: bisaTambah ? () => _tambah(JenisPertanyaan.teks) : null,
              icon: const Icon(Icons.short_text),
              label: const Text('Tambah teks'),
            ),
            OutlinedButton.icon(
              onPressed: bisaTambah && bisaTambahBerkas(_p) ? () => _tambah(JenisPertanyaan.berkas) : null,
              icon: const Icon(Icons.upload_file),
              label: const Text('Tambah unggah berkas'),
            ),
          ],
        ),
        const SizedBox(height: Jarak.s2),
        Text(
          '${_p.length} dari ${Kontrak.batasKabarPertanyaanMaks} pertanyaan · $jumlahBerkas dari ${Kontrak.batasKabarBerkasMaks} unggah berkas',
          style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
        ),
      ],
    );
  }

  Widget _kartu(BuildContext context, int i) {
    final p = _p[i];
    final terkunci = i < widget.terkunci;
    final aktif = widget.aktif;
    final bolehUrut = aktif && widget.terkunci == 0;
    final tema = Theme.of(context).textTheme;
    final ciut = _ciut.contains(p.id);
    final perluDiperbaiki = ciut && (galatSyaratTampil(_p, i) != null || widget.tampilkanGalat && _galatPertanyaan(p.id).isNotEmpty);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  key: ValueKey('lipat-pertanyaan-${p.id}'),
                  tooltip: ciut ? 'Buka pertanyaan ${i + 1}' : 'Ciutkan pertanyaan ${i + 1}',
                  onPressed: () => _lipat(p.id),
                  icon: Icon(ciut ? Icons.expand_more : Icons.expand_less),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pertanyaan ${i + 1} · ${p.jenis.label}', style: tema.titleSmall),
                      if (ciut)
                        Text(
                          p.label.trim().isEmpty ? '(pertanyaan belum ditulis)' : p.label.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
                        ),
                      if (ciut && (p.wajib || p.bersyarat || perluDiperbaiki))
                        Padding(
                          padding: const EdgeInsets.only(top: Jarak.s1),
                          child: Wrap(
                            spacing: Jarak.s1,
                            runSpacing: Jarak.s1,
                            children: [
                              if (p.wajib) const Label('Wajib'),
                              if (p.bersyarat) const Label('Bersyarat'),
                              if (perluDiperbaiki) const Label('Perlu diperbaiki', nada: Nada.bahaya),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (terkunci) const Tooltip(message: 'Sudah dijawab: hanya teks yang bisa diubah', child: Icon(Icons.lock_outline, size: 20)),
                IconButton(
                  tooltip: 'Naikkan',
                  onPressed: bolehUrut && i > 0 ? () => _geser(i, -1) : null,
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  tooltip: 'Turunkan',
                  onPressed: bolehUrut && i < _p.length - 1 ? () => _geser(i, 1) : null,
                  icon: const Icon(Icons.arrow_downward),
                ),
                IconButton(
                  tooltip: 'Hapus pertanyaan',
                  onPressed: aktif && !terkunci ? () => unawaited(_hapus(i)) : null,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            if (!ciut) ..._isiKartu(context, i, p, aktif: aktif, terkunci: terkunci),
          ],
        ),
      ),
    );
  }

  List<Widget> _isiKartu(BuildContext context, int i, PertanyaanKabar p, {required bool aktif, required bool terkunci}) {
    final tema = Theme.of(context).textTheme;
    return [
      const SizedBox(height: Jarak.s2),
      TextField(
        key: _j(p.id, 'label'),
        controller: _c('${p.id}/label', p.label),
        enabled: aktif,
        maxLength: Kontrak.batasKabarLabelMaks,
        decoration: InputDecoration(labelText: 'Pertanyaan', errorText: _galat(p.id, 'label'), errorMaxLines: 3),
        onChanged: (v) => _ganti(i, _p[i].salin(label: v)),
      ),
      TextField(
        key: _j(p.id, 'keterangan'),
        controller: _c('${p.id}/keterangan', p.keterangan),
        enabled: aktif,
        maxLength: Kontrak.batasKabarKeteranganMaks,
        decoration: InputDecoration(labelText: 'Keterangan (opsional)', errorText: _galat(p.id, 'keterangan'), errorMaxLines: 3),
        onChanged: (v) => _ganti(i, _p[i].salin(keterangan: v)),
      ),
      SegmentedButton<JenisPertanyaan>(
        segments: [
          for (final j in JenisPertanyaan.values)
            ButtonSegment(
              value: j,
              label: Text(j.label),
              enabled: j == p.jenis || j != JenisPertanyaan.berkas || bisaTambahBerkas(_p),
            ),
        ],
        selected: {p.jenis},
        onSelectionChanged: aktif && !terkunci ? (s) => _gantiJenis(i, s.first) : null,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Wajib diisi'),
        subtitle: !terkunci && widget.sudahDijawab ? const Text('Pertanyaan baru pada formulir yang sudah dijawab tidak boleh wajib.') : null,
        value: p.wajib,
        // Yang telanjur wajib saat jawaban pertama masuk tetap bisa dimatikan.
        onChanged: aktif && !terkunci && (!widget.sudahDijawab || p.wajib) ? (v) => _ganti(i, _p[i].salin(wajib: v)) : null,
      ),
      if (p.jenis == JenisPertanyaan.pilihan) ..._opsi(context, i, aktif: aktif, terkunci: terkunci),
      if (p.jenis == JenisPertanyaan.teks)
        Padding(
          padding: const EdgeInsets.only(bottom: Jarak.s2),
          child: TextField(
            key: _j(p.id, 'teks'),
            controller: _c('${p.id}/maks', '${p.maksTeks}'),
            enabled: aktif && !terkunci,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Batas karakter jawaban',
              helperText: '1 sampai ${Kontrak.batasKabarTeksMaks}.',
              errorText: _galat(p.id, 'teks'),
              errorMaxLines: 3,
            ),
            onChanged: (v) {
              final n = int.tryParse(v.trim());
              _ganti(i, n == null ? _p[i].salin(maks: 0) : _p[i].salin(maks: n));
            },
          ),
        ),
      if (p.jenis == JenisPertanyaan.berkas)
        Text('Anggota mengunggah satu berkas PDF, JPG, PNG, atau WebP, paling besar 2 MB.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
      _syarat(i, aktif: aktif && !terkunci),
    ];
  }

  List<Widget> _opsi(BuildContext context, int i, {required bool aktif, required bool terkunci}) {
    final p = _p[i];
    final ubahStruktur = aktif && !terkunci;
    final galat = _galat(p.id, 'opsi');
    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Boleh pilih lebih dari satu'),
        value: p.banyak,
        onChanged: ubahStruktur ? (v) => _ganti(i, _p[i].salin(banyak: v)) : null,
      ),
      for (var k = 0; k < p.opsi.length; k++)
        Row(
          key: ValueKey('opsi-${p.id}-${p.opsi[k].id}'),
          children: [
            Expanded(
              child: TextField(
                controller: _c('${p.id}/opsi/${p.opsi[k].id}', p.opsi[k].label),
                enabled: aktif,
                maxLength: Kontrak.batasKabarOpsiLabelMaks,
                decoration: InputDecoration(labelText: 'Opsi ${k + 1}'),
                onChanged: (v) {
                  final opsi = [..._p[i].opsi];
                  opsi[k] = OpsiKabar(id: opsi[k].id, label: v);
                  _ganti(i, _p[i].salin(opsi: opsi));
                },
              ),
            ),
            IconButton(
              tooltip: 'Hapus opsi',
              onPressed: ubahStruktur && p.opsi.length > Kontrak.batasKabarOpsiMin ? () => _ganti(i, _p[i].salin(opsi: [..._p[i].opsi]..removeAt(k))) : null,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      if (galat != null)
        Padding(
          key: _j(p.id, 'opsi'),
          padding: const EdgeInsets.only(bottom: Jarak.s2),
          child: Text(galat, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.salah)),
        ),
      Wrap(
        spacing: Jarak.s2,
        runSpacing: Jarak.s2,
        children: [
          TextButton.icon(
            onPressed: ubahStruktur && p.opsi.length < Kontrak.batasKabarOpsiMaks
                ? () {
                    // Id opsi yang sudah dihapus tetap dihindari: pengendali teksnya masih tersimpan di `_kendali`, dan syarat tampil yang
                    // merujuknya tidak boleh diam-diam pindah ke opsi baru.
                    final id = idBaruKabar('o', [
                      ...p.opsi.map((o) => o.id),
                      ..._kendali.keys.where((k) => k.startsWith('${p.id}/opsi/')).map((k) => k.split('/').last),
                      for (final q in _p)
                        if (q.tampilJika case final t? when t.id == p.id) t.nilai,
                    ]);
                    _ganti(i, _p[i].salin(opsi: [..._p[i].opsi, OpsiKabar(id: id, label: '')]));
                  }
                : null,
            icon: const Icon(Icons.add),
            label: const Text('Tambah opsi'),
          ),
          TextButton(
            onPressed: ubahStruktur ? () => unawaited(_pakaiOpsi(i, opsiYaTidak, sebutan: 'Ya dan Tidak')) : null,
            child: const Text('Pakai Ya/Tidak'),
          ),
          TextButton(
            onPressed: ubahStruktur ? () => unawaited(_pakaiOpsi(i, opsiSkala5, sebutan: 'skala 1 sampai 5', tunggal: true)) : null,
            child: const Text('Pakai skala 1-5'),
          ),
        ],
      ),
    ];
  }

  Widget _syarat(int i, {required bool aktif}) {
    final p = _p[i];
    final rujukan = rujukanSyaratTampil(_p, i);
    if (rujukan.isEmpty && p.tampilJika == null) return const SizedBox.shrink();
    final t = p.tampilJika;
    final nilai = t == null ? '' : '${t.id}/${t.nilai}';
    final galat = galatSyaratTampil(_p, i);
    String nama(PertanyaanKabar q) => q.label.trim().isEmpty ? 'Pertanyaan ${_p.indexOf(q) + 1}' : q.label.trim();
    return Padding(
      key: _j(p.id, 'syarat'),
      padding: const EdgeInsets.only(top: Jarak.s2),
      child: DropdownButtonFormField<String>(
        key: ValueKey('syarat-${p.id}-$nilai-${galat == null}-${rujukan.length}'),
        initialValue: nilai,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Tampilkan pertanyaan ini',
          helperText: 'Hanya merujuk pertanyaan pilihan sebelumnya yang tidak bersyarat.',
          errorText: galat == null ? null : _kalimat(galat),
          errorMaxLines: 3,
        ),
        items: [
          const DropdownMenuItem(value: '', child: Text('Selalu')),
          // Syarat yang tidak berlaku lagi tetap tersimpan, jadi harus ada di daftar pilihannya.
          if (galat != null) DropdownMenuItem(value: nilai, child: const Text('Syarat lama tidak berlaku lagi', maxLines: 1, overflow: TextOverflow.ellipsis)),
          for (final q in rujukan)
            for (final o in q.opsi)
              DropdownMenuItem(
                value: '${q.id}/${o.id}',
                child: Text('Jika "${nama(q)}" dijawab "${o.label.trim().isEmpty ? o.id : o.label.trim()}"', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
        ],
        onChanged: aktif
            ? (v) {
                if (v == null || v.isEmpty) {
                  _ganti(i, _p[i].salin(hapusTampilJika: true));
                  return;
                }
                final bagian = v.split('/');
                _ganti(i, _p[i].salin(tampilJika: (id: bagian[0], nilai: bagian[1])));
              }
            : null,
      ),
    );
  }
}
