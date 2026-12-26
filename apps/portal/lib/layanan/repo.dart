import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../data/model.dart';
import '../data/olahan_skor.dart';
import '../util/profil.dart' show perubahanProfil;
import '../util/saring.dart' show bandingNama;
import 'aliran_dokumen.dart';
import 'batas_tulis.dart';
import 'bimbel/tulis_bank.dart' show namaGambarSoal;

/// Kolom profil lama (data wali dan SNBP) yang dihapus setiap menyimpan.
const List<String> kolomProfilLama = ['wali', 'eligibleSnbp', 'nomorSnbp'];

/// Keadaan satu pengerjaan di server: batas waktunya, dan apakah subtesnya sudah dikumpulkan.
typedef KeadaanPengerjaan = ({DateTime batas, bool selesai});

/// Satu kejadian pengawasan di catatan peserta.
typedef CatatanPengawasan = ({String subtesId, String jenis, DateTime waktu});

/// Banyaknya kejadian yang waktunya disimpan per subtes, sama dengan batas di rules. Selebihnya hanya menambah hitungan.
const int maksJejak = 300;

/// Kolom yang ditulis untuk satu kejadian [jenis]. [tercatat]: banyaknya kejadian sebelum ini. Sesudah [maksJejak] waktunya tidak
/// dikirim lagi: rules menolak seluruh tulisannya, termasuk hitungannya.
Json isianPelanggaran(String jenis, {required DateTime waktu, required int tercatat}) => {
  'pelanggaran': FieldValue.increment(1),
  if (tercatat < maksJejak) 'jejak': FieldValue.arrayUnion(['$jenis@${waktu.millisecondsSinceEpoch}']),
};

/// Kejadian di [jejak] satu subtes. Dokumennya ditulis browser peserta, jadi butir yang bentuk atau waktunya tidak sah dilewati
/// tanpa menghalangi yang lain.
List<CatatanPengawasan> uraiJejak(String subtesId, List<Object?> jejak) => [
  for (final butir in jejak)
    if (butir is String)
      if (butir.split('@') case [final jenis, final waktu])
        // Batas atasnya waktu terjauh yang bisa dibuat DateTime.
        if (int.tryParse(waktu) case final ms? when ms >= 0 && ms <= 8640000000000000)
          (subtesId: subtesId, jenis: jenis, waktu: DateTime.fromMillisecondsSinceEpoch(ms)),
];

/// Akses Firestore dan Storage.
class Repo {
  Repo(this._db, this._storage);

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  CollectionReference<Json> get _pengguna => _db.collection('pengguna');
  CollectionReference<Json> get _ujian => _db.collection('ujian');
  CollectionReference<Json> _soal(String ujianId) => _ujian.doc(ujianId).collection('soal');
  CollectionReference<Json> _stimulus(String ujianId) => _ujian.doc(ujianId).collection('stimulus');

  // Pengguna

  Stream<Pengguna?> pantauPengguna(String uid) => pantauDokumen(_pengguna.doc(uid)).map((d) => d.exists ? Pengguna.dariDok(d) : null);

  /// Simpan profil sendiri. [p] dibuat formulir profil; yang ditulis hanya [Pengguna.keSimpan]. [baru] membuat dokumennya
  /// (peran `siswa`); selain itu peran, email, waktu dibuat, dan `adaFoto` tidak disentuh (ditolak rules), dan yang ditulis
  /// hanya yang berbeda dari [sebelum], yaitu profil yang terakhir dilihat formulirnya ([perubahanProfil]). Tanpa [sebelum]
  /// semua kolom ditulis. [catatSetuju]: persetujuannya baru diberikan di simpanan ini, jadi waktunya ikut dicatat.
  Future<void> simpanProfil(Pengguna p, {required bool baru, Pengguna? sebelum, bool catatSetuju = false}) {
    final isi = p.keSimpan();
    final dok = _pengguna.doc(p.uid);
    final waktu = {'diperbarui': FieldValue.serverTimestamp(), if (catatSetuju) 'setujuPada': FieldValue.serverTimestamp()};
    if (baru) return batasiTulis(dok.set({...isi, 'email': p.email, 'peran': 'siswa', 'dibuat': FieldValue.serverTimestamp(), ...waktu}));
    return batasiTulis(dok.update({
      for (final MapEntry(:key, :value) in perubahanProfil(isi, sebelum?.keSimpan() ?? const {}).entries) key: value ?? FieldValue.delete(),
      for (final k in kolomProfilLama) k: FieldValue.delete(),
      ...waktu,
    }));
  }

