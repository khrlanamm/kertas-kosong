import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_sertifikat.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/sertifikat.dart';
import '../../../../util/bimbel/tautan.dart' show tautanHttps;
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart' show IsiDialogBergulir;
import '../widget_program.dart' show TombolTanggal, pilihTanggalWib;

/// Hasil [bukaDialogIsiSertifikat]: isian baru, tanggal terbit (null bila tidak ditanyakan), dan tautan berkas (kosong =
/// hapus tautan; null bila tidak ditanyakan).
typedef HasilIsiSertifikat = ({IsiSertifikat isi, String? terbit, String? url});

/// Dialog ubah satu isian sertifikat: nomor, nama, peran, dan keterangan; untuk sertifikat yang sudah disiapkan juga
/// tanggal terbit ([terbit]) dan tautan berkas ([url]). Null bila dibatalkan.
///
/// [nomorDipakai]: [kunciNomorSertifikat] semua nomor lain di program ini; nomor itu ditandai di kolomnya dan tidak bisa disimpan.
/// [galat]: pesan penolakan server untuk isian ini, saat dialognya dibuka lagi.
Future<HasilIsiSertifikat?> bukaDialogIsiSertifikat(
  BuildContext context, {
  required IsiSertifikat awal,
  required String judul,
  String? terbit,
  String? url,
  bool denganTautan = false,
  Set<String> nomorDipakai = const {},
  String? galat,
}) => showDialog<HasilIsiSertifikat>(
  context: context,
  barrierDismissible: false,
  builder: (context) => _DialogIsiSertifikat(
    awal: awal,
    judul: judul,
    terbit: terbit,
    url: url,
    denganTautan: denganTautan,
    nomorDipakai: nomorDipakai,
    galat: galat,
  ),
);

class _DialogIsiSertifikat extends StatefulWidget {
  const _DialogIsiSertifikat({
    required this.awal,
    required this.judul,
    required this.terbit,
    required this.url,
    required this.denganTautan,
    required this.nomorDipakai,
    required this.galat,
  });

  final IsiSertifikat awal;
  final String judul;
  final String? terbit;
  final String? url;
  final bool denganTautan;
  final Set<String> nomorDipakai;
  final String? galat;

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
  late String? _galat = widget.galat;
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

  bool get _nomorDipakai => widget.nomorDipakai.contains(kunciNomorSertifikat(_nomor.text));

  void _simpan() {
    setState(() {
      _dicoba = true;
      _galat = null;
    });
    if (galatIsiSertifikat(_isi) != null || _nomorDipakai || _galatUrl != null) return;
    Navigator.of(context).pop((isi: _isi, terbit: _terbit, url: widget.denganTautan ? _url.text.trim() : null));
  }

  @override
  Widget build(BuildContext context) {
    final isi = _isi;
    String? galat(bool salah, String pesan) => _dicoba && salah ? pesan : null;
    return AlertDialog(
      title: Text(widget.judul),
      content: IsiDialogBergulir(
        lebar: 460,
        galat: _galat,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nomor,
              maxLength: Kontrak.batasSertifikatNomorMaks,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Nomor',
                errorText: _nomorDipakai ? pesanNomorDipakai : galat(!nomorSertifikatSah(isi.nomor), pesanNomorSertifikat),
                errorMaxLines: 3,
              ),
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

/// Dialog alasan pencabutan (5..200 karakter). Null bila dibatalkan. [awal] dan [galat]: alasan yang tadi ditolak server beserta
/// pesannya.
Future<String?> bukaDialogCabutSertifikat(BuildContext context, SertifikatAdmin s, {String? sekolah, String awal = '', String? galat}) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (context) => _DialogCabut(sertifikat: s, sekolah: sekolah, awal: awal, galat: galat),
);

class _DialogCabut extends StatefulWidget {
  const _DialogCabut({required this.sertifikat, required this.sekolah, required this.awal, required this.galat});

  final SertifikatAdmin sertifikat;
  final String? sekolah;
  final String awal;
  final String? galat;

  @override
  State<_DialogCabut> createState() => _DialogCabutState();
}

class _DialogCabutState extends State<_DialogCabut> {
  late final TextEditingController _alasan = TextEditingController(text: widget.awal);
  late String? _galat = widget.galat;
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
      title: const Text('Cabut sertifikat?'),
      content: IsiDialogBergulir(
        lebar: 460,
        galat: _galat,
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
            setState(() {
              _dicoba = true;
              _galat = null;
            });
            if (_sah) Navigator.of(context).pop(_teks);
          },
          child: const Text('Cabut sertifikat'),
        ),
      ],
    );
  }
}

