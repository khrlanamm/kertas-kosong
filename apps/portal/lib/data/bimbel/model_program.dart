import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;

import '../../util/bimbel/tautan.dart' show tautanSosmedValid;
import '../../util/waktu.dart';
import '../model.dart' show JenisProgram, Json;
import 'dasar.dart';
import 'kontrak.dart';
import 'model_sertifikat.dart' show PengaturanSertifikat;

/// Peran di dalam satu program bimbel (kontrak bagian 1). Bukan `Peran` akun (siswa atau admin).
enum PeranProgram {
  peserta(Kontrak.peranPeserta, 'Peserta'),
  tentor(Kontrak.peranTentor, 'Tentor'),
  fasilitator(Kontrak.peranFasilitator, 'Fasilitator');

  const PeranProgram(this.nilai, this.label);

  /// Teks yang disimpan di Firestore dan dikirim ke fungsi.
  final String nilai;
  final String label;

  /// Tentor dan fasilitator disebut staf.
  bool get staf => this != peserta;

  /// Peran kosong atau tidak dikenal dibaca sebagai peserta (kontrak bagian 4.2).
  static PeranProgram dari(Object? v) => values.firstWhere((p) => p.nilai == v, orElse: () => peserta);

  /// Null bila [v] bukan salah satu nilai peran.
  static PeranProgram? dariTepat(Object? v) {
    for (final p in values) {
      if (p.nilai == v) return p;
    }
    return null;
  }
}

enum StatusProgram {
  draf(Kontrak.statusProgramDraf, 'Draf'),
  terbit(Kontrak.statusProgramTerbit, 'Terbit'),
  selesai(Kontrak.statusProgramSelesai, 'Selesai'),
  dihapus(Kontrak.statusProgramDihapus, 'Sedang dihapus');

  const StatusProgram(this.nilai, this.label);

  final String nilai;
  final String label;

  /// Status hilang atau tidak dikenal dibaca sebagai draf (tidak tampil ke peserta).
  static StatusProgram dari(Object? v) => values.firstWhere((s) => s.nilai == v, orElse: () => draf);
}

enum TampilNama {
  singkat(Kontrak.tampilNamaSingkat, 'Singkat (Siti A.)'),
  lengkap(Kontrak.tampilNamaLengkap, 'Lengkap');

  const TampilNama(this.nilai, this.label);

  final String nilai;
  final String label;

  static TampilNama dari(Object? v) => values.firstWhere((t) => t.nilai == v, orElse: () => singkat);
}

/// Akun media sosial komunitas yang bisa diwajibkan dibuktikan saat mendaftar (kontrak 4.1 `sosmed`, A-124).
enum PlatformSosmed {
  instagram(Kontrak.platformSosmedInstagram, 'Instagram', Kontrak.akunSosmedBawaanInstagram),
  youtube(Kontrak.platformSosmedYoutube, 'YouTube', Kontrak.akunSosmedBawaanYoutube);

  const PlatformSosmed(this.nilai, this.label, this.tautanBawaan);

  /// Teks yang disimpan di Firestore dan dikirim ke fungsi.
  final String nilai;
  final String label;

  /// Akun komunitas bawaan (`AKUN_SOSMED_BAWAAN` di server).
  final String tautanBawaan;

  /// Null bila [v] bukan salah satu nilai platform.
  static PlatformSosmed? dariTepat(Object? v) {
    for (final p in values) {
      if (p.nilai == v) return p;
    }
    return null;
  }
}

/// Jenis berkas pendaftar yang bisa diambil lewat `ambilFoto` (A-126): foto formal atau bukti satu platform.
enum JenisFoto {
  formal(Kontrak.jenisFotoFormal, 'Foto formal'),
  instagram(Kontrak.jenisFotoInstagram, 'Instagram'),
  youtube(Kontrak.jenisFotoYoutube, 'YouTube');

  const JenisFoto(this.nilai, this.label);

