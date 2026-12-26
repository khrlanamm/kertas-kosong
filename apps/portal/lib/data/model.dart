import 'dart:math' show max;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../util/angka_isian.dart';
import '../util/sebut.dart';
import 'bimbel/kontrak.dart';

typedef Json = Map<String, dynamic>;

DateTime? _waktu(Object? v) => v is Timestamp ? v.toDate() : null;

/// Teks, atau kosong bila tipenya lain. Kolom yang ditulis akun biasa atau tentor sendiri selalu dibaca begini: daftar admin
/// memetakan semua dokumen sekaligus, jadi satu nilai yang salah tipe tidak boleh melempar (A-222).
String _teks(Object? v) => v is String ? v : '';
List<T> _daftar<T>(Object? v, T Function(Object? e) ubah) => v is List ? v.map(ubah).toList() : <T>[];

/// Peran akun. Yang tersimpan [Enum.name], yaitu `siswa` atau `admin`. `siswa` berarti semua akun yang bukan admin, termasuk tentor
/// dan fasilitator, jadi di layar namanya Anggota.
enum Peran {
  siswa('Anggota'),
  admin('Admin');

  const Peran(this.label);

  final String label;
}

/// Data satu jenjang kuliah di profil (`s1` atau `s2`).
class Kuliah {
  const Kuliah({this.kampus = '', this.fakultas = '', this.prodi = '', this.tahunMasuk = ''});

  final String kampus;
  final String fakultas;

  /// Program studi.
  final String prodi;

  /// Empat digit.
  final String tahunMasuk;

  static Kuliah? dariMap(Object? v) => v is Map
      ? Kuliah(kampus: _teks(v['kampus']), fakultas: _teks(v['fakultas']), prodi: _teks(v['prodi']), tahunMasuk: _teks(v['tahunMasuk']))
      : null;

  Json keMap() => {'kampus': kampus, 'fakultas': fakultas, 'prodi': prodi, 'tahunMasuk': tahunMasuk};
}

/// Profil akun `pengguna/{uid}` (kontrak 4.23). Kelengkapannya diputuskan `periksaProfil` (`util/profil.dart`).
class Pengguna {
  const Pengguna({
    required this.uid,
    required this.nama,
    required this.email,
    required this.peran,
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
    this.s1,
    this.s2,
    this.setujuData = false,
    this.setujuWali = false,
    this.versiPersetujuan = '',
    this.setujuPada,
    this.adaFoto = false,
  });

  final String uid;
  final String nama;
  final String email;
  final Peran peran;

  /// Nomor WhatsApp: `08...` atau `+<kode negara>...`.
  final String noHp;

  /// Username Instagram tanpa `@` (A-170).
  final String instagram;

  /// `Kontrak.daftarJenisKelamin`, atau kosong pada akun lama yang belum mengisinya (A-176).
  final String jenisKelamin;

  /// Format YYYY-MM-DD.
  final String tanggalLahir;

  /// Kosong = tinggal di Indonesia.
  final String negara;

  /// Kota atau negara bagian bila tinggal di luar negeri.
  final String kotaLuar;

  /// Alamat Indonesia (wajib juga bagi yang tinggal di luar negeri).
  final String provinsi;

  /// Kabupaten atau kota.
  final String kota;
  final String alamat;
  final String kodePos;

  /// `sma`, `gapYear`, `s1`, `s2`, atau kosong.
  final String jenjang;

  /// Jenjang `sma` dan `gapYear`.
  final String sekolah;

  /// `X`, `XI`, atau `XII` (jenjang `sma`).
  final String kelas;
  final String tahunLulus;
  final List<Minat> minat;
  final Kuliah? s1;
  final Kuliah? s2;
  final bool setujuData;
  final bool setujuWali;
  final String versiPersetujuan;

  /// Waktu server saat persetujuan data atau izin orang tua terakhir diberikan (A-196); null pada akun lama. Ditulis lewat
  /// `Repo.simpanProfil(catatSetuju:)`, bukan [keSimpan].
  final DateTime? setujuPada;

  /// Foto Profil sudah diunggah. Hanya ditulis server.
  final bool adaFoto;

  bool get admin => peran == Peran.admin;

  bool get luarNegeri => negara.trim().isNotEmpty;

  /// Bentuk dokumen yang dibaca `periksaProfil` dan `instansi`.
  Json get isiProfil => {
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
    'minat': [for (final m in minat) m.keMap()],
    's1': s1?.keMap(),
    's2': s2?.keMap(),
    'setujuData': setujuData,
    'setujuWali': setujuWali,
    'adaFoto': adaFoto,
  };

  /// Kolom yang ditulis pemiliknya saat menyimpan profil: hanya yang berlaku untuk domisili dan jenjangnya.
  Json keSimpan() {
    final sma = jenjang == Kontrak.jenjangSma;
    final gapYear = jenjang == Kontrak.jenjangGapYear;
    final s2Jenjang = jenjang == Kontrak.jenjangS2;
    return {
      'nama': nama,
      'noHp': noHp,
      'instagram': instagram,
      // Formulir Profil mewajibkannya; kosong tidak ditulis karena rules hanya menerima dua nilai.
      if (jenisKelamin.isNotEmpty) 'jenisKelamin': jenisKelamin,
      'tanggalLahir': tanggalLahir,
      if (luarNegeri) ...{'negara': negara, 'kotaLuar': kotaLuar},
      'provinsi': provinsi,
      'kota': kota,
      'alamat': alamat,
      'kodePos': kodePos,
      'jenjang': jenjang,
      if (sma || gapYear) ...{'sekolah': sekolah, 'minat': [for (final m in minat) m.keMap()]},
      if (sma) 'kelas': kelas,
      if (gapYear) 'tahunLulus': tahunLulus,
      if (jenjang == Kontrak.jenjangS1 || s2Jenjang) 's1': ?s1?.keMap(),
      if (s2Jenjang) 's2': ?s2?.keMap(),
      'setujuData': setujuData,
      'setujuWali': setujuWali,
      'versiPersetujuan': versiPersetujuan,
    };
  }

