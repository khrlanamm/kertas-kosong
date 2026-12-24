import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../../data/providers.dart' show authProvider;
import '../../util/bimbel/draf_form.dart';
import 'fungsi_bimbel.dart';
import 'galat_bimbel.dart';

/// Galat sementara: jaringan putus atau server sibuk. Mengirim ulang permintaan yang sama masuk akal.
bool galatSementara(GalatBimbel g) => g.kode == 'unavailable' || g.kode == 'deadline-exceeded' || g.kode == 'aborted';

/// Galat memilih atau memotong foto. Pesannya untuk pengguna; [tahap] ([Kontrak.daftarTahapFoto]), [kode], dan [ukuran]
/// (byte, 0 bila tidak diketahui) untuk laporan.
class GalatFoto extends FormatException {
  const GalatFoto(super.message, {required this.tahap, required this.kode, this.ukuran = 0});

  final String tahap;
  final String kode;
  final int ukuran;
}

final RegExp _polaKode = RegExp(r'^[a-z][a-z0-9-]{0,39}$');

/// Melaporkan unggah Foto Profil yang gagal ke log server (A-187). Kiriman yang putus di jaringan tidak pernah sampai ke
/// server, jadi tanpa laporan ini kasusnya tidak bisa dilacak.
///
/// Laporan antre di penyimpanan browser per akun ([maksAntre] terbaru) lalu dikirim; yang gagal karena jaringan tetap antre
/// sampai portal dibuka lagi. Isinya hanya tahap, kode, dan angka. Semua metode aman: tidak pernah melempar dan tidak pernah
/// ditunggu layar. Antrean dihapus bersama draf formulir saat keluar akun ([hapusSemuaDrafForm]).
class PelaporFoto {
  PelaporFoto({required this.fungsi, required this.penyimpan, required this.uid, this.sekarang = DateTime.now});

  final FungsiBimbel fungsi;
  final PenyimpanDraf penyimpan;

  /// Uid akun yang sedang masuk; null = tidak ada, laporan dilewati.
  final String? Function() uid;
  final DateTime Function() sekarang;

  static const int maksAntre = 5;

  /// Laporan paling banyak selama portal terbuka, supaya kegagalan beruntun tidak membanjiri log.
  static const int maksPerSesi = 10;

  int _jumlah = 0;
  bool _mengirim = false;

  void catat({required String tahap, required String kode, int ukuran = 0, int percobaan = 1, Duration lama = Duration.zero}) {
    final id = uid();
    if (id == null || _jumlah >= maksPerSesi) return;
    _jumlah++;
    final laporan = <String, Object?>{
      'tahap': tahap,
      'kode': _polaKode.hasMatch(kode) ? kode : 'lain',
      'ukuran': ukuran.clamp(0, Kontrak.batasLaporFotoUkuranMaksByte),
      'percobaan': percobaan.clamp(1, Kontrak.batasLaporFotoPercobaanMaks),
      'lamaMs': lama.inMilliseconds.clamp(0, Kontrak.batasLaporFotoLamaMaksMs),
      't': sekarang().millisecondsSinceEpoch,
    };
    final antrean = [..._baca(id), laporan];
    if (_tulis(id, antrean.length > maksAntre ? antrean.sublist(antrean.length - maksAntre) : antrean)) {
      unawaited(kirimTertunda());
    } else {
      // Penyimpanan diblokir atau penuh: coba sekali langsung.
      unawaited(_kirim(laporan));
    }
  }

  /// Kirim laporan yang antre milik akun yang sedang masuk, satu per satu. Berhenti saat jaringan putus.
  Future<void> kirimTertunda() async {
    if (_mengirim) return;
    _mengirim = true;
    try {
      while (true) {
        final id = uid();
        if (id == null) return;
        final antrean = _baca(id);
        if (antrean.isEmpty) return;
        final laporan = antrean.first;
        if (!await _kirim(laporan)) return;
        // Dibaca ulang: selama menunggu, antrean bisa bertambah atau dihapus karena keluar akun.
        final tanda = jsonEncode(laporan);
        final sisa = _baca(id);
        final i = sisa.indexWhere((x) => jsonEncode(x) == tanda);
        if (i >= 0 && !_tulis(id, sisa..removeAt(i))) return;
      }
    } finally {
      _mengirim = false;
    }
  }

  /// True bila laporan selesai diurus: tercatat, atau ditolak server sehingga percuma diulang.
  Future<bool> _kirim(Map<String, Object?> l) async {
    try {
      final t = l['t'];
      final tunda = t is int ? sekarang().millisecondsSinceEpoch - t : 0;
      await fungsi.laporFotoGagal(
        tahap: l['tahap'] as String,
        kode: l['kode'] as String,
        ukuran: l['ukuran'] as int,
        percobaan: l['percobaan'] as int,
        lama: Duration(milliseconds: l['lamaMs'] as int),
        tunda: Duration(milliseconds: tunda.clamp(0, Kontrak.batasLaporFotoTundaMaksMs)),
      );
      return true;
    } catch (e) {
      return !galatSementara(GalatBimbel.dari(e));
    }
  }

  List<Map<String, Object?>> _baca(String id) {
    try {
      final v = jsonDecode(penyimpan.baca('$awalanKunciLaporFoto$id') ?? '[]');
      return [
        if (v is List)
          for (final x in v)
            if (x is Map) {for (final e in x.entries) '${e.key}': e.value},
      ];
    } catch (_) {
      return [];
    }
  }

  /// False bila penyimpanan browser menolak.
  bool _tulis(String id, List<Map<String, Object?>> antrean) {
    final kunci = '$awalanKunciLaporFoto$id';
    try {
      if (antrean.isEmpty) {
        penyimpan.hapus(kunci);
        return penyimpan.baca(kunci) == null;
      }
      final isi = jsonEncode(antrean);
      penyimpan.tulis(kunci, isi);
      return penyimpan.baca(kunci) == isi;
    } catch (_) {
      return false;
    }
  }
}

final pelaporFotoProvider = Provider<PelaporFoto>(
  (ref) => PelaporFoto(
    fungsi: ref.watch(fungsiBimbelProvider),
    penyimpan: ref.watch(penyimpanDrafProvider),
    uid: () => ref.read(authProvider).value?.uid,
  ),
);
