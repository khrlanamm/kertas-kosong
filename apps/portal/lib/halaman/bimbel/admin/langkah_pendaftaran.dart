import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/dasar.dart' show keMs;
import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan.dart' show tautanSosmedValid;
import '../../../util/template.dart' show idAcak;
import '../../../widget/kartu_bagian.dart';
import '../../../widget/umum.dart';
import 'widget_program.dart';

class _EditTanya {
  _EditTanya({required this.id, String label = '', this.wajib = false, int maks = Kontrak.batasPertanyaanJawabanBawaan})
    : label = TextEditingController(text: label),
      maks = TextEditingController(text: '$maks');

  final String id;
  final TextEditingController label;
  bool wajib;
  final TextEditingController maks;

  void dispose() {
    label.dispose();
    maks.dispose();
  }
}

class _EditPeran {
  _EditPeran(this.peran, ProgramBimbel p) {
    final a = p.aturan(peran);
    buka = a.buka;
    tutup = a.tutup;
    kuota.text = a.kuota > 0 ? '${a.kuota}' : '';
    seleksiManual = a.seleksiManual;
    info.text = a.info;
    panduan.text = p.panduan(peran);
    tanya = [for (final q in a.pertanyaan) _EditTanya(id: q.id, label: q.label, wajib: q.wajib, maks: q.maks)];
  }

  final PeranProgram peran;
  DateTime? buka;
  DateTime? tutup;
  final TextEditingController kuota = TextEditingController();
  bool seleksiManual = true;
  final TextEditingController info = TextEditingController();
  final TextEditingController panduan = TextEditingController();
  late List<_EditTanya> tanya;

  void dispose() {
    kuota.dispose();
    info.dispose();
    panduan.dispose();
    for (final q in tanya) {
      q.dispose();
    }
  }
}

/// Asal (skema dan host) alamat portal, atau null bila halaman tidak dibuka lewat http(s) (mis. di tes).
String? asalPortal() {
  final u = Uri.base;
  return u.scheme == 'http' || u.scheme == 'https' ? u.origin : null;
}

/// Jalur tautan pendaftaran satu peran. Bimbel: `/program/{id}/daftar/{peran}`; seminar memakai halaman program yang sudah ada.
String jalurTautanDaftar(ProgramBimbel p, PeranProgram peran) => p.bimbel ? '/program/${p.id}/daftar/${peran.nilai}' : '/program/${p.id}';

/// Langkah "Pendaftaran": aturan buka, tutup, kuota, seleksi, info, pertanyaan, dan panduan per peran, plus tautan pendaftaran.
class LangkahPendaftaran extends ConsumerStatefulWidget {
  const LangkahPendaftaran({super.key, required this.konteks, this.asalTautan});

  final KonteksLangkah konteks;

  /// Asal alamat portal untuk tautan lengkap. Null: dibaca dari alamat halaman, atau tanpa asal bila bukan http(s).
  final String? asalTautan;

  @override
  ConsumerState<LangkahPendaftaran> createState() => _LangkahPendaftaranState();
}

/// Pesan galat tautan akun, sama dengan `PESAN_SOSMED_INSTAGRAM`/`PESAN_SOSMED_YOUTUBE` di server (periksaProgram).
const Map<PlatformSosmed, String> pesanTautanSosmed = {
  PlatformSosmed.instagram: 'Tautan Instagram harus https://www.instagram.com/nama-akun.',
  PlatformSosmed.youtube: 'Tautan YouTube harus https://www.youtube.com/@nama-kanal.',
};

/// Keadaan editor "Syarat media sosial" (A-124): tautan akun komunitas dan platform wajib per peran.
class _EditSosmed {
  _EditSosmed(ProgramBimbel p) {
    final awal = p.sosmed ?? PengaturanSosmed.kosong;
    for (final f in PlatformSosmed.values) {
      tautan[f] = TextEditingController(text: awal.akun[f] ?? f.tautanBawaan);
    }
    for (final r in PeranProgram.values) {
      wajib[r] = {...awal.wajibUntuk(r)};
    }
  }

  final Map<PlatformSosmed, TextEditingController> tautan = {};
  final Map<PeranProgram, Set<PlatformSosmed>> wajib = {};

  /// Ada yang diubah admin. Program lama tanpa `sosmed` tidak mendapat kunci itu sampai admin mengubah pengaturannya.
  bool diubah = false;

