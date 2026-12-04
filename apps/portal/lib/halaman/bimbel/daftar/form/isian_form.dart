import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/teks_persetujuan.dart';
import '../../../../data/model.dart' show Minat, Pengguna;
import '../../../../util/bimbel/gambar.dart' show FotoSiap;
import '../../../../util/bimbel/validasi.dart';
import '../../../../widget/form_profil.dart' show pilihanKelas;

// Batas yang hanya ada di server (`tanggalLahirValid` dan `ANGKATAN_MIN` di functions/src/pendaftaran.ts), belum ada di kontrak.dart.
const int _usiaPesertaMin = 12;
const int _usiaPesertaMaks = 30;
final int _angkatanMin = Kontrak.batasAngkatanMin;

/// Bagian formulir pendaftaran menurut urutan tampil. Tidak semua tampil untuk tiap peran ([IsianForm.bagianTampil]).
enum BagianForm {
  foto('Foto formal'),
  dataDiri('Data diri'),
  sekolahMinat('Sekolah dan minat'),
  pelengkap('Data pelengkap bimbel'),
  wali('Orang tua atau wali'),
  motivasi('Surat motivasi'),
  kuliah('Kuliah'),
  pertanyaan('Pertanyaan dari panitia'),
  sosmed('Syarat media sosial'),
  persetujuan(TeksPersetujuan.judulBagian);

  const BagianForm(this.judul);

  /// Judul bagian, sama dengan judul di kartunya.
  final String judul;
}

/// Kolom yang bisa diringkas di kartu "Data dari akun" (lihat [IsianForm.ringkasKolomSah]).
enum KolomAkun { nama, noHp, alamat, kota, sekolah, kelas, minat, tanggalLahir, snbp }

/// Pesan bukti media sosial yang belum diunggah, sama dengan `GALAT_BUKTI_BELUM` di server (A-125).
const Map<PlatformSosmed, String> pesanBuktiBelum = {
  PlatformSosmed.instagram: 'Bukti mengikuti Instagram belum diunggah.',
  PlatformSosmed.youtube: 'Bukti subscribe YouTube belum diunggah.',
};

/// Satu pilihan kampus dan jurusan.
class BarisMinat {
  BarisMinat([String kampus = '', String jurusan = '']) : kampus = TextEditingController(text: kampus), jurusan = TextEditingController(text: jurusan);

  final TextEditingController kampus;
  final TextEditingController jurusan;

  bool get kosong => kampus.text.trim().isEmpty && jurusan.text.trim().isEmpty;

  void buang() {
    kampus.dispose();
    jurusan.dispose();
  }
}

/// Seluruh isian formulir pendaftaran (semua peran dan seminar), validasinya, dan pembentukan data yang dikirim.
/// Layar hanya menampilkan dan memanggil metode di sini. Pesan galat mengikuti server (`validasi.dart`,
/// `functions/src/pendaftaran.ts`). Setiap perubahan isian memanggil [notifyListeners]; foto TIDAK masuk draf.
class IsianForm extends ChangeNotifier {
  IsianForm({required this.peran, required this.seminar, required this.sekarang});

  final PeranProgram peran;

  /// Pendaftaran seminar: bentuk lama (peserta saja, tanpa foto, tanpa surat motivasi dan persetujuan).
  final bool seminar;

  /// Jam server; dipakai untuk menghitung usia dan batas angkatan.
  final DateTime Function() sekarang;

  /// Pertanyaan tambahan program untuk peran ini dan apakah foto wajib; diperbarui layar saat program berubah.
  List<Pertanyaan> pertanyaan = const [];
  bool fotoWajib = false;

  bool get staf => !seminar && peran.staf;
  bool get peserta => !seminar && !peran.staf;

  // Umum
  final nama = TextEditingController();
  final noHp = TextEditingController();
  final alamat = TextEditingController();
  final kota = TextEditingController();

