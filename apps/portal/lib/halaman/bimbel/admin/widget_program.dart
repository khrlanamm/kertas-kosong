import 'package:flutter/services.dart' show FilteringTextInputFormatter, TextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/jadwal_grid.dart' show awalHariWib, geserTanggal;
import '../../../util/waktu.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/konten.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';

// Bagian bersama editor program admin: kontrak antara kerangka editor dan tiap langkah, dan widget kecil yang dipakai
// beberapa langkah (tombol tanggal, penyimpan, editor Markdown, dialog salin).

/// Pesan server untuk token konkurensi yang basi (kontrak bagian 8.3).
const String pesanKonflikSimpan = 'Data sudah diubah orang lain. Muat ulang.';

/// Pengganti [pesanKonflikSimpan] bila tokennya basi karena simpanan admin ini sendiri yang belum tampak di dokumen program.
const String pesanTungguSimpanan = 'Perubahan sebelumnya mungkin sudah tersimpan. Tunggu sebentar, lalu coba lagi.';

/// Apakah [galat] adalah galat konflik token `simpan`.
bool galatKonflik(Object galat) => GalatBimbel.dari(galat).pesan == pesanKonflikSimpan;

/// Mengirim satu langkah ke `kelolaProgram.simpan`. Mengembalikan null bila berhasil, selain itu pesan galat Indonesia.
/// [diam] true: galat tidak ditampilkan sebagai pesan (pemanggil menampilkannya sendiri, mis. dalam dialog).
typedef SimpanLangkah = Future<String?> Function(Map<String, Object?> perubahan, {String? konfirmasi, bool diam});

/// Permintaan membuka satu bagian di dalam langkah (mis. tab peran `tentor` di Pendaftaran), dari tautan panel kesiapan atau
/// query `bagian`. [nomor] naik di setiap permintaan, jadi permintaan bagian yang sama untuk kedua kalinya (sesudah admin
/// pindah tab sendiri) tetap dikenali sebagai permintaan baru.
@immutable
class PermintaanBagian {
  const PermintaanBagian(this.bagian, this.nomor);

  final String bagian;
  final int nomor;
}

/// Yang diberikan kerangka editor ke setiap langkah.
class KonteksLangkah {
  const KonteksLangkah({
    required this.program,
    required this.bacaSaja,
    required this.simpan,
    required this.padaBerubah,
    required this.padaTulisSendiri,
    this.padaPertemuanSelaras,
    this.bagian,
    this.peringatanBagian = const {},
  });

  final ProgramBimbel program;

  /// Program selesai atau sedang dihapus: semua isian nonaktif.
  final bool bacaSaja;
  final SimpanLangkah simpan;

  /// Dipanggil langkah saat ada atau tidaknya perubahan yang belum disimpan berganti.
  final ValueChanged<bool> padaBerubah;

  /// Untuk aksi di luar [simpan] yang membuat server memperbarui dokumen program: `true` sebelum memanggil (versi
  /// berikutnya milik admin ini sendiri), `false` bila server menolaknya. Jawaban yang hilang bukan penolakan.
  final ValueChanged<bool> padaTulisSendiri;

  /// Dipanggil langkah Struktur sesudah pertemuan berhasil diselaraskan: catatan server yang menyuruh menyelaraskan tidak
  /// berlaku lagi.
  final VoidCallback? padaPertemuanSelaras;

  /// Bagian langkah yang diminta dibuka (lihat [PermintaanBagian]); null bila tidak ada.
  final PermintaanBagian? bagian;

  /// Jumlah butir kesiapan per bagian langkah ini (mis. `{'tentor': 2}` di langkah Pendaftaran), untuk lencana tab bagian.
  final Map<String, int> peringatanBagian;
}

/// Saluran laporan "ada perubahan yang belum disimpan" untuk langkah yang tidak memakai [KonteksLangkah] (Jadwal, Penempatan,
/// editor Hadiah dan Kabar). Editor program memasangnya di atas isi langkah; di luar editor (mis. halaman `/admin/kabar` atau
/// tes langkah mandiri) saluran ini tidak ada dan laporan diabaikan. Langkah melapor lewat [LaporBerubah].
class SaluranBerubah extends InheritedWidget {
  const SaluranBerubah({super.key, required this.padaBerubah, required super.child});

  final ValueChanged<bool> padaBerubah;

  /// Tanpa mendaftar sebagai pendengar: laporan tidak perlu membangun ulang langkah saat saluran berganti.
  static SaluranBerubah? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<SaluranBerubah>();

  @override
  bool updateShouldNotify(SaluranBerubah lama) => false;
}