  Map<String, Object?> keMap(bool bimbel) => PengaturanSosmed(
    akun: {for (final f in PlatformSosmed.values) f: tautan[f]!.text.trim()},
    wajib: {
      for (final r in PeranProgram.values)
        // Seminar hanya boleh mewajibkan peserta (A-124).
        r: bimbel || r == PeranProgram.peserta ? [for (final f in PlatformSosmed.values) if (wajib[r]!.contains(f)) f] : const <PlatformSosmed>[],
    },
  ).keMap();

  void dispose() {
    for (final c in tautan.values) {
      c.dispose();
    }
  }
}

class _LangkahPendaftaranState extends ConsumerState<LangkahPendaftaran> {
  late final List<_EditPeran> _peran;
  late final _EditSosmed _sosmed;
  bool _berubah = false;
  bool _sibuk = false;

  ProgramBimbel get _p => widget.konteks.program;
  bool get _aktif => !widget.konteks.bacaSaja && !_sibuk;

  @override
  void initState() {
    super.initState();
    _peran = [for (final r in _p.bimbel ? PeranProgram.values : const [PeranProgram.peserta]) _EditPeran(r, _p)];
    _sosmed = _EditSosmed(_p);
  }

  @override
  void dispose() {
    for (final e in _peran) {
      e.dispose();
    }
    _sosmed.dispose();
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

  _EditPeran _edit(PeranProgram r) => _peran.firstWhere((e) => e.peran == r);

  /// Galat satu peran dalam kalimat Indonesia pendek (aturan: bagian 3 dan 4.1 kontrak).
  List<String> _galat(_EditPeran e) {
    final g = <String>[];
    if ((e.buka == null) != (e.tutup == null)) {
      g.add('Isi tanggal buka dan tanggal tutup sekaligus.');
    } else if (e.buka != null && !e.tutup!.isAfter(e.buka!)) {
      g.add('Tutup harus setelah buka.');
    }
    final teksKuota = e.kuota.text.trim();
    if (teksKuota.isEmpty) {
      if (_p.bimbel && _p.status != StatusProgram.draf) g.add('Kuota wajib diisi, ${Kontrak.batasKuotaMin} sampai ${Kontrak.batasKuotaMaks}.');
    } else if (_p.bimbel) {
      final k = int.tryParse(teksKuota);
      if (k == null || k < Kontrak.batasKuotaMin || k > Kontrak.batasKuotaMaks) g.add('Kuota harus ${Kontrak.batasKuotaMin} sampai ${Kontrak.batasKuotaMaks}.');
    }
    for (var i = 0; i < e.tanya.length; i++) {
      final q = e.tanya[i];
      final label = q.label.text.trim();
      if (label.isEmpty || label.length > Kontrak.batasPertanyaanLabelMaks) g.add('Pertanyaan ${i + 1}: tulis pertanyaannya, paling banyak ${Kontrak.batasPertanyaanLabelMaks} karakter.');
      final m = int.tryParse(q.maks.text.trim());
      if (m == null || m < Kontrak.batasPertanyaanJawabanMin || m > Kontrak.batasPertanyaanJawabanMaks) {
        g.add('Pertanyaan ${i + 1}: panjang jawaban ${Kontrak.batasPertanyaanJawabanMin} sampai ${Kontrak.batasPertanyaanJawabanMaks} karakter.');
      }
    }
    return g;
  }

  /// Galat pengaturan media sosial (aturan `periksaSosmed` di server).
  List<String> _galatSosmed() => [
    for (final f in PlatformSosmed.values)
      if (!tautanSosmedValid(f.nilai, _sosmed.tautan[f]!.text.trim())) pesanTautanSosmed[f]!,
  ];

  void _ubahSosmed(VoidCallback ubah) {
    if (!_aktif) return;
    ubah();
    _sosmed.diubah = true;
    _tandai();
  }

  Map<String, Object?> _pertanyaan(_EditPeran e) => {
    'pertanyaan': [
      for (final q in e.tanya)
        Pertanyaan(id: q.id, label: q.label.text.trim(), wajib: q.wajib, maks: int.parse(q.maks.text.trim())).keMap(),
    ],
  };

  Map<String, Object?> _staf(_EditPeran e) => {
    'buka': keMs(e.buka),
    'tutup': keMs(e.tutup),
    // Kuota kosong atau 0 berarti belum diatur: dikirim null (server hanya menerima 1..300 atau null untuk staf).
    'kuota': _kuotaStaf(e.kuota.text),
    'info': e.info.text.trim(),
    ..._pertanyaan(e),
  };

  static int? _kuotaStaf(String teks) {
    final n = int.tryParse(teks.trim());
    return n != null && n > 0 ? n : null;
  }

  Future<void> _simpan() async {
    final semua = [for (final e in _peran) ..._galat(e), ..._galatSosmed()];
    if (semua.isNotEmpty) {
      tampilkanPesan(context, semua.first, galat: true);
      return;
    }
    final ps = _edit(PeranProgram.peserta);
    final perubahan = <String, Object?>{
      'buka': keMs(ps.buka),
      'tutup': keMs(ps.tutup),
      'kuota': int.tryParse(ps.kuota.text.trim()) ?? 0,
      'seleksi': ps.seleksiManual ? Kontrak.seleksiManual : Kontrak.seleksiOtomatis,
      'pendaftaran': {
        PeranProgram.peserta.nilai: {'info': ps.info.text.trim(), ..._pertanyaan(ps)},
        // Peta `pendaftaran` menggantikan nilai lama seluruhnya: peran yang tidak diedit dikirim ulang apa adanya.
        for (final r in const [PeranProgram.tentor, PeranProgram.fasilitator]) r.nilai: _p.bimbel ? _staf(_edit(r)) : _p.aturan(r).keMapStaf(),
      },
      if (_p.bimbel) 'panduan': {for (final e in _peran) e.peran.nilai: e.panduan.text.trim()},
      if (_sosmed.diubah) 'sosmed': _sosmed.keMap(_p.bimbel),
    };
    setState(() => _sibuk = true);
    final hasil = await widget.konteks.simpan(perubahan);
    if (!mounted) return;
    setState(() {
      _sibuk = false;
      if (hasil == null) _berubah = false;
    });
    if (hasil == null) widget.konteks.padaBerubah(false);
  }

  Future<void> _salinTautan(String teks) async {
    try {
      await Clipboard.setData(ClipboardData(text: teks));
      if (mounted) tampilkanPesan(context, 'Tautan disalin.');
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'Tautan tidak bisa disalin otomatis. Salin dari kotak di atas.', galat: true);
    }
  }

