import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/model_sertifikat.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../data/bimbel/providers_sertifikat.dart';
import '../../../../data/model.dart' show Pengguna;
import '../../../../data/providers.dart' show semuaPenggunaProvider;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/sertifikat.dart';
import '../../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../../widget/kartu_bagian.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart';
import '../widget_program.dart' show TombolTanggal, hariIniWib, pilihTanggalWib;

/// Peran yang bisa dipilih cepat untuk sertifikat tambahan; admin tetap bisa menulis peran lain.
const peranTambahanBawaan = ['Pemateri', 'Narasumber', 'Moderator', 'MC', 'Panitia', 'Juri'];

/// Pesan centang persetujuan yang belum dicentang (sama maksudnya dengan galat server `GALAT_SETUJU_TAMPIL`).
const pesanSetujuTampil = 'Centang persetujuan bahwa orang ini setuju namanya tampil di halaman verifikasi.';

/// Bagian "Sertifikat tambahan" langkah Sertifikat (A-157): sertifikat untuk orang yang tidak mendaftar di program, misalnya
/// pemateri, MC, moderator, atau panitia. Satu orang per simpan (`sertifikatTambahan`), nomor dari templat program yang
/// sama. Hasilnya ikut daftar sertifikat di bawahnya (CSV, QR, tempel tautan, ubah, cabut, hapus).
class PanelSertifikatTambahan extends ConsumerStatefulWidget {
  const PanelSertifikatTambahan({super.key, required this.program, required this.templat, this.aktif = true});

  final ProgramBimbel program;

  /// Templat nomor yang sedang tertulis di pengaturan (boleh belum disimpan).
  final String Function() templat;
  final bool aktif;

  @override
  ConsumerState<PanelSertifikatTambahan> createState() => _PanelSertifikatTambahanState();
}

class _PanelSertifikatTambahanState extends ConsumerState<PanelSertifikatTambahan> {
  bool _sibuk = false;
  String _terbit = hariIniWib();

  String get _pid => widget.program.id;

  /// Nomor semua sertifikat program ini, termasuk yang dicabut, sebagai [kunciNomorSertifikat]. Null bila daftarnya gagal dimuat:
  /// server yang memutuskan.
  Future<Set<String>?> _nomorDipakai() async {
    try {
      final ada = await ref.read(daftarSertifikatProvider(_pid).future);
      return {for (final s in ada.sertifikat) kunciNomorSertifikat(s.nomor)};
    } catch (_) {
      return null;
    }
  }

  /// Buka dialog, simpan, dan ulangi selama admin menekan **Simpan dan tambah lagi** atau server menolak isiannya. Hasil kiriman
  /// sebelumnya ditampilkan di dalam dialog yang terbuka lagi: pesan di bawah layar tertutup dialog itu. Penanda sibuk tampil selama
  /// menunggu server, juga selama daftarnya dimuat ulang sebelum dialog itu terbuka, bukan selama dialog terbuka.
  Future<void> _tambah() async {
    HasilSertifikatTambahan? gagal;
    ({String? galat, String? sukses}) hasil = (galat: null, sukses: null);
    while (mounted) {
      setState(() => _sibuk = true);
      final dipakai = await _nomorDipakai();
      if (!mounted) return;
      setState(() => _sibuk = false);
      final templat = widget.templat();
      final h = await bukaDialogSertifikatTambahan(
        context,
        // Nomor berikutnya dari templat yang belum dipakai; kosong bila templatnya belum sah.
        nomor: dipakai == null || !templatNomorSah(templat) ? '' : nomorBerurutan(templat, 1, dipakai).single,
        nomorDipakai: dipakai ?? const {},
        terbit: _terbit,
        awal: gagal,
        galat: hasil.galat,
        sukses: hasil.sukses,
      );
      if (h == null || !mounted) return;
      hasil = await _kirim(h);
      if (!mounted) return;
      if (hasil.sukses != null && !h.lagi) {
        tampilkanPesan(context, hasil.sukses!);
        return;
      }
      gagal = hasil.sukses == null ? h : null;
    }
  }

