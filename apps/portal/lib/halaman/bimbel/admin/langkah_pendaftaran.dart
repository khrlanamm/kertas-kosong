import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/dasar.dart' show keMs;
import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/pilih_foto.dart';
import '../../../layanan/bimbel/tulis_bank.dart' show batasGambarBankByte;
import '../../../layanan/bimbel/tulis_ilustrasi.dart';
import '../../../tema.dart';
import '../../../util/bimbel/kesiapan_ui.dart' show pesanJenjangKosong;
import '../../../util/profil.dart' show labelJenjang;
import '../../../widget/bimbel/foto_akun.dart' show pilihGambar;
import '../../../widget/data_otomatis.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'editor_pertanyaan.dart';
import 'widget_program.dart';

/// Sisi terpanjang gambar penjelas pertanyaan setelah diperkecil.
const int sisiMaksIlustrasi = 1600;

class _EditPeran {
  _EditPeran(this.peran, ProgramBimbel p) {
    final a = p.aturan(peran);
    buka = a.buka;
    tutup = a.tutup;
    kuota.text = a.kuota > 0 ? '${a.kuota}' : '';
    seleksiManual = a.seleksiManual;
    info.text = a.info;
    panduan.text = p.panduan(peran);
    jenjang = {...a.jenjang};
    tanya = [for (final q in a.pertanyaan) EditTanya(id: q.id, asal: q)];
  }

  final PeranProgram peran;
  DateTime? buka;
  DateTime? tutup;
  final TextEditingController kuota = TextEditingController();
  bool seleksiManual = true;
  final TextEditingController info = TextEditingController();
  final TextEditingController panduan = TextEditingController();
  late Set<String> jenjang;
  late List<EditTanya> tanya;

  /// Jenjang terpilih dalam urutan tetap.
  List<String> get jenjangUrut => [for (final j in Kontrak.daftarJenjang) if (jenjang.contains(j)) j];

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

/// Langkah "Pendaftaran": aturan buka, tutup, kuota, seleksi, status yang boleh mendaftar, info, pertanyaan, dan panduan per
/// peran, plus tautan pendaftaran.
class LangkahPendaftaran extends ConsumerStatefulWidget {
  const LangkahPendaftaran({super.key, required this.konteks, this.asalTautan});

  final KonteksLangkah konteks;

  /// Asal alamat portal untuk tautan lengkap. Null: dibaca dari alamat halaman, atau tanpa asal bila bukan http(s).
  final String? asalTautan;

  @override
  ConsumerState<LangkahPendaftaran> createState() => _LangkahPendaftaranState();
}

class _LangkahPendaftaranState extends ConsumerState<LangkahPendaftaran> {
  late final List<_EditPeran> _peran;
  bool _berubah = false;
  bool _sibuk = false;

  ProgramBimbel get _p => widget.konteks.program;
  bool get _aktif => !widget.konteks.bacaSaja && !_sibuk;

  @override
  void initState() {
    super.initState();
    _peran = [for (final r in _p.bimbel ? PeranProgram.values : const [PeranProgram.peserta]) _EditPeran(r, _p)];
  }

  @override
  void dispose() {
    for (final e in _peran) {
      e.dispose();
    }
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
    if (_p.status == StatusProgram.terbit && e.jenjang.isEmpty && _jenjangWajib(e)) g.add(pesanJenjangKosong(e.peran.nilai));
    g.addAll(galatDaftarTanya(e.tanya));
    return g;
  }

  /// Peran yang tidak boleh kosong jenjangnya di program terbit (cermin server): peserta selalu, staf bimbel bila periodenya diisi.
  bool _jenjangWajib(_EditPeran e) => e.peran == PeranProgram.peserta || (_p.bimbel && e.buka != null && e.tutup != null);

  Map<String, Object?> _isianPeran(_EditPeran e) => {
    'pertanyaan': [for (final q in e.tanya) q.hasil().keMap()],
    'jenjang': e.jenjangUrut,
  };

