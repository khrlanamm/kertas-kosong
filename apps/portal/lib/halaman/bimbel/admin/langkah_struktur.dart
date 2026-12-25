import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart' show HasilBuatPertemuan;
import '../../../tema.dart';
import '../../../util/bimbel/jadwal_grid.dart' show geserTanggal;
import '../../../util/bimbel/sebutan_id.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/pertanyaan.dart' show GalatPertanyaan;
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'widget_program.dart';

/// Satu galat isian. [kunci] menunjuk kolomnya (mis. `mapel.1.nama`); kosong untuk galat seluruh struktur.
typedef _Galat = ({String kunci, String pesan});

class _EditMapel {
  _EditMapel({String id = '', String nama = '', String singkatan = '', this.idTerkunci = false})
    : id = TextEditingController(text: id),
      nama = TextEditingController(text: nama),
      singkatan = TextEditingController(text: singkatan),
      idManual = id.isNotEmpty;

  final TextEditingController id;
  final TextEditingController nama;
  final TextEditingController singkatan;

  /// Id sudah diisi atau diubah tangan: berhenti mengikuti singkatan.
  bool idManual;

  /// Id sudah tersimpan di program dan dipakai slot, pertemuan, dan pilihan mapel pendaftar: tidak bisa diubah lagi.
  bool idTerkunci;

  void dispose() {
    id.dispose();
    nama.dispose();
    singkatan.dispose();
  }
}

class _EditFase {
  _EditFase({String nama = '', this.mulai = '', this.selesai = '', this.tersimpan = false}) : nama = TextEditingController(text: nama);

  final TextEditingController nama;
  String mulai;
  String selesai;

  /// Sudah tersimpan di program dengan nomor urutnya, jadi jadwal, materi, dan absen bisa menempel pada nomor itu.
  bool tersimpan;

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

  /// Simpan pernah ditolak: pesan galat ikut tampil di kolomnya sampai struktur tersimpan.
  bool _dicoba = false;

  /// Fase tersimpan yang sudah dihapus di layar tetapi belum di server, sesudah pertemuan dibuat. Fase seperti itu hanya bisa
  /// dihapus dari yang terakhir, jadi mengembalikannya dari belakang daftar ini memberi tiap fase nomornya semula.
  final List<_EditFase> _faseDihapus = [];

  /// Kunci tiap kolom menurut [_Galat.kunci], untuk menggulir ke kolom pertama yang salah saat Simpan ditolak.
  final Map<String, GlobalKey> _kunciKolom = {};

  ProgramBimbel get _p => widget.konteks.program;
  bool get _aktif => !widget.konteks.bacaSaja && !_sibuk && !_membuat;

  @override
  void initState() {
    super.initState();
    _kelas = [..._p.kelas];
    _mapel = [for (final m in _p.mapel) _editMapel(m)];
    _fase = [for (final f in _p.fase) _EditFase(nama: f.nama, mulai: f.mulai, selesai: f.selesai, tersimpan: true)];
  }

  _EditMapel _editMapel(Mapel m) =>
      _EditMapel(id: m.id, nama: m.nama, singkatan: m.singkatan, idTerkunci: _p.mapel.any((x) => x.id == m.id));

