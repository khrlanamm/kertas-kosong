import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_kabar.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../layanan/bimbel/hasil_fungsi.dart';
import '../../../../layanan/bimbel/repo_bimbel.dart' show RepoBimbel;
import '../../../../tema.dart';
import '../../../../util/bimbel/kabar.dart' show jawabanKosong, namaUnduhBerkas;
import '../../../../util/csv.dart';
import '../../../../util/unduh.dart' as unduh;
import '../../../../util/waktu.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart';
import '../pemantauan/penyedia.dart' show unduhCsv;
import 'susunan_kabar.dart';

/// Mengunduh berkas biner (berkas jawaban PDF). Di luar web melempar [UnsupportedError]. Diganti di tes.
typedef PengunduhByte = Future<void> Function(String namaBerkas, Uint8List data, {String mime});

final pengunduhByteProvider = Provider<PengunduhByte>((ref) => unduh.unduhByte);

/// Hasil formulir satu kabar program: ringkasan pertanyaan pilihan (rata-rata untuk Skala 1-5), tabel jawaban, anggota sasaran
/// yang belum mengisi, unduh CSV, dan lihat berkas. Pesan penerimaan tanpa pertanyaan memakai kata "menanggapi", bukan "mengisi".
class HasilKabarAdmin extends ConsumerStatefulWidget {
  const HasilKabarAdmin({super.key, required this.programId, required this.kabar});

  final String programId;
  final Kabar kabar;

  @override
  ConsumerState<HasilKabarAdmin> createState() => _HasilKabarAdminState();
}

class _HasilKabarAdminState extends ConsumerState<HasilKabarAdmin> {
  HasilKabar? _hasil;
  String? _galat;
  bool _memuat = false;
  bool _mengunduh = false;