  final String nilai;
  final String label;

  /// Bukti media sosial untuk [platform].
  static JenisFoto bukti(PlatformSosmed platform) => switch (platform) {
    PlatformSosmed.instagram => JenisFoto.instagram,
    PlatformSosmed.youtube => JenisFoto.youtube,
  };

  /// Null bila [v] bukan salah satu nilai jenis.
  static JenisFoto? dariTepat(Object? v) {
    for (final j in values) {
      if (j.nilai == v) return j;
    }
    return null;
  }
}

/// `program.sosmed` (A-124): tautan akun komunitas dan platform yang wajib dibuktikan dengan tangkapan layar per peran.
/// Program tanpa kunci ini tidak mewajibkan apa pun (lihat [ProgramBimbel.sosmed]).
class PengaturanSosmed {
  const PengaturanSosmed({this.akun = const {}, this.wajib = const {}});

  /// Tautan akun per platform. Platform yang tidak ada memakai [PlatformSosmed.tautanBawaan].
  final Map<PlatformSosmed, String> akun;

  /// Platform wajib per peran, urut seperti [PlatformSosmed.values]. Peran yang tidak ada tidak mewajibkan apa pun.
  final Map<PeranProgram, List<PlatformSosmed>> wajib;

  /// Tanpa syarat: tautan bawaan, tidak ada peran yang wajib.
  static const PengaturanSosmed kosong = PengaturanSosmed();

  /// Pengaturan program baru, sama dengan `sosmedBawaan` di server: bimbel mewajibkan kedua bukti untuk semua peran,
  /// seminar hanya untuk peserta.
  factory PengaturanSosmed.bawaan(JenisProgram jenis) => PengaturanSosmed(
    wajib: {
      for (final r in PeranProgram.values)
        if (jenis == JenisProgram.bimbel || r == PeranProgram.peserta) r: PlatformSosmed.values,
    },
  );

  /// Membaca secara lunak seperti `sosmedWajib` di server: daftar yang bukan larik dianggap kosong, platform yang tidak
  /// dikenal diabaikan.
  factory PengaturanSosmed.dariMap(Object? v) {
    final m = petaDari(v);
    final akun = petaDari(m['akun']);
    final wajib = petaDari(m['wajib']);
    return PengaturanSosmed(
      akun: {
        for (final p in PlatformSosmed.values)
          if (akun[p.nilai] is String && (akun[p.nilai] as String).isNotEmpty) p: akun[p.nilai] as String,
      },
      wajib: {
        for (final r in PeranProgram.values)
          if (wajib[r.nilai] is List) r: [for (final p in PlatformSosmed.values) if ((wajib[r.nilai] as List).contains(p.nilai)) p],
      },
    );
  }

  /// Tautan [platform] yang aman dibuka: tautan program bila sah, selain itu akun bawaan.
  String tautan(PlatformSosmed platform) {
    final t = akun[platform];
    return t != null && tautanSosmedValid(platform.nilai, t) ? t : platform.tautanBawaan;
  }

  /// Platform yang wajib dibuktikan [peran], urut seperti [PlatformSosmed.values].
  List<PlatformSosmed> wajibUntuk(PeranProgram peran) => wajib[peran] ?? const [];

  /// Bentuk `sosmed` untuk `kelolaProgram.simpan`: kedua tautan dan ketiga peran selalu ada.
  Json keMap() => {
    'akun': {for (final p in PlatformSosmed.values) p.nilai: akun[p] ?? p.tautanBawaan},
    'wajib': {
      for (final r in PeranProgram.values) r.nilai: [for (final p in wajibUntuk(r)) p.nilai],
    },
  };
}

class Mapel {
  const Mapel({required this.id, required this.nama, this.singkatan = ''});

  final String id;
  final String nama;
  final String singkatan;

  /// Tujuh mapel UTBK bawaan dari kontrak.
  static List<Mapel> get bawaan => [for (final m in Kontrak.mapelBawaan) Mapel(id: m.id, nama: m.nama, singkatan: m.singkatan)];

