import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_sertifikat.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/sertifikat.dart';
import '../../../../util/bimbel/tautan.dart' show tautanHttps;
import '../widget_program.dart' show TombolTanggal, pilihTanggalWib;

/// Hasil [bukaDialogIsiSertifikat]: isian baru, tanggal terbit (null bila tidak ditanyakan), dan tautan berkas (kosong =
/// hapus tautan; null bila tidak ditanyakan).
typedef HasilIsiSertifikat = ({IsiSertifikat isi, String? terbit, String? url});

/// Dialog ubah satu isian sertifikat: nomor, nama, peran, dan keterangan; untuk sertifikat yang sudah disiapkan juga
/// tanggal terbit ([terbit]) dan tautan berkas ([url]). Null bila dibatalkan.
Future<HasilIsiSertifikat?> bukaDialogIsiSertifikat(
  BuildContext context, {
  required IsiSertifikat awal,
  required String judul,
  String? terbit,
  String? url,
  bool denganTautan = false,
}) => showDialog<HasilIsiSertifikat>(
  context: context,
  barrierDismissible: false,
  builder: (context) => _DialogIsiSertifikat(awal: awal, judul: judul, terbit: terbit, url: url, denganTautan: denganTautan),
);

class _DialogIsiSertifikat extends StatefulWidget {
  const _DialogIsiSertifikat({required this.awal, required this.judul, this.terbit, this.url, this.denganTautan = false});

  final IsiSertifikat awal;
  final String judul;
  final String? terbit;
  final String? url;
  final bool denganTautan;

  @override
  State<_DialogIsiSertifikat> createState() => _DialogIsiSertifikatState();
}

class _DialogIsiSertifikatState extends State<_DialogIsiSertifikat> {
  late final TextEditingController _nomor = TextEditingController(text: widget.awal.nomor);
  late final TextEditingController _nama = TextEditingController(text: widget.awal.nama);
  late final TextEditingController _peran = TextEditingController(text: widget.awal.peranLabel);
  late final TextEditingController _keterangan = TextEditingController(text: widget.awal.keterangan);
  late final TextEditingController _url = TextEditingController(text: widget.url ?? '');
  late String? _terbit = widget.terbit;
  bool _dicoba = false;

  @override
  void dispose() {
    for (final c in [_nomor, _nama, _peran, _keterangan, _url]) {
      c.dispose();
    }
    super.dispose();
  }

  IsiSertifikat get _isi => widget.awal.salin(
    nomor: _nomor.text.trim(),
    nama: _nama.text.trim(),
    peranLabel: _peran.text.trim(),
    keterangan: _keterangan.text.trim(),
  );

  String? get _galatUrl {
    final u = _url.text.trim();
    if (!widget.denganTautan || u.isEmpty || tautanHttps(u, maks: Kontrak.batasTautanMaks)) return null;
    return 'Tautan harus diawali https:// tanpa spasi, paling panjang ${Kontrak.batasTautanMaks} karakter.';
  }

  void _simpan() {
    setState(() => _dicoba = true);
    if (galatIsiSertifikat(_isi) != null || _galatUrl != null) return;
    Navigator.of(context).pop((isi: _isi, terbit: _terbit, url: widget.denganTautan ? _url.text.trim() : null));
  }

  @override
  Widget build(BuildContext context) {
    final isi = _isi;
    String? galat(bool salah, String pesan) => _dicoba && salah ? pesan : null;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.judul),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nomor,
              maxLength: Kontrak.batasSertifikatNomorMaks,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: 'Nomor', errorText: galat(!nomorSertifikatSah(isi.nomor), pesanNomorSertifikat), errorMaxLines: 3),
            ),
            const SizedBox(height: Jarak.s2),
            TextField(
              controller: _nama,
              maxLength: Kontrak.batasSertifikatNamaMaks,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: 'Nama di sertifikat', errorText: galat(isi.nama.isEmpty, 'Nama wajib diisi.')),
            ),
            const SizedBox(height: Jarak.s2),
            TextField(
              controller: _peran,
              maxLength: Kontrak.batasSertifikatPeranLabelMaks,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Peran di sertifikat',
                helperText: 'Misalnya Peserta, Tentor Penalaran Umum, atau Fasilitator.',
                errorText: galat(isi.peranLabel.isEmpty, 'Peran wajib diisi.'),
              ),
            ),
            const SizedBox(height: Jarak.s2),
            TextField(
              controller: _keterangan,
              maxLength: Kontrak.batasSertifikatKeteranganMaks,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Keterangan (boleh kosong)', helperText: 'Misalnya "Kehadiran 12 pertemuan".'),
            ),
            if (widget.terbit != null) ...[
              const SizedBox(height: Jarak.s3),
              Align(
                alignment: Alignment.centerLeft,
                child: TombolTanggal(
                  label: 'Tanggal terbit',
                  nilai: _terbit,
                  padaPilih: () async {
                    final t = await pilihTanggalWib(context, awal: _terbit, bantuan: 'Tanggal terbit');
                    if (t != null && mounted) setState(() => _terbit = t);
                  },
                ),
              ),
            ],
            if (widget.denganTautan) ...[
              const SizedBox(height: Jarak.s4),
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Tautan berkas sertifikat',
                  hintText: 'https://drive.google.com/file/d/.../view',
                  helperText: 'Kosongkan untuk menghapus tautan.',
                  errorText: _dicoba ? _galatUrl : null,
                  errorMaxLines: 3,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
        FilledButton(onPressed: _simpan, child: const Text('Simpan')),
      ],
    );
  }
}

