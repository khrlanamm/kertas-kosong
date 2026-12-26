import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_sertifikat.dart';
import '../csv.dart' show selCsv;
import 'tautan.dart' show tautanHttps;

// Keputusan murni sertifikat di portal (kontrak bagian 3, 4.20 sampai 4.22, dan 8.13): kode, templat nomor, centang
// "Minimal hadir", CSV untuk Canva, nama berkas QR, dan penguraian tautan berkas yang ditempel admin. Aturan kode dan nomor
// sama dengan `functions/src/bimbel/sertifikat/murni.ts` dan `skema.ts`; server tetap memeriksa ulang semuanya.

final RegExp _kode = RegExp(Kontrak.polaKodeSertifikat);
final RegExp _nomor = RegExp(Kontrak.polaNomorSertifikat);
final RegExp _templat = RegExp(Kontrak.polaTemplatNomorSertifikat);

// Pesan server (kontrak 8.3 dan 8.13) yang juga dipakai portal sebelum memanggil server.

const String pesanSertifikatTidakAda = 'Sertifikat tidak ditemukan.';
const String pesanSertifikatDicabut = 'Sertifikat ini sudah dicabut.';
const String pesanSertifikatBelumTerbuka = 'Sertifikat belum bisa dibuka. Tunggu kabar dari panitia.';
const String pesanSertifikatBelumAdaBerkas = 'Berkas sertifikat belum tersedia. Tunggu kabar dari panitia.';
const String pesanSertifikatSurvei = 'Isi survei dulu untuk membuka sertifikat.';
const String pesanTemplatNomor =
    'Templat nomor sertifikat harus memuat tepat satu {n} (nomor urut), paling panjang ${Kontrak.batasSertifikatTemplatMaks} karakter, '
    'dan hanya huruf, angka, spasi, atau . / _ ( ) -. Awali dengan huruf, angka, atau {n}, dan jangan akhiri dengan / _ ( atau -.';
const String pesanNomorSertifikat =
    'Nomor sertifikat 1 sampai ${Kontrak.batasSertifikatNomorMaks} karakter: huruf, angka, spasi, atau . / _ ( ) -, diawali huruf atau angka, '
    'dan tidak diakhiri / _ ( atau -.';
const String pesanNomorDipakai = 'Nomor ini sudah dipakai sertifikat lain di program ini.';

// ---------------------------------------------------------------------------------------------
// Kode dan URL verifikasi

/// Kode tersimpan yang sah: 12 karakter Crockford base32 huruf besar, tanpa strip.
bool kodeSertifikatSah(Object? v) => v is String && _kode.hasMatch(v);

/// Normalkan kode yang diketik atau dipindai: huruf besar, tanpa spasi dan strip, O menjadi 0, I dan L menjadi 1. Null bila
/// hasilnya bukan kode sah (sama dengan `normalkanKode` server).
String? normalkanKodeSertifikat(Object? v) {
  if (v is! String || v.length > 64) return null;
  final k = v.toUpperCase().replaceAll(RegExp(r'[\s-]'), '').replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');
  return kodeSertifikatSah(k) ? k : null;
}

/// Kode tampil `XXXX-XXXX-XXXX`. Kode yang bukan 12 karakter dikembalikan apa adanya.
String formatKodeSertifikat(String kode) =>
    kode.length == Kontrak.batasSertifikatKodePanjang ? '${kode.substring(0, 4)}-${kode.substring(4, 8)}-${kode.substring(8)}' : kode;

/// URL verifikasi publik yang dicetak sebagai QR di sertifikat.
String urlVerifikasiSertifikat(String kode) => '${Kontrak.urlVerifikasiSertifikat}${formatKodeSertifikat(kode)}';

// ---------------------------------------------------------------------------------------------
// Nomor dan templat

/// Nomor sertifikat sah: 1..60 karakter menurut `Kontrak.polaNomorSertifikat`.
bool nomorSertifikatSah(Object? v) => v is String && v.isNotEmpty && v.length <= Kontrak.batasSertifikatNomorMaks && _nomor.hasMatch(v);

