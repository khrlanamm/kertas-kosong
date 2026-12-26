import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show setEquals;

import '../../data/bimbel/dasar.dart' show keMs;
import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_kabar.dart';
import '../../data/model.dart' show Pendaftar, StatusPendaftar;
import 'gambar.dart' show tipeDariBytes;
import 'validasi.dart' show normalTeksPanjang;

// Keputusan murni kabar di portal (kontrak bagian 4.17 sampai 4.19 dan 8.13): siapa yang melihat kabar, kabar mana yang
// baru, antrean popup, pertanyaan bersyarat, dan pemeriksaan isian. Aturan sasaran dan isian sama dengan
// `functions/src/bimbel/kabar/murni.ts`; server tetap memutuskan ulang semuanya.

/// Sisi terpanjang gambar jawaban dan foto di soal setelah diperkecil (piksel): cukup untuk membaca tangkapan layar atau dokumen.
const int sisiMaksGambarJawaban = 1600;

/// Pesan server untuk berkas jawaban yang ditolak (kontrak 8.13).
const String pesanGalatBerkasKabar = 'Berkas harus PDF, JPG, PNG, atau WebP dengan ukuran paling besar 2 MB.';

/// Nama unduhan berkas milik [pengirim] untuk admin, mis. "Alya Rahmawati - kartu pelajar.pdf": nama asli dari puluhan orang sering
/// sama. [pengirim] kosong berarti nama berkasnya saja. Ekstensinya di ujung, jadi tidak pernah terpotong.
String namaUnduhBerkas(String pengirim, String nama) {
  String bersih(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f\x7f]'), '-').trim();
  final orang = bersih(pengirim);
  final berkas = bersih(nama);
  return orang.isEmpty ? berkas : '${String.fromCharCodes(orang.runes.take(60)).trim()} - $berkas';
}

/// Pemilih berkas gagal membaca isinya, mis. berkas di Google Drive atau iCloud saat jaringan putus.
const String pesanBerkasTidakTerbaca = 'Berkas tidak bisa dibaca. Coba pilih ulang.';

const String pesanBukanPdf = 'Berkas ini bukan PDF. Buka berkasnya, simpan sebagai PDF, lalu pilih lagi.';

const String pesanJenisBerkasKabar = 'Berkas harus PDF atau foto JPG, PNG, atau WebP.';

/// PDF yang ditolak karena ukurannya [byte]; hanya gambar yang bisa diperkecil portal sendiri.
String pesanBerkasTerlaluBesar(int byte) {
  final ukuran = ukuranBerkasTeks(byte);
  final sebab = ukuran == '2,0 MB' ? 'sedikit di atas 2 MB' : '$ukuran, padahal paling besar 2 MB';
  return 'Ukuran berkas ini $sebab. Perkecil dulu, misalnya dengan mengurangi halamannya.';
}

/// Pengganti yang ditolak karena [alasan] selagi berkas yang sah masih ada: hanya catatan, bukan galat yang menahan kiriman.
String catatanBerkasDitolak(String alasan, {String? nama, String benda = 'Berkas'}) =>
    '${nama == null ? '' : '$nama tidak dipakai. '}$alasan $benda sebelumnya tetap dipakai.';

/// Pesan server saat formulir diubah admin di tengah pengiriman (`aborted`).
const String pesanFormulirBerubah = 'Formulir baru saja diubah. Kirim ulang jawabanmu.';

String pesanWajibKabar(String label) => 'Pertanyaan "$label" wajib diisi.';

String pesanTeksPanjangKabar(String label, int maks) => 'Jawaban "$label" maksimal $maks karakter.';

/// Galat yang ditulis tepat di bawah isiannya. Pertanyaannya tidak diulang: label yang panjang akan mendorong "wajib diisi" keluar dari
/// tiga baris yang tersedia.
const String pesanWajibSingkat = 'Wajib diisi.';

String pesanTeksPanjangSingkat(int maks) => 'Maksimal $maks karakter.';

const String pesanSatuPilihanKabar = 'Pertanyaan ini hanya boleh dijawab satu pilihan.';

// ---------------------------------------------------------------------------------------------
// Anggota dan sasaran

/// Keanggotaan diterima akun ini di satu program: peran efektif dan kelas (kelas hanya untuk peserta). `sejak` = waktu diterima
/// (waktu daftar bila tidak tercatat). `hadirSeminar` = kehadirannya di seminar sudah tercatat; null di program bimbel.
typedef AnggotaKabar = ({String programId, String peran, String? kelas, DateTime? sejak, bool? hadirSeminar});