  // Peserta dan seminar
  final sekolah = TextEditingController();
  final nomorSnbp = TextEditingController();
  final motivasi = TextEditingController();
  final namaWali = TextEditingController();
  final hpWali = TextEditingController();
  final hubunganWali = TextEditingController();
  String? kelasSekolah;
  String? tanggalLahir;
  String? eligible;
  final List<BarisMinat> minat = [BarisMinat()];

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

  // Foto (tidak masuk draf)
  FotoSiap? foto;
  String? namaFoto;

  /// Id program bimbel lama yang foto formalnya dipakai lagi (`fotoDari`, A-127); null bila tidak.
  String? fotoDari;

  // Syarat media sosial (tidak masuk draf)
  /// Platform yang wajib dibuktikan peran ini di program ini; kosong bila tidak ada (atau daftar di tempat seminar).
  List<PlatformSosmed> sosmedWajib = const [];

  /// Bukti yang sudah tersimpan di server (mode ubah).
  Set<PlatformSosmed> buktiTersimpan = const {};

  /// Tangkapan layar yang dipilih dan sudah diperkecil, per platform.
  final Map<PlatformSosmed, FotoSiap> bukti = {};
  final Map<PlatformSosmed, String> namaBukti = {};

  /// Kolom yang sah saat formulir dibuka dan ditampilkan ringkas di kartu "Data dari akun", bukan sebagai isian.
  final Set<KolomAkun> diringkas = {};

  /// Kolom yang sudah terisi tetapi tidak sah saat formulir dibuka: galatnya langsung ditampilkan.
  final Set<KolomAkun> galatAwal = {};

  final Map<TextEditingController, String> _teksTerakhir = {};
  bool _dibuang = false;

  List<TextEditingController> get _semuaTeks => [
    nama,
    noHp,
    alamat,
    kota,
    sekolah,
    nomorSnbp,
    motivasi,
    namaWali,
    hpWali,
    hubunganWali,
    kampus,
    jurusan,
    angkatan,
    pengalaman,
    ..._tambahan.values,
    for (final m in minat) ...[m.kampus, m.jurusan],
  ];

  /// Pasang pendengar perubahan pada semua kolom teks yang ada. Dipanggil sekali setelah isian awal diisi, dan lagi
  /// saat baris minat atau kolom pertanyaan baru dibuat ([_pantau]).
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

  void tambahMinat() {
    if (minat.length >= Kontrak.batasMinatMaks) return;
    final b = BarisMinat();
    minat.add(b);
    _pantau(b.kampus);
    _pantau(b.jurusan);
    notifyListeners();
  }

  void hapusMinat(int i) {
    if (minat.length <= 1 || i < 0 || i >= minat.length) return;
    final b = minat.removeAt(i);
    _teksTerakhir.remove(b.kampus);
    _teksTerakhir.remove(b.jurusan);
    b.buang();
    notifyListeners();
  }

  /// Ubah pilihan non-teks (dropdown, tanggal, centang, mapel, foto) lalu beri tahu pendengar.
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
  // Usia

  /// Usia pada hari ini menurut tanggal UTC jam server, sama dengan server (A-66: tanggal UTC selalu sama atau lebih ketat
  /// daripada WIB). Null bila tanggal lahir kosong atau bukan tanggal kalender sah.
  int? usia() {
    final tl = tanggalLahir;
    if (tl == null) return null;
    final t = Fase.tanggal(tl);
    if (t == null) return null;
    final s = sekarang().toUtc();
    final belum = s.month < t.month || (s.month == t.month && s.day < t.day);
    return s.year - t.year - (belum ? 1 : 0);
  }

  /// Peserta di bawah 18 tahun: wali dan persetujuan wali wajib.
  bool get perluWali => peserta && (usia() ?? Kontrak.batasUsiaDewasa) < Kontrak.batasUsiaDewasa;

  // ---------------------------------------------------------------------------------------------
  // Validasi (pesan sama dengan server)

