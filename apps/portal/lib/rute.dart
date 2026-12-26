import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'data/bimbel/providers_bimbel.dart';
import 'data/providers.dart';
import 'halaman/admin/admin_shell.dart';
import 'halaman/admin/daftar_pengguna.dart';
import 'halaman/admin/daftar_ujian.dart';
import 'halaman/admin/editor_soal.dart';
import 'halaman/admin/editor_ujian.dart';
import 'halaman/auth/lengkapi_profil.dart';
import 'halaman/auth/masuk.dart';
import 'halaman/auth/verifikasi_email.dart';
import 'halaman/bimbel/admin/daftar_program.dart';
import 'halaman/bimbel/admin/editor_program.dart';
import 'halaman/bimbel/admin/halaman_bank_soal.dart';
import 'halaman/bimbel/admin/halaman_kabar_admin.dart';
import 'halaman/bimbel/admin/halaman_qr_seminar.dart';
import 'halaman/bimbel/admin/halaman_tinjau_soal.dart';
import 'halaman/bimbel/anggota_shell.dart';
import 'halaman/bimbel/banksoal/halaman_editor_soal_saya.dart';
import 'halaman/bimbel/banksoal/halaman_soal_saya.dart';
import 'halaman/bimbel/banksoal/modul_bank.dart' show FilterBank;
import 'halaman/bimbel/bersama/halaman_arsip.dart';
import 'halaman/bimbel/bersama/halaman_jadwal.dart';
import 'halaman/bimbel/bersama/halaman_perpustakaan.dart';
import 'halaman/bimbel/bersama/halaman_peringkat.dart';
import 'halaman/bimbel/bersama/halaman_riwayat_poin.dart';
import 'halaman/bimbel/bersama/halaman_pertemuan.dart';
import 'halaman/bimbel/beranda/halaman_beranda.dart';
import 'halaman/bimbel/daftar/halaman_daftar.dart';
import 'halaman/bimbel/daftar/halaman_daftar_peran.dart';
import 'halaman/bimbel/daftar/halaman_form_daftar.dart';
import 'halaman/bimbel/daftar/halaman_program.dart';
import 'halaman/bimbel/fasilitator/halaman_qr_absen.dart';
import 'halaman/bimbel/konsultasi/halaman_alumni_admin.dart';
import 'halaman/bimbel/konsultasi/halaman_konsultasi.dart';
import 'halaman/bimbel/peserta/halaman_absen.dart';
import 'halaman/bimbel/privasi/halaman_data_saya.dart';
import 'halaman/bimbel/sertifikat/halaman_sertifikat.dart';
import 'halaman/bimbel/sertifikat/halaman_verifikasi.dart';
import 'halaman/bimbel/tentor/halaman_kelola_materi.dart';
import 'halaman/kabar/halaman_kabar.dart';
import 'halaman/memuat.dart';
import 'halaman/siswa/daftar_tryout.dart';
import 'halaman/siswa/detail_ujian.dart';
import 'halaman/siswa/pembahasan.dart';
import 'halaman/siswa/pengerjaan.dart';
import 'halaman/siswa/profil.dart';
import 'layanan/auth.dart';
import 'rute_bimbel/alamat_program.dart';
import 'rute_bimbel/rute_path.dart';
import 'rute_bimbel/tentukan_redirect.dart';
import 'tema.dart';
import 'util/profil.dart';
import 'util/bimbel/suntingan_belum_disimpan.dart';
import 'util/judul_tab.dart';
import 'util/riwayat_browser.dart';
import 'util/tutup_popup.dart';
import 'widget/umum.dart';