/// Pelapor perubahan untuk State langkah: panggil [laporBerubah] setiap build (atau setiap keadaan berganti). Laporan dikirim
/// sesudah frame (aman dipanggil dari build), nilai yang sama tidak dikirim ulang, dan langkah yang dibuang saat masih
/// melaporkan perubahan melaporkan `false` sesudah frame.
mixin LaporBerubah<T extends StatefulWidget> on State<T> {
  SaluranBerubah? _saluran;
  bool _terkirim = false;
  bool _terbaru = false;
  bool _menunggu = false;

  void laporBerubah(bool berubah) {
    _terbaru = berubah;
    if (mounted) _saluran = SaluranBerubah.maybeOf(context);
    if (_menunggu || _saluran == null || _terbaru == _terkirim) return;
    _menunggu = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _menunggu = false;
        final saluran = _saluran;
        if (saluran == null || !mounted || _terbaru == _terkirim) return;
        _terkirim = _terbaru;
        saluran.padaBerubah(_terkirim);
      })
      ..ensureVisualUpdate();
  }

  @override
  void dispose() {
    final saluran = _saluran;
    if (saluran != null && _terkirim) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => saluran.padaBerubah(false))
        ..ensureVisualUpdate();
    }
    super.dispose();
  }
}

/// Program tidak boleh diubah lagi.
bool programBacaSaja(ProgramBimbel p) => p.status == StatusProgram.selesai || p.status == StatusProgram.dihapus;

