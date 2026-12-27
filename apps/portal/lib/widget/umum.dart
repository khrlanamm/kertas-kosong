import 'dart:async';
import 'dart:math' show max, min;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'latar.dart';
import 'spanduk.dart';

/// Kolom selebar [lebar] yang dipusatkan di halaman. [Lebar] dan `BilahAksi` di dalamnya rata kiri terhadap kolom ini, jadi tepi
/// kiri semua langkah editor program sama walau lebar isinya berbeda.
class KolomHalaman extends InheritedWidget {
  const KolomHalaman({super.key, required this.lebar, required super.child});

  final double lebar;

  /// [isi] selebar paling banyak [maks]: rata kiri di dalam kolom halaman, atau di tengah bila halamannya tidak punya kolom.
  /// [setinggiIsi] untuk isi di tempat yang tingginya terbatas (bilah bawah), supaya tidak memenuhi tempat itu.
  static Widget tata(BuildContext context, {required double maks, required Widget isi, bool setinggiIsi = false}) {
    final kolom = context.dependOnInheritedWidgetOfExactType<KolomHalaman>()?.lebar ?? maks;
    final tinggi = setinggiIsi ? 1.0 : null;
    final Widget dibatasi = ConstrainedBox(constraints: BoxConstraints(maxWidth: maks), child: isi);
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: tinggi,
      child: kolom <= maks
          ? dibatasi
          : ConstrainedBox(
              constraints: BoxConstraints(maxWidth: kolom),
              child: Align(alignment: AlignmentDirectional.topStart, heightFactor: tinggi, child: dibatasi),
            ),
    );
  }

  @override
  bool updateShouldNotify(KolomHalaman lama) => lebar != lama.lebar;
}

/// Halaman bergulir yang memuat isian teks. Seluruh isinya tetap ada di pohon semantik; [ListView] melepas isian yang keluar layar, dan
/// di web itu mengosongkan teks yang sedang diketik saat pembaca layar menyala.
class GulirIsian extends StatelessWidget {
  const GulirIsian({super.key, required this.padding, required this.children});

  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: padding,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
  );
}

/// Lebar konten maksimum supaya nyaman dibaca di layar lebar, di tengah halaman atau rata kiri di dalam [KolomHalaman]. Tanpa
/// [padding], jarak tepinya mengikuti layar: 16 di ponsel, 24 di layar lebar.
class Lebar extends StatelessWidget {
  const Lebar({super.key, required this.child, this.maks = 960, this.padding});

  final Widget child;
  final double maks;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) =>
      KolomHalaman.tata(context, maks: maks, isi: Padding(padding: padding ?? EdgeInsets.all(Jarak.tepi(context)), child: child));
}

/// Keadaan memuat: satu lingkaran berputar, kalimat [pesan] tentang apa yang dimuat, dan sesudah sepuluh detik
/// [KeteranganLambat]. [lambat] false untuk isi yang dimuat lewat panggilan fungsi, karena panggilan tidak lanjut sendiri
/// sesudah tersambung dan keterangannya bilah `PenandaLambat`; juga untuk [pesan] yang sudah menyebut keadaan koneksinya sendiri.
/// [kalimatLambat] mengganti keterangannya bila yang lama bukan jawaban server.
class Memuat extends StatelessWidget {
  const Memuat({super.key, required this.pesan, this.lambat = true, this.kalimatLambat = KeteranganLambat.kalimat});

  final String pesan;
  final bool lambat;
  final String kalimatLambat;

  @override
  Widget build(BuildContext context) => Center(
    // Bisa digulir: di kotak pendek dan dialog, keterangan yang muncul belakangan tidak boleh meluap.
    child: SingleChildScrollView(
      primary: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(dimension: 28, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(height: Jarak.s3),
          Text(pesan, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
          // Keterangan lain berarti yang ditunggu juga lain, jadi waktunya dihitung dari awal.
          if (lambat) KeteranganLambat(key: ValueKey(kalimatLambat), isi: kalimatLambat),
        ],
      ),
    ),
  );
}

