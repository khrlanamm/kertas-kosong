import 'package:cloud_firestore/cloud_firestore.dart';

import '../model.dart' show JenisProgram, Json, Kuliah, Minat, StatusPendaftar;
import 'dasar.dart';
import 'kontrak.dart';
import 'model_kabar.dart' show IsianKabar, isianDari;
import 'model_presensi.dart' show HadirSeminar;
import 'model_program.dart';

/// Keanggotaan satu orang di satu program bimbel (`keanggotaan/{uid}`; id dokumen = uid).
/// Hanya pemilik dan admin yang membacanya. Tidak dihapus saat program selesai.
class Keanggotaan {
  const Keanggotaan({
    required this.uid,
    this.programId = '',
    this.peran = PeranProgram.peserta,
    this.status = StatusPendaftar.menunggu,
    this.kelas,
    this.mapel = const [],
    this.nama = '',
    this.dibuat,
    this.diperbarui,
  });

  final String uid;
  final String programId;
  final PeranProgram peran;

  /// `menunggu` atau `diterima`; keanggotaan tidak ada saat `ditolak`.
  final StatusPendaftar status;

  /// Kelas peserta; null bila belum dibagi.
  final String? kelas;

  /// Id mapel staf (diturunkan dari slot).
  final List<String> mapel;

  /// Nama lengkap.
  final String nama;
  final DateTime? dibuat;
  final DateTime? diperbarui;

  factory Keanggotaan.dariDok(DocumentSnapshot<Json> d) => Keanggotaan.dariMap(d.id, d.data());

  factory Keanggotaan.dariMap(String id, Object? data) {
    final m = petaDari(data);
    return Keanggotaan(
      uid: id,
      programId: teksDari(m['programId']),
      peran: PeranProgram.dari(m['peran']),
      status: StatusPendaftar.dari(m['status']),
      kelas: teksAtauNull(m['kelas']),
      mapel: daftarTeks(m['mapel']),
      nama: teksDari(m['nama']),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
    );
  }

  bool get diterima => status == StatusPendaftar.diterima;

  /// Anggota diterima program [pid] dengan peran [p].
  bool diterimaDi(String pid, [PeranProgram? p]) => diterima && programId == pid && (p == null || peran == p);

  /// Peserta diterima yang sudah punya kelas (syarat absen).
  bool get pesertaBerkelas => diterima && peran == PeranProgram.peserta && kelas != null;
}

/// Satu orang di tim pengajar sebuah slot. `nama` = nama lengkap, tampil dengan persetujuan `setuju.tampilTim`.
class Orang {
  const Orang({required this.uid, this.nama = ''});

  final String uid;
  final String nama;

  factory Orang.dariMap(Object? v) {
    final m = petaDari(v);
    return Orang(uid: teksDari(m['uid']), nama: teksDari(m['nama']));
  }

  Json keMap() => {'uid': uid, 'nama': nama};
}

/// Pasangan kelas dan mapel (`slot/{kelas_mapel}`) yang punya tentor dan fasilitator.
class Slot {
  const Slot({
    required this.id,
    required this.kelas,
    required this.mapel,
    this.tentor = const [],
    this.fasilitator = const [],
    this.tentorUid = const [],
    this.fasilitatorUid = const [],
    this.diperbarui,
  });

  /// `{kelas}_{mapel}`.
  final String id;
  final String kelas;
  final String mapel;
  final List<Orang> tentor;
  final List<Orang> fasilitator;

  /// Larik uid yang dipakai rules; selalu sejalan dengan [tentor] dan [fasilitator] dari server.
  final List<String> tentorUid;
  final List<String> fasilitatorUid;
  final DateTime? diperbarui;

  static String buatId(String kelas, String mapel) => '${kelas}_$mapel';

  factory Slot.dariDok(DocumentSnapshot<Json> d) => Slot.dariMap(d.id, d.data());

