import 'dart:convert';
import 'dart:typed_data';

import '../../data/bimbel/dasar.dart';
import '../../data/bimbel/model_kabar.dart' show IsianKabar, isianDari;
import '../../data/bimbel/model_sertifikat.dart' show CalonSertifikat, SertifikatAdmin;
import '../../util/bimbel/jadwal_grid.dart' show PeringatanBentrok;

// Keluaran callable bimbel (kontrak bagian 8 dan 8.12) sebagai tipe berketik. Semua parser lunak: bidang yang hilang atau
// bertipe salah menjadi nilai bawaan yang aman dan tidak pernah melempar. Keluaran `absen` dan `kelolaPresensi.manual`
// memakai `HasilAbsen`, `kodeAbsen` memakai `KodeAbsen` (keduanya di data/bimbel/model_presensi.dart).
export '../../data/bimbel/model_presensi.dart' show HasilAbsen, KodeAbsen;
export '../../util/bimbel/kesiapan_ui.dart' show ButirKesiapan, HasilKesiapan, hasilKesiapanDariPeta;

/// Satu bentrok jadwal dari `aturJadwal`: `jenis` `kelas` atau `orang`, `ids` dua id pertemuan, `uid` untuk jenis `orang`.
typedef Bentrok = PeringatanBentrok;

Bentrok bentrokDariMap(Object? v) {
  final m = petaDari(v);
  return (jenis: teksDari(m['jenis']), ids: daftarTeks(m['ids']), uid: teksAtauNull(m['uid']));
}

/// Keluaran `kelolaProgram.simpan`.
class HasilSimpanProgram {
  const HasilSimpanProgram({required this.programId, this.peringatan = const [], this.perluHitungUlang = false});

  final String programId;
  final List<String> peringatan;

  /// `tampilNama` berubah: panggil `hitungUlangSkor` sampai selesai.
  final bool perluHitungUlang;

  factory HasilSimpanProgram.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilSimpanProgram(programId: teksDari(m['programId']), peringatan: daftarTeks(m['peringatan']), perluHitungUlang: boolDari(m['perluHitungUlang']));
  }
}

/// Jumlah data yang ikut terhapus bersama program.
class HitunganHapus {
  const HitunganHapus({this.pendaftar = 0, this.keanggotaan = 0, this.foto = 0, this.materi = 0, this.absen = 0});

  final int pendaftar;
  final int keanggotaan;
  final int foto;
  final int materi;
  final int absen;

  factory HitunganHapus.dariMap(Object? v) {
    final m = petaDari(v);
    return HitunganHapus(
      pendaftar: intDari(m['pendaftar']),
      keanggotaan: intDari(m['keanggotaan']),
      foto: intDari(m['foto']),
      materi: intDari(m['materi']),
      absen: intDari(m['absen']),
    );
  }
}

/// Tryout yang merujuk program yang akan dihapus.
class TryoutTerkait {
  const TryoutTerkait({required this.ujianId, this.judul = '', this.jumlahSoal = 0});

  final String ujianId;
  final String judul;
  final int jumlahSoal;

  factory TryoutTerkait.dariMap(Object? v) {
    final m = petaDari(v);
    return TryoutTerkait(ujianId: teksDari(m['ujianId']), judul: teksDari(m['judul']), jumlahSoal: intDari(m['jumlahSoal']));
  }
}

/// Keluaran `kelolaProgram.pratinjauHapus` (hanya baca).
class HasilPratinjauHapus {
  const HasilPratinjauHapus({
    this.hitungan = const HitunganHapus(),
    this.tryout = const [],
    this.jumlahBankSoal = 0,
    this.jumlahSertifikat = 0,
    this.sertifikatIkutDihapus = false,
  });

  final HitunganHapus hitungan;
  final List<TryoutTerkait> tryout;
  final int jumlahBankSoal;

  /// Sertifikat program ini (A-154). Hanya program uji yang menghapusnya ([sertifikatIkutDihapus]); sertifikat program
  /// asli tetap ada dan tetap bisa diverifikasi.
  final int jumlahSertifikat;
  final bool sertifikatIkutDihapus;

