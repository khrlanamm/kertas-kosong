import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_anggota.dart' show Slot;
import '../../../data/bimbel/model_bank.dart' show SoalBank;
import '../../../data/bimbel/model_kabar.dart' show BacaanKabar;
import '../../../data/bimbel/model_sertifikat.dart' show Sertifikat;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../konfigurasi.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/versi_portal.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'aksi_akun.dart';
import 'aksi_pendaftaran.dart';
import 'bagian_data.dart';
import 'data_saya_provider.dart';
import 'ekspor_data.dart';
import 'foto_saya.dart';
import 'kabar_saya.dart';

/// Data saya (`/data-saya`): ringkasan semua data milik akun di portal, unduhan salinannya, dan aksi untuk keluar dari
/// program, menghapus akun, atau meminta rekaman diturunkan (kontrak bagian 8.2, 8.9, 8.11, 12). Daftar lompat di atas
/// membawa ke tiap bagian dengan satu ketukan. Query [bagian] (mis. `hapus-akun` dari tombol hapus akun di Profil) menggulir ke
/// bagian itu sekali, sesudah semua bagian selesai dimuat supaya posisinya tidak bergeser lagi.
class HalamanDataSaya extends ConsumerStatefulWidget {
  const HalamanDataSaya({super.key, this.bagian});

  /// Id bagian tujuan (kunci di `_kunci`); id yang tidak dikenal diabaikan.
  final String? bagian;

  @override
  ConsumerState<HalamanDataSaya> createState() => _HalamanDataSayaState();
}

class _HalamanDataSayaState extends ConsumerState<HalamanDataSaya> {
  bool _mengunduh = false;

  /// Lompatan ke [HalamanDataSaya.bagian] sudah dijadwalkan; hanya sekali per halaman.
  bool _sudahLompat = false;

  /// Penanda tiap bagian untuk daftar lompat di atas halaman.
  final Map<String, GlobalKey> _kunci = {
    for (final id in ['profil', 'keanggotaan', 'poin', 'staf', 'soal', 'lain', 'tryout', 'kabar', 'sertifikat', 'kelola', 'hapus-akun']) id: GlobalKey(debugLabel: 'data-saya-$id'),
  };

  void _lompat(String id) => tunjukkanDiLayar(_kunci[id]?.currentContext, posisi: 0);

