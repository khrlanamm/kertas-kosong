// Pembantu murni langkah Pendaftar: menyaring, mengurutkan, menghitung, dan menyusun CSV. Tanpa Flutter dan tanpa jam.

import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../util/csv.dart';
import '../../../../util/waktu.dart';

/// Urutan daftar pendaftar.
enum UrutanPendaftar {
  terlama('Terlama dulu'),
  terbaru('Terbaru dulu'),
  nama('Nama A-Z');

  const UrutanPendaftar(this.label);

  final String label;
}

/// Nilai saringan kelas: semua kelas.
const String kelasSemua = 'semua';

/// Nilai saringan kelas: belum dibagi (kelas kosong).
const String kelasBelumDibagi = '-';

/// Sekolah (peserta) atau kampus (staf); kosong bila tidak ada.
String sekolahAtauKampus(PendaftarProgram d) {
  final data = d.data;
  if (data is DataStaf) return data.kampus;
  if (data is DataPeserta) return data.sekolah;
  return '';
}

/// Kota pendaftar; kosong bila tidak ada.
String kotaPendaftar(PendaftarProgram d) {
  final data = d.data;
  if (data is DataStaf) return data.kota;
  if (data is DataPeserta) return data.kota;
  return '';
}

/// Cocok dengan kata kunci [cari] pada nama, email, atau sekolah/kampus (tanpa membedakan huruf besar atau kecil).
bool cocokCari(PendaftarProgram d, String cari) {
  final q = cari.trim().toLowerCase();
  if (q.isEmpty) return true;
  return '${d.nama}\n${d.email}\n${sekolahAtauKampus(d)}'.toLowerCase().contains(q);
}

/// Pendaftar peran [peran] (null = semua peran), disaring status, kelas, dan kata kunci, lalu diurutkan.
List<PendaftarProgram> saringPendaftar(
  List<PendaftarProgram> semua, {
  PeranProgram? peran,
  StatusPendaftar? status,
  String kelas = kelasSemua,
  String cari = '',
  UrutanPendaftar urutan = UrutanPendaftar.terlama,
}) {
  final hasil = [
    for (final d in semua)
      if ((peran == null || d.peran == peran) &&
          (status == null || d.status == status) &&
          (kelas == kelasSemua || (kelas == kelasBelumDibagi ? d.kelas == null : d.kelas == kelas)) &&
          cocokCari(d, cari))
        d,
  ];
  int waktu(PendaftarProgram d) => d.dibuat?.millisecondsSinceEpoch ?? 0;
  int uidDulu(PendaftarProgram a, PendaftarProgram b) => a.uid.compareTo(b.uid);
  hasil.sort(switch (urutan) {
    UrutanPendaftar.terlama => (a, b) => waktu(a) != waktu(b) ? waktu(a).compareTo(waktu(b)) : uidDulu(a, b),
    UrutanPendaftar.terbaru => (a, b) => waktu(a) != waktu(b) ? waktu(b).compareTo(waktu(a)) : uidDulu(a, b),
    UrutanPendaftar.nama => (a, b) {
      final c = a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
      return c != 0 ? c : uidDulu(a, b);
    },
  });
  return hasil;
}

/// Hitungan per status dan pemakaian kuota (menunggu + diterima).
class HitunganPendaftar {
  const HitunganPendaftar({this.menunggu = 0, this.diterima = 0, this.ditolak = 0});

  final int menunggu;
  final int diterima;
  final int ditolak;

  int get total => menunggu + diterima + ditolak;

  /// Yang menghabiskan kuota (kontrak A-26).
  int get terpakai => menunggu + diterima;
}

HitunganPendaftar hitungPendaftar(Iterable<PendaftarProgram> daftar) {
  var m = 0, d = 0, t = 0;
  for (final p in daftar) {
    switch (p.status) {
      case StatusPendaftar.menunggu:
        m++;
      case StatusPendaftar.diterima:
        d++;
      case StatusPendaftar.ditolak:
        t++;
    }
  }
  return HitunganPendaftar(menunggu: m, diterima: d, ditolak: t);
}

/// Uid pendaftar `menunggu` berikutnya setelah [uid] menurut [urutan] (daftar uid sesuai tampilan), lalu dari awal.
/// Null bila tidak ada pendaftar menunggu lain. [statusDari] memberi status terkini satu uid.
String? menungguBerikutnya(List<String> urutan, String uid, StatusPendaftar? Function(String uid) statusDari) {
  final i = urutan.indexOf(uid);
  final setelah = i < 0 ? urutan : urutan.sublist(i + 1);
  final sebelum = i < 0 ? const <String>[] : urutan.sublist(0, i);
  for (final u in [...setelah, ...sebelum]) {
    if (u != uid && statusDari(u) == StatusPendaftar.menunggu) return u;
  }
  return null;
}

/// Isi CSV daftar pendaftar tanpa foto dan tanpa kolom sensitif (alamat, nomor HP, tanggal lahir, wali, surat motivasi).
String csvPendaftar(List<PendaftarProgram> daftar) {
  const kepala = ['Nama', 'Email', 'Peran', 'Status', 'Kelas', 'Sekolah atau kampus', 'Kota', 'Dibuat'];
  return barisCsv([
    kepala,
    for (final d in daftar)
      [d.nama, d.email, d.peran.label, d.status.label, d.kelas ?? '', sekolahAtauKampus(d), kotaPendaftar(d), if (d.dibuat == null) '' else formatTanggalSingkat(d.dibuat!)],
  ]);
}

/// Nama berkas CSV yang aman: huruf kecil, angka, dan tanda hubung.
String namaBerkasCsv(String judul, String? peran) {
  String bersih(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  final dasar = bersih(judul);
  final belakang = peran == null ? '' : '-${bersih(peran)}';
  return 'pendaftar-${dasar.isEmpty ? 'program' : dasar}$belakang.csv'.toLowerCase();
}
