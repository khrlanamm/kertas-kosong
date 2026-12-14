import 'package:cloud_firestore/cloud_firestore.dart';

import '../model.dart' show Json;
import 'dasar.dart';
import 'kontrak.dart';

// Sertifikat terverifikasi (kontrak bagian 4.20 sampai 4.22 dan 8.13, A-149 sampai A-155): sertifikat pribadi
// `sertifikat/{kode}` (dibaca pemiliknya lewat kueri `sertifikatSaya`), data publik `verifikasi/{kode}` (dibaca siapa pun
// lewat `get`, tanpa login), pengaturan `program.sertifikat`, dan keluaran aksi admin `kelolaKabar.sertifikat*`. Tautan
// berkas (`berkasSertifikat`) tidak pernah dibaca klien: pemilik mendapatkannya lewat `sertifikatBuka`, admin lewat
// `sertifikatDaftar`. Semua parser lunak: kolom yang hilang atau bertipe salah menjadi nilai bawaan.

enum StatusSertifikat {
  aktif(Kontrak.statusSertifikatAktif, 'Sah'),
  dicabut(Kontrak.statusSertifikatDicabut, 'Dicabut');

  const StatusSertifikat(this.nilai, this.label);

  final String nilai;
  final String label;

  /// Status selain `aktif` dibaca dicabut: sertifikat yang statusnya rusak tidak pernah tampil sah.
  static StatusSertifikat dari(Object? v) => v == Kontrak.statusSertifikatAktif ? aktif : dicabut;
}

/// `program.sertifikat` (A-150): templat nomor (`{n}` diisi nomor urut tiga digit oleh portal) dan sakelar "Sertifikat bisa
/// dibuka" untuk pemegang. Program tanpa kunci ini belum mengatur sertifikat (pemegang belum bisa membuka).
class PengaturanSertifikat {
  const PengaturanSertifikat({this.templatNomor = '', this.terbuka = false});

  final String templatNomor;
  final bool terbuka;

  factory PengaturanSertifikat.dariMap(Object? v) {
    final m = petaDari(v);
    return PengaturanSertifikat(templatNomor: teksDari(m['templatNomor']), terbuka: boolDari(m['terbuka']));
  }

  /// Bentuk `perubahan.sertifikat` untuk `kelolaProgram.simpan`: tepat dua kunci.
  Json keMap() => {'templatNomor': templatNomor, 'terbuka': terbuka};

  @override
  bool operator ==(Object other) => other is PengaturanSertifikat && other.templatNomor == templatNomor && other.terbuka == terbuka;

  @override
  int get hashCode => Object.hash(templatNomor, terbuka);
}

/// Sertifikat milik akun ini (`sertifikat/{kode}`). [kode] = id dokumen (12 karakter, tanpa strip).
class Sertifikat {
  const Sertifikat({
    required this.kode,
    this.uid = '',
    this.programId = '',
    this.judulProgram = '',
    this.peran = '',
    this.kelas,
    this.nama = '',
    this.nomor = '',
    this.peranLabel = '',
    this.keterangan = '',
    this.periode = '',
    this.terbit = '',
    this.status = StatusSertifikat.aktif,
    this.alasanCabut,
    this.dicabutPada,
    this.adaBerkas = false,
    this.syaratTerpenuhi,
    this.tambahan = false,
    this.dibuat,
    this.diperbarui,
  });

  final String kode;
  final String uid;
  final String programId;

  /// Disalin saat dibuat: sertifikat tetap utuh setelah programnya dihapus.
  final String judulProgram;

  /// Peran pendaftaran (`peserta`, `tentor`, `fasilitator`); kosong untuk sertifikat tambahan.
  final String peran;
  final String? kelas;
  final String nama;
  final String nomor;

  /// Peran yang dicetak di sertifikat (mis. "Peserta", "Tentor Penalaran Umum").
  final String peranLabel;
  final String keterangan;
  final String periode;

  /// Tanggal terbit `YYYY-MM-DD` (WIB).
  final String terbit;
  final StatusSertifikat status;

  /// Terisi tepat untuk sertifikat yang dicabut; hanya pemilik dan admin yang bisa membacanya.
  final String? alasanCabut;
  final DateTime? dicabutPada;

  /// Panitia sudah menempelkan tautan berkas sertifikat.
  final bool adaBerkas;

  /// Gerbang survei pernah lolos (lengket): sertifikat tidak menunggu survei lagi.
  final DateTime? syaratTerpenuhi;

