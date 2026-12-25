import 'dart:convert';

import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/bimbel/kontrak.dart';
import '../data/bimbel/model_program.dart' show Fase;
import '../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import '../data/bimbel/teks_persetujuan.dart';
import '../data/model.dart';
import '../data/providers.dart';
import '../data/wilayah.dart';
import '../layanan/batas_tulis.dart' show tulisanTertunda, tungguTulis;
import '../layanan/bimbel/fungsi_bimbel.dart';
import '../layanan/bimbel/galat_bimbel.dart';
import '../layanan/bimbel/lapor_foto.dart';
import '../tema.dart';
import '../util/bimbel/draf_form.dart';
import '../util/bimbel/gambar.dart' show FotoSiap;
import '../util/bimbel/jam_server.dart' show jamServerProvider;
import '../util/bimbel/validasi.dart' show rapiTeks;
import '../util/profil.dart';
import '../util/tanggal_lahir.dart';
import 'bimbel/foto_akun.dart';
import 'pilih_negara.dart';
import 'spanduk.dart';
import 'umum.dart' show LabelKolom, pembungkusTanggal, periksaUlangIsian, tampilkanPesanDi, tunjukkanDiLayar;

/// Teks persetujuan penyimpanan data di formulir profil.
const String teksSetujuProfil =
    'Aku setuju data ini digunakan Komunitas Kertas Kosong untuk keperluan bimbel, tryout, dan kegiatan komunitas, sesuai '
    'kebijakan privasi.';

/// Teks izin orang tua di formulir profil, hanya untuk pemilik akun di bawah 18 tahun.
const String teksIzinWaliProfil = 'Usiaku di bawah 18 tahun dan orang tua atau waliku sudah mengizinkan.';

/// Penyimpanan ditahan karena domisili belum bisa dipilih.
const String pesanWilayahBelumDimuat = 'Domisili belum bisa dipilih karena daftar wilayah belum termuat. Tunggu sebentar atau tekan Coba lagi.';

/// Paling banyak kiriman foto per penyimpanan, termasuk yang pertama.
const int maksKirimFoto = 3;

/// Jeda sebelum kiriman ulang foto ke-[ke] (1, 2). Diganti di tes.
final jedaKirimFotoProvider = Provider<Duration Function(int ke)>((ref) => (ke) => Duration(seconds: ke == 1 ? 2 : 5));

/// Satu pilihan kampus dan jurusan.
class _BarisMinat {
  _BarisMinat([String kampus = '', String jurusan = '']) : kampus = TextEditingController(text: kampus), jurusan = TextEditingController(text: jurusan);

  final TextEditingController kampus;
  final TextEditingController jurusan;

  bool get kosong => rapiTeks(kampus.text).isEmpty && rapiTeks(jurusan.text).isEmpty;

  /// Kampus dan jurusan yang sama: huruf besar-kecil dan spasi berlebih diabaikan.
  bool samaDengan(_BarisMinat lain) {
    String rapi(TextEditingController c) => rapiTeks(c.text).toLowerCase();
    return rapi(kampus) == rapi(lain.kampus) && rapi(jurusan) == rapi(lain.jurusan);
  }

  void buang() {
    kampus.dispose();
    jurusan.dispose();
  }
}

/// Isian satu jenjang kuliah.
class _IsianKuliah {
  _IsianKuliah(Kuliah? k)
    : kampus = TextEditingController(text: k?.kampus ?? ''),
      fakultas = TextEditingController(text: k?.fakultas ?? ''),
      prodi = TextEditingController(text: k?.prodi ?? ''),
      tahunMasuk = TextEditingController(text: k?.tahunMasuk ?? '');

  final TextEditingController kampus;
  final TextEditingController fakultas;
  final TextEditingController prodi;
  final TextEditingController tahunMasuk;

  Kuliah ambil() => Kuliah(
    kampus: rapiTeks(kampus.text),
    fakultas: rapiTeks(fakultas.text),
    prodi: rapiTeks(prodi.text),
    tahunMasuk: rapiTeks(tahunMasuk.text),
  );
}

/// Satu-satunya formulir profil akun, dipakai `/lengkapi-profil` dan `/profil`: foto profil, data diri, domisili, status
/// pendidikan, dan persetujuan. Semua wajib, sesuai `periksaProfil`; jenis kelamin juga wajib di sini walau `periksaProfil`
/// tidak memeriksanya, supaya akun lama tidak tertahan (A-176).
///
/// Menyimpan menulis dokumen profil dulu, baru foto (server menolak foto bila dokumennya belum ada). Di koneksi lambat formulir
/// menunggu sampai dokumennya sampai lalu mengirim fotonya sendiri, juga bila halamannya sudah ditinggalkan (A-196). Foto yang
/// gagal karena koneksi dikirim ulang otomatis; bila tetap gagal, kolom foto menampilkan sebabnya dan tombol kirim ulang
/// (A-187). [onTersimpan] dipanggil hanya bila keduanya berhasil.
///
/// Isian yang belum disimpan ditulis sebagai draf di tab ini ([kunciDrafProfil]), tanpa foto dan tanpa persetujuan, karena browser
/// ponsel sering memuat ulang tab yang ditinggal sebentar (A-196). Draf hilang begitu sampai di server atau formulirnya ditutup;
/// selama simpanannya masih menunggu server, menutup formulir belum membuangnya (A-198).
class FormProfil extends ConsumerStatefulWidget {
  const FormProfil({
    super.key,
    required this.uid,
    required this.email,
    this.awal,
    this.namaAwal = '',
    required this.tombol,
    this.validasiAwal = false,
    this.onTersimpan,
    this.onBerubah,
  });

  final String uid;
  final String email;

  /// Profil tersimpan; null bila dokumennya belum ada.
  final Pengguna? awal;

  /// Nama dari akun masuk, dipakai bila [awal] belum punya nama.
  final String namaAwal;
  final String tombol;

  /// Tandai kolom yang kurang sejak formulir dibuka.
  final bool validasiAwal;
  final VoidCallback? onTersimpan;

