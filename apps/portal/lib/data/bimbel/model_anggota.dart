import 'package:cloud_firestore/cloud_firestore.dart';

import '../../util/waktu.dart';
import '../model.dart' show JenisProgram, Json, Minat, StatusPendaftar;
import 'dasar.dart';
import 'kontrak.dart';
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

/// Wali peserta berusia di bawah 18 tahun. Berbeda dari `Wali` di data/model.dart karena memuat `hubungan`.
class DataWali {
  const DataWali({this.nama = '', this.noHp = '', this.hubungan = ''});

  final String nama;
  final String noHp;
  final String hubungan;

  static DataWali? dariMap(Object? v) {
    if (v is! Map) return null;
    final m = petaDari(v);
    return DataWali(nama: teksDari(m['nama']), noHp: teksDari(m['noHp']), hubungan: teksDari(m['hubungan']));
  }

  Json keMap() => {'nama': nama, 'noHp': noHp, 'hubungan': hubungan};
}

/// Persetujuan peserta. `pada` hanya terbaca dari dokumen; server yang menulisnya, jadi tidak dikirim ([keMap]).
class PersetujuanPeserta {
  const PersetujuanPeserta({
    this.data = false,
    this.rekaman = false,
    this.kontrak = false,
    this.versi = Kontrak.versiKebijakan,
    this.waliRekaman,
    this.waliFoto,
    this.pada,
  });

  final bool data;
  final bool rekaman;
  final bool kontrak;

  /// Harus sama persis dengan `Kontrak.versiKebijakan` saat mendaftar.
  final String versi;

  /// Hanya untuk peserta di bawah 18 tahun.
  final bool? waliRekaman;
  final bool? waliFoto;
  final DateTime? pada;

  factory PersetujuanPeserta.dariMap(Object? v) {
    final m = petaDari(v);
    return PersetujuanPeserta(
      data: boolDari(m['data']),
      rekaman: boolDari(m['rekaman']),
      kontrak: boolDari(m['kontrak']),
      versi: teksDari(m['versi']),
      waliRekaman: m['waliRekaman'] is bool ? m['waliRekaman'] as bool : null,
      waliFoto: m['waliFoto'] is bool ? m['waliFoto'] as bool : null,
      pada: waktuDari(m['pada']),
    );
  }

  Json keMap() => {
    'data': data,
    'rekaman': rekaman,
    'kontrak': kontrak,
    'versi': versi,
    'waliRekaman': ?waliRekaman,
    'waliFoto': ?waliFoto,
  };
}

/// Persetujuan staf. `tampilTim` = boleh tampil di tim pengajar.
class PersetujuanStaf {
  const PersetujuanStaf({this.data = false, this.rekaman = false, this.tampilTim = false, this.versi = Kontrak.versiKebijakan, this.pada});

  final bool data;
  final bool rekaman;
  final bool tampilTim;
  final String versi;
  final DateTime? pada;

  factory PersetujuanStaf.dariMap(Object? v) {
    final m = petaDari(v);
    return PersetujuanStaf(
      data: boolDari(m['data']),
      rekaman: boolDari(m['rekaman']),
      tampilTim: boolDari(m['tampilTim']),
      versi: teksDari(m['versi']),
      pada: waktuDari(m['pada']),
    );
  }

  Json keMap() => {'data': data, 'rekaman': rekaman, 'tampilTim': tampilTim, 'versi': versi};
}

/// Isi formulir pendaftaran (`pendaftar.data`). [keMap] menghasilkan `data` yang dikirim ke `daftarProgram`.
sealed class DataPendaftar {
  const DataPendaftar();

  /// Membaca `data` menurut peran: staf menjadi [DataStaf], selain itu [DataPeserta].
  factory DataPendaftar.dariMap(Object? v, PeranProgram peran) => peran.staf ? DataStaf.dariMap(v, peran) : DataPeserta.dariMap(v);

  PeranProgram get peran;
  String get nama;

  /// Jawaban pertanyaan tambahan, `{idPertanyaan: teks}`.
  Map<String, String> get tambahan;

  /// Bentuk yang dikirim ke `daftarProgram` (tanpa `setuju.pada`, yang ditulis server).
  Json keMap();
}

class DataPeserta extends DataPendaftar {
  const DataPeserta({
    this.nama = '',
    this.sekolah = '',
    this.kelas = '',
    this.kota = '',
    this.noHp = '',
    this.alamat = '',
    this.minat = const [],
    this.tanggalLahir = '',
    this.eligibleSnbp = '',
    this.nomorSnbp = '',
    this.wali,
    this.motivasi = '',
    this.tambahan = const {},
    this.setuju = const PersetujuanPeserta(),
  });

  @override
  final String nama;
  final String sekolah;

  /// Kelas sekolah, mis. "12 IPA" (bukan kelas bimbel).
  final String kelas;
  final String kota;
  final String noHp;
  final String alamat;
  final List<Minat> minat;

  /// `YYYY-MM-DD`.
  final String tanggalLahir;

  /// "ya", "tidak", "belumTahu", atau kosong.
  final String eligibleSnbp;
  final String nomorSnbp;
  final DataWali? wali;
  final String motivasi;
  @override
  final Map<String, String> tambahan;
  final PersetujuanPeserta setuju;

  @override
  PeranProgram get peran => PeranProgram.peserta;

