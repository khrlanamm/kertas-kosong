import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../../widget/spanduk.dart';

/// Keadaan satu [EditorCatatan] bagi panel yang memuatnya: apakah ada ketikan yang belum disimpan, apakah catatannya baru diubah
/// admin lain, dan cara menyimpannya sebelum panel mengirim keputusan.
class PengendaliCatatan extends ChangeNotifier {
  _EditorCatatanState? _editor;
  bool _kotor = false;

  /// [judulBentrok] saat panel terakhir dikabari.
  String? _bentrokDikabarkan;

  bool get kotor => _kotor;

  /// Judul catatannya selama perubahan admin lain belum dijawab di editornya; null bila tidak ada bentrok.
  String? get judulBentrok => _editor?._punyaLain == null ? null : _editor!.widget.judul;

  /// Simpan ketikan yang belum tersimpan. True bila tidak ada yang tertinggal; false juga selama [judulBentrok] terisi, karena
  /// menyimpannya akan menghapus catatan admin lain.
  Future<bool> simpanBilaPerlu() async {
    final editor = _editor;
    if (editor == null) return true;
    if (judulBentrok != null) return false;
    return _kotor ? editor._simpan() : true;
  }

  void _pasang(_EditorCatatanState editor) {
    _editor = editor;
    _kotor = false;
    _bentrokDikabarkan = null;
  }

  void _atur(_EditorCatatanState editor, bool kotor) {
    _editor = editor;
    if (kotor == _kotor && judulBentrok == _bentrokDikabarkan) return;
    _kotor = kotor;
    _bentrokDikabarkan = judulBentrok;
    notifyListeners();
  }

  void _lepas(_EditorCatatanState editor) {
    // Editor pendaftar berikutnya sudah terpasang lebih dulu: jangan hapus tandanya.
    if (!identical(_editor, editor)) return;
    _editor = null;
    _kotor = false;
  }
}

/// Satu kotak catatan dengan tombol simpan. [awal] = isi tersimpan saat ini; kotak ditandai "Belum disimpan" selama isinya
/// berbeda, dan Back peramban bertanya dulu. [simpan] mengembalikan null bila berhasil, selain itu pesan galat yang ditampilkan di
/// bawah kotak.
///
/// Bila [awal] berubah selagi kotaknya diedit (admin lain menyimpan catatan yang sama), isi barunya ditampilkan dan admin memilih
/// tulisan mana yang dipakai; sampai saat itu tidak ada yang bisa disimpan (A-212).
class EditorCatatan extends ConsumerStatefulWidget {
  const EditorCatatan({
    super.key,
    required this.judul,
    required this.keterangan,
    required this.awal,
    required this.maks,
    required this.simpan,
    this.aktif = true,
    this.labelSimpan = 'Simpan catatan',
    this.pengendali,
  });

  final String judul;
  final String keterangan;
  final String awal;
  final int maks;
  final Future<String?> Function(String teks) simpan;
  final bool aktif;
  final String labelSimpan;
  final PengendaliCatatan? pengendali;

  @override
  ConsumerState<EditorCatatan> createState() => _EditorCatatanState();
}

class _EditorCatatanState extends ConsumerState<EditorCatatan> with LaporIsianDialog {
  late final TextEditingController _teks = TextEditingController(text: widget.awal)..addListener(_berubah);
  late String _dasar = widget.awal;

  /// Isi terbaru dari admin lain yang belum dijawab; null bila tidak ada.
  String? _punyaLain;
  bool _sibuk = false;
  String? _galat;

  bool get _kotor => _teks.text != _dasar;

  /// Catatan admin lain di bawah ketikan sendiri.
  String get _gabungan => [_teks.text.trimRight(), _punyaLain ?? ''].where((t) => t.isNotEmpty).join('\n');

  @override
  void initState() {
    super.initState();
    widget.pengendali?._pasang(this);
  }

  void _berubah() {
    setState(() {});
    widget.pengendali?._atur(this, _kotor);
    laporIsian(_kotor);
  }

