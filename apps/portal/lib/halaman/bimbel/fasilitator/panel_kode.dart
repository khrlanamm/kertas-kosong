import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/providers_bimbel.dart' show detakDetikProvider, jamServerProvider;
import '../../../tema.dart';
import '../../../util/bimbel/url_absen.dart';
import '../../../widget/bimbel/kode_qr.dart';
import 'logika_kode.dart';
import 'penyedia_fasilitator.dart';

/// Jarak dalam kartu kode di sekeliling QR (zona tenang QR sendiri sudah putih, jadi ruang kosongnya tetap lega).
const double padKartuKode = Jarak.s4;

/// Lebar kartu kode untuk QR bersisi [ukuranQr]: QR, jarak dalam, dan garis kartu.
double lebarKartuKode(double ukuranQr) => ukuranQr + 2 * padKartuKode + 2;

/// Lebar kolom kode di samping QR (tata letak mendatar), tersempit dan terlebar.
const double _kolomKodeTersempit = 280;
const double _kolomKodeTerlebar = 520;

/// Layar bersama yang lebih lebar daripada tingginya (laptop, proyektor, ponsel lanskap): kode di samping QR, supaya QR bisa
/// setinggi layar dan keduanya terlihat tanpa menggulir.
bool layarBersamaMendatar(BoxConstraints box) => box.maxWidth >= 600 && box.maxWidth > box.maxHeight;

/// Sisi QR layar bersama mendatar: sebesar mungkin, karena peserta memindainya dari kursi belakang. Disisakan ruang untuk judul,
/// kolom kode, dan [bawah] (mis. jumlah hadir).
double ukuranQrMendatar(BoxConstraints box, {double bawah = 0}) =>
    math.min(box.maxHeight - 130 - bawah, box.maxWidth - 2 * Jarak.s4 - lebarKartuKode(0) - Jarak.s5 - _kolomKodeTersempit).clamp(150.0, 900.0);

/// Lebar kolom kode di samping QR bersisi [ukuranQr]. Angka kodenya ikut membesar bersama kolom ini.
double lebarKolomKode(BoxConstraints box, double ukuranQr) =>
    math.min(box.maxWidth - 2 * Jarak.s4 - lebarKartuKode(ukuranQr) - Jarak.s5, ukuranQr * 1.1).clamp(_kolomKodeTersempit, _kolomKodeTerlebar);

/// Sisi QR layar bersama tegak (ponsel dan tablet): selebar layar. Di jendela yang hampir persegi menurut tingginya, supaya kode
/// dan hitung mundur di bawah QR tidak terdorong keluar layar.
double ukuranQrTegak(BoxConstraints box, {double bawah = 0}) =>
    math.min(box.maxWidth - 2 * Jarak.s4 - lebarKartuKode(0), math.max(300.0, box.maxHeight - 390 - bawah)).clamp(180.0, 480.0);

/// Kartu putih bersudut lebar tempat QR, kode, dan keadaan memuat tampil, supaya ukurannya tidak melompat.
class KartuKode extends StatelessWidget {
  const KartuKode({super.key, required this.ukuranQr, required this.child, this.lebarKolom});

  final double ukuranQr;

  /// Lebar kolom kode di samping QR; null berarti kodenya di bawah QR.
  final double? lebarKolom;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: lebarKartuKode(ukuranQr) + (lebarKolom == null ? 0 : Jarak.s5 + lebarKolom!),
    padding: const EdgeInsets.all(padKartuKode),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(Sudut.tiket),
      border: Border.all(color: Warna.tinta100),
    ),
    child: child,
  );
}

/// QR besar, kode 6 digit sangat besar, dan hitung mundur sampai kode berganti, dalam satu kartu. Berputar sendiri menurut
/// jam server tiap detik tanpa memanggil server; daftar kodenya diambil layar induk. Tidak memuat nama atau data peserta, jadi
/// aman dibagikan lewat Meet.
class PanelKode extends ConsumerWidget {
  const PanelKode({super.key, required this.programId, this.pertemuanId, required this.kode, required this.ukuranQr, this.lebarKolom, this.peringatan});

  final String programId;

  /// Pertemuan bimbel; null untuk absen seminar (URL QR tanpa `s`).
  final String? pertemuanId;
  final KodeAbsen kode;

  /// Sisi kotak QR (piksel logis).
  final double ukuranQr;

  /// Lebar kolom kode di samping QR; null menaruh kodenya di bawah QR.
  final double? lebarKolom;