  /// Semua akun, urut nama ([bandingNama]). Tidak memakai `orderBy`: urutan Firestore menaruh nama yang diketik huruf kecil
  /// sesudah Z. Nama yang sama urut uid, supaya tidak bertukar tempat setiap kali ada akun yang berubah.
  Stream<List<Pengguna>> pantauSemuaPengguna() => pantauKueri(_pengguna).map(
    (s) => s.docs.map(Pengguna.dariDok).toList()
      ..sort((a, b) {
        final c = bandingNama(a.nama, b.nama);
        return c != 0 ? c : a.uid.compareTo(b.uid);
      }),
  );

  Future<void> aturPeran(String uid, Peran peran) =>
      batasiTulis(_pengguna.doc(uid).update({'peran': peran.name, 'diperbarui': FieldValue.serverTimestamp()}));

  // Ujian

  Stream<List<Ujian>> pantauUjianTerbit() => pantauKueri(_ujian.where('status', isEqualTo: 'terbit'))
      .map((s) => s.docs.map(Ujian.dariDok).toList()..sort((a, b) => b.buka.compareTo(a.buka)));

  Stream<List<Ujian>> pantauSemuaUjian() =>
      pantauKueri(_ujian).map((s) => s.docs.map(Ujian.dariDok).toList()..sort((a, b) => b.buka.compareTo(a.buka)));

  Stream<Ujian?> pantauUjian(String id) => pantauDokumen(_ujian.doc(id)).map((d) => d.exists ? Ujian.dariDok(d) : null);

  /// Pratinjau skor (hanya admin yang boleh membaca); null bila skor belum pernah dihitung dengan metode IRT.
  Stream<OlahanSkor?> pantauOlahanSkor(String ujianId) =>
      pantauDokumen(_ujian.doc(ujianId).collection('olahan').doc('skor')).map((d) => d.exists ? OlahanSkor.dariMap(d.data()) : null);

  Future<String> buatUjian({
    required String judul,
    required List<Subtes> subtes,
    required DateTime buka,
    required DateTime tutup,
    required String uid,
    PengaturanUjian pengaturan = const PengaturanUjian(acakOpsi: true),
  }) async {
    final data = {
      'judul': judul,
      'deskripsi': '',
      'status': 'draf',
      'buka': Timestamp.fromDate(buka),
      'tutup': Timestamp.fromDate(tutup),
      'subtes': subtes.map((s) => s.keMap()).toList(),
      'pengaturan': pengaturan.keMap(),
      'jumlahSoal': {for (final s in subtes) s.id: 0},
      'dibuatOleh': uid,
      'dibuat': FieldValue.serverTimestamp(),
      'diperbarui': FieldValue.serverTimestamp(),
    };
    return (await batasiTulis(_ujian.add(data))).id;
  }

  Future<void> perbaruiUjian(String id, Json data) => batasiTulis(_ujian.doc(id).update({...data, 'diperbarui': FieldValue.serverTimestamp()}));

  Future<void> simpanSubtes(String id, List<Subtes> subtes) => perbaruiUjian(id, {'subtes': subtes.map((s) => s.keMap()).toList()});

  /// Hapus satu subtes beserta bacaannya. [sisa] daftar subtes tanpa subtes itu. Satu batch: tidak ada bacaan yang tertinggal tanpa
  /// subtes, dan tidak ada yang hilang bila penghapusannya gagal.
  Future<void> hapusSubtes(String ujianId, List<Subtes> sisa, List<String> idBacaan) async {
    final batch = _db.batch();
    for (final id in idBacaan) {
      batch.delete(_stimulus(ujianId).doc(id));
    }
    batch.update(_ujian.doc(ujianId), {'subtes': sisa.map((s) => s.keMap()).toList(), 'diperbarui': FieldValue.serverTimestamp()});
    await batasiTulis(batch.commit());
  }

