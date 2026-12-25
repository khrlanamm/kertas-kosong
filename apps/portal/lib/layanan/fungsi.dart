import 'package:cloud_functions/cloud_functions.dart';

import '../data/model.dart';
import '../data/olahan_skor.dart';
import 'bimbel/galat_bimbel.dart';
import 'panggilan_lambat.dart';

/// Jawaban `kumpulkanSubtes`. Jumlah benar, soal, dan kosong hanya ada bila tryout mengizinkan hasil segera. `belumHabis`: subtes
/// tidak ditutup karena batasnya di server belum lewat, beserta batas dan jam server yang benar.
typedef HasilKumpul = ({bool semuaSelesai, int? benar, int? jumlah, int? kosong, ({DateTime batas, DateTime sekarang})? belumHabis});

class LayananFungsi {
  LayananFungsi(this._f);

  final FirebaseFunctions _f;

  /// Batas waktu klien untuk callable biasa.
  static const Duration batasBiasa = Duration(seconds: 120);

  /// Batas waktu `kumpulkanSubtes`. Lebih pendek dari batas server (60 detik): jawabannya kecil, dan mengirim ulang aman karena
  /// subtes yang sudah selesai dijawab dengan hasil yang tersimpan.
  static const Duration batasKumpul = Duration(seconds: 30);

  /// Batas waktu `hapusAkunSaya`: sama dengan batas server (`timeoutSeconds: 300`, kontrak 8.11). Kaskadenya menelusuri semua
  /// program, slot, soal bank, gambar, dan sesi. Dengan batas klien yang lebih pendek, klien menyerah padahal server masih bekerja.
  static const Duration batasHapusAkun = Duration(seconds: 300);

  /// Batas waktu `hitungSkor` untuk semua aksinya, dan [hapusTryout]: sedikit di atas batas server (300 detik), supaya galat dari
  /// server yang tampil, bukan "server tidak dapat dihubungi" dari klien yang lebih dulu menyerah.
  static const Duration batasSkor = Duration(seconds: 310);

  Future<Map<Object?, Object?>> _panggil(String nama, Map<String, Object?> data, {Duration batas = batasBiasa, bool diam = false}) async {
    final hasil = await pantauPanggilan(() => _f.httpsCallable(nama, options: HttpsCallableOptions(timeout: batas)).call<Object?>(data), diam: diam);
    final d = hasil.data;
    return d is Map ? d : const {};
  }

  /// Mulai atau lanjutkan subtes. [lanjutSaja]: subtes yang belum dimulai ditolak (`failed-precondition`), jadi waktunya tidak
  /// berjalan. Aman diulang: pengerjaan yang sudah ada dikembalikan dengan batas yang sama, jadi [batas] tunggunya boleh pendek.
  /// Halaman pengerjaan punya kalimat menunggunya sendiri.
  Future<DataPengerjaan> mulaiSubtes(
    String ujianId,
    String subtesId, {
    bool lanjutSaja = false,
    Duration batas = const Duration(seconds: 60),
  }) async => DataPengerjaan.dariMap(
    await _panggil('mulaiSubtes', {'ujianId': ujianId, 'subtesId': subtesId, 'lanjutSaja': lanjutSaja}, batas: batas, diam: true),
  );

  /// Kumpulkan subtes. [otomatis]: karena hitung mundur di layar habis, bukan karena tombolnya ditekan; server memeriksanya dengan
  /// jamnya sendiri dan menjawab `belumHabis` bila waktunya ternyata masih ada.
  Future<HasilKumpul> kumpulkanSubtes(String ujianId, String subtesId, {bool otomatis = false}) async {
    final d = await _panggil('kumpulkanSubtes', {'ujianId': ujianId, 'subtesId': subtesId, if (otomatis) 'otomatis': true}, batas: batasKumpul);
    DateTime waktu(String kolom) => DateTime.fromMillisecondsSinceEpoch((d[kolom] as num).round());
    return (
      semuaSelesai: d['semuaSelesai'] == true,
      benar: (d['benar'] as num?)?.round(),
      jumlah: (d['jumlah'] as num?)?.round(),
      kosong: (d['kosong'] as num?)?.round(),
      belumHabis: d['belumHabis'] == true ? (batas: waktu('batas'), sekarang: waktu('sekarang')) : null,
    );
  }

