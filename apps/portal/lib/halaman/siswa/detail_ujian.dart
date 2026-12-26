import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/bimbel/model_program.dart' show PeranProgram;
import '../../data/bimbel/providers_bimbel.dart' show konteksSayaProvider;
import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../util/bimbel/jam_server.dart';
import '../../util/waktu.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/kartu_bagian.dart';
import '../../widget/konten.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';
import 'izin_mulai.dart';

class HalamanDetailUjian extends ConsumerWidget {
  const HalamanDetailUjian({super.key, required this.ujianId});

  final String ujianId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ujian = ref.watch(ujianProvider(ujianId));
    final sesi = ref.watch(sesiProvider(ujianId));
    final pengguna = ref.watch(penggunaProvider).value;
    final sekarang = ref.watch(detakProvider).value ?? DateTime.now();
    final konteks = ref.watch(konteksSayaProvider);
    // Selama konteks belum terbaca tidak ada yang dikunci: server tetap memeriksanya saat Mulai ditekan.
    String? bukanPeserta(Ujian u) {
      final k = konteks.value;
      if (u.programId == null || !konteks.hasValue || (pengguna?.admin ?? false)) return null;
      if (k == null || !k.diterima) return 'Tryout ini hanya bisa dikerjakan peserta bimbel yang sudah diterima.';
      if (k.programId != u.programId) return 'Tryout ini khusus peserta program lain, jadi tidak bisa dikerjakan dengan akunmu.';
      return k.peran == PeranProgram.peserta ? null : 'Tryout ini dikerjakan peserta. Di sini kamu hanya bisa melihat jadwal dan subtesnya.';
    }

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/ujian')),
        title: const Text('Tryout'),
        actions: const [MenuAkun()],
      ),
      body: ujian.when(
        loading: () => const Memuat(pesan: 'Memuat tryout'),
        // Tryout draf atau alamat yang salah ketik ditolak rules; bagi peserta keduanya berarti "tidak ada".
        error: (e, _) => GalatBimbel.dari(e).kode == 'permission-denied'
            ? const PesanGalat('Tryout tidak ditemukan atau belum dibuka.')
            : PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(ujianProvider(ujianId))),
        data: (u) => u == null
            ? const PesanGalat('Tryout tidak ditemukan atau belum dibuka.')
            : !sesi.hasValue
            // Tanpa sesi, subtes yang sudah selesai tampil dengan tombol Mulai.
            ? sesi.hasError
                  ? PesanGalat(GalatBimbel.dari(sesi.error!).pesan, ulangi: () => ref.invalidate(sesiSayaProvider))
                  : const Memuat(pesan: 'Memuat tryout')
            : _Isi(ujian: u, sesi: sesi.value, sekarang: sekarang, admin: pengguna?.admin ?? false, bukanPeserta: bukanPeserta(u)),
      ),
    );
  }
}

enum _StatusSubtes { selesai, aktif, berikutnya, terkunci, tersedia, tidakDikerjakan }

class _Isi extends ConsumerWidget {
  const _Isi({required this.ujian, required this.sesi, required this.sekarang, required this.admin, required this.bukanPeserta});

  final Ujian ujian;
  final Sesi? sesi;
  final DateTime sekarang;
  final bool admin;

  /// Sebab akun ini tidak bisa mengerjakan tryout program yang tidak ia ikuti sebagai peserta (mis. tentor): server menolak Mulai.
  final String? bukanPeserta;

  bool get _bisaMulai => admin || (bukanPeserta == null && ujian.sedangBuka(sekarang));

  _StatusSubtes _status(int i) {
    final s = ujian.subtes[i];
    final selesai = sesi?.subtesSelesai ?? const [];
    if (selesai.contains(s.id)) return _StatusSubtes.selesai;
    if (sesi?.subtesAktif == s.id) return _StatusSubtes.aktif;
    if (!admin && ujian.sudahTutup(sekarang)) return _StatusSubtes.tidakDikerjakan;
    if (ujian.pengaturan.urutanBebas) return _StatusSubtes.tersedia;
    final pertamaBelum = ujian.subtes.indexWhere((t) => !selesai.contains(t.id));
    return i == pertamaBelum ? _StatusSubtes.berikutnya : _StatusSubtes.terkunci;
  }