  /// Sudah ada peserta yang mulai mengerjakan. Percobaan admin tidak dihitung. Saat luring melempar galat, bukan menjawab "belum".
  Future<bool> adaPeserta(String ujianId) async => dokumenServer(
    await _db.collection('sesi').where('ujianId', isEqualTo: ujianId).where('uji', isEqualTo: false).limit(1).get(),
  ).isNotEmpty;

  // Soal dan stimulus

  Stream<List<Soal>> pantauSoal(String ujianId) =>
      pantauKueri(_soal(ujianId)).map((s) => s.docs.map(Soal.dariDok).toList()..sort((a, b) => a.urutan.compareTo(b.urutan)));

  Future<Soal?> ambilSoal(String ujianId, String soalId) async {
    final d = await _soal(ujianId).doc(soalId).get();
    return d.exists ? Soal.dariDok(d) : null;
  }

  /// Soal tanpa id dibuat; yang sudah ada diperbarui ([Soal.keMapUbah]). Soal yang keburu dihapus ditolak dengan `not-found`, tidak
  /// dihidupkan lagi.
  Future<String> simpanSoal(String ujianId, Soal soal) {
    final dok = soal.id.isEmpty ? _soal(ujianId).doc() : _soal(ujianId).doc(soal.id);
    final tulisan = soal.id.isEmpty ? dok.set(soal.keMap()) : dok.update(soal.keMapUbah());
    return batasiTulis(tulisan.then((_) => _hitungUlangSoal(ujianId)).then((_) => dok.id));
  }

  Future<void> hapusSoal(String ujianId, String soalId) => batasiTulis(
    _soal(ujianId).doc(soalId).delete().then((_) {
      unawaited(_cabutPemakaian(ujianId, soalId));
      return _hitungUlangSoal(ujianId);
    }),
  );

  /// Soal `b-{id}` disalin dari bank soal, yang mencatat tryout pemakainya di `dipakaiDi`. Cabut catatannya saat soal dihapus
  /// dari tryout (A-188). Soal sudah terhapus di titik ini, jadi pemanggil tidak menunggu dan kegagalan tidak dilaporkan: butir
  /// banknya mungkin sudah tidak ada. Catatan yang tertinggal disembunyikan di "Dipakai di" dan diabaikan saat menyalin.
  Future<void> _cabutPemakaian(String ujianId, String soalId) async {
    if (!soalId.startsWith('b-')) return;
    try {
      await batasiTulis(
        _db.collection('bank_soal').doc(soalId.substring(2)).update({
          'dipakaiDi': FieldValue.arrayRemove([
            {'ujianId': ujianId, 'soalId': soalId},
          ]),
        }),
      );
    } catch (_) {}
  }

  /// Simpan urutan baru (1, 2, 3, ...) untuk daftar soal satu subtes.
  Future<void> aturUrutanSoal(String ujianId, List<Soal> terurut) async {
    final batch = _db.batch();
    for (var i = 0; i < terurut.length; i++) {
      batch.update(_soal(ujianId).doc(terurut[i].id), {'urutan': i + 1});
    }
    await batasiTulis(batch.commit());
  }

  /// Samakan `jumlahSoal` dengan soal yang ada. Dirangkai SESUDAH tulisan soalnya di dalam batas waktu yang sama, jadi tetap
  /// berjalan bila tulisannya tertunda. Kegagalannya tidak dilaporkan: soalnya sudah tersimpan, dan orang yang membaca "Gagal
  /// menyimpan" menyimpannya sekali lagi sebagai soal kedua. Hitungannya dibetulkan perubahan soal berikutnya.
  Future<void> _hitungUlangSoal(String ujianId) async {
    try {
      final snap = await _soal(ujianId).get();
      final jumlah = <String, int>{};
      for (final d in snap.docs) {
        final subtes = d.data()['subtesId'] as String? ?? '';
        jumlah[subtes] = (jumlah[subtes] ?? 0) + 1;
      }
      await _ujian.doc(ujianId).update({'jumlahSoal': jumlah});
    } catch (_) {}
  }

  Stream<List<Stimulus>> pantauStimulus(String ujianId) =>
      pantauKueri(_stimulus(ujianId)).map((s) => s.docs.map(Stimulus.dariDok).toList()..sort((a, b) => a.judul.compareTo(b.judul)));