  factory Mapel.dariMap(Object? v) {
    final m = petaDari(v);
    return Mapel(id: teksDari(m['id']), nama: teksDari(m['nama']), singkatan: teksDari(m['singkatan']));
  }

  Json keMap() => {'id': id, 'nama': nama, 'singkatan': singkatan};

  /// Singkatan bila ada, selain itu nama.
  String get tampil => singkatan.isEmpty ? nama : singkatan;
}

/// Satu fase: rentang tanggal WIB tempat sesi ke-n semua mapel dijadwalkan. Tanggal disimpan sebagai teks `YYYY-MM-DD`.
class Fase {
  const Fase({required this.no, this.nama = '', this.mulai = '', this.selesai = ''});

  final int no;
  final String nama;

  /// `YYYY-MM-DD` WIB, tanggal pertama fase (hari penuh, 00:00 WIB).
  final String mulai;

  /// `YYYY-MM-DD` WIB, tanggal terakhir fase (hari penuh).
  final String selesai;

  factory Fase.dariMap(Object? v) {
    final m = petaDari(v);
    return Fase(no: intDari(m['no']), nama: teksDari(m['nama']), mulai: teksDari(m['mulai']), selesai: teksDari(m['selesai']));
  }

  Json keMap() => {'no': no, 'nama': nama, 'mulai': mulai, 'selesai': selesai};

  /// "Fase 2: Pendalaman". Nama kosong atau nama bawaan ("Fase 2", dari tombol Tambah fase) cukup "Fase 2", bukan "Fase 2: Fase 2".
  static String label(int no, String nama) {
    final n = nama.trim();
    return n.isEmpty || n.toLowerCase() == 'fase $no' ? 'Fase $no' : 'Fase $no: $n';
  }

  /// Tanggal kalender sah dari teks `YYYY-MM-DD` (UTC tengah malam, hanya dipakai sebagai wadah tahun-bulan-hari), atau null.
  static DateTime? tanggal(String teks) {
    if (!RegExp(Kontrak.polaTanggalWib).hasMatch(teks)) return null;
    final t = DateTime.utc(int.parse(teks.substring(0, 4)), int.parse(teks.substring(5, 7)), int.parse(teks.substring(8, 10)));
    final ulang = '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
    return ulang == teks ? t : null;
  }

  static const _tengahMalam = TimeOfDay(hour: 0, minute: 0);
  static const _akhirMenit = TimeOfDay(hour: 23, minute: 59);

  /// Awal fase: 00:00 WIB pada tanggal [mulai]; null bila tanggal tidak sah.
  DateTime? get awal {
    final t = tanggal(mulai);
    return t == null ? null : dariWib(t, _tengahMalam);
  }

  /// 23:59:00.000 WIB pada tanggal [selesai] (`akhirFaseMs`); hanya dipakai untuk batas `berakhir` dan penutupan program.
  DateTime? get akhir {
    final t = tanggal(selesai);
    return t == null ? null : dariWib(t, _akhirMenit);
  }

  /// Batas luar pertemuan: 00:00 WIB hari setelah [selesai] (eksklusif untuk waktu sekarang, inklusif untuk akhir pertemuan).
  DateTime? get batasPertemuan {
    final t = tanggal(selesai);
    return t == null ? null : dariWib(DateTime.utc(t.year, t.month, t.day + 1), _tengahMalam);
  }

  /// Kedua tanggal sah dan `mulai <= selesai`.
  bool get rentangSah {
    final a = tanggal(mulai);
    final b = tanggal(selesai);
    return a != null && b != null && !b.isBefore(a);
  }

  /// Jumlah hari penuh dalam fase, 0 bila rentang tidak sah.
  int get jumlahHari => rentangSah ? tanggal(selesai)!.difference(tanggal(mulai)!).inDays + 1 : 0;