/// Dialog alasan pencabutan (5..200 karakter). Null bila dibatalkan.
Future<String?> bukaDialogCabutSertifikat(BuildContext context, SertifikatAdmin s, {String? sekolah}) =>
    showDialog<String>(context: context, builder: (context) => _DialogCabut(sertifikat: s, sekolah: sekolah));

class _DialogCabut extends StatefulWidget {
  const _DialogCabut({required this.sertifikat, this.sekolah});

  final SertifikatAdmin sertifikat;
  final String? sekolah;

  @override
  State<_DialogCabut> createState() => _DialogCabutState();
}

class _DialogCabutState extends State<_DialogCabut> {
  final TextEditingController _alasan = TextEditingController();
  bool _dicoba = false;

  @override
  void dispose() {
    _alasan.dispose();
    super.dispose();
  }

  String get _teks => _alasan.text.trim();

  bool get _sah => _teks.length >= Kontrak.batasSertifikatAlasanMin && _teks.length <= Kontrak.batasSertifikatAlasanMaks;

  @override
  Widget build(BuildContext context) {
    final s = widget.sertifikat;
    return AlertDialog(
      scrollable: true,
      title: const Text('Cabut sertifikat?'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sertifikat ${s.nomor} atas nama ${s.nama}${widget.sekolah == null ? '' : ' (${widget.sekolah})'} akan tampil "Sertifikat dicabut" di halaman verifikasi dan tidak bisa dibuka lagi. '
              'Pencabutan tidak bisa dibatalkan; siapkan sertifikat baru bila perlu.',
            ),
            const SizedBox(height: Jarak.s4),
            TextField(
              controller: _alasan,
              autofocus: true,
              maxLength: Kontrak.batasSertifikatAlasanMaks,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Alasan pencabutan',
                helperText: 'Hanya terlihat oleh pemegang dan panitia, tidak di halaman verifikasi.',
                errorText: _dicoba && !_sah ? 'Tulis alasan ${Kontrak.batasSertifikatAlasanMin} sampai ${Kontrak.batasSertifikatAlasanMaks} karakter.' : null,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Warna.salah, foregroundColor: Colors.white),
          onPressed: () {
            setState(() => _dicoba = true);
            if (_sah) Navigator.of(context).pop(_teks);
          },
          child: const Text('Cabut sertifikat'),
        ),
      ],
    );
  }
}

/// Dialog **Tempel tautan**: tempelan `nomor-atau-kode,url` per baris, pratinjau cocok dan tidak cocok, lalu kembalikan
/// pasangan yang cocok. Null bila dibatalkan.
Future<List<TautanCocok>?> bukaDialogTempelTautan(BuildContext context, List<SertifikatAdmin> daftar) =>
    showDialog<List<TautanCocok>>(context: context, barrierDismissible: false, builder: (context) => _DialogTempel(daftar: daftar));

class _DialogTempel extends StatefulWidget {
  const _DialogTempel({required this.daftar});

  final List<SertifikatAdmin> daftar;

  @override
  State<_DialogTempel> createState() => _DialogTempelState();
}

class _DialogTempelState extends State<_DialogTempel> {
  final TextEditingController _teks = TextEditingController();
  HasilTempelTautan _hasil = (cocok: const [], tidakCocok: const []);

  @override
  void dispose() {
    _teks.dispose();
    super.dispose();
  }

  void _urai() => setState(() => _hasil = uraiTempelTautan(_teks.text, widget.daftar));

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final h = _hasil;
    return AlertDialog(
      scrollable: true,
      title: const Text('Tempel tautan berkas'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Satu baris satu sertifikat: nomor atau kode, koma, lalu tautan berkasnya. Dua kolom yang disalin dari Google Sheets '
              'juga bisa langsung ditempel. Tautan yang sudah ada diganti.',
            ),
            const SizedBox(height: Jarak.s3),
            TextField(
              controller: _teks,
              minLines: 5,
              maxLines: 12,
              onChanged: (_) => _urai(),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: const InputDecoration(
                labelText: 'Daftar tautan',
                hintText: '001/KK/UTBK/2027,https://drive.google.com/file/d/.../view',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: Jarak.s3),
            Text('Cocok: ${h.cocok.length}. Tidak cocok: ${h.tidakCocok.length}.', style: tema.titleSmall),
            for (final c in h.cocok.take(50))
              Padding(
                padding: const EdgeInsets.only(top: Jarak.s1),
                child: Text('Baris ${c.baris}: ${c.sertifikat.nomor} (${c.sertifikat.nama})', style: tema.bodySmall),
              ),
            if (h.cocok.length > 50) Text('dan ${h.cocok.length - 50} lainnya', style: tema.bodySmall),
            for (final t in h.tidakCocok)
              Padding(
                padding: const EdgeInsets.only(top: Jarak.s1),
                child: Text('Baris ${t.baris}: ${t.alasan}', style: tema.bodySmall?.copyWith(color: Warna.salah)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
        FilledButton(
          onPressed: h.cocok.isEmpty ? null : () => Navigator.of(context).pop(h.cocok),
          child: Text('Simpan ${h.cocok.length} tautan'),
        ),
      ],
    );
  }
}