/// Jalankan [aksi]; galatnya ditampilkan sebagai pesan Indonesia dan hasilnya null.
Future<T?> cobaAksi<T>(BuildContext context, Future<T> Function() aksi) async {
  try {
    return await aksi();
  } catch (e) {
    if (context.mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    return null;
  }
}

/// Pengiriman dialog yang membuat program ([_DialogSalinProgramState] dan dialog Program baru): [sibuk] selagi menunggu server, lalu
/// dialognya ditutup dengan id program barunya, atau [galat] terisi dan dialognya tetap terbuka.
///
/// Id program dibuat server pada setiap panggilan, jadi mengirim ulang bisa membuat program kedua yang sama. Karena itu jawaban yang
/// hilang meminta admin memeriksa daftar program dulu, dan hasilnya tetap dikabarkan bila dialognya sudah ditutup Kembali di
/// browser, yang tidak lewat PopScope (lihat `tutupPopupSaatPindah`).
mixin KirimProgramBaru<T extends StatefulWidget> on State<T> {
  bool sibuk = false;
  String? galat;

  Future<void> kirimProgramBaru(String judul, Future<String> Function() kirim) async {
    final penyampai = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final rute = ModalRoute.of(context);
    // Selama animasi tutupnya, dialog masih `mounted` padahal halamannya sudah berganti: pop saat itu menutup halaman di belakangnya.
    bool terbuka() => mounted && (rute?.isActive ?? false);
    setState(() {
      sibuk = true;
      galat = null;
    });
    try {
      final id = await kirim();
      if (terbuka()) {
        navigator.pop(id);
      } else {
        tampilkanPesanDi(penyampai, 'Program "$judul" sudah dibuat sebagai draf. Buka dari daftar program.', lama: const Duration(seconds: 8));
      }
    } catch (e) {
      final g = GalatBimbel.dari(e);
      if (terbuka()) {
        setState(() {
          sibuk = false;
          galat = g.jawabanHilang
              ? 'Server tidak menjawab. Programnya mungkin sudah dibuat. Tekan Batal, lalu periksa daftar program sebelum membuatnya lagi.'
              : g.pesan;
        });
      } else {
        tampilkanPesanDi(
          penyampai,
          g.jawabanHilang
              ? 'Server tidak menjawab. Program "$judul" mungkin sudah dibuat. Periksa daftar program sebelum membuatnya lagi.'
              : 'Program "$judul" gagal dibuat. ${g.pesan}',
          galat: true,
        );
      }
    }
  }
}

// ---------------------------------------------------------------------------------------------
// Tanggal

/// `YYYY-MM-DD` dari komponen tanggal [t].
String teksTanggalWib(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// Hari ini menurut WIB sebagai `YYYY-MM-DD`.
String hariIniWib() => teksTanggalWib(keWib(DateTime.now()));

/// Tanggal panjang Indonesia dari teks `YYYY-MM-DD`; teks apa adanya bila tidak sah.
String tanggalIndonesia(String teks) => Fase.tanggal(teks) == null ? teks : formatTanggal(awalHariWib(teks));

/// Tanggal paling awal untuk `berakhir`: tanggal selesai fase terakhir ditambah max(7, abstrakHari) hari (kontrak bagian 3).
/// Null bila belum ada fase dengan tanggal sah.
String? tanggalBatasBerakhir(List<Fase> fase, int abstrakHari) {
  if (fase.isEmpty || Fase.tanggal(fase.last.selesai) == null) return null;
  final hari = abstrakHari > Kontrak.batasBerakhirMinHari ? abstrakHari : Kontrak.batasBerakhirMinHari;
  return geserTanggal(fase.last.selesai, hari);
}

/// Batas `berakhir` terkecil sebagai waktu: akhir fase terakhir (23.59 WIB) ditambah max(7, abstrakHari) hari, atau null.
DateTime? batasBerakhirMinimal(List<Fase> fase, int abstrakHari) {
  if (fase.isEmpty) return null;
  final akhir = fase.last.akhir;
  if (akhir == null) return null;
  final hari = abstrakHari > Kontrak.batasBerakhirMinHari ? abstrakHari : Kontrak.batasBerakhirMinHari;
  return akhir.add(Duration(days: hari));
}

/// Huruf terbanyak untuk judul pemilih tanggal. Di layar mendatar kepala pemilihnya selebar 152 piksel dan judulnya satu baris
/// (120 piksel), jadi judul yang lebih panjang terpotong: "Tanggal progra...". Pemilih jam lebih lebar dan tidak terkena.
const int hurufJudulTanggalMaks = 14;

/// Pilih tanggal kalender (WIB). Mengembalikan `YYYY-MM-DD` atau null bila dibatalkan. [minimal] dan [maksimal] (`YYYY-MM-DD`)
/// membatasi tanggal yang bisa dipilih; teks kosong atau tidak sah berarti tanpa batas. [bantuan] = judul pemilihnya, paling
/// banyak [hurufJudulTanggalMaks] huruf.
Future<String?> pilihTanggalWib(BuildContext context, {String? awal, String? minimal, String? maksimal, String bantuan = 'Pilih tanggal'}) async {
  assert(bantuan.length <= hurufJudulTanggalMaks, 'Judul pemilih tanggal terpotong di desktop: "$bantuan"');
  DateTime? hari(String? teks) {
    final t = teks == null ? null : Fase.tanggal(teks);
    return t == null ? null : DateTime(t.year, t.month, t.day);
  }

  final tersimpan = hari(awal);
  final wib = keWib(DateTime.now());
  final bawah = hari(minimal);
  var batasBawah = bawah ?? DateTime(2024);
  var batasAtas = hari(maksimal) ?? DateTime(2035, 12, 31);
  // Batas di luar rentang bawaan tidak boleh membalik rentang pemilih (showDatePicker menuntut awal <= akhir).
  if (batasAtas.isBefore(batasBawah)) {
    if (bawah != null) {
      batasAtas = batasBawah;
    } else {
      batasBawah = batasAtas;
    }
  }
  var mulai = tersimpan ?? DateTime(wib.year, wib.month, wib.day);
  if (mulai.isBefore(batasBawah)) mulai = batasBawah;
  if (mulai.isAfter(batasAtas)) mulai = batasAtas;
  final hasil = await showDatePicker(
    context: context,
    initialDate: mulai,
    firstDate: batasBawah,
    lastDate: batasAtas,
    helpText: bantuan,
    builder: pembungkusTanggal,
  );
  return hasil == null ? null : teksTanggalWib(hasil);
}

/// Pilih tanggal lalu jam (WIB). Null bila dibatalkan.
Future<DateTime?> pilihWaktuWib(BuildContext context, DateTime? awal) async {
  final wib = keWib(awal ?? DateTime.now());
  final tanggal = await showDatePicker(
    context: context,
    initialDate: DateTime(wib.year, wib.month, wib.day).isBefore(DateTime(2024)) ? DateTime(2024) : DateTime(wib.year, wib.month, wib.day),
    firstDate: DateTime(2024),
    lastDate: DateTime(2035, 12, 31),
    helpText: 'Pilih tanggal',
    builder: pembungkusTanggal,
  );
  if (tanggal == null || !context.mounted) return null;
  final jam = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: wib.hour, minute: wib.minute),
    helpText: 'Pilih jam (WIB)',
    builder: pembungkusJam,
  );
  return jam == null ? null : dariWib(tanggal, jam);
}

/// Tombol yang menampilkan satu tanggal (`YYYY-MM-DD`) dan membuka pemilih tanggal.
class TombolTanggal extends StatelessWidget {
  const TombolTanggal({super.key, required this.label, required this.nilai, required this.padaPilih, this.aktif = true});

