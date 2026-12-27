import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_kelas.dart';
import '../../data/model.dart' show Json;
import '../../util/bimbel/tautan.dart';
import '../../util/bimbel/validasi.dart' show hitungKarakterTeks, normalTeksPanjang;
import '../batas_tulis.dart';
import 'galat_bimbel.dart';
import 'pelaksana_kueri.dart';

// Penulis materi pertemuan oleh tentor (kontrak bagian 4.8 dan 4.15, firestore.rules `materi`, storage.rules `materi`).
//
// Semua tulisan memakai kunci persis yang diizinkan rules: buat = kolom isi sesuai jenis + `pertemuanId`, `jenis`, `judul`,
// `penulisUid`, `dibuat`, `diperbarui` (kedua waktu `FieldValue.serverTimestamp()`); ubah = hanya kolom isi dan `diperbarui`.
// Id dokumen `{pertemuanId}_{n}` (n 1..20), berkas Storage `materi/{pid}/{pertemuanId}/{id}.{ekstensi}` dengan `contentType`
// benar dan metadata `pemilik` = uid.

/// Berkas hasil pilihan pengguna. [data] null bila berkas terlalu besar sehingga isinya tidak dibaca ([ukuran] tetap terisi).
class BerkasPilihan {
  const BerkasPilihan({required this.nama, required this.ukuran, this.data});

  final String nama;
  final int ukuran;
  final Uint8List? data;
}

/// Pembatal unggahan: layar memanggil [batalkan]; penulis memasang aksinya lewat [pasang], atau menunggu [saatBatal].
class TokenBatal {
  bool _batal = false;
  void Function()? _aksi;
  final Completer<void> _saatBatal = Completer<void>();

  bool get dibatalkan => _batal;

  /// Selesai begitu dibatalkan. Untuk pekerjaan yang tidak punya pembatal sendiri.
  Future<void> get saatBatal => _saatBatal.future;

  /// Dipanggil penulis untuk menghubungkan pembatalan dengan unggahan yang sedang berjalan.
  void pasang(void Function() aksi) {
    _aksi = aksi;
    if (_batal) aksi();
  }

  void batalkan() {
    _batal = true;
    if (!_saatBatal.isCompleted) _saatBatal.complete();
    _aksi?.call();
  }
}

/// Jenis berkas yang diizinkan Storage (`contentType` di storage.rules) menurut ekstensi huruf kecil.
const Map<String, String> tipePerEkstensiMateri = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'txt': 'text/plain',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
};

/// Ekstensi huruf kecil dari [nama] (tanpa titik), atau null bila tidak ada atau tidak sesuai `[a-z0-9]{1,8}`.
String? ekstensiBerkas(String nama) {
  final i = nama.lastIndexOf('.');
  if (i < 0 || i == nama.length - 1) return null;
  final e = nama.substring(i + 1).toLowerCase();
  return RegExp(r'^[a-z0-9]{1,8}$').hasMatch(e) ? e : null;
}

/// `contentType` untuk [nama], atau null bila jenis berkas tidak diizinkan.
String? tipeBerkasMateri(String nama) {
  final e = ekstensiBerkas(nama);
  return e == null ? null : tipePerEkstensiMateri[e];
}

/// Nama berkas yang disimpan di kolom `nama` (maksimal 200 karakter, ekstensi dipertahankan).
String namaBerkasAman(String nama) {
  final bersih = nama.replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), '').trim();
  if (bersih.length <= Kontrak.batasMateriNamaMaks) return bersih;
  final e = ekstensiBerkas(bersih);
  final akhiran = e == null ? '' : '.$e';
  return bersih.substring(0, Kontrak.batasMateriNamaMaks - akhiran.length) + akhiran;
}

/// Pesan galat untuk judul materi, atau null bila sah (1..120 karakter setelah dirapikan, tanpa tautan rapat).
String? pesanJudulMateri(String? v) {
  final j = (v ?? '').trim();
  if (j.isEmpty) return 'Judul belum diisi.';
  if (j.length > Kontrak.batasMateriJudulMaks) return 'Judul terlalu panjang (maksimal ${Kontrak.batasMateriJudulMaks} karakter).';
  if (!bukanTautanRapat(j)) return 'Judul tidak boleh memuat tautan rapat (Meet atau Zoom).';
  return null;
}