/// Muncul sendiri bila yang ditunggu belum datang sesudah [batas]. Aliran Firestore menunggu tanpa batas saat luring, jadi
/// tanpa kalimat ini lingkarannya berputar terus tanpa sebab yang terlihat.
class KeteranganLambat extends StatefulWidget {
  const KeteranganLambat({super.key, this.isi = kalimat});

  final String isi;

  static const Duration batas = Duration(seconds: 10);
  static const String kalimat = 'Belum tersambung ke server. Periksa koneksi internetmu. Halaman ini lanjut sendiri setelah tersambung.';

  @override
  State<KeteranganLambat> createState() => _KeteranganLambatState();
}

class _KeteranganLambatState extends State<KeteranganLambat> {
  late final Timer _penanda;
  bool _lambat = false;

  @override
  void initState() {
    super.initState();
    _penanda = Timer(KeteranganLambat.batas, () => setState(() => _lambat = true));
  }

  @override
  void dispose() {
    _penanda.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_lambat
      ? const SizedBox.shrink()
      : Semantics(
          container: true,
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(top: Jarak.s3),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(widget.isi, textAlign: TextAlign.center),
            ),
          ),
        );
}

/// Lingkaran berwarna berisi ikon, untuk keadaan kosong dan galat.
class _IkonBulat extends StatelessWidget {
  const _IkonBulat(this.ikon, {required this.latar, required this.warna});

  static const double ukuran = 64;

  final IconData ikon;
  final Color latar;
  final Color warna;

  @override
  Widget build(BuildContext context) => Container(
    width: ukuran,
    height: ukuran,
    decoration: BoxDecoration(color: latar, shape: BoxShape.circle),
    alignment: Alignment.center,
    child: Icon(ikon, size: 32, color: warna),
  );
}

class PesanGalat extends StatelessWidget {
  const PesanGalat(this.pesan, {super.key, this.ulangi, this.labelUlangi = 'Coba lagi'});

  final String pesan;
  final VoidCallback? ulangi;
  final String labelUlangi;

  @override
  Widget build(BuildContext context) => Center(
    // Bisa digulir: di layar pendek tombol "Coba lagi" tidak boleh terpotong.
    child: SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(Jarak.s6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _IkonBulat(Icons.error_outline, latar: Nada.bahaya.latar, warna: Warna.salah),
            const SizedBox(height: Jarak.s3),
            Text(pesan, textAlign: TextAlign.center),
            if (ulangi != null) ...[const SizedBox(height: Jarak.s4), OutlinedButton(onPressed: ulangi, child: Text(labelUlangi))],
          ],
        ),
      ),
    ),
  );
}

/// Judul bilah atas yang panjang (judul program, "Daftar sebagai Fasilitator"): satu baris bila muat; di ponsel yang sempit
/// menjadi dua baris berhuruf lebih kecil, bukan terpotong setelah satu dua kata.
class JudulBilah extends StatelessWidget {
  const JudulBilah(this.teks, {super.key});

  final String teks;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, batas) {
      final gaya = DefaultTextStyle.of(context).style;
      final pelukis = TextPainter(
        text: TextSpan(text: teks, style: gaya),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout(maxWidth: batas.maxWidth);
      final muat = !pelukis.didExceedMaxLines;
      pelukis.dispose();
      if (muat) return Text(teks);
      return Text(teks, maxLines: 2, softWrap: true, overflow: TextOverflow.ellipsis, style: gaya.copyWith(fontSize: 14, height: 1.2));
    },
  );
}

/// Keadaan kosong: kartu setinggi isinya dengan ikon, judul, kalimat, dan aksi opsional. Garis buku hanya di belakang ikon.
class Kosong extends StatelessWidget {
  const Kosong({super.key, required this.ikon, required this.judul, this.pesan, this.aksi});