  factory Pengguna.dariDok(DocumentSnapshot<Json> d) => Pengguna.dariMap(d.id, d.data() ?? const {});

  factory Pengguna.dariMap(String uid, Map<String, dynamic> m) => Pengguna(
    uid: uid,
    nama: _teks(m['nama']),
    email: _teks(m['email']),
    peran: m['peran'] == 'admin' ? Peran.admin : Peran.siswa,
    noHp: _teks(m['noHp']),
    instagram: _teks(m['instagram']),
    jenisKelamin: _teks(m['jenisKelamin']),
    tanggalLahir: _teks(m['tanggalLahir']),
    negara: _teks(m['negara']),
    kotaLuar: _teks(m['kotaLuar']),
    provinsi: _teks(m['provinsi']),
    kota: _teks(m['kota']),
    alamat: _teks(m['alamat']),
    kodePos: _teks(m['kodePos']),
    jenjang: _teks(m['jenjang']),
    sekolah: _teks(m['sekolah']),
    kelas: _teks(m['kelas']),
    tahunLulus: _teks(m['tahunLulus']),
    minat: _daftar(m['minat'], Minat.dariMap),
    s1: Kuliah.dariMap(m['s1']),
    s2: Kuliah.dariMap(m['s2']),
    setujuData: m['setujuData'] == true,
    setujuWali: m['setujuWali'] == true,
    versiPersetujuan: _teks(m['versiPersetujuan']),
    setujuPada: _waktu(m['setujuPada']),
    adaFoto: m['adaFoto'] == true,
  );
}

class Minat {
  const Minat(this.kampus, this.jurusan);

  final String kampus;
  final String jurusan;

  factory Minat.dariMap(Object? v) {
    final m = v is Map ? v : const {};
    return Minat(_teks(m['kampus']), _teks(m['jurusan']));
  }

  Json keMap() => {'kampus': kampus, 'jurusan': jurusan};

  @override
  String toString() => '$jurusan - $kampus';
}

class Subtes {
  const Subtes({required this.id, required this.nama, this.singkatan = '', required this.durasiDetik, this.targetSoal = 0});

  final String id;
  final String nama;
  final String singkatan;
  final int durasiDetik;

  /// Jumlah soal yang direncanakan (mis. 30 untuk PU), sebagai panduan admin.
  final int targetSoal;

  String get label => singkatan.isEmpty ? nama : '$nama ($singkatan)';

  factory Subtes.dariMap(Object? v) {
    final m = v is Map ? v : const {};
    return Subtes(
      id: m['id'] as String? ?? '',
      nama: m['nama'] as String? ?? '',
      singkatan: m['singkatan'] as String? ?? '',
      durasiDetik: (m['durasiDetik'] as num?)?.round() ?? 0,
      targetSoal: (m['targetSoal'] as num?)?.round() ?? 0,
    );
  }

  Json keMap() => {'id': id, 'nama': nama, 'singkatan': singkatan, 'durasiDetik': durasiDetik, 'targetSoal': targetSoal};

  Subtes salin({String? nama, String? singkatan, int? durasiDetik, int? targetSoal}) => Subtes(
    id: id,
    nama: nama ?? this.nama,
    singkatan: singkatan ?? this.singkatan,
    durasiDetik: durasiDetik ?? this.durasiDetik,
    targetSoal: targetSoal ?? this.targetSoal,
  );
}

/// Cara skor tryout dihitung (A-189).
enum MetodeSkor {
  irt('Estimasi skala UTBK (IRT)'),
  bobot('Bobot kesulitan (cara lama)');

  const MetodeSkor(this.label);

  final String label;

  /// Tryout yang dibuat sebelum ada pilihan metode tidak punya kolomnya: tetap memakai [bobot].
  static MetodeSkor dari(Object? v) => v == irt.name ? irt : bobot;
}

class PengaturanUjian {
  const PengaturanUjian({
    this.acakSoal = false,
    this.acakOpsi = false,
    this.urutanBebas = false,
    this.hasilSegera = false,
    this.tampilkanPembahasan = false,
    this.pengawasan = true,
    this.batasPelanggaran = 0,
    this.layarPenuh = false,
    this.metodeSkor = MetodeSkor.bobot,
  });

  /// Acak urutan soal per peserta. Soal satu bacaan tetap berdampingan.
  final bool acakSoal;

  /// Acak urutan pilihan jawaban (pilihan ganda dan pilihan ganda kompleks).
  final bool acakOpsi;

  /// Peserta boleh memilih urutan subtes sendiri. UTBK memakai urutan tetap.
  final bool urutanBebas;

  /// Jumlah benar langsung ditampilkan setelah subtes dikumpulkan.
  final bool hasilSegera;

  /// Kunci dan pembahasan sudah dirilis admin (tab Hasil). Peserta melihatnya hanya bila ini benar DAN ujian sudah ditutup.
  final bool tampilkanPembahasan;

  /// Pengawasan: tanda air, blokir salin/klik kanan/cetak, dan catat keluar dari halaman.
  final bool pengawasan;

  /// Subtes dikumpulkan otomatis setelah sekian pelanggaran. 0 = hanya dicatat.
  final int batasPelanggaran;

  /// Peserta diminta mengerjakan dalam layar penuh; keluar dari layar penuh dicatat.
  final bool layarPenuh;