  @override
  void dispose() {
    _kelasBaru.dispose();
    for (final m in _mapel) {
      m.dispose();
    }
    for (final f in [..._fase, ..._faseDihapus]) {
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
    final teks = _kelasBaru.text.trim();
    // "a" yang diketik tanpa Shift berarti kelas A. Id yang lebih panjang disimpan seperti diketik.
    final id = teks.length == 1 ? teks.toUpperCase() : teks;
    final kembar = _kelas.where((k) => k.toLowerCase() == id.toLowerCase()).firstOrNull;
    String? galat;
    if (_kelas.length >= Kontrak.batasKelasMaks) {
      galat = 'Kelas paling banyak ${Kontrak.batasKelasMaks}.';
    } else if (!_polaKelas.hasMatch(id)) {
      galat = 'Id kelas 1 sampai ${Kontrak.batasIdKelasMaks} huruf atau angka, tanpa spasi dan garis bawah.';
    } else if (kembar != null) {
      galat = 'Kelas $kembar sudah ada.';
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
        isi: 'Daftar mapel sekarang akan diganti dengan: ${Mapel.bawaan.map((m) => m.nama).join(', ')}.',
        ya: 'Ganti',
      );
      if (!ya || !mounted) return;
    }
    setState(() {
      _buang([for (final m in _mapel) m.dispose]);
      _mapel
        ..clear()
        ..addAll([for (final m in Mapel.bawaan) _editMapel(m)]);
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
    if (!m.idManual && !m.idTerkunci) m.id.text = idMapelDari(m.singkatan.text.isEmpty ? m.nama.text : m.singkatan.text);
    _tandai();
  }

  // ---------------------------------------------------------------------------------------------
  // Fase

  void _tambahFase() {
    if (_fase.length >= Kontrak.batasFaseMaks) return;
    // Fase baru akan memakai nomor fase yang dihapus beserta isinya, dan server mengiranya fase lama yang ganti nama.
    if (_faseDihapus.isNotEmpty) {
      tampilkanPesan(context, 'Simpan atau kembalikan dulu fase yang dihapus, baru tambah fase baru.', galat: true);
      return;
    }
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
    // Baris sesudahnya mengambil alih nomor fase yang dihapus beserta jadwal, materi, dan absennya.
    if (_p.pertemuanDibuat && _fase[i].tersimpan && i < _fase.length - 1) {
      tampilkanPesan(
        context,
        'Fase ${i + 1} belum bisa dihapus. Jadwal, materi, dan absen tersimpan menurut nomor fase, jadi hapus mulai dari fase terakhir.',
        galat: true,
      );
      return;
    }
    setState(() {
      final f = _fase.removeAt(i);
      if (_p.pertemuanDibuat && f.tersimpan) {
        _faseDihapus.add(f);
      } else {
        _buang([f.dispose]);
      }
      // Nama bawaan mengikuti nomor barunya; nama buatan admin tidak disentuh.
      for (var j = i; j < _fase.length; j++) {
        if (_fase[j].nama.text == 'Fase ${j + 2}') _fase[j].nama.text = 'Fase ${j + 1}';
      }
    });
    _tandai();
  }

  void _kembalikanFase() {
    setState(() => _fase.add(_faseDihapus.removeLast()));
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
      bantuan: mulai ? 'Mulai fase' : 'Selesai fase',
    );
    if (t == null || !mounted) return;
    setState(() => mulai ? f.mulai = t : f.selesai = t);
    _tandai();
  }

  // ---------------------------------------------------------------------------------------------
  // Validasi dan simpan

  int get _jumlahPertemuan => _kelas.length * _mapel.length * _fase.length;

  /// Semua galat lokal, dengan kalimat yang mengikuti pemeriksaan server (docs/program-bimbel.md bagian 3).
  List<_Galat> _galat() {
    final g = <_Galat>[];
    void umum(String pesan) => g.add((kunci: '', pesan: pesan));
    void mapel(int n, String kolom, String pesan) => g.add((kunci: 'mapel.$n.$kolom', pesan: 'Mapel $n: $pesan'));
    void fase(int n, String kolom, String pesan) => g.add((kunci: 'fase.$n.$kolom', pesan: 'Fase $n: $pesan'));
    if (_kelas.length > Kontrak.batasKelasMaks) umum('Kelas paling banyak ${Kontrak.batasKelasMaks}.');
    if (_mapel.length > Kontrak.batasMapelMaks) umum('Mapel paling banyak ${Kontrak.batasMapelMaks}.');
    if (_fase.length > Kontrak.batasFaseMaks) umum('Fase paling banyak ${Kontrak.batasFaseMaks}.');
    final idDipakai = <String>{};
    for (var i = 0; i < _mapel.length; i++) {
      final m = _mapel[i];
      final n = i + 1;
      final id = m.id.text.trim();
      final nama = m.nama.text.trim();
      final singkatan = m.singkatan.text.trim();
      if (nama.isEmpty || nama.length > Kontrak.batasMapelNamaMaks) mapel(n, 'nama', 'nama wajib diisi, paling banyak ${Kontrak.batasMapelNamaMaks} karakter.');
      if (singkatan.isEmpty || singkatan.length > Kontrak.batasMapelSingkatanMaks) {
        mapel(n, 'singkatan', 'singkatan wajib diisi, paling banyak ${Kontrak.batasMapelSingkatanMaks} karakter.');
      }
      if (!_polaMapel.hasMatch(id)) {
        mapel(n, 'id', 'id 1 sampai ${Kontrak.batasIdMapelMaks} huruf kecil atau angka, tanpa spasi.');
      } else if (!idDipakai.add(id)) {
        mapel(n, 'id', 'id $id dipakai dua kali.');
      }
    }
    final namaDipakai = <String, int>{};
    String? akhirSebelumnya;
    for (var i = 0; i < _fase.length; i++) {
      final f = _fase[i];
      final n = i + 1;
      final nama = f.nama.text.trim();
      if (nama.isEmpty || nama.length > Kontrak.batasFaseNamaMaks) {
        fase(n, 'nama', 'nama wajib diisi, paling banyak ${Kontrak.batasFaseNamaMaks} karakter.');
      } else {
        // Nama fase adalah satu-satunya label di pilihan fase langkah Jadwal dan di judul bawaan pertemuan.
        final m = namaDipakai.putIfAbsent(nama.toLowerCase(), () => n);
        if (m != n) fase(n, 'nama', 'nama sama dengan fase $m.');
      }
      final a = Fase.tanggal(f.mulai);
      final b = Fase.tanggal(f.selesai);
      if (a == null || b == null) {
        fase(n, 'tanggal', 'pilih tanggal mulai dan tanggal selesai.');
        akhirSebelumnya = null;
        continue;
      }
      if (b.isBefore(a)) fase(n, 'tanggal', 'tanggal mulai harus sebelum atau sama dengan tanggal selesai.');
      if (akhirSebelumnya != null && f.mulai.compareTo(akhirSebelumnya) <= 0) fase(n, 'tanggal', 'tidak boleh tumpang tindih dengan fase sebelumnya.');
      akhirSebelumnya = f.selesai;
    }
    if (_jumlahPertemuan > Kontrak.batasPertemuanProgramMaks) {
      umum('Struktur terlalu besar: kelas x mapel x fase paling banyak ${Kontrak.batasPertemuanProgramMaks} pertemuan.');
    }
    return g;
  }

  /// Galat pertama tiap kolom, tanpa awalan "Mapel 1: " karena letak kolomnya sudah jelas.
  Map<String, String> _galatKolom(List<_Galat> galat) {
    final hasil = <String, String>{};
    for (final g in galat) {
      if (g.kunci.isEmpty) continue;
      final pesan = g.pesan.substring(g.pesan.indexOf(': ') + 2);
      hasil.putIfAbsent(g.kunci, () => '${pesan[0].toUpperCase()}${pesan.substring(1)}');
    }
    return hasil;
  }

  /// Gulir ke kolom [kunci] sesudah pesan galatnya tergambar.
  void _gulirKe(String kunci) {
    WidgetsBinding.instance.addPostFrameCallback((_) => tunjukkanDiLayar(_kunciKolom[kunci]?.currentContext, posisi: 0.3));
  }

  Future<void> _simpan() async {
    final galat = _galat();
    if (galat.isNotEmpty) {
      tampilkanPesan(context, galat.first.pesan, galat: true);
      setState(() => _dicoba = true);
      _gulirKe(galat.first.kunci);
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
      if (hasil == null) {
        _berubah = false;
        _dicoba = false;
        _buang([for (final f in _faseDihapus) f.dispose]);
        _faseDihapus.clear();
        _hasilBuat = null;
        for (final m in _mapel) {
          m.idTerkunci = true;
        }
        for (final f in _fase) {
          f.tersimpan = true;
        }
      }
    });
    if (hasil == null) widget.konteks.padaBerubah(false);
  }

