import 'package:cloud_firestore/cloud_firestore.dart';

import '../model.dart' show Json;
import 'dasar.dart';
import 'kontrak.dart';

/// Keadaan satu pertemuan pada suatu waktu (kontrak bagian 5).
enum StatusPertemuan {
  belumDijadwalkan('Belum dijadwalkan'),
  terjadwal('Terjadwal'),
  absenTerbuka('Absen terbuka'),
  selesai('Selesai');

  const StatusPertemuan(this.label);

  final String label;
}

/// Satu entri `pertemuan.riwayatJadwal` (kontrak 4.6, A-122): jadwal lama dan baru, alasan, dan PERAN pelaku (bukan uid).
/// `alasan` terbaca semua akun sah.
class GeserJadwal {
  const GeserJadwal({this.mulaiLama, this.selesaiLama, this.mulaiBaru, this.selesaiBaru, this.alasan = '', this.olehPeran = '', this.pada});

  final DateTime? mulaiLama;
  final DateTime? selesaiLama;
  final DateTime? mulaiBaru;
  final DateTime? selesaiBaru;
  final String alasan;

  /// `Kontrak.olehPeranAdmin` atau `Kontrak.olehPeranFasilitator`.
  final String olehPeran;
  final DateTime? pada;

  factory GeserJadwal.dariMap(Object? data) {
    final m = petaDari(data);
    return GeserJadwal(
      mulaiLama: waktuDari(m['mulaiLama']),
      selesaiLama: waktuDari(m['selesaiLama']),
      mulaiBaru: waktuDari(m['mulaiBaru']),
      selesaiBaru: waktuDari(m['selesaiBaru']),
      alasan: teksDari(m['alasan']),
      olehPeran: teksDari(m['olehPeran']),
      pada: waktuDari(m['pada']),
    );
  }

  bool get olehAdmin => olehPeran == Kontrak.olehPeranAdmin;
}

/// Satu sesi: satu kelas, satu mapel, satu fase (`program/{pid}/pertemuan/{kelas_mapel_fase}`).
/// Tidak ada kolom jumlah hadir; jumlahnya dihitung dari dokumen `absen`.
class Pertemuan {
  const Pertemuan({
    required this.id,
    required this.kelas,
    required this.mapel,
    required this.fase,
    this.judul = '',
    this.mulai,
    this.selesai,
    this.linkRekaman = '',
    this.catatan = '',
    this.absenDibuka = false,
    this.absenSampai,
    this.bukaKe = 0,
    this.dibuat,
    this.diperbarui,
    this.diperbaruiOleh,
    this.riwayatJadwal = const [],
  });

  /// `{kelas}_{mapel}_{fase}`, mis. `A_pu_1`.
  final String id;
  final String kelas;
  final String mapel;

  /// Nomor fase (1..12).
  final int fase;
  final String judul;

  /// Null bila belum dijadwalkan admin.
  final DateTime? mulai;
  final DateTime? selesai;

  /// Kosong atau tautan host rekaman.
  final String linkRekaman;
  final String catatan;
  final bool absenDibuka;
  final DateTime? absenSampai;

  /// Berapa kali absen dibuka; dipakai layar QR untuk mendeteksi rahasia baru.
  final int bukaKe;
  final DateTime? dibuat;
  final DateTime? diperbarui;
  final String? diperbaruiOleh;

  /// Riwayat geser jadwal (`kelolaPresensi.geserJadwal`), urut dari yang tertua; kosong bila belum pernah digeser.
  final List<GeserJadwal> riwayatJadwal;

  static String buatId(String kelas, String mapel, int fase) => '${kelas}_${mapel}_$fase';

  /// Pecah id menjadi kelas, mapel, dan fase, atau null bila bentuknya salah.
  static ({String kelas, String mapel, int fase})? uraiId(String id) {
    final cocok = RegExp(Kontrak.polaIdPertemuan).firstMatch(id);
    if (cocok == null) return null;
    return (kelas: cocok.group(1)!, mapel: cocok.group(2)!, fase: int.parse(cocok.group(3)!));
  }

  factory Pertemuan.dariDok(DocumentSnapshot<Json> d) => Pertemuan.dariMap(d.id, d.data());

