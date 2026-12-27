import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/model_sertifikat.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../data/bimbel/providers_sertifikat.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../layanan/bimbel/hasil_fungsi.dart' show HasilCalonSertifikat;
import '../../../../tema.dart';
import '../../../../util/bimbel/sertifikat.dart';
import '../../../../util/saring.dart';
import '../../../../util/waktu.dart' show formatTanggal;
import '../../../../widget/kartu_bagian.dart';
import '../../../../widget/saringan.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart';
import '../pendaftar/providers_pendaftar.dart' show sekolahPendaftarProvider;
import '../widget_program.dart';
import 'dialog_sertifikat.dart';

/// Bagian "Siapkan sertifikat" langkah Sertifikat: pilih penerima dari calon (`sertifikatCalon`), dengan **Minimal hadir**
/// untuk bimbel, pilih tanggal terbit, periksa nomor dari templat (bisa diubah per baris), lalu **Siapkan** (paling banyak
/// 100 per panggilan; daftar lebih panjang dikirim bertahap). Calon bisa disaring per peran dan dicari menurut nama atau sekolah;
/// daftar panjang tampil [barisPerHalaman] baris dulu.
class PanelSiapkanSertifikat extends ConsumerStatefulWidget {
  const PanelSiapkanSertifikat({super.key, required this.program, required this.templat, this.aktif = true, this.padaPengaturan});

  final ProgramBimbel program;

  /// Templat nomor yang sedang tertulis di pengaturan (boleh belum disimpan).
  final String Function() templat;
  final bool aktif;

  /// Buka bagian Pengaturan (tab lain di langkah Sertifikat) saat templat nomor belum sah.
  final VoidCallback? padaPengaturan;

  @override
  ConsumerState<PanelSiapkanSertifikat> createState() => _PanelSiapkanSertifikatState();
}

class _PanelSiapkanSertifikatState extends ConsumerState<PanelSiapkanSertifikat> {
  /// Null = pilihan bawaan: seminar semua yang hadir, bimbel belum ada.
  Set<String>? _pilih;
  final TextEditingController _minimal = TextEditingController();
  String _terbit = hariIniWib();

  /// Isian yang sedang diperiksa; null = masih memilih penerima.
  List<IsiSertifikat>? _isian;
  bool _sibuk = false;

  /// Orang yang dilewati kiriman terakhir selain karena nomornya, beserta alasannya. Yang nomornya sudah dipakai tetap di [_isian].
  List<({String nama, String alasan})> _dilewati = const [];
  bool _semuaDilewati = false;
  static const int _dilewatiMaks = 5;

  /// Saringan peran ('' = semua) dan kata cari nama atau sekolah.
  String _peran = '';
  final TextEditingController _cari = TextEditingController();

  /// Jumlah calon yang ditampilkan; bertambah [barisPerHalaman] tiap "Tampilkan lagi".
  int _batas = barisPerHalaman;

  /// Sekolah atau kampus per uid, dari daftar pendaftar, supaya dua orang bernama sama bisa dibedakan. Kosong selama daftar itu
  /// belum termuat atau gagal: calonnya tetap tampil dengan nama saja.
  Map<String, String> _sekolah = const {};

  String get _pid => widget.program.id;

  @override
  void dispose() {
    _minimal.dispose();
    _cari.dispose();
    super.dispose();
  }

  void _aturSaring({String? peran}) => setState(() {
    if (peran != null) _peran = peran;
    _batas = barisPerHalaman;
  });

  void _resetSaring() {
    _cari.clear();
    _aturSaring(peran: '');
  }

  /// [dicabut]: orang yang sertifikatnya pernah dicabut; hanya dicentang bila admin memilihnya sendiri.
  Set<String> _terpilih(List<CalonSertifikat> calon, Map<String, SertifikatAdmin> dicabut) =>
      _pilih ?? (widget.program.bimbel ? <String>{} : {for (final c in calon) if (calonBisaDipilih(c) && !dicabut.containsKey(c.uid)) c.uid});

  void _terapkanMinimal(List<CalonSertifikat> calon, Map<String, SertifikatAdmin> dicabut) {
    final n = int.tryParse(_minimal.text.trim());
    setState(() => _pilih = n == null || n < 0 ? <String>{} : pilihMinimalHadir(calon, n, kecuali: dicabut.keys.toSet()));
  }

  void _periksa(List<CalonSertifikat> calon, Set<String> terpilih, List<SertifikatAdmin> ada) {
    final templat = widget.templat();
    if (!templatNomorSah(templat)) {
      tampilkanPesan(context, 'Isi templat nomor yang sah di Pengaturan sertifikat dulu. $pesanTemplatNomor', galat: true);
      widget.padaPengaturan?.call();
      return;
    }
    setState(() {
      _dilewati = const [];
      _isian = isianAwal(calon, terpilih, templat, {for (final s in ada) s.nomor});
    });
  }

