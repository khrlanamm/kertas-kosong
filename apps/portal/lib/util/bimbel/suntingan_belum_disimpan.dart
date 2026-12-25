import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../widget/umum.dart';
import '../judul_tab.dart';
import '../riwayat_browser.dart';
import '../tahan_tutup.dart';

/// Catatan editor yang sedang punya perubahan belum disimpan. Editor menulisnya ([atur], [lepas]); `GoRoute.onExit` membacanya
/// ([tanyaBuangSuntingan]) untuk menahan navigasi yang tidak lewat tombol kembali editor: Back peramban dan `go()` dari menu.
///
/// Sengaja objek biasa, bukan state Riverpod: tidak ada widget yang perlu dibangun ulang olehnya, dan editor harus bisa
/// melepas tandanya di `dispose` (saat pohon widget sedang difinalisasi, provider tidak boleh diubah). Tanda dipegang per
/// pemilik supaya editor lama yang baru di-dispose tidak menghapus tanda editor baru yang sudah terpasang.
///
/// Tiap tanda boleh punya lingkup: `matchedLocation` rute pemiliknya (mis. `/admin/ujian/u1`). Rute bertingkat menjalankan
/// `onExit` setiap rute yang ditinggalkan, dari yang terdalam; dengan lingkup, `onExit` editor tryout tidak ikut bertanya
/// atas suntingan editor soal di rute anaknya (dan sebaliknya), jadi dialog tidak muncul dua kali. Tanda tanpa lingkup
/// berlaku di rute mana pun (perilaku lama).
class PenandaSuntingan {
  PenandaSuntingan({this.padaBerubah});

  /// Dipanggil hanya saat [ada] berganti nilai.
  final void Function(bool ada)? padaBerubah;

  /// Pemilik yang punya perubahan, beserta lingkupnya (null = semua rute).
  final Map<Object, String?> _pemilik = {};

  /// Dialog konfirmasi sedang terbuka; permintaan keluar berikutnya ditolak supaya dialog tidak bertumpuk.
  bool _bertanya = false;

  /// Tampilkan [dialog] konfirmasi buang milik tombol kembali editor, selagi tidak ada dialog lain dari sini. Tanpa ini Back
  /// peramban saat dialog tombol kembali terbuka menumpuk dialog kedua di atasnya.
  Future<bool> tanya(Future<bool> Function() dialog) async {
    if (_bertanya) return false;
    _bertanya = true;
    try {
      return await dialog();
    } finally {
      _bertanya = false;
    }
  }

  /// Ada editor dengan perubahan yang belum disimpan.
  bool get ada => _pemilik.isNotEmpty;

  /// Ada perubahan yang belum disimpan milik rute di [lokasi] (`matchedLocation`): tanda tanpa lingkup, atau yang
  /// lingkupnya sama dengan [lokasi].
  bool adaDi(String lokasi) => _pemilik.values.any((l) => l == null || l == lokasi);

  /// Seperti [adaDi], tetapi hanya isian di dialog di atas halamannya ([LaporIsianDialog.diDialog]).
  bool adaDialogDi(String lokasi) => _pemilik.entries.any((e) => (e.value == null || e.value == lokasi) && _diDialog(e.key));

  static bool _diDialog(Object pemilik) => pemilik is LaporIsianDialog && pemilik.diDialog;

  /// [pemilik] (State editor) melaporkan keadaannya saat ini. [lingkup] = `matchedLocation` rute editornya; null bila
  /// tanda berlaku di rute mana pun.
  void atur(Object pemilik, bool berubah, {String? lingkup}) {
    final dulu = ada;
    if (berubah) {
      _pemilik[pemilik] = lingkup;
    } else {
      _pemilik.remove(pemilik);
    }
    if (ada != dulu) padaBerubah?.call(ada);
  }

  /// Perubahan [pemilik] sudah disimpan atau dibuang, atau editornya ditutup.
  void lepas(Object pemilik) => atur(pemilik, false);
}

/// Selama ada perubahan, browser juga bertanya sebelum tab ditutup atau dimuat ulang ([tahanTutup]): kejadian itu, termasuk alamat
/// yang diketik di bilah alamat, tidak lewat router.
final suntinganBelumDisimpanProvider = Provider<PenandaSuntingan>((ref) {
  final penahan = Object();
  ref.onDispose(() => tahanTutup(penahan, false));
  return PenandaSuntingan(padaBerubah: (ada) => tahanTutup(penahan, ada));
});

/// Seperti [suntinganBelumDisimpanProvider], untuk subtes tryout yang sedang dikerjakan ([tanyaTinggalkanPengerjaan]). Tab tidak
/// ditahan di sini: jawabannya tersimpan sendiri, jadi `HalamanPengerjaan` menahannya hanya selama ada jawaban yang belum terkirim.
final pengerjaanBerjalanProvider = Provider<PenandaSuntingan>((ref) => PenandaSuntingan());