  Future<void> _buatPertemuan() async {
    // Panggilan pertama menandai program (`pertemuanDibuat`), jadi dokumennya berubah oleh admin ini sendiri. Panggilan
    // berikutnya tidak menulis apa pun ke program.
    final menandai = !_p.pertemuanDibuat;
    if (menandai) widget.konteks.padaTulisSendiri(true);
    setState(() => _membuat = true);
    try {
      final hasil = await ref.read(fungsiBimbelProvider).buatPertemuan(_p.id);
      if (!mounted) return;
      setState(() {
        _membuat = false;
        _hasilBuat = hasil;
      });
      widget.konteks.padaPertemuanSelaras?.call();
    } catch (e) {
      if (!mounted) return;
      final galat = GalatBimbel.dari(e);
      setState(() => _membuat = false);
      // Jawaban yang hilang: tandanya mungkin sudah tertulis, jadi dokumen berikutnya dari akun ini tetap miliknya sendiri.
      if (menandai && !galat.jawabanHilang) widget.konteks.padaTulisSendiri(false);
      tampilkanPesan(context, galat.pesan, galat: true);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  /// Kotak satu butir (mapel, fase) di dalam kartu.
  static final BoxDecoration _kotakButir = BoxDecoration(color: Warna.tinta50, border: Border.all(color: Warna.garis), borderRadius: Sudut.rSedang);

  /// Lebar kotak butir (dibagi skala teks) mulai dari mana fase tampil satu baris per butir.
  static const double _lebarSebarisFase = 600;

  /// Sama untuk mapel. Di bawah lebar ini nama mapel bawaan terpanjang terpotong di kolomnya.
  static const double _lebarSebarisMapel = 716;

  /// Satu baris per butir bila kotaknya cukup lebar untuk teks sebesar ini: tujuh mapel muat di satu layar.
  bool _sebaris(BoxConstraints c, double minimal) => c.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= minimal;

  /// Beri [isi] kunci kolomnya, tujuan gulir [_gulirKe].
  Widget _berkunci(String kunci, Widget isi) => KeyedSubtree(key: _kunciKolom.putIfAbsent(kunci, GlobalKey.new), child: isi);

  /// Kolom isian pendek. Teks yang melewati [maks] tidak dipotong, melainkan ditandai; galat dari [galat] ditulis di bawahnya.
  Widget _isian(
    String kunci,
    TextEditingController controller, {
    required String label,
    required int maks,
    required Map<String, String> galat,
    required VoidCallback padaUbah,
    bool aktif = true,
    String? bantuan,
  }) => _berkunci(
    kunci,
    TextField(
      controller: controller,
      enabled: _aktif && aktif,
      maxLength: maks,
      maxLengthEnforcement: MaxLengthEnforcement.none,
      decoration: InputDecoration(
        labelText: label,
        helperText: bantuan,
        counterText: '',
        errorText: teksKelebihan(controller.text, maks) ?? galat[kunci],
        // Kolom Singkatan dan Id sempit: pesannya butuh banyak baris, dan angka batasnya ada di ujung.
        errorMaxLines: 10,
      ),
      onChanged: (_) => padaUbah(),
    ),
  );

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
                    Flexible(child: Text('Kelas $k', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta900))),
                    if (_aktif) IconButton(tooltip: 'Hapus kelas $k', onPressed: () => _hapusKelas(k), icon: const Icon(Icons.close, size: 20)),
                    if (!_aktif) const SizedBox(width: Jarak.s4, height: 40),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: Jarak.s4),
        // Simpul sendiri supaya nama kelas di atasnya tidak ikut dibacakan sebagai nama kolom.
        Semantics(
          container: true,
          child: TextField(
            controller: _kelasBaru,
            enabled: _aktif && _kelas.length < Kontrak.batasKelasMaks,
            maxLength: Kontrak.batasIdKelasMaks,
            maxLengthEnforcement: MaxLengthEnforcement.none,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(labelText: 'Id kelas baru', hintText: 'A', errorText: _galatKelasBaru, errorMaxLines: 3, counterText: ''),
            onSubmitted: (_) => _tambahKelas(),
          ),
        ),
        const SizedBox(height: Jarak.s2),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: _aktif && _kelas.length < Kontrak.batasKelasMaks ? _tambahKelas : null, icon: const Icon(Icons.add), label: const Text('Tambah kelas')),
        ),
      ],
    ),
  );

  Widget _kartuMapel(Map<String, String> galat) => KartuBagian(
    judul: 'Mata pelajaran',
    ikon: Icons.menu_book_outlined,
    keterangan:
        'Mapel yang diajarkan di setiap kelas. Paling banyak ${Kontrak.batasMapelMaks} mapel.'
        '${!widget.konteks.bacaSaja && _mapel.any((m) => m.idTerkunci) ? ' Id mapel yang sudah disimpan tidak bisa diubah. Ubah nama atau singkatannya saja.' : ''}',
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
          _barisMapel(i, galat),
          const SizedBox(height: Jarak.s3),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: _aktif && _mapel.length < Kontrak.batasMapelMaks ? _tambahMapel : null, icon: const Icon(Icons.add), label: const Text('Tambah mapel')),
        ),
      ],
    ),
  );

  Widget _barisMapel(int i, Map<String, String> galat) {
    final m = _mapel[i];
    final n = i + 1;
    final nama = _isian(
      'mapel.$n.nama',
      m.nama,
      label: 'Nama mapel $n',
      maks: Kontrak.batasMapelNamaMaks,
      galat: galat,
      padaUbah: () => _padaSingkatan(m),
    );
    final singkatan = _isian(
      'mapel.$n.singkatan',
      m.singkatan,
      label: 'Singkatan $n',
      maks: Kontrak.batasMapelSingkatanMaks,
      galat: galat,
      padaUbah: () => _padaSingkatan(m),
    );
    final id = _isian(
      'mapel.$n.id',
      m.id,
      label: 'Id $n',
      maks: Kontrak.batasIdMapelMaks,
      galat: galat,
      aktif: !m.idTerkunci,
      bantuan: m.idTerkunci ? 'tetap' : 'huruf kecil',
      padaUbah: () {
        m.idManual = true;
        _tandai();
      },
    );
    final hapus = IconButton(tooltip: 'Hapus mapel ${i + 1}', onPressed: _aktif ? () => _hapusMapel(i) : null, icon: const Icon(Icons.delete_outline));
    return Container(
      padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s1, Jarak.s1, Jarak.s3),
      decoration: _kotakButir,
      child: LayoutBuilder(
        builder: (context, c) => _sebaris(c, _lebarSebarisMapel)
            ? Padding(
                padding: const EdgeInsets.only(top: Jarak.s2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _labelSebaris('Mapel ${i + 1}'),
                    Expanded(flex: 7, child: nama),
                    const SizedBox(width: Jarak.s3),
                    Expanded(flex: 3, child: singkatan),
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

  Widget _kartuFase(Map<String, String> galat) => KartuBagian(
    judul: 'Fase',
    ikon: Icons.date_range_outlined,
    keterangan: 'Setiap fase adalah rentang tanggal untuk satu sesi semua mapel. Fase harus berurutan dan tidak boleh tumpang tindih. Paling banyak ${Kontrak.batasFaseMaks} fase.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_fase.isEmpty) Padding(padding: const EdgeInsets.only(bottom: Jarak.s3), child: Text('Belum ada fase.', style: TextStyle(color: Warna.teksRedup))),
        for (var i = 0; i < _fase.length; i++) ...[
          _barisFase(i, galat),
          const SizedBox(height: Jarak.s3),
        ],
        if (_faseDihapus.isNotEmpty) ...[
          Spanduk(
            nada: Nada.peringatan,
            pesan: '${_faseDihapus.length == 1 ? 'Fase ${_fase.length + 1}' : '${_faseDihapus.length} fase'} dihapus begitu kamu menekan Simpan.',
            aksi: TextButton.icon(onPressed: _aktif ? _kembalikanFase : null, icon: const Icon(Icons.undo), label: Text('Kembalikan fase ${_fase.length + 1}')),
          ),
          const SizedBox(height: Jarak.s3),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: _aktif && _fase.length < Kontrak.batasFaseMaks ? _tambahFase : null, icon: const Icon(Icons.add), label: const Text('Tambah fase')),
        ),
      ],
    ),
  );

  Widget _barisFase(int i, Map<String, String> galat) {
    final f = _fase[i];
    final n = i + 1;
    final nama = _isian('fase.$n.nama', f.nama, label: 'Nama fase $n', maks: Kontrak.batasFaseNamaMaks, galat: galat, padaUbah: _tandai);
    final tanggal = _berkunci(
      'fase.$n.tanggal',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s2,
            children: [
              TombolTanggal(label: 'Mulai', nilai: f.mulai, aktif: _aktif, padaPilih: () => _pilihTanggal(f, mulai: true)),
              TombolTanggal(label: 'Selesai', nilai: f.selesai, aktif: _aktif, padaPilih: () => _pilihTanggal(f, mulai: false)),
            ],
          ),
          GalatPertanyaan(galat['fase.$n.tanggal']),
        ],
      ),
    );
    final hapus = IconButton(tooltip: 'Hapus fase ${i + 1}', onPressed: _aktif ? () => _hapusFase(i) : null, icon: const Icon(Icons.delete_outline));
    return Container(
      padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s1, Jarak.s1, Jarak.s3),
      decoration: _kotakButir,
      child: LayoutBuilder(
        builder: (context, c) => _sebaris(c, _lebarSebarisFase)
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
              nada: h.peringatan.isEmpty ? Nada.sukses : Nada.peringatan,
              pesan: [
                '${h.dibuat} pertemuan dibuat, ${h.ada} sudah ada${h.dihapus > 0 ? ', ${h.dihapus} dihapus' : ''}.',
                for (final w in h.peringatan) pesanRamah(w, p),
              ].join('\n'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final galat = _berubah ? _galat() : const <_Galat>[];
    final kolom = _dicoba ? _galatKolom(galat) : const <String, String>{};
    final terlalu = _jumlahPertemuan > Kontrak.batasPertemuanProgramMaks;
    return ListView(
      children: [
        Lebar(
          maks: 900,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const KepalaLangkah(),
              _kartuKelas(),
              const SizedBox(height: Jarak.s4),
              _kartuMapel(kolom),
              const SizedBox(height: Jarak.s4),
              _kartuFase(kolom),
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
                _berkunci('', DaftarGalat([for (final g in galat) g.pesan], maks: 5)),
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