  /// Dipanggil saat isian mulai berbeda dari yang tersimpan (true) atau kembali sama, termasuk sesudah tersimpan (false).
  /// Halaman Profil dan Lengkapi profil memakainya untuk meminta konfirmasi sebelum perubahan yang belum disimpan terbuang.
  final ValueChanged<bool>? onBerubah;

  @override
  ConsumerState<FormProfil> createState() => _FormProfilState();
}

class _FormProfilState extends ConsumerState<FormProfil> {
  final _form = GlobalKey<FormState>();

  late final Pengguna? _awal = widget.awal;
  late final _nama = TextEditingController(text: (_awal?.nama ?? '').isEmpty ? widget.namaAwal : _awal!.nama);
  late final _noHp = TextEditingController(text: _awal?.noHp ?? '');
  late final _instagram = TextEditingController(text: _awal?.instagram ?? '');
  late final _kotaLuar = TextEditingController(text: _awal?.kotaLuar ?? '');
  late final _alamat = TextEditingController(text: _awal?.alamat ?? '');
  late final _kodePos = TextEditingController(text: _awal?.kodePos ?? '');
  late final _sekolah = TextEditingController(text: _awal?.sekolah ?? '');
  late final _tahunLulus = TextEditingController(text: _awal?.tahunLulus ?? '');
  late final _s1 = _IsianKuliah(_awal?.s1);
  late final _s2 = _IsianKuliah(_awal?.s2);
  late final List<_BarisMinat> _minat = _awalMinat();

  /// Kosong pada akun lama yang belum mengisinya (A-176): formulir menahan penyimpanan sampai dipilih.
  late String? _jenisKelamin = Kontrak.daftarJenisKelamin.contains(_awal?.jenisKelamin) ? _awal!.jenisKelamin : null;
  late String _tanggalLahir = _awal?.tanggalLahir ?? '';
  late bool _luar = _awal?.luarNegeri ?? false;
  late String? _negara = _isiAtauNull(_awal?.negara);
  late String? _provinsi = _isiAtauNull(_awal?.provinsi);
  late String? _kota = _isiAtauNull(_awal?.kota);
  late String? _jenjang = Kontrak.daftarJenjang.contains(_awal?.jenjang) ? _awal!.jenjang : null;
  late String? _kelas = Kontrak.daftarKelasSma.contains(_awal?.kelas) ? _awal!.kelas : null;

  bool _setuju = false;
  late bool _izinWali = _awal?.setujuWali ?? false;

  /// Profil yang terakhir pasti tersimpan menurut formulir ini. Hanya bedanya yang ditulis, jadi yang sementara itu diganti di
  /// perangkat lain tidak ikut tertimpa (A-196).
  Pengguna? _tersimpan;

  FotoSiap? _fotoBaru;
  bool _fotoTerunggah = false;
  bool _memprosesFoto = false;
  bool _menyimpan = false;
  KeadaanKirimFoto? _kirimFoto;

  /// Isian yang salah ditandai: sejak dibuka ([FormProfil.validasiAwal]) atau sesudah simpan pertama ditolak.
  late bool _tandai = widget.validasiAwal;

  static String? _isiAtauNull(String? v) => (v ?? '').isEmpty ? null : v;

  /// Kolom teks selain minat, menurut namanya di draf.
  late final Map<String, TextEditingController> _kolomTeks = {
    'nama': _nama,
    'noHp': _noHp,
    'instagram': _instagram,
    'kotaLuar': _kotaLuar,
    'alamat': _alamat,
    'kodePos': _kodePos,
    'sekolah': _sekolah,
    'tahunLulus': _tahunLulus,
    for (final (nama, k) in [('s1', _s1), ('s2', _s2)]) ...{
      '$nama.kampus': k.kampus,
      '$nama.fakultas': k.fakultas,
      '$nama.prodi': k.prodi,
      '$nama.tahunMasuk': k.tahunMasuk,
    },
  };

  /// Semua isian selain foto dan persetujuan.
  Map<String, Object?> _isian() => {
    for (final MapEntry(:key, :value) in _kolomTeks.entries) key: value.text,
    'minat': [for (final m in _minat) [m.kampus.text, m.jurusan.text]],
    'jenisKelamin': _jenisKelamin,
    'tanggalLahir': _tanggalLahir,
    'luar': _luar,
    'negara': _negara,
    'provinsi': _provinsi,
    'kota': _kota,
    'jenjang': _jenjang,
    'kelas': _kelas,
  };

  /// Jejak seluruh formulir, untuk [_laporBerubah]. [foto] false: seolah tidak ada foto baru yang belum terkirim.
  String _tanda({bool foto = true}) => jsonEncode([_isian(), _setuju, _izinWali, foto && _fotoBaru != null]);

  late String _tandaTersimpan;
  bool _berubahTerlapor = false;

  /// Isian dan foto yang masih menunggu koneksi untuk sampai di server; null bila tidak ada. Isiannya sudah diantre dan fotonya
  /// menyusul sendiri, jadi keluar dari halaman tidak membuangnya.
  String? _tandaTertunda;

  /// Simpanan sudah dikirim dan belum dijawab server. Antreannya hanya ada di memori tab ini, jadi drafnya belum boleh dibuang.
  bool _menungguServer = false;

  /// Draf di penyimpanan saat halaman ini ditutup selagi [_menungguServer].
  String? _drafDitinggal;

  // Dibaca di awal: foto bisa baru dikirim sesudah halaman ini tertutup, dan `ref` tidak boleh dipakai lagi saat itu.
  late final ProviderContainer _wadah;
  late final FungsiBimbel _fungsi;
  late final PelaporFoto _pelapor;
  late final Duration Function(int ke) _jedaKirim;
  late final PenyimpanDraf _penyimpanDraf;
  late final String _kunciDraf = kunciDrafProfil(widget.uid);

  /// Isi draf yang sekarang tersimpan; null bila formulir ini tidak punya draf.
  String? _tandaDraf;

  /// Ada isian yang dipulihkan dari draf, dan ada foto yang tidak ikut pulih.
  bool _isianPulih = false;
  bool _fotoHilang = false;