  /// Metode untuk Hitung skor berikutnya. Metode skor yang sudah tampil ke peserta ada di [Ujian.skorMetode].
  final MetodeSkor metodeSkor;

  factory PengaturanUjian.dariMap(Object? v) {
    final m = v is Map ? v : const {};
    final awas = m['pengawasan'] is Map ? m['pengawasan'] as Map : const {};
    return PengaturanUjian(
      pengawasan: awas['aktif'] != false,
      batasPelanggaran: (awas['batasPelanggaran'] as num?)?.round() ?? 0,
      layarPenuh: awas['layarPenuh'] == true,
      acakSoal: m['acakSoal'] == true,
      acakOpsi: m['acakOpsi'] == true,
      urutanBebas: m['urutanBebas'] == true,
      hasilSegera: m['tampilkanHasil'] == 'segera',
      tampilkanPembahasan: m['tampilkanPembahasan'] == true,
      metodeSkor: MetodeSkor.dari(m['metodeSkor']),
    );
  }

  Json keMap() => {
    'acakSoal': acakSoal,
    'acakOpsi': acakOpsi,
    'urutanBebas': urutanBebas,
    'tampilkanHasil': hasilSegera ? 'segera' : 'setelahTutup',
    'tampilkanPembahasan': tampilkanPembahasan,
    'metodeSkor': metodeSkor.name,
    'pengawasan': {'aktif': pengawasan, 'batasPelanggaran': batasPelanggaran, 'layarPenuh': layarPenuh},
  };

  PengaturanUjian salin({
    bool? acakSoal,
    bool? acakOpsi,
    bool? urutanBebas,
    bool? hasilSegera,
    bool? tampilkanPembahasan,
    bool? pengawasan,
    int? batasPelanggaran,
    bool? layarPenuh,
    MetodeSkor? metodeSkor,
  }) => PengaturanUjian(
    pengawasan: pengawasan ?? this.pengawasan,
    batasPelanggaran: batasPelanggaran ?? this.batasPelanggaran,
    layarPenuh: layarPenuh ?? this.layarPenuh,
    acakSoal: acakSoal ?? this.acakSoal,
    acakOpsi: acakOpsi ?? this.acakOpsi,
    urutanBebas: urutanBebas ?? this.urutanBebas,
    hasilSegera: hasilSegera ?? this.hasilSegera,
    tampilkanPembahasan: tampilkanPembahasan ?? this.tampilkanPembahasan,
    metodeSkor: metodeSkor ?? this.metodeSkor,
  );
}

class Ujian {
  const Ujian({
    required this.id,
    required this.judul,
    this.deskripsi = '',
    required this.terbit,
    required this.buka,
    required this.tutup,
    this.subtes = const [],
    this.pengaturan = const PengaturanUjian(),
    this.jumlahSoal = const {},
    this.skorDihitung,
    this.skorMetode = MetodeSkor.bobot,
    this.programId,
  });

  final String id;
  final String judul;
  final String deskripsi;
  final bool terbit;
  final DateTime buka;
  final DateTime tutup;
  final List<Subtes> subtes;
  final PengaturanUjian pengaturan;
  final Map<String, int> jumlahSoal;

  /// Kapan skor yang bisa dilihat peserta ditulis. Pada metode IRT baru terisi saat admin menerbitkan, dan kosong lagi saat
  /// skor ditarik.
  final DateTime? skorDihitung;

  /// Metode yang menghasilkan skor yang sekarang tampil ke peserta. Bisa berbeda dari `pengaturan.metodeSkor`.
  final MetodeSkor skorMetode;

  /// Jika diisi, tryout hanya untuk peserta yang diterima di program (bimbel) ini.
  final String? programId;

  int get totalSoal => subtes.fold(0, (s, t) => s + (jumlahSoal[t.id] ?? 0));
  int get totalDetik => subtes.fold(0, (s, t) => s + t.durasiDetik);

  bool belumDibuka(DateTime sekarang) => sekarang.isBefore(buka);
  bool sedangBuka(DateTime sekarang) => !sekarang.isBefore(buka) && sekarang.isBefore(tutup);
  bool sudahTutup(DateTime sekarang) => !sekarang.isBefore(tutup);

  /// Skor boleh ditampilkan ke peserta. Tryout yang dibuka lagi menyembunyikan skor lamanya: jawaban masih bisa berubah.
  bool skorTampil(DateTime sekarang) => sudahTutup(sekarang) && skorDihitung != null;

  /// Semua subtes tryout ini sudah selesai di [s]. `Sesi.selesai` baru diperbarui saat sebuah subtes dikumpulkan, jadi masih benar
  /// sesudah admin menambah subtes.
  bool selesaiOleh(Sesi? s) => s != null && subtes.isNotEmpty && subtes.every((t) => s.subtesSelesai.contains(t.id));

  factory Ujian.dariDok(DocumentSnapshot<Json> d) {
    final m = d.data() ?? const {};
    final jumlah = m['jumlahSoal'];
    return Ujian(
      id: d.id,
      judul: m['judul'] as String? ?? '',
      deskripsi: m['deskripsi'] as String? ?? '',
      terbit: m['status'] == 'terbit',
      buka: _waktu(m['buka']) ?? DateTime.now(),
      tutup: _waktu(m['tutup']) ?? DateTime.now(),
      subtes: _daftar(m['subtes'], Subtes.dariMap),
      pengaturan: PengaturanUjian.dariMap(m['pengaturan']),
      jumlahSoal: jumlah is Map ? jumlah.map((k, v) => MapEntry(k as String, (v as num).round())) : const {},
      skorDihitung: _waktu(m['skorDihitung']),
      skorMetode: MetodeSkor.dari(m['skorMetode']),
      programId: (m['programId'] as String?)?.isEmpty ?? true ? null : m['programId'] as String,
    );
  }
}