/// Pembanding nomor di satu program: huruf besar kecil dan spasi tidak membedakan nomor (A-203; sama dengan `kunciNomor`
/// server). Hanya untuk membandingkan; nomor yang disimpan dan dicetak tetap seperti yang diketik.
String kunciNomorSertifikat(String nomor) => nomor.toUpperCase().replaceAll(RegExp(r'\s+'), '');

/// Isi `{n}` (kemunculan pertama) dengan nomor urut [n], minimal tiga digit (`001`).
String isiTemplatNomor(String templat, int n) => templat.replaceFirst('{n}', n.toString().padLeft(Kontrak.batasSertifikatNomorDigit, '0'));

/// Templat nomor sah: 3..50 karakter, tepat satu `{n}`, karakter lain karakter nomor, dan isian `001` adalah nomor sah
/// (sama dengan `templatNomorValid` server).
bool templatNomorSah(Object? v) {
  if (v is! String || v.length < 3 || v.length > Kontrak.batasSertifikatTemplatMaks) return false;
  if (!_templat.hasMatch(v) || v.indexOf('{n}') != v.lastIndexOf('{n}')) return false;
  return nomorSertifikatSah(isiTemplatNomor(v, 1));
}

/// [jumlah] nomor baru dari [templat], berurutan mulai `001`, melewati nomor yang sudah dipakai di program ([dipakai],
/// termasuk sertifikat yang dicabut).
List<String> nomorBerurutan(String templat, int jumlah, Set<String> dipakai) {
  final kunci = {for (final d in dipakai) kunciNomorSertifikat(d)};
  final hasil = <String>[];
  for (var n = 1; hasil.length < jumlah; n++) {
    final nomor = isiTemplatNomor(templat, n);
    if (!kunci.contains(kunciNomorSertifikat(nomor))) hasil.add(nomor);
  }
  return hasil;
}

// ---------------------------------------------------------------------------------------------
// Calon dan isian

/// Label peran bawaan yang dicetak di sertifikat.
String labelPeranSertifikat(String peran) => switch (peran) {
  Kontrak.peranTentor => 'Tentor',
  Kontrak.peranFasilitator => 'Fasilitator',
  _ => 'Peserta',
};

/// Calon bisa disiapkan sekarang: layak (seminar: sudah hadir) dan belum punya sertifikat aktif di program ini.
bool calonBisaDipilih(CalonSertifikat c) => c.layak && !c.sudahPunya;

/// Calon yang dicentang "Minimal hadir [minimal]": yang bisa dipilih dan hadir paling sedikit [minimal] kali. Calon tanpa
/// hitungan hadir (tentor dan fasilitator bimbel) selalu ikut. [kecuali]: uid yang hanya bisa dicentang sendiri.
Set<String> pilihMinimalHadir(List<CalonSertifikat> calon, int minimal, {Set<String> kecuali = const {}}) => {
  for (final c in calon)
    if (calonBisaDipilih(c) && !kecuali.contains(c.uid) && (c.hadir == null || c.hadir! >= minimal)) c.uid,
};

/// Sertifikat yang paling akhir dicabut per uid, untuk [calon] yang sekarang belum punya sertifikat aktif. Sertifikat tambahan tidak
/// dihitung: itu bukan sertifikat pendaftarannya.
Map<String, SertifikatAdmin> dicabutPerCalon(List<CalonSertifikat> calon, List<SertifikatAdmin> ada) {
  final belum = {for (final c in calon) if (!c.sudahPunya) c.uid};
  final hasil = <String, SertifikatAdmin>{};
  for (final s in ada) {
    if (s.aktif || s.tambahan || !belum.contains(s.uid)) continue;
    final lama = hasil[s.uid]?.dicabut;
    if (lama == null || (s.dicabut?.isAfter(lama) ?? false)) hasil[s.uid] = s;
  }
  return hasil;
}

/// Isian awal untuk calon terpilih menurut urutan [calon]: nomor dari [templat] (melewati [nomorDipakai]), nama lengkap,
/// label peran bawaan, dan keterangan kosong.
List<IsiSertifikat> isianAwal(List<CalonSertifikat> calon, Set<String> terpilih, String templat, Set<String> nomorDipakai) {
  final pilih = [for (final c in calon) if (terpilih.contains(c.uid) && calonBisaDipilih(c)) c];
  final nomor = nomorBerurutan(templat, pilih.length, nomorDipakai);
  return [
    for (var i = 0; i < pilih.length; i++)
      IsiSertifikat(uid: pilih[i].uid, nomor: nomor[i], nama: pilih[i].nama.trim(), peranLabel: labelPeranSertifikat(pilih[i].peran)),
  ];
}

