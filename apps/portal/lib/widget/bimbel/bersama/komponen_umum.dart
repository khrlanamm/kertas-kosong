import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../tema.dart';
import '../../../util/bimbel/jendela_meet.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/waktu.dart';
import '../../umum.dart';
import 'provider_bersama.dart';

// Komponen kecil yang dipakai bersama oleh layar jadwal, perpustakaan, pertemuan, dan peringkat.

/// Tinggi sasaran sentuh minimum (dp).
const double sasaranSentuh = 48;

/// Susunan filter yang menyesuaikan lebar: berjajar bila muat, bertumpuk bila sempit atau teks besar.
///
/// [rapat]: di ponsel (lebar di bawah 600) dua filter sebaris walau tiap kolom di bawah lebar minimum, supaya empat filter
/// pendek (kelompok, mapel, kelas, fase) tidak memakan separuh layar. Teks diperbesar tetap bertumpuk.
///
/// [lebarMin]: lebar terkecil satu kolom. Naikkan bila nilai filternya panjang, supaya terbaca utuh.
class BarisFilter extends StatelessWidget {
  const BarisFilter({super.key, required this.anak, this.rapat = false, this.lebarMin = 220});

  final List<Widget> anak;
  final bool rapat;
  final double lebarMin;

  static const double _jarak = 12;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final maks = c.maxWidth.isFinite ? c.maxWidth : 600.0;
      final teksBesar = MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;
      final duaDiPonsel = rapat && maks < 600 && maks >= 300 && !teksBesar && anak.length > 1;
      var kolom = duaDiPonsel ? 2 : ((maks + _jarak) / (lebarMin + _jarak)).floor().clamp(1, anak.isEmpty ? 1 : anak.length).toInt();
      // Jangan sisakan satu filter sendirian di baris terakhir: 4 filter tampil 2 + 2, bukan 3 + 1.
      if (kolom > 2 && anak.length % kolom == 1) kolom--;
      final lebar = (maks - _jarak * (kolom - 1)) / kolom;
      return Wrap(
        spacing: _jarak,
        runSpacing: _jarak,
        children: [for (final a in anak) SizedBox(width: lebar, child: a)],
      );
    },
  );
}

/// Pilihan satu nilai dari daftar (kelas, mapel, fase). [opsi] berisi pasangan nilai dan teks.
class DropdownFilter<T> extends StatelessWidget {
  const DropdownFilter({super.key, required this.label, required this.nilai, required this.opsi, required this.padaUbah});

  final String label;
  final T nilai;
  final List<(T, String)> opsi;
  final ValueChanged<T> padaUbah;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    style: Theme.of(context).textTheme.bodyLarge,
    key: ValueKey(nilai),
    initialValue: nilai,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final o in opsi) DropdownMenuItem<T>(value: o.$1, child: Text(o.$2, maxLines: 1, overflow: TextOverflow.ellipsis)),
    ],
    onChanged: (v) {
      if (v != null) padaUbah(v);
    },
  );
}

/// Galat kecil untuk satu bagian layar yang gagal dimuat padahal layarnya masih berguna (tautan Meet, daftar slot): ikon,
/// kalimat, dan tombol "Coba lagi" yang harus membaca ulang SUMBER datanya (`ref.invalidate` provider streamnya, bukan
/// provider turunan). Berbeda dari `PesanGalat` yang memenuhi layar. Galat dibedakan dari "kosong": bagian yang gagal tidak
/// boleh tampil seperti bagian yang memang tidak punya isi.
class GalatSebaris extends StatelessWidget {
  const GalatSebaris(this.pesan, {super.key, required this.ulangi});

  final String pesan;
  final VoidCallback ulangi;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const ExcludeSemantics(child: Icon(Icons.error_outline, size: 18, color: Warna.salah)),
        Text(pesan, style: const TextStyle(color: Warna.teks)),
        TextButton(onPressed: ulangi, style: TextButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)), child: const Text('Coba lagi')),
      ],
    ),
  );
}

/// Judul bagian layar (ditandai sebagai judul untuk pembaca layar).
class JudulBagian extends StatelessWidget {
  const JudulBagian(this.teks, {super.key, this.ikon, this.keterangan});