  final IconData ikon;
  final String judul;
  final String? pesan;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: LatarGarisBuku(
        tinggi: Jarak.s10 + _IkonBulat.ukuran,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Jarak.s6, vertical: Jarak.s10),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _IkonBulat(ikon, latar: Warna.tinta100, warna: Warna.tinta700),
                  const SizedBox(height: Jarak.s4),
                  Text(judul, style: tema.titleMedium, textAlign: TextAlign.center),
                  if (pesan != null) ...[
                    const SizedBox(height: Jarak.s2),
                    Text(pesan!, textAlign: TextAlign.center, style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
                  ],
                  if (aksi != null) ...[const SizedBox(height: Jarak.s5), aksi!],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Label pil kecil. [nada] memberi warna latar, garis, dan teks yang serasi; tanpa itu dipakai [warna] dan [latar]. [ikon]
/// opsional tampil di depan teks (hiasan; artinya dibawa teks).
class Label extends StatelessWidget {
  const Label(this.teks, {super.key, this.warna = Warna.tinta, this.latar, this.nada, this.ikon});

  final String teks;
  final Color warna;
  final Color? latar;
  final Nada? nada;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) {
    final n = nada;
    final warnaTeks = n?.teks ?? warna;
    final tulisan = Text(
      teks,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: warnaTeks, fontWeight: FontWeight.w600, letterSpacing: 0),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Jarak.s2, vertical: Jarak.s1),
      decoration: BoxDecoration(
        color: n?.latar ?? latar ?? warna.withValues(alpha: 0.12),
        borderRadius: Sudut.rPil,
        border: n == null ? null : Border.all(color: n.garis),
      ),
      child: ikon == null
          ? tulisan
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(child: Icon(ikon, size: 14, color: n?.ikon ?? warna)),
                const SizedBox(width: Jarak.s1),
                Flexible(child: tulisan),
              ],
            ),
    );
  }
}

/// Ubin ikon 32 dp bersudut kecil: penanda visual di depan judul kartu, baris daftar, dan panel. [penekanan] membalik
/// warnanya (latar tinta, ikon putih) untuk kartu terpenting.
class UbinIkon extends StatelessWidget {
  const UbinIkon(this.ikon, {super.key, this.ukuran = 32, this.penekanan = false});

  final IconData ikon;
  final double ukuran;
  final bool penekanan;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: ukuran,
      height: ukuran,
      decoration: BoxDecoration(color: penekanan ? Warna.tinta600 : Warna.tinta100, borderRadius: Sudut.rKecil),
      alignment: Alignment.center,
      child: Icon(ikon, size: ukuran * 0.5625, color: penekanan ? Colors.white : Warna.tinta700),
    ),
  );
}

/// Tinggi bilah tombol di dasar halaman, untuk isi halaman di atasnya: [tampilkanPesan] dari isi itu menampilkan pesannya di atas
/// bilah, jadi tombolnya tetap bisa ditekan. [tinggi] dibaca saat pesan ditampilkan; 0 selama bilahnya tidak ada. Tidak diperlukan
/// untuk bilah di `Scaffold.bottomNavigationBar` milik Scaffold terluar: Scaffold sudah menaruh pesan di atasnya.
class PijakanPesan extends InheritedWidget {
  const PijakanPesan({super.key, required this.tinggi, required super.child});

  final double Function() tinggi;

  /// Tinggi bilah di bawah [context], 0 bila tidak ada. [context] tidak ikut dibangun ulang.
  static double dari(BuildContext context) => context.getInheritedWidgetOfExactType<PijakanPesan>()?.tinggi() ?? 0;

  @override
  bool updateShouldNotify(PijakanPesan lama) => false;
}

/// Pesan singkat di bawah layar. [diAtas]: tinggi bilah tombol di dasar halaman; bawaannya dari [PijakanPesan] terdekat. [lama] dan
/// [menetap]: lihat [tampilkanPesanDi].
void tampilkanPesan(BuildContext context, String pesan, {bool galat = false, double? diAtas, Duration? lama, bool menetap = false}) =>
    tampilkanPesanDi(ScaffoldMessenger.of(context), pesan, galat: galat, diAtas: diAtas ?? PijakanPesan.dari(context), lama: lama, menetap: menetap);