  /// Keterangan skor untuk peserta yang belum (atau tidak) mendapat skor rata-rata, atau null.
  ({IconData ikon, String teks})? _keteranganSkor() {
    final s = sesi;
    if (s == null) return null;
    final tutup = ujian.sudahTutup(sekarang);
    if (ujian.skorTampil(sekarang)) {
      if (admin || s.skorRata != null) return null;
      return (
        ikon: Icons.info_outline,
        teks: ujian.skorMetode == MetodeSkor.irt
            ? 'Skor rata-rata tidak tersedia. Ini terjadi bila ada subtes yang pesertanya terlalu sedikit, atau bila ada subtes yang '
                  'kamu kerjakan sesudah skor dihitung dan panitia belum menghitungnya lagi.'
            : 'Skor rata-rata tidak tersedia. Ada subtes yang kamu kerjakan sesudah skor dihitung, dan panitia belum menghitungnya lagi.',
      );
    }
    if (ujian.pengaturan.metodeSkor == MetodeSkor.bobot) {
      if (ujian.pengaturan.hasilSegera) return null;
      if (tutup) return (ikon: Icons.hourglass_top, teks: 'Hasil tryout sedang diproses panitia.');
      return admin || s.subtesSelesai.isEmpty ? null : (ikon: Icons.hourglass_top, teks: 'Hasil tryout diproses setelah tryout ditutup.');
    }
    // Percobaan admin tidak pernah dinilai.
    if (admin) return null;
    if (tutup) return (ikon: Icons.hourglass_top, teks: 'Skor sedang diproses panitia.');
    return s.subtesSelesai.isEmpty ? null : (ikon: Icons.hourglass_top, teks: 'Skor diproses setelah tryout ditutup.');
  }

  /// Keterangan kecil di kartu subtes [s], atau null. [batas] waktu subtes yang sedang berjalan, [dulu] yang harus diselesaikan
  /// sebelum subtes lain bisa dimulai.
  ({String teks, bool peringatan})? _catatan(Subtes s, _StatusSubtes status, DateTime? batas, Subtes? dulu) {
    switch (status) {
      case _StatusSubtes.berikutnya || _StatusSubtes.tersedia when dulu != null && _bisaMulai:
        return (teks: 'Selesaikan ${dulu.nama} dulu.', peringatan: false);
      case _StatusSubtes.aktif when batas != null:
        return _habis(batas)
            ? (teks: 'Waktu habis. Tekan Kumpulkan untuk mengumpulkan jawaban yang tersimpan.', peringatan: true)
            : (teks: 'Berakhir pukul ${formatJam(batas)}.', peringatan: false);
      case _StatusSubtes.tidakDikerjakan when ujian.skorTampil(sekarang) && sesi?.skorRata != null:
        return (teks: 'Dihitung 200 dalam skor rata-rata.', peringatan: false);
      case _StatusSubtes.selesai:
        final n = sesi!.pelanggaranSubtes[s.id] ?? 0;
        final maks = ujian.pengaturan.batasPelanggaran;
        if (n == 0) return null;
        // Tidak menyebut "dikumpulkan otomatis": subtes yang dibuka ulang panitia juga bisa melewati batas lalu dikumpulkan sendiri.
        return maks > 0 && n >= maks
            ? (teks: '$n pelanggaran tercatat di subtes ini (batas $maks). Bila menurutmu ini keliru, hubungi panitia.', peringatan: true)
            : (teks: '$n pelanggaran tercatat di subtes ini.', peringatan: false);
      default:
        return null;
    }
  }

  bool _habis(DateTime? batas) => batas != null && !sekarang.isBefore(batas);