  Future<void> _ubahBaris(int i, List<SertifikatAdmin> ada) async {
    final daftar = _isian;
    if (daftar == null) return;
    final hasil = await bukaDialogIsiSertifikat(
      context,
      awal: daftar[i],
      judul: 'Ubah baris',
      nomorDipakai: {
        for (final s in ada) kunciNomorSertifikat(s.nomor),
        for (final (j, x) in daftar.indexed)
          if (j != i) kunciNomorSertifikat(x.nomor),
      },
    );
    if (hasil == null || !mounted) return;
    setState(() => _isian = [...daftar]..[i] = hasil.isi);
  }

  Future<void> _siapkan(List<IsiSertifikat> isian) async {
    setState(() {
      _sibuk = true;
      _dilewati = const [];
    });
    try {
      final h = await ref.read(fungsiBimbelProvider).sertifikatSiapkanSemua(programId: _pid, terbit: _terbit, daftar: isian);
      if (!mounted) return;
      final alasan = {for (final d in h.dilewati) d.id: d.alasan};
      // Yang nomornya keburu dipakai tetap di pemeriksaan beserta isiannya: cukup nomornya yang diganti.
      final sisa = [for (final i in isian) if (alasan[i.uid] == Kontrak.alasanLewatSertifikatNomorDipakai) i];
      setState(() {
        _dilewati = [
          for (final i in isian)
            if (alasan[i.uid] case final a? when a != Kontrak.alasanLewatSertifikatNomorDipakai) (nama: i.nama, alasan: labelAlasanLewatSertifikat(a)),
        ];
        _semuaDilewati = false;
        _isian = sisa.isEmpty ? null : sisa;
        _pilih = sisa.isEmpty ? null : {for (final i in sisa) i.uid};
        _minimal.clear();
      });
      tampilkanPesan(
        context,
        '${h.dibuat} sertifikat disiapkan.'
        '${h.dilewati.isEmpty ? '' : ' ${h.dilewati.length} orang dilewati, lihat keterangannya di kartu Siapkan sertifikat.'}',
        galat: h.dibuat == 0 && h.dilewati.isNotEmpty,
      );
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
      ref.invalidate(calonSertifikatProvider(_pid));
      ref.invalidate(daftarSertifikatProvider(_pid));
    }
  }

