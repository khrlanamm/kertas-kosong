import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_kelas.dart' show GeserJadwal;
import '../../../../tema.dart';
import '../../../../util/bimbel/jadwal_grid.dart';
import '../../../../util/waktu.dart';
import '../../../../widget/spanduk.dart';
import 'kerangka_dialog.dart';
import 'model_jadwal.dart';
import 'pemilih_waktu.dart';

/// Tombol yang ditekan admin di editor sel. Semuanya membawa isi kolom saat itu, kecuali [geser].
enum AksiSel {
  /// "Terapkan" atau "Kosongkan": isian menjadi perubahan lokal.
  terapkan,

  /// "Geser dengan alasan": langsung tersimpan lewat dialog geser, bukan perubahan lokal.
  geser,

  /// "Pakai yang terbaru": kolom yang bentrok dengan perubahan orang lain mengikuti server, kolom lain memakai isian.
  pakaiTerbaru,

  /// "Tetap pakai isianku": semua isian dipertahankan di atas perubahan orang lain.
  tetapIsian,
}

/// Hasil editor sel. [mulai] dan [selesai] null keduanya = tanpa jadwal.
class HasilEditorSel {
  const HasilEditorSel(this.aksi, {this.mulai, this.selesai, this.judul = ''});

  final AksiSel aksi;
  final DateTime? mulai;
  final DateTime? selesai;
  final String judul;
}

/// Buka editor satu sel jadwal. Null bila dibatalkan.
Future<HasilEditorSel?> tampilkanEditorSel(
  BuildContext context, {
  required String judulDialog,
  required FaseJadwal fase,
  required String rentangFase,
  required KeadaanSel sel,
  bool bolehGeser = false,
  List<GeserJadwal> riwayat = const [],
}) => showDialog<HasilEditorSel>(
  context: context,
  builder: (_) => _EditorSel(judulDialog: judulDialog, fase: fase, rentangFase: rentangFase, sel: sel, bolehGeser: bolehGeser, riwayat: riwayat),
);

class _EditorSel extends ConsumerStatefulWidget {
  const _EditorSel({
    required this.judulDialog,
    required this.fase,
    required this.rentangFase,
    required this.sel,
    required this.bolehGeser,
    required this.riwayat,
  });

  final String judulDialog;
  final FaseJadwal fase;
  final String rentangFase;
  final KeadaanSel sel;

  /// Tampilkan "Geser dengan alasan": sel sudah berjadwal di server dan belum diubah di layar.
  final bool bolehGeser;

  /// Riwayat geser pertemuan ini, urut dari yang tertua.
  final List<GeserJadwal> riwayat;

  @override
  ConsumerState<_EditorSel> createState() => _EditorSelState();
}

class _EditorSelState extends ConsumerState<_EditorSel> {
  late final TextEditingController _judul = TextEditingController(text: widget.sel.judul);
  DateTime? _tanggal;
  TimeOfDay? _jamMulai;
  TimeOfDay? _jamSelesai;

  /// Jam selesai jatuh pada 00:00 hari berikutnya (batas akhir hari terakhir fase yang masih sah).
  bool _hariBerikut = false;

  /// Jam selesai sudah dipilih sendiri, jadi tidak lagi mengikuti jam mulai.
  bool _selesaiDipilih = false;

  @override
  void initState() {
    super.initState();
    final m = widget.sel.mulai;
    final s = widget.sel.selesai;
    if (m != null && s != null) {
      final wm = keWib(m);
      final ws = keWib(s);
      _tanggal = DateTime.utc(wm.year, wm.month, wm.day);
      _jamMulai = TimeOfDay(hour: wm.hour, minute: wm.minute);
      _jamSelesai = TimeOfDay(hour: ws.hour, minute: ws.minute);
      _hariBerikut = DateTime.utc(ws.year, ws.month, ws.day).isAfter(_tanggal!);
    }
  }

  @override
  void dispose() {
    _judul.dispose();
    super.dispose();
  }

  bool get _kosongSemua => _tanggal == null && _jamMulai == null && _jamSelesai == null;
  bool get _lengkap => _tanggal != null && _jamMulai != null && _jamSelesai != null;

  DateTime? get _mulaiDt => _lengkap ? dariWib(_tanggal!, _jamMulai!) : null;

  DateTime? get _selesaiDt {
    if (!_lengkap) return null;
    final t = _hariBerikut ? DateTime.utc(_tanggal!.year, _tanggal!.month, _tanggal!.day + 1) : _tanggal!;
    return dariWib(t, _jamSelesai!);
  }