  /// Isi dialog Mulai. Server memotong waktu peserta di waktu tutup tryout, [sisa] lagi; percobaan admin tidak dipotong.
  String _isiMulai(Subtes s, Duration sisa) {
    final durasi = formatDurasi(s.durasiDetik);
    final p = ujian.pengaturan;
    return [
      if (admin || sisa.inSeconds >= s.durasiDetik)
        'Waktu $durasi langsung berjalan setelah kamu menekan Mulai dan tidak bisa dijeda. Pastikan koneksi internet stabil.'
      else
        'Tryout ditutup ${formatTanggalJam(ujian.tutup)}, jadi waktumu '
            '${sisa.inMinutes < 1 ? 'kurang dari 1 menit' : 'hanya ${formatDurasi(sisa.inMinutes * 60)}'}, bukan $durasi. '
            'Waktu langsung berjalan setelah kamu menekan Mulai dan tidak bisa dijeda. '
            'Bila kamu perlu waktu penuh, hubungi panitia sebelum mulai.',
      if (p.pengawasan) ...[
        p.batasPelanggaran > 0
            ? 'Jangan pindah aplikasi atau tab: setelah ${p.batasPelanggaran} kali tercatat, subtes dikumpulkan otomatis.'
            : 'Jangan pindah aplikasi atau tab, karena akan dicatat.',
        'Layar yang mati sendiri ikut tercatat.',
      ],
    ].join(' ');
  }