/// `GoRoute.onExit` rute editor. Mengembalikan false (navigasi dibatalkan) bila ada perubahan belum disimpan milik rute
/// yang ditinggalkan ([PenandaSuntingan.adaDi]) dan pengguna memilih tetap di halaman.
///
/// Pengalihan gerbang tidak ditahan: bila pengalihan tingkat atas router sendiri menolak alamat editor ini (keluar akun,
/// email belum terverifikasi, profil atau keanggotaan hilang), pengguna memang tidak boleh lagi di sini, jadi keluar tanpa
/// dialog. Tombol kembali editor sudah bertanya sendiri dan melepas tandanya sebelum bernavigasi, jadi tidak ada dialog ganda.
///
/// Halaman yang tetap terbuka di tujuan juga tidak bertanya ([_tetapTerbuka]); dialog di atasnya dijaga [tanyaTutupDialog].
///
/// Tanpa perubahan jawabannya langsung `true`, bukan Future: go_router menunda pindah halaman selama menunggu Future, dan pindah
/// menu yang biasa tidak boleh ikut tertunda.
FutureOr<bool> tanyaBuangSuntingan(BuildContext context, GoRouterState state) =>
    _tanya(context, state, suntinganBelumDisimpanProvider, _buangPerubahan);

/// `GoRoute.onExit` pengerjaan subtes: Back peramban atau usapan kembali tidak boleh diam-diam mengeluarkan peserta selagi
/// waktunya berjalan. Aturan pengalihannya sama dengan [tanyaBuangSuntingan].
FutureOr<bool> tanyaTinggalkanPengerjaan(BuildContext context, GoRouterState state) => _tanya(context, state, pengerjaanBerjalanProvider, (
  judul: 'Tinggalkan pengerjaan?',
  isi: 'Waktu subtes tetap berjalan. Jawaban yang sudah tersimpan tidak hilang, dan kamu bisa melanjutkan selama waktunya masih ada.',
  ya: 'Tinggalkan',
));

typedef _Pertanyaan = ({String judul, String isi, String ya});

const _Pertanyaan _buangPerubahan = (judul: 'Buang perubahan?', isi: 'Perubahan yang belum disimpan akan hilang.', ya: 'Buang');

FutureOr<bool> _tanya(BuildContext context, GoRouterState state, Provider<PenandaSuntingan> sumber, _Pertanyaan pertanyaan) {
  final penanda = ProviderScope.containerOf(context, listen: false).read(sumber);
  if (!penanda.adaDi(state.matchedLocation)) return true;
  return _tahan(context, state, penanda, pertanyaan);
}

Future<bool> _tahan(BuildContext context, GoRouterState state, PenandaSuntingan penanda, _Pertanyaan pertanyaan) async {
  if (await _tanpaTahan(context, state) || !context.mounted) return true;
  return _ajukan(context, penanda, pertanyaan);
}

Future<bool> _ajukan(BuildContext context, PenandaSuntingan penanda, _Pertanyaan p) async {
  final router = GoRouter.maybeOf(context);
  return await penanda.tanya(() => konfirmasi(context, judul: p.judul, isi: p.isi, ya: p.ya, bahaya: true)) || _tetapDiSini(router);
}

/// Penjaga halaman teratas yang akan tertutup halaman lain tetapi tetap terbuka di bawahnya (`jagaPopup`). Isian di halamannya sendiri
/// tidak hilang, jadi yang dijaga hanya yang ada di atasnya: isian di dialog ditanyakan, dan Kembali browser menutup lapisan lebih
/// dulu seperti di [tutupLapisanAtauTanya].
FutureOr<bool> tanyaTutupDialog(BuildContext context, GoRouterState state) {
  final wadah = ProviderScope.containerOf(context, listen: false);
  final router = GoRouter.of(context);
  final lapisan = wadah.read(lapisanTerbukaProvider);
  if (browserSudahPindah(router) && lapisan.adaDi(state.matchedLocation)) {
    lapisan.tutupDi(state.matchedLocation);
    return _tetapDiSini(router);
  }
  final penanda = wadah.read(suntinganBelumDisimpanProvider);
  return penanda.adaDialogDi(state.matchedLocation) ? _ajukan(context, penanda, _buangPerubahan) : true;
}

/// Jawaban `onExit` bila halamannya tetap terbuka. Kembali browser sudah memasang judul halaman tujuannya di tab.
bool _tetapDiSini(GoRouter? router) {
  if (router != null && browserSudahPindah(router)) ulangJudulTab(router);
  return false;
}

