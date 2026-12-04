import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../model.dart' show Json;
import 'dasar.dart';
import 'kontrak.dart';

/// Pecah id `{pertemuanId}_{uid}` menjadi pertemuanId dan uid. Pertemuan id berbentuk `kelas_mapel_fase`, jadi
/// sisanya setelah tiga bagian pertama adalah uid (uid sendiri boleh memuat `_`). Null bila id tidak berbentuk begitu.
({String pertemuanId, String uid})? _belahId(String id) {
  final cocok = RegExp(r'^([A-Za-z0-9]{1,10}_[a-z0-9]{1,12}_[0-9]{1,2})_(.+)$').firstMatch(id);
  return cocok == null ? null : (pertemuanId: cocok.group(1)!, uid: cocok.group(2)!);
}

/// Catatan hadir satu peserta di satu pertemuan (`program/{pid}/absen/{pertemuanId}_{uid}`).
/// Tanpa nama: layar mengambil nama tampil dari [Skor].
class Absen {
  const Absen({
    required this.id,
    required this.uid,
    this.programId = '',
    required this.pertemuanId,
    this.mapel = '',
    this.fase = 0,
    this.kelasAsal = '',
    this.kelasPertemuan = '',
    this.lintasKelas = false,
    this.waktu,
    this.poinDasar = 0,
    this.poinBonus = 0,
    this.bonusOlehUid,
    this.bonusPada,
    this.manual = false,
    this.manualOlehUid,
    this.manualPada,
    this.uji = false,
  });

  final String id;
  final String uid;
  final String programId;
  final String pertemuanId;
  final String mapel;
  final int fase;

  /// Kelas peserta saat absen.
  final String kelasAsal;
  final String kelasPertemuan;
  final bool lintasKelas;

  /// Waktu absen (jam server); null bila hilang.
  final DateTime? waktu;

  /// Sudah memuat tambahan `lintasKelas` bila absen di kelas lain; tidak ditulis ulang saat poin berubah.
  final int poinDasar;
  final int poinBonus;
  final String? bonusOlehUid;
  final DateTime? bonusPada;

  /// Dicatat fasilitator atau admin, bukan lewat kode.
  final bool manual;
  final String? manualOlehUid;
  final DateTime? manualPada;

  /// Absen program uji.
  final bool uji;

  static String buatId(String pertemuanId, String uid) => '${pertemuanId}_$uid';

  factory Absen.dariDok(DocumentSnapshot<Json> d) => Absen.dariMap(d.id, d.data());

  factory Absen.dariMap(String id, Object? data) {
    final m = petaDari(data);
    final belah = _belahId(id);
    return Absen(
      id: id,
      uid: teksDari(m['uid'], belah?.uid ?? ''),
      programId: teksDari(m['programId']),
      pertemuanId: teksDari(m['pertemuanId'], belah?.pertemuanId ?? ''),
      mapel: teksDari(m['mapel']),
      fase: intDari(m['fase']),
      kelasAsal: teksDari(m['kelasAsal']),
      kelasPertemuan: teksDari(m['kelasPertemuan']),
      lintasKelas: boolDari(m['lintasKelas']),
      waktu: waktuDari(m['waktu']),
      poinDasar: intDari(m['poinDasar']),
      poinBonus: intDari(m['poinBonus']),
      bonusOlehUid: teksAtauNull(m['bonusOlehUid']),
      bonusPada: waktuDari(m['bonusPada']),
      manual: boolDari(m['manual']),
      manualOlehUid: teksAtauNull(m['manualOlehUid']),
      manualPada: waktuDari(m['manualPada']),
      uji: boolDari(m['uji']),
    );
  }

  /// Poin dari absen ini: dasar + bonus.
  int get poin => poinDasar + poinBonus;
}

/// Total poin satu peserta di satu program (`program/{pid}/skor/{uid}`; id dokumen = uid).
/// `poin = Σ(poinDasar + poinBonus) + abstrak + hadiah + koreksi`, disimpan tanpa klem. Skor lama tanpa kolom `hadiah`
/// dibaca 0.
class Skor {
  const Skor({
    required this.uid,
    this.nama = '',
    this.kelas,
    this.poin = 0,
    this.hadir = 0,
    this.lintas = 0,
    this.bonus = 0,
    this.abstrak = 0,
    this.hadiah = 0,
    this.koreksi = 0,
    this.uji = false,
    this.diperbarui,
  });

  final String uid;

  /// Nama tampil menurut `tampilNama` program.
  final String nama;
  final String? kelas;
  final int poin;