  Future<({List<SoalPembahasan> soal, Map<String, StimulusPeserta> stimulus})> pembahasan(String ujianId) async {
    final d = await _panggil('pembahasan', {'ujianId': ujianId});
    final soal = d['soal'];
    final stimulus = d['stimulus'];
    return (
      soal: soal is List ? soal.map(SoalPembahasan.dariMap).toList() : <SoalPembahasan>[],
      stimulus: stimulus is Map
          ? stimulus.map((k, v) => MapEntry('$k', StimulusPeserta((v as Map)['judul'] as String? ?? '', v['teks'] as String? ?? '')))
          : <String, StimulusPeserta>{},
    );
  }

  /// Daftar atau perbarui pendaftaran. Mengembalikan status: menunggu atau diterima.
  Future<StatusPendaftar> daftarProgram(String programId, Map<String, Object?> data) async {
    final d = await _panggil('daftarProgram', {'programId': programId, 'data': data});
    return StatusPendaftar.dari(d['status']);
  }

  Future<void> batalDaftarProgram(String programId) => _panggil('batalDaftarProgram', {'programId': programId});

  /// Bantu peserta yang mengalami kendala. [menit] tidak dipakai untuk "ulang dari awal". Mengembalikan batas waktu yang baru dan
  /// menit yang benar-benar diberikan: bisa kurang dari [menit] karena terpotong waktu tutup tryout.
  Future<({DateTime? batas, int menit})> aturPengerjaan({
    required String ujianId,
    required String uid,
    required String subtesId,
    required AksiPengerjaan aksi,
    int menit = 0,
  }) async {
    final d = await _panggil('aturPengerjaan', {'ujianId': ujianId, 'uid': uid, 'subtesId': subtesId, 'aksi': aksi.name, 'menit': menit});
    final batas = d['batas'] as num?;
    return (
      batas: batas == null ? null : DateTime.fromMillisecondsSinceEpoch(batas.round()),
      menit: (d['menit'] as num?)?.round() ?? menit,
    );
  }

  /// Hapus tryout yang belum dikerjakan peserta beserta seluruh isinya. Server yang memeriksanya, dan mengulang panggilan ini aman.
  Future<void> hapusTryout(String ujianId) => _panggil('aturPengerjaan', {'ujianId': ujianId, 'aksi': 'hapusTryout'}, batas: batasSkor);

  Future<void> hapusAkunSaya() => _panggil('hapusAkunSaya', {}, batas: batasHapusAkun);

  /// Mengembalikan jumlah pendaftar yang datanya dihapus.
  Future<int> hapusPendaftarProgram(String programId) async {
    final d = await _panggil('hapusPendaftarProgram', {'programId': programId});
    return (d['dihapus'] as num?)?.round() ?? 0;
  }

  Future<Map<Object?, Object?>> _skor(String ujianId, String aksi, [Map<String, Object?> lain = const {}]) =>
      _panggil('hitungSkor', {'ujianId': ujianId, 'aksi': aksi, ...lain}, batas: batasSkor);

  /// Hitung skor semua peserta. `pratinjau` true berarti hasilnya baru ditulis ke pratinjau admin (metode IRT), belum ke peserta.
  Future<({int peserta, bool pratinjau})> hitungSkor(String ujianId) async {
    final d = await _skor(ujianId, 'hitung');
    return (peserta: (d['peserta'] as num?)?.round() ?? 0, pratinjau: d['pratinjau'] == true);
  }

  /// Terbitkan pratinjau [versi] ke peserta. [paksa] wajib bila status pratinjau merah. Mengembalikan jumlah peserta.
  Future<int> terbitkanSkor(String ujianId, String versi, {bool paksa = false}) async {
    final d = await _skor(ujianId, 'terbitkan', {'versi': versi, if (paksa) 'paksa': true});
    return (d['peserta'] as num?)?.round() ?? 0;
  }

  /// Tahan pratinjau [versi] untuk diperiksa developer.
  Future<void> tahanSkor(String ujianId, String versi, String catatan) => _skor(ujianId, 'tahan', {'versi': versi, 'catatan': catatan});

  /// Hapus skor yang sudah terbit dari peserta; jumlah benar tetap. Mengembalikan jumlah peserta.
  Future<int> tarikSkor(String ujianId) async {
    final d = await _skor(ujianId, 'tarik');
    return (d['peserta'] as num?)?.round() ?? 0;
  }

  /// Jawaban semua peserta per soal, tanpa nama, untuk diperiksa di luar portal.
  Future<MatriksSkor> matriksSkor(String ujianId, String versi) async => MatriksSkor.dariMap(await _skor(ujianId, 'matriks', {'versi': versi}));
}

/// Pesan galat untuk ditampilkan ke pengguna. Satu aturan dengan fitur bimbel: [GalatBimbel.dari].
String pesanGalat(Object e) => GalatBimbel.dari(e).pesan;