  factory Slot.dariMap(String id, Object? data) {
    final m = petaDari(data);
    final bagian = id.split('_');
    final tentor = daftarDari(m['tentor'], Orang.dariMap);
    final fasilitator = daftarDari(m['fasilitator'], Orang.dariMap);
    return Slot(
      id: id,
      kelas: teksDari(m['kelas'], bagian.first),
      mapel: teksDari(m['mapel'], bagian.length > 1 ? bagian.sublist(1).join('_') : ''),
      tentor: tentor,
      fasilitator: fasilitator,
      tentorUid: m['tentorUid'] is List ? daftarTeks(m['tentorUid']) : [for (final o in tentor) o.uid],
      fasilitatorUid: m['fasilitatorUid'] is List ? daftarTeks(m['fasilitatorUid']) : [for (final o in fasilitator) o.uid],
      diperbarui: waktuDari(m['diperbarui']),
    );
  }

  /// Tim staf untuk satu peran; peserta tidak punya tim.
  List<Orang> tim(PeranProgram peran) => switch (peran) {
    PeranProgram.tentor => tentor,
    PeranProgram.fasilitator => fasilitator,
    PeranProgram.peserta => const [],
  };

  bool tentornya(String uid) => tentorUid.contains(uid);
  bool fasilitatornya(String uid) => fasilitatorUid.contains(uid);
  bool memuat(String uid) => tentorUid.contains(uid) || fasilitatorUid.contains(uid);

  /// Slot belum lengkap: tanpa tentor atau tanpa fasilitator (peringatan `mulaiKelas`).
  bool get belumLengkap => tentorUid.isEmpty || fasilitatorUid.isEmpty;
}

/// Persetujuan tersimpan di `pendaftar.data.setuju` (ditulis server). Kolom null tidak berlaku untuk peran atau jenis
/// programnya: seminar hanya memuat [data] dan [versi].
class Persetujuan {
  const Persetujuan({this.data = false, this.rekaman, this.kontrak, this.tampilTim, this.izinOrangTua = false, this.versi = '', this.pada});

  final bool data;

  /// Peserta bimbel dan staf.
  final bool? rekaman;

  /// Kontrak belajar peserta bimbel.
  final bool? kontrak;

  /// Staf: namanya boleh tampil di tim pengajar.
  final bool? tampilTim;

  /// Pendaftar di bawah 18 tahun.
  final bool izinOrangTua;
  final String versi;
  final DateTime? pada;

  factory Persetujuan.dariMap(Object? v) {
    final m = petaDari(v);
    bool? mungkin(String k) => m[k] is bool ? m[k] as bool : null;
    return Persetujuan(
      data: boolDari(m['data']),
      rekaman: mungkin('rekaman'),
      kontrak: mungkin('kontrak'),
      tampilTim: mungkin('tampilTim'),
      izinOrangTua: boolDari(m['izinOrangTua']),
      versi: teksDari(m['versi']),
      pada: waktuDari(m['pada']),
    );
  }

  /// Tanpa [pada].
  Json keMap() => {
    'data': data,
    'rekaman': ?rekaman,
    'kontrak': ?kontrak,
    'tampilTim': ?tampilTim,
    if (izinOrangTua) 'izinOrangTua': true,
    'versi': versi,
  };
}

/// Isi `pendaftar.data` (kontrak 4.2, A-163, A-165): salinan profil saat mendaftar, persetujuan, isian staf, dan jawaban.
/// Hanya ditulis server; portal tidak mengirim data akun.
class DataPendaftar {
  const DataPendaftar({
    this.nama = '',
    this.noHp = '',
    this.instagram = '',
    this.jenisKelamin = '',
    this.tanggalLahir = '',
    this.negara = '',
    this.kotaLuar = '',
    this.provinsi = '',
    this.kota = '',
    this.alamat = '',
    this.kodePos = '',
    this.jenjang = '',
    this.sekolah = '',
    this.kelas = '',
    this.tahunLulus = '',
    this.minat = const [],
    this.kampus = '',
    this.fakultas = '',
    this.jurusan = '',
    this.angkatan = '',
    this.s1,
    this.pilihanMapel = const [],
    this.pengalaman = '',
    this.kesanggupan = false,
    this.setuju = const Persetujuan(),
    this.isian = const {},
  });

  final String nama;
  final String noHp;

  /// Kosong pada pendaftaran sebelum A-170.
  final String instagram;

  /// `Kontrak.daftarJenisKelamin`; kosong bila profilnya belum mengisi saat mendaftar (A-176).
  final String jenisKelamin;

  /// `YYYY-MM-DD`.
  final String tanggalLahir;

  /// Kosong = tinggal di Indonesia.
  final String negara;
  final String kotaLuar;
  final String provinsi;
  final String kota;
  final String alamat;
  final String kodePos;