enum TipeSoal {
  pg('Pilihan ganda', 'Pilih satu jawaban yang paling tepat.'),
  pgk('Pilihan ganda kompleks', 'Pilih semua jawaban yang benar. Jawaban benar bisa lebih dari satu.'),
  bs('Tabel benar/salah', 'Tentukan pilihan yang sesuai untuk setiap pernyataan.'),
  isian('Isian singkat', 'Ketik jawaban singkat berupa angka, kata, atau frasa.');

  const TipeSoal(this.label, this.petunjuk);

  final String label;
  final String petunjuk;

  static TipeSoal dari(Object? v) => TipeSoal.values.firstWhere((t) => t.name == v, orElse: () => TipeSoal.pg);
}

class Opsi {
  const Opsi(this.id, this.teks);

  final String id;
  final String teks;

  factory Opsi.dariMap(Object? v) {
    final m = v is Map ? v : const {};
    return Opsi(_teks(m['id']), _teks(m['teks']));
  }

  Json keMap() => {'id': id, 'teks': teks};
}

/// Pasangan label kolom untuk soal tabel, mengikuti variasi soal UTBK.
const pilihanLabelBs = [
  ['Benar', 'Salah'],
  ['Ya', 'Tidak'],
  ['Sesuai', 'Tidak Sesuai'],
  ['Mendukung', 'Tidak Mendukung'],
  ['Fakta', 'Opini'],
];

class KunciIsian {
  const KunciIsian({this.jawaban = const [], this.numerik = true, this.toleransi = 0});

  final List<String> jawaban;
  final bool numerik;
  final double toleransi;

  factory KunciIsian.dariMap(Object? v) {
    final m = v is Map ? v : const {};
    return KunciIsian(
      jawaban: _daftar(m['jawaban'], (e) => '$e'),
      numerik: m['numerik'] != false,
      toleransi: switch (m['toleransi']) {
        final num n => n.toDouble(),
        _ => 0,
      },
    );
  }

  Json keMap() => {'jawaban': jawaban, 'numerik': numerik, 'toleransi': toleransi};
}

class Soal {
  const Soal({
    required this.id,
    required this.subtesId,
    required this.urutan,
    required this.tipe,
    this.stimulusId,
    this.teks = '',
    this.opsi = const [],
    this.pernyataan = const [],
    this.labelBs = const ['Benar', 'Salah'],
    this.kunciPg,
    this.kunciPgk = const [],
    this.kunciBs = const {},
    this.kunciIsian = const KunciIsian(),
    this.pembahasan = '',
  });

  final String id;
  final String subtesId;
  final int urutan;
  final TipeSoal tipe;
  final String? stimulusId;
  final String teks;
  final List<Opsi> opsi;
  final List<Opsi> pernyataan;
  final List<String> labelBs;
  final String? kunciPg;
  final List<String> kunciPgk;
  final Map<String, bool> kunciBs;
  final KunciIsian kunciIsian;
  final String pembahasan;

  factory Soal.dariDok(DocumentSnapshot<Json> d) {
    final m = d.data() ?? const {};
    final tipe = TipeSoal.dari(m['tipe']);
    final kunci = m['kunci'];
    return Soal(
      id: d.id,
      subtesId: m['subtesId'] as String? ?? '',
      urutan: (m['urutan'] as num?)?.round() ?? 0,
      tipe: tipe,
      stimulusId: m['stimulusId'] as String?,
      teks: m['teks'] as String? ?? '',
      opsi: _daftar(m['opsi'], Opsi.dariMap),
      pernyataan: _daftar(m['pernyataan'], Opsi.dariMap),
      labelBs: _daftar(m['labelBs'], (e) => '$e').length == 2 ? _daftar(m['labelBs'], (e) => '$e') : const ['Benar', 'Salah'],
      kunciPg: tipe == TipeSoal.pg && kunci is String ? kunci : null,
      kunciPgk: tipe == TipeSoal.pgk ? _daftar(kunci, (e) => '$e') : const [],
      kunciBs: tipe == TipeSoal.bs && kunci is Map ? kunci.map((k, v) => MapEntry('$k', v == true)) : const {},
      kunciIsian: tipe == TipeSoal.isian ? KunciIsian.dariMap(kunci) : const KunciIsian(),
      pembahasan: m['pembahasan'] as String? ?? '',
    );
  }

  Object? get kunci => switch (tipe) {
    TipeSoal.pg => kunciPg,
    TipeSoal.pgk => kunciPgk,
    TipeSoal.bs => kunciBs,
    TipeSoal.isian => kunciIsian.keMap(),
  };

  Json keMap() => {
    'subtesId': subtesId,
    'urutan': urutan,
    'tipe': tipe.name,
    'stimulusId': stimulusId,
    'teks': teks,
    'opsi': tipe == TipeSoal.pg || tipe == TipeSoal.pgk ? opsi.map((o) => o.keMap()).toList() : <Json>[],
    'pernyataan': tipe == TipeSoal.bs ? pernyataan.map((o) => o.keMap()).toList() : <Json>[],
    'labelBs': labelBs,
    'kunci': kunci,
    'pembahasan': pembahasan,
  };

  /// Isi untuk memperbarui soal yang sudah ada, tanpa `urutan`: urutannya diatur di daftar soal, dan formulir yang lama terbuka
  /// membawa urutan yang sudah berubah.
  Json keMapUbah() => keMap()..remove('urutan');