  final String label;

  /// Teks `YYYY-MM-DD`, atau null bila belum dipilih.
  final String? nilai;
  final VoidCallback padaPilih;
  final bool aktif;

  @override
  Widget build(BuildContext context) {
    final teks = nilai == null || nilai!.isEmpty ? 'belum dipilih' : tanggalIndonesia(nilai!);
    return OutlinedButton.icon(onPressed: aktif ? padaPilih : null, icon: const Icon(Icons.event), label: Text('$label: $teks'));
  }
}

/// Tombol yang menampilkan satu waktu (tanggal dan jam WIB) dengan tombol hapus bila terisi.
class TombolWaktu extends StatelessWidget {
  const TombolWaktu({super.key, required this.label, required this.nilai, required this.padaPilih, this.padaHapus, this.aktif = true});

  final String label;
  final DateTime? nilai;
  final VoidCallback padaPilih;
  final VoidCallback? padaHapus;
  final bool aktif;

  @override
  Widget build(BuildContext context) {
    final teks = nilai == null ? 'belum diatur' : formatTanggalSingkat(nilai!);
    return Wrap(
      spacing: Jarak.s1,
      runSpacing: Jarak.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(onPressed: aktif ? padaPilih : null, icon: const Icon(Icons.event), label: Text('$label: $teks')),
        if (nilai != null && padaHapus != null && aktif) IconButton(tooltip: 'Kosongkan $label', onPressed: padaHapus, icon: const Icon(Icons.close)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Tampilan umum

/// Label status program. Teks selalu ada, jadi artinya tidak bergantung pada warna. Draf netral (abu), terbit hijau, selesai
/// tinta, dan sedang dihapus merah.
class LabelStatusProgram extends StatelessWidget {
  const LabelStatusProgram(this.status, {super.key});

  final StatusProgram status;

  @override
  Widget build(BuildContext context) => switch (status) {
    StatusProgram.draf => const Label('Draf', warna: Warna.teksRedup),
    StatusProgram.terbit => const Label('Terbit', nada: Nada.sukses),
    StatusProgram.selesai => const Label('Selesai', nada: Nada.info),
    StatusProgram.dihapus => const Label('Sedang dihapus', nada: Nada.bahaya),
  };
}

/// Keterangan langkah yang sedang dibuka di editor program, diberikan kerangka editor ke isi langkah. [KepalaLangkah] di
/// dalam isi langkah membacanya; langkah yang dipasang sendiri (tanpa editor) tidak punya kepala bawaan.
class InfoLangkah extends InheritedWidget {
  const InfoLangkah({super.key, required this.judul, required this.keterangan, required this.kelompok, required super.child});

  final String judul;
  final String keterangan;

  /// Kelompok langkah di navigasi editor, mis. "Siapkan" atau "Jalankan".
  final String kelompok;

  static InfoLangkah? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<InfoLangkah>();

  @override
  bool updateShouldNotify(InfoLangkah lama) => judul != lama.judul || keterangan != lama.keterangan || kelompok != lama.kelompok;
}

/// Kepala satu langkah editor: kelompok langkah (eyebrow), judul halaman, dan keterangan, satu gaya dengan [KepalaHalaman].
/// Tanpa [judul], judul dan keterangan diambil dari [InfoLangkah] editor; di luar editor kepala ini kosong. Langkah yang
/// punya judul sendiri (mis. "Pendaftar") memberi [judul] dan [keterangan], dan kepalanya selalu tampil.
class KepalaLangkah extends StatelessWidget {
  const KepalaLangkah({super.key, this.judul, this.keterangan});

  final String? judul;
  final String? keterangan;

  @override
  Widget build(BuildContext context) {
    final info = InfoLangkah.maybeOf(context);
    final teksJudul = judul ?? info?.judul;
    if (teksJudul == null) return const SizedBox.shrink();
    return KepalaHalaman(
      ringkas: true,
      eyebrow: info?.kelompok.toUpperCase(),
      judul: teksJudul,
      keterangan: judul == null ? info?.keterangan : keterangan,
      jarakBawah: Jarak.s4,
    );
  }
}

/// Daftar galat validasi lokal dengan ikon dan judul.
/// Banyak baris daftar panjang (calon dan sertifikat) yang tampil dulu; "Tampilkan lagi" menambah sebanyak ini.
const int barisPerHalaman = 50;

/// Tombol "Tampilkan 50 lagi" di bawah daftar panjang yang dipotong. [sisa] = baris yang belum tampil.
class TombolTampilkanLagi extends StatelessWidget {
  const TombolTampilkanLagi({super.key, required this.sisa, required this.padaTekan});

  final int sisa;
  final VoidCallback padaTekan;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: padaTekan,
      icon: const Icon(Icons.expand_more),
      label: Text('Tampilkan ${sisa < barisPerHalaman ? sisa : barisPerHalaman} lagi'),
    ),
  );
}

class DaftarGalat extends StatefulWidget {
  const DaftarGalat(this.galat, {super.key, this.judul = 'Perlu diperbaiki', this.maks});

  final List<String> galat;
  final String judul;

  /// Paling banyak sekian galat yang tampil dulu, dengan tombol "Lihat semua (n)". Null: semua tampil.
  final int? maks;

  @override
  State<DaftarGalat> createState() => _DaftarGalatState();
}

class _DaftarGalatState extends State<DaftarGalat> {
  bool _semua = false;

  @override
  Widget build(BuildContext context) {
    final galat = widget.galat;
    if (galat.isEmpty) return const SizedBox.shrink();
    final maks = widget.maks;
    final dipotong = maks != null && galat.length > maks;
    final tampil = dipotong && !_semua ? galat.take(maks) : galat;
    return Spanduk(
      nada: Nada.bahaya,
      judul: widget.judul,
      isi: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final g in tampil) Padding(padding: const EdgeInsets.only(top: 2), child: Text('• $g')),
          if (dipotong)
            TextButton(
              key: const Key('galat-lihat-semua'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: Jarak.s2)),
              onPressed: () => setState(() => _semua = !_semua),
              child: Text(_semua ? 'Tampilkan lebih sedikit' : 'Lihat semua (${galat.length})'),
            ),
        ],
      ),
    );
  }
}