  factory HasilPratinjauHapus.dariMap(Object? v) {
    final m = petaDari(v);
    final sertifikat = petaDari(m['sertifikat']);
    return HasilPratinjauHapus(
      hitungan: HitunganHapus.dariMap(m['hitungan']),
      tryout: daftarDari(m['tryout'], TryoutTerkait.dariMap),
      jumlahBankSoal: intDari(m['jumlahBankSoal']),
      jumlahSertifikat: intDari(sertifikat['jumlah']),
      sertifikatIkutDihapus: boolDari(sertifikat['ikutDihapus']),
    );
  }
}

/// Keluaran `kelolaProgram.buatPertemuan`.
class HasilBuatPertemuan {
  const HasilBuatPertemuan({this.dibuat = 0, this.ada = 0, this.dihapus = 0, this.peringatan = const []});

  final int dibuat;

  /// Pertemuan yang sudah ada dan dipertahankan.
  final int ada;

  /// Pertemuan kosong yang dihapus karena sudah tidak ada di struktur (A-206). Server lama tidak mengirimnya: 0.
  final int dihapus;
  final List<String> peringatan;

  factory HasilBuatPertemuan.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilBuatPertemuan(
      dibuat: intDari(m['dibuat']),
      ada: intDari(m['ada']),
      dihapus: intDari(m['dihapus']),
      peringatan: daftarTeks(m['peringatan']),
    );
  }
}

/// Keluaran `kelolaProgram.aturJadwal`. Peringatan bentrok tidak pernah memblokir.
class HasilAturJadwal {
  const HasilAturJadwal({this.diterapkan = 0, this.peringatan = const []});

  final int diterapkan;
  final List<Bentrok> peringatan;

  factory HasilAturJadwal.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilAturJadwal(diterapkan: intDari(m['diterapkan']), peringatan: daftarDari(m['peringatan'], bentrokDariMap));
  }
}

/// Keluaran `kelolaPresensi.geserJadwal` (A-122). [peringatan] hanya bentrok yang melibatkan pertemuan itu; tidak memblokir.
class HasilGeserJadwal {
  const HasilGeserJadwal({this.mulai, this.selesai, this.peringatan = const [], this.sudahAdaAbsen = false});

  final DateTime? mulai;
  final DateTime? selesai;
  final List<Bentrok> peringatan;

  /// Hanya admin: pertemuan ini sudah punya absen atau absennya pernah dibuka (jadwal tetap tersimpan).
  final bool sudahAdaAbsen;

  factory HasilGeserJadwal.dariMap(Object? v) {
    final m = petaDari(v);
    DateTime? waktu(Object? x) => switch (intAtauNull(x)) {
      final int n => DateTime.fromMillisecondsSinceEpoch(n),
      null => null,
    };
    return HasilGeserJadwal(
      mulai: waktu(m['mulaiMs']),
      selesai: waktu(m['selesaiMs']),
      peringatan: daftarDari(m['peringatan'], bentrokDariMap),
      sudahAdaAbsen: boolDari(m['sudahAdaAbsen']),
    );
  }
}

/// Hasil satu uid pada `kelolaPendaftar.putuskan`.
class HasilPutusanUid {
  const HasilPutusanUid({required this.uid, this.ok = false, this.galat, this.peringatan});

  final String uid;
  final bool ok;

  /// Pesan Indonesia bila [ok] false.
  final String? galat;
  final String? peringatan;

  factory HasilPutusanUid.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilPutusanUid(uid: teksDari(m['uid']), ok: boolDari(m['ok']), galat: teksAtauNull(m['galat']), peringatan: teksAtauNull(m['peringatan']));
  }
}

/// Keluaran `kelolaPendaftar.putuskan`: satu hasil per uid (sebagian bisa gagal tanpa menggagalkan yang lain).
class HasilPutuskan {
  const HasilPutuskan({this.hasil = const []});

  final List<HasilPutusanUid> hasil;

  factory HasilPutuskan.dariMap(Object? v) => HasilPutuskan(hasil: daftarDari(petaDari(v)['hasil'], HasilPutusanUid.dariMap));

