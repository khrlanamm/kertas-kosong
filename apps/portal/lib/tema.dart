import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';

/// Warna dari logo Komunitas Kertas Kosong. Skala `tinta50` sampai `tinta950` sama dengan situs (`apps/web`, global.css), jadi
/// portal dan situs terasa satu keluarga.
class Warna {
  static const tinta50 = Color(0xFFF1F7FA);
  static const tinta100 = Color(0xFFE1EEF4);
  static const tinta200 = Color(0xFFC3DDE8);
  static const tinta300 = Color(0xFF95C2D5);
  static const tinta400 = Color(0xFF5F9DB7);
  static const tinta500 = Color(0xFF4A87A0);
  static const tinta600 = Color(0xFF3B7186);
  static const tinta700 = Color(0xFF325C6D);
  static const tinta800 = Color(0xFF2C4D5B);
  static const tinta900 = Color(0xFF1F3A46);
  static const tinta950 = Color(0xFF13262F);

  /// Nama lama, tetap dipakai di banyak layar.
  static const tinta = tinta600;
  static const tintaTua = tinta900;
  static const tintaMuda = tinta100;

  static const kertas = Color(0xFFFBFAF6);
  static const stabilo = Color(0xFFFFE680);

  /// Teks isi dan teks keterangan (kontras >= 4,5:1 di atas putih dan kertas).
  static const teks = Color(0xFF334155);
  static const teksRedup = Color(0xFF475569);

  /// Garis kartu dan pemisah, serta garis komponen yang harus terlihat (kolom isian, kontras >= 3:1).
  static const garis = tinta100;
  static const garisTegas = tinta400;

  static const benar = Color(0xFF15803D);
  static const salah = Color(0xFFB91C1C);
  static const ragu = Color(0xFFF59E0B);

  /// Versi gelap dari [ragu] untuk teks di atas putih (kontras >= 4,5:1).
  static const raguTeks = Color(0xFFB45309);
}

/// Skala jarak (dp), sama dengan skala Tailwind di situs: `s4` = 16.
abstract final class Jarak {
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;
  static const double s8 = 32;
  static const double s10 = 40;

  /// Jarak tepi halaman: 16 di ponsel, 24 di layar lebar.
  static double tepi(BuildContext context) => MediaQuery.sizeOf(context).width < 600 ? s4 : s6;
}

/// Skala sudut. Kartu utama besar, kolom isian, spanduk, dan ubin di dalam kartu sedang, tombol berbentuk pil.
abstract final class Sudut {
  static const double kecil = 8;
  static const double sedang = 12;
  static const double besar = 16;
  static const double dialog = 20;

  /// Kartu "tiket" yang berdiri sendiri di tengah layar (kode QR absen).
  static const double tiket = 24;

  static const BorderRadius rKecil = BorderRadius.all(Radius.circular(kecil));
  static const BorderRadius rSedang = BorderRadius.all(Radius.circular(sedang));
  static const BorderRadius rBesar = BorderRadius.all(Radius.circular(besar));
  static const BorderRadius rDialog = BorderRadius.all(Radius.circular(dialog));

  /// Bentuk pil untuk label dan penanda kecil.
  static const BorderRadius rPil = BorderRadius.all(Radius.circular(999));
}

/// Kartu atau baris yang dipilih (selain kotak centangnya): latar tinta muda dan garis tepi tinta, jadi tidak hanya warna.
abstract final class Terpilih {
  static const Color latar = Warna.tinta50;
  static const ShapeBorder bentuk = RoundedRectangleBorder(
    borderRadius: Sudut.rBesar,
    side: BorderSide(color: Warna.tinta400, width: 1.5),
  );
}