  static String? _wajib(String v, String pesan) => v.trim().isEmpty ? pesan : null;

  String? cekNama() => _wajib(nama.text, 'Nama wajib diisi.');
  String? cekNoHp() => pesanNoHp(noHp.text);
  String? cekAlamat() => pesanAlamat(alamat.text, seminar: seminar);
  String? cekKota() => _wajib(kota.text, 'Kota wajib diisi.');
  String? cekSekolah() => _wajib(sekolah.text, 'Asal sekolah wajib diisi.');
  String? cekKelasSekolah() => (kelasSekolah ?? '').trim().isEmpty ? 'Kelas wajib diisi.' : null;

  String? cekMinatSemua() {
    final isi = [for (final m in minat) if (!m.kosong) m];
    if (isi.isEmpty) return 'Isi minimal satu pilihan jurusan dan kampus.';
    if (isi.any((m) => m.kampus.text.trim().isEmpty || m.jurusan.text.trim().isEmpty)) return 'Setiap pilihan harus berisi jurusan dan kampus.';
    return null;
  }

  /// Galat satu baris minat: baris pertama wajib; baris lain boleh kosong tetapi tidak boleh setengah terisi.
  String? cekMinatKampus(int i) {
    final m = minat[i];
    if (i == 0 && m.kampus.text.trim().isEmpty) return 'Kampus wajib diisi.';
    if (m.jurusan.text.trim().isNotEmpty && m.kampus.text.trim().isEmpty) return 'Isi kampusnya.';
    return null;
  }

  String? cekMinatJurusan(int i) {
    final m = minat[i];
    if (i == 0 && m.jurusan.text.trim().isEmpty) return 'Jurusan wajib diisi.';
    if (m.kampus.text.trim().isNotEmpty && m.jurusan.text.trim().isEmpty) return 'Isi jurusannya.';
    return null;
  }

  String? cekTanggalLahir() {
    final tl = tanggalLahir;
    if (tl == null || tl.isEmpty) return 'Tanggal lahir wajib diisi.';
    if (Fase.tanggal(tl) == null) return 'Tanggal lahir tidak valid.';
    final selisihTahun = sekarang().toUtc().year - int.parse(tl.substring(0, 4));
    if (selisihTahun < _usiaPesertaMin || selisihTahun > _usiaPesertaMaks) return 'Tanggal lahir tidak valid.';
    return null;
  }

  String? cekEligible() => eligible == null ? 'Pilih status eligible SNBP sekolahmu.' : null;

  String? cekNomorSnbp() {
    if (eligible != 'ya') return null;
    return RegExp(r'^[0-9A-Za-z-]{5,30}$').hasMatch(nomorSnbp.text.replaceAll(RegExp(r'\s'), '')) ? null : 'Isi nomor pendaftaran SNBP (5-30 karakter angka/huruf).';
  }

  String? cekNamaWali() => perluWali ? _wajib(namaWali.text, 'Nama orang tua atau wali wajib diisi untuk peserta di bawah 18 tahun.') : null;
  String? cekHpWali() => perluWali && normalNoHp(hpWali.text) == null ? 'Nomor HP orang tua atau wali tidak valid. Gunakan format 08xxxxxxxxxx.' : null;
  String? cekHubunganWali() {
    if (!perluWali) return null;
    final h = hubunganWali.text.trim();
    if (h.isEmpty) return 'Hubungan dengan peserta wajib diisi.';
    if (h.length > Kontrak.batasWaliHubunganMaks) return 'Hubungan wali terlalu panjang (maksimal ${Kontrak.batasWaliHubunganMaks} karakter).';
    return null;
  }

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

  String? cekFoto() => fotoWajib && foto == null && fotoDari == null ? 'Foto formal belum diunggah.' : null;

