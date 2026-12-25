import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'konfigurasi.dart';
import 'util/bimbel/draf_form.dart';
import 'util/pembaca_layar.dart';
import 'util/siap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  aturLabelPembacaLayar('Aktifkan dukungan pembaca layar');
  usePathUrlStrategy();
  // Alamat di browser ikut berubah saat memakai context.push, supaya halaman bisa dimuat ulang atau dibagikan.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  await initializeDateFormatting('id_ID');

  if (!Konfigurasi.lengkap) {
    runApp(const AplikasiTanpaKonfigurasi());
    return;
  }
  try {
    await Konfigurasi.siapkanFirebase();
  } catch (_) {
    // Layar muat HTML menampilkan pesan gagal dan tombol "Muat ulang"; galatnya tetap dilempar supaya tercatat di konsol.
    beriTahuPortalGagal();
    rethrow;
  }
  sapuDrafKedaluwarsa(const PenyimpanDrafBrowser());
  // Tanpa percobaan ulang otomatis: Riverpod 3 mengulang provider yang gagal sampai 10 kali secara bawaan.
  runApp(ProviderScope(retry: (jumlah, galat) => null, child: const PortalApp()));
}