  /// Keterangan di atas formulir sesudah isiannya dipulihkan dari draf; null bila tidak ada lagi yang perlu disebut.
  String? get _keteranganPulih {
    final foto = _fotoHilang && _fotoBaru == null;
    return _isianPulih || foto ? 'Isianmu yang belum disimpan dipulihkan.${foto ? ' Foto perlu dipilih lagi.' : ''}' : null;
  }

  @override
  void initState() {
    super.initState();
    _wadah = ProviderScope.containerOf(context, listen: false);
    _fungsi = ref.read(fungsiBimbelProvider);
    _pelapor = ref.read(pelaporFotoProvider);
    _jedaKirim = ref.read(jedaKirimFotoProvider);
    _penyimpanDraf = ref.read(penyimpanDrafProvider);
    _tersimpan = _awal;
    _tandaTersimpan = _tanda();
    final draf = bacaDrafForm(_penyimpanDraf, _kunciDraf, sekarang: _sekarang());
    final cocok = draf != null && draf['dasar'] == _dasarDraf;
    if (cocok) _pulihkan(draf);
    // Yang dipakai ditulis lagi oleh [_laporBerubah]. Selama ada simpanan yang belum dijawab server, profil yang terbaca baru
    // salinan di perangkat: draf simpanan itu dibiarkan.
    if (cocok || tulisanTertunda.value == 0) hapusDrafForm(_penyimpanDraf, _kunciDraf);
  }

  /// Profil tersimpan yang menjadi dasar draf. Bila sudah berganti di tempat lain, drafnya tidak dipakai.
  String get _dasarDraf => jsonEncode(_tersimpan?.keSimpan());

  /// Ganti isian dengan [draf]. Nilai yang bentuknya tidak dikenal dilewati: tab bisa dimuat ulang ke versi portal yang lain.
  void _pulihkan(Map<String, Object?> draf) {
    for (final MapEntry(:key, :value) in _kolomTeks.entries) {
      if (draf[key] case final String teks) value.text = teks;
    }
    if (draf['minat'] case final List<Object?> daftar) {
      final minat = [for (final m in daftar) if (m case [final String kampus, final String jurusan]) _BarisMinat(kampus, jurusan)];
      if (minat.isNotEmpty) {
        for (final b in _minat) {
          b.buang();
        }
        _minat
          ..clear()
          ..addAll(minat);
      }
    }
    // Null juga isian: kabupaten/kota kosong sesudah provinsinya diganti.
    String? pilihan(String kunci, String? semula) => draf.containsKey(kunci) && draf[kunci] is String? ? draf[kunci] as String? : semula;
    _jenisKelamin = pilihan('jenisKelamin', _jenisKelamin);
    _tanggalLahir = pilihan('tanggalLahir', _tanggalLahir) ?? '';
    if (draf['luar'] case final bool luar) _luar = luar;
    _negara = pilihan('negara', _negara);
    _provinsi = pilihan('provinsi', _provinsi);
    _kota = pilihan('kota', _kota);
    _jenjang = pilihan('jenjang', _jenjang);
    _kelas = pilihan('kelas', _kelas);
    _fotoHilang = draf['foto'] == true;
    // Sama bila hanya persetujuan atau foto yang sempat diisi: tidak ada yang dipulihkan.
    _isianPulih = _tanda() != _tandaTersimpan;
  }

  /// Dipanggil setiap isian berubah: perbarui drafnya, dan kabari halaman ([FormProfil.onBerubah]) bila ada tidaknya perubahan
  /// berganti.
  void _laporBerubah() {
    if (!mounted) return;
    final tanda = _tanda();
    // Draf baru dibuang sesudah server menjawab: simpanan yang masih tertunda ikut hilang bila tabnya dimuat ulang.
    final isi = tanda == _tandaTersimpan ? null : {..._isian(), 'foto': _fotoBaru != null, 'dasar': _dasarDraf};
    final draf = isi == null ? null : jsonEncode(isi);
    if (draf != _tandaDraf) {
      _tandaDraf = draf;
      if (isi == null) {
        hapusDrafForm(_penyimpanDraf, _kunciDraf);
      } else {
        tulisDrafForm(_penyimpanDraf, _kunciDraf, isi, sekarang: _sekarang());
      }
    }
    final berubah = tanda != (_tandaTertunda ?? _tandaTersimpan);
    if (berubah == _berubahTerlapor) return;
    _berubahTerlapor = berubah;
    widget.onBerubah?.call(berubah);
  }

  List<_BarisMinat> _awalMinat() {
    final isi = (_awal?.minat ?? const <Minat>[]).where((m) => m.kampus.isNotEmpty || m.jurusan.isNotEmpty).take(Kontrak.batasMinatMaks).toList();
    return isi.isEmpty ? [_BarisMinat()] : [for (final m in isi) _BarisMinat(m.kampus, m.jurusan)];
  }

  DateTime _sekarang() => ref.read(jamServerProvider).sekarang();

  /// Persetujuan diminta bila belum pernah diberikan atau kebijakannya sudah berganti versi.
  bool get _perluSetuju => !(_tersimpan?.setujuData ?? false) || _tersimpan!.versiPersetujuan != Kontrak.versiKebijakan;