/// Nada pesan dan label: info, sukses, peringatan, bahaya, dan sorot (stabilo, untuk hal yang perlu dilihat lebih dulu).
/// Teks tiap nada berkontras >= 4,5:1 di atas latarnya; arti tidak hanya dibawa warna, selalu ada ikon atau kata.
enum Nada {
  info(Color(0xFFF1F7FA), Color(0xFFC3DDE8), Color(0xFF325C6D), Color(0xFF13262F), Icons.info_outline),
  sukses(Color(0xFFF0FDF4), Color(0xFFBBF7D0), Warna.benar, Color(0xFF14532D), Icons.check_circle_outline),
  peringatan(Color(0xFFFFFBEB), Color(0xFFFDE68A), Warna.raguTeks, Color(0xFF78350F), Icons.warning_amber_rounded),
  bahaya(Color(0xFFFEF2F2), Color(0xFFFECACA), Warna.salah, Color(0xFF7F1D1D), Icons.error_outline),
  sorot(Color(0xFFFFF6CC), Warna.stabilo, Warna.tinta900, Warna.tinta950, Icons.lightbulb_outline);

  const Nada(this.latar, this.garis, this.ikon, this.teks, this.ikonBawaan);

  final Color latar;
  final Color garis;
  final Color ikon;
  final Color teks;
  final IconData ikonBawaan;
}

/// Gaya teks tambahan di luar peran Material.
extension GayaTeksPortal on TextTheme {
  /// Teks kecil berhuruf kapital di atas judul ("KOMUNITAS", "BAGIAN 2 DARI 8").
  TextStyle get eyebrow =>
      (labelSmall ?? const TextStyle()).copyWith(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: Warna.tinta600);

  /// Angka besar (poin, hitung mundur) dengan lebar digit sama supaya tidak bergoyang saat berubah.
  TextStyle get angka => (titleLarge ?? const TextStyle()).copyWith(
    fontWeight: FontWeight.w800,
    color: Warna.tinta900,
    fontFeatures: const [FontFeature.tabularFigures(), ...fiturTeks],
  );
}

/// Fitur font untuk semua gaya teks. Plus Jakarta Sans punya `calt` (contextual alternates) yang menggambar huruf x di
/// samping angka sebagai tanda kali: soal "3x + 2" tampil "3× + 2". Soal dan jawaban harus tampil apa adanya, jadi fitur itu
/// dimatikan. Gaya yang mengatur `fontFeatures` sendiri harus menyertakan daftar ini juga.
const List<FontFeature> fiturTeks = [FontFeature.disable('calt')];

TextStyle? _tanpaCalt(TextStyle? s) => s?.copyWith(fontFeatures: fiturTeks);

/// Garis tepi penanda fokus untuk pemakai papan ketik (Tab), dipakai tema untuk tombol dan chip. Digambar di luar tepi tombol,
/// karena di atas warna tombol utama garis segelap apa pun kurang kontras. Hanya saat papan ketik atau tetikus dipakai: fokus juga
/// menyala di layar sentuh, misalnya di tombol Batal dialog konfirmasi. ListTile dan kartu yang bisa diketuk tetap memakai penanda
/// bawaan Material. Tombol di atas latar gelap (mode layar bersama) memakai [warna] putih. Ruas SegmentedButton memakai latar
/// gelap, karena garis tepinya milik semua ruas bersama.
WidgetStateProperty<BorderSide?> sisiFokus([Color warna = Warna.tinta950]) =>
    WidgetStateProperty.resolveWith((s) => _fokusPapanKetik(s) ? _garisFokus(warna) : null);

BorderSide _garisFokus(Color warna) => BorderSide(color: warna, width: 3, strokeAlign: BorderSide.strokeAlignOutside);

bool _fokusPapanKetik(Set<WidgetState> s) =>
    s.contains(WidgetState.focused) && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

/// Bentuk tombol mengambang bersudut [sudut] dengan garis [sisiFokus]: tombol itu tidak punya `side` per keadaan.
ShapeBorder bentukMengambang(BorderRadius sudut) => WidgetStateOutlinedBorder.resolveWith(
  (s) => RoundedRectangleBorder(borderRadius: sudut, side: _fokusPapanKetik(s) ? _garisFokus(Warna.tinta950) : BorderSide.none),
);

/// Keluarga font portal (Plus Jakarta Sans, dibundel di assets/fonts). Tiap ketebalan punya berkasnya sendiri, jadi
/// `copyWith(fontWeight: ...)` di layar mana pun memakai huruf tebal yang asli.
const keluargaFont = 'PlusJakartaSans';