  /// Jumlah kejadian hadir (jumlah dokumen `absen`); memutus seri peringkat.
  final int hadir;

  /// Jumlah kejadian hadir di kelas lain.
  final int lintas;

  /// Jumlah poin.
  final int bonus;
  final int abstrak;

  /// Jumlah poin hadiah dari semua kampanye poin.
  final int hadiah;
  final int koreksi;
  final bool uji;
  final DateTime? diperbarui;

  factory Skor.dariDok(DocumentSnapshot<Json> d) => Skor.dariMap(d.id, d.data());

  factory Skor.dariMap(String id, Object? data) {
    final m = petaDari(data);
    return Skor(
      uid: id,
      nama: teksDari(m['nama']),
      kelas: teksAtauNull(m['kelas']),
      poin: intDari(m['poin']),
      hadir: intDari(m['hadir']),
      lintas: intDari(m['lintas']),
      bonus: intDari(m['bonus']),
      abstrak: intDari(m['abstrak']),
      hadiah: intDari(m['hadiah']),
      koreksi: intDari(m['koreksi']),
      uji: boolDari(m['uji']),
      diperbarui: waktuDari(m['diperbarui']),
    );
  }

  /// Poin untuk ditampilkan: tidak pernah negatif (`max(0, poin)`).
  int get poinTampil => math.max(0, poin);

  /// Σ poin dasar semua absen, diturunkan: `poin - bonus - abstrak - hadiah - koreksi`.
  int get poinDasarTotal => poin - bonus - abstrak - hadiah - koreksi;
}

/// Koreksi poin oleh admin (`program/{pid}/koreksi/{idKoreksi}`).
class Koreksi {
  const Koreksi({required this.id, required this.uid, this.delta = 0, this.alasan = '', this.olehUid, this.waktu});

  final String id;
  final String uid;

  /// Bilangan bulat tak nol, paling banyak ±`Kontrak.batasKoreksiDeltaMaks`.
  final int delta;
  final String alasan;
  final String? olehUid;
  final DateTime? waktu;

  factory Koreksi.dariDok(DocumentSnapshot<Json> d) => Koreksi.dariMap(d.id, d.data());

  factory Koreksi.dariMap(String id, Object? data) {
    final m = petaDari(data);
    return Koreksi(
      id: id,
      uid: teksDari(m['uid']),
      delta: intDari(m['delta']),
      alasan: teksDari(m['alasan']),
      olehUid: teksAtauNull(m['olehUid']),
      waktu: waktuDari(m['waktu']),
    );
  }
}

/// Tryout asal sebuah kampanye poin (bantuan isi dari peringkat tryout).
typedef SumberKampanye = ({String ujianId, String judulUjian});

/// Kampanye poin (`program/{pid}/kampanye/{idKampanye}`; hanya admin): satu hadiah bernama untuk beberapa peserta.
class Kampanye {
  const Kampanye({
    required this.id,
    this.judul = '',
    this.keterangan = '',
    this.dibatalkan = false,
    this.sumber,
    this.jumlahPenerima = 0,
    this.totalPoin = 0,
    this.dibuat,
    this.diperbarui,
  });

  final String id;
  final String judul;

  /// Catatan kerja panitia; tidak terlihat peserta.
  final String keterangan;

  /// Status `dibatalkan` (final). Status tidak dikenal dibaca aktif.
  final bool dibatalkan;
  final SumberKampanye? sumber;
  final int jumlahPenerima;
  final int totalPoin;
  final DateTime? dibuat;
  final DateTime? diperbarui;

  factory Kampanye.dariDok(DocumentSnapshot<Json> d) => Kampanye.dariMap(d.id, d.data());

  factory Kampanye.dariMap(String id, Object? data) {
    final m = petaDari(data);
    final s = m['sumber'];
    final sm = s is Map ? petaDari(s) : null;
    final ujianId = sm == null ? '' : teksDari(sm['ujianId']);
    return Kampanye(
      id: id,
      judul: teksDari(m['judul']),
      keterangan: teksDari(m['keterangan']),
      dibatalkan: m['status'] == Kontrak.statusKampanyeDibatalkan,
      sumber: ujianId.isEmpty ? null : (ujianId: ujianId, judulUjian: teksDari(sm!['judulUjian'])),
      jumlahPenerima: intDari(m['jumlahPenerima']),
      totalPoin: intDari(m['totalPoin']),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
    );
  }
}