  /// Bukti [platform] wajib tetapi belum dipilih dan belum tersimpan.
  String? cekBukti(PlatformSosmed platform) =>
      sosmedWajib.contains(platform) && bukti[platform] == null && !buktiTersimpan.contains(platform) ? pesanBuktiBelum[platform] : null;

  // ---------------------------------------------------------------------------------------------
  // Ringkasan "Data dari akun"

  /// Ringkas kolom yang sudah lolos validator pendaftaran (nomor HP dicek sesudah dinormalkan, seperti server). Dipanggil
  /// sekali setelah isian awal (profil, pendaftaran lama, draf); kolom yang kosong atau tidak sah tetap tampil sebagai isian.
  /// Kolom yang terisi tetapi tidak sah dicatat di [galatAwal] supaya galatnya langsung terlihat.
  ///
  /// [hanyaSamaDengan] (hasil [nilaiKolomAkun] sebelum draf dipulihkan): kolom yang nilainya diubah draf tidak diringkas,
  /// karena nilainya bukan lagi data akun.
  void ringkasKolomSah({Map<KolomAkun, String>? hanyaSamaDengan}) {
    diringkas.clear();
    galatAwal.clear();
    final kini = nilaiKolomAkun();
    void cek(KolomAkun k, bool terisi, String? galat) {
      if (hanyaSamaDengan != null && hanyaSamaDengan[k] != kini[k]) return;
      if (terisi && galat == null) {
        diringkas.add(k);
      } else if (terisi) {
        galatAwal.add(k);
      }
    }

    cek(KolomAkun.nama, nama.text.trim().isNotEmpty, cekNama());
    cek(KolomAkun.noHp, noHp.text.trim().isNotEmpty, cekNoHp());
    cek(KolomAkun.alamat, alamat.text.trim().isNotEmpty, cekAlamat());
    cek(KolomAkun.kota, kota.text.trim().isNotEmpty, cekKota());
    if (peserta || seminar) {
      cek(KolomAkun.sekolah, sekolah.text.trim().isNotEmpty, cekSekolah());
      cek(KolomAkun.kelas, (kelasSekolah ?? '').isNotEmpty, cekKelasSekolah());
      final minatSah = cekMinatSemua() == null && [for (var i = 0; i < minat.length; i++) (cekMinatKampus(i) ?? cekMinatJurusan(i))].every((g) => g == null);
      cek(KolomAkun.minat, minat.any((m) => !m.kosong), minatSah ? null : 'minat');
    }
    if (peserta) {
      cek(KolomAkun.tanggalLahir, tanggalLahir != null, cekTanggalLahir());
      cek(KolomAkun.snbp, eligible != null, cekEligible() ?? cekNomorSnbp());
    }
  }

  /// Nilai mentah tiap kolom ringkasan, untuk membandingkan isian awal dengan isian setelah draf dipulihkan.
  Map<KolomAkun, String> nilaiKolomAkun() => {
    KolomAkun.nama: nama.text,
    KolomAkun.noHp: noHp.text,
    KolomAkun.alamat: alamat.text,
    KolomAkun.kota: kota.text,
    KolomAkun.sekolah: sekolah.text,
    KolomAkun.kelas: kelasSekolah ?? '',
    KolomAkun.minat: [for (final m in minat) '${m.jurusan.text}|${m.kampus.text}'].join('\n'),
    KolomAkun.tanggalLahir: tanggalLahir ?? '',
    KolomAkun.snbp: '${eligible ?? ''}|${nomorSnbp.text}',
  };

  bool ringkas(KolomAkun k) => diringkas.contains(k);

  /// Tombol "Ubah": semua kolom ringkasan kembali menjadi isian.
  void bukaRingkasan() => ubah(diringkas.clear);

  bool get _sekolahDiringkas => ringkas(KolomAkun.sekolah) && ringkas(KolomAkun.kelas) && ringkas(KolomAkun.minat);
  bool get _pelengkapDiringkas => ringkas(KolomAkun.tanggalLahir) && ringkas(KolomAkun.snbp);