  /// Apakah [t] jatuh di hari fase ini (WIB): dari [awal] sampai sebelum [batasPertemuan].
  bool mencakup(DateTime t) {
    final a = awal;
    final b = batasPertemuan;
    return a != null && b != null && !t.isBefore(a) && t.isBefore(b);
  }

  /// Pertemuan sah bila `mulai >= awal` dan `selesai <= batasPertemuan` (kontrak bagian 3, "durasi pertemuan").
  bool pertemuanDalam(DateTime mulaiPertemuan, DateTime selesaiPertemuan) {
    final a = awal;
    final b = batasPertemuan;
    return a != null && b != null && !mulaiPertemuan.isBefore(a) && !selesaiPertemuan.isAfter(b);
  }
}

/// Pengaturan poin program (kontrak bagian 3). Nilai hilang atau bukan angka memakai bawaan kontrak.
class PengaturanPoin {
  const PengaturanPoin({
    this.hadir = Kontrak.poinBawaanHadir,
    this.lintasKelas = Kontrak.poinBawaanLintasKelas,
    this.bonusMaks = Kontrak.poinBawaanBonusMaks,
    this.kodeDetik = Kontrak.poinBawaanKodeDetik,
    this.absenMenit = Kontrak.poinBawaanAbsenMenit,
    this.abstrak = Kontrak.poinBawaanAbstrak,
    this.abstrakHari = Kontrak.poinBawaanAbstrakHari,
  });

  final int hadir;

  /// Tambahan poin untuk absen di kelas lain.
  final int lintasKelas;
  final int bonusMaks;

  /// Periode kode QR (detik).
  final int kodeDetik;

  /// Lama absen terbuka sejak dibuka (menit).
  final int absenMenit;
  final int abstrak;
  final int abstrakHari;

  factory PengaturanPoin.dariMap(Object? v) {
    final m = petaDari(v);
    return PengaturanPoin(
      hadir: intDari(m['hadir'], Kontrak.poinBawaanHadir),
      lintasKelas: intDari(m['lintasKelas'], Kontrak.poinBawaanLintasKelas),
      bonusMaks: intDari(m['bonusMaks'], Kontrak.poinBawaanBonusMaks),
      kodeDetik: intDari(m['kodeDetik'], Kontrak.poinBawaanKodeDetik),
      absenMenit: intDari(m['absenMenit'], Kontrak.poinBawaanAbsenMenit),
      abstrak: intDari(m['abstrak'], Kontrak.poinBawaanAbstrak),
      abstrakHari: intDari(m['abstrakHari'], Kontrak.poinBawaanAbstrakHari),
    );
  }

  Json keMap() => {
    'hadir': hadir,
    'lintasKelas': lintasKelas,
    'bonusMaks': bonusMaks,
    'kodeDetik': kodeDetik,
    'absenMenit': absenMenit,
    'abstrak': abstrak,
    'abstrakHari': abstrakHari,
  };

  PengaturanPoin salin({int? hadir, int? lintasKelas, int? bonusMaks, int? kodeDetik, int? absenMenit, int? abstrak, int? abstrakHari}) => PengaturanPoin(
    hadir: hadir ?? this.hadir,
    lintasKelas: lintasKelas ?? this.lintasKelas,
    bonusMaks: bonusMaks ?? this.bonusMaks,
    kodeDetik: kodeDetik ?? this.kodeDetik,
    absenMenit: absenMenit ?? this.absenMenit,
    abstrak: abstrak ?? this.abstrak,
    abstrakHari: abstrakHari ?? this.abstrakHari,
  );
}

/// Pertanyaan tambahan di formulir pendaftaran; jawabannya masuk ke `data.tambahan{id: teks}`.
class Pertanyaan {
  const Pertanyaan({required this.id, this.label = '', this.wajib = false, this.maks = Kontrak.batasPertanyaanJawabanBawaan});

  final String id;
  final String label;
  final bool wajib;