/// Hadiah poin satu peserta dari satu kampanye (`program/{pid}/hadiah/{idKampanye}_{uid}`). [judul] salinan judul
/// kampanye, supaya peserta tidak perlu membaca kampanye (hanya admin).
class Hadiah {
  const Hadiah({required this.id, required this.uid, required this.kampanyeId, this.judul = '', this.catatan = '', this.poin = 0, this.olehUid, this.waktu, this.diperbarui});

  final String id;
  final String uid;
  final String kampanyeId;
  final String judul;

  /// Catatan singkat untuk peserta, mis. "Peringkat 1 Tryout Akbar". Boleh kosong.
  final String catatan;

  /// 1..`Kontrak.batasHadiahPoinMaks`.
  final int poin;
  final String? olehUid;

  /// Pertama kali diberikan.
  final DateTime? waktu;
  final DateTime? diperbarui;

  factory Hadiah.dariDok(DocumentSnapshot<Json> d) => Hadiah.dariMap(d.id, d.data());

  factory Hadiah.dariMap(String id, Object? data) {
    final m = petaDari(data);
    return Hadiah(
      id: id,
      uid: teksDari(m['uid']),
      kampanyeId: teksDari(m['kampanyeId']),
      judul: teksDari(m['judul']),
      catatan: teksDari(m['catatan']),
      poin: intDari(m['poin']),
      olehUid: teksAtauNull(m['olehUid']),
      waktu: waktuDari(m['waktu']),
      diperbarui: waktuDari(m['diperbarui']),
    );
  }
}

enum StatusAbstrak {
  diajukan(Kontrak.statusAbstrakDiajukan, 'Diajukan'),
  diterima(Kontrak.statusAbstrakDiterima, 'Diterima'),
  ditolak(Kontrak.statusAbstrakDitolak, 'Ditolak');

  const StatusAbstrak(this.nilai, this.label);

  final String nilai;
  final String label;

  /// Status tidak dikenal dibaca sebagai diajukan (belum final).
  static StatusAbstrak dari(Object? v) => values.firstWhere((s) => s.nilai == v, orElse: () => diajukan);
}

/// Abstrak (ringkasan pertemuan) peserta yang tidak hadir (`program/{pid}/abstrak/{pertemuanId}_{uid}`).
/// Tanpa nama: layar mengambil nama tampil dari [Skor].
class Abstrak {
  const Abstrak({
    required this.id,
    required this.uid,
    required this.pertemuanId,
    this.teks = '',
    this.tautan = '',
    this.status = StatusAbstrak.diajukan,
    this.catatan = '',
    this.poin = 0,
    this.dibuat,
    this.ditinjauOlehUid,
    this.ditinjauPada,
  });

  final String id;
  final String uid;
  final String pertemuanId;
  final String teks;

  /// Kosong atau tautan https.
  final String tautan;
  final StatusAbstrak status;

  /// Catatan peninjau.
  final String catatan;
  final int poin;
  final DateTime? dibuat;
  final String? ditinjauOlehUid;
  final DateTime? ditinjauPada;

  static String buatId(String pertemuanId, String uid) => '${pertemuanId}_$uid';

  factory Abstrak.dariDok(DocumentSnapshot<Json> d) => Abstrak.dariMap(d.id, d.data());

  factory Abstrak.dariMap(String id, Object? data) {
    final m = petaDari(data);
    final belah = _belahId(id);
    return Abstrak(
      id: id,
      uid: teksDari(m['uid'], belah?.uid ?? ''),
      pertemuanId: teksDari(m['pertemuanId'], belah?.pertemuanId ?? ''),
      teks: teksDari(m['teks']),
      tautan: teksDari(m['tautan']),
      status: StatusAbstrak.dari(m['status']),
      catatan: teksDari(m['catatan']),
      poin: intDari(m['poin']),
      dibuat: waktuDari(m['dibuat']),
      ditinjauOlehUid: teksAtauNull(m['ditinjauOlehUid']),
      ditinjauPada: waktuDari(m['ditinjauPada']),
    );
  }

  /// Peserta boleh mengubah abstrak selama belum diterima.
  bool get bisaDiubahPeserta => status != StatusAbstrak.diterima;
}

/// Satu jendela kode: token QR dan kode 6 digit untuk periode tertentu.
class JendelaKode {
  const JendelaKode({required this.mulaiMs, required this.berlakuSampaiMs, required this.token, required this.kode});

  final int mulaiMs;

  /// Kode berlaku antara P dan 2P detik setelah terbit.
  final int berlakuSampaiMs;

  /// 16 karakter, untuk tautan QR.
  final String token;

  /// 6 digit dengan nol di depan, untuk ketik manual.
  final String kode;