/// Galat satu isian sebelum dikirim (batas sama dengan skema server); null bila sah.
String? galatIsiSertifikat(IsiSertifikat i) {
  if (!nomorSertifikatSah(i.nomor)) return pesanNomorSertifikat;
  if (i.nama.isEmpty || i.nama.length > Kontrak.batasSertifikatNamaMaks) return 'Nama 1 sampai ${Kontrak.batasSertifikatNamaMaks} karakter.';
  if (i.peranLabel.isEmpty || i.peranLabel.length > Kontrak.batasSertifikatPeranLabelMaks) {
    return 'Peran 1 sampai ${Kontrak.batasSertifikatPeranLabelMaks} karakter.';
  }
  if (i.keterangan.length > Kontrak.batasSertifikatKeteranganMaks) return 'Keterangan paling panjang ${Kontrak.batasSertifikatKeteranganMaks} karakter.';
  return null;
}

/// Nomor yang muncul lebih dari sekali di [isian], dibandingkan lewat [kunciNomorSertifikat].
Set<String> nomorGanda(List<IsiSertifikat> isian) {
  final lihat = <String>{};
  return {
    for (final i in isian)
      if (!lihat.add(kunciNomorSertifikat(i.nomor))) i.nomor,
  };
}

/// Alasan butir dilewati `sertifikatSiapkan` atau `sertifikatTautan`, dalam kalimat pendek.
String labelAlasanLewatSertifikat(String alasan) => switch (alasan) {
  Kontrak.alasanLewatSertifikatBukanAnggota => 'bukan pendaftar diterima',
  Kontrak.alasanLewatSertifikatBelumHadir => 'belum tercatat hadir',
  Kontrak.alasanLewatSertifikatSudahAda => 'sudah punya sertifikat',
  Kontrak.alasanLewatSertifikatNomorDipakai => 'nomornya sudah dipakai',
  Kontrak.alasanLewatSertifikatTidakAda => 'sertifikat tidak ditemukan',
  Kontrak.alasanLewatSertifikatDicabut => 'sertifikat sudah dicabut',
  _ => alasan,
};

// ---------------------------------------------------------------------------------------------
// Tanggal

const List<String> _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

/// `2027-05-03` menjadi `3 Mei 2027` (sama dengan `tanggalPanjang` server); teks lain dikembalikan apa adanya.
String tanggalTerbitPanjang(String tanggal) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(tanggal);
  if (m == null) return tanggal;
  final b = int.parse(m.group(2)!);
  if (b < 1 || b > 12) return tanggal;
  return '${int.parse(m.group(3)!)} ${_bulan[b - 1]} ${m.group(1)}';
}

// ---------------------------------------------------------------------------------------------
// CSV untuk Canva dan nama berkas QR

/// Kolom CSV sertifikat (baris pertama berkas), dipakai sebagai nama kolom di Canva Bulk Create.
const List<String> kolomCsvSertifikat = ['nomor', 'nama', 'peran', 'keterangan', 'periode', 'tanggal_terbit', 'url_verifikasi', 'kode', 'url_berkas'];

/// CSV berpemisah koma (bentuk yang dibaca Canva Bulk Create) untuk sertifikat yang sah di [daftar]; yang dicabut tidak ikut.
String csvSertifikat(List<SertifikatAdmin> daftar) {
  final baris = <List<Object?>>[
    kolomCsvSertifikat,
    for (final s in daftar)
      if (s.aktif)
        [s.nomor, s.nama, s.peranLabel, s.keterangan, s.periode, tanggalTerbitPanjang(s.terbit), urlVerifikasiSertifikat(s.kode), formatKodeSertifikat(s.kode), s.url ?? ''],
  ];
  return baris.map((r) => r.map(selCsv).join(',')).join('\n');
}

/// Nama berkas PNG QR untuk [nomor]: karakter selain huruf, angka, titik, kurung, garis bawah, dan strip menjadi `_`
/// (mis. `001/KK/AK/2027` menjadi `001_KK_AK_2027.png`).
String namaBerkasQr(String nomor) {
  final aman = nomor.replaceAll(RegExp(r'[^A-Za-z0-9._()-]'), '_');
  return '${aman.isEmpty ? 'sertifikat' : aman}.png';
}