  Future<void> _mulai(BuildContext context, WidgetRef ref, Subtes s, {required bool lanjut}) async {
    final alamat = Rute.ujianKerjakan(ujian.id, s.id);
    if (!lanjut) {
      // Bukan [sekarang], yang bisa tertinggal setengah menit.
      final sisa = ujian.tutup.difference(ref.read(jamServerProvider).sekarang());
      final ya = await konfirmasi(context, judul: 'Mulai ${s.nama}?', isi: _isiMulai(s, sisa), ya: 'Mulai');
      if (!ya || !context.mounted) return;
      ref.read(izinMulaiProvider).beri(alamat);
    }
    // `extra: true` di sebuah entri riwayat berarti entri di belakangnya halaman tryout ini juga. Entri seperti itu diganti, bukan
    // ditambahi: tanpa ini setiap subtes meninggalkan satu halaman tryout yang harus dilewati tombol Kembali browser.
    void buka() => context.push(alamat, extra: true);
    GoRouterState.of(context).extra == true ? Router.neglect(context, buka) : buka();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final tutup = ujian.sudahTutup(sekarang);
    final tampilHasil = ujian.pengaturan.hasilSegera || tutup;
    final selesaiSemua = ujian.selesaiOleh(sesi);
    final tampilSkor = ujian.skorTampil(sekarang);
    final keteranganSkor = _keteranganSkor();
    final status = [for (var i = 0; i < ujian.subtes.length; i++) _status(i)];
    // Hanya subtes yang sedang berjalan dan bisa ia lanjutkan: satu dokumen, dan tidak ada yang dibaca di luar itu.
    final aktif = status.indexOf(_StatusSubtes.aktif);
    final kerja = bukanPeserta == null && aktif >= 0 ? ref.watch(keadaanPengerjaanProvider((ujianId: ujian.id, subtesId: sesi!.subtesAktif!))) : null;
    final batas = kerja?.value?.batas;
    // Server menolak subtes lain selama waktunya masih ada. Batas yang belum terbaca dianggap masih ada: Lanjutkan tetap bisa ditekan,
    // dan membukanya mengumpulkan subtes yang ternyata sudah habis.
    final usai = _habis(batas) || (kerja?.hasValue ?? false) && (kerja!.value?.selesai ?? true);
    final dulu = kerja == null || usai ? null : ujian.subtes[aktif];

    return ListView(
      children: [
        Lebar(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (admin) ...[
                Spanduk(
                  nada: Nada.sorot,
                  pesan: 'Mode uji admin: kamu bisa mencoba tryout ini kapan saja. Percobaan admin tidak ikut dinilai.',
                  aksi: (sesi?.uji ?? false) && sesi!.subtesDimulai.isNotEmpty ? _UlangiPercobaan(sesi!) : null,
                ),
                const SizedBox(height: Jarak.s4),
              ],
              Semantics(header: true, child: Text(ujian.judul, style: tema.textTheme.headlineSmall)),
              const SizedBox(height: Jarak.s2),
              Wrap(
                spacing: Jarak.s4,
                runSpacing: 6,
                children: [
                  _Info(Icons.event, formatRentang(ujian.buka, ujian.tutup)),
                  _Info(Icons.quiz_outlined, '${ujian.subtes.length} subtes · ${ujian.totalSoal} soal'),
                  _Info(Icons.timer_outlined, formatDurasi(ujian.totalDetik)),
                ],
              ),
              if (ujian.deskripsi.trim().isNotEmpty) ...[const SizedBox(height: Jarak.s4), Konten(ujian.deskripsi)],
              const SizedBox(height: Jarak.s4),
              // Yang sudah selesai mengerjakannya, mis. di angkatan lalu, tidak perlu dilarang.
              if (bukanPeserta != null && (sesi == null || (ujian.sedangBuka(sekarang) && !selesaiSemua))) _Pemberitahuan(Icons.info_outline, bukanPeserta!),
              if (!admin && ujian.belumDibuka(sekarang)) _Pemberitahuan(Icons.schedule, 'Tryout dibuka ${formatTanggalJam(ujian.buka)}.'),
              if (!admin && tutup)
                _Pemberitahuan(
                  Icons.lock_clock,
                  bukanPeserta == null && status.contains(_StatusSubtes.aktif) && !_habis(batas)
                      ? 'Tryout sudah ditutup. Subtes yang sedang berjalan masih bisa dilanjutkan.'
                      : 'Tryout sudah ditutup.',
                ),
              if (selesaiSemua) _Pemberitahuan(Icons.verified, 'Kamu sudah menyelesaikan semua subtes. Terima kasih!', nada: Nada.sukses),
              if (keteranganSkor != null) _Pemberitahuan(keteranganSkor.ikon, keteranganSkor.teks),
              if (sesi != null && tutup && !admin && !ujian.pengaturan.tampilkanPembahasan)
                const _Pemberitahuan(Icons.menu_book_outlined, 'Kunci dan pembahasan belum dirilis panitia.'),
              if (sesi != null && tutup && ujian.pengaturan.tampilkanPembahasan) ...[
                const SizedBox(height: Jarak.s3),
                FilledButton.icon(
                  onPressed: () => context.push(Rute.ujianPembahasan(ujian.id)),
                  icon: const Icon(Icons.menu_book),
                  label: const Text('Lihat pembahasan'),
                ),
              ],
              if (sesi != null && tampilSkor && sesi!.skorRata != null) ...[
                const SizedBox(height: Jarak.s3),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.emoji_events_outlined, color: Warna.tinta700),
                    title: Text('Skor rata-rata: ${formatSkor(sesi!.skorRata!, desimal: 2)}'),
                    subtitle: Text(
                      [
                        ujian.skorMetode == MetodeSkor.irt
                            ? 'Estimasi skala UTBK, bukan skor resmi SNPMB.'
                            : 'Skor berbobot tingkat kesulitan, skala 200-1000.',
                        if (status.contains(_StatusSubtes.tidakDikerjakan)) 'Subtes yang tidak dikerjakan dihitung 200.',
                      ].join(' '),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: Jarak.s4),
              Semantics(header: true, child: Text('Subtes', style: tema.textTheme.titleMedium)),
              const SizedBox(height: Jarak.s3),
              for (final (i, s) in ujian.subtes.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: Jarak.s2),
                  child: _KartuSubtes(
                    nomor: i + 1,
                    subtes: s,
                    jumlahSoal: ujian.jumlahSoal[s.id] ?? 0,
                    status: status[i],
                    hasil: tampilHasil ? sesi?.hasil[s.id] : null,
                    tampilSkor: tampilSkor,
                    catatan: _catatan(s, status[i], batas, dulu),
                    habis: _habis(batas),
                    hanyaMelihat: bukanPeserta != null,
                    pernahIkut: sesi != null,
                    bisaMulai: _bisaMulai && dulu == null,
                    onMulai: (lanjut) => _mulai(context, ref, s, lanjut: lanjut),
                  ),
                ),
              const SizedBox(height: Jarak.s4),
              _Petunjuk(pengaturan: ujian.pengaturan, tutup: tutup ? null : ujian.tutup),
            ],
          ),
        ),
      ],
    );
  }
}

/// Hapus percobaan admin di tryout ini, supaya tryoutnya bisa dicoba lagi sesudah soalnya diperbaiki.
class _UlangiPercobaan extends ConsumerStatefulWidget {
  const _UlangiPercobaan(this.sesi);

  final Sesi sesi;

  @override
  ConsumerState<_UlangiPercobaan> createState() => _UlangiPercobaanState();
}