  /// Panjang jawaban maksimum (20..1000, bawaan 300).
  final int maks;

  factory Pertanyaan.dariMap(Object? v) {
    final m = petaDari(v);
    return Pertanyaan(
      id: teksDari(m['id']),
      label: teksDari(m['label']),
      wajib: boolDari(m['wajib']),
      maks: intDari(m['maks'], Kontrak.batasPertanyaanJawabanBawaan),
    );
  }

  Json keMap() => {'id': id, 'label': label, 'wajib': wajib, 'maks': maks};
}

/// Keadaan pendaftaran satu peran pada suatu waktu.
enum StatusPendaftaran { belumDiatur, belumBuka, dibuka, ditutup }

/// Aturan pendaftaran satu peran. Peserta dibaca dari kolom tingkat atas program, staf dari `pendaftaran.{peran}`.
class AturanPeran {
  const AturanPeran({this.buka, this.tutup, this.kuota = 0, this.seleksiManual = true, this.info = '', this.pertanyaan = const []});

  /// Periode pendaftaran; null bila belum diatur.
  final DateTime? buka;
  final DateTime? tutup;

  /// 1..300 untuk bimbel; 0 berarti belum diatur (draf) atau tanpa batas (seminar lama).
  final int kuota;

  /// Staf selalu manual; peserta mengikuti `seleksi`.
  final bool seleksiManual;
  final String info;
  final List<Pertanyaan> pertanyaan;

  factory AturanPeran.dariMap(Object? v, {bool seleksiManual = true}) {
    final m = petaDari(v);
    return AturanPeran(
      buka: waktuDari(m['buka']),
      tutup: waktuDari(m['tutup']),
      kuota: intDari(m['kuota']),
      seleksiManual: seleksiManual,
      info: teksDari(m['info']),
      pertanyaan: daftarDari(m['pertanyaan'], Pertanyaan.dariMap),
    );
  }

  /// `buka` dan `tutup` keduanya terisi.
  bool get periodeDiatur => buka != null && tutup != null;

  StatusPendaftaran status(DateTime sekarang) {
    final b = buka;
    final t = tutup;
    if (b == null || t == null) return StatusPendaftaran.belumDiatur;
    if (sekarang.isBefore(b)) return StatusPendaftaran.belumBuka;
    if (sekarang.isBefore(t)) return StatusPendaftaran.dibuka;
    return StatusPendaftaran.ditutup;
  }

  bool sedangDibuka(DateTime sekarang) => status(sekarang) == StatusPendaftaran.dibuka;

  /// [terisi] = jumlah pendaftar `menunggu` + `diterima` peran ini.
  bool penuh(int terisi) => kuota > 0 && terisi >= kuota;

  /// Bentuk `pendaftaran.{peran}` untuk staf (waktu milidetik).
  Json keMapStaf() => {
    'buka': keMs(buka),
    'tutup': keMs(tutup),
    // Kuota 0 berarti belum diatur: server (skema) hanya menerima 1..300 atau null untuk staf.
    'kuota': kuota > 0 ? kuota : null,
    'info': info,
    'pertanyaan': [for (final p in pertanyaan) p.keMap()],
  };

  /// Bentuk `pendaftaran.peserta`; buka, tutup, kuota, dan seleksi peserta ada di tingkat atas program.
  Json keMapPeserta() => {'info': info, 'pertanyaan': [for (final p in pertanyaan) p.keMap()]};
}

/// Penghitung pendaftar `menunggu` + `diterima` per peran. Hanya ditulis server.
class Penghitung {
  const Penghitung({this.peserta = 0, this.tentor = 0, this.fasilitator = 0});

  final int peserta;
  final int tentor;
  final int fasilitator;

  int untuk(PeranProgram peran) => switch (peran) {
    PeranProgram.peserta => peserta,
    PeranProgram.tentor => tentor,
    PeranProgram.fasilitator => fasilitator,
  };