/// Nama berkas QR untuk semua sertifikat sah di [daftar] (kunci: kode). Nama yang bentrok setelah dibersihkan diberi akhiran
/// kode supaya tidak saling menimpa di ZIP.
Map<String, String> namaBerkasQrSemua(List<SertifikatAdmin> daftar) {
  final pakai = <String>{};
  final hasil = <String, String>{};
  for (final s in daftar) {
    if (!s.aktif) continue;
    var nama = namaBerkasQr(s.nomor);
    if (!pakai.add(nama.toLowerCase())) {
      nama = '${nama.substring(0, nama.length - 4)}-${s.kode}.png';
      pakai.add(nama.toLowerCase());
    }
    hasil[s.kode] = nama;
  }
  return hasil;
}

// ---------------------------------------------------------------------------------------------
// Tempel tautan berkas

/// Satu baris tempelan yang cocok dengan sertifikat.
typedef TautanCocok = ({int baris, SertifikatAdmin sertifikat, String url});

/// Satu baris tempelan yang tidak bisa dipakai, dengan alasannya.
typedef TautanTidakCocok = ({int baris, String teks, String alasan});

/// Sertifikat dan tautan yang disebut satu baris tempelan.
typedef PasanganTautan = ({String kode, String url});

/// Hasil [uraiTempelTautan]. `kembar`: isi baris di `tidakCocok` yang sertifikatnya sudah disebut baris di atasnya.
typedef HasilTempelTautan = ({List<TautanCocok> cocok, List<TautanTidakCocok> tidakCocok, Set<PasanganTautan> kembar});

final RegExp _pemisahTempel = RegExp('[\t,;]');

String _tanpaPetik(String v) {
  final t = v.trim();
  return t.length >= 2 && t.startsWith('"') && t.endsWith('"') ? t.substring(1, t.length - 1).trim() : t;
}

/// Urai tempelan admin: satu baris satu sertifikat, `nomor-atau-kode,url` (pemisah koma, titik koma, atau tab, jadi
/// salinan dua kolom dari Google Sheets juga bisa). Kode boleh berstrip atau huruf kecil. Baris kosong dilewati, juga baris
/// pertama tanpa `://` (judul kolom). Sertifikat dicari menurut kode lebih dulu, lalu nomor yang persis sama, lalu nomor yang
/// hanya beda huruf besar kecil atau spasi bila pemiliknya cuma satu. [barisJudul] false: baris pertamanya bukan judul kolom
/// (sisa tempelan sebelumnya), jadi tidak pernah dilewati. [tertahan]: baris kembar yang pasangannya sudah tersimpan dari tempelan
/// sebelumnya. Baris itu tetap ditolak: tanpa pasangannya ia tampak benar, padahal nomornya mungkin salah.
HasilTempelTautan uraiTempelTautan(String teks, List<SertifikatAdmin> daftar, {bool barisJudul = true, Set<PasanganTautan> tertahan = const {}}) {
  final perKode = {for (final s in daftar) s.kode: s};
  final perNomor = {for (final s in daftar) s.nomor: s};
  final perKunci = <String, List<SertifikatAdmin>>{};
  for (final s in daftar) {
    perKunci.putIfAbsent(kunciNomorSertifikat(s.nomor), () => []).add(s);
  }
  SertifikatAdmin? cari(String kiri) {
    final kode = normalkanKodeSertifikat(kiri);
    final mirip = perKunci[kunciNomorSertifikat(kiri)];
    return (kode == null ? null : perKode[kode]) ?? perNomor[kiri] ?? (mirip?.length == 1 ? mirip!.single : null);
  }

  final cocok = <TautanCocok>[];
  final tidak = <TautanTidakCocok>[];
  final kembar = <PasanganTautan>{};
  final dipakai = <String, int>{};
  final baris = teks.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  var pertama = barisJudul;
  for (var i = 0; i < baris.length; i++) {
    final isi = baris[i].trim();
    if (isi.isEmpty) continue;
    final no = i + 1;
    final p = isi.indexOf(_pemisahTempel);
    // Baris pertama tanpa tautan adalah judul kolom, kecuali kolom kirinya memang nomor atau kode sertifikat: tautan yang
    // ditempel tanpa https tidak boleh hilang diam-diam.
    if (pertama && !isi.contains('://')) {
      pertama = false;
      final kiri = p < 0 ? isi : _tanpaPetik(isi.substring(0, p));
      if (cari(kiri) == null) continue;
    }
    pertama = false;
    if (p < 0) {
      tidak.add((baris: no, teks: isi, alasan: 'Pisahkan nomor (atau kode) dan tautan dengan koma.'));
      continue;
    }
    final kiri = _tanpaPetik(isi.substring(0, p));
    final url = _tanpaPetik(isi.substring(p + 1));
    final s = cari(kiri);
    if (s == null) {
      tidak.add((baris: no, teks: isi, alasan: 'Nomor atau kode tidak ditemukan di program ini.'));
    } else if (!tautanHttps(url, maks: Kontrak.batasTautanMaks)) {
      tidak.add((baris: no, teks: isi, alasan: 'Tautan harus diawali https:// tanpa spasi, paling panjang ${Kontrak.batasTautanMaks} karakter.'));
    } else if (!s.aktif) {
      tidak.add((baris: no, teks: isi, alasan: pesanSertifikatDicabut));
    } else if (tertahan.contains((kode: s.kode, url: url))) {
      tidak.add((baris: no, teks: isi, alasan: 'Tautan sertifikat ini baru saja disimpan dari baris lain. Periksa nomornya.'));
    } else if (dipakai.containsKey(s.kode)) {
      tidak.add((baris: no, teks: isi, alasan: 'Sertifikat ini sudah ada di baris ${dipakai[s.kode]}.'));
      kembar.add((kode: s.kode, url: url));
    } else {
      dipakai[s.kode] = no;
      cocok.add((baris: no, sertifikat: s, url: url));
    }
  }
  return (cocok: cocok, tidakCocok: tidak, kembar: kembar);
}

