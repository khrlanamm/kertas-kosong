import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../widget/umum.dart';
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
/// ditahan: jawabannya tersimpan sendiri, dan pertanyaan browser selagi waktu berjalan hanya mengganggu.
final pengerjaanBerjalanProvider = Provider<PenandaSuntingan>((ref) => PenandaSuntingan());

/// `GoRoute.onExit` rute editor. Mengembalikan false (navigasi dibatalkan) bila ada perubahan belum disimpan milik rute
/// yang ditinggalkan ([PenandaSuntingan.adaDi]) dan pengguna memilih tetap di halaman.
///
/// Pengalihan gerbang tidak ditahan: bila pengalihan tingkat atas router sendiri menolak alamat editor ini (keluar akun,
/// email belum terverifikasi, profil atau keanggotaan hilang), pengguna memang tidak boleh lagi di sini, jadi keluar tanpa
/// dialog. Tombol kembali editor sudah bertanya sendiri dan melepas tandanya sebelum bernavigasi, jadi tidak ada dialog ganda.
///
/// Halaman yang tetap terbuka di tujuan juga tidak bertanya ([_tetapTerbuka]).
///
/// Tanpa perubahan jawabannya langsung `true`, bukan Future: go_router menunda pindah halaman selama menunggu Future, dan pindah
/// menu yang biasa tidak boleh ikut tertunda.
FutureOr<bool> tanyaBuangSuntingan(BuildContext context, GoRouterState state) => _tanya(
  context,
  state,
  suntinganBelumDisimpanProvider,
  judul: 'Buang perubahan?',
  isi: 'Perubahan yang belum disimpan akan hilang.',
  ya: 'Buang',
);

/// `GoRoute.onExit` pengerjaan subtes: Back peramban atau usapan kembali tidak boleh diam-diam mengeluarkan peserta selagi
/// waktunya berjalan. Aturan pengalihannya sama dengan [tanyaBuangSuntingan].
FutureOr<bool> tanyaTinggalkanPengerjaan(BuildContext context, GoRouterState state) => _tanya(
  context,
  state,
  pengerjaanBerjalanProvider,
  judul: 'Tinggalkan pengerjaan?',
  isi: 'Waktu subtes tetap berjalan. Jawaban yang sudah tersimpan tidak hilang, dan kamu bisa melanjutkan selama waktunya masih ada.',
  ya: 'Tinggalkan',
);

FutureOr<bool> _tanya(
  BuildContext context,
  GoRouterState state,
  Provider<PenandaSuntingan> sumber, {
  required String judul,
  required String isi,
  required String ya,
}) {
  final penanda = ProviderScope.containerOf(context, listen: false).read(sumber);
  if (!penanda.adaDi(state.matchedLocation)) return true;
  return _tahan(context, state, penanda, judul: judul, isi: isi, ya: ya);
}

Future<bool> _tahan(
  BuildContext context,
  GoRouterState state,
  PenandaSuntingan penanda, {
  required String judul,
  required String isi,
  required String ya,
}) async {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    if (_tetapTerbuka(router, state)) return true;
    final tujuan = await router.configuration.topRedirect(context, state);
    if (tujuan != null) return true;
    if (!context.mounted) return true;
  }
  return penanda.tanya(() => konfirmasi(context, judul: judul, isi: isi, ya: ya, bahaya: true));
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