  /// `jumlahJawaban` kabarnya yang sudah termasuk di [_hasil]; berbeda dari itu berarti ada jawaban baru. Mulanya hitungan kabar saat
  /// [_hasil] diminta, yang bisa salah (mis. masih menghitung jawaban akun yang sudah dihapus). Server membetulkannya sesudah
  /// menjawab, dan hitungan yang sudah sama dengan [_hasil] dipakai sebagai gantinya ([_cocokkanHitungan]).
  int _jumlahSaatMuat = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_muat());
  }

  @override
  void didUpdateWidget(HasilKabarAdmin lama) {
    super.didUpdateWidget(lama);
    _cocokkanHitungan();
  }

  void _cocokkanHitungan() {
    if (widget.kabar.jumlahJawaban == _hasil?.jumlahJawaban) _jumlahSaatMuat = widget.kabar.jumlahJawaban;
  }

  /// Muat hasil dari server; null bila gagal, dengan sebabnya di layar.
  Future<HasilKabar?> _muat() async {
    final jumlah = widget.kabar.jumlahJawaban;
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final h = await ref.read(fungsiBimbelProvider).hasilKabar(widget.programId, widget.kabar.id);
      if (mounted) {
        setState(() {
          _hasil = h;
          _jumlahSaatMuat = jumlah;
          _cocokkanHitungan();
        });
      }
      return h;
    } catch (e) {
      if (mounted) setState(() => _galat = GalatBimbel.dari(e).pesan);
      return null;
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  FormulirKabar get _formulir => widget.kabar.formulir ?? const FormulirKabar();

  /// Selalu memuat ulang dulu, supaya jawaban yang masuk sesudah halaman dibuka ikut terunduh.
  Future<void> _unduh() async {
    setState(() => _mengunduh = true);
    try {
      final h = await _muat();
      if (h == null || !mounted) return;
      final nomor = h.belum.isEmpty ? const <String, String>{} : await _nomorWhatsApp(ref.read(repoBimbelProvider));
      if (!mounted) return;
      await unduhCsv(context, ref, namaCsvHasilKabar(widget.kabar.judul), barisCsv(barisCsvHasilKabar(_formulir, h, nomor: nomor)));
    } finally {
      if (mounted) setState(() => _mengunduh = false);
    }
  }

  /// Nomor WhatsApp pendaftar per uid. Kosong bila daftarnya gagal dimuat: unduhannya tetap jalan tanpa nomor.
  Future<Map<String, String>> _nomorWhatsApp(RepoBimbel repo) async {
    try {
      return {for (final d in await repo.ambilPendaftarProgram(widget.programId)) d.uid: d.data.noHp};
    } catch (_) {
      return const {};
    }
  }

  Future<void> _lihat(JawabanHasilKabar j, PertanyaanKabar p) => showDialog<void>(
    context: context,
    builder: (_) => DialogBerkasJawaban(programId: widget.programId, kabarId: widget.kabar.id, uid: j.uid, qid: p.id, judul: _judulSel(j, p), pengirim: j.nama),
  );

  static String _judulSel(JawabanHasilKabar j, PertanyaanKabar p) => j.nama.isEmpty ? p.label : '${j.nama} · ${p.label}';

  Future<void> _bacaLengkap(JawabanHasilKabar j, PertanyaanKabar p, String teks) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(_judulSel(j, p)),
      content: IsiDialogBergulir(lebar: 560, child: SelectableText(teks, semanticsLabel: teks)),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tutup'))],
    ),
  );

  Widget _sel(JawabanHasilKabar j, PertanyaanKabar p) {
    final isian = j.isian[p.id];
    if (isian?.berkas != null) {
      return TextButton.icon(onPressed: () => unawaited(_lihat(j, p)), icon: const Icon(Icons.attach_file, size: 18), label: const Text('Lihat berkas'));
    }
    final teks = teksIsianKabar(p, isian);
    // Ambangnya jumlah huruf, bukan tinggi teks yang sebenarnya: DataTable menanyakan lebar bawaan selnya, dan LayoutBuilder tidak
    // bisa menjawabnya.
    final panjang = teks.length > 180 || '\n'.allMatches(teks).length > 5;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: panjang
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(teks, maxLines: 6, overflow: TextOverflow.ellipsis),
                  TextButton(onPressed: () => unawaited(_bacaLengkap(j, p, teks)), child: const Text('Baca lengkap')),
                ],
              )
            : Text(teks.isEmpty ? '-' : teks),
      ),
    );
  }

  Widget _ringkasan(List<RingkasanPilihan> semua) {
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Ringkasan pilihan', style: tema.titleSmall),
        const SizedBox(height: Jarak.s2),
        LayoutBuilder(
          builder: (context, batas) {
            final lebar = batas.maxWidth < 420 ? batas.maxWidth : 420.0;
            return Wrap(
              spacing: Jarak.s3,
              runSpacing: Jarak.s3,
              children: [
                for (final r in semua) SizedBox(key: ValueKey('ringkasan-${r.pertanyaan.id}'), width: lebar, child: _kartuRingkasan(r)),
              ],
            );
          },
        ),
        const SizedBox(height: Jarak.s4),
      ],
    );
  }

  Widget _kartuRingkasan(RingkasanPilihan r) {
    final tema = Theme.of(context).textTheme;
    final rata = r.rataRata;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(r.pertanyaan.label, style: tema.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: Jarak.s1),
            Text(
              rata != null
                  ? teksRataRataSkala(rata, r.jumlah)
                  : r.pertanyaan.banyak
                  ? '${r.jumlah} orang menjawab, boleh pilih lebih dari satu'
                  : '${r.jumlah} jawaban',
              style: rata == null ? tema.bodySmall?.copyWith(color: Warna.teksRedup) : tema.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: Jarak.s2),
            for (final h in r.hitungan)
              Padding(
                padding: const EdgeInsets.only(bottom: Jarak.s1),
                child: Row(
                  children: [
                    Expanded(child: Text(h.opsi.label, style: tema.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: Jarak.s2),
                    SizedBox(
                      width: 96,
                      child: LinearProgressIndicator(
                        value: r.jumlah == 0 ? 0 : h.jumlah / r.jumlah,
                        minHeight: 6,
                        borderRadius: Sudut.rPil,
                        color: Warna.tinta600,
                        backgroundColor: Warna.tinta100,
                        semanticsLabel: h.opsi.label,
                      ),
                    ),
                    SizedBox(
                      width: 72,
                      child: Text('${h.jumlah} (${teksPersen(h.jumlah, r.jumlah)})', style: tema.bodySmall, textAlign: TextAlign.end),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tabel(HasilKabar h) {
    // Tentor, fasilitator, dan peserta seminar tidak berkelas.
    final adaKelas = h.jawaban.any((j) => (j.kelas ?? '').isNotEmpty);
    return GulirMendatar(
      child: DataTable(
        // Tinggi baris mengikuti isinya; bawaannya 48 memotong jawaban panjang tanpa tanda.
        dataRowMinHeight: 48,
        dataRowMaxHeight: double.infinity,
        columns: [
          const DataColumn(label: Text('Nama')),
          const DataColumn(label: Text('Peran')),
          if (adaKelas) const DataColumn(label: Text('Kelas')),
          for (final p in _formulir.pertanyaan)
            DataColumn(
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: Text(p.label, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ),
          const DataColumn(label: Text('Dikirim')),
        ],
        rows: [
          for (final j in h.jawaban)
            DataRow(
              cells: [
                DataCell(Text(j.nama.isEmpty ? '(tanpa nama)' : j.nama)),
                DataCell(Text(labelPeranKabar(j.peran))),
                if (adaKelas) DataCell(Text(j.kelas ?? '')),
                for (final p in _formulir.pertanyaan) DataCell(_sel(j, p)),
                DataCell(Text(j.dikirim == null ? '' : formatTanggalSingkat(j.dikirim!))),
              ],
            ),
        ],
      ),
    );
  }

  Widget _orang(Iterable<({String uid, String nama, String? peran, String? kelas})> semua) => Wrap(
    spacing: Jarak.s2,
    runSpacing: Jarak.s2,
    children: [
      for (final o in semua)
        Label(
          [o.nama.isEmpty ? '(tanpa nama)' : o.nama, labelPeranKabar(o.peran), ?o.kelas].where((s) => s.isNotEmpty).join(' · '),
          key: ValueKey('belum-${o.uid}'),
          nada: Nada.info,
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final h = _hasil;
    final galat = _galat;
    final konfirmasi = _formulir.konfirmasiSaja;
    final kosong = [
      for (final j in h?.jawaban ?? const <JawabanHasilKabar>[])
        if (jawabanKosong(_formulir, j.isian)) (uid: j.uid, nama: j.nama, peran: j.peran, kelas: j.kelas),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(konfirmasi ? 'Tanggapan' : 'Hasil formulir', style: tema.titleMedium),
        const SizedBox(height: Jarak.s2),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (h != null)
              Text(
                konfirmasi
                    ? '${h.jumlahJawaban} sudah menanggapi, ${h.belum.length} belum'
                    : '${h.jumlahJawaban} jawaban · ${h.belum.length} belum mengisi',
              ),
            OutlinedButton.icon(onPressed: _memuat ? null : () => unawaited(_muat()), icon: const Icon(Icons.refresh), label: const Text('Muat ulang')),
            if (h != null && (h.jawaban.isNotEmpty || h.belum.isNotEmpty))
              OutlinedButton.icon(onPressed: _memuat || _mengunduh ? null : () => unawaited(_unduh()), icon: const Icon(Icons.download), label: const Text('Unduh CSV')),
          ],
        ),
        const SizedBox(height: Jarak.s3),
        if (galat != null) Padding(padding: const EdgeInsets.only(bottom: Jarak.s3), child: Spanduk(nada: Nada.bahaya, pesan: galat, umumkan: true)),
        if (h == null) ...[
          if (galat == null) const Memuat(pesan: 'Memuat hasil', lambat: false),
        ] else ...[
          if (!_memuat && widget.kabar.jumlahJawaban != _jumlahSaatMuat)
            Padding(
              padding: const EdgeInsets.only(bottom: Jarak.s3),
              child: Spanduk(
                nada: Nada.info,
                pesan: konfirmasi ? 'Ada tanggapan baru.' : 'Ada jawaban baru.',
                aksi: TextButton(onPressed: () => unawaited(_muat()), child: const Text('Muat ulang')),
              ),
            ),
          if (h.terpotong)
            const Padding(
              padding: EdgeInsets.only(bottom: Jarak.s3),
              child: Spanduk(nada: Nada.peringatan, pesan: 'Jawaban atau anggota terlalu banyak; hanya sebagian yang dimuat di sini.'),
            ),
          if (h.jawaban.isEmpty)
            Kosong(
              ikon: Icons.inbox_outlined,
              judul: konfirmasi ? 'Belum ada tanggapan' : 'Belum ada jawaban',
              pesan: konfirmasi ? 'Yang sudah menanggapi tampil di sini.' : 'Jawaban anggota tampil di sini setelah formulir diisi.',
            )
          else ...[
            if (ringkasanPilihanKabar(_formulir, h) case final r when r.isNotEmpty) _ringkasan(r),
            _tabel(h),
          ],
          if (kosong.isNotEmpty) ...[
            const SizedBox(height: Jarak.s4),
            Text('Sudah menanggapi, belum menjawab pertanyaan (${kosong.length})', style: tema.titleSmall),
            const SizedBox(height: Jarak.s2),
            _orang(kosong),
          ],
          const SizedBox(height: Jarak.s4),
          Text('${konfirmasi ? 'Belum menanggapi' : 'Belum mengisi'} (${h.belum.length})', style: tema.titleSmall),
          const SizedBox(height: Jarak.s2),
          if (h.belum.isEmpty)
            Text(
              konfirmasi ? 'Semua penerima sudah menanggapi.' : 'Semua anggota sasaran sudah mengisi.',
              style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
            )
          else
            _orang([for (final b in h.belum) (uid: b.uid, nama: b.nama, peran: b.peran, kelas: b.kelas)]),
        ],
      ],
    );
  }
}

/// Dialog berkas jawaban satu anggota: gambar dipratinjau, PDF diunduh.
class DialogBerkasJawaban extends ConsumerStatefulWidget {
  const DialogBerkasJawaban({
    super.key,
    required this.programId,
    required this.kabarId,
    required this.uid,
    required this.qid,
    required this.judul,
    this.pengirim = '',
  });

  final String programId;
  final String kabarId;
  final String uid;
  final String qid;
  final String judul;

  /// Nama pengirimnya, untuk nama unduhan.
  final String pengirim;

  @override
  ConsumerState<DialogBerkasJawaban> createState() => _DialogBerkasJawabanState();
}

class _DialogBerkasJawabanState extends ConsumerState<DialogBerkasJawaban> {
  late final Future<BerkasKabar> _berkas = ref
      .read(fungsiBimbelProvider)
      .ambilBerkasJawabanKabar(programId: widget.programId, id: widget.kabarId, uid: widget.uid, qid: widget.qid);

  /// Unduhan yang gagal. Tampil di dalam dialog, karena pesan bawah tertutup tirainya.
  String? _galat;

  void _gagal(String pesan) {
    if (mounted) setState(() => _galat = pesan);
  }

  Future<void> _unduh(BerkasKabar b, Uint8List data) async {
    setState(() => _galat = null);
    try {
      await ref.read(pengunduhByteProvider)(namaUnduhBerkas(widget.pengirim, b.nama), data, mime: b.tipe);
    } on UnsupportedError {
      _gagal('Unduh berkas hanya tersedia di versi web.');
    } catch (_) {
      _gagal('Berkas belum bisa diunduh. Coba lagi.');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<BerkasKabar>(
    future: _berkas,
    builder: (context, snap) {
      final b = snap.data;
      final data = b?.bytes;
      final Widget isi;
      if (snap.hasError) {
        isi = Spanduk(nada: Nada.bahaya, pesan: GalatBimbel.dari(snap.error!).pesan);
      } else if (b == null) {
        isi = const Memuat(pesan: 'Memuat berkas', lambat: false);
      } else if (data == null) {
        isi = const Spanduk(nada: Nada.bahaya, pesan: 'Berkas tidak bisa dibaca.');
      } else if (b.gambar) {
        isi = ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 520),
          child: Image.memory(data, fit: BoxFit.contain, semanticLabel: b.nama),
        );
      } else {
        isi = Text('${b.nama} berupa PDF. Unduh untuk membukanya.');
      }
      return AlertDialog(
        title: const Text('Berkas jawaban'),
        content: IsiDialogBergulir(
          lebar: 560,
          galat: _galat,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            // Pertanyaannya bisa 200 huruf: di judul dialog, yang tidak bergulir, ia menghabiskan tinggi layar ponsel.
            children: [
              Text(widget.judul, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: Jarak.s3),
              isi,
            ],
          ),
        ),
        actions: [
          if (b != null && data != null) OutlinedButton.icon(onPressed: () => unawaited(_unduh(b, data)), icon: const Icon(Icons.download), label: const Text('Unduh')),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tutup')),
        ],
      );
    },
  );
}