  @override
  void didUpdateWidget(EditorCatatan lama) {
    super.didUpdateWidget(lama);
    if (lama.awal != widget.awal) _ikutiTersimpan(widget.awal);
    laporIsian(_kotor);
  }

  /// Isi tersimpan berganti menjadi [baru]: tulisan sendiri yang kembali dari server, atau perubahan admin lain.
  void _ikutiTersimpan(String baru) {
    if (!_kotor || _teks.text.trim() == baru) {
      // Kotaknya belum diedit, atau isinya memang sudah sama.
      final ikut = !_kotor;
      _dasar = baru;
      _punyaLain = null;
      if (ikut) _teks.text = baru;
    } else {
      // Kembali ke isi yang dilihat admin saat mulai mengetik berarti tidak ada lagi yang perlu dipilih.
      _punyaLain = baru == _dasar ? null : baru;
    }
    // Panelnya sedang dibangun, jadi baru dikabari sesudah frame ini.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.pengendali?._atur(this, _kotor);
    });
  }

  /// Jawaban admin atas [_punyaLain]: [isi] menjadi isi kotak, dan catatan admin lain itu dianggap sudah dibaca.
  void _pakai(String isi) {
    _dasar = _punyaLain!;
    _punyaLain = null;
    _teks.value = TextEditingValue(text: isi, selection: TextSelection.collapsed(offset: isi.length));
    _berubah();
  }

  @override
  void dispose() {
    widget.pengendali?._lepas(this);
    _teks.dispose();
    super.dispose();
  }

  Future<bool> _simpan() async {
    final teks = _teks.text.trim();
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    final galat = await widget.simpan(teks);
    if (!mounted) return galat == null;
    setState(() {
      _sibuk = false;
      _galat = galat;
      // Admin lain bisa menyimpan sesaat sesudahnya: kotaknya sudah mengikuti isi itu, jadi tidak dikembalikan ke tulisan ini.
      if (galat == null && _punyaLain == null && _teks.text.trim() == teks) {
        _dasar = teks;
        _teks.text = teks;
      }
    });
    widget.pengendali?._atur(this, _kotor);
    laporIsian(_kotor);
    return galat == null;
  }

  Widget _spandukBentrok(String lain) {
    const maksTampil = 200;
    final tampil = lain.characters.length > maksTampil ? '${lain.characters.take(maksTampil)}…' : lain;
    final gabungan = _gabungan;
    Widget tombol(String label, String isi, {bool aktif = true}) => OutlinedButton(
      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
      onPressed: aktif && !_sibuk ? () => _pakai(isi) : null,
      child: Text(label),
    );
    return Spanduk(
      nada: Nada.peringatan,
      umumkan: true,
      pesan: lain.isEmpty ? 'Catatan ini baru dikosongkan admin lain.' : 'Catatan ini baru diubah admin lain: "$tampil"',
      aksi: Wrap(
        spacing: Jarak.s2,
        runSpacing: Jarak.s2,
        children: [
          tombol('Pakai yang terbaru', lain),
          tombol('Tetap pakai isianku', _teks.text),
          tombol('Gabungkan', gabungan, aktif: lain.isNotEmpty && gabungan.length <= widget.maks),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.judul, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(widget.keterangan, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: Jarak.s2),
        if (_punyaLain case final lain?) ...[_spandukBentrok(lain), const SizedBox(height: Jarak.s3)],
        TextField(
          controller: _teks,
          enabled: widget.aktif && !_sibuk,
          maxLength: widget.maks,
          maxLines: 3,
          minLines: 2,
          decoration: InputDecoration(labelText: widget.judul, errorText: _galat),
        ),
        const SizedBox(height: Jarak.s1),
        Wrap(
          spacing: Jarak.s3,
          runSpacing: Jarak.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              onPressed: widget.aktif && !_sibuk && _kotor && _punyaLain == null ? _simpan : null,
              child: _sibuk
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget.labelSimpan),
            ),
            if (_kotor && !_sibuk)
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.edit_note, size: 20, color: Warna.raguTeks),
                  SizedBox(width: Jarak.s1),
                  Flexible(child: Text('Belum disimpan', style: TextStyle(color: Warna.raguTeks, fontWeight: FontWeight.w600))),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