class _UlangiPercobaanState extends ConsumerState<_UlangiPercobaan> {
  bool _sibuk = false;

  Future<void> _ulangi() async {
    final ya = await konfirmasi(
      context,
      judul: 'Ulangi percobaan?',
      isi: 'Jawaban percobaanmu di tryout ini dihapus. Data peserta tidak berubah.',
      ya: 'Ulangi',
    );
    if (!ya || !mounted) return;
    final sesi = widget.sesi;
    final fungsi = ref.read(fungsiProvider);
    setState(() => _sibuk = true);
    try {
      // Satu per satu, karena semuanya mengubah dokumen sesi yang sama. Bila gagal di tengah, menekan lagi melanjutkan sisanya.
      for (final id in sesi.subtesDimulai) {
        await fungsi.aturPengerjaan(ujianId: sesi.ujianId, uid: sesi.uid, subtesId: id, aksi: AksiPengerjaan.ulangAwal);
      }
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _sibuk ? null : _ulangi,
    icon: const Icon(Icons.restart_alt),
    label: Text(_sibuk ? 'Menghapus percobaan...' : 'Ulangi percobaan'),
  );
}

class _Info extends StatelessWidget {
  const _Info(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(ikon, size: 18, color: Warna.tinta600),
      const SizedBox(width: 6),
      Flexible(child: Text(teks)),
    ],
  );
}

class _Pemberitahuan extends StatelessWidget {
  const _Pemberitahuan(this.ikon, this.teks, {this.nada = Nada.info});

  final IconData ikon;
  final String teks;
  final Nada nada;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s2),
    child: Spanduk(nada: nada, ikon: ikon, pesan: teks),
  );
}

class _KartuSubtes extends StatelessWidget {
  const _KartuSubtes({
    required this.nomor,
    required this.subtes,
    required this.jumlahSoal,
    required this.status,
    required this.hasil,
    required this.tampilSkor,
    required this.catatan,
    required this.habis,
    required this.hanyaMelihat,
    required this.pernahIkut,
    required this.bisaMulai,
    required this.onMulai,
  });

  final int nomor;
  final Subtes subtes;
  final int jumlahSoal;
  final _StatusSubtes status;
  final HasilSubtes? hasil;

  /// Skor subtes boleh ditampilkan; jumlah benar mengikuti [hasil].
  final bool tampilSkor;
  final ({String teks, bool peringatan})? catatan;

  /// Waktu subtes yang sedang berjalan sudah habis: membukanya lagi mengumpulkannya.
  final bool habis;

  /// Akun ini tidak bisa mengerjakan tryoutnya: hanya subtes yang pernah ia kerjakan yang diberi keterangan.
  final bool hanyaMelihat;
  final bool pernahIkut;

