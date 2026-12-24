import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import 'umum.dart' show tampilkanPesanDi;

/// Mengeluarkan orang dari portal begitu akunnya dihapus dari perangkat lain (A-219).
///
/// Saat akun dihapus, dokumen profilnya hilang lebih dulu, sedangkan perangkat ini masih memegang login yang berlaku sampai
/// sekitar satu jam. Tanpa penjaga ini portal menganggapnya akun baru dan menyuruh mengisi data diri lagi, padahal server
/// menolak semuanya. Begitu profil akun yang sedang masuk hilang, penjaga bertanya ke Firebase Auth apakah akunnya masih ada.
/// Akun Auth baru dihapus sesaat sesudah profilnya, jadi pertanyaannya diulang sampai [_percobaan] kali.
class PenjagaAkun extends ConsumerStatefulWidget {
  const PenjagaAkun({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PenjagaAkun> createState() => _PenjagaAkunState();
}

class _PenjagaAkunState extends ConsumerState<PenjagaAkun> {
  static const int _percobaan = 3;
  static const Duration _jeda = Duration(seconds: 3);

  Timer? _ulang;

  @override
  void dispose() {
    _ulang?.cancel();
    super.dispose();
  }

  Future<void> _periksa(String uid, int ke) async {
    final auth = ref.read(layananAuthProvider);
    if (auth.pengguna?.uid != uid) return;
    final masihAda = await auth.masihAda();
    if (!mounted) return;
    if (masihAda) {
      if (ke < _percobaan) _ulang = Timer(_jeda, () => unawaited(_periksa(uid, ke + 1)));
      return;
    }
    // Di web, SDK Auth sudah mengeluarkan akun yang hilang saat diperiksa. `keluar` tetap dipanggil: ia menghapus draf dan membuat
    // halaman masuk melupakan alamat halaman terakhir. Akun lain yang keburu masuk tidak boleh ikut dikeluarkan.
    final kini = auth.pengguna?.uid;
    if (kini != null && kini != uid) return;
    final penyampai = ScaffoldMessenger.of(context);
    await auth.keluar();
    if (penyampai.mounted) tampilkanPesanDi(penyampai, 'Akun ini sudah dihapus.');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(penggunaProvider, (lama, baru) {
      final uid = lama?.value?.uid;
      if (uid == null || baru.isLoading || baru.hasError || baru.value != null) return;
      _ulang?.cancel();
      unawaited(_periksa(uid, 1));
    });
    return widget.child;
  }
}