  String? get _galat {
    final m = _mulaiDt;
    final s = _selesaiDt;
    if (m == null || s == null) return null;
    return periksaWaktu(widget.fase, m, s);
  }

  String _teksJam(TimeOfDay j) => '${j.hour.toString().padLeft(2, '0')}.${j.minute.toString().padLeft(2, '0')}';

  Future<void> _pilihTanggal() async {
    final f = widget.fase;
    final pilih = ref.read(pemilihWaktuProvider).pilihTanggal;
    final t = await pilih(
      context,
      pertama: tanggalDariTeks(f.mulai),
      terakhir: tanggalDariTeks(f.selesai),
      awal: _tanggal ?? tanggalDariTeks(f.mulai),
      bantuan: 'Pilih tanggal',
    );
    if (t != null && mounted) setState(() => _tanggal = t);
  }

  Future<void> _pilihMulai() async {
    final j = await ref.read(pemilihWaktuProvider).pilihJam(
      context,
      awal: _jamMulai ?? const TimeOfDay(hour: 8, minute: 0),
      bantuan: 'Jam mulai (WIB)',
    );
    if (j != null && mounted) {
      setState(() {
        _jamMulai = j;
        final (mulai, selesai) = (widget.sel.mulai, widget.sel.selesai);
        // Memindahkan pertemuan: lamanya tetap, jadi jam selesai ikut bergeser.
        final ikut = _selesaiDipilih || mulai == null || selesai == null ? null : selesaiMengikuti(mulai: j, lama: selesai.difference(mulai));
        if (ikut != null) {
          _jamSelesai = ikut.jam;
          _hariBerikut = ikut.hariBerikut;
        } else if (_jamSelesai?.hour == 0 && _jamSelesai?.minute == 0) {
          _hariBerikut = _tengahMalam(_jamSelesai);
        }
      });
    }
  }

  /// 00.00 sesudah jam mulai berarti tengah malam di akhir hari itu, dalam urutan memilih apa pun.
  bool _tengahMalam(TimeOfDay? selesai) => selesai?.hour == 0 && selesai?.minute == 0 && _jamMulai != null && (_jamMulai!.hour != 0 || _jamMulai!.minute != 0);

  Future<void> _pilihSelesai() async {
    final j = await ref.read(pemilihWaktuProvider).pilihJam(
      context,
      awal: _jamSelesai ?? _jamMulai ?? const TimeOfDay(hour: 10, minute: 0),
      bantuan: 'Jam selesai (WIB)',
    );
    if (j == null || !mounted) return;
    setState(() {
      _jamSelesai = j;
      _selesaiDipilih = true;
      // 00.00 berarti tengah malam di akhir hari itu; jam lain di hari yang sama.
      _hariBerikut = _tengahMalam(j);
    });
  }

  Widget _tombolBentrok(String label, AksiSel aksi, {required bool aktif}) => OutlinedButton(
    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
    onPressed: aktif ? () => _kirim(aksi) : null,
    child: Text(label),
  );

  void _kosongkan() => Navigator.pop(context, HasilEditorSel(AksiSel.terapkan, judul: _judul.text.trim()));

  void _kirim(AksiSel aksi) => Navigator.pop(context, HasilEditorSel(aksi, mulai: _mulaiDt, selesai: _selesaiDt, judul: _judul.text.trim()));