  /// Semua isi yang tersimpan bersama soal ini dan bisa memuat gambar; pilihan atau pernyataan dari tipe lain tidak ikut tersimpan.
  List<String> get semuaIsi => [
    teks,
    if (tipe == TipeSoal.pg || tipe == TipeSoal.pgk) for (final o in opsi) o.teks,
    if (tipe == TipeSoal.bs) for (final p in pernyataan) p.teks,
    pembahasan,
  ];

  /// Pesan kesalahan jika soal belum lengkap, atau null jika siap disimpan.
  String? periksa() {
    if (teks.trim().isEmpty) return 'Teks soal masih kosong.';
    switch (tipe) {
      case TipeSoal.pg:
        if (opsi.length < 2) return 'Tambahkan minimal dua pilihan jawaban.';
        if (_periksaBaris(opsi, 'Pilihan', (i) => String.fromCharCode(65 + i)) case final masalah?) return masalah;
        if (kunciPg == null || !opsi.any((o) => o.id == kunciPg)) return 'Pilih kunci jawaban.';
      case TipeSoal.pgk:
        if (opsi.length < 2) return 'Tambahkan minimal dua pilihan jawaban.';
        if (_periksaBaris(opsi, 'Pilihan', (i) => String.fromCharCode(65 + i)) case final masalah?) return masalah;
        if (kunciPgk.isEmpty) return 'Tandai minimal satu jawaban yang benar.';
      case TipeSoal.bs:
        if (pernyataan.isEmpty) return 'Tambahkan minimal satu pernyataan.';
        if (_periksaBaris(pernyataan, 'Pernyataan', (i) => '${i + 1}') case final masalah?) return masalah;
        final tanpaKunci = [
          for (final (i, p) in pernyataan.indexed)
            if (!kunciBs.containsKey(p.id)) '${i + 1}',
        ];
        if (tanpaKunci.isNotEmpty) return 'Tentukan kunci untuk pernyataan ${sebutDaftar(tanpaKunci)}.';
      case TipeSoal.isian:
        final terisi = [for (final j in kunciIsian.jawaban) if (j.trim().isNotEmpty) j.trim()];
        if (terisi.isEmpty) return 'Isi minimal satu jawaban yang diterima.';
        // Kunci yang bukan angka tidak pernah cocok saat dinilai sebagai angka: semua peserta dinilai salah.
        if (kunciIsian.numerik) {
          for (final j in terisi) {
            if (bukanAngka(j)) return 'Kunci "$j" bukan angka. Perbaiki, atau matikan "Jawaban berupa angka".';
            // Kunci bermakna ganda ikut membenarkan jawaban yang salah.
            if (bacaAngkaIsian(j).length > 1) return 'Kunci "$j" bisa berarti ${tulisBacaan(j)}. Tulis ribuan tanpa titik, atau desimal dengan koma.';
          }
        }
    }
    return null;
  }

  /// Baris yang kosong atau kembar, disebut dengan [nama] dan [tanda]-nya di layar. Peserta yang memilih kembaran kunci dinilai
  /// salah. Huruf besar tetap dibedakan: soal ejaan membandingkan "Kota Gresik" dengan "kota Gresik".
  static String? _periksaBaris(List<Opsi> baris, String nama, String Function(int i) tanda) {
    final perIsi = <String, List<String>>{};
    for (final (i, b) in baris.indexed) {
      (perIsi[b.teks.trim().replaceAll(RegExp(r'\s+'), ' ')] ??= []).add(tanda(i));
    }
    if (perIsi[''] case final kosong?) return '$nama ${sebutDaftar(kosong)} masih kosong. Isi, atau hapus ${nama.toLowerCase()} itu.';
    for (final kembar in perIsi.values) {
      if (kembar.length > 1) return '$nama ${sebutDaftar(kembar)} isinya sama. Ubah salah satunya.';
    }
    return null;
  }
}

class Stimulus {
  const Stimulus({required this.id, required this.subtesId, this.judul = '', this.teks = ''});

  final String id;
  final String subtesId;
  final String judul;
  final String teks;

  factory Stimulus.dariDok(DocumentSnapshot<Json> d) {
    final m = d.data() ?? const {};
    return Stimulus(
      id: d.id,
      subtesId: m['subtesId'] as String? ?? '',
      judul: m['judul'] as String? ?? '',
      teks: m['teks'] as String? ?? '',
    );
  }

  /// Nama bacaan di layar admin. Bacaan lama bisa tersimpan tanpa judul.
  String get judulTampil => judul.trim().isEmpty ? 'Bacaan tanpa judul' : judul;

  Json keMap() => {'subtesId': subtesId, 'judul': judul, 'teks': teks};
}

class HasilSubtes {
  const HasilSubtes({required this.benar, required this.jumlah, this.kosong, this.skor, this.pelanggaran = 0});

  final int benar;
  final int jumlah;

  /// Soal yang tidak dijawab; null pada hasil yang ditulis sebelum kolom ini ada.
  final int? kosong;

  /// Null sebelum skor terbit, dan pada subtes tanpa skor skala (peserta kurang dari 50).
  final double? skor;
  final int pelanggaran;

  /// Soal yang dijawab tetapi salah; null bila [kosong] tidak diketahui.
  int? get salah => kosong == null ? null : max(0, jumlah - benar - kosong!);

  /// "12 benar, 5 salah, 3 kosong", atau "12 dari 20 benar" bila [kosong] tidak diketahui.
  String get rincian => kosong == null ? '$benar dari $jumlah benar' : '$benar benar, $salah salah, $kosong kosong';