  List<HasilPutusanUid> get berhasil => [for (final h in hasil) if (h.ok) h];
  List<HasilPutusanUid> get gagal => [for (final h in hasil) if (!h.ok) h];
  bool get semuaBerhasil => hasil.every((h) => h.ok);
}

/// Keluaran `kelolaPendaftar.aturSlot`.
class HasilAturSlot {
  const HasilAturSlot({this.diperbarui = 0, this.peringatan = const []});

  /// Jumlah slot yang ditulis.
  final int diperbarui;
  final List<String> peringatan;

  factory HasilAturSlot.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilAturSlot(diperbarui: intDari(m['diperbarui']), peringatan: daftarTeks(m['peringatan']));
  }
}

/// Keluaran `hapusProgram`.
class HasilHapusProgram {
  const HasilHapusProgram({this.dihapus = false, this.dilepas = const [], this.anggota = const []});

  final bool dihapus;

  /// Id tryout yang hanya dilepas dari program (tidak dihapus).
  final List<String> dilepas;

  /// Uid anggota yang datanya ikut terhapus.
  final List<String> anggota;

  factory HasilHapusProgram.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilHapusProgram(dihapus: boolDari(m['dihapus']), dilepas: daftarTeks(m['dilepas']), anggota: daftarTeks(m['anggota']));
  }
}

/// Keluaran `kelolaPresensi.buka`.
class HasilBukaAbsen {
  const HasilBukaAbsen({this.absenDibuka = false, this.absenSampaiMs, this.bukaKe = 0});

  final bool absenDibuka;
  final int? absenSampaiMs;
  final int bukaKe;

  factory HasilBukaAbsen.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilBukaAbsen(absenDibuka: boolDari(m['absenDibuka']), absenSampaiMs: intAtauNull(m['absenSampaiMs']), bukaKe: intDari(m['bukaKe']));
  }

  DateTime? get absenSampai => waktuDari(absenSampaiMs);
}

/// Keluaran `kelolaPresensi.koreksi`.
class HasilKoreksi {
  const HasilKoreksi({this.poin = 0, this.sudah = false});

  /// Total poin peserta setelah koreksi.
  final int poin;

  /// Koreksi dengan id yang sama sudah pernah diterapkan (idempoten); tidak diterapkan dua kali.
  final bool sudah;

  factory HasilKoreksi.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilKoreksi(poin: intDari(m['poin']), sudah: boolDari(m['sudah']));
  }
}

/// Penerima yang dilewati `kelolaPresensi.hadiahAtur` (mis. bukan peserta diterima), beserta alasannya.
class HadiahDilewati {
  const HadiahDilewati({required this.uid, this.alasan = ''});

  final String uid;
  final String alasan;

  factory HadiahDilewati.dariMap(Object? v) {
    final m = petaDari(v);
    return HadiahDilewati(uid: teksDari(m['uid']), alasan: teksDari(m['alasan']));
  }
}

/// Keluaran `kelolaPresensi.hadiahAtur`.
class HasilAturHadiah {
  const HasilAturHadiah({this.diperbarui = 0, this.dilewati = const []});

  /// Jumlah penerima yang dibuat, diubah, atau dikeluarkan.
  final int diperbarui;
  final List<HadiahDilewati> dilewati;

  factory HasilAturHadiah.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilAturHadiah(diperbarui: intDari(m['diperbarui']), dilewati: daftarDari(m['dilewati'], HadiahDilewati.dariMap));
  }
}

/// Keluaran `kelolaPresensi.kampanyeBatal`. [selesai] false: tenggat server lewat sebelum semua hadiah ditarik; panggil lagi.
class HasilBatalKampanye {
  const HasilBatalKampanye({this.ditarik = 0, this.selesai = false});

  final int ditarik;
  final bool selesai;

  factory HasilBatalKampanye.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilBatalKampanye(ditarik: intDari(m['ditarik']), selesai: boolDari(m['selesai']));
  }
}

/// Satu hasil `kelolaPresensi.cariPeserta`: nama tampil, bukan nama lengkap. Yang nama tampil dan kelasnya sama bernama sedikit lebih
/// panjang supaya bisa dibedakan ("Alya Rah.", A-215).
class PesertaCari {
  const PesertaCari({required this.uid, this.nama = '', this.kelas});