  /// Membaca dokumen secara lunak. Kelas, mapel, dan fase yang hilang diambil dari id; waktu yang hilang tetap null.
  factory Pertemuan.dariMap(String id, Object? data) {
    final m = petaDari(data);
    final urai = uraiId(id);
    return Pertemuan(
      id: id,
      kelas: teksDari(m['kelas'], urai?.kelas ?? ''),
      mapel: teksDari(m['mapel'], urai?.mapel ?? ''),
      fase: intDari(m['fase'], urai?.fase ?? 0),
      judul: teksDari(m['judul']),
      mulai: waktuDari(m['mulai']),
      selesai: waktuDari(m['selesai']),
      linkRekaman: teksDari(m['linkRekaman']),
      catatan: teksDari(m['catatan']),
      absenDibuka: boolDari(m['absenDibuka']),
      absenSampai: waktuDari(m['absenSampai']),
      bukaKe: intDari(m['bukaKe']),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
      diperbaruiOleh: teksAtauNull(m['diperbaruiOleh']),
      riwayatJadwal: daftarDari(m['riwayatJadwal'], GeserJadwal.dariMap),
    );
  }

  bool get terjadwal => mulai != null;

  /// Geser terakhir yang masih berlaku: entri terakhir `riwayatJadwal` bila `mulaiBaru`-nya sama dengan [mulai] sekarang
  /// dan waktu lamanya lengkap; selain itu null (jadwal sudah diubah lagi, mis. lewat langkah Jadwal admin).
  GeserJadwal? get geserTerakhir {
    if (riwayatJadwal.isEmpty) return null;
    final e = riwayatJadwal.last;
    final m = mulai;
    if (m == null || e.mulaiBaru == null || e.mulaiLama == null || e.selesaiLama == null) return null;
    return e.mulaiBaru!.millisecondsSinceEpoch == m.millisecondsSinceEpoch ? e : null;
  }
  bool get adaRekaman => linkRekaman.isNotEmpty;

  /// Absen terbuka: `absenDibuka` dan [sekarang] < `absenSampai`. `absenSampai` yang lewat berarti tertutup walau
  /// `absenDibuka` masih true; `absenSampai` null berarti tertutup.
  bool absenTerbuka(DateTime sekarang) {
    final sampai = absenSampai;
    return absenDibuka && sampai != null && sekarang.isBefore(sampai);
  }

  /// `belumDijadwalkan` (mulai null) -> `terjadwal` -> `absenTerbuka` -> `selesai`.
  /// Absen terbuka didahulukan walau jadwal sudah lewat (jendela buka berlanjut sampai `selesai + 180` menit).
  /// Tepat pada `selesai`, status menjadi `selesai`.
  StatusPertemuan status(DateTime sekarang) {
    if (mulai == null) return StatusPertemuan.belumDijadwalkan;
    if (absenTerbuka(sekarang)) return StatusPertemuan.absenTerbuka;
    final akhir = selesai;
    if (akhir != null && !sekarang.isBefore(akhir)) return StatusPertemuan.selesai;
    return StatusPertemuan.terjadwal;
  }

  /// Jendela fasilitator membuka absen: dari `mulai - 60` menit sampai `selesai + 180` menit (kedua ujung termasuk).
  /// Admin tanpa batas (tidak dicek di sini). Tanpa jadwal lengkap selalu false.
  bool dalamJendelaBukaAbsen(DateTime sekarang) {
    final a = mulai;
    final b = selesai;
    if (a == null || b == null) return false;
    final awal = a.subtract(const Duration(minutes: Kontrak.batasBukaAbsenSebelumMenit));
    final akhir = b.add(const Duration(minutes: Kontrak.batasBukaAbsenSesudahMenit));
    return !sekarang.isBefore(awal) && !sekarang.isAfter(akhir);
  }

  /// Jendela `manual`, `hapusHadir`, dan `bonus` fasilitator: dari `mulai` sampai `selesai + abstrakHari` hari
  /// (kedua ujung termasuk); sebelum `mulai` ditolak. Admin tanpa batas (tidak dicek di sini).
  bool dalamJendelaManual(DateTime sekarang, int abstrakHari) {
    final a = mulai;
    final b = selesai;
    if (a == null || b == null) return false;
    return !sekarang.isBefore(a) && !sekarang.isAfter(b.add(Duration(days: abstrakHari)));
  }
}

/// Tautan rapat pertemuan (`program/{pid}/meet/{pertemuanId}`). Terpisah dari pertemuan karena hanya anggota yang membacanya.
class Meet {
  const Meet({required this.id, this.tautan = '', this.diperbarui, this.diperbaruiOleh});

  /// Sama dengan id pertemuan.
  final String id;
  final String tautan;
  final DateTime? diperbarui;
  final String? diperbaruiOleh;

  factory Meet.dariDok(DocumentSnapshot<Json> d) => Meet.dariMap(d.id, d.data());

  factory Meet.dariMap(String id, Object? data) {
    final m = petaDari(data);
    return Meet(id: id, tautan: teksDari(m['tautan']), diperbarui: waktuDari(m['diperbarui']), diperbaruiOleh: teksAtauNull(m['diperbaruiOleh']));
  }

