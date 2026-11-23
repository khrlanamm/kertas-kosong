import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/providers_bimbel.dart' show detakDetikProvider, jamServerProvider;
import '../../../tema.dart';
import '../../../util/bimbel/url_absen.dart';
import '../../../widget/bimbel/kode_qr.dart';
import 'logika_kode.dart';
import 'penyedia_fasilitator.dart';

/// QR besar, kode 6 digit sangat besar, dan hitung mundur sampai kode berganti. Berputar sendiri menurut jam server tiap
/// detik tanpa memanggil server; daftar kodenya diambil layar induk. Tidak memuat nama atau data peserta, jadi aman
/// dibagikan lewat Meet.
class PanelKode extends ConsumerWidget {
  const PanelKode({super.key, required this.programId, required this.pertemuanId, required this.kode, required this.ukuranQr});

  final String programId;
  final String pertemuanId;
  final KodeAbsen kode;

  /// Sisi kotak QR (piksel logis).
  final double ukuranQr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Detak tiap detik hanya membangun ulang panel ini, bukan seluruh layar.
    final sekarang = ref.watch(detakDetikProvider).value ?? ref.read(jamServerProvider).sekarang();
    final tampil = tampilanKode(kode, sekarang.millisecondsSinceEpoch);
    final tema = Theme.of(context);
    if (tampil == null) {
      return SizedBox(
        width: ukuranQr,
        height: ukuranQr,
        child: const Center(child: Text('Menyiapkan kode...', textAlign: TextAlign.center)),
      );
    }

    var url = '';
    try {
      url = buatUrlAbsen(origin: ref.watch(asalAplikasiProvider), programId: programId, pertemuanId: pertemuanId, token: tampil.jendela.token);
    } on ArgumentError {
      url = '';
    }

    final ukuranKode = (ukuranQr / 6.2).clamp(36.0, 84.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Warna.tintaMuda, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: KodeQr(data: url, ukuran: ukuranQr, labelSemantik: 'Kode QR absen untuk dipindai peserta'),
        ),
        const SizedBox(height: 16),
        Text('Atau ketik kode ini', style: tema.textTheme.titleSmall?.copyWith(color: Warna.tintaTua)),
        const SizedBox(height: 4),
        Semantics(
          label: 'Kode absen ${tampil.jendela.kode.split('').join(' ')}',
          child: ExcludeSemantics(
            child: SizedBox(
              width: ukuranQr,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tampil.kodeTerkelompok,
                  maxLines: 1,
                  style: TextStyle(fontSize: ukuranKode, fontWeight: FontWeight.w800, letterSpacing: 4, color: Warna.tintaTua, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: ukuranQr,
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: 1 - tampil.kemajuan,
                  minHeight: 8,
                  backgroundColor: Warna.tintaMuda,
                  color: tampil.sisaDetik <= 10 ? Warna.raguTeks : Warna.tinta,
                  semanticsLabel: 'Waktu kode berlaku',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Kode berganti dalam ${tampil.sisaDetik} detik',
                textAlign: TextAlign.center,
                style: tema.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                tampil.berikutnyaSiap ? 'Kode berikutnya sudah siap.' : 'Menyiapkan kode berikutnya...',
                textAlign: TextAlign.center,
                style: tema.textTheme.bodySmall?.copyWith(color: Warna.tintaTua),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