/// Peran efektif dari teks peran pendaftar: kosong dibaca peserta, nilai tak dikenal null (sama dengan `peranPendaftar`).
String? peranEfektif(String peran) {
  if (peran.isEmpty) return Kontrak.peranPeserta;
  return Kontrak.daftarPeran.contains(peran) ? peran : null;
}

/// Program tempat akun ini diterima, dari pendaftaran milik sendiri (kueri collection group `pendaftar`): paling banyak
/// [maks] yang terbaru menurut waktu daftar. Pendaftar berperan rusak dilewati (sama dengan `anggotaDariPendaftar`).
List<AnggotaKabar> anggotaKabarDari(List<Pendaftar> daftar, {int maks = 10}) {
  final diterima = [
    for (final p in daftar)
      if (p.status == StatusPendaftar.diterima && p.programId.isNotEmpty && peranEfektif(p.peran) != null) p,
  ];
  diterima.sort((a, b) {
    final x = a.dibuat;
    final y = b.dibuat;
    if (x == null && y == null) return a.programId.compareTo(b.programId);
    if (x == null) return 1;
    if (y == null) return -1;
    return y.compareTo(x);
  });
  final hasil = <AnggotaKabar>[];
  final terlihat = <String>{};
  for (final p in diterima) {
    if (hasil.length >= maks) break;
    if (!terlihat.add(p.programId)) continue;
    final peran = peranEfektif(p.peran)!;
    hasil.add((
      programId: p.programId,
      peran: peran,
      kelas: peran == Kontrak.peranPeserta ? p.kelas : null,
      sejak: p.diputuskanPada ?? p.dibuat,
      hadirSeminar: p.seminar ? p.sudahHadir : null,
    ));
  }
  return hasil;
}

/// Apakah [anggota] termasuk [sasaran]. Larik kosong = semua; saringan kelas hanya menyaring peserta, dan peserta tanpa
/// kelas tidak termasuk sasaran berkelas (sama dengan `sasaranCocok` server).
bool sasaranCocok(SasaranKabar sasaran, AnggotaKabar anggota) {
  if (sasaran.peran.isNotEmpty && !sasaran.peran.contains(anggota.peran)) return false;
  if (sasaran.kelas.isEmpty || anggota.peran != Kontrak.peranPeserta) return true;
  final kelas = anggota.kelas;
  return kelas != null && sasaran.kelas.contains(kelas);
}

/// `baru` tidak mengecualikan siapa pun yang termasuk `lama` (sama dengan `sasaranMeluas` server).
bool sasaranMeluas(SasaranKabar lama, SasaranKabar baru) {
  bool lebar(List<String> l, List<String> b) => b.isEmpty || (l.isNotEmpty && l.every(b.contains));
  return lebar(lama.peran, baru.peran) && lebar(lama.kelas, baru.kelas);
}

// ---------------------------------------------------------------------------------------------
// Tampil, terbuka, dan baru

/// Kabar tampil untuk [anggota] (null untuk kabar umum): terbit, waktu mulai sudah tiba, dan (kabar program) sasarannya cocok.
/// Survei sertifikat seminar hanya tampil untuk peserta yang sudah tercatat hadir (A-217, sama dengan `syaratBerlaku` server).
bool kabarTampil(Kabar k, AnggotaKabar? anggota, DateTime sekarang) {
  final mulai = k.mulai;
  if (k.status != StatusKabar.terbit || mulai == null || mulai.isAfter(sekarang)) return false;
  if (k.umum) return true;
  if (anggota == null || anggota.programId != k.programId || !sasaranCocok(k.sasaran, anggota)) return false;
  return k.formulir?.syaratSertifikat != true || anggota.hadirSeminar != false;
}

/// `mulai <= sekarang < sampai` (sampai kosong = tanpa batas).
bool dalamJendelaKabar(Kabar k, DateTime sekarang) {
  final mulai = k.mulai;
  final sampai = k.sampai;
  if (mulai == null || mulai.isAfter(sekarang)) return false;
  return sampai == null || sekarang.isBefore(sampai);
}

/// Formulir bisa dijawab sekarang (urutan pemeriksaan sama dengan `periksaTerbuka` server, tanpa sasaran).
bool formulirTerbuka(Kabar k, DateTime sekarang) => k.status == StatusKabar.terbit && k.berformulir && !k.umum && dalamJendelaKabar(k, sekarang);

