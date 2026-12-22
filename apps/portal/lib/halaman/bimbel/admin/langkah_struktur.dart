import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart' show HasilBuatPertemuan;
import '../../../tema.dart';
import '../../../util/bimbel/jadwal_grid.dart' show geserTanggal;
import '../../../widget/kartu_bagian.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'widget_program.dart';

class _EditMapel {
  _EditMapel({String id = '', String nama = '', String singkatan = ''})
    : id = TextEditingController(text: id),
      nama = TextEditingController(text: nama),
      singkatan = TextEditingController(text: singkatan),
      idManual = id.isNotEmpty;

  final TextEditingController id;
  final TextEditingController nama;
  final TextEditingController singkatan;

  /// Id sudah diisi atau diubah tangan: berhenti mengikuti singkatan.
  bool idManual;

  void dispose() {
    id.dispose();
    nama.dispose();
    singkatan.dispose();
  }
}

class _EditFase {
  _EditFase({String nama = '', this.mulai = '', this.selesai = ''}) : nama = TextEditingController(text: nama);

  final TextEditingController nama;
  String mulai;
  String selesai;

  void dispose() => nama.dispose();
}

final RegExp _polaKelas = RegExp(Kontrak.polaIdKelas);
final RegExp _polaMapel = RegExp(Kontrak.polaIdMapel);

/// Id mapel yang disarankan dari [teks]: huruf kecil dan angka saja, paling banyak 12 karakter.
String idMapelDari(String teks) {
  final bersih = teks.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  return bersih.length > Kontrak.batasIdMapelMaks ? bersih.substring(0, Kontrak.batasIdMapelMaks) : bersih;
}

/// Langkah "Struktur" (bimbel): kelas, mapel, fase, dan pembuatan pertemuan.
class LangkahStruktur extends ConsumerStatefulWidget {
  const LangkahStruktur({super.key, required this.konteks});

  final KonteksLangkah konteks;

  @override
  ConsumerState<LangkahStruktur> createState() => _LangkahStrukturState();
}

class _LangkahStrukturState extends ConsumerState<LangkahStruktur> {
  late final List<String> _kelas;
  late final List<_EditMapel> _mapel;
  late final List<_EditFase> _fase;
  final TextEditingController _kelasBaru = TextEditingController();
  String? _galatKelasBaru;
  bool _berubah = false;
  bool _sibuk = false;
  bool _membuat = false;
  HasilBuatPertemuan? _hasilBuat;

  ProgramBimbel get _p => widget.konteks.program;
  bool get _aktif => !widget.konteks.bacaSaja && !_sibuk && !_membuat;

  @override
  void initState() {
    super.initState();
    _kelas = [..._p.kelas];
    _mapel = [for (final m in _p.mapel) _EditMapel(id: m.id, nama: m.nama, singkatan: m.singkatan)];
    _fase = [for (final f in _p.fase) _EditFase(nama: f.nama, mulai: f.mulai, selesai: f.selesai)];
  }

  @override
  void dispose() {
    _kelasBaru.dispose();
    for (final m in _mapel) {
      m.dispose();
    }
    for (final f in _fase) {
      f.dispose();
    }
    super.dispose();
  }

