import 'dart:convert';

import '../data/bimbel/kontrak.dart';
import 'bimbel/validasi.dart';

// Profil akun `pengguna/{uid}` (kontrak 4.23, A-160, A-161, A-170, A-176): kelengkapan, nomor WhatsApp, username Instagram,
// jenis kelamin, usia, dan asal instansi.
//
// Cermin Dart dari `functions/src/profil.ts`. Keduanya diuji dengan vektor yang sama di
// `functions/test/fixtures/bimbel/vektor-validasi.json` (kunci `profil`, `noHpProfil`, `instagramProfil`, `instansi`), jadi perubahan di
// satu sisi harus diikuti sisi lain. Semua fungsi murni: `sekarang` selalu disuntik. Server tetap memeriksa ulang.

final RegExp _noHpProfil = RegExp(Kontrak.polaNoHpProfil);
final RegExp _kodePos = RegExp(Kontrak.polaKodePos);
final RegExp _instagram = RegExp(Kontrak.polaInstagramProfil);
// Tautan halaman profil Instagram (bukan tautan kiriman); grup 1 username. Masukan sudah huruf kecil.
final RegExp _tautanInstagram = RegExp(r'^(?:https?://)?(?:www\.|m\.)?instagram\.com/([^/?#]+)/?(?:[?#].*)?$');
final RegExp _tahun = RegExp(Kontrak.polaAngkatan);
final RegExp _tanggal = RegExp(r'^\d{4}-\d{2}-\d{2}$');
// Tanpa empat huruf pengisi kosong Hangul, yang termasuk \p{L} tetapi tidak terlihat.
final RegExp _huruf = RegExp(r'(?![\u115F\u1160\u3164\uFFA0])\p{L}', unicode: true);

Map<Object?, Object?> _rekam(Object? v) => v is Map ? v : const {};

bool _terisi(Object? v, int maks, [int min = 1]) {
  final n = rapiTeks(v).length;
  return n >= min && n <= maks;
}

/// Nomor WhatsApp profil: `08...` untuk Indonesia (`+62` dan `62` diubah ke `0`), atau `+<kode negara>...` untuk luar
/// negeri. Pemisahnya dibuang ([buangPemisahNoHp]). Null bila tidak sah.
String? normalNoHpProfil(Object? v) {
  if (v is! String) return null;
  var n = buangPemisahNoHp(v);
  if (n.startsWith('+62')) {
    n = '0${n.substring(3)}';
  } else if (n.startsWith('62')) {
    n = '0${n.substring(2)}';
  }
  return _noHpProfil.hasMatch(n) ? n : null;
}

/// Username Instagram profil: huruf kecil tanpa `@`. Menerima `@nama` atau tautan halaman profil yang ditempel. Null bila
/// tidak sah.
String? normalInstagramProfil(Object? v) {
  if (v is! String) return null;
  var n = v.trim().toLowerCase();
  n = _tautanInstagram.firstMatch(n)?.group(1) ?? n;
  if (n.startsWith('@')) n = n.substring(1);
  return _instagram.hasMatch(n) ? n : null;
}

DateTime _hariWib(DateTime sekarang) => sekarang.toUtc().add(const Duration(hours: 7));

/// Tahun berjalan menurut WIB.
int tahunWib(DateTime sekarang) => _hariWib(sekarang).year;

/// `YYYY-MM-DD` yang benar-benar ada, dengan selisih tahun terhadap tahun WIB di batas usia peserta.
bool tanggalLahirValid(Object? v, DateTime sekarang) {
  if (v is! String || !_tanggal.hasMatch(v)) return false;
  final y = int.parse(v.substring(0, 4));
  final m = int.parse(v.substring(5, 7));
  final d = int.parse(v.substring(8, 10));
  final t = DateTime.utc(y, m, d);
  if (t.year != y || t.month != m || t.day != d) return false;
  final selisih = tahunWib(sekarang) - y;
  return selisih >= Kontrak.batasUsiaPesertaMin && selisih <= Kontrak.batasUsiaPesertaMaks;
}

