import 'package:cloud_firestore/cloud_firestore.dart';

import '../model.dart' show Json;
import 'dasar.dart';
import 'kontrak.dart';

// Kabar dan formulir (kontrak bagian 4.17 sampai 4.19, A-130): kabar program `program/{pid}/kabar/{id}`, kabar umum
// `kabar/{id}`, jawaban formulir `program/{pid}/jawaban/{kabarId}_{uid}`, dan status baca `bacaanKabar/{uid}`. Semua parser
// lunak: kolom yang hilang atau bertipe salah menjadi nilai bawaan dan tidak pernah melempar.

enum JenisKabar {
  info(Kontrak.jenisKabarInfo, 'Info'),
  formulir(Kontrak.jenisKabarFormulir, 'Formulir');

  const JenisKabar(this.nilai, this.label);

  final String nilai;
  final String label;

  /// Jenis tidak dikenal dibaca sebagai info (tidak meminta jawaban).
  static JenisKabar dari(Object? v) => v == Kontrak.jenisKabarFormulir ? formulir : info;
}

enum StatusKabar {
  draf(Kontrak.statusKabarDraf, 'Draf'),
  terbit(Kontrak.statusKabarTerbit, 'Terbit'),
  ditarik(Kontrak.statusKabarDitarik, 'Ditarik');

  const StatusKabar(this.nilai, this.label);

  final String nilai;
  final String label;

  /// Status hilang atau tidak dikenal dibaca sebagai draf (tidak tampil ke anggota).
  static StatusKabar dari(Object? v) => values.firstWhere((s) => s.nilai == v, orElse: () => draf);
}

/// Label [status] dengan memperhitungkan waktu [mulai] dan [sampai]: "Terjadwal" selama belum tampil, dan "Berakhir" sejak waktu
/// selesainya tiba (popup, lonceng, dan formulirnya sudah tidak tampil).
String labelStatusKabar(StatusKabar status, DateTime? mulai, DateTime sekarang, {DateTime? sampai}) {
  if (status != StatusKabar.terbit) return status.label;
  if (mulai != null && mulai.isAfter(sekarang)) return 'Terjadwal';
  return sampai != null && !sampai.isAfter(sekarang) ? 'Berakhir' : status.label;
}

enum JenisPertanyaan {
  pilihan(Kontrak.jenisPertanyaanKabarPilihan, 'Pilihan'),
  teks(Kontrak.jenisPertanyaanKabarTeks, 'Teks'),
  berkas(Kontrak.jenisPertanyaanKabarBerkas, 'Unggah berkas');

  const JenisPertanyaan(this.nilai, this.label);

  final String nilai;
  final String label;

  /// Jenis tidak dikenal dibaca sebagai teks.
  static JenisPertanyaan dari(Object? v) => values.firstWhere((j) => j.nilai == v, orElse: () => teks);
}

/// Satu opsi pertanyaan pilihan.
class OpsiKabar {
  const OpsiKabar({required this.id, required this.label});

  final String id;
  final String label;

  factory OpsiKabar.dariMap(Object? v) {
    final m = petaDari(v);
    return OpsiKabar(id: teksDari(m['id']), label: teksDari(m['label']));
  }

  Map<String, Object?> keMap() => {'id': id, 'label': label};

  @override
  bool operator ==(Object other) => other is OpsiKabar && other.id == id && other.label == label;

  @override
  int get hashCode => Object.hash(id, label);
}

/// Syarat tampil pertanyaan bersyarat: tampil bila jawaban pertanyaan pilihan [id] memuat opsi [nilai].
typedef SyaratTampil = ({String id, String nilai});

/// Satu pertanyaan formulir dalam bentuk tersimpan (semua kunci terisi, kontrak bagian 4.17).
class PertanyaanKabar {
  const PertanyaanKabar({
    required this.id,
    this.label = '',
    this.keterangan = '',
    this.jenis = JenisPertanyaan.teks,
    this.wajib = false,
    this.banyak = false,
    this.opsi = const [],
    this.maks,
    this.tampilJika,
  });

  final String id;
  final String label;
  final String keterangan;
  final JenisPertanyaan jenis;
  final bool wajib;

  /// Pilihan: boleh lebih dari satu jawaban.
  final bool banyak;
  final List<OpsiKabar> opsi;

  /// Teks: batas karakter jawaban; null untuk pilihan dan berkas.
  final int? maks;
  final SyaratTampil? tampilJika;

  /// Batas karakter jawaban teks yang berlaku (bawaan server bila [maks] kosong).
  int get maksTeks => maks ?? Kontrak.batasKabarTeksBawaan;

  bool get bersyarat => tampilJika != null;