/// Pesan galat untuk tautan materi, atau null bila sah (https, tanpa kredensial, maksimal 500 karakter, bukan tautan rapat).
String? pesanTautanMateri(String? v) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return 'Tautan belum diisi.';
  if (t.length > Kontrak.batasMateriUrlMaks) return 'Tautan terlalu panjang (maksimal ${Kontrak.batasMateriUrlMaks} karakter).';
  if (!bukanTautanRapat(t)) return 'Tautan rapat (Meet atau Zoom) tidak bisa dijadikan materi. Tautan rapat dibagikan fasilitator.';
  if (!tautanMateriValid(t)) return 'Tautan harus diawali https:// dan berupa alamat situs yang lengkap, misalnya https://contoh.id/materi.';
  return null;
}

/// Pesan galat untuk catatan Markdown, atau null bila sah (1..5000 karakter, tanpa tautan rapat).
String? pesanCatatanMateri(String? v) {
  final t = normalTeksPanjang(v ?? '');
  if (t.isEmpty) return 'Catatan belum diisi.';
  if (hitungKarakterTeks(t) > Kontrak.batasMateriTeksMaks) return 'Catatan terlalu panjang (maksimal ${Kontrak.batasMateriTeksMaks} karakter).';
  if (!bukanTautanRapat(t)) return 'Catatan tidak boleh memuat tautan rapat (Meet atau Zoom). Tautan rapat dibagikan fasilitator.';
  return null;
}

/// Pesan galat untuk berkas pilihan, atau null bila sah (jenis diizinkan dan paling besar 20 MiB).
String? pesanBerkasMateri(BerkasPilihan? b) {
  if (b == null) return 'Pilih berkas dulu.';
  if (b.ukuran > Kontrak.batasMateriUkuranMaksByte) return 'Ukuran berkas maksimal 20 MB.';
  if (b.ukuran <= 0 || (b.data != null && b.data!.isEmpty)) return 'Berkas kosong.';
  if (tipeBerkasMateri(b.nama) == null) return 'Jenis berkas tidak diizinkan. Pilih PDF, gambar (JPG, PNG, WEBP), teks (TXT), Word, PowerPoint, atau Excel.';
  return null;
}

/// Kunci dokumen materi persis seperti `materiValid` di firestore.rules, per jenis (dipakai tes untuk membandingkan dengan rules).
abstract final class KunciMateri {
  static const Set<String> umum = {'pertemuanId', 'jenis', 'judul', 'penulisUid', 'dibuat', 'diperbarui'};
  static const Set<String> tautan = {...umum, 'url'};
  static const Set<String> berkas = {...umum, 'path', 'nama', 'tipe', 'ukuran'};
  static const Set<String> catatan = {...umum, 'teks'};

  /// Kolom yang boleh berubah pada update (`affectedKeys().hasOnly` di rules).
  static const Set<String> ubah = {'jenis', 'judul', 'url', 'path', 'nama', 'tipe', 'ukuran', 'teks', 'diperbarui'};
}

/// Pembangun dokumen (murni, kecuali `FieldValue.serverTimestamp()`).
abstract final class DokumenMateri {
  static Json tautan({required String pertemuanId, required String judul, required String url, required String uid}) => {
    'pertemuanId': pertemuanId,
    'jenis': Kontrak.jenisMateriTautan,
    'judul': judul,
    'url': url,
    'penulisUid': uid,
    'dibuat': FieldValue.serverTimestamp(),
    'diperbarui': FieldValue.serverTimestamp(),
  };

  static Json catatan({required String pertemuanId, required String judul, required String teks, required String uid}) => {
    'pertemuanId': pertemuanId,
    'jenis': Kontrak.jenisMateriCatatan,
    'judul': judul,
    'teks': teks,
    'penulisUid': uid,
    'dibuat': FieldValue.serverTimestamp(),
    'diperbarui': FieldValue.serverTimestamp(),
  };