/// Usia dalam tahun penuh menurut tanggal WIB. [tanggalLahir] berformat `YYYY-MM-DD`.
int usiaPada(String tanggalLahir, DateTime sekarang) {
  final y = int.parse(tanggalLahir.substring(0, 4));
  final m = int.parse(tanggalLahir.substring(5, 7));
  final d = int.parse(tanggalLahir.substring(8, 10));
  final s = _hariWib(sekarang);
  final belumUlangTahun = s.month < m || (s.month == m && s.day < d);
  return s.year - y - (belumUlangTahun ? 1 : 0);
}

/// Pemilik tanggal lahir ini berusia di bawah 18 tahun (hanya bila tanggalnya sah).
bool dibawahUmur(Object? tanggalLahir, DateTime sekarang) =>
    tanggalLahirValid(tanggalLahir, sekarang) && usiaPada(tanggalLahir as String, sekarang) < Kontrak.batasUsiaDewasa;

/// Tahun empat digit antara tahun masuk minimal dan tahun WIB berjalan, disimpan sebagai teks.
bool tahunSah(Object? v, DateTime sekarang) {
  final t = rapiTeks(v);
  if (!_tahun.hasMatch(t)) return false;
  final n = int.parse(t);
  return n >= Kontrak.batasAngkatanMin && n <= tahunWib(sekarang);
}

bool _minatSah(Object? v) {
  if (v is! List || v.length < Kontrak.batasMinatMin || v.length > Kontrak.batasMinatMaks) return false;
  return v.every((x) => _terisi(_rekam(x)['kampus'], Kontrak.batasMinatTeksMaks) && _terisi(_rekam(x)['jurusan'], Kontrak.batasMinatTeksMaks));
}

bool _kuliahSah(Object? v, DateTime sekarang) {
  final k = _rekam(v);
  return _terisi(k['kampus'], Kontrak.batasKampusMaks) &&
      _terisi(k['fakultas'], Kontrak.batasFakultasMaks) &&
      _terisi(k['prodi'], Kontrak.batasProdiMaks) &&
      tahunSah(k['tahunMasuk'], sekarang);
}