/// Waktu kabar dianggap baru: yang lebih akhir dari waktu terbit dan waktu mulai.
DateTime? waktuBaruKabar(Kabar k) {
  final mulai = k.mulai;
  final terbit = k.terbitPada ?? mulai;
  if (mulai == null) return terbit;
  if (terbit == null) return mulai;
  return terbit.isAfter(mulai) ? terbit : mulai;
}

/// Satu kabar yang terlihat akun ini, dengan keanggotaan programnya (null untuk kabar umum) dan jawabannya bila sudah mengisi.
class ButirKabar {
  const ButirKabar({required this.kabar, this.anggota, this.jawaban, this.programSelesai = false});

  final Kabar kabar;
  final AnggotaKabar? anggota;
  final JawabanKabar? jawaban;

  /// Program asalnya sudah selesai.
  final bool programSelesai;

  bool get sudahDiisi => jawaban != null;

  /// Sudah menanggapi, tetapi belum satu pertanyaan pun terjawab, mis. pertanyaannya ditambahkan sesudah ia menekan tombol konfirmasi.
  bool get tanpaJawaban => sudahDiisi && jawabanKosong(kabar.formulir ?? const FormulirKabar(), jawaban!.isian);

  /// Pesan penerimaan program yang sudah selesai (A-199): tidak muncul dan tidak dihitung lagi, tetapi tetap bisa dibaca di halaman
  /// Kabar.
  bool get penerimaanLewat => kabar.penerimaan && programSelesai;
}

/// Kabar baru (dihitung lonceng): masih dalam jendela waktunya, formulir belum diisi, popup info belum dikonfirmasi, dan
/// terbit, mulai, atau (kabar program) orangnya baru diterima setelah `terakhirDilihat`. Tanpa dokumen bacaan semua kabar
/// dihitung; selama `terakhirDilihat` masih menunggu waktu server (baru saja ditandai) tidak ada yang dihitung. Pesan
/// penerimaan (A-183) terus dihitung selama belum dijawab dan programnya belum selesai, walau halaman Kabar sudah dibuka; [penerimaanTetap] false
/// mengabaikan aturan itu (dipakai untuk memutuskan perlu-tidaknya menulis `terakhirDilihat`, supaya pesan yang belum dijawab
/// tidak memicu tulisan berulang).
bool kabarBaru(ButirKabar b, BacaanKabar? bacaan, DateTime sekarang, {bool penerimaanTetap = true}) {
  final k = b.kabar;
  if (!dalamJendelaKabar(k, sekarang) || b.penerimaanLewat) return false;
  if (k.jenis == JenisKabar.formulir && b.sudahDiisi) return false;
  if (penerimaanTetap && k.penerimaan && k.berformulir) return true;
  if (bacaan == null) return true;
  if (bacaan.sudahDikonfirmasi(k)) return false;
  final dilihat = bacaan.terakhirDilihat;
  if (dilihat == null) return false;
  bool sesudahDilihat(DateTime? w) => w != null && w.isAfter(dilihat);
  return sesudahDilihat(waktuBaruKabar(k)) || sesudahDilihat(b.anggota?.sejak);
}

/// Popup yang masih perlu tampil, menurut waktu mulai (paling awal dulu): popup dalam jendela waktunya yang tidak ditunda
/// selama sesi ini ([ditunda]: formulir yang ditutup dengan **Nanti** atau baru dikirim, info yang baru dikonfirmasi, dan yang
/// antre saat **Lewati semua** ditekan); formulir yang belum diisi; info yang belum dikonfirmasi. Pesan penerimaan program yang
/// sudah selesai tidak ikut.
List<ButirKabar> antreanPopupKabar(List<ButirKabar> butir, BacaanKabar? bacaan, DateTime sekarang, {Set<String> ditunda = const {}}) {
  bool perlu(ButirKabar b) {
    final k = b.kabar;
    if (!k.popup || b.penerimaanLewat || !dalamJendelaKabar(k, sekarang) || ditunda.contains(k.kunciTerbit)) return false;
    if (k.jenis == JenisKabar.formulir) return formulirTerbuka(k, sekarang) && !b.sudahDiisi;
    return !(bacaan?.sudahDikonfirmasi(k) ?? false);
  }

  final hasil = [for (final b in butir) if (perlu(b)) b];
  hasil.sort((a, b) {
    final c = a.kabar.mulai!.compareTo(b.kabar.mulai!);
    return c != 0 ? c : a.kabar.kunciBacaan.compareTo(b.kabar.kunciBacaan);
  });
  return hasil;
}