/// Router portal. Keputusan pengalihan ada di `tentukanRedirect` (fungsi murni); di sini keadaan provider hanya diubah menjadi
/// masukannya. Router disegarkan hanya bila perubahan login, profil, verifikasi email, atau konteks keanggotaan membuat gerbang
/// memindahkan halaman yang sedang terbuka.
///
/// Peta rute (jalur tanpa shell tampil layar penuh; pembangun jalurnya ada di `Rute`):
/// - Gerbang: `/`, `/memuat`, `/masuk`, `/verifikasi-email`, `/lengkapi-profil`.
/// - Publik tanpa login (tidak pernah dialihkan): `/v` dan `/v/:kode` (verifikasi sertifikat dari QR).
/// - Tanpa shell: `/profil` (query `ke`), `/data-saya`, `/kabar`, `/sertifikat`, `/daftar`, `/daftar/:peran`, `/program/:id`, `/program/:id/daftar/:peran` (query
///   `ke`), `/program/:id/peringkat` dan `/program/:id/perpustakaan` (arsip program lama), `/absen` (query `p`, `s`, `k`), `/pertemuan/:programId/:id` beserta `.../qr` dan `.../materi` (Kelola materi),
///   `/admin/program/:id/qr` (layar QR seminar untuk proyektor), `/soal-saya/:soalId` (editor soal butuh layar
///   penuh, jadi di luar shell), serta tryout `/ujian/:id`, `.../kerjakan/:subtes`, `.../pembahasan`.
/// - `AnggotaShell`: `/beranda`, `/jadwal`, `/perpustakaan`, `/peringkat`, `/soal-saya`, `/konsultasi`, dan daftar tryout
///   `/ujian`. Akun tanpa program juga membuka `/ujian`; cangkangnya lalu hanya memuat Beranda (`/daftar`) dan Tryout.
/// - `AdminShell`: `/admin/program`, `/admin/ujian`, `/admin/bank-soal`, `/admin/pengguna`, `/admin/alumni`, `/admin/kabar`
///   beserta anaknya.
final ruteProvider = Provider<GoRouter>((ref) {
  /// Ke mana gerbang mengalihkan [lokasi] menurut keadaan provider saat ini; null bila boleh tetap di sana.
  String? putuskan(Uri lokasi) {
    final auth = ref.read(authProvider);
    final statusAuth = auth.isLoading
        ? StatusAuth.memuat
        : auth.value == null
        ? StatusAuth.belumMasuk
        : StatusAuth.masuk;

    final pengguna = ref.read(penggunaProvider);
    // Memuat ulang profil akun yang sama (tombol "Coba lagi") memakai nilai lamanya, supaya orang tidak terlempar ke /memuat.
    final statusProfil = pengguna.isLoading && !pengguna.isRefreshing
        ? StatusProfil.memuat
        : pengguna.hasError && !pengguna.hasValue
        ? StatusProfil.gagal
        : pengguna.value == null
        ? StatusProfil.tidakAda
        : StatusProfil.ada(admin: pengguna.value!.admin, lengkap: periksaProfil(pengguna.value!.isiProfil, ref.read(jamServerProvider).sekarang()).isEmpty);

    final konteks = ref.read(konteksSayaProvider);
    // Galat dibaca "ada": beranda menampilkan galatnya dengan tombol "Coba lagi" (lihat StatusKonteks).
    final statusKonteks = konteks.isLoading
        ? StatusKonteks.memuat
        : !konteks.hasError && konteks.value == null
        ? StatusKonteks.tidakAda
        : StatusKonteks.ada;

    final akun = statusAuth == StatusAuth.masuk ? ref.read(layananAuthProvider).pengguna : null;

    // Sesudah tombol Keluar, halaman masuk tidak membawa tujuan (lihat LayananAuth.baruKeluar).
    final baruKeluar = statusAuth == StatusAuth.belumMasuk && ref.read(layananAuthProvider).baruKeluar;

    return tentukanRedirect(
      lokasi: lokasi,
      auth: statusAuth,
      perluVerifikasiEmail: akun != null && perluVerifikasiEmail(akun),
      profil: statusProfil,
      konteks: statusKonteks,
      ingatTujuan: !baruKeluar,
    );
  }

  late final GoRouter router;
  router = GoRouter(
    initialLocation: Rute.akar,
    redirect: (context, state) {
      final tujuan = putuskan(state.uri);
      // Alamat lama yang dibuka Kembali tetapi sekarang ditolak gerbang ikut diganti. Bila tujuannya ditambahkan sesudahnya, Kembali
      // berikutnya membuka alamat lama itu lagi, dan orangnya terkunci di halaman yang sama.
      if (tujuan != null && browserSudahPindah(router)) {
        gantiEntriRiwayat(router);
        ulangJudulTab(router);
      }
      return tujuan;
    },
    routes: tabelRute(),
    errorBuilder: (context, state) => const _HalamanTidakDitemukan(),
  );

  // Tanpa `refreshListenable`: setiap kali disegarkan, go_router membuat ulang entri halaman hasil push lalu memanggil onExit-nya
  // seolah halaman itu ditinggalkan. Dokumen program, keanggotaan, dan profil sering berubah tanpa memindahkan siapa pun, jadi
  // router disegarkan hanya bila gerbang menolak halaman dasarnya (sebelum halaman pertama ada, alamatnya kosong dan dibaca
  // sebagai `/`, yang selalu dialihkan).
  void periksaGerbang() {
    // Data saya mengeluarkan akunnya sendiri begitu server selesai menghapusnya.
    if (ref.read(akunSedangDihapusProvider) && ref.read(authProvider).value != null) return;
    if (putuskan(router.routerDelegate.currentConfiguration.uri) == null) return;
    // Tanpa ini /memuat dan /masuk tertinggal di riwayat browser, dan tombol Kembali dari halaman tujuan mendarat di gerbang yang
    // langsung melempar ke halaman yang sama lagi.
    gantiEntriRiwayat(router);
    router.refresh();
  }

  ref
    ..listen(authProvider, (_, _) => periksaGerbang())
    ..listen(penggunaProvider, (_, _) => periksaGerbang())
    ..listen(verifikasiEmailProvider, (_, _) => periksaGerbang())
    ..listen(konteksSayaProvider, (_, _) => periksaGerbang())
    ..listen(akunSedangDihapusProvider, (_, _) => periksaGerbang());
  ref.onDispose(tutupPopupSaatPindah(router));
  ref.onDispose(ikutiJudulTab(router));
  ref.onDispose(jagaRiwayat(router));
  ref.onDispose(router.dispose);
  return router;
});