  final String teks;
  final IconData? ikon;
  final String? keterangan;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (ikon != null) ...[
              UbinIkon(ikon!),
              const SizedBox(width: Jarak.s3),
            ],
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: ikon != null ? 4 : 0),
                child: Text(teks, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
      if (keterangan != null) ...[
        const SizedBox(height: 2),
        Text(keterangan!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup)),
      ],
    ],
  );
}

// ---------------------------------------------------------------------------------------------
// Waktu dan status

/// Rentang tanggal fase untuk judul bagian, mis. "1 Maret 2027 sampai 14 Maret 2027"; kosong bila tanggal tidak sah.
String rentangFase(Fase f) {
  final a = f.awal;
  final b = f.batasPertemuan;
  if (a == null || b == null) return '';
  final akhir = b.subtract(const Duration(days: 1));
  return '${formatTanggal(a)} sampai ${formatTanggal(akhir)}';
}

/// Waktu pertemuan: "Senin, 15 Maret 2027, 10.00 sampai 11.30 WIB", atau "Jadwal belum ditentukan".
String teksWaktuPertemuan(Pertemuan p) {
  final a = p.mulai;
  if (a == null) return 'Jadwal belum ditentukan';
  final b = p.selesai;
  return b == null ? formatTanggalJam(a) : formatRentang(a, b);
}

/// Judul pertemuan untuk daftar: judul bila ada, selain itu "Mapel, Kelas X".
String judulPertemuan(ProgramBimbel program, Pertemuan p) {
  final j = p.judul.trim();
  return j.isNotEmpty ? j : '${program.namaMapel(p.mapel)} - Kelas ${p.kelas}';
}

/// Pertemuan untuk nama tombolnya bagi pembaca layar, mis. "Penalaran Umum, Kelas A, Fase 1". Judul buatan panitia bisa sama di dua
/// kelas, jadi tidak dipakai.
String namaPertemuanLengkap(ProgramBimbel program, Pertemuan p) => '${program.namaMapel(p.mapel)}, Kelas ${p.kelas}, Fase ${p.fase}';

/// Keadaan pertemuan untuk tampilan. `berlangsung` adalah terjadwal yang sudah dimulai tetapi belum selesai.
enum StatusTampil {
  belumDijadwalkan('Belum dijadwalkan', Icons.event_busy_outlined, Warna.teksRedup),
  terjadwal('Terjadwal', Icons.schedule, Warna.tinta),
  berlangsung('Sedang berlangsung', Icons.play_circle_outline, Warna.benar),
  absenTerbuka('Absen terbuka', Icons.how_to_reg_outlined, Warna.benar),
  selesai('Selesai', Icons.check_circle_outline, Warna.tinta800);

  const StatusTampil(this.label, this.ikon, this.warna);

  final String label;
  final IconData ikon;
  final Color warna;
}

/// Dengan [programAktif] false, absen yang masih terbuka tidak disebut terbuka: server menolak absen di program yang sudah berakhir.
StatusTampil statusTampil(Pertemuan p, DateTime sekarang, {bool programAktif = true}) {
  final mulai = p.mulai;
  if (mulai == null) return StatusTampil.belumDijadwalkan;
  if (programAktif && p.absenTerbuka(sekarang)) return StatusTampil.absenTerbuka;
  if (pertemuanSelesai(p, sekarang)) return StatusTampil.selesai;
  return sekarang.isBefore(mulai) ? StatusTampil.terjadwal : StatusTampil.berlangsung;
}

/// Pertemuan sudah selesai menurut jam: lewat `selesai` (atau status selesai).
bool pertemuanSelesai(Pertemuan p, DateTime sekarang) {
  final akhir = p.selesai;
  return akhir != null && !sekarang.isBefore(akhir);
}

/// Label status dengan ikon dan teks (tidak mengandalkan warna saja).
class LabelStatusPertemuan extends StatelessWidget {
  const LabelStatusPertemuan(this.status, {super.key});