  @override
  Widget build(BuildContext context) {
    final calon = ref.watch(calonSertifikatProvider(_pid));
    final ada = ref.watch(daftarSertifikatProvider(_pid));
    _sekolah = ref.watch(sekolahPendaftarProvider(_pid));
    return KartuBagian(
      judul: 'Siapkan sertifikat',
      ikon: Icons.playlist_add_check,
      keterangan: widget.program.bimbel
          ? 'Penerima: pendaftar diterima dari semua peran. Tentukan minimal hadir peserta, lalu tambah atau hapus centang satu per satu.'
          : 'Penerima: pendaftar diterima yang tercatat hadir. Peserta yang belum hadir tidak bisa dipilih.',
      child: switch ((calon, ada)) {
        (AsyncValue(:final error?), _) || (_, AsyncValue(:final error?)) => PesanGalat(
          GalatBimbel.dari(error).pesan,
          ulangi: () {
            ref.invalidate(calonSertifikatProvider(_pid));
            ref.invalidate(daftarSertifikatProvider(_pid));
          },
        ),
        (AsyncValue(value: final c?), AsyncValue(value: final a?)) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._orangDilewati(),
            _isian == null ? _pilihan(c, a.sertifikat) : _pemeriksaan(_isian!, a.sertifikat),
          ],
        ),
        _ => const Padding(padding: EdgeInsets.all(Jarak.s4), child: Memuat(pesan: 'Memuat calon penerima', lambat: false)),
      },
    );
  }

  List<Widget> _orangDilewati() => [
    if (_dilewati.isNotEmpty) ...[
      Spanduk(
        key: const ValueKey('dilewati'),
        nada: Nada.peringatan,
        umumkan: true,
        judul: '${_dilewati.length} orang dilewati',
        isi: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final d in _semuaDilewati ? _dilewati : _dilewati.take(_dilewatiMaks)) Text('${d.nama}: ${d.alasan}'),
            if (_dilewati.length > _dilewatiMaks)
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: Jarak.s2)),
                onPressed: () => setState(() => _semuaDilewati = !_semuaDilewati),
                child: Text(_semuaDilewati ? 'Tampilkan lebih sedikit' : 'Lihat semua (${_dilewati.length})'),
              ),
          ],
        ),
      ),
      const SizedBox(height: Jarak.s3),
    ],
  ];

  /// "pernah dicabut 24 Desember 2026: Salah orang"
  String _riwayatCabut(SertifikatAdmin s) {
    final alasan = (s.alasanCabut ?? '').trim();
    return 'pernah dicabut${s.dicabut == null ? '' : ' ${formatTanggal(s.dicabut!)}'}${alasan.isEmpty ? '' : ': $alasan'}';
  }

  String _subjudul(CalonSertifikat c, SertifikatAdmin? dicabut) {
    final bagian = <String>[
      ?_sekolah[c.uid],
      labelPeranSertifikat(c.peran),
      if (c.kelas != null) 'kelas ${c.kelas}',
      if (c.hadir != null) widget.program.bimbel ? 'hadir ${c.hadir} kali' : (c.layak ? 'hadir' : 'belum hadir'),
      if (c.sudahPunya) 'sudah punya sertifikat',
      if (dicabut != null) _riwayatCabut(dicabut),
    ];
    return bagian.join(', ');
  }

  Widget _pilihan(HasilCalonSertifikat h, List<SertifikatAdmin> ada) {
    final calon = h.calon;
    final dicabut = dicabutPerCalon(calon, ada);
    final terpilih = _terpilih(calon, dicabut);
    final bisa = [for (final c in calon) if (calonBisaDipilih(c)) c];
    final aktif = widget.aktif && !_sibuk;
    if (calon.isEmpty) return const Text('Belum ada pendaftar diterima.', style: TextStyle(color: Warna.teksRedup));
    final peranAda = <String>[
      for (final p in const [Kontrak.peranPeserta, Kontrak.peranTentor, Kontrak.peranFasilitator])
        if (calon.any((c) => c.peran == p)) p,
    ];
    final peran = peranAda.contains(_peran) ? _peran : '';
    final tampil = [for (final c in calon) if ((peran.isEmpty || c.peran == peran) && cocokCari([c.nama, _sekolah[c.uid]], _cari.text)) c];
    final disaring = tampil.length != calon.length;
    // Pilih semua dan Kosongkan berlaku untuk calon yang sedang tampil; tanpa saringan berarti semua calon.
    final bisaTampil = {for (final c in tampil) if (calonBisaDipilih(c) && !dicabut.containsKey(c.uid)) c.uid};
    final tampilUid = {for (final c in tampil) c.uid};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (h.terpotong) ...[
          const Spanduk(nada: Nada.peringatan, pesan: 'Calon terlalu banyak; hanya sebagian yang tampil. Hubungi pengelola portal.'),
          const SizedBox(height: Jarak.s3),
        ],
        if (widget.program.bimbel) ...[
          KolomAngka(
            controller: _minimal,
            label: 'Minimal hadir',
            aktif: aktif,
            padaUbah: () => _terapkanMinimal(calon, dicabut),
            bantuan: 'Peserta yang hadir paling sedikit sekian kali langsung dicentang. Tentor dan fasilitator ikut dicentang.',
          ),
          const SizedBox(height: Jarak.s3),
        ],
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TombolTanggal(
              label: 'Tanggal terbit',
              nilai: _terbit,
              aktif: aktif,
              padaPilih: () async {
                final t = await pilihTanggalWib(context, awal: _terbit, bantuan: 'Tanggal terbit');
                if (t != null && mounted) setState(() => _terbit = t);
              },
            ),
            TextButton(onPressed: aktif ? () => setState(() => _pilih = {...terpilih, ...bisaTampil}) : null, child: const Text('Pilih semua')),
            TextButton(onPressed: aktif ? () => setState(() => _pilih = terpilih.difference(tampilUid)) : null, child: const Text('Kosongkan')),
          ],
        ),
        const SizedBox(height: Jarak.s2),
        Text('Dipilih ${terpilih.length} dari ${bisa.length} calon yang bisa dipilih.', style: Theme.of(context).textTheme.titleSmall),
        if (dicabut.isNotEmpty) Text('${dicabut.length} orang pernah dicabut sertifikatnya dan tidak ikut dicentang otomatis.'),
        const SizedBox(height: Jarak.s3),
        KolomCari(controller: _cari, label: 'Cari nama atau sekolah', padaUbah: _aturSaring),
        if (peranAda.length > 1) ...[
          const SizedBox(height: Jarak.s2),
          ChipSaring<String>(
            awalanKunci: 'saring-calon',
            pilihan: [
              PilihanSaring('', 'Semua', jumlah: calon.length, kunci: 'semua'),
              for (final p in peranAda) PilihanSaring(p, labelPeranSertifikat(p), jumlah: calon.where((c) => c.peran == p).length),
            ],
            terpilih: peran,
            padaPilih: (p) => _aturSaring(peran: p),
          ),
        ],
        if (disaring) ...[
          const SizedBox(height: Jarak.s2),
          RingkasanSaring(tampil: tampil.length, total: calon.length, satuan: 'calon'),
        ],
        const SizedBox(height: Jarak.s2),
        if (tampil.isEmpty) KosongSaring(padaReset: _resetSaring, pesan: 'Coba nama atau sekolah lain, atau pilih Semua.'),
        for (final c in tampil.take(_batas))
          CheckboxListTile(
            key: ValueKey('calon-${c.uid}'),
            value: terpilih.contains(c.uid),
            onChanged: aktif && calonBisaDipilih(c)
                ? (v) => setState(() => _pilih = v == true ? {...terpilih, c.uid} : ({...terpilih}..remove(c.uid)))
                : null,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(c.nama.isEmpty ? '(tanpa nama)' : c.nama),
            subtitle: Text(_subjudul(c, dicabut[c.uid])),
          ),
        if (tampil.length > _batas)
          TombolTampilkanLagi(
            key: const ValueKey('tampilkan-lagi-calon'),
            sisa: tampil.length - _batas,
            padaTekan: () => setState(() => _batas += barisPerHalaman),
          ),
        const SizedBox(height: Jarak.s3),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: aktif && terpilih.isNotEmpty ? () => _periksa(calon, terpilih, ada) : null,
            icon: const Icon(Icons.format_list_numbered),
            label: const Text('Periksa nomor'),
          ),
        ),
      ],
    );
  }

  Widget _pemeriksaan(List<IsiSertifikat> isian, List<SertifikatAdmin> ada) {
    final ganda = nomorGanda(isian);
    final pemegang = {for (final s in ada) kunciNomorSertifikat(s.nomor): s};
    final galat = <String>[
      for (final i in isian)
        if (galatIsiSertifikat(i) case final g?) '${i.nomor.isEmpty ? i.nama : i.nomor}: $g',
      for (final n in ganda) 'Nomor $n dipakai lebih dari sekali.',
      // Bisa terjadi walau nomornya dari templat: admin lain menyiapkan sertifikat selagi daftar ini terbuka. Sertifikat aktif milik
      // orang yang sama adalah sisa kiriman bertahap yang terputus, dan server melewatinya sendiri.
      for (final i in isian)
        if (pemegang[kunciNomorSertifikat(i.nomor)] case final s? when !s.aktif || s.uid != i.uid)
          'Nomor ${i.nomor} sudah dipakai ${s.nama}${s.aktif ? '' : ' (dicabut)'}.',
    ];
    final aktif = widget.aktif && !_sibuk;
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${isian.length} sertifikat, terbit ${tanggalTerbitPanjang(_terbit)}. Nomor diisi berurutan dari templat dan melewati nomor yang '
          'sudah dipakai. Ubah baris yang perlu, lalu tekan Siapkan.',
        ),
        const SizedBox(height: Jarak.s3),
        for (var i = 0; i < isian.length; i++)
          ListTile(
            key: ValueKey('isian-${isian[i].uid}'),
            contentPadding: EdgeInsets.zero,
            title: Text(isian[i].nama),
            subtitle: Text([isian[i].nomor, isian[i].peranLabel, ?_sekolah[isian[i].uid], if (isian[i].keterangan.isNotEmpty) isian[i].keterangan].join(' · ')),
            trailing: IconButton(
              tooltip: 'Ubah baris ${isian[i].nama}, ${isian[i].nomor}',
              onPressed: aktif ? () => _ubahBaris(i, ada) : null,
              icon: const Icon(Icons.edit_outlined),
              // ListTile memberi tombol ikonnya satu warna untuk semua keadaan, jadi warna pudarnya disebut di sini.
              style: IconButton.styleFrom(disabledForegroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38)),
            ),
          ),
        if (galat.isNotEmpty) ...[const SizedBox(height: Jarak.s3), DaftarGalat(galat)],
        if (isian.length > Kontrak.batasSertifikatSiapkanMaks) ...[
          const SizedBox(height: Jarak.s2),
          Text('Dikirim bertahap, ${Kontrak.batasSertifikatSiapkanMaks} sertifikat sekali kirim.', style: tema.bodySmall),
        ],
        const SizedBox(height: Jarak.s4),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            FilledButton.icon(
              onPressed: aktif && galat.isEmpty ? () => _siapkan(isian) : null,
              icon: _sibuk ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
              label: const Text('Siapkan'),
            ),
            TextButton(onPressed: aktif ? () => setState(() => _isian = null) : null, child: const Text('Kembali ke pilihan')),
          ],
        ),
      ],
    );
  }
}
