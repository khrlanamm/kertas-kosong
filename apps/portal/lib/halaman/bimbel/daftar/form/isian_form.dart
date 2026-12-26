import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_kabar.dart' show BerkasJawaban;
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/teks_persetujuan.dart';
import '../../../../data/model.dart' show Pengguna;
import '../../../../layanan/bimbel/hasil_fungsi.dart' show BerkasKirimKabar;
import '../../../../util/bimbel/kabar.dart' show catatanBerkasDitolak, pesanTeksPanjangKabar, pesanTeksPanjangSingkat, pesanWajibKabar, pesanWajibSingkat;
import '../../../../util/bimbel/validasi.dart';
import '../../../../util/profil.dart';

/// Bagian formulir pendaftaran menurut urutan tampil. Tidak semua tampil untuk tiap peran ([IsianForm.bagianTampil]).
enum BagianForm {
  akun('Data dari profil'),
  staf('Mapel dan pengalaman'),
  pertanyaan('Pertanyaan dari panitia'),
  persetujuan(TeksPersetujuan.judulBagian);

  const BagianForm(this.judul);

  /// Judul bagian, sama dengan judul di kartunya.
  final String judul;
}

/// Satu galat yang tersisa: bagiannya, isian yang salah ([IsianForm.jangkar]), dan pesannya untuk ringkasan.
typedef GalatBagian = ({BagianForm bagian, String kolom, String pesan});

/// Pesan yang sama dengan server.
const String pesanProfilBelumLengkap = 'Lengkapi profil terlebih dahulu.';
const String pesanFotoProfilBelumAda = 'Foto profil belum ada. Unggah di halaman Profil lebih dulu.';
const String pesanSemuaPersetujuan = 'Semua persetujuan wajib dicentang.';
const String pesanIzinOrangTua = 'Persetujuan orang tua atau wali wajib untuk pendaftar di bawah 18 tahun.';
const String pesanKesanggupan = 'Kesanggupan mengikuti program wajib dicentang.';
const String pesanTotalBerkas = 'Total berkas paling besar ${Kontrak.batasPendaftaranBerkasTotalByte ~/ (1024 * 1024)} MB sekali kirim.';

/// Seluruh isian formulir pendaftaran (semua peran dan seminar), validasinya, dan pembentukan data yang dikirim.
/// Layar hanya menampilkan dan memanggil metode di sini. Pesan galat mengikuti server. Setiap perubahan isian memanggil
/// [notifyListeners].
///
/// Data akun dan foto TIDAK diisi dan TIDAK dikirim: server menyalinnya dari profil. Yang dikirim hanya persetujuan, isian
/// staf, jawaban pertanyaan program, dan daftar berkas tersimpan yang dihapus. Draf hanya menyimpan isian teks dan pilihan.
class IsianForm extends ChangeNotifier {
  IsianForm({required this.peran, required this.seminar, required this.sekarang, this.akun});

  final PeranProgram peran;

  /// Pendaftaran seminar: peserta saja, tanpa persetujuan rekaman dan kontrak belajar.
  final bool seminar;

  /// Jam server; dipakai untuk menghitung usia dan kelengkapan profil.
  final DateTime Function() sekarang;

  /// Profil akun (`pengguna/{uid}`). Diperbarui layar setiap kali profil berubah.
  Pengguna? akun;

  /// Pertanyaan program untuk peran ini; diperbarui layar saat program berubah.
  List<Pertanyaan> pertanyaan = const [];

  bool get staf => !seminar && peran.staf;
  bool get peserta => !seminar && !peran.staf;

  // Staf
  final pengalaman = TextEditingController();
  final List<String> pilihanMapel = [];

  // Jawaban pertanyaan program
  final Map<String, TextEditingController> _jawaban = {};

  /// Opsi terpilih per pertanyaan pilihan.
  final Map<String, String> pilihan = {};

  /// Berkas yang baru dipilih (gambar sudah diperkecil); tidak masuk draf.
  final Map<String, BerkasKirimKabar> berkasBaru = {};

  /// Berkas yang sudah tersimpan di server (mode ubah). Tanpa pilihan baru, server mempertahankannya.
  final Map<String, BerkasJawaban> berkasTersimpan = {};

  /// Pertanyaan yang berkas tersimpannya akan dihapus saat disimpan; bisa dibatalkan sebelum itu. Tidak masuk draf.
  final Set<String> hapusBerkas = {};

  /// Pertanyaan yang berkasnya sudah dipilih sebelum formulir ini dibuka ulang. Berkasnya tidak masuk draf, hanya id pertanyaannya.
  final Set<String> berkasHilang = {};