  /// Sertifikat tambahan (A-156): untuk orang yang tidak terdaftar di program (pemateri, MC, panitia), tanpa gerbang survei.
  final bool tambahan;
  final DateTime? dibuat;
  final DateTime? diperbarui;

  bool get aktif => status == StatusSertifikat.aktif;

  factory Sertifikat.dariDok(DocumentSnapshot<Json> d) => Sertifikat.dariMap(d.id, d.data());

  factory Sertifikat.dariMap(String kode, Object? data) {
    final m = petaDari(data);
    return Sertifikat(
      kode: kode,
      uid: teksDari(m['uid']),
      programId: teksDari(m['programId']),
      judulProgram: teksDari(m['judulProgram']),
      peran: teksDari(m['peran']),
      kelas: teksAtauNull(m['kelas']),
      nama: teksDari(m['nama']),
      nomor: teksDari(m['nomor']),
      peranLabel: teksDari(m['peranLabel']),
      keterangan: teksDari(m['keterangan']),
      periode: teksDari(m['periode']),
      terbit: teksDari(m['terbit']),
      status: StatusSertifikat.dari(m['status']),
      alasanCabut: teksAtauNull(m['alasanCabut']),
      dicabutPada: waktuDari(m['dicabutPada']),
      adaBerkas: boolDari(m['adaBerkas']),
      syaratTerpenuhi: waktuDari(m['syaratTerpenuhi']),
      tambahan: boolDari(m['tambahan']),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
    );
  }
}

/// Data publik halaman verifikasi (`verifikasi/{kode}`): tanpa uid dan tanpa alasan pencabutan.
class Verifikasi {
  const Verifikasi({
    required this.kode,
    this.nomor = '',
    this.nama = '',
    this.peranLabel = '',
    this.judulProgram = '',
    this.periode = '',
    this.keterangan = '',
    this.terbit = '',
    this.status = StatusSertifikat.aktif,
    this.dicabutPada,
    this.surat = false,
    this.lampiran = '',
    this.penandaTangan = '',
  });

  final String kode;
  final String nomor;
  final String nama;
  final String peranLabel;
  final String judulProgram;
  final String periode;
  final String keterangan;

  /// `YYYY-MM-DD` (WIB).
  final String terbit;
  final StatusSertifikat status;
  final DateTime? dicabutPada;

  /// Surat resmi komunitas (`jenis == surat`, A-178), bukan sertifikat. Untuk surat: [nomor] nomor surat, [terbit] tanggal
  /// surat, [peranLabel] jenis surat, [keterangan] hal, [nama] tujuan surat, [judulProgram] kegiatan.
  final bool surat;

  /// Lampiran surat; kosong untuk sertifikat.
  final String lampiran;

  /// Nama dan jabatan penanda tangan surat; kosong untuk sertifikat.
  final String penandaTangan;

  bool get sah => status == StatusSertifikat.aktif;

  factory Verifikasi.dariDok(DocumentSnapshot<Json> d) => Verifikasi.dariMap(d.id, d.data());

  factory Verifikasi.dariMap(String kode, Object? data) {
    final m = petaDari(data);
    return Verifikasi(
      kode: kode,
      nomor: teksDari(m['nomor']),
      nama: teksDari(m['nama']),
      peranLabel: teksDari(m['peranLabel']),
      judulProgram: teksDari(m['judulProgram']),
      periode: teksDari(m['periode']),
      keterangan: teksDari(m['keterangan']),
      terbit: teksDari(m['terbit']),
      status: StatusSertifikat.dari(m['status']),
      dicabutPada: waktuDari(m['dicabutPada']),
      surat: m['jenis'] == Kontrak.jenisVerifikasiSurat,
      lampiran: teksDari(m['lampiran']),
      penandaTangan: teksDari(m['penandaTangan']),
    );
  }
}

/// Satu calon penerima dari `kelolaKabar.sertifikatCalon`: pendaftar diterima. [hadir] = jumlah hadir peserta bimbel
/// (tentor dan fasilitator null) atau 1/0 untuk seminar; [layak] false untuk peserta seminar yang belum hadir.
class CalonSertifikat {
  const CalonSertifikat({
    required this.uid,
    this.nama = '',
    this.peran = '',
    this.kelas,
    this.hadir,
    this.layak = true,
    this.sertifikatKode,
  });

  final String uid;