  String? cekSetujuUmum() => setujuData && setujuRekaman && (peserta ? setujuKontrak : true) ? null : 'Semua persetujuan wajib dicentang.';

  String? cekSetujuWali() => perluWali && !(setujuWaliRekaman && setujuWaliFoto) ? 'Persetujuan orang tua atau wali wajib untuk peserta di bawah 18 tahun.' : null;

  /// Bagian formulir yang tampil untuk peran ini, menurut urutan di layar. Nomor "Bagian n dari N" dihitung dari daftar ini,
  /// jadi bagian wali ikut muncul atau hilang bersama tanggal lahir.
  ///
  /// Bagian yang semua kolomnya diringkas di kartu "Data dari akun" (sekolah dan minat, data pelengkap) tidak tampil.
  List<BagianForm> get bagianTampil => [
    if (!seminar) BagianForm.foto,
    BagianForm.dataDiri,
    if ((peserta || seminar) && !_sekolahDiringkas) BagianForm.sekolahMinat,
    if (peserta) ...[if (!_pelengkapDiringkas) BagianForm.pelengkap, if (perluWali) BagianForm.wali, BagianForm.motivasi],
    if (staf) BagianForm.kuliah,
    if (!seminar && pertanyaan.isNotEmpty) BagianForm.pertanyaan,
    if (sosmedWajib.isNotEmpty) BagianForm.sosmed,
    if (!seminar) BagianForm.persetujuan,
  ];