  /// Bentuk tersimpan; kunci yang hilang diisi bawaan yang sama dengan server (`normalPertanyaanKabar`).
  factory PertanyaanKabar.dariMap(Object? v) {
    final m = petaDari(v);
    final jenis = JenisPertanyaan.dari(m['jenis']);
    final t = m['tampilJika'];
    final tm = t is Map ? petaDari(t) : null;
    final idSyarat = tm == null ? '' : teksDari(tm['id']);
    return PertanyaanKabar(
      id: teksDari(m['id']),
      label: teksDari(m['label']),
      keterangan: teksDari(m['keterangan']),
      jenis: jenis,
      wajib: boolDari(m['wajib']),
      banyak: boolDari(m['banyak']),
      opsi: daftarDari(m['opsi'], OpsiKabar.dariMap),
      maks: intAtauNull(m['maks']) ?? (jenis == JenisPertanyaan.teks ? Kontrak.batasKabarTeksBawaan : null),
      tampilJika: idSyarat.isEmpty ? null : (id: idSyarat, nilai: teksDari(tm!['nilai'])),
    );
  }

  /// Bentuk ringkas masukan `kelolaKabar.simpan`: kunci yang sama dengan bawaan server dilewati (keterangan kosong, `banyak`
  /// false, opsi kosong, `maks` teks 300, `tampilJika` null). Server menormalkan bentuk ini kembali menjadi bentuk tersimpan.
  Map<String, Object?> keMapSimpan() => {
    'id': id,
    'label': label,
    if (keterangan.isNotEmpty) 'keterangan': keterangan,
    'jenis': jenis.nilai,
    'wajib': wajib,
    if (banyak) 'banyak': true,
    if (opsi.isNotEmpty) 'opsi': [for (final o in opsi) o.keMap()],
    if (jenis == JenisPertanyaan.teks && maksTeks != Kontrak.batasKabarTeksBawaan) 'maks': maksTeks,
    if (tampilJika case final t?) 'tampilJika': {'id': t.id, 'nilai': t.nilai},
  };

  /// Bagian yang terkunci setelah formulir dijawab (sama dengan `intiTerkunci` server): id, jenis, wajib, banyak, maks,
  /// syarat tampil, dan id opsi. Label, keterangan, dan label opsi boleh berubah.
  String get intiTerkunci => [
    id,
    jenis.nilai,
    wajib,
    banyak,
    jenis == JenisPertanyaan.teks ? maksTeks : null,
    tampilJika?.id,
    tampilJika?.nilai,
    for (final o in opsi) o.id,
  ].join('|');

  PertanyaanKabar salin({
    String? label,
    String? keterangan,
    JenisPertanyaan? jenis,
    bool? wajib,
    bool? banyak,
    List<OpsiKabar>? opsi,
    int? maks,
    bool hapusMaks = false,
    SyaratTampil? tampilJika,
    bool hapusTampilJika = false,
  }) => PertanyaanKabar(
    id: id,
    label: label ?? this.label,
    keterangan: keterangan ?? this.keterangan,
    jenis: jenis ?? this.jenis,
    wajib: wajib ?? this.wajib,
    banyak: banyak ?? this.banyak,
    opsi: opsi ?? this.opsi,
    maks: hapusMaks ? null : (maks ?? this.maks),
    tampilJika: hapusTampilJika ? null : (tampilJika ?? this.tampilJika),
  );
}

/// Formulir sebuah kabar berjenis formulir.
class FormulirKabar {
  const FormulirKabar({this.pertanyaan = const [], this.syaratSertifikat = false, this.labelKonfirmasi = ''});

  /// Kosong hanya pada pesan penerimaan berjenis pengumuman (A-183).
  final List<PertanyaanKabar> pertanyaan;

  /// Label tombol konfirmasi pesan penerimaan berjenis pengumuman (A-183); kosong pada formulir biasa.
  final String labelKonfirmasi;

  /// Pengumuman dengan tombol konfirmasi: tanpa pertanyaan, dijawab dengan isian kosong (A-183).
  bool get konfirmasiSaja => pertanyaan.isEmpty;

  /// Formulir ini syarat membuka sertifikat (M4). Diatur di editor kabar ("Wajib diisi sebelum sertifikat dibuka") dan
  /// terkunci setelah formulir dijawab.
  final bool syaratSertifikat;

  factory FormulirKabar.dariMap(Object? v) {
    final m = petaDari(v);
    return FormulirKabar(
      pertanyaan: daftarDari(m['pertanyaan'], PertanyaanKabar.dariMap),
      syaratSertifikat: boolDari(m['syaratSertifikat']),
      labelKonfirmasi: teksDari(m['labelKonfirmasi']),
    );
  }

  Map<String, Object?> keMapSimpan() => {'pertanyaan': [for (final p in pertanyaan) p.keMapSimpan()], 'syaratSertifikat': syaratSertifikat};

