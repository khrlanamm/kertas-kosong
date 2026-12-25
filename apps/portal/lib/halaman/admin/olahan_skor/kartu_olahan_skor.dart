import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/model.dart';
import '../../../data/olahan_skor.dart';
import '../../../data/providers.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/fungsi.dart';
import '../../../tema.dart';
import '../../../util/csv.dart';
import '../../../util/waktu.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../../bimbel/admin/pendaftar/providers_pendaftar.dart' show unduhTeksProvider;
import 'dialog_tahan.dart';
import 'histogram_skor.dart';
import 'peserta_olahan.dart';
import 'rincian_olahan.dart';
import 'teks_olahan.dart';

/// Tanya sebelum skor yang sudah tampil ke peserta ditarik, untuk kedua metode skor.
Future<bool> konfirmasiTarikSkor(BuildContext context) => konfirmasi(
  context,
  judul: 'Tarik skor?',
  isi:
      'Skor dihapus dari halaman semua peserta, dan jumlah benarnya tetap ada. '
      'Poin yang sudah diberikan sebagai hadiah dan kabar yang sudah dikirim tidak ikut berubah.',
  ya: 'Tarik',
  bahaya: true,
);

enum _Aksi { terbitkan, tahan, tarik, unduh }

/// Pratinjau skor metode IRT di tab Hasil (A-189): periksa, lalu terbitkan, tahan, atau tarik. Peserta tidak melihat apa pun dari
/// kartu ini sampai skornya diterbitkan; server (`hitungSkor`) memeriksa semua syaratnya lagi.
class KartuOlahanSkor extends ConsumerStatefulWidget {
  const KartuOlahanSkor({super.key, required this.ujian, required this.tutup, this.menghitung = false});

  final Ujian ujian;

  /// Tryout sudah ditutup menurut jam yang dipakai halaman.
  final bool tutup;

  /// Skor sedang dihitung ulang: pratinjau yang tampil akan segera diganti.
  final bool menghitung;

  @override
  ConsumerState<KartuOlahanSkor> createState() => _KartuOlahanSkorState();
}

class _KartuOlahanSkorState extends ConsumerState<KartuOlahanSkor> {
  _Aksi? _berjalan;

  bool get _sibuk => _berjalan != null || widget.menghitung;

  Future<void> _jalankan(_Aksi aksi, Future<String> Function() kerja) async {
    setState(() => _berjalan = aksi);
    try {
      final pesan = await kerja();
      if (mounted) tampilkanPesan(context, pesan);
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    } finally {
      if (mounted) setState(() => _berjalan = null);
    }
  }

  Future<void> _terbitkan(OlahanSkor o) async {
    final merah = o.status == TingkatSkor.merah;
    final tanpaSkala = [
      for (final s in o.subtes)
        if (s.model == ModelSubtes.mentah) namaPendekSubtes(widget.ujian, s.id),
    ];
    final isi = [
      if (merah) 'Pratinjau ini berstatus merah: ada masalah serius yang sebaiknya diperiksa dulu.',
      if (!merah && o.peringatan.isNotEmpty) 'Pratinjau ini punya ${o.peringatan.length} peringatan. Pastikan kamu sudah membacanya.',
      '${o.peserta} peserta langsung bisa melihat skornya.',
      if (widget.ujian.skorDihitung != null) 'Skor yang sekarang tampil akan diganti.',
      if (tanpaSkala.isNotEmpty) 'Subtes ${tanpaSkala.join(', ')} tidak punya skor skala, jadi peserta hanya melihat jumlah benarnya dan tidak mendapat skor rata-rata.',
    ].join(' ');
    const judul = 'Terbitkan skor?';
    final ya = merah
        ? await konfirmasiKetik(context, judul: judul, isi: isi, ya: 'Terbitkan', kata: 'TERBITKAN')
        : await konfirmasi(context, judul: judul, isi: isi, ya: 'Terbitkan');
    if (!ya || !mounted) return;
    await _jalankan(_Aksi.terbitkan, () async {
      final n = await ref.read(fungsiProvider).terbitkanSkor(widget.ujian.id, o.versi, paksa: merah);
      return 'Skor $n peserta diterbitkan.';
    });
  }

  Future<void> _tahan(OlahanSkor o) async {
    final catatan = await tampilkanDialogTahan(context, awal: o.catatanTahan);
    if (catatan == null || !mounted) return;
    await _jalankan(_Aksi.tahan, () async {
      await ref.read(fungsiProvider).tahanSkor(widget.ujian.id, o.versi, catatan);
      return 'Pratinjau ditahan. Kabari developer untuk memeriksanya.';
    });
  }

  Future<void> _tarik() async {
    final ya = await konfirmasiTarikSkor(context);
    if (!ya || !mounted) return;
    await _jalankan(_Aksi.tarik, () async {
      final n = await ref.read(fungsiProvider).tarikSkor(widget.ujian.id);
      return 'Skor $n peserta ditarik.';
    });
  }

