import 'package:material_ui/material_ui.dart';

import '../../../data/model.dart';
import '../../../data/olahan_skor.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/umum.dart';
import 'histogram_skor.dart';
import 'teks_olahan.dart';

/// Daftar panjang yang dipotong setelah [batas] baris, dengan tombol untuk menampilkan sisanya.
class _Terpotong extends StatefulWidget {
  const _Terpotong({required this.jumlah, required this.batas, required this.satuan, required this.isi});

  final int jumlah;
  final int batas;
  final String satuan;

  /// Bangun daftar dari [tampil] baris pertama.
  final Widget Function(int tampil) isi;

  @override
  State<_Terpotong> createState() => _TerpotongState();
}

class _TerpotongState extends State<_Terpotong> {
  bool _semua = false;

  @override
  Widget build(BuildContext context) {
    final lebih = widget.jumlah > widget.batas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        widget.isi(_semua || !lebih ? widget.jumlah : widget.batas),
        if (lebih)
          TextButton(
            onPressed: () => setState(() => _semua = !_semua),
            child: Text(_semua ? 'Tampilkan lebih sedikit' : 'Tampilkan semua ${widget.jumlah} ${widget.satuan}'),
          ),
      ],
    );
  }
}

/// Peringatan pemeriksaan otomatis, merah lebih dulu.
class DaftarPeringatan extends StatelessWidget {
  const DaftarPeringatan({super.key, required this.ujian, required this.olahan});

  final Ujian ujian;
  final OlahanSkor olahan;

  @override
  Widget build(BuildContext context) {
    final semua = olahan.peringatan;
    if (semua.isEmpty) return const Text('Pemeriksaan otomatis tidak menemukan masalah.');
    return _Terpotong(
      jumlah: semua.length,
      batas: 6,
      satuan: 'peringatan',
      isi: (tampil) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final p in semua.take(tampil)) _BarisPeringatan(p, letakPeringatan(p, ujian, olahan))],
      ),
    );
  }
}

class _BarisPeringatan extends StatelessWidget {
  const _BarisPeringatan(this.peringatan, this.letak);

  final PeringatanSkor peringatan;
  final String? letak;

  @override
  Widget build(BuildContext context) {
    final nada = peringatan.tingkat.nada;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Jarak.s1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(nada.ikonBawaan, size: 20, color: nada.ikon)),
            const SizedBox(width: Jarak.s2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [peringatan.tingkat.kata, ?letak].join(' · '),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(color: nada.teks),
                  ),
                  Text(peringatan.pesan),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu subtes di pratinjau: baris ringkas yang dibuka untuk melihat sebaran dan angkanya.
class RincianSubtes extends StatelessWidget {
  const RincianSubtes({super.key, required this.ujian, required this.subtes, required this.dariDeveloper});

  final Ujian ujian;
  final SubtesOlahan subtes;
  final bool dariDeveloper;