  /// Pilihan berkas yang ditolak (terlalu besar atau jenisnya salah), per pertanyaan.
  final Map<String, String> galatPilihBerkas = {};

  /// Pengganti yang ditolak selagi berkas sebelumnya masih dipakai, per pertanyaan. Tidak menahan kiriman dan tidak masuk draf.
  final Map<String, String> catatanBerkas = {};

  /// Pertanyaan yang gambarnya masih diperkecil; selama belum kosong formulir tidak boleh dikirim.
  final Set<String> gambarDiproses = {};

  // Persetujuan (tidak masuk draf)
  bool setujuData = false;
  bool setujuRekaman = false;
  bool setujuKontrak = false;
  bool setujuTampilTim = false;
  bool izinOrangTua = false;
  bool kesanggupan = false;

  /// Izin tampil di tim pengajar yang sekarang berlaku (`setuju.tampilTim` tersimpan); null bila pendaftaran baru atau bukan staf.
  bool? tampilTimTersimpan;

  final Map<String, GlobalKey> _jangkar = {};
  final Map<TextEditingController, String> _teksTerakhir = {};
  bool _dibuang = false;

  List<TextEditingController> get _semuaTeks => [pengalaman, ..._jawaban.values];

  /// Pasang pendengar perubahan pada semua kolom teks yang ada. Dipanggil sekali setelah isian awal diisi, dan lagi
  /// saat kolom pertanyaan baru dibuat ([_pantau]).
  void mulaiPantau() {
    for (final c in _semuaTeks) {
      _pantau(c);
    }
  }

  void _pantau(TextEditingController c) {
    if (_teksTerakhir.containsKey(c)) return;
    _teksTerakhir[c] = c.text;
    c.addListener(() {
      if (_dibuang || _teksTerakhir[c] == c.text) return;
      _teksTerakhir[c] = c.text;
      notifyListeners();
    });
  }

  /// Kolom jawaban untuk pertanyaan [id]; dibuat saat pertama diminta.
  TextEditingController jawaban(String id) {
    final ada = _jawaban[id];
    if (ada != null) return ada;
    final baru = TextEditingController();
    _jawaban[id] = baru;
    _pantau(baru);
    return baru;
  }

  /// Kunci titik setinggi nol tepat di atas isian [kolom], sasaran gulir saat isian itu salah. Titik, bukan isiannya: pertanyaan
  /// bergambar bisa lebih tinggi dari layar.
  GlobalKey jangkar(String kolom) => _jangkar.putIfAbsent(kolom, GlobalKey.new);

  /// Ubah pilihan non-teks (centang, mapel, opsi, berkas) lalu beri tahu pendengar.
  void ubah(VoidCallback perubahan) {
    perubahan();
    notifyListeners();
  }

  void pilihMapel(String id, bool pilih) {
    ubah(() {
      if (pilih) {
        if (!pilihanMapel.contains(id) && pilihanMapel.length < Kontrak.batasPilihanMapelMaks) pilihanMapel.add(id);
      } else {
        pilihanMapel.remove(id);
      }
    });
  }