/// Kolom profil yang belum terisi atau tidak sah, dalam urutan tetap; daftar kosong berarti profil lengkap.
///
/// [profil] berbentuk dokumen `pengguna/{uid}`. Kunci yang mungkin: `nama, noHp, instagram, tanggalLahir, negara, kotaLuar,
/// provinsi, kota, alamat, kodePos, jenjang, sekolah, kelas, tahunLulus, minat, s1, s2, setujuData, setujuWali,
/// adaFoto`. Kolom per jenjang hanya diperiksa bila `jenjang` sah. `adaFoto` hanya ditulis server; formulir profil
/// boleh mengabaikannya sebelum foto diunggah.
///
/// `jenisKelamin` sengaja tidak diperiksa (A-176): wajib di formulir Profil ([cekJenisKelamin]), tetapi akun lama yang
/// belum mengisinya tetap dianggap lengkap.
List<String> periksaProfil(Object? profil, DateTime sekarang) {
  final p = _rekam(profil);
  final kurang = <String>[];
  void wajib(String kolom, bool sah) {
    if (!sah) kurang.add(kolom);
  }

  final negara = p['negara'];
  wajib('nama', _terisi(p['nama'], Kontrak.batasNamaMaks));
  wajib('noHp', normalNoHpProfil(p['noHp']) != null);
  wajib('instagram', normalInstagramProfil(p['instagram']) != null);
  wajib('tanggalLahir', tanggalLahirValid(p['tanggalLahir'], sekarang));
  wajib('negara', (negara == null || negara is String) && rapiTeks(negara).length <= Kontrak.batasNegaraMaks);
  if (rapiTeks(negara).isNotEmpty) wajib('kotaLuar', _terisi(p['kotaLuar'], Kontrak.batasKotaMaks));
  wajib('provinsi', _terisi(p['provinsi'], Kontrak.batasProvinsiMaks));
  wajib('kota', _terisi(p['kota'], Kontrak.batasKotaMaks));
  wajib('alamat', _terisi(p['alamat'], Kontrak.batasAlamatMaks, Kontrak.batasAlamatMin));
  wajib('kodePos', _kodePos.hasMatch(rapiTeks(p['kodePos'])));

  final jenjang = Kontrak.daftarJenjang.contains(p['jenjang']) ? p['jenjang'] as String : null;
  wajib('jenjang', jenjang != null);
  if (jenjang == Kontrak.jenjangSma) {
    wajib('sekolah', _terisi(p['sekolah'], Kontrak.batasSekolahMaks));
    wajib('kelas', Kontrak.daftarKelasSma.contains(p['kelas']));
    wajib('minat', _minatSah(p['minat']));
  } else if (jenjang == Kontrak.jenjangGapYear) {
    wajib('sekolah', _terisi(p['sekolah'], Kontrak.batasSekolahMaks));
    wajib('tahunLulus', tahunSah(p['tahunLulus'], sekarang));
    wajib('minat', _minatSah(p['minat']));
  } else if (jenjang == Kontrak.jenjangS1) {
    wajib('s1', _kuliahSah(p['s1'], sekarang));
  } else if (jenjang == Kontrak.jenjangS2) {
    wajib('s1', _kuliahSah(p['s1'], sekarang));
    wajib('s2', _kuliahSah(p['s2'], sekarang));
  }

  wajib('setujuData', p['setujuData'] == true);
  if (dibawahUmur(p['tanggalLahir'], sekarang)) wajib('setujuWali', p['setujuWali'] == true);
  wajib('adaFoto', p['adaFoto'] == true);
  return kurang;
}

/// Asal instansi untuk tampilan ringkas: kampus (jenjang S1 atau S2 yang sedang ditempuh) atau sekolah. Kosong bila
/// tidak ada.
String instansi(Object? profil) {
  final p = _rekam(profil);
  if (p['jenjang'] == Kontrak.jenjangS2) return rapiTeks(_rekam(p['s2'])['kampus']);
  if (p['jenjang'] == Kontrak.jenjangS1) return rapiTeks(_rekam(p['s1'])['kampus']);
  return rapiTeks(p['sekolah']);
}

/// Kolom profil yang hanya benar bersama-sama, jadi selalu ditulis sekelompok: provinsi dari satu perangkat tidak boleh
/// bertemu kota dari perangkat lain.
const List<List<String>> _kelompokKolom = [
  ['negara', 'kotaLuar', 'provinsi', 'kota', 'alamat', 'kodePos'],
  ['jenjang', 'sekolah', 'kelas', 'tahunLulus', 'minat', 's1', 's2'],
  ['tanggalLahir', 'setujuData', 'setujuWali', 'versiPersetujuan'],
];

/// Yang perlu ditulis supaya profil [sebelum] menjadi [isi] (A-196): kolom yang berbeda, beserta seluruh kelompoknya. Null
/// berarti kolomnya dihapus. Kolom lain tidak ditulis, jadi yang sudah diganti di perangkat lain tidak kembali ke isi lama.
Map<String, Object?> perubahanProfil(Map<String, Object?> isi, Map<String, Object?> sebelum) {
  final kolom = {
    for (final k in {...isi.keys, ...sebelum.keys})
      if (jsonEncode(isi[k]) != jsonEncode(sebelum[k])) k,
  };
  for (final kelompok in _kelompokKolom) {
    if (kelompok.any(kolom.contains)) kolom.addAll(kelompok);
  }
  return {for (final k in kolom) k: isi[k]};
}

// ---------------------------------------------------------------------------------------------
// Label dan pesan formulir
// ---------------------------------------------------------------------------------------------