  final String uid;
  final String nama;
  final String? kelas;

  factory PesertaCari.dariMap(Object? v) {
    final m = petaDari(v);
    return PesertaCari(uid: teksDari(m['uid']), nama: teksDari(m['nama']), kelas: teksAtauNull(m['kelas']));
  }
}

/// Keluaran `hitungUlangSkor` (berhalaman): ulangi dengan `setelahUid: lanjut` sampai [lanjut] null.
class HasilHitungUlang {
  const HasilHitungUlang({this.diperiksa = 0, this.diperbaiki = 0, this.lanjut});

  final int diperiksa;
  final int diperbaiki;
  final String? lanjut;

  factory HasilHitungUlang.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilHitungUlang(diperiksa: intDari(m['diperiksa']), diperbaiki: intDari(m['diperbaiki']), lanjut: teksAtauNull(m['lanjut']));
  }

  bool get selesai => lanjut == null;
}

/// Butir bank soal yang dilewati saat `salinKeTryout`, beserta alasannya.
class ButirDilewati {
  const ButirDilewati({required this.id, this.alasan = ''});

  final String id;
  final String alasan;

  factory ButirDilewati.dariMap(Object? v) {
    final m = petaDari(v);
    return ButirDilewati(id: teksDari(m['id']), alasan: teksDari(m['alasan']));
  }
}

/// Keluaran `kelolaBankSoal.salinKeTryout`.
class HasilSalinKeTryout {
  const HasilSalinKeTryout({this.disalin = 0, this.dilewati = const []});

  final int disalin;
  final List<ButirDilewati> dilewati;

  factory HasilSalinKeTryout.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilSalinKeTryout(disalin: intDari(m['disalin']), dilewati: daftarDari(m['dilewati'], ButirDilewati.dariMap));
  }
}

/// Keluaran `ambilFoto`: foto formal pendaftar (JPEG, PNG, atau WebP) sebagai base64.
class FotoFormal {
  const FotoFormal({required this.tipe, required this.base64});

  final String tipe;
  final String base64;

  factory FotoFormal.dariMap(Object? v) {
    final m = petaDari(v);
    return FotoFormal(tipe: teksDari(m['tipe']), base64: teksDari(m['base64']));
  }

  /// Byte gambar untuk `Image.memory`, atau null bila base64 kosong atau rusak.
  Uint8List? get bytes => _dekode(base64);
}

Uint8List? _dekode(String base64) {
  if (base64.isEmpty) return null;
  try {
    return base64Decode(base64);
  } on FormatException {
    return null;
  }
}

/// Keluaran `ambilFoto` aksi `akun`: Foto Profil akun (satu foto per akun, dipakai setiap pendaftaran).
class FotoAkun {
  const FotoAkun({required this.ada, this.tipe = '', this.base64 = ''});

  final bool ada;
  final String tipe;
  final String base64;

  factory FotoAkun.dariMap(Object? v) {
    final m = petaDari(v);
    return FotoAkun(ada: boolDari(m['ada']), tipe: teksDari(m['tipe']), base64: teksDari(m['base64']));
  }

  /// Byte gambar untuk `Image.memory`, atau null bila tidak ada atau base64 rusak.
  Uint8List? get bytes => ada ? _dekode(base64) : null;
}

/// Satu butir keluaran `ambilFoto` aksi `akunAdmin` (A-181): Foto Profil terbaru satu akun untuk admin.
class FotoAkunAdmin {
  const FotoAkunAdmin({required this.uid, required this.status, this.tipe = '', this.base64 = ''});

  final String uid;

  /// `ada`, `kosong` (belum punya foto), atau `tunda` (tidak muat di jawaban ini; minta lagi).
  final String status;
  final String tipe;
  final String base64;

  bool get ada => status == 'ada';
  bool get tunda => status == 'tunda';

  factory FotoAkunAdmin.dariMap(Object? v) {
    final m = petaDari(v);
    return FotoAkunAdmin(uid: teksDari(m['uid']), status: teksDari(m['status']), tipe: teksDari(m['tipe']), base64: teksDari(m['base64']));
  }