// ---------------------------------------------------------------------------------------------
// Keadaan kunci pemegang

/// Mengapa sertifikat belum bisa dibuka, menurut data yang terbaca portal (server tetap memutuskan ulang).
enum KunciSertifikat { dicabut, belumTerbuka, belumAdaBerkas, survei }

/// Pesan untuk [k] (sama dengan pesan server).
String pesanKunciSertifikat(KunciSertifikat k) => switch (k) {
  KunciSertifikat.dicabut => pesanSertifikatDicabut,
  KunciSertifikat.belumTerbuka => pesanSertifikatBelumTerbuka,
  KunciSertifikat.belumAdaBerkas => pesanSertifikatBelumAdaBerkas,
  KunciSertifikat.survei => pesanSertifikatSurvei,
};

/// Alasan `details.alasan` galat `sertifikatBuka` sebagai [KunciSertifikat], atau null bila tidak dikenal.
KunciSertifikat? kunciDariAlasan(Object? alasan) => switch (alasan) {
  Kontrak.alasanSertifikatDicabut => KunciSertifikat.dicabut,
  Kontrak.alasanSertifikatBelumTerbuka => KunciSertifikat.belumTerbuka,
  Kontrak.alasanSertifikatBelumAdaBerkas => KunciSertifikat.belumAdaBerkas,
  Kontrak.alasanSertifikatSurvei => KunciSertifikat.survei,
  _ => null,
};

/// Urutan pemeriksaan sama dengan `sertifikatBuka`: dicabut, sakelar program, tautan berkas, lalu survei. [programTerbuka]
/// null = program tidak terbaca (dihapus atau ditolak rules): dianggap terbuka, server yang memutuskan. [surveiBelum] =
/// ada formulir syarat sertifikat yang terlihat dan belum diisi.
KunciSertifikat? kunciSertifikat(Sertifikat s, {bool? programTerbuka, bool surveiBelum = false}) {
  if (!s.aktif) return KunciSertifikat.dicabut;
  if (programTerbuka == false) return KunciSertifikat.belumTerbuka;
  if (!s.adaBerkas) return KunciSertifikat.belumAdaBerkas;
  if (surveiBelum && s.syaratTerpenuhi == null) return KunciSertifikat.survei;
  return null;
}