  factory HasilSubtes.dariMap(Object? v) {
    final m = v is Map ? v : const {};
    return HasilSubtes(
      benar: (m['benar'] as num?)?.round() ?? 0,
      jumlah: (m['jumlah'] as num?)?.round() ?? 0,
      kosong: (m['kosong'] as num?)?.round(),
      skor: (m['skor'] as num?)?.toDouble(),
      pelanggaran: (m['pelanggaran'] as num?)?.round() ?? 0,
    );
  }
}

/// Tindakan admin untuk peserta yang mengalami kendala saat tryout.
enum AksiPengerjaan {
  tambahWaktu('Tambah waktu', 'Menambah waktu subtes yang sedang berjalan.'),
  bukaUlang(
    'Buka ulang',
    'Membuka lagi subtes yang sudah selesai atau habis waktunya. Jawaban tetap ada. Hitungan pelanggaran menuju batas dimulai lagi dari nol.',
  ),
  ulangAwal('Ulang dari awal', 'Menghapus jawaban subtes ini. Peserta mengulang dengan waktu penuh.');

  const AksiPengerjaan(this.label, this.keterangan);

  final String label;
  final String keterangan;
}

/// Catatan satu tindakan admin pada sesi peserta.
class RiwayatAdmin {
  const RiwayatAdmin({required this.aksi, required this.subtesId, this.menit = 0, this.olehUid = '', this.oleh = '', this.waktu});

  final String aksi;
  final String subtesId;

  /// Menit yang benar-benar diberikan.
  final int menit;

  /// Akun admin yang menolong. Kosong pada catatan sebelum A-220, yang menyimpan namanya di [oleh].
  final String olehUid;
  final String oleh;
  final DateTime? waktu;

  factory RiwayatAdmin.dariMap(Object? v) {
    final m = v is Map ? v : const {};
    return RiwayatAdmin(
      aksi: m['aksi'] as String? ?? '',
      subtesId: m['subtesId'] as String? ?? '',
      menit: (m['menit'] as num?)?.round() ?? 0,
      olehUid: m['olehUid'] as String? ?? '',
      oleh: m['oleh'] as String? ?? '',
      waktu: _waktu(m['waktu']),
    );
  }
}

class Sesi {
  const Sesi({
    required this.id,
    required this.uid,
    required this.ujianId,
    this.nama = '',
    this.sekolah = '',
    this.selesai = false,
    this.subtesAktif,
    this.subtesSelesai = const [],
    this.hasil = const {},
    this.totalBenar = 0,
    this.skorRata,
    this.uji = false,
    this.pelanggaran = 0,
    this.pelanggaranSubtes = const {},
    this.riwayatAdmin = const [],
  });

  final String id;
  final String uid;
  final String ujianId;
  final String nama;
  final String sekolah;
  final bool selesai;
  final String? subtesAktif;
  final List<String> subtesSelesai;
  final Map<String, HasilSubtes> hasil;
  final int totalBenar;
  final double? skorRata;

  /// Percobaan oleh admin; tidak ikut dinilai.
  final bool uji;

  /// Jumlah catatan pengawasan (keluar tab, salin, tangkap layar, ...) di semua subtes.
  final int pelanggaran;

  /// [pelanggaran] per subtes yang sudah dikumpulkan.
  final Map<String, int> pelanggaranSubtes;
  final List<RiwayatAdmin> riwayatAdmin;

  /// Subtes yang sudah selesai atau sedang dikerjakan.
  List<String> get subtesDimulai => [...subtesSelesai, if (subtesAktif case final aktif? when !subtesSelesai.contains(aktif)) aktif];

  factory Sesi.dariDok(DocumentSnapshot<Json> d) {
    final m = d.data() ?? const {};
    final hasil = m['hasil'];
    final pelanggaranSubtes = m['pelanggaranSubtes'];
    return Sesi(
      id: d.id,
      uid: m['uid'] as String? ?? '',
      ujianId: m['ujianId'] as String? ?? '',
      nama: m['nama'] as String? ?? '',
      sekolah: m['sekolah'] as String? ?? '',
      selesai: m['status'] == 'selesai',
      subtesAktif: m['subtesAktif'] as String?,
      subtesSelesai: _daftar(m['subtesSelesai'], (e) => '$e'),
      hasil: hasil is Map ? hasil.map((k, v) => MapEntry('$k', HasilSubtes.dariMap(v))) : const {},
      totalBenar: (m['totalBenar'] as num?)?.round() ?? 0,
      skorRata: (m['skorRata'] as num?)?.toDouble(),
      uji: m['uji'] == true,
      pelanggaran: (m['pelanggaran'] as num?)?.round() ?? 0,
      pelanggaranSubtes: pelanggaranSubtes is Map ? pelanggaranSubtes.map((k, v) => MapEntry('$k', (v as num?)?.round() ?? 0)) : const {},
      riwayatAdmin: _daftar(m['riwayatAdmin'], RiwayatAdmin.dariMap),
    );
  }
}

/// Soal seperti yang diterima peserta dari Cloud Function (tanpa kunci).
class SoalPeserta {
  const SoalPeserta({
    required this.id,
    required this.tipe,
    required this.teks,
    this.stimulusId,
    this.opsi = const [],
    this.pernyataan = const [],
    this.labelBs = const ['Benar', 'Salah'],
    this.isianAngka = false,
  });

  final String id;
  final TipeSoal tipe;
  final String teks;
  final String? stimulusId;
  final List<Opsi> opsi;
  final List<Opsi> pernyataan;
  final List<String> labelBs;
  final bool isianAngka;