/// Seperti [tampilkanPesan], untuk aksi yang halamannya bisa sudah dilepas saat hasilnya datang: ambil [penyampai] sebelum
/// menunggu. [diAtas]: tinggi bilah tombol di dasar halaman, supaya pesan tampil di atasnya dan tombolnya tetap bisa ditekan.
///
/// [lama] tampilnya bawaan 4 detik. Pesan galat 6 sampai 15 detik menurut panjangnya, supaya sempat dibaca utuh, dan bisa ditutup
/// lebih dulu lewat ikonnya. [menetap]: pesan galat tetap tampil sampai ditutup atau diganti pesan lain.
void tampilkanPesanDi(
  ScaffoldMessengerState penyampai,
  String pesan, {
  bool galat = false,
  double diAtas = 0,
  Duration? lama,
  bool menetap = false,
}) {
  assert(galat || !menetap, 'Hanya pesan galat yang punya ikon tutup');
  penyampai
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(pesan),
        duration: lama ?? Duration(seconds: galat ? (4 + pesan.length ~/ 15).clamp(6, 15) : 4),
        persist: menetap,
        showCloseIcon: galat,
        closeIconColor: Colors.white,
        backgroundColor: galat ? Warna.salah : null,
        behavior: SnackBarBehavior.floating,
        // Jarak bawaan pesan mengambang (15, 5, 15, 10) ditambah tinggi bilah.
        margin: diAtas > 0 ? EdgeInsets.fromLTRB(15, 5, 15, 10 + diAtas) : null,
      ),
    );
}

/// Isi layar harus pindah tanpa gerak: pemakai meminta gerakan dikurangi, atau pembaca layar menyala. Di web pembaca layar ikut
/// mengatur letak gulir, jadi geseran yang masih berjalan sering terhenti sebelum sampai.
bool tanpaGerak(BuildContext context) => MediaQuery.disableAnimationsOf(context) || SemanticsBinding.instance.semanticsEnabled;

/// Gulir sampai [sasaran] terlihat, lalu pindahkan fokus ke [fokus] bila diisi. [posisi]: letak tepi atasnya di layar gulirnya,
/// 0 paling atas dan 0.5 di tengah. Tidak melakukan apa pun bila [sasaran] null atau sudah dilepas. Lihat [tanpaGerak].
Future<void> tunjukkanDiLayar(BuildContext? sasaran, {double posisi = 0.1, FocusNode? fokus}) async {
  if (sasaran == null || !sasaran.mounted) return;
  await Scrollable.ensureVisible(sasaran, alignment: posisi, duration: tanpaGerak(sasaran) ? Duration.zero : const Duration(milliseconds: 250));
  fokus?.requestFocus();
}

/// Periksa lagi semua kolom [form] setiap kali isiannya berubah, HANYA sesudah kiriman pertama ditolak: tanda merah hilang dari kolom
/// yang sudah benar dan kembali ke yang rusak lagi.
///
/// Ganti untuk `Form.autovalidateMode`, yang memerahkan semua kolom sejak sentuhan pertama, di web membacakan galat pertama di
/// setiap ketikan, dan memeriksa kolom yang barisnya baru dihapus. `validate()` per kolom tidak membacakan apa pun. Dijalankan
/// sesudah frame supaya kolom yang baru muncul ikut diperiksa.
void periksaUlangIsian(GlobalKey<FormState> form) {
  WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      for (final kolom in [...?form.currentState?.fields]) {
        kolom.validate();
      }
    })
    ..ensureVisualUpdate();
}