  static Json berkas({
    required String pertemuanId,
    required String judul,
    required String path,
    required String nama,
    required String tipe,
    required int ukuran,
    required String uid,
  }) => {
    'pertemuanId': pertemuanId,
    'jenis': Kontrak.jenisMateriBerkas,
    'judul': judul,
    'path': path,
    'nama': nama,
    'tipe': tipe,
    'ukuran': ukuran,
    'penulisUid': uid,
    'dibuat': FieldValue.serverTimestamp(),
    'diperbarui': FieldValue.serverTimestamp(),
  };

  /// Isi pembaruan: hanya kolom isi sesuai jenis dan `diperbarui`.
  static Json ubah({required JenisMateri jenis, required String judul, String? url, String? teks}) => {
    'judul': judul,
    ...switch (jenis) {
      JenisMateri.tautan => {'url': url},
      JenisMateri.catatan => {'teks': teks},
      JenisMateri.berkas => <String, Object?>{},
    },
    'diperbarui': FieldValue.serverTimestamp(),
  };

  /// Jalur Storage berkas materi: `materi/{pid}/{pertemuanId}/{id}.{ekstensi}`.
  static String jalurBerkas(String pid, String pertemuanId, String id, String ekstensi) => '${Kontrak.koleksiMateri}/$pid/$pertemuanId/$id.$ekstensi';
}

/// Lapisan terendah: baca tulis Firestore dan Storage. Dipisah dari [TulisMateriNyata] supaya logika pemilihan nomor,
/// balapan, dan pembersihan teruji tanpa Firebase.
abstract class PenyimpanMateri {
  /// Buat dokumen baru (ditolak bila id sudah ada, karena rules memperlakukannya sebagai ubah).
  Future<void> buat(String pid, String id, Json data);

  Future<void> perbarui(String pid, String id, Json data);

  Future<void> hapusDokumen(String pid, String id);

  /// Dokumen materi, atau null bila tidak ada.
  Future<Materi?> ambil(String pid, String id);

  /// Unggah [data] ke [path] dengan `contentType` [tipe] dan metadata `pemilik` = [uid]. [kemajuan] dipanggil 0..1.
  Future<void> unggah(String path, Uint8List data, {required String tipe, required String uid, void Function(double)? kemajuan, TokenBatal? batal});

  Future<void> hapusBerkas(String path);

  Future<String> urlUnduh(String path);
}

/// Kemampuan tambahan penyimpan: memeriksa apakah objek Storage di [path] sudah ada (metadata berkas target). Penulis memakainya
/// sebelum mengunggah supaya berkas yang sudah ada (milik orang lain, milik materi lain di tab lain, atau sisa materi yang
/// dihapus) tidak ditimpa atau ditolak diam-diam. Antarmuka terpisah dari [PenyimpanMateri]: penyimpan yang tidak
/// mengimplementasikannya dianggap tidak punya berkas di jalur mana pun, dan penolakan Storage tetap ditangani sebagai balapan.
abstract interface class PemeriksaBerkasMateri {
  /// True bila objek di [path] ada. Galat selain "tidak ditemukan" diteruskan.
  Future<bool> berkasAda(String path);
}

/// Penyimpan nyata di atas Firestore dan Storage.
class PenyimpanMateriFirebase implements PenyimpanMateri, PemeriksaBerkasMateri {
  PenyimpanMateriFirebase(FirebaseFirestore db, this._storage) : _kueri = PelaksanaKueri(db);

  final PelaksanaKueri _kueri;
  final FirebaseStorage _storage;

  static String get _jalurMateri => '${Kontrak.koleksiProgram}/{pid}/${Kontrak.koleksiMateri}';

  DocumentReference<Json> _dok(String pid, String id) => _kueri.dokumen(_jalurMateri, id, {'pid': pid});

  @override
  Future<void> buat(String pid, String id, Json data) => batasiTulis(_dok(pid, id).set(data));

  @override
  Future<void> perbarui(String pid, String id, Json data) => batasiTulis(_dok(pid, id).update(data));

  @override
  Future<void> hapusDokumen(String pid, String id) => batasiTulis(_dok(pid, id).delete());

  @override
  Future<Materi?> ambil(String pid, String id) async {
    final d = await _dok(pid, id).get();
    return d.exists ? Materi.dariDok(d) : null;
  }