/// Semua kabar akun ini dan status bacanya pada saat [sekarang].
class KeadaanKabar {
  const KeadaanKabar({this.butir = const [], this.bacaan, required this.sekarang});

  /// Kabar yang terlihat, terbaru dulu.
  final List<ButirKabar> butir;

  /// Null bila dokumen bacaan belum ada.
  final BacaanKabar? bacaan;
  final DateTime sekarang;

  bool baru(ButirKabar b) => kabarBaru(b, bacaan, sekarang);

  int get belumDibaca => butir.where(baru).length;

  /// Membuka halaman Kabar perlu menulis `terakhirDilihat`: dokumen belum ada dan ada kabar yang terlihat, atau ada kabar baru
  /// dan tanda sebelumnya sudah tersimpan.
  bool get perluDitandai {
    final b = bacaan;
    if (b == null) return butir.isNotEmpty;
    return !b.tertunda && butir.any((x) => kabarBaru(x, bacaan, sekarang, penerimaanTetap: false));
  }

  List<ButirKabar> antreanPopup({Set<String> ditunda = const {}}) => antreanPopupKabar(butir, bacaan, sekarang, ditunda: ditunda);
}

/// Susun [KeadaanKabar] dari kabar umum, kabar per program, dan jawaban per program milik akun ini. [selesai] = id program yang sudah
/// selesai.
KeadaanKabar susunKeadaanKabar({
  required List<AnggotaKabar> anggota,
  required List<Kabar> kabarUmum,
  required Map<String, List<Kabar>> kabarProgram,
  required Map<String, List<JawabanKabar>> jawaban,
  required BacaanKabar? bacaan,
  required DateTime sekarang,
  Set<String> selesai = const {},
}) {
  final butir = <ButirKabar>[
    for (final k in kabarUmum)
      if (kabarTampil(k, null, sekarang)) ButirKabar(kabar: k),
  ];
  for (final a in anggota) {
    final milik = {for (final j in jawaban[a.programId] ?? const <JawabanKabar>[]) j.kabarId: j};
    for (final k in kabarProgram[a.programId] ?? const <Kabar>[]) {
      if (kabarTampil(k, a, sekarang)) butir.add(ButirKabar(kabar: k, anggota: a, jawaban: milik[k.id], programSelesai: selesai.contains(a.programId)));
    }
  }
  final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  butir.sort((a, b) {
    final c = (waktuBaruKabar(b.kabar) ?? epoch).compareTo(waktuBaruKabar(a.kabar) ?? epoch);
    return c != 0 ? c : a.kabar.kunciBacaan.compareTo(b.kabar.kunciBacaan);
  });
  return KeadaanKabar(butir: butir, bacaan: bacaan, sekarang: sekarang);
}

/// Daftar `dikonfirmasi` yang siap ditulis: hanya kunci berbentuk sah, tanpa duplikat (kemunculan terakhir dipertahankan),
/// dan paling banyak `Kontrak.batasBacaanDikonfirmasiMaks` butir terbaru (yang tertua dibuang).
List<String> rapikanDikonfirmasi(Iterable<String> daftar) {
  final pola = RegExp(Kontrak.polaKunciBacaanKabar);
  final unik = <String>[];
  for (final k in daftar) {
    if (!pola.hasMatch(k)) continue;
    unik.remove(k);
    unik.add(k);
  }
  final lebih = unik.length - Kontrak.batasBacaanDikonfirmasiMaks;
  return lebih > 0 ? unik.sublist(lebih) : unik;
}

// ---------------------------------------------------------------------------------------------
// Isian formulir anggota

/// Opsi siap pakai "Skala 1-5" untuk penilaian. Id tetap `skala1` sampai `skala5` (nilai 1 sampai 5) supaya rata-rata di
/// hasil tetap benar walau label opsinya diubah.
const List<OpsiKabar> opsiSkala5 = [
  OpsiKabar(id: 'skala1', label: '1 - Sangat kurang'),
  OpsiKabar(id: 'skala2', label: '2 - Kurang'),
  OpsiKabar(id: 'skala3', label: '3 - Cukup'),
  OpsiKabar(id: 'skala4', label: '4 - Baik'),
  OpsiKabar(id: 'skala5', label: '5 - Sangat baik'),
];