  factory JendelaKode.dariMap(Object? v) {
    final m = petaDari(v);
    return JendelaKode(
      mulaiMs: intDari(m['mulaiMs']),
      berlakuSampaiMs: intDari(m['berlakuSampaiMs']),
      token: teksDari(m['token']),
      kode: teksDari(m['kode']),
    );
  }

  Json keMap() => {'mulaiMs': mulaiMs, 'berlakuSampaiMs': berlakuSampaiMs, 'token': token, 'kode': kode};
}

/// Keluaran `kodeAbsen`: jendela sekarang dan lima berikutnya, memakai `periodeDetik` snapshot saat absen dibuka.
class KodeAbsen {
  const KodeAbsen({required this.sekarangMs, required this.periodeDetik, required this.bukaKe, required this.absenSampaiMs, this.daftar = const []});

  /// Jam server saat jawaban dibuat; klien menghitung selisih jamnya sendiri.
  final int sekarangMs;
  final int periodeDetik;

  /// Bandingkan dengan `Pertemuan.bukaKe`; bila beda, muat ulang karena rahasia sudah diputar.
  final int bukaKe;
  final int absenSampaiMs;
  final List<JendelaKode> daftar;

  factory KodeAbsen.dariMap(Object? v) {
    final m = petaDari(v);
    return KodeAbsen(
      sekarangMs: intDari(m['sekarangMs']),
      periodeDetik: intDari(m['periodeDetik'], Kontrak.poinBawaanKodeDetik),
      bukaKe: intDari(m['bukaKe']),
      absenSampaiMs: intDari(m['absenSampaiMs']),
      daftar: daftarDari(m['daftar'], JendelaKode.dariMap),
    );
  }

  /// Berhenti menampilkan QR bila [ms] sudah mencapai `absenSampaiMs`.
  bool habis(int ms) => ms >= absenSampaiMs;

  /// Jendela yang paling baru dimulai dan masih berlaku pada [ms], atau null bila daftar sudah terlewati.
  JendelaKode? pada(int ms) {
    JendelaKode? terbaik;
    for (final j in daftar) {
      if (j.mulaiMs <= ms && ms < j.berlakuSampaiMs && (terbaik == null || j.mulaiMs > terbaik.mulaiMs)) terbaik = j;
    }
    return terbaik;
  }
}

enum StatusAbsen {
  berhasil(Kontrak.statusAbsenBerhasil),
  sudahAbsen(Kontrak.statusAbsenSudahAbsen);

  const StatusAbsen(this.nilai);

  final String nilai;

  /// Null bila bukan nilai yang dikenal.
  static StatusAbsen? dari(Object? v) {
    for (final s in values) {
      if (s.nilai == v) return s;
    }
    return null;
  }
}

/// Keluaran callable `absen` dan `kelolaPresensi.manual`.
///
/// Absen seminar (tanpa `pertemuanId`) hanya mengembalikan `{status, waktuMs, sekarangMs}`: [seminar] bernilai true,
/// [poin] 0, [lintas] false, [totalPoin] dan [peringkat] null. Layar seminar tidak boleh menampilkan poin atau peringkat.
class HasilAbsen {
  const HasilAbsen({
    required this.status,
    this.poin = 0,
    this.lintas = false,
    this.totalPoin,
    this.peringkat,
    this.waktuMs,
    this.sekarangMs,
    this.seminar = false,
  });

  final StatusAbsen status;

  /// Poin dari absen ini.
  final int poin;
  final bool lintas;

  /// Tidak ada pada keluaran `manual`.
  final int? totalPoin;
  final int? peringkat;
  final int? waktuMs;
  final int? sekarangMs;

  /// Keluaran absen seminar: tanpa `poin` (keluaran bimbel `absen` dan `manual` selalu memuat `poin`).
  final bool seminar;

  /// Keluaran tanpa `status` yang dikenal dibaca sebagai `sudahAbsen`: tidak menjanjikan poin baru.
  factory HasilAbsen.dariMap(Object? v) {
    final m = petaDari(v);
    return HasilAbsen(
      seminar: !m.containsKey('poin'),
      status: StatusAbsen.dari(m['status']) ?? StatusAbsen.sudahAbsen,
      poin: intDari(m['poin']),
      lintas: boolDari(m['lintas']),
      totalPoin: intAtauNull(m['totalPoin']),
      peringkat: intAtauNull(m['peringkat']),
      waktuMs: intAtauNull(m['waktuMs']),
      sekarangMs: intAtauNull(m['sekarangMs']),
    );
  }

  bool get sudahAbsen => status == StatusAbsen.sudahAbsen;
  DateTime? get waktu => waktuMs == null ? null : DateTime.fromMillisecondsSinceEpoch(waktuMs!);
}