  Future<String> simpanStimulus(String ujianId, Stimulus s) {
    final dok = s.id.isEmpty ? _stimulus(ujianId).doc() : _stimulus(ujianId).doc(s.id);
    return batasiTulis(dok.set(s.keMap()).then((_) => dok.id));
  }

  Future<void> hapusStimulus(String ujianId, String id) => batasiTulis(_stimulus(ujianId).doc(id).delete());

  // Sesi dan jawaban

  Stream<List<Sesi>> pantauSesiSaya(String uid) =>
      pantauKueri(_db.collection('sesi').where('uid', isEqualTo: uid)).map((s) => s.docs.map(Sesi.dariDok).toList());

  Stream<List<Sesi>> pantauSesiUjian(String ujianId) => pantauKueri(_db.collection('sesi').where('ujianId', isEqualTo: ujianId))
      .map((s) => s.docs.map(Sesi.dariDok).where((s) => !s.uji).toList());

  DocumentReference<Json> _pengerjaan(String ujianId, String uid, String subtesId) => _db.doc('sesi/${ujianId}_$uid/pengerjaan/$subtesId');

  /// Pantau satu pengerjaan, supaya tambahan waktu dari admin langsung berlaku dan subtes yang dikumpulkan dari tab atau perangkat
  /// lain diketahui di sini. `null` berarti admin menghapus pengerjaan ini untuk diulang dari awal.
  ///
  /// Data dari cache diabaikan, karena bisa berisi batas lama dari kunjungan sebelumnya. Bila isi dari server ternyata sama dengan
  /// cache, kepastiannya hanya datang sebagai perubahan metadata, jadi perubahan itu diminta juga. Keadaan yang sama tidak disiarkan
  /// ulang, karena setiap jawaban yang tersimpan mengubah dokumen ini.
  Stream<KeadaanPengerjaan?> pantauBatas(String ujianId, String uid, String subtesId) => _pengerjaan(ujianId, uid, subtesId)
      .snapshots(includeMetadataChanges: true)
      .where((d) => !d.metadata.isFromCache)
      .map<KeadaanPengerjaan?>((d) {
        final data = d.data();
        final batas = data?['batas'];
        return batas is Timestamp ? (batas: batas.toDate(), selesai: data?['selesai'] == true) : null;
      })
      .distinct();

  /// Simpan satu jawaban. `null` menghapus jawaban.
  Future<void> simpanJawaban(String ujianId, String uid, String subtesId, String soalId, Object? jawaban) =>
      _pengerjaan(ujianId, uid, subtesId).update({
        FieldPath(['jawaban', soalId]): jawaban ?? FieldValue.delete(),
      });

  Future<void> simpanRagu(String ujianId, String uid, String subtesId, String soalId, bool ragu) =>
      _pengerjaan(ujianId, uid, subtesId).update({
        FieldPath(['ragu', soalId]): ragu ? true : FieldValue.delete(),
      });

  /// Catat satu kejadian pengawasan (pindah tab, salin, ...) pada [waktu] menurut jam server. Hanya bisa bertambah (lihat rules).
  Future<void> catatPelanggaran(String ujianId, String uid, String subtesId, String jenis, {required DateTime waktu, required int tercatat}) =>
      _pengerjaan(ujianId, uid, subtesId).update(isianPelanggaran(jenis, waktu: waktu, tercatat: tercatat));

  /// Rincian catatan pengawasan satu peserta, untuk admin. `penuh`: ada subtes yang kejadiannya lebih banyak daripada yang disimpan.
  /// Saat luring melempar galat, bukan menjawab "tidak ada catatan".
  Future<({List<CatatanPengawasan> catatan, bool penuh})> ambilJejak(String sesiId) async {
    final dokumen = dokumenServer(await _db.collection('sesi/$sesiId/pengerjaan').get());
    final catatan = <CatatanPengawasan>[];
    var penuh = false;
    for (final d in dokumen) {
      final jejak = d.data()['jejak'] as List? ?? const [];
      catatan.addAll(uraiJejak(d.id, jejak));
      penuh = penuh || jejak.length >= maksJejak;
    }
    return (catatan: catatan..sort((a, b) => a.waktu.compareTo(b.waktu)), penuh: penuh);
  }

  // Program, pendaftar, dan jadwal

  CollectionReference<Json> get _program => _db.collection('program');