/// Nilai 1 sampai 5 per id opsi bila [p] pertanyaan Skala 1-5: pilihan tunggal yang id opsinya tepat [opsiSkala5] menurut
/// urutan (labelnya boleh diubah). Null bila bukan.
Map<String, int>? nilaiSkala5(PertanyaanKabar p) {
  if (p.jenis != JenisPertanyaan.pilihan || p.banyak || p.opsi.length != opsiSkala5.length) return null;
  for (var i = 0; i < opsiSkala5.length; i++) {
    if (p.opsi[i].id != opsiSkala5[i].id) return null;
  }
  return {for (var i = 0; i < opsiSkala5.length; i++) opsiSkala5[i].id: i + 1};
}

bool _isianKosong(IsianKabar? i) => i == null || (i.teks ?? '').trim().isEmpty && (i.pilihan ?? const []).isEmpty && i.berkas == null;

/// Formulir [f] berpertanyaan, dan tidak satu pun terjawab di [isian] yang tersimpan.
bool jawabanKosong(FormulirKabar f, Map<String, IsianKabar> isian) => f.pertanyaan.isNotEmpty && isian.values.every(_isianKosong);

/// Banyak pertanyaan [f] yang tampil menurut pilihan tersimpan [j] tetapi belum terjawab di sana.
int belumDijawab(FormulirKabar f, JawabanKabar? j) {
  final isian = j?.isian ?? const <String, IsianKabar>{};
  final tampil = pertanyaanTampil(f, {for (final e in isian.entries) e.key: ?e.value.pilihan});
  return tampil.where((id) => _isianKosong(isian[id])).length;
}

/// Id pertanyaan yang tampil untuk jawaban pilihan [pilihan] (sama dengan `pertanyaanTampil` server).
Set<String> pertanyaanTampil(FormulirKabar f, Map<String, List<String>> pilihan) {
  final tampil = <String>{};
  for (final p in f.pertanyaan) {
    final t = p.tampilJika;
    if (t == null || (pilihan[t.id] ?? const <String>[]).contains(t.nilai)) tampil.add(p.id);
  }
  return tampil;
}

/// Galat isian per id pertanyaan, hanya untuk pertanyaan yang tampil. Urutan dan aturannya sama dengan `putuskanIsian` server; kalimatnya
/// lebih pendek karena tampil di bawah isiannya ([pesanWajibSingkat]).
/// [berkasAda] = pertanyaan berkas yang punya berkas baru atau berkas tersimpan.
Map<String, String> galatIsianKabar(
  FormulirKabar f, {
  required Map<String, String> teks,
  required Map<String, List<String>> pilihan,
  Set<String> berkasAda = const {},
}) {
  final tampil = pertanyaanTampil(f, pilihan);
  final galat = <String, String>{};
  for (final p in f.pertanyaan) {
    if (!tampil.contains(p.id)) continue;
    switch (p.jenis) {
      case JenisPertanyaan.teks:
        final t = normalTeksPanjang(teks[p.id] ?? '');
        if (t.length > p.maksTeks) {
          galat[p.id] = pesanTeksPanjangSingkat(p.maksTeks);
        } else if (p.wajib && t.isEmpty) {
          galat[p.id] = pesanWajibSingkat;
        }
      case JenisPertanyaan.pilihan:
        final d = pilihan[p.id] ?? const <String>[];
        if (!p.banyak && d.length > 1) {
          galat[p.id] = pesanSatuPilihanKabar;
        } else if (p.wajib && d.isEmpty) {
          galat[p.id] = pesanWajibSingkat;
        }
      case JenisPertanyaan.berkas:
        if (p.wajib && !berkasAda.contains(p.id)) galat[p.id] = pesanWajibSingkat;
    }
  }
  return galat;
}

/// Isian teks dan pilihan untuk `kelolaKabar.jawab`: hanya pertanyaan yang tampil; teks dinormalkan (kosong tetap dikirim,
/// artinya tidak dijawab) dan pilihan diurutkan menurut urutan opsi (pilihan kosong tidak dikirim).
({Map<String, String> teks, Map<String, List<String>> pilihan}) isianKirimKabar(
  FormulirKabar f, {
  required Map<String, String> teks,
  required Map<String, List<String>> pilihan,
}) {
  final tampil = pertanyaanTampil(f, pilihan);
  final hasilTeks = <String, String>{};
  final hasilPilihan = <String, List<String>>{};
  for (final p in f.pertanyaan) {
    if (!tampil.contains(p.id)) continue;
    if (p.jenis == JenisPertanyaan.teks) {
      hasilTeks[p.id] = normalTeksPanjang(teks[p.id] ?? '');
    } else if (p.jenis == JenisPertanyaan.pilihan) {
      final dipilih = pilihan[p.id] ?? const <String>[];
      final urut = [for (final o in p.opsi) if (dipilih.contains(o.id)) o.id];
      if (urut.isNotEmpty) hasilPilihan[p.id] = urut;
    }
  }
  return (teks: hasilTeks, pilihan: hasilPilihan);
}