  /// Byte gambar, atau null bila tidak ada atau base64 rusak.
  Uint8List? get bytes => ada ? _dekode(base64) : null;
}

// ---------------------------------------------------------------------------------------------
// kelolaKabar (8.13)

/// Satu berkas jawaban formulir yang dikirim ke `kelolaKabar.jawab` atau `daftarProgram` (PDF, JPEG, PNG, atau WebP;
/// paling besar 2 MiB).
class BerkasKirimKabar {
  const BerkasKirimKabar({required this.nama, required this.tipe, required this.bytes});

  final String nama;

  /// Tipe MIME menurut tanda tangan byte (server memeriksa ulang).
  final String tipe;
  final Uint8List bytes;

  Map<String, Object?> keMap() => {'tipe': tipe, 'base64': base64Encode(bytes), 'nama': nama};
}

/// Keluaran `kelolaKabar.jawab`: [dikirim] true untuk jawaban pertama, false bila memperbarui jawaban lama.
class HasilJawabKabar {
  const HasilJawabKabar({this.dikirim = false, this.diperbaruiMs});

  final bool dikirim;
  final int? diperbaruiMs;

  DateTime? get diperbarui => diperbaruiMs == null ? null : DateTime.fromMillisecondsSinceEpoch(diperbaruiMs!);

  factory HasilJawabKabar.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilJawabKabar(dikirim: boolDari(m['dikirim']), diperbaruiMs: intAtauNull(m['diperbaruiMs']));
  }
}

/// Satu jawaban pada `kelolaKabar.hasil` (berkas tanpa jalur penyimpanan).
class JawabanHasilKabar {
  const JawabanHasilKabar({required this.uid, this.nama = '', this.peran, this.kelas, this.isian = const {}, this.dikirimMs, this.diperbaruiMs});

  final String uid;
  final String nama;

  /// Null bila orangnya tidak lagi tercatat sebagai pendaftar.
  final String? peran;
  final String? kelas;
  final Map<String, IsianKabar> isian;
  final int? dikirimMs;
  final int? diperbaruiMs;

  DateTime? get dikirim => dikirimMs == null ? null : DateTime.fromMillisecondsSinceEpoch(dikirimMs!);
  DateTime? get diperbarui => diperbaruiMs == null ? null : DateTime.fromMillisecondsSinceEpoch(diperbaruiMs!);

  factory JawabanHasilKabar.dariMap(Object? v) {
    final m = petaDari(v);
    return JawabanHasilKabar(
      uid: teksDari(m['uid']),
      nama: teksDari(m['nama']),
      peran: teksAtauNull(m['peran']),
      kelas: teksAtauNull(m['kelas']),
      isian: isianDari(m['isian']),
      dikirimMs: intAtauNull(m['dikirimMs']),
      diperbaruiMs: intAtauNull(m['diperbaruiMs']),
    );
  }
}

/// Satu anggota sasaran yang belum mengisi (`kelolaKabar.hasil`).
class BelumMengisiKabar {
  const BelumMengisiKabar({required this.uid, this.nama = '', this.peran = '', this.kelas});

  final String uid;
  final String nama;
  final String peran;
  final String? kelas;

  factory BelumMengisiKabar.dariMap(Object? v) {
    final m = petaDari(v);
    return BelumMengisiKabar(uid: teksDari(m['uid']), nama: teksDari(m['nama']), peran: teksDari(m['peran']), kelas: teksAtauNull(m['kelas']));
  }
}

/// Keluaran `kelolaKabar.hasil`. [terpotong] true bila jawaban lebih banyak dari yang terbaca.
class HasilKabar {
  const HasilKabar({this.jumlahJawaban = 0, this.terpotong = false, this.jawaban = const [], this.belum = const []});

  final int jumlahJawaban;
  final bool terpotong;
  final List<JawabanHasilKabar> jawaban;
  final List<BelumMengisiKabar> belum;

  factory HasilKabar.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilKabar(
      jumlahJawaban: intDari(m['jumlahJawaban']),
      terpotong: boolDari(m['terpotong']),
      jawaban: daftarDari(m['jawaban'], JawabanHasilKabar.dariMap),
      belum: daftarDari(m['belum'], BelumMengisiKabar.dariMap),
    );
  }
}