/// Keadaan tombol Simpan langkah yang sedang dibuka, untuk bilah Simpan editor program yang menempel di bawah. Satu pemilik
/// sekaligus: [BarisSimpan] langkah yang terpasang mendaftar dan memperbarui keadaannya, dan melepasnya saat dibuang.
class PengendaliBilahSimpan extends ChangeNotifier {
  Object? _pemilik;
  bool _berubah = false;
  bool _sibuk = false;
  VoidCallback? _padaSimpan;
  bool _dibuang = false;

  /// Ada langkah yang memakai bilah Simpan.
  bool get aktif => _pemilik != null;
  ({bool berubah, bool sibuk}) get keadaan => (berubah: _berubah, sibuk: _sibuk);

  /// Tombol Simpan bisa ditekan.
  bool get bisaSimpan => aktif && _berubah && !_sibuk;

  void simpan() {
    if (bisaSimpan) _padaSimpan?.call();
  }

  void daftar(Object pemilik, {required bool berubah, required bool sibuk, required VoidCallback padaSimpan}) {
    if (_dibuang) return;
    final berganti = _pemilik != pemilik || _berubah != berubah || _sibuk != sibuk;
    _pemilik = pemilik;
    _berubah = berubah;
    _sibuk = sibuk;
    _padaSimpan = padaSimpan;
    if (berganti) notifyListeners();
  }

  void lepas(Object pemilik) {
    if (_dibuang || _pemilik != pemilik) return;
    _pemilik = null;
    _padaSimpan = null;
    _berubah = false;
    _sibuk = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _dibuang = true;
    super.dispose();
  }
}

/// Memberi [PengendaliBilahSimpan] editor ke langkah di bawahnya. Tanpa wadah ini (langkah dipasang sendiri) [BarisSimpan]
/// tampil di tempatnya.
class WadahBilahSimpan extends InheritedWidget {
  const WadahBilahSimpan({super.key, required this.pengendali, required super.child});

  final PengendaliBilahSimpan pengendali;

  static PengendaliBilahSimpan? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<WadahBilahSimpan>()?.pengendali;

  @override
  bool updateShouldNotify(WadahBilahSimpan lama) => pengendali != lama.pengendali;
}

/// Tombol Simpan sebuah langkah dengan penanda "Belum disimpan". Dinonaktifkan selama proses dan bila tidak ada perubahan.
///
/// Di dalam editor program ([WadahBilahSimpan]) tombolnya pindah ke bilah yang menempel di bawah editor, jadi tetap terlihat
/// walau isi langkah panjang: baris ini hanya mendaftarkan keadaannya (sesudah frame) dan tidak menggambar apa pun. Di luar
/// editor baris ini tampil di tempatnya. [bacaSaja]: tanpa tombol, juga tanpa bilah.
class BarisSimpan extends StatefulWidget {
  const BarisSimpan({super.key, required this.berubah, required this.sibuk, required this.padaSimpan, this.bacaSaja = false});