ThemeData buatTema() {
  final skema = ColorScheme.fromSeed(
    seedColor: Warna.tinta,
    primary: Warna.tinta600,
    onPrimary: Colors.white,
    primaryContainer: Warna.tinta100,
    onPrimaryContainer: Warna.tinta900,
    secondaryContainer: Warna.tinta100,
    onSecondaryContainer: Warna.tinta900,
    surface: Colors.white,
    onSurface: Warna.tinta950,
    onSurfaceVariant: Warna.teksRedup,
    outline: Warna.tinta400,
    outlineVariant: Warna.tinta100,
    error: Warna.salah,
    surfaceTint: Colors.transparent,
  );
  final dasar = ThemeData(colorScheme: skema, useMaterial3: true, fontFamily: keluargaFont);
  final t = dasar.textTheme;
  final gaya = t.copyWith(
    headlineLarge: t.headlineLarge?.copyWith(fontWeight: FontWeight.w800, color: Warna.tinta950, letterSpacing: -0.5),
    headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: Warna.tinta950, letterSpacing: -0.4),
    headlineSmall: t.headlineSmall?.copyWith(fontSize: 24, fontWeight: FontWeight.w800, color: Warna.tinta950, letterSpacing: -0.3),
    titleLarge: t.titleLarge?.copyWith(fontSize: 22, fontWeight: FontWeight.w700, color: Warna.tinta950, letterSpacing: -0.2),
    titleMedium: t.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: Warna.tinta950),
    titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta900),
    bodyLarge: t.bodyLarge?.copyWith(color: Warna.teks),
    bodyMedium: t.bodyMedium?.copyWith(color: Warna.teks),
    bodySmall: t.bodySmall?.copyWith(color: Warna.teksRedup),
    labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );
  final teks = TextTheme(
    displayLarge: _tanpaCalt(gaya.displayLarge),
    displayMedium: _tanpaCalt(gaya.displayMedium),
    displaySmall: _tanpaCalt(gaya.displaySmall),
    headlineLarge: _tanpaCalt(gaya.headlineLarge),
    headlineMedium: _tanpaCalt(gaya.headlineMedium),
    headlineSmall: _tanpaCalt(gaya.headlineSmall),
    titleLarge: _tanpaCalt(gaya.titleLarge),
    titleMedium: _tanpaCalt(gaya.titleMedium),
    titleSmall: _tanpaCalt(gaya.titleSmall),
    bodyLarge: _tanpaCalt(gaya.bodyLarge),
    bodyMedium: _tanpaCalt(gaya.bodyMedium),
    bodySmall: _tanpaCalt(gaya.bodySmall),
    labelLarge: _tanpaCalt(gaya.labelLarge),
    labelMedium: _tanpaCalt(gaya.labelMedium),
    labelSmall: _tanpaCalt(gaya.labelSmall),
  );

  const ukuranTombol = Size(64, 48);
  const paddingTombol = EdgeInsets.symmetric(horizontal: 20, vertical: 12);
  final gayaLabelTombol = teks.labelLarge?.copyWith(fontWeight: FontWeight.w600);
  bool terpilih(Set<WidgetState> s) => s.contains(WidgetState.selected);
  bool nonaktif(Set<WidgetState> s) => s.contains(WidgetState.disabled);

  OutlineInputBorder garisIsian(Color warna, [double tebal = 1]) =>
      OutlineInputBorder(borderRadius: Sudut.rSedang, borderSide: BorderSide(color: warna, width: tebal));

  final ruas = SegmentedButton.styleFrom(
    selectedBackgroundColor: Warna.tinta100,
    selectedForegroundColor: Warna.tinta900,
    foregroundColor: Warna.tinta800,
    side: const BorderSide(color: Warna.tinta300),
    textStyle: gayaLabelTombol,
    tapTargetSize: MaterialTapTargetSize.padded,
  );

  return ThemeData(
    colorScheme: skema,
    useMaterial3: true,
    fontFamily: keluargaFont,
    // Kepadatan dan sasaran sentuh sama di semua perangkat: di desktop pun tombol setinggi 48 dp.
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    scaffoldBackgroundColor: Warna.kertas,
    textTheme: teks,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: Warna.tinta950,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const Border(bottom: BorderSide(color: Warna.garis)),
      titleTextStyle: teks.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
      iconTheme: const IconThemeData(color: Warna.tinta800),
      actionsIconTheme: const IconThemeData(color: Warna.tinta800),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: Warna.tinta100,
      // Sedikit lebih kecil dan tanpa jarak huruf tambahan supaya label terpanjang ("Perpustakaan") muat satu baris di lima menu selebar 390 dp.
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => teks.labelMedium?.copyWith(
          fontWeight: terpilih(s) ? FontWeight.w700 : FontWeight.w500,
          color: terpilih(s) ? Warna.tinta900 : Warna.teksRedup,
          fontSize: 11.5,
          letterSpacing: 0,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: terpilih(s) ? Warna.tinta900 : Warna.teksRedup)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Warna.tinta100,
      useIndicator: true,
      minWidth: 88,
      selectedIconTheme: const IconThemeData(color: Warna.tinta900),
      unselectedIconTheme: const IconThemeData(color: Warna.teksRedup),
      selectedLabelTextStyle: teks.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta900),
      unselectedLabelTextStyle: teks.labelMedium?.copyWith(fontWeight: FontWeight.w500, color: Warna.teksRedup),
    ),
    cardTheme: const CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: Sudut.rBesar, side: BorderSide(color: Warna.garis)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: garisIsian(Warna.garisTegas),
      enabledBorder: garisIsian(Warna.garisTegas),
      focusedBorder: garisIsian(Warna.tinta600, 2),
      errorBorder: garisIsian(Warna.salah),
      focusedErrorBorder: garisIsian(Warna.salah, 2),
      disabledBorder: garisIsian(Warna.tinta100),
      hintStyle: teks.bodyLarge?.copyWith(color: Warna.teksRedup),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: ukuranTombol,
        padding: paddingTombol,
        shape: const StadiumBorder(),
        textStyle: gayaLabelTombol,
        tapTargetSize: MaterialTapTargetSize.padded,
      ).copyWith(side: sisiFokus()),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: ukuranTombol,
        padding: paddingTombol,
        shape: const StadiumBorder(),
        textStyle: gayaLabelTombol,
        tapTargetSize: MaterialTapTargetSize.padded,
      ).copyWith(side: sisiFokus()),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            minimumSize: ukuranTombol,
            padding: paddingTombol,
            shape: const StadiumBorder(),
            foregroundColor: Warna.tinta700,
            textStyle: gayaLabelTombol,
            tapTargetSize: MaterialTapTargetSize.padded,
          ).copyWith(
            side: WidgetStateProperty.resolveWith((s) => _fokusPapanKetik(s) ? _garisFokus(Warna.tinta950) : BorderSide(color: nonaktif(s) ? Warna.tinta100 : Warna.tinta300)),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        foregroundColor: Warna.tinta700,
        textStyle: gayaLabelTombol,
        tapTargetSize: MaterialTapTargetSize.padded,
      ).copyWith(side: sisiFokus()),
    ),
    iconButtonTheme: IconButtonThemeData(style: ButtonStyle(side: sisiFokus())),
    // Butir menu dibangun dari tombol teks, tetapi fokusnya mengikuti tetikus: penandanya cukup latar bawaannya, tanpa garis tebal.
    menuButtonTheme: const MenuButtonThemeData(style: ButtonStyle(side: WidgetStatePropertyAll(BorderSide.none))),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ruas.copyWith(
        backgroundColor: WidgetStateProperty.resolveWith((s) => _fokusPapanKetik(s) ? Warna.tinta700 : ruas.backgroundColor?.resolve(s)),
        foregroundColor: WidgetStateProperty.resolveWith((s) => _fokusPapanKetik(s) ? Colors.white : ruas.foregroundColor?.resolve(s)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(shape: bentukMengambang(Sudut.rBesar)),
    chipTheme: dasar.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: WidgetStateBorderSide.resolveWith((s) => _fokusPapanKetik(s) ? _garisFokus(Warna.tinta950) : const BorderSide(color: Warna.tinta200)),
      color: WidgetStateProperty.resolveWith(
        (s) => terpilih(s)
            ? Warna.tinta100
            : nonaktif(s)
            ? Warna.tinta50
            : Colors.white,
      ),
      labelStyle: teks.labelLarge?.copyWith(fontWeight: FontWeight.w600, color: Warna.tinta900),
      checkmarkColor: Warna.tinta900,
      iconTheme: const IconThemeData(color: Warna.tinta700, size: 18),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: Warna.tinta800,
      unselectedLabelColor: Warna.teksRedup,
      indicatorColor: Warna.tinta600,
      dividerColor: Warna.garis,
      labelStyle: teks.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      unselectedLabelStyle: teks.titleSmall?.copyWith(fontWeight: FontWeight.w500),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Warna.tinta950,
      contentTextStyle: teks.bodyMedium?.copyWith(color: Colors.white),
      actionTextColor: Warna.stabilo,
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: Sudut.rSedang),
    ),
    dialogTheme: DialogThemeData(
      // Jarak tepi 16 dp (bawaan 40): di ponsel 390 dp dialog jadi 358 dp, bukan 310 dp. Di layar lebar tiap dialog membatasi
      // lebarnya sendiri: `constraints: batasDialog` (widget/umum.dart) atau isi yang lebarnya sudah ditentukan.
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: Sudut.rDialog),
      titleTextStyle: teks.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
      contentTextStyle: teks.bodyMedium,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Sudut.dialog))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shape: const RoundedRectangleBorder(borderRadius: Sudut.rSedang, side: BorderSide(color: Warna.garis)),
      textStyle: teks.bodyMedium,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: Warna.tinta700,
      selectedColor: Warna.tinta900,
      selectedTileColor: Warna.tinta100,
      shape: RoundedRectangleBorder(borderRadius: Sudut.rSedang),
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: Sudut.rSedang),
      collapsedShape: RoundedRectangleBorder(borderRadius: Sudut.rSedang),
      iconColor: Warna.tinta700,
      collapsedIconColor: Warna.tinta700,
      textColor: Warna.tinta950,
      collapsedTextColor: Warna.tinta950,
      // Isi yang lebih sempit dari kartunya (satu kalimat pendek) mulai dari tepi kiri, bukan di tengah.
      expandedAlignment: Alignment.centerLeft,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Warna.tinta600,
      linearTrackColor: Warna.tinta100,
      circularTrackColor: Colors.transparent,
    ),
    checkboxTheme: const CheckboxThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(4)))),
    tooltipTheme: TooltipThemeData(
      decoration: const BoxDecoration(color: Warna.tinta950, borderRadius: Sudut.rKecil),
      textStyle: teks.bodySmall?.copyWith(color: Colors.white),
    ),
    dataTableTheme: DataTableThemeData(
      headingRowColor: const WidgetStatePropertyAll(Warna.tinta50),
      headingTextStyle: teks.titleSmall,
      dividerThickness: 1,
    ),
    dividerTheme: const DividerThemeData(color: Warna.garis, thickness: 1),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: Sudut.rDialog),
    ),
    timePickerTheme: const TimePickerThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: Sudut.rDialog),
    ),
    extensions: [
      // Isi Markdown (materi, kabar, soal, panduan): judulnya tidak boleh lebih besar daripada judul halaman, dan tautannya
      // berkontras >= 4,5:1 di atas putih dan kertas (bawaan paket: 57 sp dan biru muda).
      GptMarkdownThemeData(
        brightness: Brightness.light,
        h1: teks.titleLarge?.copyWith(fontSize: 20),
        h2: teks.titleLarge?.copyWith(fontSize: 18),
        h3: teks.titleMedium,
        h4: teks.titleMedium,
        h5: teks.titleSmall,
        h6: teks.titleSmall,
        hrLineColor: Warna.garis,
        linkColor: Warna.tinta600,
        linkHoverColor: Warna.tinta800,
      ),
    ],
  );
}