  /// Semua nol: syarat `terbit` kembali ke `draf`.
  bool get kosong => peserta == 0 && tentor == 0 && fasilitator == 0;
}

/// Dokumen `program/{pid}` untuk program bimbel (dan membaca seminar lama dengan kolom yang sama).
/// Berdampingan dengan `Program` di data/model.dart, yang tetap dipakai halaman seminar.
class ProgramBimbel {
  const ProgramBimbel({
    required this.id,
    this.jenis = JenisProgram.bimbel,
    this.judul = '',
    this.deskripsi = '',
    this.status = StatusProgram.draf,
    this.uji = false,
    this.kelas = const [],
    this.mapel = const [],
    this.fase = const [],
    this.berakhir,
    this.aturanPerPeran = const {},
    this.poin = const PengaturanPoin(),
    this.tampilNama = TampilNama.singkat,
    this.konsultasi = false,
    this.sosmed,
    this.sertifikat,
    this.panduanPerPeran = const {},
    this.penghitung = const Penghitung(),
    this.waktuAcara = '',
    this.tempat = '',
    this.pertemuanDibuat = false,
    this.rekamanDiturunkan,
    this.dataDihapus,
    this.absenDibuka = false,
    this.absenSampai,
    this.bukaKe = 0,
    this.dibuatOleh,
    this.dibuat,
    this.diperbarui,
    this.diperbaruiOleh,
  });

  final String id;
  final JenisProgram jenis;
  final String judul;

  /// Markdown.
  final String deskripsi;
  final StatusProgram status;

  /// Program uji coba; hanya bisa ditetapkan saat dibuat.
  final bool uji;
  final List<String> kelas;
  final List<Mapel> mapel;
  final List<Fase> fase;

  /// Batas program berakhir; null bila belum diatur.
  final DateTime? berakhir;
  final Map<PeranProgram, AturanPeran> aturanPerPeran;
  final PengaturanPoin poin;
  final TampilNama tampilNama;

  /// Konsultasi Jurusan dibuka untuk anggota diterima (hanya bimbel).
  final bool konsultasi;

  /// Syarat media sosial (A-124); null bila program tidak memuat kunci `sosmed` (tidak ada yang wajib).
  final PengaturanSosmed? sosmed;

  /// Pengaturan sertifikat (A-150); null bila program belum mengaturnya (sertifikat belum bisa dibuka).
  final PengaturanSertifikat? sertifikat;
  final Map<PeranProgram, String> panduanPerPeran;
  final Penghitung penghitung;

  /// Hanya seminar.
  final String waktuAcara;
  final String tempat;
  final bool pertemuanDibuat;
  final DateTime? rekamanDiturunkan;
  final DateTime? dataDihapus;

  /// Cermin absen seminar (hanya seminar, hanya ditulis server lewat `kelolaPresensi.bukaSeminar`/`tutupSeminar`).
  /// Hanya untuk tampilan; tidak pernah dikirim [keMap]. Lihat [absenSeminarTerbukaPada].
  final bool absenDibuka;
  final DateTime? absenSampai;

  /// Berapa kali absen seminar dibuka (0 = belum pernah).
  final int bukaKe;
  final String? dibuatOleh;
  final DateTime? dibuat;

  /// Dipakai sebagai token konkurensi `simpan` (lihat [tokenKonkurensi]).
  final DateTime? diperbarui;
  final String? diperbaruiOleh;

  factory ProgramBimbel.dariDok(DocumentSnapshot<Json> d) => ProgramBimbel.dariMap(d.id, d.data());