  final StatusTampil status;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Status: ${status.label}',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: Jarak.s2, vertical: Jarak.s1),
      decoration: BoxDecoration(
        color: Color.alphaBlend(status.warna.withValues(alpha: 0.08), Colors.white),
        borderRadius: Sudut.rPil,
        border: Border.all(color: status.warna.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.ikon, size: 16, color: status.warna),
          const SizedBox(width: Jarak.s1),
          Flexible(
            child: Text(
              status.label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: status.warna, fontWeight: FontWeight.w600, letterSpacing: 0),
            ),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------------------------
// Meet

/// Apakah tombol Meet boleh dipakai pada suatu waktu.
enum AksesMeet { tidakDijadwalkan, tautanKosong, belumDibuka, aktif, selesai }

/// Keadaan tombol Meet. Tautan harus lolos `tautanMeetValid`. Jendela waktunya dari `jendelaMeet` (util/bimbel/jendela_meet.dart),
/// aturan yang sama dengan beranda peserta: aktif dari 15 menit sebelum `mulai` sampai `selesai` (tidak termasuk), tidak peduli
/// absen dibuka lagi atau tidak.
AksesMeet aksesMeet(Pertemuan p, Meet? meet, DateTime sekarang) {
  final jendela = jendelaMeet(p, sekarang);
  // Pertemuan yang sudah selesai tidak memerlukan tautan lagi, jadi "belum diisi" hanya untuk yang belum selesai.
  final masihPerlu = jendela != JendelaMeet.tanpaJadwal && jendela != JendelaMeet.selesai;
  if (masihPerlu && (meet == null || !meet.ada || !tautanMeetValid(meet.tautan))) return AksesMeet.tautanKosong;
  return switch (jendela) {
    JendelaMeet.tanpaJadwal => AksesMeet.tidakDijadwalkan,
    JendelaMeet.belumDibuka => AksesMeet.belumDibuka,
    JendelaMeet.terbuka => AksesMeet.aktif,
    JendelaMeet.selesai => AksesMeet.selesai,
  };
}

/// Nama layanan rapat [tautan] untuk tombolnya: tautan Meet pertemuan boleh Google Meet atau Zoom. Yang belum terbaca disebut
/// Google Meet, layanan yang biasa dipakai.
String namaRapat(String? tautan) {
  final host = hostDari(tautan) ?? '';
  return host == Kontrak.hostRekamanZoom || host.endsWith('.${Kontrak.hostRekamanZoom}') ? 'Zoom' : 'Google Meet';
}

/// Tombol Meet. Pemanggil hanya memasangnya untuk anggota diterima dan admin.
class TombolMeet extends ConsumerWidget {
  const TombolMeet({super.key, required this.pertemuan, required this.meet, required this.sekarang});

  final Pertemuan pertemuan;
  final Meet? meet;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    switch (aksesMeet(pertemuan, meet, sekarang)) {
      case AksesMeet.tidakDijadwalkan:
      case AksesMeet.selesai:
        return const SizedBox.shrink();
      case AksesMeet.tautanKosong:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.videocam_off_outlined, size: 18, color: Warna.teksRedup),
              SizedBox(width: 6),
              Flexible(child: Text('Tautan Meet belum diisi', style: TextStyle(color: Warna.teks))),
            ],
          ),
        );
      case AksesMeet.belumDibuka:
        final buka = awalMeet(pertemuan)!;
        return OutlinedButton.icon(
          onPressed: null,
          icon: const Icon(Icons.videocam_outlined),
          label: Text('${namaRapat(meet?.tautan) == 'Zoom' ? 'Zoom' : 'Meet'} aktif pukul ${formatJam(buka)}'),
        );
      case AksesMeet.aktif:
        return FilledButton.icon(
          onPressed: () async {
            try {
              await ref.read(pembukaTautanProvider)(meet!.tautan);
            } catch (_) {
              if (context.mounted) tampilkanPesan(context, 'Tautan Meet tidak bisa dibuka. Coba lagi.', galat: true);
            }
          },
          icon: const Icon(Icons.videocam),
          label: Text('Buka ${namaRapat(meet!.tautan)}'),
        );
    }
  }
}

// ---------------------------------------------------------------------------------------------
// Rekaman dan tautan luar

