import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Titipan sementara token QR absen di memori, untuk menyambung dua halaman absen yang berurutan.
///
/// Token QR tidak boleh tinggal di bilah alamat dan riwayat peramban (kontrak bagian 9). Begitu token terbaca, halaman
/// absen mengganti alamat menjadi `/absen?p&s` tanpa `k`. Rute memberi halaman itu kunci dari alamat penuh, jadi halaman
/// dibangun ulang saat alamat berganti: token dititipkan di sini sebelum alamat diganti, lalu diambil halaman yang baru
/// untuk dikirim. Hanya di memori (tidak ditulis ke penyimpanan apa pun), sekali pakai, dan hanya untuk pertemuan yang sama.
///
/// Titipan juga menyambung daftar di tempat saat absen seminar: token yang ditolak karena belum terdaftar dititipkan
/// dengan [titip] `setelahDaftar: true` sebelum peserta pindah ke formulir, lalu dicoba sekali lagi saat kembali.
///
/// Sengaja objek biasa di dalam [Provider], bukan state Riverpod: diambil dari `initState`, dan mengubah state provider di
/// siklus hidup widget dilarang Riverpod.
class TitipanTokenAbsen {
  ({String programId, String? pertemuanId, String token, bool setelahDaftar})? _isi;

  /// Titipkan [token] untuk pertemuan [pertemuanId] di program [programId] ([pertemuanId] null: absen seminar).
  /// [setelahDaftar] menandai token yang dititipkan sebelum daftar di tempat. Titipan lama tertimpa.
  void titip({required String programId, String? pertemuanId, required String token, bool setelahDaftar = false}) {
    _isi = (programId: programId, pertemuanId: pertemuanId, token: token, setelahDaftar: setelahDaftar);
  }

  /// Ambil token titipan dan kosongkan titipan. Null bila tidak ada titipan atau titipannya milik pertemuan lain
  /// (titipan milik pertemuan lain dibiarkan). Titipan seminar (pertemuan null) hanya cocok dengan pertemuan null.
  String? ambil(String? programId, String? pertemuanId) => ambilLengkap(programId, pertemuanId)?.token;

  /// Seperti [ambil], beserta tanda `setelahDaftar`.
  ({String token, bool setelahDaftar})? ambilLengkap(String? programId, String? pertemuanId) {
    final isi = _isi;
    if (isi == null || isi.programId != programId || isi.pertemuanId != pertemuanId) return null;
    _isi = null;
    return (token: isi.token, setelahDaftar: isi.setelahDaftar);
  }

  /// Buang titipan tanpa mengambilnya.
  void bersihkan() => _isi = null;
}

final titipanTokenAbsenProvider = Provider<TitipanTokenAbsen>((ref) => TitipanTokenAbsen());
