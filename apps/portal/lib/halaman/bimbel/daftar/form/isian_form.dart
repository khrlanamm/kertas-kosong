import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/teks_persetujuan.dart';
import '../../../../data/model.dart' show Minat, Pengguna;
import '../../../../util/bimbel/gambar.dart' show FotoSiap;
import '../../../../util/bimbel/validasi.dart';
import '../../../../widget/validasi_akun.dart';

export '../../../../widget/validasi_akun.dart' show KolomAkun;

final int _angkatanMin = Kontrak.batasAngkatanMin;

/// Bagian formulir pendaftaran menurut urutan tampil. Tidak semua tampil untuk tiap peran ([IsianForm.bagianTampil]).
enum BagianForm {
  akun('Data dari akun'),
  motivasi('Surat motivasi'),
  kuliah('Kuliah'),
  pertanyaan('Pertanyaan dari panitia'),
  sosmed('Syarat media sosial'),
  persetujuan(TeksPersetujuan.judulBagian);

  const BagianForm(this.judul);

  /// Judul bagian, sama dengan judul di kartunya.
  final String judul;
}

/// Pesan bukti media sosial yang belum diunggah, sama dengan `GALAT_BUKTI_BELUM` di server (A-125).
const Map<PlatformSosmed, String> pesanBuktiBelum = {
  PlatformSosmed.instagram: 'Bukti mengikuti Instagram belum diunggah.',
  PlatformSosmed.youtube: 'Bukti subscribe YouTube belum diunggah.',
};

/// Pesan foto formal yang belum ada di profil dan tidak bisa diambil dari pendaftaran sebelumnya.
const String pesanFotoAkunBelumAda = 'Foto formal belum ada di profil.';

/// Seluruh isian formulir pendaftaran (semua peran dan seminar), validasinya, dan pembentukan data yang dikirim.
/// Layar hanya menampilkan dan memanggil metode di sini. Pesan galat mengikuti server (`validasi.dart`,
/// `validasi_akun.dart`, `functions/src/pendaftaran.ts`). Setiap perubahan isian memanggil [notifyListeners].
///
/// Data akun (nama, nomor HP, alamat, sekolah, minat, tanggal lahir, SNBP, wali) TIDAK diisi di sini: nilainya dibaca dari
/// profil ([akun]) dan hanya bisa diubah di halaman Profil. Formulir tetap mengirimnya di `data` (kontrak server tidak
/// berubah). Draf hanya menyimpan jawaban khusus program (surat motivasi, data kuliah, pertanyaan panitia).
class IsianForm extends ChangeNotifier {
  IsianForm({required this.peran, required this.seminar, required this.sekarang, this.akun});

  final PeranProgram peran;

  /// Pendaftaran seminar: bentuk lama (peserta saja, tanpa foto, tanpa surat motivasi dan persetujuan).
  final bool seminar;

  /// Jam server; dipakai untuk menghitung usia dan batas angkatan.
  final DateTime Function() sekarang;

  /// Profil akun (`pengguna/{uid}`), sumber semua data akun. Diperbarui layar setiap kali profil berubah.
  Pengguna? akun;

  /// Foto formal belum ada di profil dan tidak ada foto pendaftaran lama yang bisa dipakai (`ambilFoto` aksi `akun`).
  /// False selama memuat atau bila gagal dimuat: server tetap memeriksa saat mengirim.
  bool fotoAkunBelumAda = false;

  /// Pertanyaan tambahan program untuk peran ini; diperbarui layar saat program berubah.
  List<Pertanyaan> pertanyaan = const [];

  bool get staf => !seminar && peran.staf;
  bool get peserta => !seminar && !peran.staf;

  // Peserta
  final motivasi = TextEditingController();

  // Staf
  final kampus = TextEditingController();
  final jurusan = TextEditingController();
  final angkatan = TextEditingController();
  final pengalaman = TextEditingController();
  final List<String> pilihanMapel = [];

  final Map<String, TextEditingController> _tambahan = {};

  // Persetujuan (tidak masuk draf)
  bool setujuData = false;
  bool setujuRekaman = false;
  bool setujuKontrak = false;
  bool setujuWaliRekaman = false;
  bool setujuWaliFoto = false;
  bool setujuTampilTim = false;
  bool kesanggupan = false;

  // Syarat media sosial (tidak masuk draf)
  /// Platform yang wajib dibuktikan peran ini di program ini; kosong bila tidak ada.
  List<PlatformSosmed> sosmedWajib = const [];