  @override
  Future<void> unggah(String path, Uint8List data, {required String tipe, required String uid, void Function(double)? kemajuan, TokenBatal? batal}) async {
    final tugas = _storage.ref(path).putData(data, SettableMetadata(contentType: tipe, customMetadata: {'pemilik': uid}));
    batal?.pasang(() => tugas.cancel());
    final langganan = tugas.snapshotEvents.listen((s) {
      if (s.totalBytes > 0) kemajuan?.call(s.bytesTransferred / s.totalBytes);
    });
    try {
      await tugas;
    } finally {
      await langganan.cancel();
    }
  }

  @override
  Future<void> hapusBerkas(String path) => _storage.ref(path).delete();

  @override
  Future<String> urlUnduh(String path) => _storage.ref(path).getDownloadURL();

  /// Baca metadata objek (storage.rules mengizinkan `get` bagi akun portal sah). Objek yang tidak ada melempar
  /// `object-not-found`, itu berarti jalurnya kosong.
  @override
  Future<bool> berkasAda(String path) async {
    try {
      await _storage.ref(path).getMetadata();
      return true;
    } on FirebaseException catch (e) {
      if (e.plugin == 'firebase_storage' && e.code == 'object-not-found') return false;
      rethrow;
    }
  }
}

/// Antarmuka penulis materi untuk layar tentor. Dipalsukan di tes layar.
abstract class TulisMateri {
  /// Tambah materi tautan; mengembalikan id dokumen. [terpakai] = nomor n yang sudah dipakai di pertemuan itu.
  Future<String> tambahTautan({
    required String programId,
    required String pertemuanId,
    required String uid,
    required Iterable<int> terpakai,
    required String judul,
    required String url,
  });

  /// Tambah catatan Markdown.
  Future<String> tambahCatatan({
    required String programId,
    required String pertemuanId,
    required String uid,
    required Iterable<int> terpakai,
    required String judul,
    required String teks,
  });

  /// Unggah berkas lalu buat dokumennya. [kemajuan] 0..1; [batal] membatalkan unggahan (galat berkode `canceled`).
  Future<String> tambahBerkas({
    required String programId,
    required String pertemuanId,
    required String uid,
    required Iterable<int> terpakai,
    required String judul,
    required String namaBerkas,
    required Uint8List data,
    void Function(double)? kemajuan,
    TokenBatal? batal,
  });

  /// Ubah materi milik sendiri. Tautan: [url]; catatan: [teks]; berkas: hanya [judul].
  Future<void> ubah(String programId, Materi materi, {required String judul, String? url, String? teks});

  /// Hapus berkas Storage bila ada, lalu dokumennya. Berkas yang belum bisa dihapus membiarkan dokumennya, supaya bisa dihapus lagi:
  /// tanpa dokumen tidak ada yang menunjuk ke berkasnya, padahal masih bisa diunduh lewat alamat yang pernah dibuka.
  Future<void> hapus(String programId, Materi materi);

  /// Alamat unduhan sementara untuk berkas materi.
  Future<String> urlUnduh(String path);
}

/// Penulis nyata: memeriksa isian, memilih nomor bebas terkecil, mengulang bila terjadi balapan, dan membersihkan berkas yatim.
class TulisMateriNyata implements TulisMateri {
  TulisMateriNyata(this._simpan);

  final PenyimpanMateri _simpan;

  /// Percobaan menulis paling banyak saat id yang dipilih keburu dipakai orang lain: dokumennya sudah dibuat, atau Storage
  /// menolak unggahan karena jalur berkasnya milik orang lain. Nomor yang jalur berkasnya sudah ada sebelum unggah dilewati
  /// tanpa menghabiskan percobaan (hanya pembacaan metadata).
  static const int percobaanMaks = 3;

  static GalatBimbel _tolak(String pesan) => GalatBimbel(kode: 'invalid-argument', pesan: pesan);

  static const GalatBimbel _galatPenuh = GalatBimbel(
    kode: 'resource-exhausted',
    pesan: 'Satu pertemuan paling banyak ${Kontrak.batasMateriPerPertemuanMaks} materi. Hapus materi lama dulu sebelum menambah.',
  );