  /// Nama lengkap dari pendaftaran.
  final String nama;
  final String peran;
  final String? kelas;
  final int? hadir;
  final bool layak;

  /// Kode sertifikat aktif orang ini di program ini (sudah punya), atau null.
  final String? sertifikatKode;

  bool get sudahPunya => sertifikatKode != null;

  factory CalonSertifikat.dariMap(Object? v) {
    final m = petaDari(v);
    return CalonSertifikat(
      uid: teksDari(m['uid']),
      nama: teksDari(m['nama']),
      peran: teksDari(m['peran']),
      kelas: teksAtauNull(m['kelas']),
      hadir: intAtauNull(m['hadir']),
      layak: boolDari(m['layak'], true),
      sertifikatKode: teksAtauNull(m['sertifikatKode']),
    );
  }
}

/// Satu sertifikat di daftar admin (`kelolaKabar.sertifikatDaftar`), termasuk tautan berkasnya ([url], hanya admin).
class SertifikatAdmin {
  const SertifikatAdmin({
    required this.kode,
    this.uid = '',
    this.nama = '',
    this.nomor = '',
    this.peran = '',
    this.kelas,
    this.peranLabel = '',
    this.keterangan = '',
    this.periode = '',
    this.terbit = '',
    this.status = StatusSertifikat.aktif,
    this.alasanCabut,
    this.dicabut,
    this.url,
    this.syaratTerpenuhi = false,
    this.tambahan = false,
    this.dibuat,
  });

  final String kode;

  /// Pemilik; kosong untuk sertifikat tambahan yang tidak tersambung ke akun.
  final String uid;
  final String nama;
  final String nomor;
  final String peran;
  final String? kelas;
  final String peranLabel;
  final String keterangan;
  final String periode;
  final String terbit;
  final StatusSertifikat status;
  final String? alasanCabut;
  final DateTime? dicabut;

  /// Tautan berkas sertifikat; null bila belum ditempel.
  final String? url;
  final bool syaratTerpenuhi;

  /// Sertifikat tambahan (A-156): orang yang tidak terdaftar di program; bisa dihapus dan disambungkan ke akun.
  final bool tambahan;
  final DateTime? dibuat;

  bool get aktif => status == StatusSertifikat.aktif;
  bool get adaBerkas => url != null;

  /// Sertifikat tambahan yang tersambung ke akun portal.
  bool get tersambung => uid.isNotEmpty;

  factory SertifikatAdmin.dariMap(Object? v) {
    final m = petaDari(v);
    return SertifikatAdmin(
      kode: teksDari(m['kode']),
      uid: teksDari(m['uid']),
      nama: teksDari(m['nama']),
      nomor: teksDari(m['nomor']),
      peran: teksDari(m['peran']),
      kelas: teksAtauNull(m['kelas']),
      peranLabel: teksDari(m['peranLabel']),
      keterangan: teksDari(m['keterangan']),
      periode: teksDari(m['periode']),
      terbit: teksDari(m['terbit']),
      status: StatusSertifikat.dari(m['status']),
      alasanCabut: teksAtauNull(m['alasanCabut']),
      dicabut: waktuDari(m['dicabutMs']),
      url: teksAtauNull(m['url']),
      syaratTerpenuhi: boolDari(m['syaratTerpenuhi']),
      tambahan: boolDari(m['tambahan']),
      dibuat: waktuDari(m['dibuatMs']),
    );
  }
}

/// Isian satu sertifikat yang dikirim ke `sertifikatSiapkan` (dengan [uid]) dan `sertifikatUbah`.
class IsiSertifikat {
  const IsiSertifikat({this.uid = '', required this.nomor, required this.nama, required this.peranLabel, this.keterangan = ''});

  final String uid;
  final String nomor;
  final String nama;
  final String peranLabel;
  final String keterangan;

  IsiSertifikat salin({String? nomor, String? nama, String? peranLabel, String? keterangan}) => IsiSertifikat(
    uid: uid,
    nomor: nomor ?? this.nomor,
    nama: nama ?? this.nama,
    peranLabel: peranLabel ?? this.peranLabel,
    keterangan: keterangan ?? this.keterangan,
  );

  /// Butir `daftar` untuk `sertifikatSiapkan`.
  Map<String, Object?> keMapSiapkan() => {'uid': uid, 'nomor': nomor, 'nama': nama, 'peranLabel': peranLabel, 'keterangan': keterangan};
}