  final bool berubah;
  final bool sibuk;
  final VoidCallback padaSimpan;
  final bool bacaSaja;

  @override
  State<BarisSimpan> createState() => _BarisSimpanState();
}

class _BarisSimpanState extends State<BarisSimpan> {
  PengendaliBilahSimpan? _wadah;
  bool _dijadwalkan = false;

  /// Kirim keadaan terbaru ke bilah sesudah frame: bilah ada di atas langkah ini, jadi tidak boleh dibangun ulang dari sini
  /// selagi pohon widget sedang dibangun.
  void _kirim() {
    if (_wadah == null || _dijadwalkan) return;
    _dijadwalkan = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _dijadwalkan = false;
        final w = _wadah;
        if (!mounted || w == null) return;
        if (widget.bacaSaja) {
          w.lepas(this);
        } else {
          w.daftar(this, berubah: widget.berubah, sibuk: widget.sibuk, padaSimpan: () => widget.padaSimpan());
        }
      })
      ..ensureVisualUpdate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final baru = WadahBilahSimpan.maybeOf(context);
    if (baru != _wadah) {
      final lama = _wadah;
      if (lama != null) WidgetsBinding.instance.addPostFrameCallback((_) => lama.lepas(this));
      _wadah = baru;
    }
    _kirim();
  }

  @override
  void didUpdateWidget(BarisSimpan lama) {
    super.didUpdateWidget(lama);
    if (lama.berubah != widget.berubah || lama.sibuk != widget.sibuk || lama.bacaSaja != widget.bacaSaja) _kirim();
  }

  @override
  void dispose() {
    final w = _wadah;
    if (w != null) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => w.lepas(this))
        ..ensureVisualUpdate();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.bacaSaja || _wadah != null) return const SizedBox.shrink();
    final berubah = widget.berubah;
    final sibuk = widget.sibuk;
    return Wrap(
      spacing: Jarak.s4,
      runSpacing: Jarak.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton(
          onPressed: !berubah || sibuk ? null : widget.padaSimpan,
          child: sibuk
              ? const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Flexible(child: Text('Menyimpan'))],
                )
              : const Text('Simpan'),
        ),
        PenandaSimpan(berubah: berubah),
      ],
    );
  }
}

/// Ikon dan teks "Belum disimpan" atau "Tersimpan".
class PenandaSimpan extends StatelessWidget {
  const PenandaSimpan({super.key, required this.berubah});

  final bool berubah;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(berubah ? Icons.edit_note : Icons.check_circle_outline, size: 20, color: berubah ? Warna.raguTeks : Warna.benar),
      const SizedBox(width: 6),
      Flexible(
        child: Text(berubah ? 'Belum disimpan' : 'Tersimpan', style: TextStyle(color: berubah ? Warna.raguTeks : Warna.benar, fontWeight: FontWeight.w600)),
      ),
    ],
  );
}

/// Pesan untuk isian yang melewati [maks] karakter (dihitung sesudah dipangkas, seperti saat disimpan), atau null. Dipakai
/// sebagai `errorText` kolom pendek dengan `MaxLengthEnforcement.none`: teks yang ditempel tidak dipotong diam-diam.
String? teksKelebihan(String teks, int maks) {
  final lebih = teks.trim().length - maks;
  return lebih > 0 ? 'Kelebihan $lebih karakter. Paling banyak $maks.' : null;
}

/// Isian kolom angka: koma, titik, dan minus dibiarkan terketik lalu ditolak dengan pesan. Membuangnya diam-diam mengubah "2,5"
/// menjadi 25 dan "-3" menjadi 3 (A-216).
final List<TextInputFormatter> formatterAngka = [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.\-]'))];

/// Kolom bilangan bulat tanpa minus, dengan label dan keterangan galat. Yang bukan bilangan bulat ditandai di sini, mendahului
/// [galat] dari pemanggil; pemanggil tetap wajib menolaknya saat menyimpan.
class KolomAngka extends StatelessWidget {
  const KolomAngka({super.key, required this.controller, required this.label, this.galat, this.aktif = true, this.padaUbah, this.bantuan});