  @override
  Widget build(BuildContext context) {
    final galat = _galat;
    final m = _mulaiDt;
    final s = _selesaiDt;
    final durasi = (m != null && s != null && s.isAfter(m)) ? formatDurasi(s.difference(m).inSeconds) : null;
    final bolehSimpan = _kosongSemua || (_lengkap && galat == null);
    final sebagian = !_kosongSemua && !_lengkap;
    // Jam yang salah hanya boleh ikut bila memang tidak diubah di sini.
    final jamBolehIkut = bolehSimpan || (_lengkap && samaWaktu(m, widget.sel.mulai) && samaWaktu(s, widget.sel.selesai));
    return KerangkaDialog(
      judul: widget.judulDialog,
      subjudul: '${widget.fase.nama}: ${widget.rentangFase}',
      isi: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.sel.bentrok.isNotEmpty) ...[
            Spanduk(
              nada: Nada.peringatan,
              pesan: widget.sel.bentrok.join('\n'),
              aksi: Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s2,
                children: [
                  _tombolBentrok('Pakai yang terbaru', AksiSel.pakaiTerbaru, aktif: jamBolehIkut || widget.sel.waktuBentrok),
                  _tombolBentrok('Tetap pakai isianku', AksiSel.tetapIsian, aktif: jamBolehIkut),
                ],
              ),
            ),
            const SizedBox(height: Jarak.s4),
          ],
          TombolIsian(
            label: 'Tanggal',
            nilai: _tanggal == null ? null : teksTanggalKalender(_tanggal!),
            ikon: Icons.event_outlined,
            padaTekan: _pilihTanggal,
          ),
          const SizedBox(height: Jarak.s3),
          TombolIsian(
            label: 'Jam mulai (WIB)',
            nilai: _jamMulai == null ? null : _teksJam(_jamMulai!),
            ikon: Icons.schedule,
            padaTekan: _pilihMulai,
          ),
          const SizedBox(height: Jarak.s3),
          TombolIsian(
            label: 'Jam selesai (WIB)',
            nilai: _jamSelesai == null ? null : '${_teksJam(_jamSelesai!)}${_hariBerikut ? ' (tengah malam)' : ''}',
            ikon: Icons.schedule,
            padaTekan: _pilihSelesai,
          ),
          const SizedBox(height: Jarak.s3),
          if (durasi != null) Text('Durasi: $durasi', key: const Key('durasi-sel')),
          if (galat != null)
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, size: 20, color: Warna.salah),
                  const SizedBox(width: Jarak.s2),
                  Expanded(
                    child: Text(galat, key: const Key('galat-sel'), style: const TextStyle(color: Warna.salah)),
                  ),
                ],
              ),
            ),
          if (sebagian)
            const Padding(
              padding: EdgeInsets.only(top: Jarak.s2),
              child: Text('Lengkapi tanggal, jam mulai, dan jam selesai, atau tekan "Kosongkan".'),
            ),
          const SizedBox(height: Jarak.s4),
          TextField(
            controller: _judul,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Judul pertemuan (opsional)'),
          ),
          if (widget.bolehGeser) ...[
            const Divider(height: Jarak.s6),
            Text(
              'Kalau peserta sudah melihat jadwal ini, pakai "Geser dengan alasan": jadwal baru langsung tersimpan, dan peserta '
              'serta pengajar mendapat kabar beserta alasannya. "Terapkan" lalu "Simpan" tidak memberi tahu siapa pun, kecuali '
              'pertemuan ini sudah pernah digeser.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: Jarak.s2),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const Key('geser-dengan-alasan'),
                onPressed: () => Navigator.pop(context, const HasilEditorSel(AksiSel.geser)),
                icon: const Icon(Icons.edit_calendar_outlined),
                label: const Text('Geser dengan alasan'),
              ),
            ),
          ],
          if (widget.riwayat.isNotEmpty) _RiwayatGeser(widget.riwayat),
        ],
      ),
      aksi: [
        if (!_kosongSemua || widget.sel.terjadwal) TextButton(onPressed: _kosongkan, child: const Text('Kosongkan')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(onPressed: bolehSimpan ? () => _kirim(AksiSel.terapkan) : null, child: const Text('Terapkan')),
      ],
    );
  }
}

/// Riwayat geser satu pertemuan, terbaru di atas. Tertutup sampai dibuka.
class _RiwayatGeser extends StatelessWidget {
  const _RiwayatGeser(this.riwayat);

  final List<GeserJadwal> riwayat;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return ExpansionTile(
      key: const Key('riwayat-geser'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text('Riwayat geser (${riwayat.length})', style: tema.titleSmall),
      children: [
        for (final g in riwayat.reversed)
          Padding(
            padding: const EdgeInsets.only(bottom: Jarak.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text([if (g.pada != null) formatTanggalSingkat(g.pada!), g.olehAdmin ? 'Admin' : 'Fasilitator'].join(' · '), style: tema.labelLarge),
                if (g case GeserJadwal(:final mulaiLama?, :final selesaiLama?, :final mulaiBaru?, :final selesaiBaru?))
                  Text('${formatRentangSingkat(mulaiLama, selesaiLama)} menjadi ${formatRentangSingkat(mulaiBaru, selesaiBaru)}', style: tema.bodySmall),
                Text('Alasan: ${g.alasan}', style: tema.bodySmall),
              ],
            ),
          ),
      ],
    );
  }
}