  Map<String, Object?> _staf(_EditPeran e) => {
    'buka': keMs(e.buka),
    'tutup': keMs(e.tutup),
    // Kuota kosong atau 0 berarti belum diatur: dikirim null (server hanya menerima 1..300 atau null untuk staf).
    'kuota': _kuotaStaf(e.kuota.text),
    'info': e.info.text.trim(),
    ..._isianPeran(e),
  };

  static int? _kuotaStaf(String teks) {
    final n = int.tryParse(teks.trim());
    return n != null && n > 0 ? n : null;
  }

  Future<void> _simpan() async {
    if (_peran.any((e) => e.tanya.any((q) => q.mengunggah))) {
      tampilkanPesan(context, 'Tunggu sampai gambar selesai diunggah.', galat: true);
      return;
    }
    final semua = [
      for (final e in _peran)
        for (final g in _galat(e)) _p.bimbel ? '${e.peran.label}: $g' : g,
    ];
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
        PeranProgram.peserta.nilai: {'info': ps.info.text.trim(), ..._isianPeran(ps)},
        // Peta `pendaftaran` menggantikan nilai lama seluruhnya: peran yang tidak diedit dikirim ulang apa adanya.
        for (final r in const [PeranProgram.tentor, PeranProgram.fasilitator]) r.nilai: _p.bimbel ? _staf(_edit(r)) : _p.aturan(r).keMapStaf(),
      },
      if (_p.bimbel) 'panduan': {for (final e in _peran) e.peran.nilai: e.panduan.text.trim()},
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
    if (e.tanya.length >= Kontrak.batasPendaftaranPertanyaanMaks) return;
    setState(() => e.tanya.add(EditTanya.baru()));
    _tandai();
  }

  void _hapusTanya(_EditPeran e, int i) {
    final q = e.tanya.removeAt(i);
    WidgetsBinding.instance.addPostFrameCallback((_) => q.dispose());
    _tandai();
  }

  void _geserTanya(_EditPeran e, int i, int arah) {
    final j = i + arah;
    if (j < 0 || j >= e.tanya.length) return;
    final q = e.tanya.removeAt(i);
    e.tanya.insert(j, q);
    _tandai();
  }

  /// Pilih gambar penjelas, perkecil, lalu unggah. URL-nya baru tersimpan di program setelah "Simpan".
  Future<void> _pilihIlustrasi(EditTanya q) async {
    if (q.mengunggah) return;
    final perkecil = ref.read(siapkanFotoBersisiProvider);
    final tulis = ref.read(tulisIlustrasiProvider);
    if (q.galatGambar != null) setState(() => q.galatGambar = null);
    String? url;
    String? galat;
    try {
      final hasil = await pilihGambar(
        ref,
        (bytes) => perkecil(bytes, sisiMaks: sisiMaksIlustrasi),
        pesanBesar: 'Gambar masih lebih besar dari 2 MB setelah diperkecil. Pilih gambar lain.',
        maksByte: batasGambarBankByte - 1,
        // Ditandai sibuk baru setelah berkas terpilih: pemilih berkas yang dibatalkan tidak selalu memberi kabar.
        mulai: () {
          if (mounted) setState(() => q.mengunggah = true);
        },
      );
      if (hasil != null) url = await tulis.unggah(_p.id, hasil.foto.bytes);
    } on FormatException catch (e) {
      galat = e.message;
    } catch (e) {
      galat = GalatBimbel.dari(e).pesan;
    }
    // Layar sudah ditutup atau pertanyaannya sudah dihapus: tidak ada yang perlu diperbarui.
    if (!mounted || !_peran.any((e) => e.tanya.contains(q))) return;
    q.mengunggah = false;
    q.galatGambar = galat;
    if (url == null) {
      setState(() {});
      return;
    }
    q.ilustrasi = url;
    _tandai();
  }