/// Perpindahan yang tidak boleh ditahan: halamannya tetap terbuka di tujuan, atau gerbang router sendiri menolak alamatnya.
Future<bool> _tanpaTahan(BuildContext context, GoRouterState state) async {
  final router = GoRouter.maybeOf(context);
  if (router == null) return false;
  return _tetapTerbuka(router, state) || await router.configuration.topRedirect(context, state) != null;
}

/// Halaman [state] tetap terbuka di tujuan navigasi yang sedang diproses, jadi suntingannya tidak hilang.
///
/// Back dan Forward peramban membawa daftar halaman dari riwayat. go_router membuat ulang entri setiap halaman hasil `push` dari
/// daftar itu, sehingga Profil yang masih terbuka di bawah Kabar ikut dianggap ditinggalkan dan `onExit`-nya dipanggil.
bool _tetapTerbuka(GoRouter router, GoRouterState state) {
  final tujuan = _halamanPush(router.routeInformationProvider.value.state);
  // Saat halaman ini ditutup dengan `pop`, provider masih memegang daftar yang sekarang, termasuk halaman ini sendiri. Itu bukan
  // tujuan, jadi tetap harus bertanya.
  final kini = _halamanPush(router.routeInformationParser.restoreRouteInformation(router.routerDelegate.currentConfiguration)?.state);
  // Alamat ikut dibandingkan: `replace` (pindah soal di bank soal) memakai kunci halaman yang sama untuk alamat yang berbeda.
  return !listEquals(tujuan, kini) && tujuan.contains((state.pageKey.value, state.uri.toString()));
}

/// Kunci dan alamat halaman hasil `push` di keadaan rute yang ditulis go_router ke riwayat peramban (`RouteMatchListCodec`).
/// Kosong bila keadaannya bukan peta itu: `go()`, `push()`, dan alamat yang diketik.
List<(String, String)> _halamanPush(Object? keadaan) => [
  if (keadaan case {'imperativeMatches': final List<Object?> daftar})
    for (final halaman in daftar)
      if (halaman case {'pageKey': final String kunci, 'location': final String alamat}) (kunci, alamat),
];

/// Dialog berisian yang melapor ke penjaga rute, supaya Back peramban dan menu bertanya dulu seperti tombol **Batal** dialog itu.
/// Bisa juga dipakai kotak isian yang menyimpan dirinya sendiri di dalam halaman atau panel (catatan peninjau, catatan pendaftar).
///
/// Pemakainya memanggil [laporIsian] dari pendengar kolomnya setiap kali isiannya berubah, dan menutup dialognya dengan
/// [tutupIsian]. Jangan melapor dari `build`: dialog masih dibangun selama animasi tutupnya, dan tandanya akan terpasang lagi.
mixin LaporIsianDialog<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  late final PenandaSuntingan _penanda;

  /// Rute halaman di belakang dialog, dibaca sekali saat dialog dibuka. Null (berlaku di rute mana pun) bila tanpa router.
  late final String? _lingkup;

  /// Lingkup tandanya (`matchedLocation`). Ganti bila isian ini bagian dari halaman yang alamatnya sudah diketahui.
  String? get lingkupIsian => _lingkup;

  /// Isian ini ada di dialog, bukan di halamannya sendiri: ikut tertutup begitu halaman lain terbuka (`tutupPopupSaatPindah`).
  bool get diDialog => mounted && ModalRoute.of(context)?.settings is! Page;

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    _lingkup = GoRouter.maybeOf(context)?.state.matchedLocation;
  }

  void laporIsian(bool berubah) => _penanda.atur(this, berubah, lingkup: lingkupIsian);

  /// Lepas tanda isiannya, lalu tutup dialog ini dengan [hasil]. Jangan memakai `Navigator.pop` langsung sesudah menunggu server:
  /// Back peramban bisa sudah membuka pertanyaannya di atas dialog, dan `pop` menutup yang teratas.
  void tutupIsian([Object? hasil]) {
    laporIsian(false);
    final rute = ModalRoute.of(context);
    if (rute == null || !rute.isActive) return;
    Navigator.of(context)
      ..popUntil((r) => r == rute)
      ..pop(hasil);
  }

  /// Pertanyaan tombol tutup dialog. Tidak bertumpuk dengan pertanyaan penjaga rute ([PenandaSuntingan.tanya]).
  Future<bool> tanyaBuangIsian({String judul = 'Buang perubahan?', String isi = 'Isian yang belum disimpan akan hilang.', String ya = 'Buang'}) =>
      _penanda.tanya(() => konfirmasi(context, judul: judul, isi: isi, ya: ya, bahaya: true));

  @override
  void dispose() {
    _penanda.lepas(this);
    super.dispose();
  }
}

