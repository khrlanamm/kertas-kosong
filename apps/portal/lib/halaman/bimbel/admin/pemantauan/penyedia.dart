import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../util/unduh.dart';
import '../../../../widget/umum.dart';

// Penyedia kecil untuk langkah Pemantauan, Peringkat, Hadiah, dan Kabar: pengunduh berkas dan pembuat id (diganti di tes),
// dan detak menit untuk status pertemuan.

/// Mengunduh satu berkas teks. Di luar web tidak didukung (melempar [UnsupportedError]).
typedef Pengunduh = Future<void> Function(String namaBerkas, String isi, {String mime});

final pengunduhProvider = Provider<Pengunduh>((ref) => unduhTeks);

/// Pembuat id koreksi baru. Id harus unik dan lolos pola id dokumen aman (`^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$`).
final pembuatIdKoreksiProvider = Provider<String Function()>((ref) => _idAcak);

/// Id koreksi yang jawaban servernya hilang, menurut `{programId}/{uid}`. Koreksi berikutnya untuk orang itu memakainya lagi, juga bila
/// dialognya sempat dibatalkan: papan yang dibaca selagi luring masih memuat poin lama, dan hanya dengan id yang sama server bisa
/// menolak mencatatnya dua kali.
final koreksiMenggantungProvider = Provider<Map<String, String>>((ref) => {});

/// Pembuat id kampanye poin baru (kunci idempoten `kampanyeSimpan`). Pola `^[A-Za-z0-9][A-Za-z0-9-]{0,59}$`, tanpa `_`
/// karena id hadiah berbentuk `{idKampanye}_{uid}`.
final pembuatIdKampanyeProvider = Provider<String Function()>((ref) => () => _idAcak('kam'));

/// Pembuat id kabar baru (kunci idempoten `kelolaKabar.simpan`). Pola `^[A-Za-z0-9][A-Za-z0-9-]{0,59}$`.
final pembuatIdKabarProvider = Provider<String Function()>((ref) => () => _idAcak('kab'));

final math.Random _acak = math.Random.secure();

String _idAcak([String awalan = 'kor']) {
  final waktu = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final acak = [for (var i = 0; i < 3; i++) _acak.nextInt(1 << 30).toRadixString(36)].join();
  return '$awalan-$waktu-$acak';
}

/// Berganti tiap menit menurut jam server; layar yang memantau status pertemuan memakainya supaya tidak dibangun ulang
/// tiap detik. Nilai waktunya sendiri dibaca dari `jamServerProvider`.
final menitServerProvider = Provider.autoDispose<int>((ref) {
  final jam = ref.read(jamServerProvider);
  return ref.watch(detakDetikProvider.select((a) => (a.value ?? jam.sekarang()).millisecondsSinceEpoch ~/ 60000));
});

/// Nama berkas aman dari judul program: huruf dan angka, selain itu tanda hubung.
String namaBerkasAman(String judul) {
  final aman = judul.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return aman.isEmpty ? 'program' : aman;
}

/// Berkasnya terunduh, tetapi kolom nama lengkap, email, atau nama di papannya kosong karena bacaannya gagal.
const String pesanNamaBelumDimuat = 'Berkas diunduh, tetapi nama peserta belum bisa dimuat.';

/// Unduh CSV lewat [pengunduhProvider]. Mengembalikan true bila berhasil; bila gagal (mis. bukan web) menampilkan pesan.
Future<bool> unduhCsv(BuildContext context, WidgetRef ref, String namaBerkas, String isi) async {
  try {
    await ref.read(pengunduhProvider)(namaBerkas, isi, mime: 'text/csv');
    return true;
  } on UnsupportedError {
    if (context.mounted) tampilkanPesan(context, 'Unduh berkas hanya tersedia di versi web.', galat: true);
  } catch (_) {
    if (context.mounted) tampilkanPesan(context, 'Berkas belum bisa diunduh. Coba lagi.', galat: true);
  }
  return false;
}