  static const GalatBimbel _galatDibatalkan = GalatBimbel(kode: 'canceled', pesan: 'Unggahan dibatalkan.');

  static const GalatBimbel _galatBalapan = GalatBimbel(
    kode: 'aborted',
    pesan: 'Materi lain baru saja ditambahkan bersamaan. Coba tambah lagi sebentar lagi.',
  );

  /// Nomor bebas terkecil 1..20 yang tidak ada di [terpakai], atau null bila penuh.
  static int? nomorBebas(Iterable<int> terpakai) {
    final dipakai = terpakai.toSet();
    for (var n = 1; n <= Kontrak.batasMateriPerPertemuanMaks; n++) {
      if (!dipakai.contains(n)) return n;
    }
    return null;
  }

  static GalatBimbel _galat(Object e) {
    if (e is FirebaseException && e.plugin == 'firebase_storage') {
      return switch (e.code) {
        'canceled' => _galatDibatalkan,
        'unauthorized' || 'unauthenticated' => const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak boleh mengunggah berkas ke pertemuan ini.'),
        'quota-exceeded' => const GalatBimbel(kode: 'resource-exhausted', pesan: 'Penyimpanan penuh. Hubungi panitia.'),
        'retry-limit-exceeded' || 'unknown' => const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau),
        _ => GalatBimbel.dari(e),
      };
    }
    return GalatBimbel.dari(e);
  }

  /// Storage menolak unggahan karena pemilik berkas di jalur itu orang lain (`storage.rules`: menimpa hanya boleh bagi
  /// pemilik metadata `pemilik`). Pada materi berarti nomor itu dipegang tentor lain, atau tidak boleh sama sekali.
  static bool _ditolakIzinStorage(Object e) => e is FirebaseException && e.plugin == 'firebase_storage' && e.code == 'unauthorized';

  /// SDK Storage mencoba ulang pembacaan metadata selama dua menit saat luring, tanpa kabar.
  static const Duration _batasPeriksa = Duration(seconds: 15);

  static Future<bool> _periksa(PemeriksaBerkasMateri pemeriksa, String path) => pemeriksa
      .berkasAda(path)
      .timeout(_batasPeriksa, onTimeout: () => throw const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));

  /// Apakah jalur Storage [path] sudah berisi berkas. Penyimpan yang tidak bisa memeriksa dianggap tidak berisi.
  Future<bool> _berkasAda(String path) async {
    if (_simpan case final PemeriksaBerkasMateri pemeriksa) return _periksa(pemeriksa, path);
    return false;
  }

  /// Apakah berkas yang gagal dihapus masih ada. Penolakan Storage saja tidak cukup: tentor yang menghapus berkas yang sudah tidak ada
  /// ditolak dengan `unauthorized`, karena pemiliknya tidak terbaca lagi. Yang tidak bisa dipastikan dianggap masih ada.
  Future<bool> _berkasMasihAda(String path) async {
    if (_simpan case final PemeriksaBerkasMateri pemeriksa) {
      try {
        return await _periksa(pemeriksa, path);
      } catch (_) {
        return true;
      }
    }
    return true;
  }

  /// Hapus berkas [path]; true bila sesudahnya berkas itu pasti tidak ada.
  Future<bool> _berkasTerhapus(String path) async {
    try {
      await _simpan.hapusBerkas(path);
      return true;
    } catch (_) {
      return !await _berkasMasihAda(path);
    }
  }

  /// [kerja], atau galat `canceled` begitu [batal] dibatalkan lebih dulu.
  static Future<T> _sampaiBatal<T>(Future<T> kerja, TokenBatal? batal) =>
      batal == null ? kerja : Future.any([kerja, batal.saatBatal.then((_) => throw _galatDibatalkan)]);

  /// Nomor bebas terkecil (dari dokumen) yang berkasnya juga belum ada di Storage, atau null bila penuh. Nomor yang berkasnya
  /// sudah ada ikut dimasukkan ke [dipakai]: mengunggah ke sana menimpa berkas tab lain atau ditolak Storage.
  Future<int?> _pilihNomor(Set<int> dipakai, String pertemuanId, Future<bool> Function(String id)? berkasTerisi, TokenBatal? batal) async {
    while (true) {
      final n = nomorBebas(dipakai);
      if (n == null || berkasTerisi == null) return n;
      if (!await _jalankan(() => _sampaiBatal(berkasTerisi(Materi.buatId(pertemuanId, n)), batal))) return n;
      dipakai.add(n);
    }
  }

  /// Satu putaran tambah: pilih nomor, siapkan isi (mungkin mengunggah), buat dokumen; ulangi bila nomor keburu dipakai.
  /// [berkasTerisi] (materi berkas) memeriksa jalur Storage sebuah id sebelum unggah. Unggahan yang ditolak Storage dengan
  /// `unauthorized` diperlakukan sebagai balapan juga: nomor itu ditandai terpakai dan nomor berikutnya dicoba. Bila semua
  /// percobaan gagal, yang dilempar adalah galat percobaan terakhir.
  Future<String> _tambah({
    required String programId,
    required String pertemuanId,
    required Iterable<int> terpakai,
    required Future<({Json data, String? path})> Function(String id) siapkan,
    Future<void> Function(String path)? bersihkan,
    Future<bool> Function(String id)? berkasTerisi,
    TokenBatal? batal,
  }) async {
    final dipakai = terpakai.toSet();
    if (nomorBebas(dipakai) == null) throw _galatPenuh;
    var galatAkhir = _galatBalapan;
    for (var percobaan = 0; percobaan < percobaanMaks; percobaan++) {
      final n = await _pilihNomor(dipakai, pertemuanId, berkasTerisi, batal);
      if (n == null) throw _galatPenuh;
      final id = Materi.buatId(pertemuanId, n);
      final ({Json data, String? path}) isi;
      try {
        isi = await siapkan(id);
      } catch (e) {
        if (!_ditolakIzinStorage(e)) throw _galat(e);
        // Berkasnya milik orang lain: tidak ada yang perlu dibersihkan (itu bukan berkas kita), coba nomor berikutnya.
        galatAkhir = _galat(e);
        dipakai.add(n);
        continue;
      }
      try {
        await _simpan.buat(programId, id, isi.data);
        return id;
      } catch (e) {
        // Masih diantre: bukan ditolak dan bukan balapan. Berkasnya jangan dibuang, nomor lain jangan dicoba.
        if (e is GalatTertunda) rethrow;
        Materi? ada;
        try {
          ada = await _simpan.ambil(programId, id);
        } catch (_) {
          ada = null;
        }
        final path = isi.path;
        if (ada == null) {
          // Bukan balapan: tulisan ditolak. Berkas yang sudah terunggah dibuang.
          if (path != null && bersihkan != null) await _tanpaGalat(() => bersihkan(path));
          throw _galat(e);
        }
        // Balapan: nomor ini keburu dipakai. Berkas kita dibuang kecuali dokumen itu menunjuk jalur yang sama.
        if (path != null && bersihkan != null && ada.path != path) await _tanpaGalat(() => bersihkan(path));
        galatAkhir = _galatBalapan;
        dipakai.add(n);
      }
    }
    throw galatAkhir;
  }

  static Future<T> _jalankan<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw _galat(e);
    }
  }

  static Future<void> _tanpaGalat(Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {}
  }

  @override
  Future<String> tambahTautan({
    required String programId,
    required String pertemuanId,
    required String uid,
    required Iterable<int> terpakai,
    required String judul,
    required String url,
  }) async {
    final j = judul.trim();
    final u = url.trim();
    final salah = pesanJudulMateri(j) ?? pesanTautanMateri(u);
    if (salah != null) throw _tolak(salah);
    return _tambah(
      programId: programId,
      pertemuanId: pertemuanId,
      terpakai: terpakai,
      siapkan: (id) async => (data: DokumenMateri.tautan(pertemuanId: pertemuanId, judul: j, url: u, uid: uid), path: null),
    );
  }

  @override
  Future<String> tambahCatatan({
    required String programId,
    required String pertemuanId,
    required String uid,
    required Iterable<int> terpakai,
    required String judul,
    required String teks,
  }) async {
    final j = judul.trim();
    final t = normalTeksPanjang(teks);
    final salah = pesanJudulMateri(j) ?? pesanCatatanMateri(t);
    if (salah != null) throw _tolak(salah);
    return _tambah(
      programId: programId,
      pertemuanId: pertemuanId,
      terpakai: terpakai,
      siapkan: (id) async => (data: DokumenMateri.catatan(pertemuanId: pertemuanId, judul: j, teks: t, uid: uid), path: null),
    );
  }

  @override
  Future<String> tambahBerkas({
    required String programId,
    required String pertemuanId,
    required String uid,
    required Iterable<int> terpakai,
    required String judul,
    required String namaBerkas,
    required Uint8List data,
    void Function(double)? kemajuan,
    TokenBatal? batal,
  }) async {
    final j = judul.trim();
    final berkas = BerkasPilihan(nama: namaBerkas, ukuran: data.length, data: data);
    final salah = pesanJudulMateri(j) ?? pesanBerkasMateri(berkas);
    if (salah != null) throw _tolak(salah);
    final tipe = tipeBerkasMateri(namaBerkas)!;
    final ekstensi = ekstensiBerkas(namaBerkas)!;
    final nama = namaBerkasAman(namaBerkas);
    return _tambah(
      programId: programId,
      pertemuanId: pertemuanId,
      terpakai: terpakai,
      batal: batal,
      bersihkan: _simpan.hapusBerkas,
      berkasTerisi: (id) => _berkasAda(DokumenMateri.jalurBerkas(programId, pertemuanId, id, ekstensi)),
      siapkan: (id) async {
        if (batal?.dibatalkan ?? false) throw _galatDibatalkan;
        final path = DokumenMateri.jalurBerkas(programId, pertemuanId, id, ekstensi);
        await _simpan.unggah(path, data, tipe: tipe, uid: uid, kemajuan: kemajuan, batal: batal);
        return (
          data: DokumenMateri.berkas(pertemuanId: pertemuanId, judul: j, path: path, nama: nama, tipe: tipe, ukuran: data.length, uid: uid),
          path: path,
        );
      },
    );
  }

  @override
  Future<void> ubah(String programId, Materi materi, {required String judul, String? url, String? teks}) async {
    final j = judul.trim();
    String? u;
    String? t;
    var salah = pesanJudulMateri(j);
    switch (materi.jenis) {
      case JenisMateri.tautan:
        u = (url ?? '').trim();
        salah ??= pesanTautanMateri(u);
      case JenisMateri.catatan:
        t = normalTeksPanjang(teks ?? '');
        salah ??= pesanCatatanMateri(t);
      case JenisMateri.berkas:
        break;
    }
    if (salah != null) throw _tolak(salah);
    try {
      await _simpan.perbarui(programId, materi.id, DokumenMateri.ubah(jenis: materi.jenis, judul: j, url: u, teks: t));
    } catch (e) {
      throw _galat(e);
    }
  }

  @override
  Future<void> hapus(String programId, Materi materi) async {
    if (materi.jenis == JenisMateri.berkas && materi.path.isNotEmpty) {
      // Satu batas untuk penghapusan dan pemeriksaannya. Batas ini hanya berhenti menunggu: penghapusannya masih bisa berhasil, jadi
      // pesannya tidak menyebut berkasnya masih ada.
      if (!await _berkasTerhapus(materi.path).timeout(batasTulis, onTimeout: () => false)) {
        throw const GalatBimbel(kode: 'berkas', pesan: 'Penghapusan berkas belum selesai. Periksa koneksi, lalu tekan Hapus lagi.');
      }
    }
    try {
      await _simpan.hapusDokumen(programId, materi.id);
    } catch (e) {
      throw _galat(e);
    }
  }

  @override
  Future<String> urlUnduh(String path) async {
    try {
      return await _simpan.urlUnduh(path);
    } catch (e) {
      throw _galat(e);
    }
  }
}

/// Penulis materi untuk layar tentor. Di-override di tes dengan penulis palsu atau [TulisMateriNyata] di atas penyimpan palsu.
final tulisMateriProvider = Provider<TulisMateri>((ref) => TulisMateriNyata(PenyimpanMateriFirebase(FirebaseFirestore.instance, FirebaseStorage.instance)));