  /// Subtes baru boleh dimulai. Yang sudah berjalan boleh dilanjutkan sampai batasnya sendiri, juga sesudah tryout ditutup.
  final bool bisaMulai;
  final void Function(bool lanjut) onMulai;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final skor = tampilSkor ? hasil?.skor : null;
    final Widget? aksi = switch (status) {
      _StatusSubtes.selesai =>
        hasil == null
            ? const Label('Selesai', nada: Nada.sukses)
            : Label(
                skor != null ? 'Skor ${formatSkor(skor)}' : '${hasil!.benar}/${hasil!.jumlah} benar',
                nada: Nada.info,
              ),
      _StatusSubtes.tidakDikerjakan => hanyaMelihat && !pernahIkut ? null : const Label('Tidak dikerjakan', warna: Warna.teksRedup),
      _ when hanyaMelihat => null,
      _StatusSubtes.aktif => FilledButton(onPressed: () => onMulai(true), child: Text(habis ? 'Kumpulkan' : 'Lanjutkan')),
      _StatusSubtes.berikutnya ||
      _StatusSubtes.tersedia => FilledButton(onPressed: bisaMulai && jumlahSoal > 0 ? () => onMulai(false) : null, child: const Text('Mulai')),
      _StatusSubtes.terkunci => const Tooltip(
        message: 'Selesaikan subtes sebelumnya dulu',
        child: Icon(Icons.lock_outline, color: Warna.teksRedup),
      ),
    };
    // Di ponsel sempit atau dengan teks besar, label atau tombol di kanan menyisakan kolom nama yang lebih sempit daripada satu
    // kata, jadi pindah ke bawahnya. Gembok kecil: baru pindah di ruang yang jauh lebih sempit.
    final lebarPerlu = (status == _StatusSubtes.terkunci ? 170 : 330) * MediaQuery.textScalerOf(context).scale(1);
    final diBawah = MediaQuery.sizeOf(context).width < lebarPerlu;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: status == _StatusSubtes.selesai ? Warna.benar : Warna.tinta100,
              child: status == _StatusSubtes.selesai
                  ? const Icon(Icons.check, color: Colors.white, size: 18)
                  : Text(
                      '$nomor',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.tinta800),
                    ),
            ),
            const SizedBox(width: Jarak.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(subtes.label, style: tema.textTheme.titleSmall),
                  Text('$jumlahSoal soal · ${formatDurasi(subtes.durasiDetik)}', style: tema.textTheme.bodySmall),
                  // Tanpa rincian kosong dan tanpa skor, labelnya sudah memuat jumlah benar.
                  if (status == _StatusSubtes.selesai && hasil != null && (hasil!.kosong != null || skor != null))
                    Text(hasil!.rincian, style: tema.textTheme.bodySmall),
                  if (catatan case (:final teks, :final peringatan))
                    Text(teks, style: tema.textTheme.bodySmall?.copyWith(color: peringatan ? Warna.raguTeks : null)),
                  if (aksi != null && diBawah) Padding(padding: const EdgeInsets.only(top: Jarak.s2), child: aksi),
                ],
              ),
            ),
            if (aksi != null && !diBawah) ...[const SizedBox(width: Jarak.s3), aksi],
          ],
        ),
      ),
    );
  }
}

class _Petunjuk extends StatelessWidget {
  const _Petunjuk({required this.pengaturan, required this.tutup});

  final PengaturanUjian pengaturan;

  /// Null sesudah tryout ditutup: subtes yang masih berjalan punya batasnya sendiri.
  final DateTime? tutup;

  @override
  Widget build(BuildContext context) {
    final batas = pengaturan.batasPelanggaran;
    final butir = [
      pengaturan.urutanBebas
          ? 'Subtes boleh dikerjakan dalam urutan apa saja. Waktu tiap subtes mulai berjalan saat kamu menekan Mulai dan tidak bisa dijeda.'
          : 'Subtes dikerjakan berurutan seperti UTBK. Waktu tiap subtes mulai berjalan saat kamu menekan Mulai dan tidak bisa dijeda.',
      if (pengaturan.pengawasan) ...[
        'Tetap di halaman soal sampai subtes selesai. Pindah aplikasi, pindah tab, atau menyalin teks dicatat sebagai pelanggaran.'
            '${batas > 0 ? ' Subtes dikumpulkan otomatis setelah $batas pelanggaran.' : ''}',
        // Halaman pengerjaan menjaga layarnya tetap menyala, tetapi browser bisa menolaknya, misalnya saat baterai lemah.
        'Atur ponselmu supaya layarnya tidak mati sendiri: layar yang mati ikut tercatat.',
        if (pengaturan.layarPenuh) 'Bila perangkatmu mendukung, soal dikerjakan dalam layar penuh. Keluar dari layar penuh juga dicatat.',
      ],
      'Jawaban tersimpan otomatis setiap kali kamu memilih atau mengetik jawaban.',
      'Jika koneksi terputus, tetap di halaman soal sampai tersambung lagi supaya jawabanmu terkirim. '
          'Jika halaman telanjur tertutup, buka lagi halaman ini lalu tekan Lanjutkan. Waktu tetap berjalan.',
      [
        'Saat waktu habis, subtes dikumpulkan otomatis.',
        if (tutup case final t?) 'Subtes yang dimulai mendekati waktu tutup berakhir saat tryout ditutup, ${formatTanggalJam(t)}.',
      ].join(' '),
      'Tidak ada pengurangan nilai untuk jawaban salah, jadi usahakan semua soal terisi.',
    ];
    return KartuBagian(
      judul: 'Petunjuk',
      ikon: Icons.tips_and_updates_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final b in butir)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(b)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