/// Hasil [bukaDialogTempelTautan]: uraian tempelannya dan seluruh teksnya.
typedef HasilDialogTempel = ({HasilTempelTautan urai, String teks});

/// Catatan di puncak dialog Tempel tautan sesudah sebagian tautan tersimpan.
typedef CatatanTempel = ({String pesan, Nada nada});

/// Dialog **Tempel tautan**: tempelan `nomor-atau-kode,url` per baris, pratinjau cocok dan tidak cocok, lalu kembalikan
/// pasangan yang cocok beserta sisanya. Null bila dibatalkan. [awal]: teks yang belum tersimpan dari percobaan sebelumnya;
/// [catatan]: hasil kiriman sebelumnya, dan teksnya tinggal baris yang belum masuk; [tertahan]: baris kembar yang pasangannya sudah
/// tersimpan ([uraiTempelTautan]); [galat]: pesan penolakan server.
Future<HasilDialogTempel?> bukaDialogTempelTautan(
  BuildContext context,
  List<SertifikatAdmin> daftar, {
  String awal = '',
  CatatanTempel? catatan,
  Set<PasanganTautan> tertahan = const {},
  String? galat,
}) => showDialog<HasilDialogTempel>(
  context: context,
  barrierDismissible: false,
  builder: (context) => _DialogTempel(daftar: daftar, awal: awal, catatan: catatan, tertahan: tertahan, galat: galat),
);

class _DialogTempel extends StatefulWidget {
  const _DialogTempel({required this.daftar, required this.awal, required this.catatan, required this.tertahan, required this.galat});

  final List<SertifikatAdmin> daftar;
  final String awal;
  final CatatanTempel? catatan;
  final Set<PasanganTautan> tertahan;
  final String? galat;

  @override
  State<_DialogTempel> createState() => _DialogTempelState();
}

class _DialogTempelState extends State<_DialogTempel> {
  late final TextEditingController _teks = TextEditingController(text: widget.awal);
  late HasilTempelTautan _hasil = _uraian();

  @override
  void dispose() {
    _teks.dispose();
    super.dispose();
  }

  HasilTempelTautan _uraian() => uraiTempelTautan(_teks.text, widget.daftar, barisJudul: widget.catatan == null, tertahan: widget.tertahan);

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final h = _hasil;
    return AlertDialog(
      title: const Text('Tempel tautan berkas'),
      content: IsiDialogBergulir(
        lebar: 560,
        galat: widget.galat,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.catatan case final c?) ...[
              Spanduk(nada: c.nada, pesan: c.pesan, umumkan: true),
              const SizedBox(height: Jarak.s3),
            ],
            const Text(
              'Satu baris satu sertifikat: nomor atau kode, koma, lalu tautan berkasnya. Dua kolom yang disalin dari Google Sheets '
              'juga bisa langsung ditempel. Tautan yang sudah ada diganti.',
            ),
            const SizedBox(height: Jarak.s3),
            TextField(
              controller: _teks,
              minLines: 5,
              maxLines: 12,
              onChanged: (_) => setState(() => _hasil = _uraian()),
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
        // Yang sudah tersimpan tidak ikut batal.
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(widget.catatan == null ? 'Batal' : 'Tutup')),
        FilledButton(
          onPressed: h.cocok.isEmpty ? null : () => Navigator.of(context).pop((urai: h, teks: _teks.text)),
          child: Text('Simpan ${h.cocok.length} tautan'),
        ),
      ],
    );
  }
}
