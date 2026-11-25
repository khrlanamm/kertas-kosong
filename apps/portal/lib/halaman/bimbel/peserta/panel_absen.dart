import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/umum.dart';

// Panel tampilan halaman absen: peringatan peramban, hasil berhasil, dan galat menurut alasannya. Tanpa logika kirim.

const double _sasaranMin = 48;

/// Peringatan untuk peramban dalam aplikasi (Instagram, Facebook, Line, TikTok): login Google sering gagal di sana.
class PeringatanBrowser extends StatelessWidget {
  const PeringatanBrowser({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Card(
      color: const Color(0xFFFFF7E0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ExcludeSemantics(child: Icon(Icons.warning_amber_rounded, color: Warna.raguTeks)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Buka di Chrome/Safari bila login gagal', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: Warna.tintaTua)),
                  const SizedBox(height: 4),
                  const Text(
                    'Kamu membuka halaman ini dari dalam aplikasi lain. Login sering gagal di sini. Salin tautan halaman ini lalu buka di Chrome atau Safari.',
                    style: TextStyle(color: Warna.tintaTua),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Kartu berjudul dengan ikon besar di atas, pesan, dan baris tombol.
class _KartuHasil extends StatelessWidget {
  const _KartuHasil({required this.ikon, required this.warna, required this.judul, required this.children});

  final IconData ikon;
  final Color warna;
  final String judul;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(ikon, size: 44, color: warna)),
          const SizedBox(height: 8),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(judul, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}

class _BarisFakta extends StatelessWidget {
  const _BarisFakta(this.label, this.nilai);

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 4, child: Text(label)),
        const SizedBox(width: 8),
        Expanded(
          flex: 5,
          child: Text(nilai, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
}

/// Hasil absen yang berhasil (juga untuk `sudahAbsen`, yang dianggap sukses).
class PanelBerhasilAbsen extends StatelessWidget {
  const PanelBerhasilAbsen({super.key, required this.hasil, this.pertemuan});

  final HasilAbsen hasil;

  /// Nama pertemuan siap tampil (mis. "Penalaran Umum, Fase 1"), bila diketahui.
  final String? pertemuan;

  @override
  Widget build(BuildContext context) {
    final waktu = hasil.waktu ?? (hasil.sekarangMs == null ? null : DateTime.fromMillisecondsSinceEpoch(hasil.sekarangMs!));
    return _KartuHasil(
      ikon: Icons.check_circle,
      warna: Warna.benar,
      judul: hasil.sudahAbsen ? 'Kamu sudah absen' : 'Absen berhasil',
      children: [
        Text(hasil.sudahAbsen ? 'Absenmu di pertemuan ini sudah tercatat sebelumnya. Tidak perlu absen lagi.' : 'Absenmu sudah tercatat. Selamat belajar!'),
        if (pertemuan != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(pertemuan!, style: const TextStyle(fontWeight: FontWeight.w600))),
        if (hasil.lintas)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [Label('lintas kelas'), Text('Kamu absen di kelas lain. Poinnya tetap masuk.')],
            ),
          ),
        const Divider(height: 28),
        _BarisFakta('Poin dari absen ini', '+${hasil.poin}'),
        if (hasil.totalPoin != null) _BarisFakta('Total poinmu', formatAngka(hasil.totalPoin! < 0 ? 0 : hasil.totalPoin!)),
        if (hasil.peringkat != null) _BarisFakta('Peringkatmu', '${hasil.peringkat}'),
        if (waktu != null) _BarisFakta('Waktu tercatat', formatTanggalSingkat(waktu)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')),
            TextButton(style: TextButton.styleFrom(minimumSize: const Size(_sasaranMin, _sasaranMin)), onPressed: () => context.go(Rute.peringkat), child: const Text('Lihat peringkat')),
          ],
        ),
      ],
    );
  }
}

/// Galat absen. [dariToken] true bila galat datang dari kiriman otomatis lewat QR; [dalamForm] true bila ditampilkan di
/// atas formulir kode (tombol coba lagi dan pindah ke formulir tidak perlu karena formulirnya sudah ada).
class PanelGalatAbsen extends StatelessWidget {
  const PanelGalatAbsen({
    super.key,
    required this.galat,
    required this.dariToken,
    required this.dalamForm,
    required this.mengirim,
    this.sisaKunci,
    this.cobaLagi,
    this.bukaForm,
  });

  final GalatBimbel galat;
  final bool dariToken;
  final bool dalamForm;
  final bool mengirim;

  /// Sisa waktu kunci sementara (alasan `terkunci`); null atau nol berarti sudah boleh mencoba lagi.
  final Duration? sisaKunci;

  /// Kirim ulang dengan masukan yang sama (token QR).
  final VoidCallback? cobaLagi;

  /// Pindah ke formulir kode 6 digit.
  final VoidCallback? bukaForm;

  bool get _masihTerkunci => sisaKunci != null && sisaKunci! > Duration.zero;

  ({String judul, String pesan}) _teks() {
    final a = galat.alasan;
    switch (a) {
      case AlasanAbsen.absenTutup:
        return (judul: 'Absensi belum dibuka', pesan: '${a!.pesan} Tunggu fasilitator membukanya.');
      case AlasanAbsen.kodeTidakValid:
        return dariToken && !dalamForm
            ? (judul: 'Kode di layar sudah berganti', pesan: 'Pindai ulang kode di layar. Kode berganti tiap sebentar, jadi pindai yang terbaru.')
            : (judul: 'Kode belum cocok', pesan: '${a!.pesan} Periksa angka di layar fasilitator.');
      case AlasanAbsen.bukanAnggota:
      case AlasanAbsen.bukanPeserta:
        return (judul: 'Absen hanya untuk peserta', pesan: a!.pesan);
      case AlasanAbsen.belumDapatKelas:
        return (judul: 'Kelasmu belum ditentukan', pesan: a!.pesan);
      case AlasanAbsen.terkunci:
        final sisa = sisaKunci;
        return (
          judul: 'Terlalu banyak percobaan',
          pesan: _masihTerkunci ? 'Terlalu banyak percobaan. Coba lagi dalam ${formatHitungMundur(sisa!)}.' : 'Waktu tunggu selesai. Kamu bisa mencoba lagi sekarang.',
        );
      case AlasanAbsen.terlaluBanyak:
        return (judul: 'Absen terkunci', pesan: a!.pesan);
      case AlasanAbsen.programTidakAktif:
        return (judul: 'Program sudah tidak aktif', pesan: a!.pesan);
      case AlasanAbsen.abstrakDiterima:
        return (judul: 'Abstrakmu sudah diterima', pesan: a!.pesan);
      case null:
        return (judul: 'Absen belum berhasil', pesan: galat.pesan);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _teks();
    final a = galat.alasan;
    final tombol = <Widget>[];
    final bisaUlang = a == null || a == AlasanAbsen.absenTutup || a == AlasanAbsen.terkunci;
    if (!dalamForm && bisaUlang && cobaLagi != null) {
      tombol.add(OutlinedButton(onPressed: mengirim || _masihTerkunci ? null : cobaLagi, child: const Text('Coba lagi')));
    }
    if (!dalamForm && a == AlasanAbsen.kodeTidakValid && bukaForm != null) {
      tombol.add(FilledButton(onPressed: bukaForm, child: const Text('Masukkan kode 6 digit')));
    }
    if (!dalamForm && (a == null || a == AlasanAbsen.absenTutup || a == AlasanAbsen.terkunci) && bukaForm != null) {
      tombol.add(TextButton(style: TextButton.styleFrom(minimumSize: const Size(_sasaranMin, _sasaranMin)), onPressed: bukaForm, child: const Text('Masukkan kode 6 digit')));
    }
    final tampilBeranda = a == AlasanAbsen.bukanAnggota ||
        a == AlasanAbsen.bukanPeserta ||
        a == AlasanAbsen.belumDapatKelas ||
        a == AlasanAbsen.terlaluBanyak ||
        a == AlasanAbsen.programTidakAktif ||
        a == AlasanAbsen.abstrakDiterima;
    if (tampilBeranda) {
      tombol.add(FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')));
      if (a == AlasanAbsen.bukanAnggota || a == AlasanAbsen.bukanPeserta || a == AlasanAbsen.programTidakAktif) {
        tombol.add(OutlinedButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program')));
      }
    }
    final isi = [
      Text(t.pesan),
      if (tombol.isNotEmpty) ...[const SizedBox(height: 16), Wrap(spacing: 12, runSpacing: 8, children: tombol)],
    ];
    if (dalamForm) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DecoratedBox(
          decoration: BoxDecoration(color: Warna.salah.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: Warna.salah)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ExcludeSemantics(child: Icon(Icons.error_outline, color: Warna.salah)),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(t.judul, style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 2), ...isi],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return _KartuHasil(ikon: Icons.error_outline, warna: Warna.salah, judul: t.judul, children: isi);
  }
}

/// Satu pilihan pertemuan pada formulir kode (tampak seperti tombol radio, tetapi seluruh baris bisa disentuh).
class PilihanPertemuan extends StatelessWidget {
  const PilihanPertemuan({super.key, required this.judul, required this.keterangan, required this.terpilih, required this.onPilih});

  final String judul;
  final String keterangan;
  final bool terpilih;
  final VoidCallback? onPilih;

  // `ExcludeSemantics` membuang semantik InkWell di bawahnya, termasuk aksi ketuknya (supaya label tidak terbaca ganda), jadi
  // pembungkus ini wajib memasang `onTap` sendiri. Tanpa itu pembaca layar, kontrol suara, dan Switch Access tidak bisa memilih.
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: terpilih,
    inMutuallyExclusiveGroup: true,
    label: '$judul. $keterangan',
    onTap: onPilih,
    child: ExcludeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPilih,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _sasaranMin),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Row(
              children: [
                Icon(terpilih ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: Warna.tinta),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(judul, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(keterangan, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
