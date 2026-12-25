import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../tema.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'widget_program.dart';

/// Satu bidang pengaturan poin: kunci di `poin`, label, keterangan satu kalimat, rentang, dan bawaan dari kontrak.
class _BidangPoin {
  const _BidangPoin(this.kunci, this.label, this.keterangan, this.min, this.maks, this.bawaan);

  final String kunci;
  final String label;
  final String keterangan;
  final int min;
  final int maks;
  final int bawaan;
}

const List<_BidangPoin> _bidang = [
  _BidangPoin('hadir', 'Poin hadir', 'Poin yang didapat peserta setiap kali absen di kelasnya sendiri.', Kontrak.poinRentangHadirMin, Kontrak.poinRentangHadirMaks, Kontrak.poinBawaanHadir),
  _BidangPoin(
    'lintasKelas',
    'Tambahan lintas kelas',
    'Poin tambahan bila peserta absen di kelas lain, bukan kelasnya sendiri.',
    Kontrak.poinRentangLintasKelasMin,
    Kontrak.poinRentangLintasKelasMaks,
    Kontrak.poinBawaanLintasKelas,
  ),
  _BidangPoin(
    'bonusMaks',
    'Bonus maksimal',
    'Batas bonus yang boleh diberikan fasilitator kepada satu peserta di satu pertemuan.',
    Kontrak.poinRentangBonusMaksMin,
    Kontrak.poinRentangBonusMaksMaks,
    Kontrak.poinBawaanBonusMaks,
  ),
  _BidangPoin(
    'kodeDetik',
    'Pergantian kode QR (detik)',
    'Seberapa sering kode QR di layar fasilitator berganti; makin singkat makin sulit dibagikan.',
    Kontrak.poinRentangKodeDetikMin,
    Kontrak.poinRentangKodeDetikMaks,
    Kontrak.poinBawaanKodeDetik,
  ),
  _BidangPoin(
    'absenMenit',
    'Lama absen terbuka (menit)',
    'Berapa lama absen tetap terbuka sejak dibuka fasilitator.',
    Kontrak.poinRentangAbsenMenitMin,
    Kontrak.poinRentangAbsenMenitMaks,
    Kontrak.poinBawaanAbsenMenit,
  ),
  _BidangPoin('abstrak', 'Poin abstrak', 'Poin yang didapat peserta untuk setiap abstrak yang diterima.', Kontrak.poinRentangAbstrakMin, Kontrak.poinRentangAbstrakMaks, Kontrak.poinBawaanAbstrak),
  _BidangPoin(
    'abstrakHari',
    'Masa abstrak (hari)',
    'Berapa hari setelah pertemuan peserta masih bisa mengirim abstrak; ikut menentukan tanggal berakhir paling awal.',
    Kontrak.poinRentangAbstrakHariMin,
    Kontrak.poinRentangAbstrakHariMaks,
    Kontrak.poinBawaanAbstrakHari,
  ),
];

int _nilaiPoin(PengaturanPoin p, String kunci) => (p.keMap()[kunci] as int?) ?? 0;

/// Langkah "Poin": pengaturan poin kehadiran, kode QR, dan abstrak.
class LangkahPoin extends ConsumerStatefulWidget {
  const LangkahPoin({super.key, required this.konteks});

  final KonteksLangkah konteks;

  @override
  ConsumerState<LangkahPoin> createState() => _LangkahPoinState();
}

class _LangkahPoinState extends ConsumerState<LangkahPoin> {
  late final Map<String, TextEditingController> _kolom;
  bool _berubah = false;
  bool _sibuk = false;

  bool get _aktif => !widget.konteks.bacaSaja && !_sibuk;

  @override
  void initState() {
    super.initState();
    final poin = widget.konteks.program.poin;
    _kolom = {for (final b in _bidang) b.kunci: TextEditingController(text: '${_nilaiPoin(poin, b.kunci)}')};
  }

  @override
  void dispose() {
    for (final c in _kolom.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _tandai() {
    if (_berubah) {
      setState(() {});
      return;
    }
    setState(() => _berubah = true);
    widget.konteks.padaBerubah(true);
  }

  /// Galat satu bidang; null bila sah.
  String? _galat(_BidangPoin b) {
    final n = int.tryParse(_kolom[b.kunci]!.text.trim());
    if (n == null || n < b.min || n > b.maks) return 'Isi angka antara ${b.min} dan ${b.maks}.';
    return null;
  }

  void _bawaan() {
    for (final b in _bidang) {
      _kolom[b.kunci]!.text = '${b.bawaan}';
    }
    _tandai();
  }

  Future<void> _simpan() async {
    final salah = [for (final b in _bidang) if (_galat(b) != null) b.label];
    if (salah.isNotEmpty) {
      tampilkanPesan(context, 'Periksa isian: ${salah.join(', ')}.', galat: true);
      return;
    }
    setState(() => _sibuk = true);
    final hasil = await widget.konteks.simpan({
      'poin': {for (final b in _bidang) b.kunci: int.parse(_kolom[b.kunci]!.text.trim())},
    });
    if (!mounted) return;
    setState(() {
      _sibuk = false;
      if (hasil == null) _berubah = false;
    });
    if (hasil == null) widget.konteks.padaBerubah(false);
  }

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      Lebar(
        maks: 760,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const KepalaLangkah(),
            // Poin disalin saat absen dicatat dan saat abstrak diterima, jadi aturan baru tidak mengubah yang sudah ada (A-216).
            if (widget.konteks.program.status != StatusProgram.draf) ...[
              const Spanduk(
                nada: Nada.info,
                pesan:
                    'Perubahan berlaku untuk kehadiran dan abstrak berikutnya. Poin yang sudah tercatat tidak berubah. Pergantian kode dan lama absen '
                    'dipakai saat absen dibuka berikutnya, sedangkan masa abstrak langsung berlaku untuk semua pertemuan.',
              ),
              const SizedBox(height: Jarak.s4),
            ],
            KartuBagian(
              judul: 'Poin dan absen',
              ikon: Icons.qr_code_2_outlined,
              keterangan: 'Atur berapa poin yang didapat peserta dan bagaimana absen QR berjalan. Nilai bawaan cocok untuk kebanyakan program.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final b in _bidang) ...[
                    KolomAngka(
                      controller: _kolom[b.kunci]!,
                      label: b.label,
                      aktif: _aktif,
                      padaUbah: _tandai,
                      galat: _berubah ? _galat(b) : null,
                      bantuan: '${b.keterangan} (${b.min} sampai ${b.maks}, bawaan ${b.bawaan})',
                    ),
                    const SizedBox(height: Jarak.s4),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(onPressed: _aktif ? _bawaan : null, icon: const Icon(Icons.restart_alt), label: const Text('Kembalikan bawaan')),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Jarak.s5),
            BarisSimpan(berubah: _berubah, sibuk: _sibuk, bacaSaja: widget.konteks.bacaSaja, padaSimpan: _simpan),
            const SizedBox(height: Jarak.s10),
          ],
        ),
      ),
    ],
  );
}