  final TextEditingController controller;
  final String label;
  final String? galat;
  final bool aktif;
  final VoidCallback? padaUbah;
  final String? bantuan;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TextEditingValue>(
    valueListenable: controller,
    builder: (context, nilai, _) {
      final teks = nilai.text.trim();
      final bulat = teks.isEmpty || RegExp(r'^\d+$').hasMatch(teks);
      return TextField(
        controller: controller,
        enabled: aktif,
        keyboardType: TextInputType.number,
        inputFormatters: formatterAngka,
        decoration: InputDecoration(
          label: LabelKolom(label),
          errorText: bulat ? galat : 'Isi bilangan bulat, tanpa koma, titik, atau minus.',
          helperText: bantuan,
          helperMaxLines: 3,
          errorMaxLines: 3,
        ),
        onChanged: (_) => padaUbah?.call(),
      );
    },
  );
}

/// Editor teks Markdown dengan pilihan Tulis dan Pratinjau (memakai widget [Konten]). Label harus muat di ponsel: label yang
/// dipotong elipsis juga terpotong ekor hurufnya, karena Flutter memaksa tinggi barisnya 1.
class EditorMarkdown extends StatefulWidget {
  const EditorMarkdown({super.key, required this.controller, required this.label, required this.maks, this.aktif = true, this.padaUbah, this.minBaris = 4});

  final TextEditingController controller;
  final String label;
  final int maks;
  final bool aktif;
  final VoidCallback? padaUbah;
  final int minBaris;

  @override
  State<EditorMarkdown> createState() => _EditorMarkdownState();
}

class _EditorMarkdownState extends State<EditorMarkdown> {
  bool _pratinjau = false;

  @override
  Widget build(BuildContext context) {
    final pilih = Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      children: [
        ChoiceChip(label: const Text('Tulis'), selected: !_pratinjau, materialTapTargetSize: MaterialTapTargetSize.padded, onSelected: (_) => setState(() => _pratinjau = false)),
        ChoiceChip(label: const Text('Pratinjau'), selected: _pratinjau, materialTapTargetSize: MaterialTapTargetSize.padded, onSelected: (_) => setState(() => _pratinjau = true)),
      ],
    );
    final teks = widget.controller.text;
    // [TextField.maxLength] menghitung satu emoji sebagai satu karakter, server menghitung satuan UTF-16.
    final kelebihan = teks.length - widget.maks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pilih,
        const SizedBox(height: Jarak.s2),
        if (!_pratinjau)
          TextField(
            controller: widget.controller,
            enabled: widget.aktif,
            minLines: widget.minBaris,
            maxLines: 14,
            maxLength: widget.maks,
            decoration: InputDecoration(
              label: LabelKolom(widget.label),
              helperText: bantuanMarkdown,
              helperMaxLines: barisBantuanMarkdown,
              errorText: kelebihan > 0 ? 'Kelebihan $kelebihan karakter. Satu emoji bisa dihitung dua atau lebih.' : null,
              errorMaxLines: 3,
              alignLabelWithHint: true,
            ),
            onChanged: (_) {
              widget.padaUbah?.call();
              setState(() {});
            },
          )
        else
          Container(
            padding: const EdgeInsets.all(Jarak.s3),
            decoration: BoxDecoration(color: Colors.white, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.garisTegas)),
            child: teks.trim().isEmpty ? Text('Belum ada isi untuk dipratinjau.', style: TextStyle(color: Warna.teksRedup)) : Konten(teks),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Program baru dan salinan

/// Centang program uji coba saat membuat atau menyalin program. [padaUbah] null: nonaktif.
class CentangProgramUji extends StatelessWidget {
  const CentangProgramUji({super.key, required this.nilai, required this.padaUbah});

  final bool nilai;
  final ValueChanged<bool>? padaUbah;

  @override
  Widget build(BuildContext context) {
    final ubah = padaUbah;
    return CheckboxListTile(
      value: nilai,
      onChanged: ubah == null ? null : (v) => ubah(v ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      title: const Text('Program uji coba (bisa dihapus bersih)'),
      subtitle: const Text('Pilihan ini tidak bisa diubah setelah program dibuat.'),
    );
  }
}

/// Yang tidak dibawa Salin program (kontrak 8.3), di kartu langkah Lanjutan dan di dialognya.
const String teksTidakIkutDisalin =
    'Orang, materi, tautan, dan absen tidak ikut disalin. Pesan penerimaan, kabar, dan templat nomor sertifikat juga tidak ikut disalin; isi lagi di '
    'langkah Pendaftaran, Kabar, dan Sertifikat.';

/// Salin [sumber] ke angkatan baru lewat dialog, lalu buka salinannya di editor. Kartu atau langkah yang memanggilnya bisa sudah
/// dilepas saat salinannya jadi, mis. karena programnya hilang dari daftar.
Future<void> salinProgram(BuildContext context, ProgramBimbel sumber) async {
  final router = GoRouter.of(context);
  final penyampai = ScaffoldMessenger.of(context);
  final id = await showDialog<String>(context: context, builder: (_) => DialogSalinProgram(sumber: sumber));
  if (id == null || id.isEmpty) return;
  tampilkanPesanDi(penyampai, 'Program disalin sebagai draf.');
  router.go('/admin/program/$id');
}

class DialogSalinProgram extends ConsumerStatefulWidget {
  const DialogSalinProgram({super.key, required this.sumber});