  /// Membaca dokumen secara lunak; tidak pernah melempar. Tanggal yang hilang tetap null.
  factory ProgramBimbel.dariMap(String id, Object? data) {
    final m = petaDari(data);
    final pendaftaran = petaDari(m['pendaftaran']);
    final panduan = petaDari(m['panduan']);
    final pesertaMap = {
      'buka': m['buka'],
      'tutup': m['tutup'],
      'kuota': m['kuota'],
      'info': petaDari(pendaftaran['peserta'])['info'],
      'pertanyaan': petaDari(pendaftaran['peserta'])['pertanyaan'],
    };
    return ProgramBimbel(
      id: id,
      jenis: JenisProgram.dari(m['jenis']),
      judul: teksDari(m['judul']),
      deskripsi: teksDari(m['deskripsi']),
      status: StatusProgram.dari(m['status']),
      uji: boolDari(m['uji']),
      kelas: daftarTeks(m['kelas']),
      mapel: daftarDari(m['mapel'], Mapel.dariMap),
      fase: daftarDari(m['fase'], Fase.dariMap),
      berakhir: waktuDari(m['berakhir']),
      aturanPerPeran: {
        // Peserta otomatis hanya bila tertulis 'otomatis'; hilang atau aneh dibaca manual (tidak menjanjikan diterima langsung).
        PeranProgram.peserta: AturanPeran.dariMap(pesertaMap, seleksiManual: m['seleksi'] != Kontrak.seleksiOtomatis),
        PeranProgram.tentor: AturanPeran.dariMap(pendaftaran['tentor']),
        PeranProgram.fasilitator: AturanPeran.dariMap(pendaftaran['fasilitator']),
      },
      poin: PengaturanPoin.dariMap(m['poin']),
      tampilNama: TampilNama.dari(m['tampilNama']),
      konsultasi: boolDari(m['konsultasi']),
      sosmed: m['sosmed'] is Map ? PengaturanSosmed.dariMap(m['sosmed']) : null,
      sertifikat: m['sertifikat'] is Map ? PengaturanSertifikat.dariMap(m['sertifikat']) : null,
      panduanPerPeran: {for (final p in PeranProgram.values) p: teksDari(panduan[p.nilai])},
      penghitung: Penghitung(
        peserta: intDari(m['jumlahPendaftar']),
        tentor: intDari(m['jumlahTentor']),
        fasilitator: intDari(m['jumlahFasilitator']),
      ),
      waktuAcara: teksDari(m['waktuAcara']),
      tempat: teksDari(m['tempat']),
      pertemuanDibuat: boolDari(m['pertemuanDibuat']),
      rekamanDiturunkan: waktuDari(m['rekamanDiturunkan']),
      dataDihapus: waktuDari(m['dataDihapus']),
      absenDibuka: boolDari(m['absenDibuka']),
      absenSampai: waktuDari(m['absenSampai']),
      bukaKe: intDari(m['bukaKe']),
      dibuatOleh: teksAtauNull(m['dibuatOleh']),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
      diperbaruiOleh: teksAtauNull(m['diperbaruiOleh']),
    );
  }

  bool get bimbel => jenis == JenisProgram.bimbel;

  /// Halaman Konsultasi Jurusan terbuka untuk anggota program ini: hanya program bimbel yang mencentangnya.
  bool get konsultasiTerbuka => bimbel && konsultasi;
  bool get terbit => status == StatusProgram.terbit;

  /// Platform yang wajib dibuktikan pendaftar [peran]; kosong bila program tidak memuat `sosmed`.
  List<PlatformSosmed> sosmedWajib(PeranProgram peran) => sosmed?.wajibUntuk(peran) ?? const [];

  /// Tautan akun [platform] untuk tombol "Buka".
  String tautanSosmed(PlatformSosmed platform) => (sosmed ?? PengaturanSosmed.kosong).tautan(platform);

  /// Aturan pendaftaran satu peran (peserta dari kolom tingkat atas, staf dari `pendaftaran.{peran}`).
  AturanPeran aturan(PeranProgram peran) => aturanPerPeran[peran] ?? const AturanPeran();

  /// Panduan Markdown untuk satu peran; kosong bila belum ditulis.
  String panduan(PeranProgram peran) => panduanPerPeran[peran] ?? '';