  Future<({String? galat, String? sukses})> _kirim(HasilSertifikatTambahan h) async {
    setState(() {
      _terbit = h.terbit;
      _sibuk = true;
    });
    try {
      final r = await ref
          .read(fungsiBimbelProvider)
          .sertifikatTambahan(programId: _pid, terbit: h.terbit, isi: h.isi, uid: h.akun?.uid, setujuTampil: h.setuju);
      return (galat: null, sukses: 'Sertifikat ${r.nomor} untuk ${h.isi.nama} dibuat.');
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      // Panggilan ini tidak mengenali kiriman ulang: mengulang dengan nomor lain membuat sertifikat kedua.
      final mungkin = galat.jawabanHilang ? ' Sertifikat ini mungkin sudah dibuat. Periksa tab Daftar sebelum menyimpan lagi.' : '';
      return (galat: '${galat.pesan}$mungkin', sukses: null);
    } finally {
      if (mounted) {
        ref.invalidate(daftarSertifikatProvider(_pid));
        setState(() => _sibuk = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return KartuBagian(
      judul: 'Sertifikat tambahan',
      ikon: Icons.person_add_alt_1_outlined,
      keterangan: 'Untuk orang yang tidak mendaftar di program ini, misalnya pemateri, narasumber, moderator, MC, atau panitia.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Nomornya mengikuti templat program. Sertifikatnya tidak dikunci survei. Bila orangnya punya akun portal, sambungkan '
            'supaya sertifikat tampil di halaman Sertifikat miliknya; ia tidak ikut terdaftar di program. Bila tidak punya akun, '
            'kirim berkas sertifikatnya langsung.',
            style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
          ),
          const SizedBox(height: Jarak.s3),
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                onPressed: widget.aktif && !_sibuk ? _tambah : null,
                icon: const Icon(Icons.add),
                label: const Text('Tambah sertifikat tambahan'),
              ),
              if (_sibuk) const Padding(padding: EdgeInsets.all(Jarak.s2), child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Dialog isian sertifikat tambahan

/// Hasil [bukaDialogSertifikatTambahan]: isian, tanggal terbit, akun yang disambungkan (null = tanpa akun), persetujuan nama
/// tampil (selalu true bila dialog tidak dibatalkan), dan [lagi] = admin menekan **Simpan dan tambah lagi**.
typedef HasilSertifikatTambahan = ({IsiSertifikat isi, String terbit, Pengguna? akun, bool setuju, bool lagi});

/// Dialog satu sertifikat tambahan. Null bila dibatalkan. [nomor]: nomor berikutnya dari templat, boleh kosong; [nomorDipakai]:
/// [kunciNomorSertifikat] semua nomor di program ini; [awal] dan [galat]: isian yang tadi ditolak server beserta pesannya;
/// [sukses]: sertifikat yang baru dibuat lewat **Simpan dan tambah lagi**.
Future<HasilSertifikatTambahan?> bukaDialogSertifikatTambahan(
  BuildContext context, {
  required String nomor,
  required String terbit,
  Set<String> nomorDipakai = const {},
  HasilSertifikatTambahan? awal,
  String? galat,
  String? sukses,
}) => showDialog<HasilSertifikatTambahan>(
  context: context,
  barrierDismissible: false,
  builder: (context) => _DialogSertifikatTambahan(nomor: nomor, terbit: terbit, nomorDipakai: nomorDipakai, awal: awal, galat: galat, sukses: sukses),
);

class _DialogSertifikatTambahan extends ConsumerStatefulWidget {
  const _DialogSertifikatTambahan({
    required this.nomor,
    required this.terbit,
    required this.nomorDipakai,
    required this.awal,
    required this.galat,
    required this.sukses,
  });

  final String nomor;
  final String terbit;
  final Set<String> nomorDipakai;
  final String? galat;
  final String? sukses;

  /// Isian sebelumnya yang belum tersimpan.
  final HasilSertifikatTambahan? awal;

  @override
  ConsumerState<_DialogSertifikatTambahan> createState() => _DialogSertifikatTambahanState();
}

class _DialogSertifikatTambahanState extends ConsumerState<_DialogSertifikatTambahan> with LaporIsianDialog {
  late final TextEditingController _nomor = TextEditingController(text: widget.awal?.isi.nomor ?? widget.nomor);
  late final TextEditingController _nama = TextEditingController(text: widget.awal?.isi.nama);
  late final TextEditingController _peran = TextEditingController(text: widget.awal?.isi.peranLabel);
  late final TextEditingController _keterangan = TextEditingController(text: widget.awal?.isi.keterangan);
  late String _terbit = widget.terbit;
  late Pengguna? _akun = widget.awal?.akun;
  late bool _setuju = widget.awal?.setuju ?? false;
  late String? _galat = widget.galat;
  bool _dicoba = false;

  /// Ada isian yang hilang bila dialog ditutup. Isian yang ditolak server ([_DialogSertifikatTambahan.awal]) belum tersimpan di
  /// mana pun, jadi selalu dihitung.
  bool get _berubah =>
      widget.awal != null ||
      _nomor.text.trim() != widget.nomor.trim() ||
      [_nama, _peran, _keterangan].any((c) => c.text.trim().isNotEmpty) ||
      _terbit != widget.terbit ||
      _akun != null ||
      _setuju;

  @override
  void initState() {
    super.initState();
    for (final c in [_nomor, _nama, _peran, _keterangan]) {
      c.addListener(_ubah);
    }
    _lapor();
  }

  void _lapor() => laporIsian(_berubah);

  /// Dipanggil setiap isian berubah; [ganti] untuk yang bukan kotak teks.
  void _ubah([VoidCallback? ganti]) {
    setState(() => ganti?.call());
    _lapor();
  }

  /// Batal dan tombol mundur: isian yang belum tersimpan ditanyakan dulu.
  Future<void> _batal() async {
    if (_berubah && !await tanyaBuangIsian()) return;
    if (mounted) tutupIsian();
  }

  @override
  void dispose() {
    for (final c in [_nomor, _nama, _peran, _keterangan]) {
      c.dispose();
    }
    super.dispose();
  }

  IsiSertifikat get _isi =>
      IsiSertifikat(nomor: _nomor.text.trim(), nama: _nama.text.trim(), peranLabel: _peran.text.trim(), keterangan: _keterangan.text.trim());

  bool get _nomorDipakai => widget.nomorDipakai.contains(kunciNomorSertifikat(_nomor.text));

  /// Penjelasan kolom Nomor selama tidak ada yang salah. Nomor yang diketik sendiri bukan lagi nomor dari templat.
  String? get _bantuanNomor {
    if (widget.nomor.isEmpty) return 'Isi templat nomor di Pengaturan sertifikat supaya nomor terisi sendiri.';
    return _nomor.text.trim() == widget.nomor ? 'Nomor berikutnya dari templat.' : null;
  }

  void _simpan({required bool lagi}) {
    setState(() {
      _dicoba = true;
      _galat = null;
    });
    if (galatIsiSertifikat(_isi) != null || _nomorDipakai || !_setuju) return;
    tutupIsian((isi: _isi, terbit: _terbit, akun: _akun, setuju: _setuju, lagi: lagi));
  }

  Future<void> _pilihAkun() async {
    final p = await bukaDialogPilihAkun(context);
    if (p != null && mounted) _ubah(() => _akun = p.akun);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_berubah,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_batal());
    },
    child: _dialog(context),
  );

  Widget _dialog(BuildContext context) {
    final isi = _isi;
    final tema = Theme.of(context).textTheme;
    String? galat(bool salah, String pesan) => _dicoba && salah ? pesan : null;
    final akun = _akun;
    return AlertDialog(
      title: const Text('Sertifikat tambahan'),
      content: IsiDialogBergulir(
        lebar: 480,
        galat: _galat,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.sukses case final s?) ...[
              Spanduk(nada: Nada.sukses, ikon: Icons.check_circle_outline, pesan: s, umumkan: true),
              const SizedBox(height: Jarak.s3),
            ],
            TextField(
              key: const ValueKey('tambahan-nama'),
              controller: _nama,
              maxLength: Kontrak.batasSertifikatNamaMaks,
              decoration: InputDecoration(
                labelText: 'Nama di sertifikat',
                helperText: 'Tulis lengkap dengan gelar bila perlu.',
                errorText: galat(isi.nama.isEmpty, 'Nama wajib diisi.'),
              ),
            ),
            const SizedBox(height: Jarak.s2),
            TextField(
              key: const ValueKey('tambahan-peran'),
              controller: _peran,
              maxLength: Kontrak.batasSertifikatPeranLabelMaks,
              decoration: InputDecoration(
                labelText: 'Peran di sertifikat',
                helperText: 'Pilih di bawah atau tulis sendiri.',
                errorText: galat(isi.peranLabel.isEmpty, 'Peran wajib diisi.'),
              ),
            ),
            Wrap(
              spacing: Jarak.s1,
              runSpacing: Jarak.s1,
              children: [
                for (final p in peranTambahanBawaan)
                  ChoiceChip(
                    label: Text(p),
                    selected: isi.peranLabel == p,
                    onSelected: (_) => _peran.text = p,
                  ),
              ],
            ),
            const SizedBox(height: Jarak.s3),
            TextField(
              key: const ValueKey('tambahan-keterangan'),
              controller: _keterangan,
              maxLength: Kontrak.batasSertifikatKeteranganMaks,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Keterangan (boleh kosong)', helperText: 'Misalnya "Pemateri sesi Strategi UTBK".'),
            ),
            const SizedBox(height: Jarak.s2),
            TextField(
              key: const ValueKey('tambahan-nomor'),
              controller: _nomor,
              maxLength: Kontrak.batasSertifikatNomorMaks,
              decoration: InputDecoration(
                labelText: 'Nomor',
                helperText: _bantuanNomor,
                errorText: _nomorDipakai ? pesanNomorDipakai : galat(!nomorSertifikatSah(isi.nomor), pesanNomorSertifikat),
                errorMaxLines: 3,
              ),
            ),
            if (_nomorDipakai && widget.nomor.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => _nomor.text = widget.nomor, child: Text('Pakai ${widget.nomor}')),
              ),
            const SizedBox(height: Jarak.s2),
            Align(
              alignment: Alignment.centerLeft,
              child: TombolTanggal(
                label: 'Tanggal terbit',
                nilai: _terbit,
                padaPilih: () async {
                  final t = await pilihTanggalWib(context, awal: _terbit, bantuan: 'Tanggal terbit');
                  if (t != null && mounted) _ubah(() => _terbit = t);
                },
              ),
            ),
            const SizedBox(height: Jarak.s4),
            Text('Akun portal (boleh tidak ada)', style: tema.titleSmall),
            const SizedBox(height: Jarak.s1),
            if (akun == null)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(onPressed: _pilihAkun, icon: const Icon(Icons.person_search_outlined), label: const Text('Sambungkan ke akun')),
              )
            else
              Row(
                children: [
                  Expanded(child: Text('${akun.nama} (${akun.email})', style: tema.bodyMedium)),
                  TextButton(onPressed: _pilihAkun, child: const Text('Ganti')),
                  TextButton(onPressed: () => _ubah(() => _akun = null), child: const Text('Lepas')),
                ],
              ),
            Text(
              'Sertifikat yang tersambung tampil di halaman Sertifikat akun itu. Orangnya tidak ikut terdaftar di program.',
              style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
            ),
            const SizedBox(height: Jarak.s3),
            CheckboxListTile(
              key: const ValueKey('tambahan-setuju'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _setuju,
              onChanged: (v) => _ubah(() => _setuju = v ?? false),
              title: const Text('Orang ini setuju namanya tampil di halaman verifikasi'),
              subtitle: _dicoba && !_setuju
                  ? Text(pesanSetujuTampil, style: tema.bodySmall?.copyWith(color: Warna.salah))
                  : const Text('Halaman verifikasi bisa dibuka siapa pun yang memindai QR sertifikat, tanpa perlu masuk.'),
            ),
          ],
        ),
      ),
      actionsOverflowButtonSpacing: Jarak.s2,
      actions: [
        TextButton(onPressed: _batal, child: const Text('Batal')),
        OutlinedButton(onPressed: () => _simpan(lagi: true), child: const Text('Simpan dan tambah lagi')),
        FilledButton(onPressed: () => _simpan(lagi: false), child: const Text('Simpan')),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Pilih akun portal

/// Hasil [bukaDialogPilihAkun]: akun yang dipilih, atau null = putuskan sambungan (hanya bila [bisaPutus]).
typedef PilihanAkun = ({Pengguna? akun});

/// Paling banyak akun yang ditampilkan sekali cari.
const _batasHasilAkun = 20;

/// Akun yang cocok dengan [cari] (nama atau email, tanpa beda huruf besar-kecil), urut nama, paling banyak 20.
List<Pengguna> saringAkun(List<Pengguna> semua, String cari) {
  final q = cari.trim().toLowerCase();
  if (q.isEmpty) return const [];
  return [
    for (final p in semua)
      if ('${p.nama} ${p.email}'.toLowerCase().contains(q)) p,
  ].take(_batasHasilAkun).toList();
}

/// Dialog cari akun portal menurut nama atau email (daftar `pengguna`, hanya admin). Null bila dibatalkan.
Future<PilihanAkun?> bukaDialogPilihAkun(BuildContext context, {bool bisaPutus = false}) =>
    showDialog<PilihanAkun>(context: context, builder: (context) => _DialogPilihAkun(bisaPutus: bisaPutus));

class _DialogPilihAkun extends ConsumerStatefulWidget {
  const _DialogPilihAkun({this.bisaPutus = false});

  final bool bisaPutus;

  @override
  ConsumerState<_DialogPilihAkun> createState() => _DialogPilihAkunState();
}

class _DialogPilihAkunState extends ConsumerState<_DialogPilihAkun> {
  String _cari = '';

  @override
  Widget build(BuildContext context) {
    final semua = ref.watch(semuaPenggunaProvider);
    final tema = Theme.of(context).textTheme;
    return AlertDialog(
      scrollable: true,
      title: const Text('Sambungkan ke akun portal'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('cari-akun'),
              autofocus: true,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), label: LabelKolom('Cari nama atau email')),
              onChanged: (v) => setState(() => _cari = v),
            ),
            const SizedBox(height: Jarak.s2),
            switch (semua) {
              AsyncValue(:final value?) => _hasil(saringAkun(value, _cari), tema),
              AsyncValue(:final error?) => PesanGalat('Akun belum bisa dimuat. ${GalatBimbel.dari(error).pesan}', ulangi: () => ref.invalidate(semuaPenggunaProvider)),
              _ => const Padding(padding: EdgeInsets.all(Jarak.s4), child: Memuat(pesan: 'Memuat akun')),
            },
          ],
        ),
      ),
      actions: [
        if (widget.bisaPutus) TextButton(onPressed: () => Navigator.of(context).pop((akun: null)), child: const Text('Putuskan sambungan')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
      ],
    );
  }

  Widget _hasil(List<Pengguna> hasil, TextTheme tema) {
    if (_cari.trim().isEmpty) return Text('Ketik nama atau email orangnya.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup));
    if (hasil.isEmpty) return Text('Tidak ada akun yang cocok.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasil.length >= _batasHasilAkun) Text('Hanya $_batasHasilAkun teratas yang ditampilkan. Ketik lebih lengkap.', style: tema.bodySmall),
        for (final p in hasil)
          ListTile(
            key: ValueKey('akun-${p.uid}'),
            contentPadding: EdgeInsets.zero,
            title: Text(p.nama.isEmpty ? '(tanpa nama)' : p.nama),
            subtitle: Text(p.email),
            onTap: () => Navigator.of(context).pop((akun: p)),
          ),
      ],
    );
  }
}