  Future<void> _pilihWaktu(_EditPeran e, {required bool buka}) async {
    final t = await pilihWaktuWib(context, buka ? e.buka : e.tutup);
    if (t == null || !mounted) return;
    if (buka) {
      e.buka = t;
    } else {
      e.tutup = t;
    }
    _tandai();
  }

  void _tambahTanya(_EditPeran e) {
    if (e.tanya.length >= Kontrak.batasPertanyaanMaks) return;
    setState(() => e.tanya.add(_EditTanya(id: idAcak('q'))));
    _tandai();
  }

  void _hapusTanya(_EditPeran e, int i) {
    final q = e.tanya.removeAt(i);
    WidgetsBinding.instance.addPostFrameCallback((_) => q.dispose());
    _tandai();
  }

  Widget _tautan(PeranProgram peran) {
    final jalur = jalurTautanDaftar(_p, peran);
    final asal = widget.asalTautan ?? asalPortal();
    final teks = asal == null ? jalur : '$asal$jalur';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text('Tautan pendaftaran ${peran.label.toLowerCase()}', style: Theme.of(context).textTheme.titleSmall)),
        const SizedBox(height: Jarak.s2),
        Container(
          padding: const EdgeInsets.all(Jarak.s3),
          decoration: BoxDecoration(color: Warna.tinta50, border: Border.all(color: Warna.garis), borderRadius: Sudut.rSedang),
          child: SelectableText(teks, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.tinta900)),
        ),
        const SizedBox(height: Jarak.s2),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: () => _salinTautan(teks), icon: const Icon(Icons.copy), label: Text('Salin tautan ${peran.label.toLowerCase()}')),
        ),
        if (_p.status != StatusProgram.terbit) ...[
          const SizedBox(height: Jarak.s1),
          Text('Tautan baru bisa dipakai peserta setelah program diterbitkan.', style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
  }

  Widget _kartuPeran(_EditPeran e) {
    final peran = e.peran;
    final galat = _berubah ? _galat(e) : const <String>[];
    final peserta = peran == PeranProgram.peserta;
    return KartuBagian(
      judul: 'Pendaftaran ${peran.label}',
      ikon: switch (peran) {
        PeranProgram.peserta => Icons.school_outlined,
        PeranProgram.tentor => Icons.co_present_outlined,
        PeranProgram.fasilitator => Icons.support_agent_outlined,
      },
      keterangan: switch (peran) {
        PeranProgram.peserta => _p.bimbel ? 'Siswa yang ikut kelas bimbel.' : 'Siswa yang ikut acara.',
        PeranProgram.tentor => 'Pengajar mapel. Dipilih dan ditempatkan oleh panitia.',
        PeranProgram.fasilitator => 'Pendamping kelas yang membuka absen. Dipilih dan ditempatkan oleh panitia.',
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s2,
            children: [
              TombolWaktu(
                label: 'Buka',
                nilai: e.buka,
                aktif: _aktif,
                padaPilih: () => _pilihWaktu(e, buka: true),
                padaHapus: () {
                  e.buka = null;
                  _tandai();
                },
              ),
              TombolWaktu(
                label: 'Tutup',
                nilai: e.tutup,
                aktif: _aktif,
                padaPilih: () => _pilihWaktu(e, buka: false),
                padaHapus: () {
                  e.tutup = null;
                  _tandai();
                },
              ),
            ],
          ),
          const SizedBox(height: Jarak.s3),
          KolomAngka(controller: e.kuota, label: _p.bimbel ? 'Kuota ${peran.label.toLowerCase()} (${Kontrak.batasKuotaMin} sampai ${Kontrak.batasKuotaMaks})' : 'Kuota ${peran.label.toLowerCase()} (kosong atau 0 = tanpa batas)', aktif: _aktif, padaUbah: _tandai),
          const SizedBox(height: Jarak.s3),
          if (peserta)
            RadioGroup<bool>(
              groupValue: e.seleksiManual,
              onChanged: (v) {
                if (!_aktif || v == null) return;
                e.seleksiManual = v;
                _tandai();
              },
              child: Column(
                children: [
                  RadioListTile<bool>(value: true, enabled: _aktif, contentPadding: EdgeInsets.zero, title: const Text('Seleksi manual'), subtitle: const Text('Panitia menerima atau menolak satu per satu.')),
                  RadioListTile<bool>(
                    value: false,
                    enabled: _aktif,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Otomatis'),
                    subtitle: const Text('Langsung diterima selama kuota masih ada.'),
                  ),
                ],
              ),
            )
          else
            const Text('Seleksi tentor dan fasilitator selalu manual oleh panitia.'),
          const SizedBox(height: Jarak.s3),
          EditorMarkdown(controller: e.info, label: 'Info untuk pendaftar ${peran.label.toLowerCase()}', maks: Kontrak.batasInfoPendaftaranMaks, aktif: _aktif, padaUbah: _tandai, minBaris: 3),
          if (_p.bimbel) ...[
            const SizedBox(height: Jarak.s3),
            EditorMarkdown(controller: e.panduan, label: 'Panduan ${peran.label.toLowerCase()}', maks: Kontrak.batasPanduanMaks, aktif: _aktif, padaUbah: _tandai, minBaris: 3),
          ],
          const SizedBox(height: Jarak.s4),
          Semantics(
            header: true,
            child: Text('Pertanyaan tambahan (${e.tanya.length} dari ${Kontrak.batasPertanyaanMaks})', style: Theme.of(context).textTheme.titleSmall),
          ),
          const SizedBox(height: Jarak.s2),
          for (var i = 0; i < e.tanya.length; i++) ...[
            _barisTanya(e, i),
            const SizedBox(height: Jarak.s3),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _aktif && e.tanya.length < Kontrak.batasPertanyaanMaks ? () => _tambahTanya(e) : null,
              icon: const Icon(Icons.add),
              label: const Text('Tambah pertanyaan'),
            ),
          ),
          const SizedBox(height: Jarak.s4),
          _tautan(peran),
          if (galat.isNotEmpty) ...[
            const SizedBox(height: Jarak.s3),
            DaftarGalat(galat),
          ],
        ],
      ),
    );
  }

  Widget _kartuSosmed() {
    final tema = Theme.of(context).textTheme;
    final galat = _berubah ? _galatSosmed() : const <String>[];
    final peranTampil = _p.bimbel ? PeranProgram.values : const [PeranProgram.peserta];
    return KartuBagian(
      key: const ValueKey('kartu-sosmed'),
      judul: 'Syarat media sosial',
      ikon: Icons.verified_outlined,
      keterangan: 'Pendaftar mengunggah tangkapan layar bukti mengikuti Instagram dan subscribe YouTube komunitas.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_p.sosmed == null && !_sosmed.diubah) ...[
            Text('Program ini belum mewajibkan bukti media sosial. Centang peran yang wajib mengunggah bukti.', style: tema.bodyMedium),
            const SizedBox(height: Jarak.s3),
          ],
          for (final f in PlatformSosmed.values) ...[
            TextField(
              key: ValueKey('tautan-sosmed-${f.nilai}'),
              controller: _sosmed.tautan[f],
              enabled: _aktif,
              maxLength: Kontrak.batasTautanMaks,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: 'Tautan ${f.label}', hintText: f.tautanBawaan, counterText: ''),
              onChanged: (_) => _ubahSosmed(() {}),
            ),
            const SizedBox(height: Jarak.s3),
          ],
          Semantics(header: true, child: Text('Wajib mengunggah bukti', style: tema.titleSmall)),
          if (!_p.bimbel) Text('Seminar hanya bisa mewajibkan bukti untuk peserta.', style: tema.bodySmall),
          const SizedBox(height: Jarak.s1),
          for (final r in peranTampil)
            for (final f in PlatformSosmed.values)
              CheckboxListTile(
                key: ValueKey('wajib-sosmed-${r.nilai}-${f.nilai}'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _sosmed.wajib[r]!.contains(f),
                onChanged: _aktif
                    ? (v) => _ubahSosmed(() {
                        if (v ?? false) {
                          _sosmed.wajib[r]!.add(f);
                        } else {
                          _sosmed.wajib[r]!.remove(f);
                        }
                      })
                    : null,
                title: Text('${r.label}: bukti ${f.label}'),
              ),
          if (galat.isNotEmpty) ...[
            const SizedBox(height: Jarak.s3),
            DaftarGalat(galat),
          ],
        ],
      ),
    );
  }

  Widget _barisTanya(_EditPeran e, int i) {
    final q = e.tanya[i];
    final nama = e.peran.label.toLowerCase();
    // Material (bukan Container berwarna) supaya warna dan percikan SwitchListTile di dalamnya tetap terlihat.
    return Material(
      color: Warna.tinta50,
      shape: RoundedRectangleBorder(borderRadius: Sudut.rSedang, side: const BorderSide(color: Warna.garis)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s1, Jarak.s1, Jarak.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Pertanyaan ${i + 1}', style: Theme.of(context).textTheme.titleSmall)),
                IconButton(tooltip: 'Hapus pertanyaan ${i + 1} untuk $nama', onPressed: _aktif ? () => _hapusTanya(e, i) : null, icon: const Icon(Icons.delete_outline)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: Jarak.s2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: q.label,
                    enabled: _aktif,
                    maxLength: Kontrak.batasPertanyaanLabelMaks,
                    decoration: InputDecoration(labelText: 'Pertanyaan $nama ${i + 1}', counterText: ''),
                    onChanged: (_) => _tandai(),
                  ),
                  const SizedBox(height: Jarak.s2),
                  KolomAngka(controller: q.maks, label: 'Panjang jawaban maksimal ${i + 1}', aktif: _aktif, padaUbah: _tandai, bantuan: '${Kontrak.batasPertanyaanJawabanMin} sampai ${Kontrak.batasPertanyaanJawabanMaks} karakter'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: q.wajib,
                    onChanged: _aktif
                        ? (v) {
                            q.wajib = v;
                            _tandai();
                          }
                        : null,
                    title: Text('Wajib dijawab (pertanyaan $nama ${i + 1})'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      Lebar(
        maks: 760,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const KepalaLangkah(),
            for (final e in _peran) ...[
              _kartuPeran(e),
              const SizedBox(height: Jarak.s4),
            ],
            _kartuSosmed(),
            const SizedBox(height: Jarak.s4),
            const SizedBox(height: Jarak.s1),
            BarisSimpan(berubah: _berubah, sibuk: _sibuk, bacaSaja: widget.konteks.bacaSaja, padaSimpan: _simpan),
            const SizedBox(height: Jarak.s10),
          ],
        ),
      ),
    ],
  );
}