  bool get ada => tautan.isNotEmpty;

  /// Kolom isi yang boleh ditulis fasilitator dan admin; `diperbarui` dan `diperbaruiOleh` ditambahkan repo.
  Json keMap() => {'tautan': tautan};
}

enum JenisMateri {
  tautan(Kontrak.jenisMateriTautan, 'Tautan'),
  berkas(Kontrak.jenisMateriBerkas, 'Berkas'),
  catatan(Kontrak.jenisMateriCatatan, 'Catatan');

  const JenisMateri(this.nilai, this.label);

  final String nilai;
  final String label;

  /// Jenis tidak dikenal dibaca sebagai catatan.
  static JenisMateri dari(Object? v) => values.firstWhere((j) => j.nilai == v, orElse: () => catatan);
}

/// Materi pertemuan (`program/{pid}/materi/{pertemuanId}_{n}`, n 1..20).
class Materi {
  const Materi({
    required this.id,
    required this.pertemuanId,
    this.jenis = JenisMateri.catatan,
    this.judul = '',
    this.url = '',
    this.path = '',
    this.nama = '',
    this.tipe = '',
    this.ukuran = 0,
    this.teks = '',
    this.penulisUid,
    this.dibuat,
    this.diperbarui,
  });

  final String id;
  final String pertemuanId;
  final JenisMateri jenis;
  final String judul;

  /// Jenis tautan.
  final String url;

  /// Jenis berkas: `materi/{pid}/{pertemuanId}/{id}.{ekstensi}`.
  final String path;
  final String nama;

  /// Jenis berkas: tipe MIME.
  final String tipe;

  /// Jenis berkas: byte.
  final int ukuran;

  /// Jenis catatan: Markdown.
  final String teks;

  /// Null setelah penulis menghapus akunnya; isi tetap.
  final String? penulisUid;
  final DateTime? dibuat;
  final DateTime? diperbarui;

  static String buatId(String pertemuanId, int n) => '${pertemuanId}_$n';

  /// Nomor urut dari akhiran id (`A_pu_1_3` menjadi 3), atau null.
  static int? nomorDariId(String id) {
    final i = id.lastIndexOf('_');
    return i < 0 ? null : int.tryParse(id.substring(i + 1));
  }

  factory Materi.dariDok(DocumentSnapshot<Json> d) => Materi.dariMap(d.id, d.data());

  factory Materi.dariMap(String id, Object? data) {
    final m = petaDari(data);
    final i = id.lastIndexOf('_');
    return Materi(
      id: id,
      pertemuanId: teksDari(m['pertemuanId'], i < 0 ? '' : id.substring(0, i)),
      jenis: JenisMateri.dari(m['jenis']),
      judul: teksDari(m['judul']),
      url: teksDari(m['url']),
      path: teksDari(m['path']),
      nama: teksDari(m['nama']),
      tipe: teksDari(m['tipe']),
      ukuran: intDari(m['ukuran']),
      teks: teksDari(m['teks']),
      penulisUid: teksAtauNull(m['penulisUid']),
      dibuat: waktuDari(m['dibuat']),
      diperbarui: waktuDari(m['diperbarui']),
    );
  }

  int? get nomor => nomorDariId(id);

  /// Kolom isi yang dikirim saat membuat atau mengubah materi, sesuai jenisnya (rules menolak kunci lain).
  /// `penulisUid`, `dibuat`, dan `diperbarui` ditambahkan repo.
  Json keMap() => {
    'pertemuanId': pertemuanId,
    'jenis': jenis.nilai,
    'judul': judul,
    ...switch (jenis) {
      JenisMateri.tautan => {'url': url},
      JenisMateri.berkas => {'path': path, 'nama': nama, 'tipe': tipe, 'ukuran': ukuran},
      JenisMateri.catatan => {'teks': teks},
    },
  };
}

/// Urutan materi di semua layar: menurut `dibuat` (yang belum punya waktu server paling akhir), lalu nomor. Bukan menurut nomor
/// saja: nomor materi yang dihapus dipakai lagi oleh materi berikutnya.
List<Materi> urutkanMateri(List<Materi> daftar) {
  final salinan = [...daftar];
  salinan.sort((a, b) {
    final da = a.dibuat;
    final db = b.dibuat;
    if (da != null && db != null) {
      final c = da.compareTo(db);
      if (c != 0) return c;
    } else if (da != null) {
      return -1;
    } else if (db != null) {
      return 1;
    }
    return (a.nomor ?? 0).compareTo(b.nomor ?? 0);
  });
  return salinan;
}
