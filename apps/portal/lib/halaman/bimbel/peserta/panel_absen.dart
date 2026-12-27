import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/riwayat_poin.dart' show keteranganPoinNegatif;
import '../../../util/waktu.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';

// Panel tampilan halaman absen: peringatan peramban, hasil berhasil, dan galat menurut alasannya. Tanpa logika kirim.

const double _sasaranMin = 48;

/// Peringatan untuk peramban dalam aplikasi (Instagram, Facebook, Line, TikTok): login Google sering gagal di sana.
class PeringatanBrowser extends StatelessWidget {
  const PeringatanBrowser({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: Jarak.s4),
    child: Spanduk(
      nada: Nada.sorot,
      ikon: Icons.warning_amber_rounded,
      judul: 'Buka di Chrome atau Safari bila gagal masuk',
      pesan: 'Kamu membuka halaman ini dari dalam aplikasi lain. Masuk dengan Google sering gagal di sini. Salin tautan halaman ini lalu buka di Chrome atau Safari.',
    ),
  );
}

/// Kartu hasil absen: ikon besar dalam lingkaran bernada (sukses atau bahaya), judul, isi, dan baris tombol. Kepalanya di
/// tengah supaya hasil langsung terbaca; isi rata kiri.
class _KartuHasil extends StatelessWidget {
  const _KartuHasil({required this.ikon, required this.nada, required this.judul, required this.children, this.tombol = const []});

  final IconData ikon;
  final Nada nada;
  final String judul;
  final List<Widget> children;
  final List<Widget> tombol;

  @override
  Widget build(BuildContext context) => Card(
    shape: RoundedRectangleBorder(borderRadius: Sudut.rBesar, side: BorderSide(color: nada.garis)),
    child: Padding(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? Jarak.s5 : Jarak.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ExcludeSemantics(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: nada.latar, shape: BoxShape.circle, border: Border.all(color: nada.garis, width: 2)),
                alignment: Alignment.center,
                child: Icon(ikon, size: 40, color: nada.ikon),
              ),
            ),
          ),
          const SizedBox(height: Jarak.s4),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(judul, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
          ),
          const SizedBox(height: Jarak.s2),
          ...children,
          if (tombol.isNotEmpty) ...[
            const SizedBox(height: Jarak.s5),
            Wrap(alignment: WrapAlignment.center, spacing: Jarak.s3, runSpacing: Jarak.s2, children: tombol),
          ],
        ],
      ),
    ),
  );
}

class _BarisFakta extends StatelessWidget {
  const _BarisFakta(this.label, this.nilai);

  final String label;
  final String nilai;

  // Label di kiri dan nilai di kanan bila muat satu baris; bila tidak (layar sempit, teks besar), nilai turun ke bawah label.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Jarak.s1),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: Jarak.s3,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
        Text(nilai, style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.tinta900, fontFeatures: [FontFeature.tabularFigures()])),
      ],
    ),
  );
}

/// Hasil absen yang berhasil (juga untuk `sudahAbsen`, yang dianggap sukses).
class PanelBerhasilAbsen extends StatelessWidget {
  const PanelBerhasilAbsen({super.key, required this.hasil, this.pertemuan, this.padaPeringkat});

  final HasilAbsen hasil;

  /// Nama pertemuan siap tampil (mis. "Penalaran Umum, Fase 1"), bila diketahui.
  final String? pertemuan;

  /// Tombol **Lihat peringkat**; null berarti cukup membuka halaman peringkat.
  final VoidCallback? padaPeringkat;