  @override
  Widget build(BuildContext context) {
    final s = subtes;
    final skor = s.skor;
    final nama = ujian.subtes.where((t) => t.id == s.id).firstOrNull?.nama ?? s.id;
    final tanpaPeserta = [
      for (final x in s.soal)
        if (x.tidakDihitung) x.nomor,
    ];
    return ExpansionTile(
      key: PageStorageKey('olahan-subtes-${s.id}'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: Jarak.s4),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      expandedAlignment: Alignment.centerLeft,
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text(nama),
      subtitle: Text('${s.peserta} peserta · ${skor == null ? 'tanpa skor skala' : 'skor ${formatAngka(skor.min)} sampai ${formatAngka(skor.maks)}'}'),
      children: [
        Text(teksModel(s)),
        if (!s.konvergen) ...[
          const SizedBox(height: Jarak.s2),
          const Text('Perhitungan subtes ini tidak mencapai hasil yang stabil.', style: TextStyle(fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: Jarak.s3),
        Wrap(
          spacing: Jarak.s6,
          runSpacing: Jarak.s3,
          children: [
            _Angka('Peserta', '${s.peserta}', s.lembarKosong == 0 ? null : 'Ditambah ${s.lembarKosong} lembar tanpa jawaban, bernilai 200.'),
            _Angka('Rata-rata jawaban benar', '${formatAngka(s.rataBenar, desimal: 1)} dari ${s.jumlahSoal}', null),
            if (skor != null)
              _Angka('Skor', 'Rata-rata ${formatAngka(skor.rata)}', 'Terendah ${formatAngka(skor.min)}, tertinggi ${formatAngka(skor.maks)}.'),
            if (s.kr20 != null)
              _Angka('Keandalan soal (KR-20)', formatAngka(s.kr20!, desimal: 2), 'Makin dekat ke 1, makin kompak soal-soalnya mengukur hal yang sama.'),
            if (s.galat != null) _Angka('Ketidakpastian skor', '± ${formatAngka(s.galat!)} poin', 'Skor seorang peserta wajar meleset sebesar ini.'),
          ],
        ),
        if (tanpaPeserta.isNotEmpty) ...[
          const SizedBox(height: Jarak.s3),
          Text(
            // Di luar olahan developer, soal tanpa peserta berarti ditambahkan setelah semua peserta memulai.
            dariDeveloper
                ? 'Dianulir: nomor ${tanpaPeserta.join(', ')}. Tidak dihitung di skor.'
                : 'Tidak pernah tampil ke peserta: nomor ${tanpaPeserta.join(', ')}. Tidak dihitung di skor.',
          ),
        ],
        if (skor != null) ...[
          const SizedBox(height: Jarak.s4),
          HistogramSkor(judul: 'Sebaran skor $nama', kotak: skor.histogram),
        ],
      ],
    );
  }
}

/// Satu angka dengan nama di atas dan penjelasan singkat di bawahnya.
class _Angka extends StatelessWidget {
  const _Angka(this.nama, this.nilai, this.penjelasan);

  final String nama;
  final String nilai;
  final String? penjelasan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return MergeSemantics(
      child: SizedBox(
        width: 220,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(nama, style: tema.bodySmall),
            Text(nilai, style: tema.titleSmall),
            if (penjelasan != null) Text(penjelasan!, style: tema.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// Soal yang ditandai pemeriksaan otomatis. Soal yang tidak dihitung (dianulir) tidak ikut: tidak ada lagi yang perlu diperiksa.
class TabelSoalPeriksa extends StatelessWidget {
  const TabelSoalPeriksa({super.key, required this.ujian, required this.olahan});

  final Ujian ujian;
  final OlahanSkor olahan;

  @override
  Widget build(BuildContext context) {
    final soal = [
      for (final tingkat in [TingkatSkor.merah, TingkatSkor.kuning])
        for (final s in olahan.subtes)
          for (final x in s.soal)
            if (x.tanda == tingkat && !x.tidakDihitung) (subtesId: s.id, soal: x),
    ];
    if (soal.isEmpty) return const Text('Tidak ada soal yang ditandai.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Daya beda menunjukkan apakah soal membedakan peserta yang nilainya tinggi dan rendah. Daya beda negatif berarti periksa '
          'kuncinya, belum tentu kuncinya salah.',
        ),
        const SizedBox(height: Jarak.s2),
        _Terpotong(
          jumlah: soal.length,
          batas: 10,
          satuan: 'soal',
          isi: (tampil) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: const WidgetStatePropertyAll(Warna.tintaMuda),
              // Tinggi baris mengikuti teks yang diperbesar.
              dataRowMinHeight: 48,
              dataRowMaxHeight: double.infinity,
              columnSpacing: Jarak.s6,
              horizontalMargin: Jarak.s3,
              columns: const [
                DataColumn(label: Text('Soal')),
                DataColumn(label: Text('Tanda')),
                DataColumn(label: Text('Dijawab benar'), numeric: true),
                DataColumn(label: Text('Daya beda'), numeric: true),
              ],
              rows: [
                for (final (:subtesId, soal: x) in soal.take(tampil))
                  DataRow(
                    cells: [
                      DataCell(Text('${namaPendekSubtes(ujian, subtesId)} nomor ${x.nomor}')),
                      DataCell(Label(x.tanda.kata, nada: x.tanda.nada, ikon: x.tanda.nada.ikonBawaan)),
                      DataCell(Text('${formatAngka(x.benar * 100)}%')),
                      DataCell(Text(x.dayaBeda == null ? '-' : formatAngka(x.dayaBeda!, desimal: 2))),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