  /// Program berakhir: `status == selesai` ATAU (`berakhir` terisi dan [sekarang] >= `berakhir`). Kontrak bagian 1.
  bool sudahBerakhir(DateTime sekarang) {
    final b = berakhir;
    return status == StatusProgram.selesai || (b != null && !sekarang.isBefore(b));
  }

  /// Program aktif: kebalikan "berakhir" dan status bukan `dihapus`. Kontrak bagian 1.
  bool aktif(DateTime sekarang) => status != StatusProgram.dihapus && !sudahBerakhir(sekarang);

  /// Absen seminar terbuka menurut cermin program: seminar, `absenDibuka`, dan [sekarang] sebelum `absenSampai`.
  /// Server tetap memeriksa ulang dari `rahasia/kunci`; ini hanya untuk tampilan (jam perangkat bisa meleset).
  bool absenSeminarTerbukaPada(DateTime sekarang) {
    final sampai = absenSampai;
    return jenis == JenisProgram.seminar && absenDibuka && sampai != null && sekarang.isBefore(sampai);
  }

  /// Fase yang mencakup [sekarang], atau null.
  Fase? faseBerjalan(DateTime sekarang) {
    for (final f in fase) {
      if (f.mencakup(sekarang)) return f;
    }
    return null;
  }

  Fase? faseNomor(int no) {
    for (final f in fase) {
      if (f.no == no) return f;
    }
    return null;
  }

  Mapel? mapelId(String id) {
    for (final m in mapel) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Nama mapel untuk id, atau id itu sendiri bila tidak dikenal.
  String namaMapel(String id) => mapelId(id)?.nama ?? id;

  /// Token konkurensi untuk `kelolaProgram.simpan` (`diperbaruiMs`).
  int? get tokenKonkurensi => keMs(diperbarui);

  /// Bentuk `perubahan` untuk `kelolaProgram.simpan`: hanya kunci di `Kontrak.daftarKunciPerubahanProgram`,
  /// waktu sebagai milidetik atau null, tanggal fase sebagai teks. Larik dan peta menggantikan nilai lama seluruhnya.
  Json keMap() => {
    'judul': judul,
    'deskripsi': deskripsi,
    'status': status.nilai,
    'uji': uji,
    'buka': keMs(aturan(PeranProgram.peserta).buka),
    'tutup': keMs(aturan(PeranProgram.peserta).tutup),
    'kuota': aturan(PeranProgram.peserta).kuota,
    'seleksi': aturan(PeranProgram.peserta).seleksiManual ? Kontrak.seleksiManual : Kontrak.seleksiOtomatis,
    'waktuAcara': waktuAcara,
    'tempat': tempat,
    'pendaftaran': {
      PeranProgram.peserta.nilai: aturan(PeranProgram.peserta).keMapPeserta(),
      PeranProgram.tentor.nilai: aturan(PeranProgram.tentor).keMapStaf(),
      PeranProgram.fasilitator.nilai: aturan(PeranProgram.fasilitator).keMapStaf(),
    },
    'kelas': kelas,
    'mapel': [for (final m in mapel) m.keMap()],
    'fase': [for (final f in fase) f.keMap()],
    'berakhir': keMs(berakhir),
    'panduan': {for (final p in PeranProgram.values) p.nilai: panduan(p)},
    'poin': poin.keMap(),
    'tampilNama': tampilNama.nilai,
    'konsultasi': konsultasi,
    // Program tanpa `sosmed` dikirim sebagai pengaturan tanpa syarat: artinya sama (tidak ada yang wajib).
    'sosmed': (sosmed ?? PengaturanSosmed.kosong).keMap(),
    // Null = belum diatur. Server menolak `sertifikat: null`, jadi peta ini tidak boleh dikirim utuh ke `simpan`; langkah
    // Sertifikat mengirim kunci ini sendiri.
    'sertifikat': sertifikat?.keMap(),
  };
}