  @override
  void dispose() {
    _dibuang = true;
    for (final c in _semuaTeks) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------------------------
  // Profil (hanya dibaca)

  String get nama => akun?.nama ?? '';

  /// Pendaftar di bawah 18 tahun: izin orang tua wajib.
  bool get anak => dibawahUmur(akun?.tanggalLahir, sekarang());

  /// Kolom profil yang masih kurang (`periksaProfil`).
  List<String> get kurangProfil => periksaProfil(akun?.isiProfil, sekarang());

  /// Galat profil dengan pesan server, atau null bila lengkap.
  String? cekProfil() {
    final kurang = kurangProfil;
    if (kurang.isEmpty) return null;
    return kurang.every((k) => k == 'adaFoto') ? pesanFotoProfilBelumAda : pesanProfilBelumLengkap;
  }

  // ---------------------------------------------------------------------------------------------
  // Validasi

  String? cekMapel() {
    if (pilihanMapel.length < Kontrak.batasPilihanMapelMin || pilihanMapel.length > Kontrak.batasPilihanMapelMaks) {
      return 'Pilih ${Kontrak.batasPilihanMapelMin} sampai ${Kontrak.batasPilihanMapelMaks} mapel.';
    }
    return null;
  }

  String? cekPengalaman() =>
      hitungKarakterTeks(pengalaman.text) > Kontrak.batasPengalamanMaks ? 'Pengalaman terlalu panjang (maksimal ${Kontrak.batasPengalamanMaks} karakter).' : null;

  String? cekKesanggupan() => kesanggupan ? null : pesanKesanggupan;

  /// Opsi terpilih yang masih ada di pertanyaan [q].
  String? opsiTerpilih(Pertanyaan q) {
    final id = pilihan[q.id];
    return q.opsi.any((o) => o.id == id) ? id : null;
  }

  /// Berkas tersimpan yang jenisnya masih cocok dengan pertanyaan [q] (server membuang yang tidak cocok).
  BerkasJawaban? tersimpan(Pertanyaan q) {
    final b = berkasTersimpan[q.id];
    if (b == null || !q.jenis.unggahan) return null;
    final cocok = q.jenis == JenisPertanyaanDaftar.gambar ? b.tipe.startsWith('image/') : b.tipe == 'application/pdf';
    return cocok ? b : null;
  }

  /// Masih ada berkas di [berkasHilang] yang belum dipilih lagi. Menandai berkas lamanya untuk dihapus juga sebuah jawaban.
  bool get berkasPerluDipilihLagi =>
      pertanyaan.any((q) => q.jenis.unggahan && berkasHilang.contains(q.id) && berkasBaru[q.id] == null && !hapusBerkas.contains(q.id));

  /// Berkas tersimpan yang tetap dipakai bila tidak ada pilihan baru: [tersimpan] yang tidak ditandai untuk dihapus.
  BerkasJawaban? dipertahankan(Pertanyaan q) => hapusBerkas.contains(q.id) ? null : tersimpan(q);

  void terimaBerkas(Pertanyaan q, BerkasKirimKabar berkas) => ubah(() {
    galatPilihBerkas.remove(q.id);
    catatanBerkas.remove(q.id);
    berkasBaru[q.id] = berkas;
  });

  /// Pilihan berkas untuk [q] ditolak karena [alasan]. Bila masih ada berkas yang sah, itu yang tetap dipakai dan penolakannya hanya
  /// menjadi catatan ([catatanBerkasDitolak]).
  void tolakBerkas(Pertanyaan q, String alasan, {String? nama}) => ubah(() {
    if (berkasBaru[q.id] == null && dipertahankan(q) == null) {
      galatPilihBerkas[q.id] = alasan;
    } else {
      catatanBerkas[q.id] = catatanBerkasDitolak(alasan, nama: nama, benda: q.jenis == JenisPertanyaanDaftar.gambar ? 'Gambar' : 'Berkas');
    }
  });

  /// **Batal pilih**: catatan penolakan dulu, dan berkas yang baru dipilih bila tidak ada catatan.
  void batalBerkas(Pertanyaan q) => ubah(() {
    if (catatanBerkas.remove(q.id) != null) return;
    berkasBaru.remove(q.id);
    galatPilihBerkas.remove(q.id);
    berkasHilang.remove(q.id);
  });

  /// Menyebut nama pertanyaannya: untuk ringkasan di atas tombol dan untuk pembaca layar (dibacakan `Form.validate()`).
  String? cekJawaban(Pertanyaan q) => _periksaJawaban(q, wajib: pesanWajibKabar(q.label), panjang: pesanTeksPanjangKabar(q.label, q.maksTeks));

  /// Galat yang sama untuk ditulis tepat di bawah isiannya.
  String? cekJawabanSingkat(Pertanyaan q) => _periksaJawaban(q, wajib: pesanWajibSingkat, panjang: pesanTeksPanjangSingkat(q.maksTeks));

  String? _periksaJawaban(Pertanyaan q, {required String wajib, required String panjang}) {
    final galatPilih = galatPilihBerkas[q.id];
    if (galatPilih != null) return galatPilih;
    switch (q.jenis) {
      case JenisPertanyaanDaftar.teks:
        final teks = normalTeksPanjang(jawaban(q.id).text);
        if (teks.isEmpty) return q.wajib ? wajib : null;
        return teks.length > q.maksTeks ? panjang : null;
      case JenisPertanyaanDaftar.pilihan:
        return q.wajib && opsiTerpilih(q) == null ? wajib : null;
      case JenisPertanyaanDaftar.gambar || JenisPertanyaanDaftar.berkas:
        return q.wajib && berkasBaru[q.id] == null && dipertahankan(q) == null ? wajib : null;
    }
  }

  /// Total berkas baru melewati batas sekali kirim.
  String? cekTotalBerkas() =>
      buatBerkas().values.fold<int>(0, (n, b) => n + b.bytes.length) > Kontrak.batasPendaftaranBerkasTotalByte ? pesanTotalBerkas : null;

  String? cekSetujuUmum() => setujuData && (seminar || setujuRekaman) && (!peserta || setujuKontrak) ? null : pesanSemuaPersetujuan;

  String? cekIzinOrangTua() => anak && !izinOrangTua ? pesanIzinOrangTua : null;

  /// Semua persetujuan yang wajib sudah dicentang.
  bool get persetujuanLengkap => cekSetujuUmum() == null && (!staf || kesanggupan) && cekIzinOrangTua() == null;

  /// Bagian formulir yang tampil untuk peran ini, menurut urutan di layar. Nomor "Bagian n dari N" dihitung dari daftar ini.
  List<BagianForm> get bagianTampil => [
    BagianForm.akun,
    if (staf) BagianForm.staf,
    if (pertanyaan.isNotEmpty) BagianForm.pertanyaan,
    BagianForm.persetujuan,
  ];

  /// Semua galat yang tersisa beserta bagian dan isiannya, menurut urutan tampil di layar. Dipakai ringkasan di atas tombol
  /// kirim (tiap baris melompat ke isiannya) dan indeks bagian di layar lebar.
  List<GalatBagian> ringkasanGalatPerBagian() {
    // Satu galat untuk beberapa kotak: yang ditunjuk kotak pertama yang belum dicentang.
    final kotakUmum = !setujuData ? 'setuju-data' : (!seminar && !setujuRekaman ? 'setuju-rekaman' : 'setuju-kontrak');
    final g = <(BagianForm, String, String?)>[
      (BagianForm.akun, 'akun', cekProfil()),
      if (staf) ...[
        (BagianForm.staf, 'mapel', cekMapel()),
        (BagianForm.staf, 'pengalaman', cekPengalaman()),
      ],
      for (final q in pertanyaan) (BagianForm.pertanyaan, 'tanya/${q.id}', cekJawaban(q)),
      (BagianForm.pertanyaan, 'berkas-total', cekTotalBerkas()),
      (BagianForm.persetujuan, kotakUmum, cekSetujuUmum()),
      // Kotak kesanggupan ada di bagian persetujuan, sesudah persetujuan data dan rekaman.
      if (staf) (BagianForm.persetujuan, 'setuju-kesanggupan', cekKesanggupan()),
      (BagianForm.persetujuan, 'setuju-izin-orang-tua', cekIzinOrangTua()),
    ];
    return [for (final (bagian, kolom, pesan) in g) if (pesan != null) (bagian: bagian, kolom: kolom, pesan: pesan)];
  }

  /// Semua galat yang tersisa menurut urutan tampil di layar.
  List<String> ringkasanGalat() => [for (final g in ringkasanGalatPerBagian()) g.pesan];

  // ---------------------------------------------------------------------------------------------
  // Pembentukan masukan `daftarProgram`

  /// `data`: persetujuan, dan untuk staf pilihan mapel, pengalaman, kesanggupan.
  Map<String, Object?> buatData() => {
    'setuju': <String, Object?>{
      'data': setujuData,
      'versi': TeksPersetujuan.versi,
      if (peserta) ...{'rekaman': setujuRekaman, 'kontrak': setujuKontrak},
      if (staf) ...{'rekaman': setujuRekaman, 'tampilTim': setujuTampilTim},
      if (anak) 'izinOrangTua': izinOrangTua,
    },
    if (staf) ...{
      'pilihanMapel': List.of(pilihanMapel),
      'pengalaman': normalTeksPanjang(pengalaman.text),
      'kesanggupan': kesanggupan,
    },
  };

  /// `isian`: jawaban teks dan pilihan yang terisi.
  Map<String, Object?> buatIsian() {
    final hasil = <String, Object?>{};
    for (final q in pertanyaan) {
      if (q.jenis == JenisPertanyaanDaftar.teks) {
        final teks = normalTeksPanjang(jawaban(q.id).text);
        if (teks.isNotEmpty) hasil[q.id] = {'teks': teks};
      } else if (q.jenis == JenisPertanyaanDaftar.pilihan) {
        final opsi = opsiTerpilih(q);
        if (opsi != null) {
          hasil[q.id] = {
            'pilihan': [opsi],
          };
        }
      }
    }
    return hasil;
  }

  /// `berkas`: hanya yang baru dipilih.
  Map<String, BerkasKirimKabar> buatBerkas() => {
    for (final q in pertanyaan)
      if (q.jenis.unggahan) q.id: ?berkasBaru[q.id],
  };

  /// `hapusBerkas`: berkas tersimpan yang dibuang tanpa pengganti. Berkas baru sudah menggantikan yang lama.
  List<String> buatHapusBerkas() => [
    for (final q in pertanyaan)
      if (hapusBerkas.contains(q.id) && berkasBaru[q.id] == null && tersimpan(q) != null) q.id,
  ];

  // ---------------------------------------------------------------------------------------------
  // Isian awal

  /// Isi dari pendaftaran sendiri (mode ubah). Persetujuan TIDAK diisi: harus dicentang lagi saat menyimpan. Izin tampil di tim
  /// pengajar tidak wajib, jadi keadaannya sekarang disebut di layar ([tampilTimTersimpan]) supaya tidak hilang tanpa sengaja.
  void isiDariPendaftar(PendaftarProgram s) {
    final d = s.data;
    if (staf) {
      tampilTimTersimpan = d.setuju.tampilTim ?? false;
      pilihanMapel
        ..clear()
        ..addAll(d.pilihanMapel.take(Kontrak.batasPilihanMapelMaks));
      pengalaman.text = d.pengalaman;
    }
    for (final e in d.isian.entries) {
      final teks = e.value.teks;
      final opsi = e.value.pilihan;
      final berkas = e.value.berkas;
      if (teks != null) jawaban(e.key).text = teks;
      if (opsi != null && opsi.isNotEmpty) pilihan[e.key] = opsi.first;
      if (berkas != null) berkasTersimpan[e.key] = berkas;
    }
  }

  /// Kembalikan isian ke pendaftaran tersimpan [s], seperti saat dibuka tanpa draf: berkas yang baru dipilih dan tanda hapus berkas
  /// ikut batal, supaya tidak terkirim diam-diam. Centang persetujuan dibiarkan; bukan bagian dari data yang dikembalikan.
  void kembaliKe(PendaftarProgram s) => ubah(() {
    for (final c in _semuaTeks) {
      c.clear();
    }
    pilihanMapel.clear();
    pilihan.clear();
    berkasBaru.clear();
    hapusBerkas.clear();
    galatPilihBerkas.clear();
    catatanBerkas.clear();
    isiDariPendaftar(s);
  });

  // ---------------------------------------------------------------------------------------------
  // Draf (isian teks dan pilihan saja; tanpa berkas dan persetujuan)

  /// `berkas` hanya id pertanyaan yang berkasnya baru dipilih, supaya sesudah dipulihkan layar tahu apa yang perlu dipilih lagi.
  Map<String, Object?> keDraf() => {
    'v': 2,
    'pengalaman': pengalaman.text,
    'mapel': pilihanMapel,
    'teks': {for (final e in _jawaban.entries) e.key: e.value.text},
    'pilihan': {...pilihan},
    'berkas': [...{...berkasHilang, ...berkasBaru.keys}],
  };

  /// Pulihkan isian dari draf. Mengembalikan true bila ada yang dipulihkan. Draf rusak atau bentuk lama diabaikan.
  ///
  /// [timpa]: isian sudah memuat pendaftaran tersimpan. Yang kosong di draf ikut dikosongkan, supaya jawaban yang sengaja dihapus
  /// tidak muncul lagi.
  bool daripadaDraf(Map<String, Object?> draf, {bool timpa = false}) {
    if (draf['v'] != 2) return false;
    var ada = timpa;
    String teks(Object? v, int maks) => v is String ? (v.length > maks ? v.substring(0, maks) : v) : '';
    if (staf) {
      final p = teks(draf['pengalaman'], Kontrak.batasPengalamanMaks);
      if (p.isNotEmpty || timpa) {
        pengalaman.text = p;
        ada = true;
      }
      final m = draf['mapel'];
      final daftar = [if (m is List) for (final e in m) if (e is String) e].take(Kontrak.batasPilihanMapelMaks).toList();
      if (daftar.isNotEmpty || timpa) {
        pilihanMapel
          ..clear()
          ..addAll(daftar);
        ada = true;
      }
    }
    final jawabanDraf = draf['teks'];
    final pilihanDraf = draf['pilihan'];
    if (draf['berkas'] case final List<Object?> berkas) berkasHilang.addAll(berkas.whereType<String>());
    for (final q in pertanyaan) {
      if (q.jenis == JenisPertanyaanDaftar.teks && jawabanDraf is Map) {
        final v = teks(jawabanDraf[q.id], q.maksTeks);
        if (v.isNotEmpty || (timpa && jawabanDraf.containsKey(q.id))) {
          jawaban(q.id).text = v;
          ada = true;
        }
      } else if (q.jenis == JenisPertanyaanDaftar.pilihan && pilihanDraf is Map) {
        final v = pilihanDraf[q.id];
        if (v is String && q.opsi.any((o) => o.id == v)) {
          pilihan[q.id] = v;
          ada = true;
        } else if (timpa) {
          pilihan.remove(q.id);
        }
      }
    }
    return ada;
  }
}