  Stream<List<Program>> pantauProgramTerbit() => pantauKueri(_program.where('status', isEqualTo: 'terbit'))
      .map((s) => s.docs.map(Program.dariDok).toList()..sort((a, b) => b.buka.compareTo(a.buka)));

  Stream<List<Program>> pantauSemuaProgram() =>
      pantauKueri(_program).map((s) => s.docs.map(Program.dariDok).toList()..sort((a, b) => b.buka.compareTo(a.buka)));

  Stream<Program?> pantauProgram(String id) => pantauDokumen(_program.doc(id)).map((d) => d.exists ? Program.dariDok(d) : null);

  Future<String> buatProgram({required JenisProgram jenis, required String judul, required String uid}) async {
    final buka = DateTime.now();
    final ref = await _program.add({
      'jenis': jenis.name,
      'judul': judul,
      'deskripsi': '',
      'status': 'draf',
      'buka': Timestamp.fromDate(buka),
      'tutup': Timestamp.fromDate(buka.add(const Duration(days: 14))),
      'kuota': 0,
      'seleksi': jenis == JenisProgram.bimbel ? 'manual' : 'otomatis',
      'kelas': jenis == JenisProgram.bimbel ? ['A', 'B'] : <String>[],
      'jumlahPendaftar': 0,
      'waktuAcara': '',
      'tempat': '',
      'dibuatOleh': uid,
      'dibuat': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<void> perbaruiProgram(String id, Json data) => _program.doc(id).update({...data, 'diperbarui': FieldValue.serverTimestamp()});

  Future<void> hapusProgram(String id) async {
    final jadwal = await _program.doc(id).collection('jadwal').get();
    final batch = _db.batch();
    for (final d in jadwal.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_program.doc(id));
    await batasiTulis(batch.commit());
  }

  Stream<List<Pendaftar>> pantauPendaftar(String programId) =>
      pantauKueri(_program.doc(programId).collection('pendaftar')).map((s) => s.docs.map(Pendaftar.dariDok).toList());

  Future<void> aturPendaftar(String programId, String uid, {required StatusPendaftar status, String? kelas, String? catatanAdmin}) =>
      _program.doc(programId).collection('pendaftar').doc(uid).update({
        'status': status.name,
        'kelas': kelas,
        'catatanAdmin': ?catatanAdmin,
        'diperbarui': FieldValue.serverTimestamp(),
      });

  /// Atur banyak pendaftar sekaligus (mis. bagi kelas). Maksimal 500 per batch.
  Future<void> aturBanyakPendaftar(String programId, Map<String, ({StatusPendaftar status, String? kelas})> perubahan) async {
    final entri = perubahan.entries.toList();
    for (var i = 0; i < entri.length; i += 450) {
      final batch = _db.batch();
      for (final e in entri.skip(i).take(450)) {
        batch.update(_program.doc(programId).collection('pendaftar').doc(e.key), {
          'status': e.value.status.name,
          'kelas': e.value.kelas,
          'diperbarui': FieldValue.serverTimestamp(),
        });
      }
      await batasiTulis(batch.commit());
    }
  }

  Stream<List<Pendaftar>> pantauPendaftaranSaya(String uid) =>
      pantauKueri(_db.collectionGroup('pendaftar').where('uid', isEqualTo: uid)).map((s) => s.docs.map(Pendaftar.dariDok).toList());

  Stream<List<Jadwal>> pantauJadwal(String programId) => pantauKueri(_program.doc(programId).collection('jadwal'))
      .map((s) => s.docs.map(Jadwal.dariDok).toList()..sort((a, b) => a.mulai.compareTo(b.mulai)));

  Future<void> simpanJadwal(String programId, Jadwal j) async {
    final koleksi = _program.doc(programId).collection('jadwal');
    if (j.id.isEmpty) {
      await koleksi.add(j.keMap());
    } else {
      await koleksi.doc(j.id).set(j.keMap());
    }
  }

  Future<void> hapusJadwal(String programId, String id) => _program.doc(programId).collection('jadwal').doc(id).delete();

  // Gambar soal

  Future<String> unggahGambar(String ujianId, Uint8List data, String tipe) async {
    final ref = _storage.ref('soal/$ujianId/${namaGambarSoal(tipe)}');
    await ref.putData(data, SettableMetadata(contentType: tipe));
    return ref.getDownloadURL();
  }
}
