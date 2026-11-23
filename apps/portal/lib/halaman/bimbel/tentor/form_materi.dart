import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_materi.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/bimbel/validasi.dart' show hitungKarakterTeks;
import '../../../util/waktu.dart' show formatAngka;
import '../../../widget/konten.dart';
import 'providers_tentor.dart';

/// Bentuk isian materi.
enum ModeMateri {
  tautan('Tambah tautan', Icons.link),
  catatan('Tambah catatan', Icons.notes),
  berkas('Unggah berkas', Icons.upload_file_outlined);

  const ModeMateri(this.judul, this.ikon);

  final String judul;
  final IconData ikon;

  static ModeMateri dari(JenisMateri j) => switch (j) {
    JenisMateri.tautan => tautan,
    JenisMateri.catatan => catatan,
    JenisMateri.berkas => berkas,
  };
}

/// Ukuran berkas yang mudah dibaca: "850 KB", "1,2 MB".
String formatUkuranBerkas(int byte) {
  if (byte < 1024) return '$byte B';
  if (byte < 1024 * 1024) return '${formatAngka(byte / 1024)} KB';
  return '${formatAngka(byte / (1024 * 1024), desimal: 1)} MB';
}

/// Buka isian materi sebagai dialog. Mengembalikan true bila tersimpan. [ubah] mengisi ulang materi milik sendiri.
Future<bool> tampilkanFormMateri(
  BuildContext context, {
  required String programId,
  required String pertemuanId,
  required String uid,
  required ModeMateri mode,
  Materi? ubah,
}) async {
  final hasil = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => FormMateri(programId: programId, pertemuanId: pertemuanId, uid: uid, mode: mode, ubah: ubah),
  );
  return hasil ?? false;
}

/// Isian tambah atau ubah satu materi: tautan, catatan Markdown, atau berkas (dengan kemajuan dan tombol batal).
class FormMateri extends ConsumerStatefulWidget {
  const FormMateri({super.key, required this.programId, required this.pertemuanId, required this.uid, required this.mode, this.ubah});

  final String programId;
  final String pertemuanId;
  final String uid;
  final ModeMateri mode;

  /// Materi yang diubah; null untuk materi baru.
  final Materi? ubah;

  @override
  ConsumerState<FormMateri> createState() => _FormMateriState();
}

class _FormMateriState extends ConsumerState<FormMateri> {
  late final TextEditingController _judul;
  late final TextEditingController _isi;
  BerkasPilihan? _berkas;
  bool _sibuk = false;
  bool _dicoba = false;
  bool _pratinjau = false;
  double? _kemajuan;
  String? _galat;
  TokenBatal? _token;

  KunciPertemuan get _kunci => (programId: widget.programId, pertemuanId: widget.pertemuanId);
  bool get _mengubah => widget.ubah != null;

  @override
  void initState() {
    super.initState();
    final m = widget.ubah;
    _judul = TextEditingController(text: m?.judul ?? '');
    _isi = TextEditingController(
      text: switch (widget.mode) {
        ModeMateri.tautan => m?.url ?? '',
        ModeMateri.catatan => m?.teks ?? '',
        ModeMateri.berkas => '',
      },
    );
  }

  @override
  void dispose() {
    _judul.dispose();
    _isi.dispose();
    super.dispose();
  }

  String? get _salahJudul => pesanJudulMateri(_judul.text);

  String? get _salahIsi => switch (widget.mode) {
    ModeMateri.tautan => pesanTautanMateri(_isi.text),
    ModeMateri.catatan => pesanCatatanMateri(_isi.text),
    ModeMateri.berkas => _mengubah ? null : pesanBerkasMateri(_berkas),
  };