  /// `Kontrak.daftarJenjang`.
  final String jenjang;
  final String sekolah;

  /// Kelas sekolah (`X`, `XI`, `XII`), bukan kelas bimbel.
  final String kelas;
  final String tahunLulus;
  final List<Minat> minat;

  /// Jenjang `s1` dan `s2`: kampus yang sedang atau terakhir ditempuh.
  final String kampus;
  final String fakultas;

  /// Program studi.
  final String jurusan;

  /// Tahun masuk.
  final String angkatan;

  /// Pendidikan S1 sebelumnya (hanya jenjang `s2`).
  final Kuliah? s1;

  /// Staf: 1..3 id mapel.
  final List<String> pilihanMapel;
  final String pengalaman;
  final bool kesanggupan;
  final Persetujuan setuju;

  /// Jawaban pertanyaan program, `{idPertanyaan: isian}`.
  final Map<String, IsianKabar> isian;

  factory DataPendaftar.dariMap(Object? v) {
    final m = petaDari(v);
    return DataPendaftar(
      nama: teksDari(m['nama']),
      noHp: teksDari(m['noHp']),
      instagram: teksDari(m['instagram']),
      jenisKelamin: teksDari(m['jenisKelamin']),
      tanggalLahir: teksDari(m['tanggalLahir']),
      negara: teksDari(m['negara']),
      kotaLuar: teksDari(m['kotaLuar']),
      provinsi: teksDari(m['provinsi']),
      kota: teksDari(m['kota']),
      alamat: teksDari(m['alamat']),
      kodePos: teksDari(m['kodePos']),
      jenjang: teksDari(m['jenjang']),
      sekolah: teksDari(m['sekolah']),
      kelas: teksDari(m['kelas']),
      tahunLulus: teksDari(m['tahunLulus']),
      minat: daftarDari(m['minat'], Minat.dariMap),
      kampus: teksDari(m['kampus']),
      fakultas: teksDari(m['fakultas']),
      jurusan: teksDari(m['jurusan']),
      angkatan: teksDari(m['angkatan']),
      s1: Kuliah.dariMap(m['s1']),
      pilihanMapel: daftarTeks(m['pilihanMapel']),
      pengalaman: teksDari(m['pengalaman']),
      kesanggupan: boolDari(m['kesanggupan']),
      setuju: Persetujuan.dariMap(m['setuju']),
      isian: isianDari(m['isian']),
    );
  }

  /// Salinan profil ini dalam bentuk dokumen `pengguna/{uid}` (kebalikan `salinProfil` server), untuk tampilan.
  Json get isiProfil {
    final kini = {'kampus': kampus, 'fakultas': fakultas, 'prodi': jurusan, 'tahunMasuk': angkatan};
    return {
      'nama': nama,
      'noHp': noHp,
      'instagram': instagram,
      'jenisKelamin': jenisKelamin,
      'tanggalLahir': tanggalLahir,
      'negara': negara,
      'kotaLuar': kotaLuar,
      'provinsi': provinsi,
      'kota': kota,
      'alamat': alamat,
      'kodePos': kodePos,
      'jenjang': jenjang,
      'sekolah': sekolah,
      'kelas': kelas,
      'tahunLulus': tahunLulus,
      'minat': [for (final x in minat) x.keMap()],
      's1': jenjang == Kontrak.jenjangS1 ? kini : s1?.keMap(),
      's2': jenjang == Kontrak.jenjangS2 ? kini : null,
    };
  }

  /// Asal ringkas: kampus untuk jenjang kuliah, selain itu sekolah.
  String get instansi => jenjang == Kontrak.jenjangS1 || jenjang == Kontrak.jenjangS2 || sekolah.isEmpty ? kampus : sekolah;