/// Ketikan konfirmasi cocok dengan [kata]: spasi di tepi dan huruf besar atau kecil diabaikan. Dipakai semua dialog
/// "ketik kata untuk melanjutkan": orang yang mengetik "hapus" atau " Hapus " jelas bermaksud HAPUS.
bool ketikanCocok(String ketikan, String kata) => ketikan.trim().toLowerCase() == kata.trim().toLowerCase();

/// Pesan untuk ketikan konfirmasi yang sudah menyimpang dari [kata], atau null. Kosong dan ketikan yang masih berupa awalan
/// [kata] belum salah, jadi tidak ada pesan merah selama orang masih mengetik dengan benar; petunjuknya sudah selalu terlihat.
String? galatKetikan(String ketikan, String kata) {
  final k = ketikan.trim().toLowerCase();
  final tujuan = kata.trim();
  if (k.isEmpty || tujuan.toLowerCase().startsWith(k)) return null;
  return 'Belum sama dengan "$tujuan". Periksa lagi ketikanmu.';
}

/// Label kolom isian yang bisa lebih panjang daripada kolomnya, dipakai sebagai `InputDecoration.label`. `labelText` memaksa tinggi
/// baris 1, dan label yang dipotong elipsis dipangkas pada kotak setinggi itu, jadi ekor huruf p dan g hilang.
class LabelKolom extends StatelessWidget {
  const LabelKolom(this.teks, {super.key});

  final String teks;

  @override
  Widget build(BuildContext context) => Text(teks, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.3));
}

/// Kolom ketik untuk konfirmasi tindakan yang tidak bisa dibatalkan: petunjuk "Ketik [kata] untuk melanjutkan", huruf besar atau
/// kecil sama saja, dan pesan bila ketikan menyimpang. Keyboard ponsel memakai huruf besar bila [kata] berhuruf besar semua
/// (HAPUS, KELUAR); judul campuran huruf dibiarkan apa adanya. [ketikan] = isi kolom saat ini, dipegang oleh dialog pemakai.
class KolomKetikKonfirmasi extends StatelessWidget {
  const KolomKetikKonfirmasi({super.key, required this.kata, required this.ketikan, required this.padaUbah, this.label});

  final String kata;
  final String ketikan;
  final ValueChanged<String> padaUbah;

  /// Label kolom; bawaannya petunjuk "Ketik [kata] untuk melanjutkan".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final tujuan = kata.trim();
    return TextField(
      autofocus: true,
      textCapitalization: tujuan == tujuan.toUpperCase() ? TextCapitalization.characters : TextCapitalization.none,
      decoration: InputDecoration(
        label: LabelKolom(label ?? 'Ketik $tujuan untuk melanjutkan'),
        helperText: 'Huruf besar atau kecil sama saja.',
        errorText: galatKetikan(ketikan, kata),
        errorMaxLines: 6,
      ),
      onChanged: padaUbah,
    );
  }
}

/// Gaya label [NavigationBar] yang tidak pernah lebih lebar dari menunya. [lebarLabel]: lebar label terpanjang pada ukuran huruf tema.
/// Di menu ([lebarItem]) yang lebih sempit hurufnya mengecil, juga bila teks ponsel diperbesar (NavigationBar membatasinya 1,3), supaya
/// katanya tidak patah dan ikonnya tetap sejajar.
WidgetStateProperty<TextStyle?> gayaLabelBilah(BuildContext context, {required double lebarItem, required double lebarLabel}) {
  final skala = min(MediaQuery.textScalerOf(context).scale(11.5) / 11.5, 1.3);
  final pas = min(1.0, lebarItem / (lebarLabel * skala));
  final tema = NavigationBarTheme.of(context).labelTextStyle;
  return WidgetStateProperty.resolveWith((s) {
    final gaya = tema?.resolve(s);
    return gaya?.copyWith(fontSize: (gaya.fontSize ?? 11.5) * pas);
  });
}