/// Label jenjang yang tampil di Profil, formulir pendaftaran, dan halaman program.
const Map<String, String> labelJenjang = {
  Kontrak.jenjangSma: 'Siswa SMA',
  Kontrak.jenjangGapYear: 'Gap Year',
  Kontrak.jenjangS1: 'Mahasiswa/Lulusan S1',
  Kontrak.jenjangS2: 'Mahasiswa/Lulusan S2',
};

/// Label jenis kelamin (A-176) di Profil, ringkasan profil, dan CSV pendaftar.
const Map<String, String> labelJenisKelamin = {
  Kontrak.jenisKelaminLakiLaki: 'Laki-laki',
  Kontrak.jenisKelaminPerempuan: 'Perempuan',
};

/// "Siswa SMA, Gap Year" untuk daftar jenjang yang diterima, selalu dalam urutan tetap. Nilai tak dikenal dilewati.
String teksJenjang(Iterable<String> daftar) {
  final isi = daftar.toSet();
  return [for (final j in Kontrak.daftarJenjang) if (isi.contains(j)) labelJenjang[j]!].join(', ');
}

// ---------------------------------------------------------------------------------------------
// Data yang ikut otomatis ke pendaftaran
// ---------------------------------------------------------------------------------------------

/// Satu kolom profil yang ikut ke pendaftaran: [kunci] seperti di `pengguna/{uid}`, [label] nama kolomnya di layar.
typedef KolomProfil = ({String kunci, String label});

/// Kolom "Data profil", berlaku untuk semua pendaftar.
///
/// Bersama [kolomJenjang] dan [kolomDataStatus] inilah satu-satunya daftar yang dipakai pratinjau data otomatis di editor
/// program dan pembagian ringkasan di formulir pendaftaran. Tes menjaga supaya semua kunci yang diwajibkan [periksaProfil]
/// ada di sini; persetujuan (`setujuData`, `setujuWali`) bukan data. `jenisKelamin` ikut tersalin bila terisi (A-176).
const List<KolomProfil> kolomDataProfil = [
  (kunci: 'adaFoto', label: 'Foto profil'),
  (kunci: 'nama', label: 'Nama lengkap'),
  (kunci: 'jenisKelamin', label: 'Jenis kelamin'),
  (kunci: 'email', label: 'Email akun'),
  (kunci: 'noHp', label: 'Nomor WhatsApp'),
  (kunci: 'instagram', label: 'Username Instagram'),
  (kunci: 'tanggalLahir', label: 'Tanggal lahir'),
  (kunci: 'negara', label: 'Negara (bila tinggal di luar negeri)'),
  (kunci: 'kotaLuar', label: 'Kota atau negara bagian (bila tinggal di luar negeri)'),
  (kunci: 'provinsi', label: 'Provinsi'),
  (kunci: 'kota', label: 'Kabupaten/kota'),
  (kunci: 'alamat', label: 'Alamat lengkap'),
  (kunci: 'kodePos', label: 'Kode pos'),
];

/// Status pendidikan itu sendiri: baris pertama "Data status" di formulir, dan judul tiap kelompok di editor.
const KolomProfil kolomJenjang = (kunci: 'jenjang', label: 'Status pendidikan');

const KolomProfil _sekolah = (kunci: 'sekolah', label: 'Asal sekolah');
const KolomProfil _minat = (kunci: 'minat', label: 'Kampus dan jurusan yang dituju');
const KolomProfil _kuliahS1 = (kunci: 's1', label: 'S1: universitas, fakultas, program studi, tahun masuk');
const KolomProfil _kuliahS2 = (kunci: 's2', label: 'S2: universitas, fakultas, program studi, tahun masuk');

