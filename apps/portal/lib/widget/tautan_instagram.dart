import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../konfigurasi.dart';
import 'bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import 'umum.dart';

/// Tombol yang membuka Instagram komunitas di tab baru.
class TautanInstagram extends ConsumerWidget {
  const TautanInstagram({super.key, this.teks = 'Pantau Instagram kami'});

  final String teks;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton.icon(
    onPressed: () async {
      try {
        await ref.read(pembukaTautanProvider)(Konfigurasi.urlInstagram);
      } catch (_) {
        if (context.mounted) tampilkanPesan(context, 'Instagram tidak bisa dibuka. Coba lagi.', galat: true);
      }
    },
    icon: const Icon(Icons.open_in_new),
    label: Text(teks),
  );
}