  /// Buang pengendali baris yang dihapus setelah bingkai ini, supaya TextField lama sempat dilepas lebih dulu.
  void _buang(List<VoidCallback> pembuang) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final b in pembuang) {
        b();
      }
    });
  }

  void _tandai() {
    if (_berubah) {
      setState(() {});
      return;
    }
    setState(() => _berubah = true);
    widget.konteks.padaBerubah(true);
  }

  // ---------------------------------------------------------------------------------------------
  // Kelas

  void _tambahKelas() {
    final id = _kelasBaru.text.trim();
    String? galat;
    if (_kelas.length >= Kontrak.batasKelasMaks) {
      galat = 'Kelas paling banyak ${Kontrak.batasKelasMaks}.';
    } else if (!_polaKelas.hasMatch(id)) {
      galat = 'Id kelas 1 sampai ${Kontrak.batasIdKelasMaks} huruf atau angka, tanpa spasi dan garis bawah.';
    } else if (_kelas.contains(id)) {
      galat = 'Kelas $id sudah ada.';
    }
    if (galat != null) {
      setState(() => _galatKelasBaru = galat);
      return;
    }
    setState(() {
      _kelas.add(id);
      _kelasBaru.clear();
      _galatKelasBaru = null;
    });
    _tandai();
  }

  void _hapusKelas(String id) {
    setState(() => _kelas.remove(id));
    _tandai();
  }

  // ---------------------------------------------------------------------------------------------
  // Mapel

  Future<void> _pakaiPreset() async {
    if (_mapel.isNotEmpty) {
      final ya = await konfirmasi(
        context,
        judul: 'Ganti dengan 7 mapel UTBK?',
        isi: 'Daftar mapel sekarang akan diganti dengan Penalaran Umum, PPU, PBM, Pengetahuan Kuantitatif, Literasi Ilmu Pengetahuan, LBE, dan Penalaran Matematika.',
        ya: 'Ganti',
      );
      if (!ya || !mounted) return;
    }
    setState(() {
      _buang([for (final m in _mapel) m.dispose]);
      _mapel
        ..clear()
        ..addAll([for (final m in Mapel.bawaan) _EditMapel(id: m.id, nama: m.nama, singkatan: m.singkatan)]);
    });
    _tandai();
  }

  void _tambahMapel() {
    if (_mapel.length >= Kontrak.batasMapelMaks) return;
    setState(() => _mapel.add(_EditMapel()));
    _tandai();
  }

  void _hapusMapel(int i) {
    setState(() => _buang([_mapel.removeAt(i).dispose]));
    _tandai();
  }

  void _padaSingkatan(_EditMapel m) {
    if (!m.idManual) m.id.text = idMapelDari(m.singkatan.text.isEmpty ? m.nama.text : m.singkatan.text);
    _tandai();
  }

  // ---------------------------------------------------------------------------------------------
  // Fase

  void _tambahFase() {
    if (_fase.length >= Kontrak.batasFaseMaks) return;
    var mulai = '';
    var selesai = '';
    if (_fase.isNotEmpty && Fase.tanggal(_fase.last.selesai) != null) {
      mulai = geserTanggal(_fase.last.selesai, 1);
      selesai = geserTanggal(mulai, 6);
    }
    setState(() => _fase.add(_EditFase(nama: 'Fase ${_fase.length + 1}', mulai: mulai, selesai: selesai)));
    _tandai();
  }

  void _hapusFase(int i) {
    setState(() => _buang([_fase.removeAt(i).dispose]));
    _tandai();
  }

  Future<void> _pilihTanggal(_EditFase f, {required bool mulai}) async {
    final awal = mulai ? f.mulai : f.selesai;
    final t = await pilihTanggalWib(
      context,
      awal: awal.isEmpty ? null : awal,
      // Selesai tidak bisa sebelum mulai, dan mulai tidak bisa sesudah selesai.
      minimal: mulai ? null : f.mulai,
      maksimal: mulai ? f.selesai : null,
      bantuan: mulai ? 'Tanggal mulai fase (WIB)' : 'Tanggal selesai fase (WIB)',
    );
    if (t == null || !mounted) return;
    setState(() => mulai ? f.mulai = t : f.selesai = t);
    _tandai();
  }

  // ---------------------------------------------------------------------------------------------
  // Validasi dan simpan

  int get _jumlahPertemuan => _kelas.length * _mapel.length * _fase.length;

  /// Semua galat lokal, dengan kalimat yang mengikuti pemeriksaan server (docs/program-bimbel.md bagian 3).
  List<String> _galat() {
    final g = <String>[];
    if (_kelas.length > Kontrak.batasKelasMaks) g.add('Kelas paling banyak ${Kontrak.batasKelasMaks}.');
    if (_mapel.length > Kontrak.batasMapelMaks) g.add('Mapel paling banyak ${Kontrak.batasMapelMaks}.');
    if (_fase.length > Kontrak.batasFaseMaks) g.add('Fase paling banyak ${Kontrak.batasFaseMaks}.');
    final idDipakai = <String>{};
    for (var i = 0; i < _mapel.length; i++) {
      final m = _mapel[i];
      final n = i + 1;
      final id = m.id.text.trim();
      final nama = m.nama.text.trim();
      if (nama.isEmpty || nama.length > Kontrak.batasMapelNamaMaks) g.add('Mapel $n: nama wajib diisi, paling banyak ${Kontrak.batasMapelNamaMaks} karakter.');
      if (m.singkatan.text.trim().length > Kontrak.batasMapelSingkatanMaks) g.add('Mapel $n: singkatan paling banyak ${Kontrak.batasMapelSingkatanMaks} karakter.');
      if (!_polaMapel.hasMatch(id)) {
        g.add('Mapel $n: id 1 sampai ${Kontrak.batasIdMapelMaks} huruf kecil atau angka, tanpa spasi.');
      } else if (!idDipakai.add(id)) {
        g.add('Mapel $n: id $id dipakai dua kali.');
      }
    }
    String? akhirSebelumnya;
    for (var i = 0; i < _fase.length; i++) {
      final f = _fase[i];
      final n = i + 1;
      if (f.nama.text.trim().length > Kontrak.batasFaseNamaMaks) g.add('Fase $n: nama paling banyak ${Kontrak.batasFaseNamaMaks} karakter.');
      final a = Fase.tanggal(f.mulai);
      final b = Fase.tanggal(f.selesai);
      if (a == null || b == null) {
        g.add('Fase $n: pilih tanggal mulai dan tanggal selesai.');
        akhirSebelumnya = null;
        continue;
      }
      if (b.isBefore(a)) g.add('Fase $n: tanggal mulai harus sebelum atau sama dengan tanggal selesai.');
      if (akhirSebelumnya != null && f.mulai.compareTo(akhirSebelumnya) <= 0) g.add('Fase $n: tidak boleh tumpang tindih dengan fase sebelumnya.');
      akhirSebelumnya = f.selesai;
    }
    if (_jumlahPertemuan > Kontrak.batasPertemuanProgramMaks) {
      g.add('Struktur terlalu besar: kelas x mapel x fase paling banyak ${Kontrak.batasPertemuanProgramMaks} pertemuan.');
    }
    return g;
  }

  Future<void> _simpan() async {
    final galat = _galat();
    if (galat.isNotEmpty) {
      tampilkanPesan(context, galat.first, galat: true);
      return;
    }
    setState(() => _sibuk = true);
    final hasil = await widget.konteks.simpan({
      'kelas': [..._kelas],
      'mapel': [for (final m in _mapel) Mapel(id: m.id.text.trim(), nama: m.nama.text.trim(), singkatan: m.singkatan.text.trim()).keMap()],
      'fase': [
        for (var i = 0; i < _fase.length; i++) Fase(no: i + 1, nama: _fase[i].nama.text.trim(), mulai: _fase[i].mulai, selesai: _fase[i].selesai).keMap(),
      ],
    });
    if (!mounted) return;
    setState(() {
      _sibuk = false;
      if (hasil == null) _berubah = false;
    });
    if (hasil == null) widget.konteks.padaBerubah(false);
  }

  Future<void> _buatPertemuan() async {
    // Panggilan pertama menandai program (`pertemuanDibuat`), jadi dokumennya berubah oleh admin ini sendiri. Panggilan
    // berikutnya tidak menulis apa pun ke program.
    final menandai = !_p.pertemuanDibuat;
    if (menandai) widget.konteks.padaTulisSendiri(true);
    setState(() => _membuat = true);
    final hasil = await cobaAksi(context, () => ref.read(fungsiBimbelProvider).buatPertemuan(_p.id));
    if (!mounted) return;
    if (menandai && hasil == null) widget.konteks.padaTulisSendiri(false);
    setState(() {
      _membuat = false;
      if (hasil != null) _hasilBuat = hasil;
    });
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  /// Kotak satu butir (mapel, fase) di dalam kartu.
  static final BoxDecoration _kotakButir = BoxDecoration(color: Warna.tinta50, border: Border.all(color: Warna.garis), borderRadius: Sudut.rSedang);

  /// Lebar kotak butir (dibagi skala teks) mulai dari mana mapel dan fase tampil satu baris per butir.
  static const double _lebarSebaris = 600;

  /// Mapel dan fase satu baris per butir bila kotaknya cukup lebar untuk teks sebesar ini: tujuh mapel muat di satu layar.
  bool _sebaris(BoxConstraints c) => c.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= _lebarSebaris;

  /// Label butir di kiri baris (layout sebaris), sejajar dengan kolom isian.
  Widget _labelSebaris(String teks) => SizedBox(
    width: 72,
    child: Padding(padding: const EdgeInsets.only(top: Jarak.s4), child: Text(teks, style: Theme.of(context).textTheme.titleSmall)),
  );

  Widget _kartuKelas() => KartuBagian(
    judul: 'Kelas',
    ikon: Icons.meeting_room_outlined,
    keterangan: 'Rombongan belajar, mis. A dan B. Paling banyak ${Kontrak.batasKelasMaks} kelas.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_kelas.isEmpty) Text('Belum ada kelas.', style: TextStyle(color: Warna.teksRedup)),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            for (final k in _kelas)
              Container(
                padding: const EdgeInsets.only(left: Jarak.s4),
                decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rPil, border: Border.all(color: Warna.tinta200)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Kelas $k', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta900)),
                    if (_aktif) IconButton(tooltip: 'Hapus kelas $k', onPressed: () => _hapusKelas(k), icon: const Icon(Icons.close, size: 20)),
                    if (!_aktif) const SizedBox(width: Jarak.s4, height: 40),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: Jarak.s4),
        TextField(
          controller: _kelasBaru,
          enabled: _aktif && _kelas.length < Kontrak.batasKelasMaks,
          maxLength: Kontrak.batasIdKelasMaks,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(labelText: 'Id kelas baru', hintText: 'A', errorText: _galatKelasBaru, errorMaxLines: 3, counterText: ''),
          onSubmitted: (_) => _tambahKelas(),
        ),
        const SizedBox(height: Jarak.s2),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: _aktif && _kelas.length < Kontrak.batasKelasMaks ? _tambahKelas : null, icon: const Icon(Icons.add), label: const Text('Tambah kelas')),
        ),
      ],
    ),
  );

  Widget _kartuMapel() => KartuBagian(
    judul: 'Mata pelajaran',
    ikon: Icons.menu_book_outlined,
    keterangan: 'Mapel yang diajarkan di setiap kelas. Paling banyak ${Kontrak.batasMapelMaks} mapel.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: _aktif ? _pakaiPreset : null, icon: const Icon(Icons.playlist_add_check), label: const Text('Pakai 7 mapel UTBK')),
        ),
        const SizedBox(height: Jarak.s3),
        if (_mapel.isEmpty) Padding(padding: const EdgeInsets.only(bottom: Jarak.s3), child: Text('Belum ada mapel.', style: TextStyle(color: Warna.teksRedup))),
        for (var i = 0; i < _mapel.length; i++) ...[
          _barisMapel(i),
          const SizedBox(height: Jarak.s3),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: _aktif && _mapel.length < Kontrak.batasMapelMaks ? _tambahMapel : null, icon: const Icon(Icons.add), label: const Text('Tambah mapel')),
        ),
      ],
    ),
  );

  Widget _barisMapel(int i) {
    final m = _mapel[i];
    final nama = TextField(
      controller: m.nama,
      enabled: _aktif,
      maxLength: Kontrak.batasMapelNamaMaks,
      decoration: InputDecoration(labelText: 'Nama mapel ${i + 1}', counterText: ''),
      onChanged: (_) => _padaSingkatan(m),
    );
    final singkatan = TextField(
      controller: m.singkatan,
      enabled: _aktif,
      maxLength: Kontrak.batasMapelSingkatanMaks,
      decoration: InputDecoration(labelText: 'Singkatan ${i + 1}', counterText: ''),
      onChanged: (_) => _padaSingkatan(m),
    );
    final id = TextField(
      controller: m.id,
      enabled: _aktif,
      maxLength: Kontrak.batasIdMapelMaks,
      decoration: InputDecoration(labelText: 'Id ${i + 1}', helperText: 'huruf kecil', counterText: ''),
      onChanged: (_) {
        m.idManual = true;
        _tandai();
      },
    );
    final hapus = IconButton(tooltip: 'Hapus mapel ${i + 1}', onPressed: _aktif ? () => _hapusMapel(i) : null, icon: const Icon(Icons.delete_outline));
    return Container(
      padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s1, Jarak.s1, Jarak.s3),
      decoration: _kotakButir,
      child: LayoutBuilder(
        builder: (context, c) => _sebaris(c)
            ? Padding(
                padding: const EdgeInsets.only(top: Jarak.s2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _labelSebaris('Mapel ${i + 1}'),
                    Expanded(flex: 4, child: nama),
                    const SizedBox(width: Jarak.s3),
                    Expanded(flex: 2, child: singkatan),
                    const SizedBox(width: Jarak.s3),
                    Expanded(flex: 2, child: id),
                    Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: hapus),
                  ],
                ),
              )
            : _barisMapelBertumpuk(i, nama, singkatan, id, hapus),
      ),
    );
  }

  Widget _barisMapelBertumpuk(int i, Widget nama, Widget singkatan, Widget id, Widget hapus) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: Text('Mapel ${i + 1}', style: Theme.of(context).textTheme.titleSmall)),
          hapus,
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(right: Jarak.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            nama,
            const SizedBox(height: Jarak.s3),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: singkatan),
                const SizedBox(width: Jarak.s3),
                Expanded(child: id),
              ],
            ),
          ],
        ),
      ),
    ],
  );

  Widget _kartuFase() => KartuBagian(
    judul: 'Fase',
    ikon: Icons.date_range_outlined,
    keterangan: 'Setiap fase adalah rentang tanggal untuk satu sesi semua mapel. Fase harus berurutan dan tidak boleh tumpang tindih. Paling banyak ${Kontrak.batasFaseMaks} fase.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_fase.isEmpty) Padding(padding: const EdgeInsets.only(bottom: Jarak.s3), child: Text('Belum ada fase.', style: TextStyle(color: Warna.teksRedup))),
        for (var i = 0; i < _fase.length; i++) ...[
          _barisFase(i),
          const SizedBox(height: Jarak.s3),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: _aktif && _fase.length < Kontrak.batasFaseMaks ? _tambahFase : null, icon: const Icon(Icons.add), label: const Text('Tambah fase')),
        ),
      ],
    ),
  );

  Widget _barisFase(int i) {
    final f = _fase[i];
    final nama = TextField(
      controller: f.nama,
      enabled: _aktif,
      maxLength: Kontrak.batasFaseNamaMaks,
      decoration: InputDecoration(labelText: 'Nama fase ${i + 1}', counterText: ''),
      onChanged: (_) => _tandai(),
    );
    final tanggal = Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      children: [
        TombolTanggal(label: 'Mulai', nilai: f.mulai, aktif: _aktif, padaPilih: () => _pilihTanggal(f, mulai: true)),
        TombolTanggal(label: 'Selesai', nilai: f.selesai, aktif: _aktif, padaPilih: () => _pilihTanggal(f, mulai: false)),
      ],
    );
    final hapus = IconButton(tooltip: 'Hapus fase ${i + 1}', onPressed: _aktif ? () => _hapusFase(i) : null, icon: const Icon(Icons.delete_outline));
    return Container(
      padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s1, Jarak.s1, Jarak.s3),
      decoration: _kotakButir,
      child: LayoutBuilder(
        builder: (context, c) => _sebaris(c)
            ? Padding(
                padding: const EdgeInsets.only(top: Jarak.s2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _labelSebaris('Fase ${i + 1}'),
                    Expanded(flex: 2, child: nama),
                    const SizedBox(width: Jarak.s3),
                    Expanded(flex: 3, child: Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: tanggal)),
                    Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: hapus),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Fase ${i + 1}', style: Theme.of(context).textTheme.titleSmall)),
                      hapus,
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: Jarak.s2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [nama, const SizedBox(height: Jarak.s3), tanggal],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _kartuPertemuan() {
    final p = _p;
    final siap = p.kelas.isNotEmpty && p.mapel.isNotEmpty && p.fase.isNotEmpty;
    final bisa = _aktif && !_berubah && siap;
    final h = _hasilBuat;
    return KartuBagian(
      judul: 'Pertemuan',
      ikon: Icons.event_available_outlined,
      penekanan: !p.pertemuanDibuat && siap && !_berubah,
      keterangan: p.pertemuanDibuat ? 'Pertemuan sudah dibuat. Tekan lagi untuk menyelaraskannya setelah struktur berubah.' : 'Pertemuan dibuat dari struktur yang sudah disimpan.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Setiap kombinasi kelas, mapel, dan fase menjadi satu pertemuan. Struktur yang sudah punya data (jadwal, materi, atau absen) tidak bisa dihapus.',
          ),
          const SizedBox(height: Jarak.s3),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: bisa ? _buatPertemuan : null,
              icon: _membuat ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.event_available),
              label: Text(_membuat ? 'Membuat pertemuan' : p.pertemuanDibuat ? 'Selaraskan pertemuan' : 'Buat pertemuan'),
            ),
          ),
          if (_berubah) ...[
            const SizedBox(height: Jarak.s2),
            const Text('Simpan struktur dulu sebelum membuat pertemuan.', style: TextStyle(color: Warna.raguTeks, fontWeight: FontWeight.w600)),
          ] else if (!siap) ...[
            const SizedBox(height: Jarak.s2),
            const Text('Lengkapi dan simpan kelas, mapel, dan fase dulu.'),
          ],
          if (h != null) ...[
            const SizedBox(height: Jarak.s3),
            Spanduk(
              nada: Nada.sukses,
              pesan: '${h.dibuat} pertemuan dibuat, ${h.ada} sudah ada.${h.peringatan.isEmpty ? '' : '\n${h.peringatan.join('\n')}'}',
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final galat = _berubah ? _galat() : const <String>[];
    final terlalu = _jumlahPertemuan > Kontrak.batasPertemuanProgramMaks;
    return ListView(
      children: [
        Lebar(
          maks: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const KepalaLangkah(),
              _kartuKelas(),
              const SizedBox(height: Jarak.s4),
              _kartuMapel(),
              const SizedBox(height: Jarak.s4),
              _kartuFase(),
              const SizedBox(height: Jarak.s4),
              Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1, right: Jarak.s2),
                      child: Icon(terlalu ? Icons.error_outline : Icons.functions, size: 20, color: terlalu ? Warna.salah : Warna.tinta700),
                    ),
                    Expanded(
                      child: Text(
                        '${_kelas.length} kelas x ${_mapel.length} mapel x ${_fase.length} fase = $_jumlahPertemuan pertemuan',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(color: terlalu ? Warna.salah : Warna.tinta900),
                      ),
                    ),
                  ],
                ),
              ),
              if (galat.isNotEmpty) ...[
                const SizedBox(height: Jarak.s3),
                DaftarGalat(galat, maks: 5),
              ],
              const SizedBox(height: Jarak.s4),
              BarisSimpan(berubah: _berubah, sibuk: _sibuk, bacaSaja: widget.konteks.bacaSaja, padaSimpan: _simpan),
              const SizedBox(height: Jarak.s6),
              _kartuPertemuan(),
              const SizedBox(height: Jarak.s10),
            ],
          ),
        ),
      ],
    );
  }
}