  /// Daftar lompat: halaman ini panjang, jadi bagian yang dicari (mis. hapus akun) bisa dicapai dengan satu ketukan.
  Widget _daftarLompat(DataSaya d, BuildContext context) {
    final k = d.anggota;
    final bagian = <(String, String)>[
      ('profil', 'Profil dan foto'),
      ('keanggotaan', 'Keanggotaan'),
      if (k != null && d.pesertaDiterima) ('poin', 'Poin dan hadir'),
      if (d.staf) ('staf', 'Tim pengajar'),
      if (d.tentor || d.soalBank.hasError || (d.soalBank.value?.isNotEmpty ?? false)) ('soal', 'Soal bank'),
      ('lain', 'Program lain'),
      ('tryout', 'Tryout'),
      ('kabar', 'Kabar'),
      ('sertifikat', 'Sertifikat saya'),
      ('kelola', 'Keluar atau hapus akun'),
    ];
    return Column(
      key: const ValueKey('data-saya-lompat'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Lompat ke bagian', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: Jarak.s2),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            for (final (id, label) in bagian)
              OutlinedButton(key: ValueKey('lompat-$id'), onPressed: () => _lompat(id), child: Text(label)),
          ],
        ),
      ],
    );
  }

  Future<void> _unduh(DataSaya d) async {
    setState(() => _mengunduh = true);
    try {
      // Tanggal unduhan memakai jam server, bukan jam perangkat.
      final waktu = ref.read(jamServerProvider).sekarang();
      // Hanya keberadaan foto profil yang ikut (tanpa gambarnya). Gagal memuat tidak menggagalkan unduhan.
      bool? adaFotoAkun;
      try {
        adaFotoAkun = (await ref.read(fungsiBimbelProvider).ambilFotoAkun()).ada;
      } catch (_) {
        adaFotoAkun = null;
      }
      final isi = bangunJsonDataSaya(d, waktu: waktu, versiPortal: versiPortal, adaFotoAkun: adaFotoAkun);
      await ref.read(pengunduhProvider)(namaBerkasDataSaya(waktu), isi, mime: 'application/json');
      if (mounted) tampilkanPesan(context, 'Data kamu sudah diunduh.');
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'Data belum bisa diunduh. Coba lagi lewat browser.', galat: true);
    } finally {
      if (mounted) setState(() => _mengunduh = false);
    }
  }

  Future<void> _bukaKebijakan() async {
    try {
      await launchUrl(Uri.parse('${Konfigurasi.urlWebsite}/privasi'));
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'Halaman kebijakan privasi tidak bisa dibuka.', galat: true);
    }
  }

  /// Satu bagian dengan keadaan memuat, galat, dan data sendiri. Sesudah "Coba lagi", bagian yang gagal menampilkan tanda memuat
  /// dan bagian yang sudah berisi tetap menampilkan isinya.
  Widget _bagian<T>(DataSaya d, AsyncValue<T> nilai, {required String judul, required IconData ikon, String? keterangan, Key? kunci, required Widget Function(T) isi}) {
    return KartuBagian(
      key: kunci,
      judul: judul,
      ikon: ikon,
      keterangan: keterangan,
      child: nilai.when(
        skipLoadingOnRefresh: !nilai.hasError,
        loading: () => const MemuatBagian(),
        error: (e, st) => PesanGalat('Bagian ini belum bisa dimuat. Periksa koneksi lalu coba lagi.', ulangi: () => muatUlangDataSaya(ref, d)),
        data: isi,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dataSayaProvider);
    final k = d.anggota;
    final pid = k?.programId ?? '';
    final tujuan = widget.bagian;
    if (tujuan != null && !_sudahLompat && !d.masihMemuat && _kunci.containsKey(tujuan)) {
      _sudahLompat = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _lompat(tujuan);
      });
    }
    const jarak = SizedBox(height: Jarak.s4);
    final catatan = Theme.of(context).textTheme.bodySmall;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(Rute.beranda)),
        title: const Text('Data saya'),
        actions: const [MenuAkun()],
      ),
      body: SingleChildScrollView(
        child: Lebar(
          maks: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KartuBagian(
                judul: 'Semua datamu di portal',
                ikon: Icons.privacy_tip_outlined,
                penekanan: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Di sini kamu bisa melihat data akunmu yang tersimpan di ${Konfigurasi.namaPortal}, mengunduh salinannya, dan menghapusnya: profil, '
                      'keanggotaan, pendaftaran beserta foto dan berkas yang kamu unggah, poin, riwayat hadir, koreksi poin, hadiah poin, abstrak, '
                      'sertifikat, jawaban formulir kabar, catatan baca kabar, dan hasil tryout. Bagi tentor dan fasilitator ada juga '
                      'nama di daftar tim pengajar. Soal bank yang kamu tulis ikut ditampilkan. Materi yang kamu tulis sebagai tentor belum tampil di sini; lihat di halaman Materi '
                      'tiap pertemuan. Kebijakan privasi versi ${Kontrak.versiKebijakan}.',
                    ),
                    const SizedBox(height: Jarak.s4),
                    Wrap(
                      spacing: Jarak.s3,
                      runSpacing: Jarak.s2,
                      children: [
                        FilledButton.icon(
                          onPressed: d.masihMemuat || _mengunduh ? null : () => _unduh(d),
                          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                          icon: _mengunduh ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_outlined),
                          label: Text(_mengunduh ? 'Menyiapkan...' : 'Unduh data saya'),
                        ),
                        TextButton.icon(
                          onPressed: _bukaKebijakan,
                          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text('Baca kebijakan privasi'),
                        ),
                      ],
                    ),
                    const SizedBox(height: Jarak.s2),
                    Text(
                      'Unduhan berupa berkas JSON dari data yang tampil di halaman ini. Foto dan isi berkas yang kamu unggah tidak ikut '
                      'diunduh; yang ikut hanya keterangannya.',
                      style: catatan,
                    ),
                    if (d.masihMemuat)
                      Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: Text('Tombol unduh aktif setelah semua bagian selesai dimuat.', style: catatan)),
                    if (!d.masihMemuat && d.bagianGagal.isNotEmpty) ...[
                      const SizedBox(height: Jarak.s3),
                      const Spanduk(nada: Nada.peringatan, pesan: 'Ada bagian yang gagal dimuat dan tidak ikut diunduh.'),
                    ],
                  ],
                ),
              ),
              jarak,
              _daftarLompat(d, context),
              jarak,
              _bagian<Object?>(d, d.pengguna, kunci: _kunci['profil'], judul: 'Profil', ikon: Icons.person_outline, keterangan: 'Data akunmu. Ubah lewat halaman Profil.', isi: (p) => IsiProfil(d.pengguna.value)),
              jarak,
              const KartuBagian(judul: 'Foto profil', ikon: Icons.portrait_outlined, child: FotoAkunSaya()),
              jarak,
              _bagian<Object?>(
                d,
                d.keanggotaan,
                kunci: _kunci['keanggotaan'],
                judul: 'Keanggotaan program',
                ikon: Icons.groups_outlined,
                keterangan: 'Program bimbel yang kamu ikuti.',
                isi: (_) => IsiKeanggotaan(anggota: k, program: d.program),
              ),
              if (k != null) ...[
                jarak,
                _bagian<Object?>(
                  d,
                  d.pendaftar,
                  judul: 'Pendaftaran',
                  ikon: Icons.assignment_outlined,
                  keterangan: 'Data yang kamu kirim saat mendaftar. Catatan internal panitia tidak ditampilkan karena hanya bisa dibaca panitia.',
                  isi: (_) => d.pendaftar.value == null
                      ? const PesanKosong('Data pendaftaran tidak ditemukan.')
                      : IsiPendaftaran(pendaftar: d.pendaftar.value!, program: d.program),
                ),
                jarak,
                KartuBagian(judul: 'Foto di pendaftaran', ikon: Icons.photo_camera_outlined, child: _fotoIsi(d, pid)),
                if (d.pesertaDiterima) ...[
                  jarak,
                  _bagian<Object?>(
                    d,
                    d.skor,
                    kunci: _kunci['poin'],
                    judul: 'Poin dan peringkat',
                    ikon: Icons.emoji_events_outlined,
                    keterangan: 'Nama, kelas, dan poinmu tampil di papan peringkat untuk semua akun portal.',
                    isi: (_) => IsiPoin(
                      skor: d.skor.value,
                      posisi: d.posisi,
                      peringkatGagal: d.peringkat.hasError,
                      padaPerbarui: () => muatUlangPeringkat(ref, pid),
                    ),
                  ),
                  jarak,
                  _bagian<List<dynamic>>(d, d.absen, judul: 'Riwayat hadir', ikon: Icons.event_available_outlined, isi: (_) => IsiAbsen(daftar: d.absen.value ?? const [], program: d.program)),
                  jarak,
                  _bagian<List<dynamic>>(d, d.koreksi, judul: 'Koreksi poin', ikon: Icons.rule_outlined, isi: (_) => IsiKoreksi(daftar: d.koreksi.value ?? const [])),
                  jarak,
                  _bagian<List<dynamic>>(d, d.hadiah, judul: 'Hadiah poin', ikon: Icons.redeem_outlined, isi: (_) => IsiHadiah(daftar: d.hadiah.value ?? const [])),
                  jarak,
                  _bagian<List<dynamic>>(d, d.abstrak, judul: 'Abstrak', ikon: Icons.description_outlined, isi: (_) => IsiAbstrak(daftar: d.abstrak.value ?? const [], program: d.program)),
                ],
              ],
              if (d.staf) ...[
                jarak,
                _bagian<List<Slot>>(
                  d,
                  d.slotStaf,
                  kunci: _kunci['staf'],
                  judul: 'Nama di tim pengajar',
                  ikon: Icons.badge_outlined,
                  keterangan: 'Namamu tampil di daftar tim pengajar kelas yang kamu pegang, dan terlihat oleh semua akun portal. Nama lengkap hanya tampil bila kamu mengizinkannya.',
                  isi: (slot) => IsiTimPengajar(slot: slot, uid: d.uid, program: d.program),
                ),
              ],
              // Admin dan bekas admin atau tentor juga bisa punya soal, jadi bagian tampil menurut isinya.
              if (d.tentor || d.soalBank.hasError || (d.soalBank.value?.isNotEmpty ?? false)) ...[
                jarak,
                _bagian<List<SoalBank>>(d, d.soalBank, kunci: _kunci['soal'], judul: 'Soal bank yang kamu tulis', ikon: Icons.library_books_outlined, isi: (soal) => IsiSoalBank(daftar: soal)),
              ],
              jarak,
              _bagian<List<dynamic>>(
                d,
                d.pendaftaranLain,
                kunci: _kunci['lain'],
                judul: 'Pendaftaran di program lain',
                ikon: Icons.event_note_outlined,
                keterangan: 'Termasuk seminar dan pendaftaran yang tidak diterima. Pendaftaran dan datanya bisa dihapus dari sini.',
                isi: (_) {
                  final lain = d.pendaftaranLain.value ?? const [];
                  if (lain.isEmpty) return const PesanKosong('Tidak ada pendaftaran di program lain.');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (d.catatanProgramLain case final catatan?) ...[Spanduk(pesan: catatan), const SizedBox(height: Jarak.s4)],
                      for (var i = 0; i < lain.length; i++) ...[
                        if (i > 0) const Divider(height: Jarak.s8),
                        IsiPendaftaran(pendaftar: lain[i], program: d.programLain[lain[i].programId], tampilJudul: true),
                        // Jalan ke peringkat akhir dan perpustakaan bimbel lama. Program yang tidak terbaca tidak punya halaman.
                        if (d.programLain.containsKey(lain[i].programId))
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              key: ValueKey('buka-program-${lain[i].programId}'),
                              onPressed: () => context.push(Rute.program(lain[i].programId)),
                              child: const Text('Buka halaman program'),
                            ),
                          ),
                        AksiHapusPendaftaran(
                          key: ValueKey('hapus-pendaftaran-${lain[i].programId}'),
                          pendaftar: lain[i],
                          program: d.programLain[lain[i].programId],
                          soal: d.soalBank.value,
                          padaSelesai: () {
                            if (mounted) muatUlangPendaftaran(ref, uid: lain[i].uid, programId: lain[i].programId);
                          },
                        ),
                      ],
                    ],
                  );
                },
              ),
              jarak,
              _bagian<List<dynamic>>(
                d,
                d.tryout,
                kunci: _kunci['tryout'],
                judul: 'Hasil tryout',
                ikon: Icons.quiz_outlined,
                isi: (_) => IsiTryout(daftar: d.tryout.value ?? const [], judul: d.judulUjian),
              ),
              jarak,
              _bagian<List<JawabanKabarSaya>>(
                d,
                d.jawabanKabar,
                kunci: _kunci['kabar'],
                judul: 'Jawaban formulir kabar',
                ikon: Icons.fact_check_outlined,
                keterangan: 'Formulir yang kamu isi dari kabar program. Hanya kamu dan panitia yang bisa membaca jawabanmu.',
                isi: (daftar) => IsiJawabanKabar(daftar: daftar, judulProgram: d.judulProgram),
              ),
              jarak,
              _bagian<BacaanKabar?>(
                d,
                d.bacaanKabar,
                judul: 'Catatan baca kabar',
                ikon: Icons.mark_email_read_outlined,
                keterangan: 'Dipakai untuk menghitung kabar baru di lonceng dan supaya popup yang sudah kamu konfirmasi tidak muncul lagi.',
                isi: (b) => IsiBacaanKabar(bacaan: b),
              ),
              jarak,
              _bagian<List<Sertifikat>>(
                d,
                d.sertifikat,
                kunci: _kunci['sertifikat'],
                judul: 'Sertifikat',
                ikon: Icons.workspace_premium_outlined,
                keterangan: 'Sertifikat atas namamu. Nama, peran, program, dan tanggal terbitnya bisa dibaca siapa pun yang memegang kodenya.',
                isi: (daftar) => IsiSertifikatSaya(daftar: daftar),
              ),
              jarak,
              KartuBagian(
                key: _kunci['kelola'],
                judul: 'Kelola datamu',
                ikon: Icons.manage_accounts_outlined,
                keterangan: 'Tindakan di bawah ini tidak bisa dibatalkan.',
                child: AksiAkun(anggota: k, program: d.program, soal: d.soalBank.value, admin: d.admin, profilMemuat: d.pengguna.isLoading, kunciHapus: _kunci['hapus-akun']),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fotoIsi(DataSaya d, String pid) => d.pendaftar.when(
    skipLoadingOnRefresh: !d.pendaftar.hasError,
    loading: () => const MemuatBagian(),
    error: (e, st) => PesanGalat('Bagian ini belum bisa dimuat. Periksa koneksi lalu coba lagi.', ulangi: () => muatUlangDataSaya(ref, d)),
    data: (p) => FotoSaya(programId: pid, ada: p != null && p.fotoPath.isNotEmpty),
  );
}