/// Kolom "Data status" per jenjang.
const Map<String, List<KolomProfil>> kolomDataStatus = {
  Kontrak.jenjangSma: [_sekolah, (kunci: 'kelas', label: 'Kelas'), _minat],
  Kontrak.jenjangGapYear: [_sekolah, (kunci: 'tahunLulus', label: 'Tahun lulus'), _minat],
  Kontrak.jenjangS1: [_kuliahS1],
  Kontrak.jenjangS2: [_kuliahS1, _kuliahS2],
};

/// Kunci ini termasuk "Data status", bukan "Data profil".
bool kunciDataStatus(String kunci) => kunci == kolomJenjang.kunci || kolomDataStatus.values.any((d) => d.any((k) => k.kunci == kunci));

/// Wajib diisi, paling panjang [maks] karakter. [nama] dipakai di awal pesan, misalnya "Asal sekolah".
String? cekTeksProfil(String? v, String nama, int maks) {
  final n = rapiTeks(v).length;
  if (n == 0) return '$nama wajib diisi.';
  if (n > maks) return '$nama paling banyak $maks karakter.';
  return null;
}

/// Nama lengkap di formulir Profil: paling sedikit dua huruf, karena nama ini tercetak di sertifikat. [periksaProfil] tidak
/// memintanya, supaya akun lama tidak tertahan.
String? cekNamaProfil(String? v) {
  final galat = cekTeksProfil(v, 'Nama lengkap', Kontrak.batasNamaMaks);
  if (galat != null) return galat;
  return _huruf.allMatches(v!).length < 2 ? 'Tulis nama lengkapmu dengan huruf, sesuai yang ingin tercetak di sertifikat.' : null;
}

/// Huruf pertama [nama] untuk avatar, atau "?" bila kosong. Emoji diambil utuh.
String inisialNama(String nama) {
  final n = nama.trim();
  return n.isEmpty ? '?' : String.fromCharCode(n.runes.first).toUpperCase();
}

String? cekNoHpProfil(String? v) {
  if (rapiTeks(v).isEmpty) return 'Nomor WhatsApp wajib diisi.';
  return normalNoHpProfil(v) == null ? 'Nomor tidak valid. Contoh: 081234567890, atau +6591234567 untuk luar negeri.' : null;
}

String? cekInstagramProfil(String? v) {
  if (rapiTeks(v).isEmpty) return 'Username Instagram wajib diisi.';
  return normalInstagramProfil(v) == null ? 'Username tidak valid. Contoh: nama.kamu (huruf, angka, titik, atau garis bawah).' : null;
}

/// Wajib di formulir Profil, juga saat akun lama menyunting profilnya (A-176).
String? cekJenisKelamin(String? v) => Kontrak.daftarJenisKelamin.contains(v) ? null : 'Pilih jenis kelamin.';

String? cekTanggalLahir(String? v, DateTime sekarang) {
  if (rapiTeks(v).isEmpty) return 'Tanggal lahir wajib diisi.';
  return tanggalLahirValid(v, sekarang) ? null : 'Tanggal lahir tidak valid.';
}

String? cekAlamat(String? v) {
  final n = rapiTeks(v).length;
  if (n == 0) return 'Alamat wajib diisi.';
  if (n < Kontrak.batasAlamatMin) return 'Alamat minimal ${Kontrak.batasAlamatMin} karakter.';
  if (n > Kontrak.batasAlamatMaks) return 'Alamat paling banyak ${Kontrak.batasAlamatMaks} karakter.';
  return null;
}

String? cekKodePos(String? v) => _kodePos.hasMatch(rapiTeks(v)) ? null : 'Kode pos harus 5 angka.';

/// Tahun masuk atau tahun lulus. [nama] misalnya "Tahun masuk".
String? cekTahun(String? v, String nama, DateTime sekarang) {
  if (rapiTeks(v).isEmpty) return '$nama wajib diisi.';
  return tahunSah(v, sekarang) ? null : '$nama harus 4 angka, ${Kontrak.batasAngkatanMin} sampai ${tahunWib(sekarang)}.';
}