  final ProgramBimbel sumber;

  @override
  ConsumerState<DialogSalinProgram> createState() => _DialogSalinProgramState();
}

class _DialogSalinProgramState extends ConsumerState<DialogSalinProgram> with KirimProgramBaru {
  late final TextEditingController _judul;
  late bool _uji = widget.sumber.uji;
  String? _mulai;

  /// Tanggal mulai yang dipilih sebelum hari ini (WIB). Hanya diperingatkan: server menerimanya.
  bool get _mulaiLewat {
    final mulai = _mulai;
    return mulai != null && mulai.compareTo(teksTanggalWib(keWib(ref.read(jamServerProvider).sekarang()))) < 0;
  }

  @override
  void initState() {
    super.initState();
    final salinan = '${widget.sumber.judul} (salinan)';
    _judul = TextEditingController(text: salinan.length > Kontrak.batasJudulProgramMaks ? salinan.substring(0, Kontrak.batasJudulProgramMaks) : salinan);
    final f = widget.sumber.fase;
    if (f.isNotEmpty && Fase.tanggal(f.first.mulai) != null) _mulai = geserTanggal(f.first.mulai, 364);
  }

  @override
  void dispose() {
    _judul.dispose();
    super.dispose();
  }

  Future<void> _salin() async {
    final judul = _judul.text.trim();
    if (judul.isEmpty || judul.length > Kontrak.batasJudulProgramMaks) {
      setState(() => galat = 'Judul harus 1 sampai ${Kontrak.batasJudulProgramMaks} karakter.');
      return;
    }
    final mulai = _mulai;
    if (mulai == null || Fase.tanggal(mulai) == null) {
      setState(() => galat = 'Pilih tanggal mulai fase 1 yang baru.');
      return;
    }
    final fungsi = ref.read(fungsiBimbelProvider);
    await kirimProgramBaru(judul, () => fungsi.salinProgram(sumberId: widget.sumber.id, judul: judul, mulaiFase1Baru: mulai, uji: _uji));
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Menutupnya selagi menyalin akan menghilangkan id salinannya, padahal programnya tetap dibuat.
    canPop: !sibuk,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Salin program'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Semua tanggal digeser mengikuti tanggal mulai fase 1 yang baru. $teksTidakIkutDisalin'),
            const SizedBox(height: Jarak.s2),
            const Text('Deskripsi, panduan, dan info pendaftar disalin apa adanya. Periksa tahun dan tautan grup di dalamnya.'),
            const SizedBox(height: Jarak.s4),
            TextField(
              controller: _judul,
              enabled: !sibuk,
              maxLength: Kontrak.batasJudulProgramMaks,
              decoration: const InputDecoration(labelText: 'Judul program baru'),
            ),
            const SizedBox(height: Jarak.s2),
            TombolTanggal(
              label: 'Mulai fase 1 baru',
              nilai: _mulai,
              aktif: !sibuk,
              padaPilih: () async {
                final t = await pilihTanggalWib(context, awal: _mulai, bantuan: 'Mulai fase 1');
                if (t != null && mounted) setState(() => _mulai = t);
              },
            ),
            if (_mulaiLewat) ...[
              const SizedBox(height: Jarak.s3),
              const Spanduk(nada: Nada.peringatan, pesan: 'Tanggal mulai fase 1 ini sudah lewat. Periksa tahunnya.', umumkan: true),
            ],
            const SizedBox(height: Jarak.s2),
            CentangProgramUji(nilai: _uji, padaUbah: sibuk ? null : (v) => setState(() => _uji = v)),
            if (widget.sumber.uji && !_uji)
              const Spanduk(nada: Nada.peringatan, pesan: 'Salinan ini menjadi program sungguhan dan tampil ke semua akun setelah diterbitkan.', umumkan: true),
            if (galat != null) ...[
              const SizedBox(height: Jarak.s3),
              Spanduk(nada: Nada.bahaya, pesan: galat!, umumkan: true),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: sibuk ? null : () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(onPressed: sibuk ? null : _salin, child: Text(sibuk ? 'Menyalin' : 'Salin')),
      ],
    ),
  );
}