/// Batas lebar AlertDialog yang isinya teks atau kolom tanpa lebar sendiri: `constraints: batasDialog`. Tanpa ini dialog melebar
/// mengikuti kalimat terpanjangnya, di layar besar sampai satu baris sepanjang 160 huruf. Tidak dipasang lewat tema, karena
/// dialog yang sengaja lebih lebar ikut menyempit.
const BoxConstraints batasDialog = BoxConstraints(minWidth: 280, maxWidth: 560);

/// Isi yang lebih lebar daripada tempatnya, digeser mendatar (tabel). Batang gulirnya selalu tampil supaya kolom yang tersembunyi
/// ketahuan ada, dan isinya bisa ditarik dengan mouse: tanpa itu di laptop hanya bisa digeser dengan Shift dan roda mouse.
class GulirMendatar extends StatefulWidget {
  const GulirMendatar({super.key, required this.child});

  final Widget child;

  @override
  State<GulirMendatar> createState() => _GulirMendatarState();
}

class _GulirMendatarState extends State<GulirMendatar> {
  final _gulir = ScrollController();

  @override
  void dispose() {
    _gulir.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final perilaku = ScrollConfiguration.of(context);
    return ScrollConfiguration(
      behavior: perilaku.copyWith(dragDevices: {...perilaku.dragDevices, PointerDeviceKind.mouse}),
      child: Scrollbar(
        controller: _gulir,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _gulir,
          scrollDirection: Axis.horizontal,
          // Tempat batang gulirnya, supaya baris terakhir tidak tertutup.
          padding: const EdgeInsets.only(bottom: Jarak.s3),
          child: widget.child,
        ),
      ),
    );
  }
}

/// `builder` setiap `showDatePicker`: angka tanggalnya terpotong bila teks diperbesar lebih dari kira-kira 1,35 kali, karena lebar
/// selnya mengikuti layar.
Widget pembungkusTanggal(BuildContext context, Widget? child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: child!);

/// `builder` setiap `showTimePicker`: 24 jam, dengan batas skala [pembungkusTanggal], karena angka lingkar dalam dan luar muka
/// jamnya bertumpuk mulai 1,5 kali.
Widget pembungkusJam(BuildContext context, Widget? child) =>
    MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: pembungkusTanggal(context, child));

/// Isi AlertDialog yang bergulir, dengan pesan galat yang tetap terlihat tepat di atas tombol. Pakai dengan `scrollable: false`.
/// Pesannya paling tinggi setengah ruang isi, selebihnya bergulir sendiri: di ponsel dengan papan ketik terbuka atau teks besar satu
/// pesan bisa hampir setinggi ruang yang tersisa. Ruang yang tidak dipakai pesannya tetap untuk isinya.
class IsiDialogBergulir extends StatelessWidget {
  const IsiDialogBergulir({super.key, required this.lebar, this.galat, required this.child});