  /// Pemilih status (jenjang) yang boleh mendaftar sebagai satu peran.
  List<Widget> _pilihJenjang(_EditPeran e) {
    final tema = Theme.of(context).textTheme;
    final nama = e.peran.label.toLowerCase();
    return [
      Semantics(header: true, child: Text('Status yang boleh mendaftar', style: tema.titleSmall)),
      const SizedBox(height: Jarak.s1),
      Text('Hanya pendaftar dengan status yang dicentang yang bisa mendaftar sebagai $nama.', style: tema.bodySmall),
      for (final j in Kontrak.daftarJenjang)
        CheckboxListTile(
          key: ValueKey('jenjang-${e.peran.nilai}-$j'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: e.jenjang.contains(j),
          onChanged: _aktif
              ? (v) {
                  if (v ?? false) {
                    e.jenjang.add(j);
                  } else {
                    e.jenjang.remove(j);
                  }
                  _tandai();
                }
              : null,
          title: Text(labelJenjang[j]!),
        ),
      if (e.jenjang.isEmpty)
        Spanduk(
          key: ValueKey('jenjang-kosong-${e.peran.nilai}'),
          nada: Nada.peringatan,
          pesan: _jenjangWajib(e)
              ? 'Belum ada status yang dipilih. Pendaftaran $nama tertutup, dan program tidak bisa diterbitkan atau disimpan saat terbit.'
              : 'Belum ada status yang dipilih. Pendaftaran $nama tertutup.',
        ),
    ];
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
          ..._pilihJenjang(e),
          const SizedBox(height: Jarak.s4),
          EditorMarkdown(controller: e.info, label: 'Info untuk pendaftar ${peran.label.toLowerCase()}', maks: Kontrak.batasInfoPendaftaranMaks, aktif: _aktif, padaUbah: _tandai, minBaris: 3),
          if (_p.bimbel) ...[
            const SizedBox(height: Jarak.s3),
            EditorMarkdown(controller: e.panduan, label: 'Panduan ${peran.label.toLowerCase()}', maks: Kontrak.batasPanduanMaks, aktif: _aktif, padaUbah: _tandai, minBaris: 3),
          ],
          const SizedBox(height: Jarak.s4),
          // Kunci: peringatan status di atas bisa muncul atau hilang tanpa menutup kotak yang sedang dibuka.
          DataOtomatisEditor(key: ValueKey('data-otomatis-${peran.nilai}'), peran: peran, seminar: !_p.bimbel, jenjang: e.jenjangUrut),
          const SizedBox(height: Jarak.s4),
          Semantics(
            header: true,
            child: Text('Pertanyaan tambahan (${e.tanya.length} dari ${Kontrak.batasPendaftaranPertanyaanMaks})', style: Theme.of(context).textTheme.titleSmall),
          ),
          const SizedBox(height: Jarak.s1),
          Text(
            '${jumlahUnggahan(e.tanya)} dari ${Kontrak.batasPendaftaranBerkasMaks} pertanyaan unggahan. Tanyakan hanya yang belum ada di Data otomatis.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: Jarak.s2),
          for (var i = 0; i < e.tanya.length; i++)
            Padding(
              key: ValueKey('tanya-${e.peran.nilai}-${e.tanya[i].id}'),
              padding: const EdgeInsets.only(bottom: Jarak.s3),
              child: KartuTanya(
                tanya: e.tanya[i],
                peran: e.peran.label.toLowerCase(),
                nomor: i + 1,
                jumlah: e.tanya.length,
                aktif: _aktif,
                bolehUnggahan: jumlahUnggahan(e.tanya) < Kontrak.batasPendaftaranBerkasMaks,
                padaUbah: _tandai,
                padaGeser: (arah) => _geserTanya(e, i, arah),
                padaHapus: () => _hapusTanya(e, i),
                padaPilihGambar: () => _pilihIlustrasi(e.tanya[i]),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _aktif && e.tanya.length < Kontrak.batasPendaftaranPertanyaanMaks ? () => _tambahTanya(e) : null,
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
            const SizedBox(height: Jarak.s1),
            BarisSimpan(berubah: _berubah, sibuk: _sibuk, bacaSaja: widget.konteks.bacaSaja, padaSimpan: _simpan),
            const SizedBox(height: Jarak.s10),
          ],
        ),
      ),
    ],
  );
}