  Future<void> _unduh(OlahanSkor o) => _jalankan(_Aksi.unduh, () async {
    final unduh = ref.read(unduhTeksProvider);
    final matriks = await ref.read(fungsiProvider).matriksSkor(widget.ujian.id, o.versi);
    await unduh('data-olahan-${widget.ujian.judul.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}.csv', barisCsv(matriks.tabel), mime: 'text/csv');
    return 'Data olahan diunduh.';
  });

  @override
  Widget build(BuildContext context) {
    final olahan = ref.watch(olahanSkorProvider(widget.ujian.id));
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: switch (olahan) {
          AsyncValue(hasValue: true, :final value) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: value == null ? _belumDihitung() : _pratinjau(value),
          ),
          AsyncError(:final error) => PesanGalat(
            GalatBimbel.dari(error).pesan,
            ulangi: () => ref.invalidate(olahanSkorProvider(widget.ujian.id)),
          ),
          _ => const Padding(padding: EdgeInsets.symmetric(vertical: Jarak.s6), child: Memuat(pesan: 'Memuat pratinjau skor')),
        },
      ),
    );
  }

  Widget _kepala(List<Widget> label) => Wrap(
    spacing: Jarak.s2,
    runSpacing: Jarak.s1,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Semantics(header: true, child: Text('Pratinjau skor', style: Theme.of(context).textTheme.titleSmall)),
      ...label,
    ],
  );

  List<Widget> _belumDihitung() {
    final u = widget.ujian;
    final redup = Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup);
    return [
      _kepala(const [Label('Belum dihitung')]),
      const SizedBox(height: Jarak.s1),
      Text(
        '${widget.tutup ? 'Tekan Hitung skor' : 'Setelah tryout ditutup, tekan Hitung skor'} untuk melihat pratinjaunya di sini. '
        'Peserta baru melihat skor setelah kamu menerbitkannya.',
        style: redup,
      ),
      if (u.skorDihitung != null) ...[
        const SizedBox(height: Jarak.s3),
        _spandukSkorTampil(
          u.skorMetode == MetodeSkor.irt ? 'Skor sudah terbit, tetapi pratinjaunya tidak tersimpan lagi. Hitung ulang skor untuk melihatnya.' : _teksCaraLama,
        ),
        const SizedBox(height: Jarak.s3),
        _tombolTarik(),
      ],
    ];
  }

  static const _teksCaraLama = 'Skor yang tampil ke peserta sekarang masih memakai Bobot kesulitan (cara lama).';

  Widget _spandukSkorTampil(String pesan) => Spanduk(pesan: pesan, nada: Nada.peringatan);

  List<Widget> _pratinjau(OlahanSkor o) {
    final u = widget.ujian;
    final tema = Theme.of(context).textTheme;
    final redup = tema.bodyMedium?.copyWith(color: Warna.teksRedup);
    final (keadaan, nadaKeadaan) = switch (o.keadaan) {
      KeadaanOlahan.pratinjau => ('Pratinjau', null),
      KeadaanOlahan.ditahan => ('Ditahan', Nada.peringatan),
      KeadaanOlahan.terbit => ('Terbit', Nada.sukses),
    };
    final status = switch (o.status) {
      TingkatSkor.hijau => 'Hijau: tidak ada masalah',
      TingkatSkor.kuning => 'Kuning: perlu diperiksa',
      TingkatSkor.merah => 'Merah: ada masalah serius',
    };
    Widget bagian(String judul) => Padding(
      padding: const EdgeInsets.only(top: Jarak.s5, bottom: Jarak.s2),
      child: Semantics(header: true, child: Text(judul, style: tema.titleSmall)),
    );
    return [
      _kepala([
        Label(keadaan, nada: nadaKeadaan),
        Label(status, nada: o.status.nada, ikon: o.status.nada.ikonBawaan),
      ]),
      const SizedBox(height: Jarak.s1),
      Text(
        [
          '${o.dariDeveloper ? 'Diolah developer' : 'Dihitung'}${o.dibuat == null ? '' : ' ${formatTanggalSingkat(o.dibuat!)}'}'
              '${o.dariDeveloper || o.oleh.isEmpty ? '' : ' oleh ${o.oleh}'}.',
          '${o.peserta} peserta.',
          if (o.keadaan != KeadaanOlahan.terbit && !_terputus(o)) 'Peserta belum melihat pratinjau ini.',
        ].join(' '),
        style: redup,
      ),
      for (final s in _spanduk(o)) ...[const SizedBox(height: Jarak.s3), s],
      bagian('Peringatan'),
      DaftarPeringatan(ujian: u, olahan: o),
      bagian('Sebaran skor rata-rata'),
      if (o.gabungan.peserta == 0)
        const Text('Tidak ada skor rata-rata, karena ada subtes tanpa skor skala.')
      else ...[
        Text('Rata-rata ${formatSkor(o.gabungan.rata)}, terendah ${formatSkor(o.gabungan.min)}, tertinggi ${formatSkor(o.gabungan.maks)}.'),
        const SizedBox(height: Jarak.s2),
        HistogramSkor(judul: 'Sebaran skor rata-rata', kotak: o.gabungan.histogram),
      ],
      const SizedBox(height: Jarak.s3),
      Text(
        'Skor ini membandingkan peserta di tryout ini saja. Skor Tryout 1 dan Tryout 2 tidak bisa dibandingkan langsung, dan selisih '
        'skor yang kecil tidak banyak berarti.',
        style: redup,
      ),
      const SizedBox(height: Jarak.s4),
      ..._aksi(o),
      bagian('Per subtes'),
      for (final s in o.subtes) RincianSubtes(ujian: u, subtes: s, dariDeveloper: o.dariDeveloper),
      bagian('Soal yang perlu diperiksa'),
      TabelSoalPeriksa(ujian: u, olahan: o),
      if (o.skor.isNotEmpty) ...[
        bagian('Peserta'),
        PesertaTepi(ujian: u, olahan: o),
      ],
    ];
  }

  /// Penerbitan berhenti di tengah jalan: server menandai tryout berskor sebelum menyalin skor, dan mencatat versinya sesudah semua
  /// tersalin.
  bool _terputus(OlahanSkor o) =>
      !_sibuk && o.terbit == null && widget.ujian.skorDihitung != null && widget.ujian.skorMetode == MetodeSkor.irt;

  List<Widget> _spanduk(OlahanSkor o) => [
    if (o.dariDeveloper && o.catatanSumber.isNotEmpty) Spanduk(judul: 'Catatan developer', pesan: o.catatanSumber),
    if (o.keadaan == KeadaanOlahan.ditahan) Spanduk(judul: 'Ditahan untuk developer', pesan: o.catatanTahan, nada: Nada.peringatan),
    if (o.terbitVersiLain)
      _spandukSkorTampil('Skor terbit memakai versi sebelumnya. Terbitkan pratinjau ini bila ingin menggantinya.')
    else if (o.terbit == null && widget.ujian.skorDihitung != null && widget.ujian.skorMetode == MetodeSkor.bobot)
      _spandukSkorTampil(_teksCaraLama)
    else if (_terputus(o))
      _spandukSkorTampil('Penerbitan sebelumnya belum selesai, jadi sebagian peserta mungkin sudah melihat skornya. Terbitkan lagi, atau tarik skornya.'),
  ];

  List<Widget> _aksi(OlahanSkor o) {
    final terbit = o.keadaan == KeadaanOlahan.terbit;
    final halangan = !widget.tutup
        ? 'Tryout sedang dibuka lagi. Skor bisa diterbitkan dan data bisa diunduh setelah tryout ditutup, ${formatTanggalJam(widget.ujian.tutup)}.'
        : !terbit && !o.bisaTerbit
        ? 'Skor belum bisa diterbitkan karena perhitungannya tidak stabil. Tahan pratinjau ini supaya diperiksa developer.'
        : null;
    return [
      Wrap(
        spacing: Jarak.s3,
        runSpacing: Jarak.s2,
        children: [
          if (!terbit) ...[
            FilledButton.icon(
              key: const ValueKey('terbitkan-skor'),
              onPressed: _sibuk || !widget.tutup || !o.bisaTerbit ? null : () => _terbitkan(o),
              icon: _ikon(_Aksi.terbitkan, Icons.publish_outlined),
              label: const Text('Terbitkan skor'),
            ),
            // Server menolak menahan versi yang sudah terbit.
            OutlinedButton.icon(
              key: const ValueKey('tahan-skor'),
              onPressed: _sibuk ? null : () => _tahan(o),
              icon: _ikon(_Aksi.tahan, Icons.pause_circle_outline),
              label: Text(o.keadaan == KeadaanOlahan.ditahan ? 'Ubah catatan developer' : 'Tahan untuk developer'),
            ),
          ],
          if (widget.ujian.skorDihitung != null) _tombolTarik(),
          OutlinedButton.icon(
            key: const ValueKey('unduh-olahan'),
            onPressed: _sibuk || !widget.tutup ? null : () => _unduh(o),
            icon: _ikon(_Aksi.unduh, Icons.download),
            label: const Text('Unduh data olahan'),
          ),
        ],
      ),
      if (halangan != null) ...[const SizedBox(height: Jarak.s2), Text(halangan)],
    ];
  }

  Widget _tombolTarik() => OutlinedButton.icon(
    key: const ValueKey('tarik-skor'),
    onPressed: _sibuk ? null : _tarik,
    icon: _ikon(_Aksi.tarik, Icons.undo),
    label: const Text('Tarik skor'),
  );

  Widget _ikon(_Aksi aksi, IconData ikon) =>
      _berjalan == aksi ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(ikon);
}