  Future<void> _pilih() async {
    setState(() => _galat = null);
    try {
      final b = await ref.read(pemilihBerkasProvider)();
      if (b == null || !mounted) return;
      setState(() {
        _berkas = b;
        if (_judul.text.trim().isEmpty) {
          final i = b.nama.lastIndexOf('.');
          final dasar = i > 0 ? b.nama.substring(0, i) : b.nama;
          _judul.text = dasar.length > Kontrak.batasMateriJudulMaks ? dasar.substring(0, Kontrak.batasMateriJudulMaks) : dasar;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _galat = 'Berkas tidak bisa dibaca. Coba pilih ulang.');
    }
  }

  Future<void> _simpan() async {
    setState(() => _dicoba = true);
    final salah = _salahJudul ?? _salahIsi;
    if (salah != null) {
      setState(() => _galat = salah);
      return;
    }
    final tulis = ref.read(tulisMateriProvider);
    final terpakai = [for (final m in ref.read(materiTentorProvider(_kunci)).value ?? const <Materi>[]) ?m.nomor];
    final token = TokenBatal();
    setState(() {
      _sibuk = true;
      _galat = null;
      _kemajuan = null;
      _token = token;
    });
    try {
      final lama = widget.ubah;
      if (lama != null) {
        await tulis.ubah(widget.programId, lama, judul: _judul.text, url: _isi.text, teks: _isi.text);
      } else {
        switch (widget.mode) {
          case ModeMateri.tautan:
            await tulis.tambahTautan(
              programId: widget.programId,
              pertemuanId: widget.pertemuanId,
              uid: widget.uid,
              terpakai: terpakai,
              judul: _judul.text,
              url: _isi.text,
            );
          case ModeMateri.catatan:
            await tulis.tambahCatatan(
              programId: widget.programId,
              pertemuanId: widget.pertemuanId,
              uid: widget.uid,
              terpakai: terpakai,
              judul: _judul.text,
              teks: _isi.text,
            );
          case ModeMateri.berkas:
            await tulis.tambahBerkas(
              programId: widget.programId,
              pertemuanId: widget.pertemuanId,
              uid: widget.uid,
              terpakai: terpakai,
              judul: _judul.text,
              namaBerkas: _berkas!.nama,
              data: _berkas!.data!,
              kemajuan: (p) {
                if (mounted) setState(() => _kemajuan = p);
              },
              batal: token,
            );
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      final g = GalatBimbel.dari(e);
      setState(() {
        _sibuk = false;
        _kemajuan = null;
        _token = null;
        _galat = g.kode == 'canceled' ? 'Unggahan dibatalkan. Kamu bisa mencobanya lagi.' : g.pesan;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final judulDialog = _mengubah ? 'Ubah ${widget.ubah!.jenis.label.toLowerCase()}' : widget.mode.judul;
    final host = widget.mode == ModeMateri.tautan ? hostDari(_isi.text.trim()) : null;
    final tampilSalah = _dicoba;
    final rapat = widget.mode == ModeMateri.catatan && _isi.text.isNotEmpty && !bukanTautanRapat(_isi.text);
    return PopScope(
      canPop: !_sibuk,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(16),
        title: Text(judulDialog),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _judul,
                enabled: !_sibuk,
                maxLength: Kontrak.batasMateriJudulMaks,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: 'Judul materi', errorText: tampilSalah ? _salahJudul : null),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              if (widget.mode == ModeMateri.tautan) ...[
                TextField(
                  controller: _isi,
                  enabled: !_sibuk,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'Tautan (https://...)',
                    errorText: tampilSalah ? _salahIsi : null,
                    helperText: host == null ? null : 'Tujuan tautan: $host',
                    helperMaxLines: 3,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                _Peringatan(ikon: Icons.open_in_new, pesan: 'Tautan membuka situs luar. Pastikan tujuannya aman dan memang berisi materi untuk peserta.'),
              ],
              if (widget.mode == ModeMateri.catatan) ...[
                TextField(
                  controller: _isi,
                  enabled: !_sibuk,
                  minLines: 5,
                  maxLines: 10,
                  decoration: InputDecoration(
                    labelText: 'Catatan (Markdown)',
                    alignLabelWithHint: true,
                    errorText: tampilSalah ? _salahIsi : null,
                    helperText: '${hitungKarakterTeks(_isi.text)}/${Kontrak.batasMateriTeksMaks} karakter',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (rapat) ...[
                  const SizedBox(height: 8),
                  _Peringatan(ikon: Icons.warning_amber_rounded, pesan: 'Catatan tidak boleh memuat tautan rapat (Meet atau Zoom). Tautan rapat dibagikan fasilitator.', galat: true),
                ],
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: _sibuk ? null : () => setState(() => _pratinjau = !_pratinjau),
                    icon: Icon(_pratinjau ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    label: Text(_pratinjau ? 'Tutup pratinjau' : 'Pratinjau'),
                  ),
                ),
                if (_pratinjau)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Warna.tintaMuda)),
                    child: _isi.text.trim().isEmpty ? const Text('(kosong)') : Konten(_isi.text),
                  ),
              ],
              if (widget.mode == ModeMateri.berkas && !_mengubah) ...[
                OutlinedButton.icon(
                  onPressed: _sibuk ? null : _pilih,
                  icon: const Icon(Icons.attach_file),
                  label: Text(_berkas == null ? 'Pilih berkas' : 'Ganti berkas'),
                ),
                const SizedBox(height: 8),
                if (_berkas != null)
                  Text('${_berkas!.nama} (${formatUkuranBerkas(_berkas!.ukuran)})', style: tema.bodyMedium)
                else
                  Text('PDF, gambar (JPG, PNG, WEBP), TXT, Word, PowerPoint, atau Excel. Maksimal 20 MB.', style: tema.bodySmall),
                if (tampilSalah && _salahIsi != null && _berkas != null) Text(_salahIsi!, style: tema.bodySmall?.copyWith(color: Warna.salah)),
                if (_sibuk) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    label: 'Kemajuan unggahan',
                    value: _kemajuan == null ? null : '${(_kemajuan! * 100).round()} persen',
                    child: LinearProgressIndicator(value: _kemajuan),
                  ),
                  const SizedBox(height: 4),
                  Text(_kemajuan == null ? 'Mengunggah...' : 'Mengunggah ${(_kemajuan! * 100).round()}%', style: tema.bodySmall),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(onPressed: () => _token?.batalkan(), icon: const Icon(Icons.cancel_outlined), label: const Text('Batalkan unggahan')),
                  ),
                ],
              ],
              if (_mengubah && widget.mode == ModeMateri.berkas) Text('Berkas tidak bisa diganti. Hapus materi ini lalu unggah berkas baru bila perlu.', style: tema.bodySmall),
              if (_galat != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: _Peringatan(ikon: Icons.error_outline, pesan: _galat!, galat: true),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: _sibuk ? null : () => Navigator.pop(context, false), child: const Text('Batal')),
          FilledButton(onPressed: _sibuk ? null : _simpan, child: Text(_mengubah ? 'Simpan perubahan' : (widget.mode == ModeMateri.berkas ? 'Unggah' : 'Simpan'))),
        ],
      ),
    );
  }
}

class _Peringatan extends StatelessWidget {
  const _Peringatan({required this.ikon, required this.pesan, this.galat = false});

  final IconData ikon;
  final String pesan;
  final bool galat;

  @override
  Widget build(BuildContext context) {
    final warna = galat ? Warna.salah : Warna.raguTeks;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: warna.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(ikon, size: 20, color: warna)),
          const SizedBox(width: 8),
          Expanded(child: Text(pesan)),
        ],
      ),
    );
  }
}