/// Tipe berkas jawaban menurut tanda tangan byte (sama dengan `deteksiTipeBerkas` server): PDF, JPEG, PNG, atau WebP.
String? tipeBerkasJawaban(Uint8List b) {
  if (b.length >= 5 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46 && b[4] == 0x2d) return 'application/pdf';
  return tipeDariBytes(b);
}

/// Nama berkas yang dikirim (server menolak nama kosong, lebih dari 200 karakter, atau berkarakter kendali).
String namaBerkasJawaban(String nama) {
  final n = nama.replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), '').trim();
  if (n.isEmpty) return 'berkas';
  return n.length > Kontrak.batasJawabanBerkasNamaMaks ? n.substring(n.length - Kontrak.batasJawabanBerkasNamaMaks) : n;
}

/// Nama berkas untuk gambar jawaban: setelah diperkecil isinya berjenis [tipe], jadi ekstensinya harus cocok.
String namaGambarJawaban(String nama, String tipe) {
  const ekstensi = {'image/jpeg': ['jpg', 'jpeg'], 'image/png': ['png'], 'image/webp': ['webp']};
  const ekstensiGambar = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'gif', 'bmp', 'avif'};
  final bersih = namaBerkasJawaban(nama);
  final cocok = ekstensi[tipe];
  if (cocok == null) return bersih;
  final titik = bersih.lastIndexOf('.');
  final lama = titik < 0 ? '' : bersih.substring(titik + 1).toLowerCase();
  if (cocok.contains(lama)) return bersih;
  // Titik biasa di tengah nama ("nilai 3.12") bukan ekstensi.
  final pokok = ekstensiGambar.contains(lama) ? bersih.substring(0, titik) : bersih;
  // Bila terlalu panjang, [namaBerkasJawaban] membuang bagian depan, jadi ekstensinya tetap utuh.
  return namaBerkasJawaban('${pokok.isEmpty ? 'berkas' : pokok}.${cocok.first}');
}

/// Ekstensi yang ditawarkan pemilih berkas jawaban.
const List<String> ekstensiBerkasJawaban = ['pdf', 'jpg', 'jpeg', 'png', 'webp'];

/// Label opsi [id] pada pertanyaan [q]; id apa adanya bila opsinya sudah tidak ada.
String labelOpsiKabar(PertanyaanKabar q, String id) {
  for (final o in q.opsi) {
    if (o.id == id) return o.label;
  }
  return id;
}

/// Ukuran berkas yang mudah dibaca, mis. `180 KB` atau `1,8 MB`.
String ukuranBerkasTeks(int byte) {
  if (byte < 1024) return '$byte B';
  if (byte < 1024 * 1024) return '${(byte / 1024).round()} KB';
  return '${(byte / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
}

// ---------------------------------------------------------------------------------------------
// Editor admin

/// Satu hal yang salah di formulir: `id` pertanyaannya, `bagian` kartunya (`label`, `keterangan`, `opsi`, `teks` untuk batas
/// karakter, atau `syarat`), dan kalimat lengkapnya. Yang menyangkut seluruh formulir ber-id null dengan bagian kosong.
typedef GalatFormulir = ({String? id, String bagian, String pesan});