  final double lebar;
  final String? galat;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    // Lebar tetap: AlertDialog menanyakan lebar bawaan isinya, dan LayoutBuilder tidak bisa menjawabnya.
    width: lebar,
    child: LayoutBuilder(
      builder: (context, ruang) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Label kolom pertama yang terisi naik setengah tingginya ke atas garis kolomnya; tanpa jarak ini tepi gulirnya memotongnya.
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(top: MediaQuery.textScalerOf(context).scale(Jarak.s2)),
              child: child,
            ),
          ),
          if (galat != null) ...[
            const SizedBox(height: Jarak.s3),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: max(0, ruang.maxHeight - Jarak.s3) / 2),
              child: SingleChildScrollView(
                primary: false,
                child: Spanduk(nada: Nada.bahaya, ikon: Icons.error_outline, pesan: galat, umumkan: true),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Anak LANGSUNG setiap `Dialog(` dan `Dialog.fullscreen(`: memberi dialog itu nama untuk pembaca layar, dan membuat tiap teks
/// di dalamnya terbaca sendiri. Tanpa ini teksnya menyatu ke simpul dialog yang tidak bernama, dan mesin web membuangnya.
/// AlertDialog tidak memerlukannya karena sudah memasang pembungkusnya sendiri. Tanpa `scopesRoute`: dengan itu namanya menempel di
/// simpul lain di dalam dialog, dan pembaca layar hanya menyebut "dialog".
class NamaDialog extends StatelessWidget {
  const NamaDialog({super.key, required this.judul, required this.child});

  final String judul;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(namesRoute: true, explicitChildNodes: true, label: judul, child: child);
}

/// Konfirmasi untuk tindakan yang tidak bisa dibatalkan: pengguna harus mengetik [kata] (huruf besar atau kecil sama saja).
Future<bool> konfirmasiKetik(
  BuildContext context, {
  required String judul,
  required String isi,
  required String ya,
  String kata = 'HAPUS',
}) async {
  final hasil = await showDialog<bool>(
    context: context,
    builder: (_) => _DialogKetik(judul: judul, isi: isi, ya: ya, kata: kata),
  );
  return hasil ?? false;
}

class _DialogKetik extends StatefulWidget {
  const _DialogKetik({required this.judul, required this.isi, required this.ya, required this.kata});

  final String judul;
  final String isi;
  final String ya;
  final String kata;

  @override
  State<_DialogKetik> createState() => _DialogKetikState();
}

class _DialogKetikState extends State<_DialogKetik> {
  String _ketikan = '';

  bool get _kataPanjang => widget.kata.trim().length > 12;

  @override
  Widget build(BuildContext context) => AlertDialog(
    constraints: batasDialog,
    scrollable: true,
    title: Text(widget.judul),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.isi),
        // Kata panjang (judul program) tidak muat di label kolom; tulis utuh di sini.
        if (_kataPanjang) ...[
          const SizedBox(height: Jarak.s3),
          const Text('Untuk melanjutkan, ketik:'),
          Text(widget.kata.trim(), style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 16),
        KolomKetikKonfirmasi(
          kata: widget.kata,
          ketikan: _ketikan,
          label: _kataPanjang ? 'Ketik di sini' : null,
          padaUbah: (v) => setState(() => _ketikan = v),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: Warna.salah),
        onPressed: ketikanCocok(_ketikan, widget.kata) ? () => Navigator.pop(context, true) : null,
        child: Text(widget.ya),
      ),
    ],
  );
}

/// [tidak] diganti bila tindakannya sendiri berbunyi "Batalkan", supaya tidak bersebelahan dengan "Batal".
///
/// Fokus awalnya di tombol [tidak]: Tab dan Escape sampai ke dialog, juga saat pembaca layar menyala, dan Enter yang tidak sengaja
/// tidak menjalankan tindakannya.
Future<bool> konfirmasi(BuildContext context, {required String judul, required String isi, String ya = 'Ya', String tidak = 'Batal', bool bahaya = false}) async {
  // Lepas fokus halaman beserta riwayatnya selama dialog terbuka. Bila dibiarkan, fokusnya dipulihkan saat dialog tertutup, ke
  // kolom yang tadi diketik atau ke tombol yang lalu mengembalikannya ke kolom itu, tepat ketika pemakai mematikan keduanya untuk
  // menyimpan. Di web isi kolom itu hilang, atau kolomnya tidak bisa disunting lagi.
  final fokus = FocusManager.instance.primaryFocus;
  final asal = fokus is FocusScopeNode ? null : fokus;
  final dariKolom = asal?.context?.findAncestorWidgetOfExactType<EditableText>() != null;
  asal?.unfocus();
  final hasil = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      constraints: batasDialog,
      scrollable: true,
      title: Text(judul),
      content: Text(isi),
      actions: [
        TextButton(autofocus: true, onPressed: () => Navigator.pop(context, false), child: Text(tidak)),
        FilledButton(
          style: bahaya ? FilledButton.styleFrom(backgroundColor: Warna.salah) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(ya),
        ),
      ],
    ),
  );
  final setuju = hasil ?? false;
  if (!(setuju && dariKolom) && (asal?.context?.mounted ?? false)) asal?.requestFocus();
  return setuju;
}