/// Ikon dan nama platform rekaman dari nama host tautan.
({IconData ikon, String nama}) platformRekaman(String url) {
  final host = hostDari(url) ?? '';
  if (host == 'youtu.be' || host == 'youtube.com' || host.endsWith('.youtube.com')) return (ikon: Icons.smart_display_outlined, nama: 'YouTube');
  if (host == 'drive.google.com') return (ikon: Icons.folder_open_outlined, nama: 'Google Drive');
  if (host == Kontrak.hostRekamanZoom || host.endsWith('.${Kontrak.hostRekamanZoom}')) return (ikon: Icons.videocam_outlined, nama: 'Zoom');
  return (ikon: Icons.link, nama: host.isEmpty ? 'Tautan' : host);
}

/// Tombol rekaman: membuka tautan di tab baru. Tautan kosong atau tidak lolos `tautanRekamanValid` tampil sebagai
/// "Rekaman belum tersedia" (bila [tampilkanKosong]).
class TombolRekaman extends ConsumerWidget {
  const TombolRekaman({super.key, required this.url, this.tampilkanKosong = true, this.untuk});

  final String url;
  final bool tampilkanKosong;

  /// Pertemuannya, untuk pembaca layar di daftar yang memuat beberapa rekaman (lihat [namaPertemuanLengkap]).
  final String? untuk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (url.isEmpty || !tautanRekamanValid(url)) {
      if (!tampilkanKosong) return const SizedBox.shrink();
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.videocam_off_outlined, size: 18, color: Warna.teksRedup),
            SizedBox(width: 6),
            Flexible(child: Text('Rekaman belum tersedia', style: TextStyle(color: Warna.teks))),
          ],
        ),
      );
    }
    final p = platformRekaman(url);
    return OutlinedButton.icon(
      onPressed: () async {
        try {
          await ref.read(pembukaTautanProvider)(url);
        } catch (_) {
          if (context.mounted) tampilkanPesan(context, 'Rekaman tidak bisa dibuka. Coba lagi.', galat: true);
        }
      },
      icon: Icon(p.ikon),
      label: Text('Tonton rekaman (${p.nama})', semanticsLabel: untuk == null ? null : 'Tonton rekaman (${p.nama}), $untuk'),
    );
  }
}

/// Jalankan [buka] (membuka tab baru) sesudah alamatnya diminta ke server. Browser bisa menahan tab yang dibuka sesudah menunggu,
/// terutama Safari di iPhone, dan tidak memberi tahu; "Buka lagi" adalah ketukan baru yang selalu diizinkan. [benda] = yang dibuka.
void bukaDenganCadangan(BuildContext context, Future<bool> Function() buka, {String benda = 'Berkas'}) {
  void coba() => unawaited(buka().catchError((Object _) => false));
  coba();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('$benda dibuka di tab baru. Bila tidak terbuka, tekan Buka lagi.'),
        duration: const Duration(seconds: 10),
        // SnackBar beraksi bawaannya menetap sampai ditutup, dan ikut ke semua halaman.
        persist: false,
        action: SnackBarAction(label: 'Buka lagi', onPressed: coba),
      ),
    );
}

/// Buka tautan luar (materi, abstrak) setelah memberi peringatan dengan nama host. Tautan yang tidak lolos pemeriksaan
/// bentuk dasar tidak dibuka.
Future<void> bukaTautanLuar(BuildContext context, WidgetRef ref, String url) async {
  final host = hostDari(url);
  if (host == null) {
    tampilkanPesan(context, 'Tautan ini tidak valid sehingga tidak dibuka.', galat: true);
    return;
  }
  final lanjut = await konfirmasi(
    context,
    judul: 'Buka situs di luar portal?',
    isi: 'Kamu akan membuka $host di tab baru. Situs ini bukan bagian dari portal, jadi jangan masukkan kata sandi atau data pribadi kecuali kamu mengenal pemiliknya.',
    ya: 'Buka',
  );
  if (!lanjut) return;
  try {
    await ref.read(pembukaTautanProvider)(url);
  } catch (_) {
    if (context.mounted) tampilkanPesan(context, 'Tautan tidak bisa dibuka. Coba lagi.', galat: true);
  }
}