/// Yang salah di formulir sebelum disimpan (sama dengan `galatFormulirKabar` server ditambah batas jumlah pertanyaan dan
/// panjang label), dalam kalimat untuk admin. Kosong = sah.
List<GalatFormulir> periksaFormulirEditor(FormulirKabar f) {
  final g = <GalatFormulir>[];
  void tambah(String? id, String bagian, String pesan) => g.add((id: id, bagian: bagian, pesan: pesan));
  if (f.pertanyaan.isEmpty) tambah(null, '', 'Kabar formulir butuh minimal satu pertanyaan.');
  if (f.pertanyaan.length > Kontrak.batasKabarPertanyaanMaks) {
    tambah(null, '', 'Paling banyak ${Kontrak.batasKabarPertanyaanMaks} pertanyaan per formulir.');
  }
  var berkas = 0;
  for (var i = 0; i < f.pertanyaan.length; i++) {
    final p = f.pertanyaan[i];
    final nama = 'Pertanyaan ${i + 1}';
    if (p.label.trim().isEmpty) tambah(p.id, 'label', '$nama: tulis pertanyaannya.');
    if (p.label.trim().length > Kontrak.batasKabarLabelMaks) {
      tambah(p.id, 'label', '$nama: paling banyak ${Kontrak.batasKabarLabelMaks} karakter.');
    }
    if (p.keterangan.trim().length > Kontrak.batasKabarKeteranganMaks) {
      tambah(p.id, 'keterangan', '$nama: keterangan paling banyak ${Kontrak.batasKabarKeteranganMaks} karakter.');
    }
    if (p.jenis == JenisPertanyaan.pilihan) {
      if (p.opsi.length < Kontrak.batasKabarOpsiMin || p.opsi.length > Kontrak.batasKabarOpsiMaks) {
        tambah(p.id, 'opsi', '$nama: pilihan butuh ${Kontrak.batasKabarOpsiMin} sampai ${Kontrak.batasKabarOpsiMaks} opsi.');
      }
      for (final o in p.opsi) {
        if (o.label.trim().isEmpty) {
          tambah(p.id, 'opsi', '$nama: setiap opsi butuh label.');
          break;
        }
        if (o.label.trim().length > Kontrak.batasKabarOpsiLabelMaks) {
          tambah(p.id, 'opsi', '$nama: label opsi paling banyak ${Kontrak.batasKabarOpsiLabelMaks} karakter.');
          break;
        }
      }
    }
    if (p.jenis == JenisPertanyaan.teks && (p.maksTeks < 1 || p.maksTeks > Kontrak.batasKabarTeksMaks)) {
      tambah(p.id, 'teks', '$nama: batas karakter 1 sampai ${Kontrak.batasKabarTeksMaks}.');
    }
    if (p.jenis == JenisPertanyaan.berkas) berkas++;
    if (galatSyaratTampil(f.pertanyaan, i) case final s?) tambah(p.id, 'syarat', '$nama: $s');
  }
  if (berkas > Kontrak.batasKabarBerkasMaks) {
    tambah(null, '', 'Paling banyak ${Kontrak.batasKabarBerkasMaks} pertanyaan unggah berkas per formulir.');
  }
  return g;
}

/// Kalimat-kalimat [periksaFormulirEditor]. Kosong = sah.
List<String> galatFormulirEditor(FormulirKabar f) => [for (final g in periksaFormulirEditor(f)) g.pesan];

/// Sebab syarat tampil pertanyaan ke-[indeks] tidak berlaku, sebagai lanjutan "Pertanyaan 2: "; null bila tanpa syarat atau
/// syaratnya berlaku. Rujukannya harus pertanyaan pilihan SEBELUMNYA yang tidak bersyarat, dan opsinya masih ada.
String? galatSyaratTampil(List<PertanyaanKabar> pertanyaan, int indeks) {
  final t = pertanyaan[indeks].tampilJika;
  if (t == null) return null;
  for (final r in rujukanSyaratTampil(pertanyaan, indeks)) {
    if (r.id != t.id) continue;
    return r.opsi.any((o) => o.id == t.nilai) ? null : 'pilih jawaban yang membuat pertanyaan ini tampil.';
  }
  return 'syarat tampil hanya boleh merujuk pertanyaan pilihan sebelumnya yang tidak bersyarat.';
}

/// Pertanyaan yang boleh dirujuk syarat tampil pertanyaan ke-[indeks]: pertanyaan pilihan SEBELUMNYA yang tidak bersyarat.
List<PertanyaanKabar> rujukanSyaratTampil(List<PertanyaanKabar> pertanyaan, int indeks) => [
  for (var i = 0; i < indeks && i < pertanyaan.length; i++)
    if (pertanyaan[i].jenis == JenisPertanyaan.pilihan && !pertanyaan[i].bersyarat) pertanyaan[i],
];