/// [ruteProvider] seperti yang dipasang di aplikasi: dialog berisian juga dijaga bila halamannya hanya tertutup halaman lain.
final konfigurasiRuteProvider = Provider<RouterConfig<RouteMatchList>>((ref) => jagaPopup(ref.watch(ruteProvider), tanyaTutupDialog));

/// Tabel rute tanpa pengalihan; dipisah supaya tes bisa memeriksa kecocokannya dengan `Rute.*`.
List<RouteBase> tabelRute() => [
  GoRoute(path: Rute.akar, builder: (context, state) => const HalamanMemuat()),
  GoRoute(path: Rute.memuat, builder: (context, state) => const HalamanMemuat()),
  GoRoute(path: Rute.masukHalaman, builder: (context, state) => HalamanMasuk(ke: keDariAlamat(state.uri))),
  GoRoute(path: Rute.verifikasiEmail, builder: (context, state) => HalamanVerifikasiEmail(ke: keDariAlamat(state.uri))),
  GoRoute(path: Rute.lengkapiProfil, builder: (context, state) => HalamanLengkapiProfil(ke: keDariAlamat(state.uri))),
  // onExit: Back peramban dan go() dari menu tidak lewat PopScope halaman Profil.
  GoRoute(path: Rute.profil, onExit: tanyaBuangSuntingan, builder: (context, state) => HalamanProfil(ke: keDariAlamat(state.uri))),
  GoRoute(path: Rute.dataSaya, builder: (context, state) => HalamanDataSaya(bagian: state.uri.queryParameters['bagian'])),
  // onExit di halaman-halaman berikut (dan di Beranda, Jadwal, Perpustakaan, Peringkat, Konsultasi): formulir kabar yang sedang
  // diisi, dari popup di halaman mana pun (`rutePopupKabar`) atau dari tombolnya. Beranda juga untuk dialog fasilitator.
  GoRoute(path: Rute.kabar, onExit: tanyaBuangSuntingan, builder: (context, state) => const HalamanKabar()),
  GoRoute(path: Rute.sertifikat, onExit: tanyaBuangSuntingan, builder: (context, state) => const HalamanSertifikat()),
  GoRoute(
    path: Rute.verifikasi,
    builder: (context, state) => const HalamanVerifikasi(),
    routes: [GoRoute(path: ':kode', builder: (context, state) => HalamanVerifikasi(kode: state.pathParameters['kode']))],
  ),
  GoRoute(
    path: Rute.daftar,
    onExit: tanyaBuangSuntingan,
    builder: (context, state) => HalamanDaftar(ke: keDariAlamat(state.uri)),
    routes: [
      GoRoute(path: ':peran', onExit: tanyaBuangSuntingan, builder: (context, state) => HalamanDaftarPeran(peran: state.pathParameters['peran']!)),
    ],
  ),
  GoRoute(
    path: '/program/:id',
    onExit: tanyaBuangSuntingan,
    builder: (context, state) => HalamanProgram(programId: idProgramDariAlamat(state.pathParameters['id']!)),
    routes: [
      GoRoute(
        path: 'daftar/:peran',
        onExit: tanyaBuangSuntingan,
        builder: (context, state) => HalamanFormDaftar(
          programId: idProgramDariAlamat(state.pathParameters['id']!),
          peran: state.pathParameters['peran']!,
          ke: state.uri.queryParameters['ke'],
        ),
      ),
      // Kabar pop-up boleh tampil di kedua halaman ini, jadi Back pertama menutup pop-upnya.
      GoRoute(
        path: 'peringkat',
        onExit: tanyaBuangSuntingan,
        builder: (context, state) =>
            HalamanArsipProgram(programId: idProgramDariAlamat(state.pathParameters['id']!), isi: IsiArsip.peringkat),
      ),
      GoRoute(
        path: 'perpustakaan',
        onExit: tanyaBuangSuntingan,
        builder: (context, state) =>
            HalamanArsipProgram(programId: idProgramDariAlamat(state.pathParameters['id']!), isi: IsiArsip.perpustakaan),
      ),
    ],
  ),
  GoRoute(
    path: '/absen',
    builder: (context, state) => HalamanAbsen(
      key: ValueKey(state.uri.toString()),
      programId: state.uri.queryParameters['p'],
      pertemuanId: state.uri.queryParameters['s'],
      token: state.uri.queryParameters['k'],
    ),
  ),
  GoRoute(
    path: '/pertemuan/:programId/:id',
    // Abstrak yang sedang ditulis.
    onExit: tanyaBuangSuntingan,
    builder: (context, state) => HalamanPertemuan(programId: state.pathParameters['programId']!, pertemuanId: state.pathParameters['id']!),
    routes: [
      GoRoute(
        path: 'qr',
        // Bonus dan catatan peninjau yang belum disimpan: Back peramban dan go() dari menu tidak lewat PopScope layar QR. Di Mode
        // layar bersama, Back pertama hanya menutup mode itu.
        onExit: tutupLapisanAtauTanya,
        // Kunci: berpindah dari QR satu pertemuan ke pertemuan lain harus membuat layar baru, bukan memakai sumber QR yang lama.
        builder: (context, state) => HalamanQrAbsen(
          key: ValueKey(state.uri.path),
          programId: state.pathParameters['programId']!,
          pertemuanId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: 'materi',
        // Isian materi yang belum disimpan.
        onExit: tanyaBuangSuntingan,
        builder: (context, state) => HalamanMateriPertemuan(
          key: ValueKey(state.uri.path),
          programId: state.pathParameters['programId']!,
          pertemuanId: state.pathParameters['id']!,
        ),
      ),
    ],
  ),
  GoRoute(
    path: '${Rute.soalSaya}/:soalId',
    // Back peramban dan go() tidak lewat PopScope; hanya onExit yang bisa menahan saat ada perubahan belum disimpan.
    onExit: tanyaBuangSuntingan,
    // Kunci per alamat: dari satu soal ke soal baru dengan bacaan yang sama, formulirnya diisi dari awal.
    builder: (context, state) => HalamanEditorSoalSaya(
      key: ValueKey(state.uri.toString()),
      soalId: state.pathParameters['soalId']!,
      dari: state.uri.queryParameters['dari'],
    ),
  ),
  ShellRoute(
    builder: (context, state, child) => AnggotaShell(lokasi: state.matchedLocation, child: child),
    routes: [
      GoRoute(path: Rute.beranda, onExit: tanyaBuangSuntingan, builder: (context, state) => const HalamanBeranda()),
      GoRoute(path: Rute.jadwal, onExit: tanyaBuangSuntingan, builder: (context, state) => const HalamanJadwalProgram()),
      GoRoute(path: Rute.perpustakaan, onExit: tanyaBuangSuntingan, builder: (context, state) => const HalamanPerpustakaan()),
      GoRoute(
        path: Rute.peringkat,
        onExit: tanyaBuangSuntingan,
        builder: (context, state) => const HalamanPeringkat(),
        routes: [GoRoute(path: 'riwayat', onExit: tanyaBuangSuntingan, builder: (context, state) => const HalamanRiwayatPoin())],
      ),
      GoRoute(path: Rute.soalSaya, builder: (context, state) => const HalamanSoalSaya()),
      GoRoute(path: Rute.konsultasi, onExit: tanyaBuangSuntingan, builder: (context, state) => const HalamanKonsultasi()),
      // Daftar tryout di dalam cangkang supaya menu Tryout tidak membuang bilah bawah atau rel. Detail, pengerjaan, dan
      // pembahasan tetap layar penuh di bawah.
      GoRoute(path: Rute.ujian, builder: (context, state) => const HalamanDaftarTryout()),
    ],
  ),
  GoRoute(
    path: '${Rute.ujian}/:id',
    builder: (context, state) => HalamanDetailUjian(ujianId: state.pathParameters['id']!),
    routes: [
      GoRoute(
        path: 'kerjakan/:subtes',
        onExit: tanyaTinggalkanPengerjaan,
        builder: (context, state) => HalamanPengerjaan(ujianId: state.pathParameters['id']!, subtesId: state.pathParameters['subtes']!),
      ),
      GoRoute(path: 'pembahasan', builder: (context, state) => HalamanPembahasan(ujianId: state.pathParameters['id']!)),
    ],
  ),
  // Layar QR seminar: layar penuh tanpa kerangka admin (proyektor), jadi di luar ShellRoute admin dan sebelum rute
  // `/admin/program/:id` di dalamnya. Pengalihan `/admin` sudah mewajibkan admin; layarnya juga memeriksa sendiri.
  // onExit: di Mode layar bersama, Back pertama hanya menutup mode itu.
  GoRoute(path: '${Rute.adminProgram}/:id/qr', onExit: tutupLapisanAtauTanya, builder: (context, state) => HalamanQrSeminar(programId: state.pathParameters['id']!)),
  ShellRoute(
    builder: (context, state, child) => AdminShell(lokasi: state.matchedLocation, child: child),
    routes: [
      GoRoute(path: '/admin', redirect: (context, state) => state.matchedLocation == '/admin' ? Rute.adminProgram : null),
      GoRoute(
        path: Rute.adminUjian,
        builder: (context, state) => const HalamanDaftarUjian(),
        routes: [
          GoRoute(
            path: ':id',
            // Pengaturan tryout yang belum disimpan (lingkup rute ini); editor soal di rute anak punya penjaga sendiri.
            onExit: tanyaBuangSuntingan,
            builder: (context, state) => HalamanEditorUjian(
              ujianId: state.pathParameters['id']!,
              tab: state.uri.queryParameters['tab'],
              subtes: state.uri.queryParameters['subtes'],
            ),
            routes: [
              GoRoute(
                path: 'soal/:soal',
                // Editor soal melapor dengan lingkup rutenya sendiri; onExit rute induk tidak ikut bertanya.
                onExit: tanyaBuangSuntingan,
                builder: (context, state) => HalamanEditorSoal(
                  key: ValueKey(state.uri.toString()),
                  ujianId: state.pathParameters['id']!,
                  soalId: state.pathParameters['soal']!,
                  subtesId: state.uri.queryParameters['subtes'],
                  bacaanId: state.uri.queryParameters['bacaan'],
                  tipe: state.uri.queryParameters['tipe'],
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Rute.adminProgram,
        builder: (context, state) => const HalamanDaftarProgram(),
        routes: [
          GoRoute(
            path: ':id',
            // Di ponsel, detail pendaftar memenuhi layar: Back pertama menutupnya.
            onExit: tutupLapisanAtauTanya,
            builder: (context, state) => HalamanEditorProgram(
              programId: state.pathParameters['id']!,
              tab: state.uri.queryParameters['tab'],
              bagian: state.uri.queryParameters['bagian'],
            ),
          ),
        ],
      ),
      GoRoute(
        path: Rute.adminBankSoal,
        builder: (context, state) => HalamanBankSoalAdmin(mapel: state.uri.queryParameters['mapel']),
        routes: [
          GoRoute(
            path: ':soalId',
            // Termasuk soal baru buatan admin: perubahan belum disimpan tidak hilang tanpa konfirmasi.
            onExit: tanyaBuangSuntingan,
            // Tanpa key per soal: halaman yang sama dipakai saat berpindah nomor, jadi panel nomornya tidak ikut dibangun ulang.
            builder: (context, state) => HalamanTinjauSoal(
              soalId: state.pathParameters['soalId']!,
              mapel: state.uri.queryParameters['mapel'],
              filter: FilterBank.dariQuery(state.uri.queryParameters),
            ),
          ),
        ],
      ),
      // Di ponsel, detail akun memenuhi layar: Back pertama menutupnya.
      GoRoute(path: Rute.adminPengguna, onExit: tutupLapisanAtauTanya, builder: (context, state) => const HalamanDaftarPengguna()),
      // Isian alumni yang belum disimpan.
      GoRoute(path: Rute.adminAlumni, onExit: tanyaBuangSuntingan, builder: (context, state) => const HalamanAlumniAdmin()),
      // Editor kabar umum terbuka di halaman ini (tanpa rute anak); ia melapor ke PenandaSuntingan tanpa lingkup.
      GoRoute(path: Rute.adminKabar, onExit: tanyaBuangSuntingan, builder: (context, state) => const HalamanKabarAdmin()),
    ],
  ),
];

class _HalamanTidakDitemukan extends StatelessWidget {
  const _HalamanTidakDitemukan();

  // Kartu kosong di tengah layar; bisa digulir bila tidak muat (layar pendek atau huruf besar).
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(Jarak.tepi(context)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Kosong(
              ikon: Icons.search_off,
              judul: 'Halaman tidak ditemukan',
              pesan: 'Alamat yang kamu buka tidak ada atau sudah dipindahkan.',
              aksi: FilledButton(onPressed: () => context.go(Rute.akar), child: const Text('Ke beranda')),
            ),
          ),
        ),
      ),
    ),
  );
}