/// Keluaran `kelolaKabar.ambilBerkasJawaban` dan `kelolaKabar.ambilBerkas`: satu berkas jawaban sebagai base64.
class BerkasKabar {
  const BerkasKabar({required this.tipe, required this.base64, this.nama = ''});

  final String tipe;
  final String base64;
  final String nama;

  bool get gambar => tipe.startsWith('image/');

  factory BerkasKabar.dariMap(Object? v) {
    final m = petaDari(v);
    return BerkasKabar(tipe: teksDari(m['tipe']), base64: teksDari(m['base64']), nama: teksDari(m['nama']));
  }

  /// Byte berkas, atau null bila base64 kosong atau rusak.
  Uint8List? get bytes {
    if (base64.isEmpty) return null;
    try {
      return base64Decode(base64);
    } on FormatException {
      return null;
    }
  }
}

// ---------------------------------------------------------------------------------------------
// kelolaKabar: sertifikat (8.13, A-151)

/// Keluaran `kelolaKabar.sertifikatCalon`: pendaftar diterima program (paling banyak 900; [terpotong] bila lebih).
class HasilCalonSertifikat {
  const HasilCalonSertifikat({this.jenis = '', this.terpotong = false, this.calon = const []});

  /// `bimbel` atau `seminar`.
  final String jenis;
  final bool terpotong;
  final List<CalonSertifikat> calon;

  factory HasilCalonSertifikat.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilCalonSertifikat(jenis: teksDari(m['jenis']), terpotong: boolDari(m['terpotong']), calon: daftarDari(m['calon'], CalonSertifikat.dariMap));
  }
}

/// Satu sertifikat yang baru dibuat `sertifikatSiapkan`.
typedef SertifikatDibuat = ({String uid, String kode, String nomor});

/// Butir yang dilewati `sertifikatSiapkan` (per [id] = uid) atau `sertifikatTautan` (per [id] = kode), dengan alasannya
/// (`Kontrak.daftarAlasanLewatSertifikat`).
typedef SertifikatDilewati = ({String id, String alasan});

/// Keluaran `kelolaKabar.sertifikatSiapkan`.
class HasilSiapkanSertifikat {
  const HasilSiapkanSertifikat({this.dibuat = 0, this.sertifikat = const [], this.dilewati = const []});

  final int dibuat;
  final List<SertifikatDibuat> sertifikat;
  final List<SertifikatDilewati> dilewati;

  factory HasilSiapkanSertifikat.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilSiapkanSertifikat(
      dibuat: intDari(m['dibuat']),
      sertifikat: daftarDari(m['sertifikat'], (e) {
        final b = petaDari(e);
        return (uid: teksDari(b['uid']), kode: teksDari(b['kode']), nomor: teksDari(b['nomor']));
      }),
      dilewati: daftarDari(m['dilewati'], (e) {
        final b = petaDari(e);
        return (id: teksDari(b['uid']), alasan: teksDari(b['alasan']));
      }),
    );
  }
}

/// Keluaran `kelolaKabar.sertifikatTautan`.
class HasilTautanSertifikat {
  const HasilTautanSertifikat({this.disimpan = 0, this.dilewati = const []});

  final int disimpan;
  final List<SertifikatDilewati> dilewati;

  factory HasilTautanSertifikat.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilTautanSertifikat(
      disimpan: intDari(m['disimpan']),
      dilewati: daftarDari(m['dilewati'], (e) {
        final b = petaDari(e);
        return (id: teksDari(b['kode']), alasan: teksDari(b['alasan']));
      }),
    );
  }
}

/// Keluaran `kelolaKabar.sertifikatDaftar`: semua sertifikat program (paling banyak 1000), urut nomor.
class HasilDaftarSertifikat {
  const HasilDaftarSertifikat({this.terpotong = false, this.sertifikat = const []});

  final bool terpotong;
  final List<SertifikatAdmin> sertifikat;

  factory HasilDaftarSertifikat.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilDaftarSertifikat(terpotong: boolDari(m['terpotong']), sertifikat: daftarDari(m['sertifikat'], SertifikatAdmin.dariMap));
  }
}