  /// Bentuk tersimpan tanpa `setuju.pada`; kolom kosong dilewati. Dipakai unduhan Data saya.
  Json keMap() {
    final teks = <String, String>{
      'nama': nama,
      'noHp': noHp,
      'instagram': instagram,
      'jenisKelamin': jenisKelamin,
      'tanggalLahir': tanggalLahir,
      'negara': negara,
      'kotaLuar': kotaLuar,
      'provinsi': provinsi,
      'kota': kota,
      'alamat': alamat,
      'kodePos': kodePos,
      'jenjang': jenjang,
      'sekolah': sekolah,
      'kelas': kelas,
      'tahunLulus': tahunLulus,
      'kampus': kampus,
      'fakultas': fakultas,
      'jurusan': jurusan,
      'angkatan': angkatan,
      'pengalaman': pengalaman,
    };
    return {
      for (final e in teks.entries)
        if (e.value.isNotEmpty) e.key: e.value,
      if (minat.isNotEmpty) 'minat': [for (final x in minat) x.keMap()],
      's1': ?s1?.keMap(),
      if (pilihanMapel.isNotEmpty) 'pilihanMapel': pilihanMapel,
      if (kesanggupan) 'kesanggupan': true,
      'setuju': setuju.keMap(),
      if (isian.isNotEmpty) 'isian': {for (final e in isian.entries) e.key: _isianKeMap(e.value)},
    };
  }

  static Json _isianKeMap(IsianKabar i) {
    final berkas = i.berkas;
    return {
      'teks': ?i.teks,
      'pilihan': ?i.pilihan,
      if (berkas != null) 'berkas': {'path': ?berkas.path, 'nama': berkas.nama, 'tipe': berkas.tipe, 'ukuran': berkas.ukuran},
    };
  }
}

/// Dokumen `program/{pid}/pendaftar/{uid}` untuk program bimbel. Dinamai `PendaftarProgram` supaya tidak bentrok dengan
/// `PendaftarProgram` di data/model.dart (seminar dan bimbel lama; dipensiunkan setelah M3).
class PendaftarProgram {
  const PendaftarProgram({
    required this.uid,
    required this.programId,
    this.email = '',
    this.jenis = JenisProgram.bimbel,
    this.peran = PeranProgram.peserta,
    this.status = StatusPendaftar.menunggu,
    this.kelas,
    required this.data,
    this.fotoPath = '',
    this.catatanAdmin = '',
    this.dibuat,
    this.diperbarui,
    this.diputuskanOleh,
    this.diputuskanPada,
    this.hadir,
  });

  final String uid;
  final String programId;
  final String email;
  final JenisProgram jenis;

  /// Peran kosong di dokumen dibaca sebagai peserta.
  final PeranProgram peran;
  final StatusPendaftar status;

  /// Kelas bimbel peserta; null bila belum dibagi.
  final String? kelas;
  final DataPendaftar data;

  /// Selalu `foto/{pid}/{uid}/formal` bila ada foto; foto hanya terbaca lewat `ambilFoto`.
  final String fotoPath;

  /// Terlihat oleh pendaftar.
  final String catatanAdmin;
  final DateTime? dibuat;
  final DateTime? diperbarui;
  final String? diputuskanOleh;
  final DateTime? diputuskanPada;

  /// Kehadiran seminar (hanya seminar, hanya ditulis server). Null = belum hadir.
  final HadirSeminar? hadir;

  /// [programIdInduk] dipakai bila dokumen tidak memuat `programId` (id program dari jalur dokumen).
  factory PendaftarProgram.dariDok(DocumentSnapshot<Json> d) => PendaftarProgram.dariMap(d.id, d.data(), programIdInduk: d.reference.parent.parent?.id ?? '');

  factory PendaftarProgram.dariMap(String id, Object? data, {String programIdInduk = ''}) {
    final m = petaDari(data);
    final peran = PeranProgram.dari(m['peran']);
    return PendaftarProgram(
      uid: id,
      programId: teksDari(m['programId'], programIdInduk),
      email: teksDari(m['email']),
      jenis: JenisProgram.dari(m['jenis']),
      peran: peran,
      status: StatusPendaftar.dari(m['status']),
      kelas: teksAtauNull(m['kelas']),
      data: DataPendaftar.dariMap(m['data']),
      fotoPath: teksDari(m['fotoPath']),
      catatanAdmin: teksDari(m['catatanAdmin']),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
      diputuskanOleh: teksAtauNull(m['diputuskanOleh']),
      diputuskanPada: waktuDari(m['diputuskanPada']),
      hadir: HadirSeminar.dariMap(m['hadir']),
    );
  }

  String get nama => data.nama;
  bool get diterima => status == StatusPendaftar.diterima;

  /// Ada foto formal tersimpan.
  bool get adaFoto => fotoPath.isNotEmpty;
}