  @override
  void dispose() {
    if (_menungguServer) {
      // Halamannya bisa ditinggalkan tanpa ditanya. Drafnya dibuang [_simpan] begitu server menerimanya.
      _drafDitinggal = _penyimpanDraf.baca(_kunciDraf);
    } else if (_tandaDraf != null) {
      // Formulir ditutup pemiliknya, sesudah ditanya bila ada perubahan. Tab yang dimuat ulang browser tidak sampai ke sini.
      hapusDrafForm(_penyimpanDraf, _kunciDraf);
    }
    for (final c in _kolomTeks.values) {
      c.dispose();
    }
    for (final b in _minat) {
      b.buang();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------------------------
  // Simpan

  Pengguna _susun() {
    final sma = _jenjang == Kontrak.jenjangSma;
    final gapYear = _jenjang == Kontrak.jenjangGapYear;
    final s2 = _jenjang == Kontrak.jenjangS2;
    return Pengguna(
      uid: widget.uid,
      email: widget.email,
      peran: widget.awal?.peran ?? Peran.siswa,
      nama: rapiTeks(_nama.text),
      noHp: normalNoHpProfil(_noHp.text)!,
      instagram: normalInstagramProfil(_instagram.text)!,
      jenisKelamin: _jenisKelamin!,
      tanggalLahir: _tanggalLahir,
      negara: _luar ? _negara! : '',
      kotaLuar: _luar ? rapiTeks(_kotaLuar.text) : '',
      provinsi: _provinsi!,
      kota: _kota!,
      alamat: rapiTeks(_alamat.text),
      kodePos: rapiTeks(_kodePos.text),
      jenjang: _jenjang!,
      sekolah: sma || gapYear ? rapiTeks(_sekolah.text) : '',
      kelas: sma ? _kelas! : '',
      tahunLulus: gapYear ? rapiTeks(_tahunLulus.text) : '',
      minat: sma || gapYear ? [for (final b in _minat) if (!b.kosong) Minat(rapiTeks(b.kampus.text), rapiTeks(b.jurusan.text))] : const [],
      s1: _jenjang == Kontrak.jenjangS1 || s2 ? _s1.ambil() : null,
      s2: s2 ? _s2.ambil() : null,
      setujuData: true,
      setujuWali: dibawahUmur(_tanggalLahir, _sekarang()) && _izinWali,
      versiPersetujuan: Kontrak.versiKebijakan,
    );
  }

  /// Foto yang harus dikirim: foto baru, atau foto lama yang belum tercatat di dokumen profil (`adaFoto`).
  FotoSiap? _fotoUntukDikirim() {
    if (_fotoBaru != null) return _fotoBaru;
    if ((widget.awal?.adaFoto ?? false) || _fotoTerunggah) return null;
    final f = ref.read(fotoAkunProvider).value;
    final bytes = f?.bytes;
    return bytes == null ? null : (bytes: bytes, lebar: 0, tinggi: 0, tipe: f!.tipe);
  }

  bool get _adaFoto => _fotoBaru != null || _fotoTerunggah || (widget.awal?.adaFoto ?? false) || ref.read(fotoAkunProvider).value?.bytes != null;

  /// Periksa semua kolom; bila ada yang salah, gulir ke yang paling atas.
  bool _periksa(ScaffoldMessengerState pesan) {
    final salah = _form.currentState!.validateGranularly();
    if (salah.isEmpty) return true;
    setState(() => _tandai = true);
    double atas(FormFieldState<Object?> f) {
      final kotak = f.context.findRenderObject();
      return kotak is RenderBox && kotak.hasSize ? kotak.localToGlobal(Offset.zero).dy : double.infinity;
    }

    final pertama = salah.reduce((a, b) => atas(a) <= atas(b) ? a : b);
    tunjukkanDiLayar(pertama.context);
    tampilkanPesanDi(pesan, 'Masih ada isian yang belum lengkap atau belum benar.', galat: true);
    return false;
  }

  Future<void> _simpan() async {
    if (_menyimpan || _memprosesFoto) return;
    // Disimpan dulu: setelah dokumen tertulis, router bisa menutup halaman ini sebelum foto selesai dikirim.
    final pesan = ScaffoldMessenger.of(context);
    if (!_periksa(pesan)) return;
    final repo = ref.read(repoProvider);
    final profil = _susun();
    final dikirim = _tanda();
    final tanda = _tanda(foto: false);
    final foto = _fotoUntukDikirim();
    setState(() {
      _menyimpan = true;
      _kirimFoto = null;
    });
    _menungguServer = true;
    try {
      await tungguTulis(
        () => repo.simpanProfil(
          profil,
          // Profil di [widget] ikut dilihat: dokumennya bisa baru dibuat di perangkat lain.
          baru: _tersimpan == null && widget.awal == null,
          sebelum: _tersimpan,
          catatSetuju: _perluSetuju || (profil.setujuWali && !_tersimpan!.setujuWali),
        ),
        tertunda: () {
          _tandaTertunda = dikirim;
          if (mounted) setState(() {});
        },
      );
      _tersimpan = profil;
      _tandaTersimpan = tanda;
    } catch (e) {
      // Sempat tertunda: jawabannya bisa datang saat ponselnya sedang tidak dilihat, jadi pesannya menunggu sampai ditutup.
      tampilkanPesanDi(pesan, 'Profil belum tersimpan. ${GalatBimbel.dari(e).pesan}', galat: true, menetap: _tandaTertunda != null);
      if (mounted) {
        setState(() {
          _menyimpan = false;
          _tandaTertunda = null;
        });
      }
      return;
    } finally {
      _menungguServer = false;
    }
    if (mounted) {
      setState(() {
        _tandaTertunda = null;
        _isianPulih = _fotoHilang = false;
      });
    } else if (_drafDitinggal != null && _penyimpanDraf.baca(_kunciDraf) == _drafDitinggal) {
      // Berbeda berarti formulir yang dibuka sesudahnya sudah menulis drafnya sendiri.
      hapusDrafForm(_penyimpanDraf, _kunciDraf);
    }
    await _kirimFotoLaluSelesai(foto, pesan);
  }

  /// Tombol **Kirim ulang foto**: isian profil sudah tersimpan, jadi hanya fotonya yang dikirim.
  Future<void> _kirimUlangFoto() async {
    if (_menyimpan || _memprosesFoto) return;
    final foto = _fotoUntukDikirim();
    if (foto == null) return;
    final pesan = ScaffoldMessenger.of(context);
    setState(() {
      _menyimpan = true;
      _kirimFoto = null;
    });
    await _kirimFotoLaluSelesai(foto, pesan);
  }

  /// Bagian akhir penyimpanan, sesudah dokumen profil tersimpan: kirim [foto] (bila ada), lalu selesai. Kegagalan foto
  /// menetap di kolom foto; bila halaman sudah ditinggalkan, tampil sebagai pesan yang menunggu ditutup.
  Future<void> _kirimFotoLaluSelesai(FotoSiap? foto, ScaffoldMessengerState pesan) async {
    if (foto != null) {
      final galat = await _kirimDenganUlang(foto);
      if (galat != null) {
        if (!mounted) {
          tampilkanPesanDi(pesan, 'Data profil tersimpan, tetapi foto belum terkirim. ${galat.pesan}', galat: true, menetap: true);
          return;
        }
        setState(() {
          _menyimpan = false;
          _kirimFoto = GagalKirimFoto(galat.pesan, jaringan: galatSementara(galat), bisaUlang: galat.kode != 'invalid-argument');
        });
        _laporBerubah();
        return;
      }
      _fotoTerunggah = true;
      // Juga bila halamannya sudah ditinggalkan: formulir pendaftaran di bawahnya masih menampilkan foto yang lama.
      _wadah.invalidate(fotoAkunProvider);
    }
    if (mounted) {
      setState(() {
        _menyimpan = false;
        _kirimFoto = null;
        if (foto != null) _fotoBaru = null;
      });
      // Isian yang diubah selama atau sesudah penyimpanan belum tersimpan: tetap di halaman ini supaya tidak terbuang.
      final adaPerubahan = _tanda() != _tandaTersimpan;
      final simpanLagi = '${foto == null ? 'Profil tersimpan' : 'Foto terkirim'}. Simpan lagi untuk menyimpan perubahan isianmu.';
      tampilkanPesanDi(pesan, adaPerubahan ? simpanLagi : 'Profil tersimpan.');
      _laporBerubah();
      if (!adaPerubahan) widget.onTersimpan?.call();
    } else {
      tampilkanPesanDi(pesan, 'Profil tersimpan.');
    }
  }

  /// Kirim [foto], diulang untuk [galatSementara] sampai [maksKirimFoto] kali. Aman diulang: server menimpa foto yang sama.
  /// Null bila berhasil; galat terakhir bila gagal (juga dicatat lewat [PelaporFoto]). Halaman yang ditinggalkan tidak
  /// mengirim lagi: akun yang masuk bisa sudah berganti.
  Future<GalatBimbel?> _kirimDenganUlang(FotoSiap foto) async {
    final jam = Stopwatch()..start();
    for (var ke = 1; ; ke++) {
      try {
        await _fungsi.simpanFotoAkun(foto);
        return null;
      } catch (e) {
        final g = GalatBimbel.dari(e);
        if (galatSementara(g) && ke < maksKirimFoto && mounted) {
          setState(() => _kirimFoto = MengirimUlangFoto(ke + 1, maksKirimFoto));
          await Future<void>.delayed(_jedaKirim(ke));
          if (mounted) continue;
        }
        _pelapor.catat(tahap: Kontrak.tahapFotoKirim, kode: g.kode, ukuran: foto.bytes.length, percobaan: ke, lama: jam.elapsed);
        return g;
      }
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Potongan

  Widget _teks({
    required String kunci,
    required TextEditingController controller,
    required String label,
    required String? Function(String?) validator,
    String? petunjuk,
    String? bantuan,
    int? batas,
    TextInputType? jenis,
    int maksBaris = 1,
    List<String>? isiOtomatis,
    bool ejaan = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s3),
    child: TextFormField(
      key: ValueKey(kunci),
      controller: controller,
      maxLength: batas,
      // Teks yang kepanjangan tidak dipotong diam-diam; [validator] yang menolaknya. Kolom angka pendek tetap berhenti sendiri.
      maxLengthEnforcement: batas != null && batas > 5 ? MaxLengthEnforcement.none : null,
      maxLines: maksBaris,
      minLines: 1,
      keyboardType: jenis ?? (maksBaris > 1 ? TextInputType.multiline : null),
      autofillHints: isiOtomatis,
      autocorrect: ejaan,
      enableSuggestions: ejaan,
      decoration: InputDecoration(label: LabelKolom(label), hintText: petunjuk, helperText: bantuan, helperMaxLines: 3, errorMaxLines: 3, counterText: ''),
      validator: validator,
    ),
  );

  Widget _pilihan({
    Key? key,
    required String label,
    required String? nilai,
    required List<String> daftar,
    required ValueChanged<String?>? onChanged,
    required String pesanKosong,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s3),
    child: DropdownButtonFormField<String>(
      key: key,
      style: Theme.of(context).textTheme.bodyLarge,
      initialValue: daftar.contains(nilai) ? nilai : null,
      decoration: InputDecoration(label: LabelKolom(label), errorMaxLines: 3),
      // Nama panjang dipotong di kolom, tetap utuh di daftar pilihan.
      isExpanded: true,
      menuMaxHeight: 360,
      selectedItemBuilder: (context) => [for (final x in daftar) Text(x, maxLines: 1, overflow: TextOverflow.ellipsis)],
      items: [for (final x in daftar) DropdownMenuItem(value: x, child: Text(x))],
      onChanged: onChanged,
      validator: (v) => v == null ? pesanKosong : null,
    ),
  );

  Widget _subjudul(String judul, {String? keterangan, double atas = Jarak.s5}) {
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(top: atas, bottom: Jarak.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(judul, style: tema.titleSmall)),
          if (keterangan != null) ...[const SizedBox(height: Jarak.s1), Text(keterangan, style: tema.bodySmall)],
        ],
      ),
    );
  }

  /// Dua pilihan, wajib dipilih (A-176).
  Widget _kolomJenisKelamin() {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s3),
      child: FormField<String>(
        key: const ValueKey('profil-jenis-kelamin'),
        initialValue: _jenisKelamin,
        validator: (_) => cekJenisKelamin(_jenisKelamin),
        builder: (f) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Jenis kelamin', style: tema.textTheme.bodySmall?.copyWith(color: f.hasError ? tema.colorScheme.error : Warna.teksRedup)),
            RadioGroup<String>(
              groupValue: _jenisKelamin,
              onChanged: (v) {
                setState(() => _jenisKelamin = v);
                f.didChange(v);
              },
              child: Column(
                children: [
                  for (final j in Kontrak.daftarJenisKelamin)
                    RadioListTile<String>(key: ValueKey('profil-jenis-kelamin-$j'), value: j, title: Text(labelJenisKelamin[j]!), contentPadding: EdgeInsets.zero),
                ],
              ),
            ),
            if (f.hasError) Text(f.errorText!, style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.error)),
          ],
        ),
      ),
    );
  }

  Future<void> _pilihTanggal() async {
    final sekarang = _sekarang();
    final tahun = tahunWib(sekarang);
    final termuda = tahun - Kontrak.batasUsiaPesertaMin;
    final tertua = tahun - Kontrak.batasUsiaPesertaMaks;
    // Tanpa tanggal yang sah kolomnya kosong: tanggal karangan akan tersimpan hanya dengan menekan OKE.
    final awal = tanggalLahirValid(_tanggalLahir, sekarang) ? Fase.tanggal(_tanggalLahir) : null;
    final t = await showDatePicker(
      context: context,
      initialDate: awal,
      currentDate: DateTime(tahun),
      firstDate: DateTime(tertua),
      lastDate: DateTime(termuda, 12, 31),
      initialEntryMode: DatePickerEntryMode.input,
      calendarDelegate: KalenderTanggalLahir(tahunIni: tahun),
      keyboardType: TextInputType.number,
      helpText: 'Tanggal lahir',
      fieldLabelText: 'Tanggal lahir (hh/bb/tttt)',
      errorFormatText: 'Tulis seperti 15/08/2008.',
      errorInvalidText: 'Tahun lahir harus $tertua sampai $termuda.',
      builder: pembungkusTanggal,
    );
    if (t != null && mounted) setState(() => _tanggalLahir = DateFormat('yyyy-MM-dd').format(t));
  }

  Widget _kolomTanggalLahir() {
    final tanggal = Fase.tanggal(_tanggalLahir);
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s3),
      child: FormField<String>(
        key: ValueKey('profil-tanggal-lahir-$_tanggalLahir'),
        initialValue: _tanggalLahir,
        validator: (_) => cekTanggalLahir(_tanggalLahir, _sekarang()),
        builder: (f) => Semantics(
          container: true,
          button: true,
          label: 'Tanggal lahir',
          child: InkWell(
            onTap: _pilihTanggal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: InputDecorator(
                decoration: InputDecoration(labelText: 'Tanggal lahir', errorText: f.errorText, errorMaxLines: 3, suffixIcon: const Icon(Icons.calendar_month)),
                child: Text(tanggal == null ? (_tanggalLahir.isEmpty ? 'Pilih tanggal' : _tanggalLahir) : DateFormat('d MMMM y', 'id_ID').format(tanggal)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _domisili() {
    final wilayah = ref.watch(wilayahProvider);
    final w = wilayah.value;
    return [
      _subjudul('Domisili'),
      RadioGroup<bool>(
        groupValue: _luar,
        onChanged: (v) => setState(() => _luar = v ?? false),
        child: const Column(
          children: [
            RadioListTile<bool>(key: ValueKey('profil-domisili-indonesia'), value: false, title: Text('Tinggal di Indonesia'), contentPadding: EdgeInsets.zero),
            RadioListTile<bool>(key: ValueKey('profil-domisili-luar'), value: true, title: Text('Tinggal di luar negeri'), contentPadding: EdgeInsets.zero),
          ],
        ),
      ),
      const SizedBox(height: Jarak.s2),
      if (w == null)
        // Tanpa daftar tidak ada kolom provinsi, kota, dan negara, jadi isian inilah yang menahan penyimpanan.
        FormField<bool>(
          validator: (_) => _provinsi == null || _kota == null || (_luar && _negara == null) ? pesanWilayahBelumDimuat : null,
          builder: (f) => Padding(
            padding: const EdgeInsets.only(bottom: Jarak.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (wilayah.hasError) const Text('Daftar wilayah gagal dimuat.') else const LinearProgressIndicator(),
                if (f.hasError) ...[
                  const SizedBox(height: Jarak.s2),
                  Text(f.errorText!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.salah)),
                ],
                if (wilayah.hasError || f.hasError)
                  TextButton(onPressed: () => ref.invalidate(wilayahProvider), child: const Text('Coba lagi')),
              ],
            ),
          ),
        )
      else ...[
        if (_luar) ...[
          KolomNegara(
            key: const ValueKey('profil-negara'),
            nilai: _negara,
            daftar: w.negara,
            onChanged: (v) => setState(() => _negara = v),
            pesanKosong: 'Pilih negara tempat tinggalmu.',
          ),
          _teks(
            kunci: 'profil-kota-luar',
            controller: _kotaLuar,
            label: 'Kota atau negara bagian',
            batas: Kontrak.batasKotaMaks,
            validator: (v) => cekTeksProfil(v, 'Kota atau negara bagian', Kontrak.batasKotaMaks),
          ),
          _subjudul('Alamat di Indonesia', keterangan: 'Alamat rumah atau keluarga di Indonesia.', atas: Jarak.s2),
        ],
        _pilihan(
          key: const ValueKey('profil-provinsi'),
          label: 'Provinsi',
          nilai: _provinsi,
          daftar: w.provinsi.keys.toList(),
          onChanged: (v) => setState(() {
            if (v == _provinsi) return;
            _provinsi = v;
            _kota = null;
          }),
          pesanKosong: 'Pilih provinsi.',
        ),
        // Daftar kabupaten/kota ikut provinsi: kunci baru supaya pilihan lama tidak terbawa.
        KeyedSubtree(
          key: const ValueKey('profil-kota'),
          child: _pilihan(
            key: ValueKey('kota-${_provinsi ?? ''}'),
            label: 'Kabupaten/kota',
            nilai: _kota,
            daftar: w.provinsi[_provinsi] ?? const [],
            onChanged: _provinsi == null ? null : (v) => setState(() => _kota = v),
            pesanKosong: _provinsi == null ? 'Pilih provinsi dulu, lalu kabupaten/kota.' : 'Pilih kabupaten atau kota.',
          ),
        ),
      ],
      _teks(
        kunci: 'profil-alamat',
        controller: _alamat,
        label: 'Alamat lengkap',
        petunjuk: 'Jalan, nomor, RT/RW, desa, kecamatan',
        batas: Kontrak.batasAlamatMaks,
        maksBaris: 4,
        validator: cekAlamat,
      ),
      _teks(
        kunci: 'profil-kodepos',
        controller: _kodePos,
        label: 'Kode pos',
        batas: 5,
        jenis: TextInputType.number,
        isiOtomatis: const [AutofillHints.postalCode],
        validator: cekKodePos,
      ),
      Text(
        'Daftar wilayah: idn-area-data oleh Fityan (lisensi ODbL 1.0). Daftar negara: Unicode CLDR.',
        key: const ValueKey('profil-atribusi-wilayah'),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teksRedup),
      ),
    ];
  }

  String? _cekMinat(_BarisMinat b, {required bool jurusan}) {
    final i = _minat.indexOf(b);
    // Baru dihapus: kolomnya bisa masih terdaftar di Form.
    if (i < 0) return null;
    final isi = rapiTeks((jurusan ? b.jurusan : b.kampus).text);
    if (isi.length > Kontrak.batasMinatTeksMaks) return 'Paling banyak ${Kontrak.batasMinatTeksMaks} karakter.';
    if (isi.isEmpty) return i == 0 || !b.kosong ? '${jurusan ? 'Jurusan' : 'Kampus'} wajib diisi.' : null;
    if (jurusan) return null;
    final kembar = _minat.indexWhere(b.samaDengan);
    return kembar < i ? 'Pilihan ini sama dengan pilihan ${kembar + 1}.' : null;
  }

  Widget _barisMinat(int i) {
    final b = _minat[i];
    return Column(
      key: ObjectKey(b),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Pilihan ${i + 1}',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta900),
              ),
            ),
            if (_minat.length > 1)
              IconButton(tooltip: 'Hapus pilihan ${i + 1}', onPressed: () => setState(() => _minat.removeAt(i).buang()), icon: const Icon(Icons.close)),
          ],
        ),
        const SizedBox(height: Jarak.s1),
        _teks(
          kunci: 'profil-minat-jurusan-$i',
          controller: b.jurusan,
          label: 'Jurusan',
          petunjuk: 'Contoh: Kedokteran',
          batas: Kontrak.batasMinatTeksMaks,
          validator: (_) => _cekMinat(b, jurusan: true),
        ),
        _teks(
          kunci: 'profil-minat-kampus-$i',
          controller: b.kampus,
          label: 'Kampus',
          petunjuk: 'Contoh: Universitas Airlangga',
          batas: Kontrak.batasMinatTeksMaks,
          validator: (_) => _cekMinat(b, jurusan: false),
        ),
      ],
    );
  }

  List<Widget> _daftarMinat() => [
    _subjudul('Minat jurusan dan kampus', keterangan: 'Isi 1-${Kontrak.batasMinatMaks} pilihan, urut dari yang paling diminati.', atas: Jarak.s2),
    for (var i = 0; i < _minat.length; i++) _barisMinat(i),
    if (_minat.length < Kontrak.batasMinatMaks)
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('profil-tambah-minat'),
          onPressed: () => setState(() => _minat.add(_BarisMinat())),
          icon: const Icon(Icons.add),
          label: const Text('Tambah pilihan'),
        ),
      ),
  ];

  List<Widget> _kuliah(String awalan, String judul, _IsianKuliah isi) => [
    _subjudul(judul, atas: Jarak.s2),
    _teks(
      kunci: 'profil-$awalan-kampus',
      controller: isi.kampus,
      label: 'Kampus',
      batas: Kontrak.batasKampusMaks,
      validator: (v) => cekTeksProfil(v, 'Kampus', Kontrak.batasKampusMaks),
    ),
    _teks(
      kunci: 'profil-$awalan-fakultas',
      controller: isi.fakultas,
      label: 'Fakultas',
      batas: Kontrak.batasFakultasMaks,
      validator: (v) => cekTeksProfil(v, 'Fakultas', Kontrak.batasFakultasMaks),
    ),
    _teks(
      kunci: 'profil-$awalan-prodi',
      controller: isi.prodi,
      label: 'Program studi',
      batas: Kontrak.batasProdiMaks,
      validator: (v) => cekTeksProfil(v, 'Program studi', Kontrak.batasProdiMaks),
    ),
    _teks(
      kunci: 'profil-$awalan-tahun',
      controller: isi.tahunMasuk,
      label: 'Tahun masuk',
      petunjuk: 'Contoh: 2023',
      batas: 4,
      jenis: TextInputType.number,
      validator: (v) => cekTahun(v, 'Tahun masuk', _sekarang()),
    ),
  ];

  List<Widget> _status() => [
    _subjudul('Status pendidikan', keterangan: 'Pilih yang paling sesuai sekarang. D3 dan D4 masuk pilihan S1.'),
    FormField<String>(
      validator: (_) => _jenjang == null ? 'Pilih statusmu.' : null,
      builder: (f) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RadioGroup<String>(
            groupValue: _jenjang,
            onChanged: (v) {
              setState(() => _jenjang = v);
              f.didChange(v);
            },
            child: Column(
              children: [
                for (final j in Kontrak.daftarJenjang)
                  RadioListTile<String>(key: ValueKey('profil-jenjang-$j'), value: j, title: Text(labelJenjang[j]!), contentPadding: EdgeInsets.zero),
              ],
            ),
          ),
          if (f.hasError) Text(f.errorText!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
        ],
      ),
    ),
    const SizedBox(height: Jarak.s2),
    if (_jenjang == Kontrak.jenjangSma || _jenjang == Kontrak.jenjangGapYear) ...[
      _teks(
        kunci: 'profil-sekolah',
        controller: _sekolah,
        label: 'Asal sekolah',
        petunjuk: 'Contoh: SMA Negeri 1 Dukun',
        batas: Kontrak.batasSekolahMaks,
        validator: (v) => cekTeksProfil(v, 'Asal sekolah', Kontrak.batasSekolahMaks),
      ),
      if (_jenjang == Kontrak.jenjangSma)
        _pilihan(
          key: const ValueKey('profil-kelas'),
          label: 'Kelas',
          nilai: _kelas,
          daftar: Kontrak.daftarKelasSma,
          onChanged: (v) => setState(() => _kelas = v),
          pesanKosong: 'Pilih kelas.',
        )
      else
        _teks(
          kunci: 'profil-tahun-lulus',
          controller: _tahunLulus,
          label: 'Tahun lulus',
          petunjuk: 'Contoh: 2026',
          batas: 4,
          jenis: TextInputType.number,
          validator: (v) => cekTahun(v, 'Tahun lulus', _sekarang()),
        ),
      ..._daftarMinat(),
    ],
    if (_jenjang == Kontrak.jenjangS1) ..._kuliah('s1', 'Kuliah S1', _s1),
    if (_jenjang == Kontrak.jenjangS2) ...[..._kuliah('s1', 'Kuliah S1', _s1), ..._kuliah('s2', 'Kuliah S2', _s2)],
  ];

  Widget _persetujuan() {
    final anak = dibawahUmur(_tanggalLahir, _sekarang());
    if (!_perluSetuju && !anak) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Jarak.s5),
      child: FormField<bool>(
        validator: (_) {
          if (_perluSetuju && !_setuju) return 'Centang persetujuan untuk melanjutkan.';
          if (dibawahUmur(_tanggalLahir, _sekarang()) && !_izinWali) return 'Centang izin orang tua atau wali untuk melanjutkan.';
          return null;
        },
        builder: (field) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Persetujuan dikelompokkan dalam satu kotak supaya terbaca sebagai satu langkah sebelum menyimpan.
            Material(
              color: Warna.tinta50,
              shape: RoundedRectangleBorder(borderRadius: Sudut.rSedang, side: BorderSide(color: field.hasError ? Warna.salah : Warna.garis)),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Jarak.s2, Jarak.s1, Jarak.s3, Jarak.s1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_perluSetuju)
                      CheckboxListTile(
                        key: const ValueKey('profil-setuju-data'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        titleAlignment: ListTileTitleAlignment.top,
                        value: _setuju,
                        onChanged: (v) {
                          setState(() => _setuju = v ?? false);
                          field.didChange(v);
                        },
                        title: const Text(teksSetujuProfil),
                      ),
                    if (anak)
                      CheckboxListTile(
                        key: const ValueKey('profil-setuju-wali'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        titleAlignment: ListTileTitleAlignment.top,
                        value: _izinWali,
                        onChanged: (v) {
                          setState(() => _izinWali = v ?? false);
                          field.didChange(v);
                        },
                        title: const Text(teksIzinWaliProfil),
                      ),
                    TextButton.icon(
                      onPressed: () => launchUrl(Uri.parse(TeksPersetujuan.urlPrivasi)),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Baca kebijakan privasi'),
                    ),
                  ],
                ),
              ),
            ),
            if (field.hasError) ...[
              const SizedBox(height: Jarak.s2),
              Text(field.errorText!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.salah)),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Foto dipantau di sini juga, supaya pemeriksaan wajib foto membaca nilai terbaru.
    ref.watch(fotoAkunProvider);
    final sibuk = _menyimpan || _memprosesFoto;
    // Sebagian isian (tanggal, pilihan, foto) berubah lewat setState, sedangkan ketikan hanya lewat Form.onChanged.
    WidgetsBinding.instance.addPostFrameCallback((_) => _laporBerubah());
    if (_tandai) periksaUlangIsian(_form);
    return Form(
      key: _form,
      onChanged: () {
        _laporBerubah();
        if (_tandai) periksaUlangIsian(_form);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_keteranganPulih case final pesan?) ...[Spanduk(ikon: Icons.restore, pesan: pesan), const SizedBox(height: Jarak.s4)],
          _subjudul('Foto profil', atas: 0),
          FormField<bool>(
            validator: (_) => _adaFoto ? null : 'Foto profil wajib diunggah.',
            builder: (f) => KolomFotoProfil(
              pilihan: _fotoBaru,
              aktif: !_menyimpan,
              galat: _adaFoto ? null : f.errorText,
              kirim: _kirimFoto,
              onKirimUlang: _kirimUlangFoto,
              onMemproses: (v) => setState(() => _memprosesFoto = v),
              onPilih: (foto) {
                setState(() {
                  _fotoBaru = foto;
                  _kirimFoto = null;
                });
                f.didChange(true);
              },
            ),
          ),
          _subjudul('Data diri'),
          _teks(
            kunci: 'profil-nama',
            controller: _nama,
            label: 'Nama lengkap',
            batas: Kontrak.batasNamaMaks,
            isiOtomatis: const [AutofillHints.name],
            validator: cekNamaProfil,
          ),
          _kolomJenisKelamin(),
          _teks(
            kunci: 'profil-nohp',
            controller: _noHp,
            label: 'Nomor WhatsApp',
            petunjuk: '08xxxxxxxxxx',
            bantuan: 'Nomor luar negeri ditulis dengan tanda tambah dan kode negara.',
            jenis: TextInputType.phone,
            batas: 24,
            isiOtomatis: const [AutofillHints.telephoneNumber],
            validator: cekNoHpProfil,
          ),
          _teks(
            kunci: 'profil-instagram',
            controller: _instagram,
            label: 'Username Instagram',
            petunjuk: 'nama.kamu',
            bantuan: 'Tanpa tanda @. Tautan profil juga boleh ditempel di sini.',
            jenis: TextInputType.url,
            ejaan: false,
            // Longgar supaya tautan yang ditempel tidak terpotong sebelum dinormalkan.
            batas: 200,
            validator: cekInstagramProfil,
          ),
          _kolomTanggalLahir(),
          ..._domisili(),
          ..._status(),
          _persetujuan(),
          const SizedBox(height: Jarak.s5),
          if (_tandaTertunda != null) ...[
            const Spanduk(
              nada: Nada.peringatan,
              pesan: 'Koneksi lambat atau terputus. Profilmu tersimpan sendiri begitu tersambung. Jangan tutup tab ini.',
              umumkan: true,
            ),
            const SizedBox(height: Jarak.s4),
          ],
          FilledButton(
            key: const ValueKey('tombol-simpan-profil'),
            onPressed: sibuk ? null : _simpan,
            child: _menyimpan ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(widget.tombol),
          ),
        ],
      ),
    );
  }
}