  factory SoalPeserta.dariMap(Object? v) {
    final m = v is Map ? v : const {};
    final label = _daftar(m['labelBs'], (e) => '$e');
    return SoalPeserta(
      id: m['id'] as String? ?? '',
      tipe: TipeSoal.dari(m['tipe']),
      teks: m['teks'] as String? ?? '',
      stimulusId: m['stimulusId'] as String?,
      opsi: _daftar(m['opsi'], Opsi.dariMap),
      pernyataan: _daftar(m['pernyataan'], Opsi.dariMap),
      labelBs: label.length == 2 ? label : const ['Benar', 'Salah'],
      isianAngka: m['isianAngka'] == true,
    );
  }
}

class StimulusPeserta {
  const StimulusPeserta(this.judul, this.teks);

  final String judul;
  final String teks;
}

/// Data pengerjaan satu subtes dari Cloud Function mulaiSubtes.
class DataPengerjaan {
  const DataPengerjaan({
    required this.status,
    required this.sekarang,
    required this.batas,
    required this.namaSubtes,
    required this.soal,
    required this.stimulus,
    required this.jawaban,
    required this.ragu,
    this.sebab,
    this.pelanggaran = 0,
    this.pelanggaranAwal = 0,
    this.pengawasan = true,
    this.batasPelanggaran = 0,
    this.layarPenuh = false,
  });

  /// "baru", "lanjut", atau "waktuHabis".
  final String status;

  /// "pelanggaran" bila subtes ditutup karena catatan pelanggaran sudah mencapai batas, walau statusnya "waktuHabis".
  final String? sebab;
  final DateTime sekarang;
  final DateTime batas;
  final String namaSubtes;
  final List<SoalPeserta> soal;
  final Map<String, StimulusPeserta> stimulus;
  final Map<String, Object?> jawaban;
  final Map<String, bool> ragu;
  final int pelanggaran;

  /// Jumlah pelanggaran saat admin membuka ulang subtes ini; tidak ikut dihitung menuju [batasPelanggaran].
  final int pelanggaranAwal;
  final bool pengawasan;
  final int batasPelanggaran;
  final bool layarPenuh;

  factory DataPengerjaan.dariMap(Map<Object?, Object?> m) {
    DateTime waktu(Object? v) => DateTime.fromMillisecondsSinceEpoch((v as num?)?.round() ?? 0);
    final stimulus = m['stimulus'];
    final jawaban = m['jawaban'];
    final ragu = m['ragu'];
    final subtes = m['subtes'];
    return DataPengerjaan(
      status: m['status'] as String? ?? 'baru',
      sebab: m['sebab'] as String?,
      sekarang: waktu(m['sekarang']),
      batas: waktu(m['batas']),
      namaSubtes: subtes is Map ? subtes['nama'] as String? ?? '' : '',
      soal: _daftar(m['soal'], SoalPeserta.dariMap),
      stimulus: stimulus is Map
          ? stimulus.map((k, v) => MapEntry('$k', StimulusPeserta((v as Map)['judul'] as String? ?? '', v['teks'] as String? ?? '')))
          : const {},
      jawaban: jawaban is Map ? jawaban.map((k, v) => MapEntry('$k', v)) : {},
      ragu: ragu is Map ? ragu.map((k, v) => MapEntry('$k', v == true)) : {},
      pelanggaran: (m['pelanggaran'] as num?)?.round() ?? 0,
      pelanggaranAwal: (m['pelanggaranAwal'] as num?)?.round() ?? 0,
      pengawasan: (m['pengawasan'] as Map?)?['aktif'] != false,
      batasPelanggaran: ((m['pengawasan'] as Map?)?['batasPelanggaran'] as num?)?.round() ?? 0,
      layarPenuh: (m['pengawasan'] as Map?)?['layarPenuh'] == true,
    );
  }
}

/// Satu soal di halaman pembahasan.
class SoalPembahasan {
  const SoalPembahasan({
    required this.soal,
    required this.subtesId,
    required this.kunci,
    required this.jawaban,
    required this.benar,
    required this.pembahasan,
  });

  final SoalPeserta soal;
  final String subtesId;
  final Object? kunci;
  final Object? jawaban;
  final bool benar;
  final String pembahasan;

  factory SoalPembahasan.dariMap(Object? v) {
    final m = v is Map ? v : const {};
    return SoalPembahasan(
      soal: SoalPeserta.dariMap(m),
      subtesId: m['subtesId'] as String? ?? '',
      kunci: m['kunci'],
      jawaban: m['jawaban'],
      benar: m['benar'] == true,
      pembahasan: m['pembahasan'] as String? ?? '',
    );
  }
}

/// Apakah jawaban peserta sudah terisi (untuk navigasi soal).
bool jawabanTerisi(TipeSoal tipe, Object? jawaban, {int jumlahPernyataan = 0}) => switch (tipe) {
  TipeSoal.pg => jawaban is String && jawaban.isNotEmpty,
  TipeSoal.pgk => jawaban is List && jawaban.isNotEmpty,
  TipeSoal.bs => jawaban is Map && jawaban.length >= jumlahPernyataan && jumlahPernyataan > 0,
  TipeSoal.isian => jawaban is String && jawaban.trim().isNotEmpty,
};

enum JenisProgram {
  seminar('Seminar'),
  bimbel('Bimbel');

  const JenisProgram(this.label);

  final String label;

  static JenisProgram dari(Object? v) => v == 'bimbel' ? JenisProgram.bimbel : JenisProgram.seminar;
}

/// Program yang dibuka pendaftarannya di portal, mis. Seminar Ayo Kuliah atau Bimbel Ayo Kuliah.
class Program {
  const Program({
    required this.id,
    required this.jenis,
    required this.judul,
    this.deskripsi = '',
    required this.terbit,
    required this.buka,
    required this.tutup,
    this.kuota = 0,
    this.seleksiManual = false,
    this.kelas = const [],
    this.jumlahPendaftar = 0,
    this.waktuAcara = '',
    this.tempat = '',
  });