  factory DataPeserta.dariMap(Object? v) {
    final m = petaDari(v);
    return DataPeserta(
      nama: teksDari(m['nama']),
      sekolah: teksDari(m['sekolah']),
      kelas: teksDari(m['kelas']),
      kota: teksDari(m['kota']),
      noHp: teksDari(m['noHp']),
      alamat: teksDari(m['alamat']),
      minat: daftarDari(m['minat'], Minat.dariMap),
      tanggalLahir: teksDari(m['tanggalLahir']),
      eligibleSnbp: teksDari(m['eligibleSnbp']),
      nomorSnbp: teksDari(m['nomorSnbp']),
      wali: DataWali.dariMap(m['wali']),
      motivasi: teksDari(m['motivasi']),
      tambahan: petaTeks(m['tambahan']),
      setuju: PersetujuanPeserta.dariMap(m['setuju']),
    );
  }

  /// Usia pada [sekarang]; null bila `tanggalLahir` bukan tanggal sah. Memakai tanggal UTC seperti server (selalu sama atau
  /// lebih ketat daripada tanggal WIB; A-66). Server menghitung ulang; ini hanya untuk tampilan formulir.
  int? usia(DateTime sekarang) => Fase.tanggal(tanggalLahir) == null ? null : usiaPada(tanggalLahir, sekarang.toUtc());

  /// Wajib wali bila usia di bawah `Kontrak.batasUsiaDewasa`. Tanggal lahir tidak sah dianggap wajib (sisi aman).
  bool perluWali(DateTime sekarang) => (usia(sekarang) ?? 0) < Kontrak.batasUsiaDewasa;

  @override
  Json keMap() => {
    'nama': nama,
    'sekolah': sekolah,
    'kelas': kelas,
    'kota': kota,
    'noHp': noHp,
    'alamat': alamat,
    'minat': [for (final x in minat) x.keMap()],
    'tanggalLahir': tanggalLahir,
    'eligibleSnbp': eligibleSnbp,
    'nomorSnbp': nomorSnbp,
    'wali': ?wali?.keMap(),
    'motivasi': motivasi,
    if (tambahan.isNotEmpty) 'tambahan': tambahan,
    'setuju': setuju.keMap(),
  };
}

class DataStaf extends DataPendaftar {
  const DataStaf({
    required this.peran,
    this.nama = '',
    this.noHp = '',
    this.alamat = '',
    this.kota = '',
    this.kampus = '',
    this.jurusan = '',
    this.angkatan = '',
    this.pilihanMapel = const [],
    this.pengalaman = '',
    this.kesanggupan = false,
    this.tambahan = const {},
    this.setuju = const PersetujuanStaf(),
  });

  /// `tentor` atau `fasilitator`.
  @override
  final PeranProgram peran;
  @override
  final String nama;
  final String noHp;
  final String alamat;
  final String kota;
  final String kampus;
  final String jurusan;

  /// Tahun angkatan, 4 digit.
  final String angkatan;

  /// 1..3 id mapel.
  final List<String> pilihanMapel;
  final String pengalaman;
  final bool kesanggupan;
  @override
  final Map<String, String> tambahan;
  final PersetujuanStaf setuju;

  /// Peran staf bawaan [PeranProgram.tentor] bila [peran] bukan staf.
  factory DataStaf.dariMap(Object? v, [PeranProgram peran = PeranProgram.tentor]) {
    final m = petaDari(v);
    return DataStaf(
      peran: peran.staf ? peran : PeranProgram.tentor,
      nama: teksDari(m['nama']),
      noHp: teksDari(m['noHp']),
      alamat: teksDari(m['alamat']),
      kota: teksDari(m['kota']),
      kampus: teksDari(m['kampus']),
      jurusan: teksDari(m['jurusan']),
      angkatan: teksDari(m['angkatan']),
      pilihanMapel: daftarTeks(m['pilihanMapel']),
      pengalaman: teksDari(m['pengalaman']),
      kesanggupan: boolDari(m['kesanggupan']),
      tambahan: petaTeks(m['tambahan']),
      setuju: PersetujuanStaf.dariMap(m['setuju']),
    );
  }

  @override
  Json keMap() => {
    'nama': nama,
    'noHp': noHp,
    'alamat': alamat,
    'kota': kota,
    'kampus': kampus,
    'jurusan': jurusan,
    'angkatan': angkatan,
    'pilihanMapel': pilihanMapel,
    if (pengalaman.isNotEmpty) 'pengalaman': pengalaman,
    'kesanggupan': kesanggupan,
    if (tambahan.isNotEmpty) 'tambahan': tambahan,
    'setuju': setuju.keMap(),
  };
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
    this.buktiPath = const {},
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

  /// Bukti media sosial yang tersimpan (A-125): selalu `foto/{pid}/{uid}/bukti-{platform}`; berkasnya hanya terbaca lewat
  /// `ambilFoto` dengan `jenis`. Kosong bila belum ada bukti.
  final Map<PlatformSosmed, String> buktiPath;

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
      data: DataPendaftar.dariMap(m['data'], peran),
      fotoPath: teksDari(m['fotoPath']),
      buktiPath: {
        for (final p in PlatformSosmed.values)
          if (teksDari(petaDari(m['buktiPath'])[p.nilai]).isNotEmpty) p: teksDari(petaDari(m['buktiPath'])[p.nilai]),
      },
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

  /// Ada bukti [platform] tersimpan.
  bool adaBukti(PlatformSosmed platform) => buktiPath.containsKey(platform);
}