  /// Bukti yang sudah tersimpan di server (mode ubah).
  Set<PlatformSosmed> buktiTersimpan = const {};

  /// Tangkapan layar yang dipilih dan sudah diperkecil, per platform.
  final Map<PlatformSosmed, FotoSiap> bukti = {};
  final Map<PlatformSosmed, String> namaBukti = {};

  final Map<TextEditingController, String> _teksTerakhir = {};
  bool _dibuang = false;

  List<TextEditingController> get _semuaTeks => [motivasi, kampus, jurusan, angkatan, pengalaman, ..._tambahan.values];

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
    final ada = _tambahan[id];
    if (ada != null) return ada;
    final baru = TextEditingController();
    _tambahan[id] = baru;
    _pantau(baru);
    return baru;
  }

  /// Ubah pilihan non-teks (centang, mapel, bukti) lalu beri tahu pendengar.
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
  // Data akun (dari profil, hanya dibaca)

  String get nama => akun?.nama ?? '';
  String get noHp => akun?.noHp ?? '';
  String get alamat => akun?.alamat ?? '';
  String get kota => akun?.kota ?? '';
  String get sekolah => akun?.sekolah ?? '';
  String get kelas => akun?.kelas ?? '';
  List<Minat> get minat => akun?.minat ?? const [];
  String get tanggalLahir => akun?.tanggalLahir ?? '';
  String get eligibleSnbp => akun?.eligibleSnbp ?? '';
  String get nomorSnbp => akun?.nomorSnbp ?? '';
  String get namaWali => akun?.wali?.nama ?? '';
  String get hpWali => akun?.wali?.noHp ?? '';
  String get hubunganWali => akun?.wali?.hubungan ?? '';

  /// Usia pada hari ini menurut tanggal UTC jam server, sama dengan server. Null bila tanggal lahir kosong atau tidak sah.
  int? usia() => usiaPada(tanggalLahir, sekarang());

  /// Peserta di bawah 18 tahun: wali dan persetujuan wali wajib.
  bool get perluWali => peserta && (usia() ?? Kontrak.batasUsiaDewasa) < Kontrak.batasUsiaDewasa;

  /// Kolom akun yang dipakai pendaftaran peran ini (sama dengan isi `buatPeserta`, `buatStaf`, `buatSeminar`), menurut
  /// urutan tampil di kartu "Data dari akun".
  List<KolomAkun> get kolomAkun => [
    KolomAkun.nama,
    KolomAkun.noHp,
    KolomAkun.alamat,
    KolomAkun.kota,
    if (peserta || seminar) ...[KolomAkun.sekolah, KolomAkun.kelas, KolomAkun.minat],
    if (peserta) ...[
      KolomAkun.tanggalLahir,
      KolomAkun.eligibleSnbp,
      if (eligibleSnbp == 'ya') KolomAkun.nomorSnbp,
      if (perluWali) ...[KolomAkun.namaWali, KolomAkun.hpWali, KolomAkun.hubunganWali],
    ],
  ];

  List<Minat> _minatTerisi() => [
    for (final m in minat)
      if (m.kampus.trim().isNotEmpty || m.jurusan.trim().isNotEmpty) Minat(m.kampus.trim(), m.jurusan.trim()),
  ].take(Kontrak.batasMinatMaks).toList();

  String _mentah(KolomAkun k) => switch (k) {
    KolomAkun.nama => nama,
    KolomAkun.noHp => noHp,
    KolomAkun.alamat => alamat,
    KolomAkun.kota => kota,
    KolomAkun.sekolah => sekolah,
    KolomAkun.kelas => kelas,
    KolomAkun.minat => _minatTerisi().join('\n'),
    KolomAkun.tanggalLahir => tanggalLahir,
    KolomAkun.eligibleSnbp => eligibleSnbp,
    KolomAkun.nomorSnbp => nomorSnbp,
    KolomAkun.namaWali => namaWali,
    KolomAkun.hpWali => hpWali,
    KolomAkun.hubunganWali => hubunganWali,
  };

  /// Nilai kolom akun untuk ditampilkan (tanggal dan pilihan dalam kata-kata); kosong bila belum diisi.
  String tampilAkun(KolomAkun k) {
    final v = _mentah(k).trim();
    if (v.isEmpty) return '';
    return switch (k) {
      KolomAkun.noHp || KolomAkun.hpWali => bentukNoHp(v),
      KolomAkun.minat => [for (final m in _minatTerisi()) [m.jurusan, m.kampus].where((e) => e.isNotEmpty).join(', ')].join('\n'),
      KolomAkun.tanggalLahir => switch (Fase.tanggal(v)) {
        final t? => DateFormat('d MMMM y', 'id_ID').format(t),
        null => v,
      },
      KolomAkun.eligibleSnbp => switch (v) {
        'ya' => 'Ya, eligible SNBP',
        final lain => labelEligibleSnbp[lain] ?? lain,
      },
      _ => v,
    };
  }

  /// Galat satu kolom akun: "<Label> belum diisi di profil." bila kosong, atau pesan validator yang sama dengan Profil dan
  /// server bila terisi tetapi tidak sah. Null bila sah.
  String? galatAkun(KolomAkun k) {
    if (_mentah(k).trim().isEmpty) return k.belumDiisi;
    return switch (k) {
      KolomAkun.nama => cekNama(nama),
      KolomAkun.noHp => cekNoHp(noHp),
      KolomAkun.alamat => cekAlamat(alamat, seminar: seminar),
      KolomAkun.kota => cekKota(kota),
      KolomAkun.sekolah => cekSekolah(sekolah),
      KolomAkun.kelas => cekKelas(kelas),
      KolomAkun.minat => cekMinat(minat),
      KolomAkun.tanggalLahir => cekTanggalLahir(tanggalLahir, sekarang()),
      KolomAkun.eligibleSnbp => cekEligible(eligibleSnbp),
      KolomAkun.nomorSnbp => cekNomorSnbp(eligibleSnbp, nomorSnbp),
      KolomAkun.namaWali => cekNamaWali(namaWali),
      KolomAkun.hpWali => cekHpWali(hpWali),
      KolomAkun.hubunganWali => cekHubunganWali(hubunganWali),
    };
  }

  /// Galat foto formal di profil (hanya bimbel).
  String? cekFotoAkun() => !seminar && fotoAkunBelumAda ? pesanFotoAkunBelumAda : null;

  /// Ada data akun (atau foto) yang harus dilengkapi di Profil sebelum mengirim.
  bool get akunBelumLengkap => cekFotoAkun() != null || kolomAkun.any((k) => galatAkun(k) != null);

  // ---------------------------------------------------------------------------------------------
  // Validasi isian khusus program (pesan sama dengan server)

  static String? _wajib(String v, String pesan) => v.trim().isEmpty ? pesan : null;

  String? cekMotivasi() => pesanSuratMotivasi(motivasi.text);

  String? cekKampus() => _wajib(kampus.text, 'Kampus wajib diisi.');
  String? cekJurusan() => _wajib(jurusan.text, 'Jurusan wajib diisi.');

  String? cekAngkatan() {
    final g = pesanAngkatan(angkatan.text.trim());
    if (g != null) return g;
    final tahun = int.parse(angkatan.text.trim());
    if (tahun < _angkatanMin || tahun > sekarang().toUtc().year) return 'Angkatan tidak valid. Isi tahun empat digit.';
    return null;
  }

  String? cekMapel() {
    if (pilihanMapel.length < Kontrak.batasPilihanMapelMin || pilihanMapel.length > Kontrak.batasPilihanMapelMaks) {
      return 'Pilih ${Kontrak.batasPilihanMapelMin} sampai ${Kontrak.batasPilihanMapelMaks} mapel.';
    }
    return null;
  }

  String? cekPengalaman() =>
      hitungKarakterTeks(pengalaman.text) > Kontrak.batasPengalamanMaks ? 'Pengalaman terlalu panjang (maksimal ${Kontrak.batasPengalamanMaks} karakter).' : null;

  String? cekKesanggupan() => kesanggupan ? null : 'Kesanggupan mengikuti program wajib dicentang.';

  String? cekJawaban(Pertanyaan q) {
    final teks = normalTeksPanjang(jawaban(q.id).text);
    if (teks.isEmpty) return q.wajib ? 'Pertanyaan "${q.label}" wajib dijawab.' : null;
    if (hitungKarakterTeks(teks) > q.maks) return 'Jawaban "${q.label}" terlalu panjang (maksimal ${q.maks} karakter).';
    return null;
  }

  /// Bukti [platform] wajib tetapi belum dipilih dan belum tersimpan.
  String? cekBukti(PlatformSosmed platform) =>
      sosmedWajib.contains(platform) && bukti[platform] == null && !buktiTersimpan.contains(platform) ? pesanBuktiBelum[platform] : null;

  String? cekSetujuUmum() => setujuData && setujuRekaman && (peserta ? setujuKontrak : true) ? null : 'Semua persetujuan wajib dicentang.';

  String? cekSetujuWali() => perluWali && !(setujuWaliRekaman && setujuWaliFoto) ? 'Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.' : null;

  /// Bagian formulir yang tampil untuk peran ini, menurut urutan di layar. Nomor "Bagian n dari N" dihitung dari daftar ini.
  List<BagianForm> get bagianTampil => [
    BagianForm.akun,
    if (peserta) BagianForm.motivasi,
    if (staf) BagianForm.kuliah,
    if (!seminar && pertanyaan.isNotEmpty) BagianForm.pertanyaan,
    if (sosmedWajib.isNotEmpty) BagianForm.sosmed,
    if (!seminar) BagianForm.persetujuan,
  ];

  /// Semua galat yang tersisa beserta bagiannya, menurut urutan tampil di layar. Dipakai ringkasan di atas tombol kirim
  /// (tiap baris melompat ke bagiannya) dan indeks bagian di layar lebar.
  List<({BagianForm bagian, String pesan})> ringkasanGalatPerBagian() {
    final g = <(BagianForm, String?)>[
      for (final k in kolomAkun) (BagianForm.akun, galatAkun(k)),
      (BagianForm.akun, cekFotoAkun()),
      if (peserta) (BagianForm.motivasi, cekMotivasi()),
      if (staf) ...[
        (BagianForm.kuliah, cekKampus()),
        (BagianForm.kuliah, cekJurusan()),
        (BagianForm.kuliah, cekAngkatan()),
        (BagianForm.kuliah, cekMapel()),
        (BagianForm.kuliah, cekPengalaman()),
      ],
      if (!seminar) ...[for (final q in pertanyaan) (BagianForm.pertanyaan, cekJawaban(q))],
      for (final p in PlatformSosmed.values) (BagianForm.sosmed, cekBukti(p)),
      if (!seminar) (BagianForm.persetujuan, cekSetujuUmum()),
      // Kotak kesanggupan ada di bagian persetujuan, sesudah persetujuan data dan rekaman.
      if (staf) (BagianForm.persetujuan, cekKesanggupan()),
      if (peserta) (BagianForm.persetujuan, cekSetujuWali()),
    ];
    return [for (final (bagian, pesan) in g) if (pesan != null) (bagian: bagian, pesan: pesan)];
  }

  /// Semua galat yang tersisa menurut urutan tampil di layar, untuk ringkasan di atas tombol kirim.
  List<String> ringkasanGalat() => [for (final g in ringkasanGalatPerBagian()) g.pesan];

  // ---------------------------------------------------------------------------------------------
  // Pembentukan data (data akun dari profil, sisanya dari isian)

  Map<String, String> _jawabanTambahan() {
    final hasil = <String, String>{};
    for (final q in pertanyaan) {
      final teks = normalTeksPanjang(jawaban(q.id).text);
      if (teks.isNotEmpty) hasil[q.id] = teks;
    }
    return hasil;
  }

  /// Data peserta untuk `daftarProgram`. Hanya untuk peran peserta bimbel.
  DataPeserta buatPeserta() {
    final wali = perluWali ? DataWali(nama: namaWali.trim(), noHp: bentukNoHp(hpWali), hubungan: hubunganWali.trim()) : null;
    return DataPeserta(
      nama: nama.trim(),
      sekolah: sekolah.trim(),
      kelas: kelas.trim(),
      kota: kota.trim(),
      noHp: bentukNoHp(noHp),
      alamat: normalTeksPanjang(alamat),
      minat: _minatTerisi(),
      tanggalLahir: tanggalLahir.trim(),
      eligibleSnbp: eligibleSnbp.trim(),
      nomorSnbp: eligibleSnbp == 'ya' ? normalNomorSnbp(nomorSnbp) : '',
      wali: wali,
      motivasi: normalTeksPanjang(motivasi.text),
      tambahan: _jawabanTambahan(),
      setuju: PersetujuanPeserta(
        data: setujuData,
        rekaman: setujuRekaman,
        kontrak: setujuKontrak,
        versi: TeksPersetujuan.versi,
        waliRekaman: perluWali ? setujuWaliRekaman : null,
        waliFoto: perluWali ? setujuWaliFoto : null,
      ),
    );
  }

  /// Data tentor atau fasilitator untuk `daftarProgram`.
  DataStaf buatStaf() => DataStaf(
    peran: peran,
    nama: nama.trim(),
    noHp: bentukNoHp(noHp),
    alamat: normalTeksPanjang(alamat),
    kota: kota.trim(),
    kampus: kampus.text.trim(),
    jurusan: jurusan.text.trim(),
    angkatan: angkatan.text.trim(),
    pilihanMapel: List.of(pilihanMapel),
    pengalaman: normalTeksPanjang(pengalaman.text),
    kesanggupan: kesanggupan,
    tambahan: _jawabanTambahan(),
    setuju: PersetujuanStaf(data: setujuData, rekaman: setujuRekaman, tampilTim: setujuTampilTim, versi: TeksPersetujuan.versi),
  );

  /// Isi `data` pendaftaran seminar (bentuk lama): tanpa persetujuan, foto, dan surat motivasi.
  Map<String, Object?> buatSeminar() => {
    'nama': nama.trim(),
    'sekolah': sekolah.trim(),
    'kelas': kelas.trim(),
    'kota': kota.trim(),
    'noHp': bentukNoHp(noHp),
    'alamat': normalTeksPanjang(alamat),
    'minat': [for (final m in _minatTerisi()) m.keMap()],
  };

  // ---------------------------------------------------------------------------------------------
  // Isian awal

  String _pangkas(String v, int maks) => v.length > maks ? v.substring(0, maks) : v;

  /// Isi jawaban khusus program dari pendaftaran sendiri (mode ubah). Data akun tetap dari profil. Persetujuan TIDAK diisi:
  /// harus dicentang lagi saat menyimpan.
  void isiDariPendaftar(PendaftarProgram s) {
    final d = s.data;
    if (d is DataStaf && staf) {
      kampus.text = d.kampus;
      jurusan.text = d.jurusan;
      angkatan.text = d.angkatan;
      pilihanMapel
        ..clear()
        ..addAll(d.pilihanMapel.take(Kontrak.batasPilihanMapelMaks));
      pengalaman.text = d.pengalaman;
    } else if (d is DataPeserta && peserta) {
      motivasi.text = d.motivasi;
    }
    for (final e in d.tambahan.entries) {
      jawaban(e.key).text = e.value;
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Draf (jawaban khusus program saja; tanpa data akun, foto, bukti, dan persetujuan)

  Map<String, Object?> keDraf() => {
    'v': 1,
    'teks': {
      'motivasi': motivasi.text,
      'kampus': kampus.text,
      'jurusan': jurusan.text,
      'angkatan': angkatan.text,
      'pengalaman': pengalaman.text,
    },
    'tambahan': {for (final e in _tambahan.entries) e.key: e.value.text},
    'pilih': {'pilihanMapel': pilihanMapel},
  };

  /// Pulihkan isian dari draf. Mengembalikan true bila ada yang dipulihkan. Draf yang rusak diabaikan. Kunci data akun dari
  /// draf lama (nama, nomor HP, minat, kelas, tanggal lahir, dan lainnya) diabaikan: data akun selalu dari profil.
  bool daripadaDraf(Map<String, Object?> draf) {
    if (draf['v'] != 1) return false;
    var ada = false;
    String teks(Object? v, int maks) => v is String ? _pangkas(v, maks) : '';
    final t = draf['teks'];
    if (t is Map) {
      void isi(TextEditingController c, String kunci, int maks) {
        final v = teks(t[kunci], maks);
        if (v.isNotEmpty) {
          c.text = v;
          ada = true;
        }
      }

      if (peserta) isi(motivasi, 'motivasi', 6000);
      if (staf) {
        isi(kampus, 'kampus', 200);
        isi(jurusan, 'jurusan', 200);
        isi(angkatan, 'angkatan', 8);
        isi(pengalaman, 'pengalaman', 2000);
      }
    }
    final tb = draf['tambahan'];
    if (!seminar && tb is Map) {
      for (final q in pertanyaan) {
        final v = teks(tb[q.id], 2000);
        if (v.isNotEmpty) {
          jawaban(q.id).text = v;
          ada = true;
        }
      }
    }
    final p = draf['pilih'];
    if (p is Map && staf && p['pilihanMapel'] is List) {
      final daftar = [for (final e in p['pilihanMapel'] as List) if (e is String) e].take(Kontrak.batasPilihanMapelMaks).toList();
      if (daftar.isNotEmpty) {
        pilihanMapel
          ..clear()
          ..addAll(daftar);
        ada = true;
      }
    }
    return ada;
  }
}