/// Galat perubahan pada kabar yang sudah dijawab (sama dengan kunci `rencanaSimpan` server). Kosong = boleh disimpan.
List<String> galatPerubahanTerkunci(
  Kabar lama, {
  required JenisKabar jenis,
  required DateTime mulai,
  required FormulirKabar? formulir,
  required SasaranKabar sasaran,
}) {
  if (!lama.dijawab) return const [];
  final g = <String>[];
  final fLama = lama.formulir;
  if (lama.jenis != jenis ||
      lama.mulai?.millisecondsSinceEpoch != mulai.millisecondsSinceEpoch ||
      fLama == null ||
      formulir == null ||
      fLama.syaratSertifikat != formulir.syaratSertifikat) {
    g.add('Kabar ini sudah dijawab; jenis, waktu mulai, dan syarat sertifikat tidak bisa diubah.');
  }
  if (fLama != null && formulir != null) {
    final pLama = fLama.pertanyaan;
    final pBaru = formulir.pertanyaan;
    var rusak = pBaru.length < pLama.length;
    for (var i = 0; !rusak && i < pLama.length; i++) {
      if (pLama[i].intiTerkunci != pBaru[i].intiTerkunci) rusak = true;
    }
    if (rusak) {
      g.add('Formulir sudah dijawab; pertanyaan tidak bisa dihapus atau diubah jenisnya.');
    } else if (pBaru.skip(pLama.length).any((p) => p.wajib)) {
      g.add('Formulir sudah dijawab; pertanyaan baru tidak boleh wajib.');
    }
  }
  if (!sasaranMeluas(lama.sasaran, sasaran)) g.add('Kabar ini sudah dijawab; sasarannya hanya bisa diperluas.');
  return g;
}

/// Pertanyaan dan label konfirmasi [a] dan [b] sama menurut yang disimpan server.
bool formulirSama(FormulirKabar? a, FormulirKabar? b) {
  String? isi(FormulirKabar? f) => f == null ? null : jsonEncode({...f.keMapSimpan(), 'labelKonfirmasi': f.labelKonfirmasi.trim()});
  return isi(a) == isi(b);
}

/// Pertanyaan [a] dan [b] sama: label tombol konfirmasi dan syarat sertifikat tidak ikut dibandingkan, karena tidak mengubah yang
/// dijawab anggota.
bool pertanyaanSama(FormulirKabar? a, FormulirKabar? b) {
  String isi(FormulirKabar? f) => jsonEncode([for (final p in f?.pertanyaan ?? const <PertanyaanKabar>[]) p.keMapSimpan()]);
  return isi(a) == isi(b);
}

/// Isi [a] dan [b] sama menurut yang disimpan server: judul, isi, jenis, popup, waktu, sasaran, dan formulirnya. Status, jumlah
/// jawaban, dan stempel waktu tidak dibandingkan, jadi Terbitkan, Tarik, dan jawaban baru bukan perubahan isi.
bool isiKabarSama(Kabar? a, Kabar? b) {
  if (a == null || b == null) return a == null && b == null;
  return a.judul.trim() == b.judul.trim() &&
      normalTeksPanjang(a.isi) == normalTeksPanjang(b.isi) &&
      a.jenis == b.jenis &&
      a.popup == b.popup &&
      keMs(a.mulai) == keMs(b.mulai) &&
      keMs(a.sampai) == keMs(b.sampai) &&
      setEquals(a.sasaran.peran.toSet(), b.sasaran.peran.toSet()) &&
      setEquals(a.sasaran.kelas.toSet(), b.sasaran.kelas.toSet()) &&
      formulirSama(a.formulir, b.formulir);
}

/// Teks dari orang lain sebagai isi Markdown: tampil persis seperti diketik. Kurung biasa dan `[` TIDAK diberi garis miring
/// (`\(` dan `\[` memulai rumus); spasi lebar nol memutus alamat polos dan `<...>`.
String teksPolosMarkdown(String s) => s
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim()
    .replaceAllMapped(RegExp(r'[\\`*_\]!<>#|~{}$&]'), (m) => '\\${m[0]}')
    .replaceAllMapped(RegExp(r'://|www\.|@|<', caseSensitive: false), (m) => '${m[0]![0]}\u200B${m[0]!.substring(1)}');

/// Tabel Markdown peringkat tryout: kolom Peringkat, Nama, dan Skor. Nama diisi peserta sendiri, jadi ditulis sebagai teks polos.
String tabelPeringkatMarkdown(List<({int peringkat, String nama, String skor})> baris) {
  String sel(String s) => s.replaceAll('|', r'\|').replaceAll('\n', ' ');
  return [
    '| Peringkat | Nama | Skor |',
    '| ---: | --- | ---: |',
    for (final b in baris) '| ${b.peringkat} | ${teksPolosMarkdown(b.nama)} | ${sel(b.skor)} |',
  ].join('\n');
}
