import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import 'agen_pengguna.dart';

// Provider khusus layar peserta. Semuanya `autoDispose` supaya langganan Firestore ikut tutup saat peserta meninggalkan
// beranda, dan tanpa percobaan ulang otomatis (galat diteruskan ke layar yang menampilkan tombol "Coba lagi").

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Kunci provider milik akun sendiri: program dan uid.
typedef KunciSaya = ({String programId, String uid});

/// Skor milik sendiri; null bila belum punya (belum absen dan belum ada koreksi).
final skorSayaProvider = StreamProvider.autoDispose.family<Skor?, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauSkorSaya(k.programId, k.uid),
  retry: _tanpaUlang,
);

/// Semua absen milik sendiri di program (riwayat poin dan lencana).
final absenSayaProvider = StreamProvider.autoDispose.family<List<Absen>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauAbsenSaya(k.programId, k.uid),
  retry: _tanpaUlang,
);

/// Koreksi poin milik sendiri.
final koreksiSayaProvider = StreamProvider.autoDispose.family<List<Koreksi>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauKoreksiSaya(k.programId, k.uid),
  retry: _tanpaUlang,
);

/// Lama daftar skor beranda dipakai lagi, supaya bolak-balik ke halaman lain tidak membaca ulang skor semua peserta.
const Duration masaPeringkat = Duration(minutes: 5);

/// Daftar skor (maks. 300 baris, menurut poin) diambil SEKALI dan disimpan [masaPeringkat], juga selama beranda ditinggalkan.
/// Segarkan dengan `ref.invalidate`.
final peringkatPesertaProvider = FutureProvider.autoDispose.family<List<Skor>, String>((ref, programId) async {
  final daftar = await ref.watch(repoBimbelProvider).ambilPeringkat(programId);
  // Hanya yang berhasil dibaca yang disimpan; yang gagal dibaca lagi begitu beranda dibuka.
  if (ref.mounted) {
    final simpanan = ref.keepAlive();
    final habis = Timer(masaPeringkat, simpanan.close);
    ref.onDispose(habis.cancel);
  }
  return daftar;
}, retry: _tanpaUlang);

/// Jam server yang berdetak tiap detik, diturunkan dari [detakDetikProvider]. Sebelum detak pertama memakai
/// [jamServerProvider], jadi jam perangkat mentah tidak pernah dipakai langsung.
final sekarangServerProvider = Provider.autoDispose<DateTime>((ref) {
  final detak = ref.watch(detakDetikProvider);
  return detak.value ?? ref.read(jamServerProvider).sekarang();
});

/// Pembuka tautan luar (tab baru di web). Diganti di tes.
typedef PembukaTautan = Future<bool> Function(Uri uri);

final pembukaTautanProvider = Provider<PembukaTautan>((ref) => (uri) => launchUrl(uri, webOnlyWindowName: '_blank'));

/// User agent peramban (kosong di luar web). Diganti di tes untuk mensimulasikan peramban dalam aplikasi.
final agenPenggunaProvider = Provider<String>((ref) => agenPenggunaPeramban);

/// Jeda sebelum percobaan ulang ke-n (1, 2, 3) untuk galat jaringan saat absen otomatis. Diganti di tes.
final jedaUlangAbsenProvider = Provider<Duration Function(int n)>((ref) => (n) => Duration(seconds: n));
