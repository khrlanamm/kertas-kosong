import '../../data/bimbel/model_alumni.dart';
import '../saring.dart';

// Pencarian dan saringan direktori Konsultasi Jurusan. Murni (tanpa Flutter) supaya bisa diuji unit. Pencocokan tidak
// membedakan huruf besar-kecil dan merapikan spasi, jadi "teknik  sipil" dan "Teknik Sipil" dianggap sama.

/// Singkatan yang dipakai siswa untuk nama kampus lengkapnya (sudah [normalCari], tanpa tanda kutip ganda). Tidak bisa dihitung dari
/// huruf awalnya: UNS adalah Universitas Sebelas Maret, sedangkan Universitas Negeri Surabaya disebut UNESA.
const Map<String, String> singkatanKampus = {
  'institut teknologi bandung': 'itb',
  'institut teknologi sepuluh nopember': 'its',
  'institut pertanian bogor': 'ipb',
  'universitas indonesia': 'ui',
  'universitas gadjah mada': 'ugm',
  'universitas airlangga': 'unair',
  'universitas brawijaya': 'ub',
  'universitas diponegoro': 'undip',
  'universitas padjadjaran': 'unpad',
  'universitas sebelas maret': 'uns',
  'universitas negeri surabaya': 'unesa',
  'universitas negeri malang': 'um',
  'universitas negeri yogyakarta': 'uny',
  'universitas negeri semarang': 'unnes',
  'universitas negeri jakarta': 'unj',
  'universitas pendidikan indonesia': 'upi',
  'universitas jember': 'unej',
  'universitas trunojoyo madura': 'utm',
  'universitas hasanuddin': 'unhas',
  'universitas udayana': 'unud',
  'universitas pembangunan nasional veteran jawa timur': 'upn',
  'universitas muhammadiyah malang': 'umm',
  'universitas muhammadiyah gresik': 'umg',
  'universitas internasional semen indonesia': 'uisi',
  'politeknik elektronika negeri surabaya': 'pens',
  'politeknik negeri malang': 'polinema',
  'politeknik perkapalan negeri surabaya': 'ppns',
};

final RegExp _kutipGanda = RegExp('["\u201c\u201d]');

/// Nama lain [kampus] untuk pencarian: singkatan dari nama lengkapnya, atau nama lengkap dari singkatannya. Null bila tidak dikenal.
String? namaLainKampus(String kampus) {
  final n = normalCari(kampus.replaceAll(_kutipGanda, ''));
  return singkatanKampus[n] ?? [for (final MapEntry(key: lengkap, value: s) in singkatanKampus.entries) if (s == n) lengkap].firstOrNull;
}

final RegExp _spasi = RegExp(r'\s+');

/// Huruf kecil, tepi dipangkas, spasi berulang menjadi satu.
String normalAlumni(String v) => v.trim().replaceAll(_spasi, ' ').toLowerCase();

/// Cocok menurut [cocokCari] di nama, kampus (juga [namaLainKampus]), fakultas, jurusan, prodi, atau label.
bool cocokCariAlumni(Alumni a, String kueri) =>
    cocokCari([a.nama, a.kampus, namaLainKampus(a.kampus), a.fakultas, a.jurusan, a.prodi, a.label], kueri);

/// Pilihan unik untuk saringan, tanpa membedakan huruf besar-kecil. Tiap pilihan memakai ejaan yang paling sering dipakai;
/// bila seri, ejaan dengan huruf kapital terbanyak (jadi "Teknik Sipil" menang atas "teknik sipil"). Hasil diurutkan abjad.
/// Nilai kosong dilewati.
List<String> pilihanUnik(Iterable<String> nilai) {
  final hitung = <String, Map<String, int>>{};
  for (final v in nilai) {
    final n = normalAlumni(v);
    if (n.isEmpty) continue;
    final ejaan = v.trim().replaceAll(_spasi, ' ');
    final peta = hitung.putIfAbsent(n, () => {});
    peta[ejaan] = (peta[ejaan] ?? 0) + 1;
  }
  int kapital(String s) => s.runes.where((r) => r >= 0x41 && r <= 0x5A).length;
  final hasil = [
    for (final peta in hitung.values)
      (peta.entries.toList()..sort((a, b) {
            final c = b.value.compareTo(a.value);
            if (c != 0) return c;
            final k = kapital(b.key).compareTo(kapital(a.key));
            return k != 0 ? k : a.key.compareTo(b.key);
          }))
          .first
          .key,
  ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return hasil;
}

/// Pilihan kampus dari seluruh direktori.
List<String> pilihanKampus(List<Alumni> semua) => pilihanUnik(semua.map((a) => a.kampus));

/// Pilihan jurusan, dipersempit ke [kampus] bila dipilih.
List<String> pilihanJurusan(List<Alumni> semua, {String? kampus}) {
  final k = kampus == null ? null : normalAlumni(kampus);
  return pilihanUnik(semua.where((a) => k == null || normalAlumni(a.kampus) == k).map((a) => a.jurusan));
}

/// Keadaan saringan halaman Konsultasi Jurusan.
class SaringanAlumni {
  const SaringanAlumni({this.kueri = '', this.kampus, this.jurusan});

  final String kueri;

  /// Null = semua kampus.
  final String? kampus;

  /// Null = semua jurusan.
  final String? jurusan;

  bool get aktif => normalAlumni(kueri).isNotEmpty || kampus != null || jurusan != null;

  bool cocok(Alumni a) =>
      (kampus == null || normalAlumni(a.kampus) == normalAlumni(kampus!)) &&
      (jurusan == null || normalAlumni(a.jurusan) == normalAlumni(jurusan!)) &&
      cocokCariAlumni(a, kueri);
}

/// Hasil saringan dibagi dua bagian halaman: konselor jurusan (atas) dan alumni lain (bawah). Konselor tidak diulang di
/// daftar alumni. Urutan masukan (nama) dipertahankan.
class BagianAlumni {
  const BagianAlumni({required this.konselor, required this.alumni});

  final List<Alumni> konselor;
  final List<Alumni> alumni;

  bool get kosong => konselor.isEmpty && alumni.isEmpty;
}

BagianAlumni bagiAlumni(List<Alumni> semua, SaringanAlumni saringan) {
  final konselor = <Alumni>[];
  final alumni = <Alumni>[];
  for (final a in semua) {
    if (!saringan.cocok(a)) continue;
    (a.konselor ? konselor : alumni).add(a);
  }
  return BagianAlumni(konselor: konselor, alumni: alumni);
}