/// Alasan galat `absen` dari `details.alasan` pada `HttpsError`.
enum AlasanAbsen {
  programTidakAktif(Kontrak.alasanAbsenProgramTidakAktif, 'Program ini sudah tidak aktif.'),
  bukanAnggota(Kontrak.alasanAbsenBukanAnggota, 'Hanya peserta program ini yang bisa absen.'),
  bukanPeserta(Kontrak.alasanAbsenBukanPeserta, 'Hanya peserta program ini yang bisa absen.'),
  belumDapatKelas(Kontrak.alasanAbsenBelumDapatKelas, 'Kelasmu belum ditentukan panitia.'),
  absenTutup(Kontrak.alasanAbsenAbsenTutup, 'Absensi belum dibuka atau sudah ditutup.'),
  terlaluBanyak(Kontrak.alasanAbsenTerlaluBanyak, 'Terlalu banyak percobaan. Minta fasilitator membuka ulang absensi.'),
  terkunci(Kontrak.alasanAbsenTerkunci, 'Terlalu banyak percobaan. Coba lagi beberapa menit lagi.'),
  kodeTidakValid(Kontrak.alasanAbsenKodeTidakValid, 'Kode tidak valid atau sudah kedaluwarsa.'),

  /// Abstrak peserta untuk pertemuan ini sudah diterima (A-108: satu pertemuan, satu jenis poin). Tidak bisa dicoba lagi.
  abstrakDiterima(Kontrak.alasanAbsenAbstrakDiterima, 'Abstrakmu untuk pertemuan ini sudah diterima, jadi kamu tidak perlu absen.'),

  /// Absen seminar: belum ada pendaftaran di seminar ini (pendaftaran ditolak memakai [bukanAnggota]).
  belumDaftar(Kontrak.alasanAbsenBelumDaftar, 'Kamu belum terdaftar di seminar ini.'),

  /// Absen seminar: pendaftaran masih menunggu keputusan panitia.
  belumDiterima(Kontrak.alasanAbsenBelumDiterima, 'Pendaftaranmu belum diterima panitia. Minta bantuan panitia di lokasi.');

  const AlasanAbsen(this.nilai, this.pesan);

  final String nilai;

  /// Pesan bawaan bila galat server tidak membawa pesan sendiri.
  final String pesan;

  /// Dari `details` galat: peta `{alasan: ...}` atau teks alasan langsung. Null bila tidak dikenal.
  static AlasanAbsen? dari(Object? details) {
    final nilai = details is Map ? details['alasan'] : details;
    for (final a in values) {
      if (a.nilai == nilai) return a;
    }
    return null;
  }

  /// Peserta dikunci sementara karena terlalu banyak tebakan; pesan server memuat lama tunggunya ("... dalam {n} menit.")
  /// dan `details.sisaDetik`. `terlaluBanyak` menetap sampai fasilitator membuka ulang absensi atau admin mereset.
  bool get perluTunggu => this == terkunci;
}

/// Cara hadir seminar (`pendaftar.hadir.cara`).
enum CaraHadir {
  qr(Kontrak.caraHadirQr, 'QR'),
  kode(Kontrak.caraHadirKode, 'Kode'),
  manual(Kontrak.caraHadirManual, 'Dicatat admin');

  const CaraHadir(this.nilai, this.label);

  final String nilai;
  final String label;

  /// Null bila bukan nilai yang dikenal.
  static CaraHadir? dari(Object? v) {
    for (final c in values) {
      if (c.nilai == v) return c;
    }
    return null;
  }
}

/// Kehadiran seminar di `program/{pid}/pendaftar/{uid}.hadir` (hanya ditulis server). [olehUid] terisi tepat bila
/// [cara] [CaraHadir.manual] (uid admin yang mencatat).
class HadirSeminar {
  const HadirSeminar({required this.waktu, required this.cara, this.olehUid});

  final DateTime waktu;
  final CaraHadir cara;
  final String? olehUid;

  /// Null bila tidak ada (`null` atau kolom hilang = belum hadir) atau berbentuk salah (waktu atau cara tidak terbaca).
  static HadirSeminar? dariMap(Object? v) {
    if (v is! Map) return null;
    final m = petaDari(v);
    final waktu = waktuDari(m['waktu']);
    final cara = CaraHadir.dari(m['cara']);
    if (waktu == null || cara == null) return null;
    return HadirSeminar(waktu: waktu, cara: cara, olehUid: teksAtauNull(m['olehUid']));
  }
}