  PertanyaanKabar? cari(String id) {
    for (final p in pertanyaan) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// Sasaran kabar program. Larik kosong berarti semua; saringan kelas hanya berlaku untuk peserta.
class SasaranKabar {
  const SasaranKabar({this.peran = const [], this.kelas = const []});

  final List<String> peran;
  final List<String> kelas;

  bool get semua => peran.isEmpty && kelas.isEmpty;

  factory SasaranKabar.dariMap(Object? v) {
    final m = petaDari(v);
    return SasaranKabar(peran: daftarTeks(m['peran']), kelas: daftarTeks(m['kelas']));
  }

  Map<String, Object?> keMap() => {'peran': peran, 'kelas': kelas};
}

/// Pangkal kunci butir `bacaanKabar.dikonfirmasi`: `{pid}/{id}` untuk kabar program, `_/{id}` untuk kabar umum. Butir baru
/// diberi nomor terbitannya, lihat [Kabar.kunciTerbit].
String kunciBacaanKabar(String? programId, String id) => '${programId ?? '_'}/$id';

/// Satu kabar program ([programId] terisi) atau kabar umum ([programId] null).
class Kabar {
  const Kabar({
    required this.id,
    this.programId,
    this.judul = '',
    this.isi = '',
    this.jenis = JenisKabar.info,
    this.popup = false,
    this.mulai,
    this.sampai,
    this.status = StatusKabar.draf,
    this.sasaran = const SasaranKabar(),
    this.formulir,
    this.sumber = Kontrak.sumberKabarAdmin,
    this.rujukan,
    this.jumlahJawaban = 0,
    this.dibuat,
    this.diperbarui,
    this.terbitPada,
  });

  final String id;

  /// Null untuk kabar umum (`kabar/{id}`).
  final String? programId;
  final String judul;

  /// Isi Markdown.
  final String isi;
  final JenisKabar jenis;
  final bool popup;
  final DateTime? mulai;

  /// Null = tanpa batas.
  final DateTime? sampai;
  final StatusKabar status;
  final SasaranKabar sasaran;

  /// Hanya untuk jenis formulir.
  final FormulirKabar? formulir;

  /// `admin` atau `jadwal` (kabar otomatis geser jadwal).
  final String sumber;

  /// Id pertemuan untuk kabar otomatis jadwal.
  final String? rujukan;
  final int jumlahJawaban;
  final DateTime? dibuat;
  final DateTime? diperbarui;
  final DateTime? terbitPada;

  bool get umum => programId == null;

  /// Label status untuk admin: kabar terbit yang waktu mulainya belum tiba belum tampil ke siapa pun, dan yang waktu selesainya
  /// sudah tiba tidak tampil lagi.
  String labelStatus(DateTime sekarang) => labelStatusKabar(status, mulai, sekarang, sampai: sampai);
  bool get berformulir => jenis == JenisKabar.formulir && formulir != null;
  bool get dijawab => jumlahJawaban > 0;
  bool get otomatis => sumber == Kontrak.sumberKabarJadwal;

  /// Pesan penerimaan satu peran (A-183): diatur di langkah Pendaftaran, bukan di editor kabar.
  bool get penerimaan => sumber == Kontrak.sumberKabarPenerimaan;

  /// Peran pesan penerimaan (dari sasarannya); null untuk kabar lain.
  String? get peranPenerimaan => penerimaan && sasaran.peran.length == 1 ? sasaran.peran.single : null;

  /// Kunci tetap kabar ini, sama di semua terbitannya.
  String get kunciBacaan => kunciBacaanKabar(programId, id);

  /// Kunci terbitan ini di `bacaanKabar.dikonfirmasi`: `{kunciBacaan}@{detik terbitPada}` (A-217). Kabar yang ditarik lalu
  /// diterbitkan lagi mendapat kunci baru, jadi diberitahukan lagi ke yang sudah menutup terbitan sebelumnya.
  String get kunciTerbit {
    final t = terbitPada;
    return t == null ? kunciBacaan : '$kunciBacaan@${t.millisecondsSinceEpoch ~/ 1000}';
  }

  factory Kabar.dariDok(DocumentSnapshot<Json> d, {String? programId}) => Kabar.dariMap(d.id, d.data(), programId: programId);

  factory Kabar.dariMap(String id, Object? data, {String? programId}) {
    final m = petaDari(data);
    final jenis = JenisKabar.dari(m['jenis']);
    final f = m['formulir'];
    return Kabar(
      id: id,
      programId: programId,
      judul: teksDari(m['judul']),
      isi: teksDari(m['isi']),
      jenis: jenis,
      popup: boolDari(m['popup']),
      mulai: waktuDari(m['mulai']),
      sampai: waktuDari(m['sampai']),
      status: StatusKabar.dari(m['status']),
      sasaran: SasaranKabar.dariMap(m['sasaran']),
      formulir: f is Map ? FormulirKabar.dariMap(f) : null,
      sumber: teksDari(m['sumber'], Kontrak.sumberKabarAdmin),
      rujukan: teksAtauNull(m['rujukan']),
      jumlahJawaban: intDari(m['jumlahJawaban']),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
      terbitPada: waktuDari(m['terbitPada']),
    );
  }
}

/// Berkas jawaban yang sudah tersimpan. [path] hanya ada di dokumen jawaban (keluaran `hasil` tidak memuatnya).
class BerkasJawaban {
  const BerkasJawaban({this.nama = '', this.tipe = '', this.ukuran = 0, this.path});

  final String nama;
  final String tipe;
  final int ukuran;
  final String? path;

  factory BerkasJawaban.dariMap(Object? v) {
    final m = petaDari(v);
    return BerkasJawaban(nama: teksDari(m['nama']), tipe: teksDari(m['tipe']), ukuran: intDari(m['ukuran']), path: teksAtauNull(m['path']));
  }
}

/// Isian satu pertanyaan: tepat satu dari [teks], [pilihan], atau [berkas].
class IsianKabar {
  const IsianKabar.teks(String this.teks) : pilihan = null, berkas = null;
  const IsianKabar.pilihan(List<String> this.pilihan) : teks = null, berkas = null;
  const IsianKabar.berkas(BerkasJawaban this.berkas) : teks = null, pilihan = null;

  final String? teks;
  final List<String>? pilihan;
  final BerkasJawaban? berkas;

  /// Null bila bentuknya tidak dikenal.
  static IsianKabar? dari(Object? v) {
    final m = petaDari(v);
    final teks = m['teks'];
    if (teks is String) return IsianKabar.teks(teks);
    if (m['pilihan'] is List) return IsianKabar.pilihan(daftarTeks(m['pilihan']));
    if (m['berkas'] is Map) return IsianKabar.berkas(BerkasJawaban.dariMap(m['berkas']));
    return null;
  }
}

/// Peta isian `{qid: isian}`; isian berbentuk asing dilewati.
Map<String, IsianKabar> isianDari(Object? v) {
  final m = petaDari(v);
  return {
    for (final e in m.entries)
      e.key: ?IsianKabar.dari(e.value),
  };
}

/// Jawaban formulir satu orang (`program/{pid}/jawaban/{kabarId}_{uid}`).
class JawabanKabar {
  const JawabanKabar({required this.id, this.uid = '', this.kabarId = '', this.isian = const {}, this.dikirim, this.diperbarui});

  final String id;
  final String uid;
  final String kabarId;
  final Map<String, IsianKabar> isian;
  final DateTime? dikirim;
  final DateTime? diperbarui;

  factory JawabanKabar.dariDok(DocumentSnapshot<Json> d) => JawabanKabar.dariMap(d.id, d.data());

  factory JawabanKabar.dariMap(String id, Object? data) {
    final m = petaDari(data);
    return JawabanKabar(
      id: id,
      uid: teksDari(m['uid']),
      kabarId: teksDari(m['kabarId']),
      isian: isianDari(m['isian']),
      dikirim: waktuDari(m['dikirim']),
      diperbarui: waktuDari(m['diperbarui']),
    );
  }
}

/// Status baca kabar milik sendiri (`bacaanKabar/{uid}`).
class BacaanKabar {
  const BacaanKabar({this.terakhirDilihat, this.dikonfirmasi = const []});

  /// Null pada dokumen yang ada berarti tulisan lokal yang masih menunggu waktu server (baru saja ditandai dilihat).
  final DateTime? terakhirDilihat;

  /// Kunci kabar popup info yang sudah ditekan **Mengerti** (lihat [Kabar.kunciTerbit]).
  final List<String> dikonfirmasi;

  bool get tertunda => terakhirDilihat == null;

  /// Terbitan [k] ini sudah dikonfirmasi. Butir lama tanpa nomor terbitan berlaku untuk semua terbitan kabarnya.
  bool sudahDikonfirmasi(Kabar k) => dikonfirmasi.contains(k.kunciTerbit) || dikonfirmasi.contains(k.kunciBacaan);

  factory BacaanKabar.dariDok(DocumentSnapshot<Json> d) => BacaanKabar.dariMap(d.data());

  factory BacaanKabar.dariMap(Object? data) {
    final m = petaDari(data);
    return BacaanKabar(terakhirDilihat: waktuDari(m['terakhirDilihat']), dikonfirmasi: daftarTeks(m['dikonfirmasi']));
  }
}