  final String id;
  final JenisProgram jenis;
  final String judul;
  final String deskripsi;
  final bool terbit;

  /// Periode pendaftaran.
  final DateTime buka;
  final DateTime tutup;

  /// 0 = tanpa batas.
  final int kuota;

  /// Jika true, pendaftar menunggu keputusan admin. Jika false, langsung diterima.
  final bool seleksiManual;

  /// Nama kelas untuk bimbel, mis. ["A", "B"].
  final List<String> kelas;
  final int jumlahPendaftar;

  /// Keterangan bebas, mis. "Sabtu, 23 Januari 2027, 08.00-12.00 WIB".
  final String waktuAcara;
  final String tempat;

  bool sedangDibuka(DateTime t) => !t.isBefore(buka) && t.isBefore(tutup);
  bool get penuh => kuota > 0 && jumlahPendaftar >= kuota;

  factory Program.dariDok(DocumentSnapshot<Json> d) {
    final m = d.data() ?? const {};
    return Program(
      id: d.id,
      jenis: JenisProgram.dari(m['jenis']),
      judul: m['judul'] as String? ?? '',
      deskripsi: m['deskripsi'] as String? ?? '',
      terbit: m['status'] == 'terbit',
      buka: _waktu(m['buka']) ?? DateTime.now(),
      tutup: _waktu(m['tutup']) ?? DateTime.now(),
      kuota: (m['kuota'] as num?)?.round() ?? 0,
      seleksiManual: m['seleksi'] == 'manual',
      kelas: _daftar(m['kelas'], (e) => '$e'),
      jumlahPendaftar: (m['jumlahPendaftar'] as num?)?.round() ?? 0,
      waktuAcara: m['waktuAcara'] as String? ?? '',
      tempat: m['tempat'] as String? ?? '',
    );
  }
}

enum StatusPendaftar {
  menunggu('Menunggu verifikasi'),
  diterima('Diterima'),
  ditolak('Tidak diterima');

  const StatusPendaftar(this.label);

  final String label;

  static StatusPendaftar dari(Object? v) => StatusPendaftar.values.firstWhere((s) => s.name == v, orElse: () => StatusPendaftar.menunggu);
}

class Pendaftar {
  const Pendaftar({
    required this.uid,
    required this.programId,
    required this.email,
    required this.status,
    this.kelas,
    required this.data,
    this.dibuat,
    this.diputuskanPada,
    this.catatanAdmin = '',
    this.peran = '',
    this.seminar = false,
    this.sudahHadir = false,
  });

  final String uid;
  final String programId;
  final String email;
  final StatusPendaftar status;
  final String? kelas;
  final Pengguna data;
  final DateTime? dibuat;

  /// Waktu statusnya terakhir diputuskan; null pada pendaftaran lama atau yang masih menunggu.
  final DateTime? diputuskanPada;
  final String catatanAdmin;

  /// Teks `peran` pendaftar program bimbel atau seminar apa adanya; kosong bila tidak ada (dibaca peserta, kontrak 4.2).
  final String peran;

  /// Pendaftaran program seminar.
  final bool seminar;

  /// Kehadiran seminar sudah tercatat (`hadir` terisi, hanya ditulis server).
  final bool sudahHadir;

  factory Pendaftar.dariDok(DocumentSnapshot<Json> d) {
    final m = d.data() ?? const {};
    final data = m['data'] is Map ? Map<String, dynamic>.from(m['data'] as Map) : <String, dynamic>{};
    final kelas = m['kelas'] as String?;
    return Pendaftar(
      uid: d.id,
      programId: m['programId'] as String? ?? d.reference.parent.parent?.id ?? '',
      email: m['email'] as String? ?? '',
      status: StatusPendaftar.dari(m['status']),
      kelas: kelas == null || kelas.isEmpty ? null : kelas,
      data: Pengguna.dariMap(d.id, {...data, 'email': m['email'], 'peran': 'siswa'}),
      dibuat: _waktu(m['dibuat']),
      diputuskanPada: _waktu(m['diputuskanPada']),
      catatanAdmin: m['catatanAdmin'] as String? ?? '',
      peran: m['peran'] is String ? m['peran'] as String : '',
      seminar: m['jenis'] == 'seminar',
      sudahHadir: m['hadir'] is Map,
    );
  }
}

/// Satu pertemuan bimbel.
class Jadwal {
  const Jadwal({
    required this.id,
    required this.judul,
    required this.mulai,
    required this.selesai,
    this.kelas = const [],
    this.tautan = '',
    this.catatan = '',
  });

  final String id;
  final String judul;
  final DateTime mulai;
  final DateTime selesai;

  /// Kelas yang mengikuti pertemuan ini. Kosong = semua kelas.
  final List<String> kelas;
  final String tautan;
  final String catatan;

  bool untukKelas(String? k) => kelas.isEmpty || (k != null && kelas.contains(k));

  factory Jadwal.dariDok(DocumentSnapshot<Json> d) {
    final m = d.data() ?? const {};
    return Jadwal(
      id: d.id,
      judul: m['judul'] as String? ?? '',
      mulai: _waktu(m['mulai']) ?? DateTime.now(),
      selesai: _waktu(m['selesai']) ?? DateTime.now(),
      kelas: _daftar(m['kelas'], (e) => '$e'),
      tautan: m['tautan'] as String? ?? '',
      catatan: m['catatan'] as String? ?? '',
    );
  }

  Json keMap() => {
    'judul': judul,
    'mulai': Timestamp.fromDate(mulai),
    'selesai': Timestamp.fromDate(selesai),
    'kelas': kelas,
    'tautan': tautan,
    'catatan': catatan,
  };
}