  /// Tampil di bawah kode dan hitung mundurnya, supaya tidak menggeser QR maupun kodenya.
  final Widget? peringatan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Detak tiap detik hanya membangun ulang panel ini, bukan seluruh layar.
    final sekarang = ref.watch(detakDetikProvider).value ?? ref.read(jamServerProvider).sekarang();
    final tampil = tampilanKode(kode, sekarang.millisecondsSinceEpoch);
    final tema = Theme.of(context).textTheme;
    if (tampil == null) {
      return KartuKode(
        ukuranQr: ukuranQr,
        lebarKolom: lebarKolom,
        child: SizedBox.square(
          dimension: ukuranQr,
          child: const Center(child: Text('Menyiapkan kode...', textAlign: TextAlign.center)),
        ),
      );
    }

    var url = '';
    try {
      url = buatUrlAbsen(origin: ref.watch(asalAplikasiProvider), programId: programId, pertemuanId: pertemuanId, token: tampil.jendela.token);
    } on ArgumentError {
      url = '';
    }

    final lebarKode = lebarKolom ?? ukuranQr;
    final ukuranKode = (lebarKode / 6.2).clamp(36.0, 84.0);
    // Sepuluh detik terakhir: bilah dan hitungan berwarna peringatan (dengan kata yang sama, jadi tidak hanya warna).
    final hampir = tampil.sisaDetik <= 10;
    final nadaWaktu = hampir ? Nada.peringatan : Nada.info;
    final qr = KodeQr(data: url, ukuran: ukuranQr, labelSemantik: 'Kode QR absen untuk dipindai peserta');
    final kolomKode = Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('Atau ketik kode ini', textAlign: TextAlign.center, style: tema.labelLarge?.copyWith(color: Warna.teksRedup)),
          const SizedBox(height: Jarak.s1),
          Semantics(
            label: 'Kode absen ${tampil.jendela.kode.split('').join(' ')}',
            child: ExcludeSemantics(
              child: SizedBox(
                width: lebarKode,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tampil.kodeTerkelompok,
                    maxLines: 1,
                    style: tema.angka.copyWith(fontSize: ukuranKode, height: 1.15, letterSpacing: ukuranKode * 0.08, color: Warna.tinta950),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Jarak.s3),
          ClipRRect(
            borderRadius: Sudut.rPil,
            child: LinearProgressIndicator(
              value: 1 - tampil.kemajuan,
              minHeight: 8,
              backgroundColor: Warna.tinta100,
              color: hampir ? nadaWaktu.ikon : Warna.tinta600,
              semanticsLabel: 'Waktu kode berlaku',
            ),
          ),
          const SizedBox(height: Jarak.s3),
          _BarisKeadaan(
            ikon: tampil.tanpaPengganti ? Icons.hourglass_empty : Icons.timer_outlined,
            warna: hampir ? nadaWaktu.ikon : Warna.tinta600,
            child: Text(
              tampil.tanpaPengganti ? 'Kode berikutnya belum tersedia.' : 'Kode berganti dalam ${tampil.sisaDetik} detik',
              textAlign: TextAlign.center,
              style: tema.titleSmall?.copyWith(color: hampir ? nadaWaktu.teks : Warna.tinta950, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          if (!tampil.tanpaPengganti) ...[
            const SizedBox(height: Jarak.s1),
            _BarisKeadaan(
              ikon: tampil.berikutnyaSiap ? Icons.check_circle_outline : Icons.hourglass_empty,
              warna: tampil.berikutnyaSiap ? Nada.sukses.ikon : Warna.teksRedup,
              child: Text(
                tampil.berikutnyaSiap ? 'Kode berikutnya sudah siap.' : 'Menyiapkan kode berikutnya...',
                textAlign: TextAlign.center,
                style: tema.bodySmall,
              ),
            ),
          ],
          if (peringatan != null) ...[const SizedBox(height: Jarak.s3), peringatan!],
        ],
    );
    return KartuKode(
      ukuranQr: ukuranQr,
      lebarKolom: lebarKolom,
      child: lebarKolom == null
          ? Column(mainAxisSize: MainAxisSize.min, children: [qr, const Divider(height: Jarak.s5), kolomKode])
          : Row(
              // Kolom kode di tengah tinggi QR. Bila kolomnya lebih tinggi (peringatan di layar pendek, teks besar), QR tetap di atas.
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                qr,
                const SizedBox(width: Jarak.s5),
                Expanded(child: ConstrainedBox(constraints: BoxConstraints(minHeight: ukuranQr), child: kolomKode)),
              ],
            ),
    );
  }
}

/// Ikon kecil dan teks keadaan, di tengah.
class _BarisKeadaan extends StatelessWidget {
  const _BarisKeadaan({required this.ikon, required this.warna, required this.child});

  final IconData ikon;
  final Color warna;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(
        child: Padding(padding: const EdgeInsets.only(top: 1), child: Icon(ikon, size: 18, color: warna)),
      ),
      const SizedBox(width: Jarak.s2),
      Flexible(child: child),
    ],
  );
}