  @override
  Widget build(BuildContext context) {
    final waktu = hasil.waktu ?? (hasil.sekarangMs == null ? null : DateTime.fromMillisecondsSinceEpoch(hasil.sekarangMs!));
    final tema = Theme.of(context).textTheme;
    return _KartuHasil(
      ikon: Icons.check_rounded,
      nada: Nada.sukses,
      judul: hasil.sudahAbsen ? 'Kamu sudah absen' : 'Absen berhasil',
      tombol: [
        FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')),
        TextButton(style: TextButton.styleFrom(minimumSize: const Size(_sasaranMin, _sasaranMin)), onPressed: padaPeringkat ?? () => context.go(Rute.peringkat), child: const Text('Lihat peringkat')),
      ],
      children: [
        Text(
          hasil.sudahAbsen ? 'Absenmu di pertemuan ini sudah tercatat sebelumnya. Tidak perlu absen lagi.' : 'Absenmu sudah tercatat. Selamat belajar!',
          textAlign: TextAlign.center,
          style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
        ),
        if (pertemuan != null)
          Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: Text(pertemuan!, textAlign: TextAlign.center, style: tema.titleSmall)),
        if (hasil.lintas)
          const Padding(
            padding: EdgeInsets.only(top: Jarak.s3),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: Jarak.s2,
              runSpacing: Jarak.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [Label('Lintas kelas', nada: Nada.info), Text('Kamu absen di kelas lain. Poinnya tetap masuk.', textAlign: TextAlign.center)],
            ),
          ),
        const SizedBox(height: Jarak.s5),
        // Rincian poin dalam kotak tinta muda, angka rata kanan.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s2),
          decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.tinta100)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BarisFakta('Poin dari absen ini', '+${hasil.poin}'),
              if (hasil.totalPoin case final total?) ...[
                _BarisFakta('Total poinmu', formatAngka(math.max(0, total))),
                if (total < 0) Text(keteranganPoinNegatif(total), style: tema.bodySmall),
              ],
              if (hasil.peringkat != null) _BarisFakta('Peringkatmu', '${hasil.peringkat}'),
              if (waktu != null) _BarisFakta('Waktu tercatat', formatTanggalSingkat(waktu)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Hasil absen seminar yang berhasil (juga `sudahAbsen`): jam tercatat, tanpa poin dan peringkat.
class PanelBerhasilAbsenSeminar extends StatelessWidget {
  const PanelBerhasilAbsenSeminar({super.key, required this.hasil, required this.programId, this.judul});

  final HasilAbsen hasil;
  final String programId;

  /// Judul seminar, bila diketahui.
  final String? judul;

  @override
  Widget build(BuildContext context) {
    final waktu = hasil.waktu ?? (hasil.sekarangMs == null ? null : DateTime.fromMillisecondsSinceEpoch(hasil.sekarangMs!));
    final nama = (judul ?? '').trim().isEmpty ? 'seminar ini' : judul!.trim();
    // Yang sudah tercatat bisa ditandai panitia di hari lain, jadi tanggalnya ikut ditulis.
    final jam = waktu == null ? '' : (hasil.sudahAbsen ? ' pada ${formatTanggalSingkat(waktu)}' : ' pukul ${formatJam(waktu)}');
    return _KartuHasil(
      ikon: Icons.check_rounded,
      nada: Nada.sukses,
      judul: hasil.sudahAbsen ? 'Kamu sudah absen' : 'Absen berhasil',
      tombol: [
        FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(_sasaranMin, _sasaranMin)),
          onPressed: () => context.go(Rute.program(programId)),
          child: const Text('Lihat seminar'),
        ),
      ],
      children: [
        Text(
          hasil.sudahAbsen ? 'Kamu sudah tercatat hadir di $nama$jam. Tidak perlu absen lagi.' : 'Kamu tercatat hadir di $nama$jam.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ],
    );
  }
}

/// Galat absen. [dariToken] true bila galat datang dari kiriman otomatis lewat QR; [dalamForm] true bila ditampilkan di
/// atas formulir kode (tombol coba lagi dan pindah ke formulir tidak perlu karena formulirnya sudah ada). [seminar] true
/// untuk absen seminar (kode di layar panitia, bukan fasilitator); [daftarDiTempat] (hanya selama absen seminar dibuka)
/// memunculkan tombol **Daftar di tempat** untuk akun yang belum terdaftar. [keLangkahAbsen] hanya diisi untuk admin yang ditolak di
/// seminar asli yang sedang terbit: yang tidak boleh akunnya, bukan seminarnya.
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
    this.seminar = false,
    this.daftarDiTempat,
    this.keLangkahAbsen,
  });

  final GalatBimbel galat;
  final bool dariToken;
  final bool dalamForm;
  final bool mengirim;
  final bool seminar;

  /// Pindah ke formulir pendaftaran seminar (daftar di tempat).
  final VoidCallback? daftarDiTempat;

  /// Buka langkah Absen di editor seminar (admin).
  final VoidCallback? keLangkahAbsen;

  /// Sisa waktu kunci sementara (alasan `terkunci`); null atau nol berarti sudah boleh mencoba lagi.
  final Duration? sisaKunci;

  /// Kirim ulang dengan masukan yang sama (token QR).
  final VoidCallback? cobaLagi;

  /// Pindah ke formulir kode 6 digit.
  final VoidCallback? bukaForm;

  bool get _akunAdmin => galat.alasan == AlasanAbsen.programTidakAktif && keLangkahAbsen != null;

  bool get _masihTerkunci => sisaKunci != null && sisaKunci! > Duration.zero;

  /// [bacaan]: untuk pembaca layar, dengan sisa waktu kunci per menit supaya tidak diumumkan ulang tiap detik.
  ({String judul, String pesan}) _teks({bool bacaan = false}) {
    final a = galat.alasan;
    final petugas = seminar ? 'panitia' : 'fasilitator';
    switch (a) {
      case AlasanAbsen.absenTutup:
        return seminar
            ? (judul: 'Absen seminar belum dibuka', pesan: 'Absen seminar ini belum dibuka atau sudah ditutup. Tunggu panitia membukanya.')
            : (judul: 'Absen belum dibuka', pesan: '${a!.pesan} Tunggu fasilitator membukanya.');
      case AlasanAbsen.kodeTidakValid:
        return dariToken && !dalamForm
            ? (judul: 'Kode di layar sudah berganti', pesan: 'Pindai ulang kode di layar. Kode berganti tiap sebentar, jadi pindai yang terbaru.')
            : (judul: 'Kode belum cocok', pesan: '${a!.pesan} Periksa angka di layar $petugas.');
      case AlasanAbsen.bukanAnggota:
      case AlasanAbsen.bukanPeserta:
        return (judul: 'Absen hanya untuk peserta', pesan: a!.pesan);
      case AlasanAbsen.belumDapatKelas:
        return (judul: 'Kelasmu belum ditentukan', pesan: a!.pesan);
      case AlasanAbsen.terkunci:
        final sisa = sisaKunci;
        return (
          judul: 'Terlalu banyak percobaan',
          pesan: !_masihTerkunci
              ? 'Waktu tunggu selesai. Kamu bisa mencoba lagi sekarang.'
              : 'Terlalu banyak percobaan. Coba lagi dalam ${bacaan ? '${(sisa!.inMilliseconds / Duration.millisecondsPerMinute).ceil()} menit' : formatHitungMundur(sisa!)}.'
                    '${dalamForm ? ' Kalau $petugas sudah memutar ulang kodenya, ketik kode yang baru lalu tekan Kirim.' : ''}',
        );
      case AlasanAbsen.terlaluBanyak:
        return (
          judul: 'Absen terkunci',
          pesan: seminar ? 'Terlalu banyak percobaan. Minta panitia di lokasi mencatat hadirmu.' : a!.pesan,
        );
      case AlasanAbsen.programTidakAktif:
        return _akunAdmin
            ? (
                judul: 'Akun admin tidak bisa absen',
                pesan:
                    'Absen seminar hanya untuk peserta, dan seminarnya tetap berjalan. Untuk mencoba alurnya, pakai seminar uji coba. '
                    'Untuk mencatat hadir seseorang, buka langkah Absen di editor seminar.',
              )
            : (judul: 'Program sudah tidak aktif', pesan: a!.pesan);
      case AlasanAbsen.abstrakDiterima:
        return (judul: 'Abstrakmu sudah diterima', pesan: a!.pesan);
      case AlasanAbsen.belumDaftar:
        return (
          judul: 'Kamu belum terdaftar di seminar ini',
          pesan: daftarDiTempat != null
              ? 'Kamu masih bisa daftar di tempat selama absen dibuka. Setelah pendaftaranmu terkirim, kamu kembali ke sini untuk absen.'
              : 'Absen seminar hanya untuk pendaftar. Minta bantuan panitia di lokasi.',
        );
      case AlasanAbsen.belumDiterima:
        return (
          judul: 'Pendaftaranmu belum diterima',
          pesan: seminar
              ? a!.pesan
              : 'Panitia belum memutuskan pendaftaranmu di program ini, jadi absenmu belum bisa dicatat. Hubungi panitia atau beri tahu fasilitator kelasmu.',
        );
      case null:
        return (judul: 'Absen belum berhasil', pesan: galat.pesan);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _teks();
    final a = galat.alasan;
    // Poinnya sudah didapat dari abstrak: keterangan biasa, bukan kesalahan.
    final keterangan = a == AlasanAbsen.abstrakDiterima;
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
        a == AlasanAbsen.abstrakDiterima ||
        a == AlasanAbsen.belumDaftar ||
        a == AlasanAbsen.belumDiterima;
    if (a == AlasanAbsen.belumDaftar && daftarDiTempat != null) {
      tombol.add(FilledButton(onPressed: mengirim ? null : daftarDiTempat, child: const Text('Daftar di tempat')));
      tombol.add(TextButton(style: TextButton.styleFrom(minimumSize: const Size(_sasaranMin, _sasaranMin)), onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')));
    } else if (_akunAdmin) {
      tombol.add(FilledButton(onPressed: keLangkahAbsen, child: const Text('Buka langkah Absen')));
      tombol.add(TextButton(style: TextButton.styleFrom(minimumSize: const Size(_sasaranMin, _sasaranMin)), onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')));
    } else if (tampilBeranda) {
      tombol.add(FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Ke beranda')));
      if (a == AlasanAbsen.bukanAnggota || a == AlasanAbsen.bukanPeserta || a == AlasanAbsen.programTidakAktif) {
        tombol.add(OutlinedButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program')));
      }
    }
    if (dalamForm) {
      return Padding(
        padding: const EdgeInsets.only(bottom: Jarak.s3),
        child: Spanduk(
          nada: keterangan ? Nada.info : Nada.bahaya,
          umumkan: true,
          judul: t.judul,
          pesan: t.pesan,
          bacaanPesan: _teks(bacaan: true).pesan,
          aksi: tombol.isEmpty
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: Jarak.s1),
                  child: Wrap(spacing: Jarak.s3, runSpacing: Jarak.s2, children: tombol),
                ),
        ),
      );
    }
    return _KartuHasil(
      ikon: keterangan ? Icons.info_outline : Icons.priority_high_rounded,
      nada: keterangan ? Nada.info : Nada.bahaya,
      judul: t.judul,
      tombol: tombol,
      children: [Text(t.pesan, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup))],
    );
  }
}

/// Satu pilihan pertemuan pada formulir kode (tampak seperti tombol radio, tetapi seluruh baris bisa disentuh).
class PilihanPertemuan extends StatelessWidget {
  const PilihanPertemuan({super.key, required this.judul, required this.keterangan, required this.terpilih, required this.onPilih});

  final String judul;
  final String keterangan;
  final bool terpilih;
  final VoidCallback? onPilih;

  // Hanya isi InkWell yang disembunyikan (labelnya sudah menyebutnya), supaya aksi ketuk dan tanda fokusnya tetap ada: tanpa itu
  // pembaca layar, kontrol suara, dan Switch Access tidak bisa memilih.
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    selected: terpilih,
    inMutuallyExclusiveGroup: true,
    label: '$judul. $keterangan',
    child: Padding(
      padding: const EdgeInsets.only(top: Jarak.s2),
      // Pilihan berbingkai; yang terpilih berlatar tinta muda dan berbingkai tegas, selain tanda radio yang terisi.
      child: Material(
        color: terpilih ? Warna.tinta50 : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: Sudut.rSedang,
          side: BorderSide(color: terpilih ? Warna.tinta600 : Warna.tinta100, width: terpilih ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: Sudut.rSedang,
          onTap: onPilih,
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _sasaranMin),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Jarak.s3, horizontal: Jarak.s3),
                child: Row(
                  children: [
                    Icon(terpilih ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: Warna.tinta600),
                    const SizedBox(width: Jarak.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(judul, style: Theme.of(context).textTheme.titleSmall),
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
      ),
    ),
  );
}