  /// Semua galat yang tersisa beserta bagiannya, menurut urutan tampil di layar. Dipakai ringkasan di atas tombol kirim
  /// (tiap baris melompat ke bagiannya) dan indeks bagian di layar lebar.
  List<({BagianForm bagian, String pesan})> ringkasanGalatPerBagian() {
    final g = <(BagianForm, String?)>[
      if (!seminar) (BagianForm.foto, cekFoto()),
      (BagianForm.dataDiri, cekNama()),
      (BagianForm.dataDiri, cekNoHp()),
      (BagianForm.dataDiri, cekAlamat()),
      (BagianForm.dataDiri, cekKota()),
      if (peserta || seminar) ...[
        (BagianForm.sekolahMinat, cekSekolah()),
        (BagianForm.sekolahMinat, cekKelasSekolah()),
        (BagianForm.sekolahMinat, cekMinatSemua()),
      ],
      if (peserta) ...[
        (BagianForm.pelengkap, cekTanggalLahir()),
        (BagianForm.pelengkap, cekEligible()),
        (BagianForm.pelengkap, cekNomorSnbp()),
        (BagianForm.wali, cekNamaWali()),
        (BagianForm.wali, cekHpWali()),
        (BagianForm.wali, cekHubunganWali()),
        (BagianForm.motivasi, cekMotivasi()),
      ],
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
  // Pembentukan data

  Map<String, String> _jawabanTambahan() {
    final hasil = <String, String>{};
    for (final q in pertanyaan) {
      final teks = normalTeksPanjang(jawaban(q.id).text);
      if (teks.isNotEmpty) hasil[q.id] = teks;
    }
    return hasil;
  }

  String _hp(TextEditingController c) => normalNoHp(c.text) ?? c.text.trim();

  /// Data peserta untuk `daftarProgram`. Hanya untuk peran peserta bimbel.
  DataPeserta buatPeserta() {
    final wali = perluWali ? DataWali(nama: namaWali.text.trim(), noHp: _hp(hpWali), hubungan: hubunganWali.text.trim()) : null;
    return DataPeserta(
      nama: nama.text.trim(),
      sekolah: sekolah.text.trim(),
      kelas: (kelasSekolah ?? '').trim(),
      kota: kota.text.trim(),
      noHp: _hp(noHp),
      alamat: normalTeksPanjang(alamat.text),
      minat: _minatTerisi(),
      tanggalLahir: tanggalLahir ?? '',
      eligibleSnbp: eligible ?? '',
      nomorSnbp: eligible == 'ya' ? nomorSnbp.text.replaceAll(RegExp(r'\s'), '') : '',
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
    nama: nama.text.trim(),
    noHp: _hp(noHp),
    alamat: normalTeksPanjang(alamat.text),
    kota: kota.text.trim(),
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
    'nama': nama.text.trim(),
    'sekolah': sekolah.text.trim(),
    'kelas': (kelasSekolah ?? '').trim(),
    'kota': kota.text.trim(),
    'noHp': _hp(noHp),
    'alamat': normalTeksPanjang(alamat.text),
    'minat': [for (final m in _minatTerisi()) m.keMap()],
  };

  List<Minat> _minatTerisi() => [for (final m in minat) if (!m.kosong) Minat(m.kampus.text.trim(), m.jurusan.text.trim())];

  // ---------------------------------------------------------------------------------------------
  // Isian awal

  String _pangkas(String v, int maks) => v.length > maks ? v.substring(0, maks) : v;

  void _isiMinat(List<Minat> daftar) {
    final isi = daftar.where((m) => m.kampus.isNotEmpty || m.jurusan.isNotEmpty).take(Kontrak.batasMinatMaks).toList();
    for (final b in minat) {
      b.buang();
    }
    minat
      ..clear()
      ..addAll(isi.isEmpty ? [BarisMinat()] : [for (final m in isi) BarisMinat(m.kampus, m.jurusan)]);
  }

  /// Isi dari profil akun. Kolom yang tidak ada di profil dibiarkan kosong.
  void isiDariProfil(Pengguna p) {
    nama.text = p.nama;
    noHp.text = p.noHp;
    alamat.text = p.alamat;
    kota.text = p.kota;
    if (!staf) {
      sekolah.text = p.sekolah;
      kelasSekolah = p.kelas.isEmpty ? null : p.kelas;
      _isiMinat(p.minat);
    }
    if (peserta) {
      tanggalLahir = p.tanggalLahir.isEmpty ? null : p.tanggalLahir;
      eligible = p.eligibleSnbp.isEmpty ? null : p.eligibleSnbp;
      nomorSnbp.text = p.nomorSnbp;
      namaWali.text = p.wali?.nama ?? '';
      hpWali.text = p.wali?.noHp ?? '';
    }
  }

  /// Isi dari pendaftaran sendiri (mode ubah). Persetujuan TIDAK diisi: harus dicentang lagi saat menyimpan.
  void isiDariPendaftar(PendaftarProgram s) {
    final d = s.data;
    nama.text = d.nama;
    if (d is DataStaf && staf) {
      noHp.text = d.noHp;
      alamat.text = d.alamat;
      kota.text = d.kota;
      kampus.text = d.kampus;
      jurusan.text = d.jurusan;
      angkatan.text = d.angkatan;
      pilihanMapel
        ..clear()
        ..addAll(d.pilihanMapel.take(Kontrak.batasPilihanMapelMaks));
      pengalaman.text = d.pengalaman;
    } else if (d is DataPeserta && !staf) {
      noHp.text = d.noHp;
      alamat.text = d.alamat;
      kota.text = d.kota;
      sekolah.text = d.sekolah;
      kelasSekolah = d.kelas.isEmpty ? null : d.kelas;
      _isiMinat(d.minat);
      if (peserta) {
        tanggalLahir = d.tanggalLahir.isEmpty ? null : d.tanggalLahir;
        eligible = d.eligibleSnbp.isEmpty ? null : d.eligibleSnbp;
        nomorSnbp.text = d.nomorSnbp;
        motivasi.text = d.motivasi;
        namaWali.text = d.wali?.nama ?? '';
        hpWali.text = d.wali?.noHp ?? '';
        hubunganWali.text = d.wali?.hubungan ?? '';
      }
    }
    for (final e in d.tambahan.entries) {
      jawaban(e.key).text = e.value;
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Draf (teks dan pilihan biasa; tanpa foto dan tanpa persetujuan)

  Map<String, Object?> keDraf() => {
    'v': 1,
    'teks': {
      'nama': nama.text,
      'noHp': noHp.text,
      'alamat': alamat.text,
      'kota': kota.text,
      'sekolah': sekolah.text,
      'nomorSnbp': nomorSnbp.text,
      'motivasi': motivasi.text,
      'namaWali': namaWali.text,
      'hpWali': hpWali.text,
      'hubunganWali': hubunganWali.text,
      'kampus': kampus.text,
      'jurusan': jurusan.text,
      'angkatan': angkatan.text,
      'pengalaman': pengalaman.text,
    },
    'minat': [
      for (final m in minat) {'kampus': m.kampus.text, 'jurusan': m.jurusan.text},
    ],
    'tambahan': {for (final e in _tambahan.entries) e.key: e.value.text},
    'pilih': {'kelasSekolah': kelasSekolah, 'tanggalLahir': tanggalLahir, 'eligible': eligible, 'pilihanMapel': pilihanMapel},
  };

  /// Pulihkan isian dari draf. Mengembalikan true bila ada yang dipulihkan. Draf yang rusak diabaikan.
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

      isi(nama, 'nama', 200);
      isi(noHp, 'noHp', 40);
      isi(alamat, 'alamat', 600);
      isi(kota, 'kota', 200);
      if (!staf) isi(sekolah, 'sekolah', 300);
      if (peserta) {
        isi(nomorSnbp, 'nomorSnbp', 60);
        isi(motivasi, 'motivasi', 6000);
        isi(namaWali, 'namaWali', 200);
        isi(hpWali, 'hpWali', 40);
        isi(hubunganWali, 'hubunganWali', 80);
      }
      if (staf) {
        isi(kampus, 'kampus', 200);
        isi(jurusan, 'jurusan', 200);
        isi(angkatan, 'angkatan', 8);
        isi(pengalaman, 'pengalaman', 2000);
      }
    }
    final m = draf['minat'];
    if (!staf && m is List) {
      final daftar = <Minat>[
        for (final e in m.take(Kontrak.batasMinatMaks))
          if (e is Map) Minat(teks(e['kampus'], 200), teks(e['jurusan'], 200)),
      ];
      if (daftar.any((x) => x.kampus.isNotEmpty || x.jurusan.isNotEmpty)) {
        _isiMinat(daftar);
        ada = true;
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
    if (p is Map) {
      if (!staf && p['kelasSekolah'] is String && (p['kelasSekolah'] as String).isNotEmpty) {
        kelasSekolah = p['kelasSekolah'] as String;
        ada = true;
      }
      if (peserta && p['tanggalLahir'] is String && Fase.tanggal(p['tanggalLahir'] as String) != null) {
        tanggalLahir = p['tanggalLahir'] as String;
        ada = true;
      }
      if (peserta && (p['eligible'] == 'ya' || p['eligible'] == 'tidak' || p['eligible'] == 'belumTahu')) {
        eligible = p['eligible'] as String;
        ada = true;
      }
      if (staf && p['pilihanMapel'] is List) {
        final daftar = [for (final e in p['pilihanMapel'] as List) if (e is String) e].take(Kontrak.batasPilihanMapelMaks).toList();
        if (daftar.isNotEmpty) {
          pilihanMapel
            ..clear()
            ..addAll(daftar);
          ada = true;
        }
      }
    }
    return ada;
  }

  /// Opsi kelas sekolah: daftar bawaan ditambah nilai yang sudah terisi bila di luar daftar.
  List<String> get opsiKelasSekolah => [...pilihanKelas, if (kelasSekolah != null && !pilihanKelas.contains(kelasSekolah)) kelasSekolah!];
}
