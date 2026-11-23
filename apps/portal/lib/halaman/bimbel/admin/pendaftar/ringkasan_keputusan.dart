import '../../../../layanan/bimbel/hasil_fungsi.dart' show HasilPutuskan;

/// Satu baris hasil keputusan yang gagal atau berperingatan.
typedef CatatanHasil = ({String uid, String nama, String pesan});

/// Ringkasan keluaran `putuskan` untuk ditampilkan: berapa yang berhasil, mana yang gagal, dan peringatan server.
class RingkasanKeputusan {
  const RingkasanKeputusan({required this.aksi, required this.berhasil, this.galat = const [], this.peringatan = const []});

  /// Nama aksi, mis. "Terima".
  final String aksi;
  final int berhasil;
  final List<CatatanHasil> galat;
  final List<CatatanHasil> peringatan;

  int get total => berhasil + galat.length;
  bool get semuaBerhasil => galat.isEmpty;

  /// Uid yang gagal, untuk dicoba ulang.
  List<String> get uidGalat => [for (final g in galat) g.uid];

  /// Kalimat ringkas untuk pesan singkat.
  String get kalimat {
    if (galat.isEmpty) return '$aksi: $berhasil pendaftar berhasil diproses.';
    return '$aksi: $berhasil berhasil, ${galat.length} gagal.';
  }
}

/// Susun ringkasan dari [hasil]. [diminta] = uid yang dikirim; uid yang tidak dijawab server dihitung gagal. [nama] memberi
/// nama tampil satu uid.
RingkasanKeputusan ringkasKeputusan(String aksi, HasilPutuskan hasil, Iterable<String> diminta, String Function(String uid) nama) {
  final peta = {for (final h in hasil.hasil) h.uid: h};
  var berhasil = 0;
  final galat = <CatatanHasil>[];
  final peringatan = <CatatanHasil>[];
  for (final uid in diminta) {
    final h = peta[uid];
    if (h == null) {
      galat.add((uid: uid, nama: nama(uid), pesan: 'Server tidak memberi hasil untuk orang ini. Muat ulang lalu coba lagi.'));
    } else if (!h.ok) {
      galat.add((uid: uid, nama: nama(uid), pesan: (h.galat == null || h.galat!.isEmpty) ? 'Gagal diproses.' : h.galat!));
    } else {
      berhasil++;
      final p = h.peringatan;
      if (p != null && p.isNotEmpty) peringatan.add((uid: uid, nama: nama(uid), pesan: p));
    }
  }
  return RingkasanKeputusan(aksi: aksi, berhasil: berhasil, galat: galat, peringatan: peringatan);
}