/// Lapisan yang menutupi halamannya tanpa alamat sendiri: Mode layar bersama di layar QR, dan detail yang memenuhi layar ponsel
/// ([LapisanDialog]). Back peramban menutupnya lebih dulu ([tutupLapisanAtauTanya]); Back berikutnya baru meninggalkan halamannya.
///
/// Objek biasa seperti [PenandaSuntingan]. Terbuka atau tidaknya dibaca lewat fungsi, jadi pemiliknya cukup memasang sekali dan
/// melepas di `dispose`: tidak ada keadaan yang bisa tertinggal.
class LapisanTerbuka {
  final Map<Object, ({String lingkup, bool Function() terbuka, VoidCallback tutup})> _lapisan = {};

  /// [lingkup] = `matchedLocation` halaman yang ditutupi. [tutup] boleh bertanya dulu.
  void pasang(Object pemilik, {required String lingkup, required bool Function() terbuka, required VoidCallback tutup}) =>
      _lapisan[pemilik] = (lingkup: lingkup, terbuka: terbuka, tutup: tutup);

  void lepas(Object pemilik) => _lapisan.remove(pemilik);

  bool adaDi(String lokasi) => _teratas(lokasi) != null;

  void tutupDi(String lokasi) => _teratas(lokasi)?.tutup();

  /// Yang dipasang terakhir ada di atas.
  ({String lingkup, bool Function() terbuka, VoidCallback tutup})? _teratas(String lokasi) =>
      _lapisan.values.where((l) => l.lingkup == lokasi && l.terbuka()).lastOrNull;
}

final lapisanTerbukaProvider = Provider<LapisanTerbuka>((ref) => LapisanTerbuka());

/// `GoRoute.onExit` halaman yang bisa punya lapisan ([LapisanTerbuka]): selama ada yang terbuka, Back hanya menutup lapisan itu.
/// Tanpa lapisan sama dengan [tanyaBuangSuntingan], termasuk jawabannya yang langsung.
FutureOr<bool> tutupLapisanAtauTanya(BuildContext context, GoRouterState state) {
  final lapisan = ProviderScope.containerOf(context, listen: false).read(lapisanTerbukaProvider);
  return lapisan.adaDi(state.matchedLocation) ? _tutupLapisan(context, state, lapisan) : tanyaBuangSuntingan(context, state);
}

Future<bool> _tutupLapisan(BuildContext context, GoRouterState state, LapisanTerbuka lapisan) async {
  final router = GoRouter.maybeOf(context);
  if (await _tanpaTahan(context, state)) return true;
  lapisan.tutupDi(state.matchedLocation);
  return _tetapDiSini(router);
}

/// Isi dialog yang memenuhi layar ponsel (`Dialog.fullscreen`): bagi pemakainya terlihat seperti halaman sendiri, jadi Back
/// peramban menutup dialognya, bukan meninggalkan halaman di belakangnya. Rute halamannya memakai [tutupLapisanAtauTanya].
class LapisanDialog extends ConsumerStatefulWidget {
  const LapisanDialog({super.key, required this.tutup, required this.child});

  /// Sama dengan tombol Tutup dialognya, termasuk pertanyaannya bila ada isian yang belum disimpan.
  final VoidCallback tutup;
  final Widget child;

  @override
  ConsumerState<LapisanDialog> createState() => _LapisanDialogState();
}

class _LapisanDialogState extends ConsumerState<LapisanDialog> {
  late final LapisanTerbuka _lapisan;
  ModalRoute<Object?>? _rute;

  /// `isActive`, bukan sampai widgetnya dibuang: menutup dialog lalu pindah halaman (`pop` lalu `go`) tidak boleh tertahan oleh
  /// lapisan yang tinggal menyelesaikan animasinya.
  bool get _terbuka => _rute?.isActive ?? false;

  @override
  void initState() {
    super.initState();
    _lapisan = ref.read(lapisanTerbukaProvider);
    // Alamat halaman di belakang dialog; tanpa router tidak ada Back yang perlu ditangkap.
    final lingkup = GoRouter.maybeOf(context)?.state.matchedLocation;
    if (lingkup != null) _lapisan.pasang(this, lingkup: lingkup, terbuka: () => _terbuka, tutup: _tutup);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rute = ModalRoute.of(context);
  }

  /// Pertanyaan atau pilihan yang terbuka di atas dialog ini tertutup lebih dulu.
  void _tutup() {
    final rute = _rute;
    if (rute == null || rute.isCurrent) return widget.tutup();
    unawaited(rute.navigator?.maybePop());
  }

  @override
  void dispose() {
    _lapisan.lepas(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
