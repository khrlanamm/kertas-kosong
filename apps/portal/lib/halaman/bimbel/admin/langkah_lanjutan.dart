import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show StatusPendaftar;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart' show HasilPratinjauHapus;
import '../../../tema.dart';
import '../../../util/bimbel/kesiapan_ui.dart';
import '../../../util/bimbel/tanggal_lewat.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'jadwal/pindah_langkah.dart';
import 'widget_program.dart';

/// Aturan layak tombol hapus (kontrak bagian 8.4, A-78): program uji; atau selesai/sedang dihapus dengan data peserta sudah
/// dibersihkan; atau draf yang masih kosong (ketiga penghitung nol, mis. salinan yang keliru). Server memeriksa ulang isinya
/// (dokumen pendaftar dan keanggotaan) sebelum menghapus.
bool layakDihapus(ProgramBimbel p) =>
    p.uji ||
    (p.dataDihapus != null && (p.status == StatusProgram.selesai || p.status == StatusProgram.dihapus)) ||
    (p.status == StatusProgram.draf && p.penghitung.kosong);

/// Alasan program belum layak dihapus, atau null bila layak.
String? alasanBelumLayakDihapus(ProgramBimbel p) {
  if (layakDihapus(p)) return null;
  if (p.status == StatusProgram.draf) {
    return 'Draf ini sudah punya pendaftar. Draf hanya bisa dihapus selama masih kosong; hapus dulu pendaftarnya di langkah Pendaftar.';
  }
  if (p.status != StatusProgram.selesai) {
    return 'Program yang bukan uji coba atau draf kosong hanya bisa dihapus setelah selesai dan datanya dibersihkan otomatis oleh sistem.';
  }
  // Seminar tidak punya tanggal berakhir; masa simpannya dihitung dari penutupan yang paling akhir (kontrak 8.9, A-219).
  final sejak = p.bimbel ? 'berakhir' : 'pendaftaran atau absennya ditutup, mana yang lebih akhir';
  return 'Program sudah selesai, tetapi data pesertanya belum dibersihkan otomatis oleh sistem (sekitar ${Kontrak.retensiDataPesertaBulan} bulan setelah $sejak).';
}

/// Langkah "Lanjutan": terbitkan, selesai, salin, data contoh, turunkan rekaman, dan hapus program.
class LangkahLanjutan extends ConsumerStatefulWidget {
  const LangkahLanjutan({super.key, required this.konteks});

  final KonteksLangkah konteks;

  @override
  ConsumerState<LangkahLanjutan> createState() => _LangkahLanjutanState();
}

class _LangkahLanjutanState extends ConsumerState<LangkahLanjutan> {
  static const String _tetapBisaDiatur = 'Kabar, formulir, dan sertifikat tetap bisa diatur.';

  bool _sibuk = false;

  ProgramBimbel get _p => widget.konteks.program;

  /// Peserta masih bisa mengirim abstrak, yang mensyaratkan rekaman pertemuannya.
  bool get _masihBerjalan => _p.aktif(ref.read(jamServerProvider).sekarang());

  /// Jalankan [aksi] dengan semua tombol dinonaktifkan selama proses.
  Future<T?> _jalankan<T>(Future<T?> Function() aksi) async {
    setState(() => _sibuk = true);
    try {
      return await aksi();
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Status

  Future<void> _terbitkan() async {
    final ya = await konfirmasi(
      context,
      judul: 'Terbitkan program?',
      isi: [
        'Program akan tampil di portal dan pendaftaran mengikuti tanggal buka dan tutup yang sudah diatur. Kamu masih bisa mengembalikannya ke draf selama belum ada pendaftar.',
        for (final b in butirTanggalLewat(_p, ref.read(jamServerProvider).sekarang())) b.pesan,
      ].join('\n\n'),
      ya: 'Terbitkan',
    );
    if (!ya || !mounted) return;
    final galat = await _jalankan(() => widget.konteks.simpan({'status': Kontrak.statusProgramTerbit}, diam: true));
    if (!mounted) return;
    if (galat == null) {
      tampilkanPesan(context, 'Program diterbitkan.');
    } else if (galat == GalatBimbel.pesanTakTerjangkau || galat == pesanTungguSimpanan) {
      // Bukan penolakan: jawabannya hilang, jadi programnya mungkin sudah terbit.
      tampilkanPesan(context, galat, galat: true);
    } else {
      await _dialogDitolak(galat);
    }
  }

  /// Dialog penolakan terbit: pesan server dan daftar penghalang yang sama dengan panel kesiapan, lalu membuka langkah yang
  /// dipilih admin. Kesiapan yang tidak bisa diambil hanya menyisakan jenjang, yang diperiksa portal sendiri.
  Future<void> _dialogDitolak(String pesan) async {
    var butir = const <TombolPerbaiki>[];
    if (pesan != pesanKonflikSimpan) {
      final hasil = await ref.read(fungsiBimbelProvider).kesiapan(_p.id).catchError((_) => hasilKesiapanDariPeta(null));
      if (!mounted) return;
      final tampilan = tambahButirJenjang(terjemahkanKesiapan(hasil), [for (final r in _p.peranTanpaJenjang) r.nilai]);
      butir = [for (final b in tampilan.tombol) if (b.blokir) b];
    }
    final pilihan = await showDialog<TombolPerbaiki>(context: context, builder: (_) => DialogTerbitDitolak(pesan: pesan, butir: butir));
    if (pilihan == null || !mounted) return;
    PindahLangkahNotification(pilihan.langkah, bagian: pilihan.bagian).dispatch(context);
  }

  Future<void> _kembaliDraf() async {
    final ya = await konfirmasi(
      context,
      judul: 'Kembalikan ke draf?',
      isi: 'Program tidak lagi tampil di portal dan pendaftaran tidak bisa dilakukan sampai diterbitkan lagi.',
      ya: 'Kembalikan ke draf',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    final galat = await _jalankan(() => widget.konteks.simpan({'status': Kontrak.statusProgramDraf}, diam: true));
    if (!mounted) return;
    tampilkanPesan(context, galat ?? 'Program dikembalikan ke draf.', galat: galat != null);
  }

  /// Isi dialog Tandai selesai: yang tetap bisa diatur sesudahnya, lalu yang tertutup bersama programnya. [menunggu] = pendaftar yang
  /// belum diputuskan.
  String _akibatSelesai(int menunggu) {
    final waktu = _p.waktuAcara.trim();
    return [
      'Program yang selesai tidak bisa dibuka lagi. Pendaftaran ditutup dan isian program menjadi hanya-baca. $_tetapBisaDiatur'
          '${_p.bimbel ? ' Peserta tetap bisa melihat peringkat akhir.' : ''}',
      _p.bimbel
          ? 'Abstrak yang belum ditinjau sesudah ini hanya bisa ditinjau admin, dari layar QR pertemuannya.'
          : 'Absen yang masih dibuka ikut ditutup; daftar hadir masih bisa diperbaiki.${waktu.isEmpty ? '' : ' Waktu acara seminar ini: $waktu.'}',
      if (menunggu > 0) 'Masih ada $menunggu pendaftar yang menunggu keputusan. Sesudah ini mereka tidak bisa diterima lagi.',
    ].join('\n\n');
  }

  Future<void> _selesai(int menunggu) async {
    final ya = await konfirmasiKetik(
      context,
      judul: 'Tandai program selesai?',
      isi: _akibatSelesai(menunggu),
      ya: 'Tandai selesai',
      kata: _p.judul,
    );
    if (!ya || !mounted) return;
    final galat = await _jalankan(() => widget.konteks.simpan({'status': Kontrak.statusProgramSelesai}, konfirmasi: _p.judul, diam: true));
    if (!mounted) return;
    tampilkanPesan(context, galat ?? 'Program ditandai selesai.', galat: galat != null);
  }

  // ---------------------------------------------------------------------------------------------
  // Aksi lain

  Future<void> _isiDataUji() async {
    final jumlah = await showDialog<int>(context: context, builder: (_) => const _DialogJumlahUji());
    if (jumlah == null || !mounted) return;
    final dibuat = await _jalankan(() => cobaAksi(context, () => ref.read(fungsiBimbelProvider).isiDataUji(_p.id, jumlah: jumlah)));
    if (dibuat != null && mounted) tampilkanPesan(context, '$dibuat data contoh dibuat.');
  }

  Future<void> _turunkanRekaman() async {
    final ya = await konfirmasi(
      context,
      judul: 'Turunkan semua rekaman?',
      isi:
          'Tautan rekaman di semua pertemuan program ini dikosongkan dari portal. Peserta tidak bisa lagi menontonnya'
          '${_masihBerjalan ? ' dan tidak bisa lagi mengirim abstrak untuk pertemuan itu' : ''}. Tautannya tidak bisa dikembalikan otomatis.\n\n'
          'Untuk satu rekaman, buka pertemuannya dari langkah Pemantauan lalu tekan Ubah rekaman dan catatan.',
      ya: 'Turunkan rekaman',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    final n = await _jalankan(() => cobaAksi(context, () => ref.read(fungsiBimbelProvider).turunkanRekaman(_p.id)));
    if (n != null && mounted) tampilkanPesan(context, n == 0 ? 'Tidak ada rekaman yang perlu diturunkan.' : '$n rekaman diturunkan.');
  }

  Future<void> _hapus() async {
    final fungsi = ref.read(fungsiBimbelProvider);
    final pratinjau = await _jalankan(() => cobaAksi(context, () => fungsi.pratinjauHapus(_p.id)));
    if (pratinjau == null || !mounted) return;
    final ujianIds = await showDialog<List<String>>(context: context, builder: (_) => _DialogPratinjauHapus(program: _p, pratinjau: pratinjau));
    if (ujianIds == null || !mounted) return;
    final ya = await konfirmasiKetik(
      context,
      judul: 'Hapus program "${_p.judul}"?',
      isi: _p.bimbel
          ? 'Program dan semua datanya dihapus permanen: pendaftar, anggota, foto, materi, dan absen. Tindakan ini tidak bisa dibatalkan.'
          : 'Program dan semua datanya dihapus permanen, termasuk pendaftar dan catatan hadirnya. Tindakan ini tidak bisa dibatalkan.',
      ya: 'Hapus program',
      kata: _p.judul,
    );
    if (!ya || !mounted) return;
    // Program yang terhapus melepas langkah ini sebelum jawaban server datang, jadi router dan pesan diambil lebih dulu.
    final id = _p.id;
    final router = GoRouter.of(context);
    final pesan = ScaffoldMessenger.of(context);
    final hasil = await _jalankan(() async {
      try {
        return await fungsi.hapusProgram(programId: id, konfirmasi: _p.judul, hapusUjianIds: ujianIds);
      } catch (e) {
        final galat = GalatBimbel.dari(e);
        // Mengulang tidak perlu bila jawabannya saja yang hilang: programnya menghilang sendiri dari layar ini bila sudah terhapus.
        tampilkanPesanDi(
          pesan,
          galat.jawabanHilang
              ? 'Sambungan terputus. Penghapusan mungkin tetap berjalan di server. Tunggu sebentar, lalu lihat lagi di daftar program.'
              : galat.pesan,
          galat: true,
        );
        return null;
      }
    });
    if (hasil == null || (!mounted && !router.state.uri.path.startsWith('/admin/program/$id'))) return;
    tampilkanPesanDi(pesan, 'Program dihapus.');
    router.go('/admin/program');
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  /// Satu aksi di dalam kartu: judul, keterangan, alasan bila aksinya belum bisa dipakai, dan tombolnya. Aksi berikutnya
  /// dipisah garis tipis.
  Widget _blok({required String judul, required String keterangan, Widget? tombol, String? alasan, bool garisAtas = false}) => Container(
    margin: EdgeInsets.only(top: garisAtas ? Jarak.s4 : 0),
    padding: EdgeInsets.only(top: garisAtas ? Jarak.s4 : 0),
    decoration: garisAtas ? const BoxDecoration(border: Border(top: BorderSide(color: Warna.garis))) : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(judul, style: Theme.of(context).textTheme.titleSmall)),
        const SizedBox(height: Jarak.s1),
        Text(keterangan, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
        if (alasan != null) ...[
          const SizedBox(height: Jarak.s3),
          Spanduk(nada: Nada.peringatan, ikon: Icons.info_outline, pesan: alasan),
        ],
        if (tombol != null) ...[const SizedBox(height: Jarak.s3), Align(alignment: Alignment.centerLeft, child: tombol)],
      ],
    ),
  );

  Widget _kartuStatus() {
    final p = _p;
    final bacaSaja = widget.konteks.bacaSaja;
    final sekarang = ref.read(jamServerProvider).sekarang();
    final akhir = p.fase.isEmpty ? null : p.fase.last.akhir;
    final belumLewat = !p.uji && p.bimbel && akhir != null && sekarang.isBefore(akhir);
    final adaPendaftar = !p.penghitung.kosong;
    final bisaSelesai = p.status == StatusProgram.terbit && !bacaSaja && !belumLewat;
    // Untuk dialog Tandai selesai; 0 selama daftarnya belum datang.
    final menunggu = !bisaSelesai
        ? 0
        : ref.watch(pendaftarProgramProvider(p.id)).value?.where((d) => d.status == StatusPendaftar.menunggu).length ?? 0;
    return KartuBagian(
      judul: 'Status program',
      ikon: Icons.flag_outlined,
      aksi: Wrap(spacing: Jarak.s2, runSpacing: Jarak.s1, crossAxisAlignment: WrapCrossAlignment.center, children: [const Text('Status sekarang:'), LabelStatusProgram(p.status)]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Jarak.s1),
          if (p.status == StatusProgram.draf && !bacaSaja)
            _blok(
              judul: 'Terbitkan',
              keterangan: 'Program tampil di portal dan pendaftaran dibuka sesuai jadwalnya. Server memeriksa kesiapan lebih dulu.',
              tombol: FilledButton.icon(onPressed: _sibuk ? null : _terbitkan, icon: const Icon(Icons.publish), label: const Text('Terbitkan')),
            ),
          if (p.status == StatusProgram.terbit && !bacaSaja) ...[
            _blok(
              judul: 'Kembalikan ke draf',
              keterangan: 'Program disembunyikan lagi dari portal.',
              alasan: adaPendaftar ? 'Sudah ada pendaftar, jadi program tidak bisa dikembalikan ke draf.' : null,
              tombol: OutlinedButton.icon(onPressed: _sibuk || adaPendaftar ? null : _kembaliDraf, icon: const Icon(Icons.undo), label: const Text('Kembalikan ke draf')),
            ),
            _blok(
              garisAtas: true,
              judul: 'Tandai selesai',
              keterangan:
                  'Menutup program untuk selamanya: tidak bisa dibuka lagi dan isiannya menjadi hanya-baca. $_tetapBisaDiatur'
                  '${p.bimbel ? ' Anggota tetap bisa melihat peringkat akhir.' : ''}',
              alasan: belumLewat
                  ? 'Program belum melewati fase terakhir (${tanggalIndonesia(p.fase.last.selesai)}). Bila ingin menutup lebih awal, ubah dulu tanggal '
                        'selesai fase terakhir di langkah Struktur menjadi sebelum hari ini.'
                  : null,
              tombol: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Warna.salah),
                onPressed: _sibuk || belumLewat ? null : () => _selesai(menunggu),
                icon: const Icon(Icons.flag_outlined),
                label: const Text('Tandai selesai'),
              ),
            ),
          ],
          if (p.status == StatusProgram.selesai) const Text('Program sudah selesai. Statusnya tidak bisa diubah lagi.'),
          if (p.status == StatusProgram.dihapus) const Text('Program sedang dihapus. Lanjutkan penghapusan di bagian bawah.'),
        ],
      ),
    );
  }

  /// Null bila tidak ada aksi yang bisa dipakai (seminar yang bukan uji coba).
  Widget? _kartuAksi() {
    final p = _p;
    final bacaSaja = widget.konteks.bacaSaja;
    final dihapus = p.status == StatusProgram.dihapus;
    final blok = <Widget Function(bool garis)>[
      if (p.bimbel && !dihapus)
        (garis) => _blok(
          garisAtas: garis,
          judul: 'Salin program',
          keterangan: p.bimbel
              ? 'Membuat draf angkatan baru dengan struktur, pengaturan, dan tanggal yang digeser. $teksTidakIkutDisalin'
              : 'Membuat draf acara baru dengan pengaturan yang sama dan tanggal yang digeser. Pendaftar dan absen tidak ikut disalin.',
          tombol: OutlinedButton.icon(
            onPressed: _sibuk ? null : () => salinProgram(context, _p),
            icon: const Icon(Icons.copy_all),
            label: const Text('Salin program'),
          ),
        ),
      // Server hanya mengisi data contoh untuk bimbel.
      if (p.uji && p.bimbel && !bacaSaja)
        (garis) => _blok(
          garisAtas: garis,
          judul: 'Isi data contoh',
          keterangan: 'Menambahkan pendaftar, anggota, dan skor palsu (tanpa akun) supaya layar bisa dicoba. Hanya untuk program uji coba, dan ikut terhapus bersama program.',
          tombol: OutlinedButton.icon(onPressed: _sibuk ? null : _isiDataUji, icon: const Icon(Icons.science_outlined), label: const Text('Isi data contoh')),
        ),
      if (p.bimbel && !dihapus)
        (garis) => _blok(
          garisAtas: garis,
          judul: 'Turunkan rekaman',
          keterangan:
              'Mengosongkan tautan rekaman semua pertemuan dari portal'
              '${_masihBerjalan ? '; peserta juga tidak bisa lagi mengirim abstrak untuk pertemuan itu' : ''}. Tidak bisa dikembalikan otomatis.',
          tombol: OutlinedButton.icon(onPressed: _sibuk ? null : _turunkanRekaman, icon: const Icon(Icons.videocam_off_outlined), label: const Text('Turunkan rekaman')),
        ),
    ];
    if (blok.isEmpty) return null;
    return KartuBagian(
      judul: 'Aksi lain',
      ikon: Icons.build_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (var i = 0; i < blok.length; i++) blok[i](i > 0)],
      ),
    );
  }

  Widget _kartuHapus() {
    final p = _p;
    final alasan = alasanBelumLayakDihapus(p);
    return KartuBagian(
      judul: 'Hapus program',
      ikon: Icons.delete_outline,
      child: _blok(
        judul: p.status == StatusProgram.dihapus ? 'Lanjutkan penghapusan' : 'Hapus program beserta datanya',
        keterangan:
            'Menghapus program${p.bimbel ? ', pendaftar, anggota, foto, materi, dan absen' : ', pendaftar, dan catatan hadirnya'} secara permanen. '
            'Sebelum dihapus kamu akan melihat hitungannya dan harus mengetik judul program.',
        alasan: alasan,
        tombol: alasan != null
            ? null
            : FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Warna.salah),
                onPressed: _sibuk ? null : _hapus,
                icon: const Icon(Icons.delete_forever_outlined),
                label: Text(p.status == StatusProgram.dihapus ? 'Lanjutkan penghapusan' : 'Hapus program'),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      Lebar(
        maks: 760,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const KepalaLangkah(),
            if (_sibuk) ...[const LinearProgressIndicator(semanticsLabel: 'Sedang memproses'), const SizedBox(height: Jarak.s3)],
            _kartuStatus(),
            const SizedBox(height: Jarak.s4),
            if (_kartuAksi() case final aksi?) ...[aksi, const SizedBox(height: Jarak.s4)],
            _kartuHapus(),
            const SizedBox(height: Jarak.s10),
          ],
        ),
      ),
    ],
  );
}

/// Dialog "Program belum bisa diterbitkan": [pesan] server dan [butir] yang menghalangi. Tertutup dengan butir pertama bila
/// admin memilih membuka langkahnya, atau null.
class DialogTerbitDitolak extends StatelessWidget {
  const DialogTerbitDitolak({super.key, required this.pesan, required this.butir});

  final String pesan;
  final List<TombolPerbaiki> butir;

  @override
  Widget build(BuildContext context) {
    final pertama = butir.firstOrNull;
    // Server menolak dengan kalimat penghalang pertama, kadang dengan awalan. Yang sudah ada di daftar tidak diulang.
    final sudahDiDaftar = butir.any((b) => pesan.contains(b.pesan));
    return AlertDialog(
      constraints: batasDialog,
      scrollable: true,
      title: const Text('Program belum bisa diterbitkan'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!sudahDiDaftar) Text(pesan),
          if (butir.isNotEmpty) ...[
            if (!sudahDiDaftar) const SizedBox(height: Jarak.s3),
            const Text('Yang perlu dibereskan dulu:', style: TextStyle(fontWeight: FontWeight.w700)),
            for (final b in butir) Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: Text('• ${b.pesan}')),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti')),
        if (pertama != null) FilledButton(onPressed: () => Navigator.pop(context, pertama), child: Text('Buka ${labelLangkah(pertama.langkah)}')),
      ],
    );
  }
}

/// Dialog jumlah data contoh. Mengembalikan jumlah (1..300) atau null bila dibatalkan.
class _DialogJumlahUji extends StatefulWidget {
  const _DialogJumlahUji();

  @override
  State<_DialogJumlahUji> createState() => _DialogJumlahUjiState();
}

class _DialogJumlahUjiState extends State<_DialogJumlahUji> {
  final _jumlah = TextEditingController(text: '30');
  String? _galat;

  @override
  void dispose() {
    _jumlah.dispose();
    super.dispose();
  }

  void _lanjut() {
    final n = int.tryParse(_jumlah.text.trim());
    if (n == null || n < 1 || n > Kontrak.batasIsiDataUjiMaks) {
      setState(() => _galat = 'Isi angka 1 sampai ${Kontrak.batasIsiDataUjiMaks}.');
      return;
    }
    Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    constraints: batasDialog,
    scrollable: true,
    title: const Text('Isi data contoh'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Pendaftar palsu akan ditambahkan ke program uji coba ini. Datanya ikut terhapus saat program dihapus.'),
        const SizedBox(height: Jarak.s3),
        TextField(
          controller: _jumlah,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: 'Jumlah data contoh', errorText: _galat),
          onSubmitted: (_) => _lanjut(),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: _lanjut, child: const Text('Isi data')),
    ],
  );
}

/// Pratinjau penghapusan: hitungan data, tryout terkait dengan kotak centang, dan bank soal. Mengembalikan id tryout yang
/// ikut dihapus (boleh kosong) atau null bila dibatalkan.
class _DialogPratinjauHapus extends StatefulWidget {
  const _DialogPratinjauHapus({required this.program, required this.pratinjau});

  final ProgramBimbel program;
  final HasilPratinjauHapus pratinjau;

  @override
  State<_DialogPratinjauHapus> createState() => _DialogPratinjauHapusState();
}

class _DialogPratinjauHapusState extends State<_DialogPratinjauHapus> {
  final Set<String> _dipilih = {};

  @override
  Widget build(BuildContext context) {
    final h = widget.pratinjau.hitungan;
    final tryout = widget.pratinjau.tryout;
    return AlertDialog(
      scrollable: true,
      title: const Text('Yang ikut terhapus'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Program "${widget.program.judul}" akan dihapus bersama:'),
            const SizedBox(height: Jarak.s2),
            // Seminar tidak punya keanggotaan, materi, dan koleksi absen; hadirnya tercatat di pendaftarannya.
            Text('• ${h.pendaftar} pendaftar${widget.program.bimbel ? '' : ' beserta catatan hadirnya'}'),
            if (widget.program.bimbel) ...[
              Text('• ${h.keanggotaan} keanggotaan'),
              Text('• ${h.foto} foto'),
              Text('• ${h.materi} materi'),
              Text('• ${h.absen} catatan absen'),
            ] else if (h.foto > 0)
              Text('• ${h.foto} berkas yang diunggah pendaftar'),
            if (widget.pratinjau.sertifikatIkutDihapus && widget.pratinjau.jumlahSertifikat > 0)
              Text('• ${widget.pratinjau.jumlahSertifikat} sertifikat (program uji)'),
            if (!widget.pratinjau.sertifikatIkutDihapus && widget.pratinjau.jumlahSertifikat > 0) ...[
              const SizedBox(height: Jarak.s3),
              Text(
                '${widget.pratinjau.jumlahSertifikat} sertifikat program ini tetap ada: pemegangnya masih bisa membukanya dan siapa pun masih bisa '
                'memverifikasinya.',
              ),
            ],
            if (widget.pratinjau.jumlahBankSoal > 0) ...[
              const SizedBox(height: Jarak.s3),
              Text(
                '${widget.pratinjau.jumlahBankSoal} butir bank soal terkait: yang masih draf atau perlu revisi ikut dihapus, yang sudah diajukan atau disetujui dipertahankan.',
              ),
            ],
            if (tryout.isNotEmpty) ...[
              const SizedBox(height: Jarak.s4),
              Text('Tryout yang terhubung dengan program ini', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: Jarak.s1),
              const Text(
                'Centang tryout yang ikut dihapus bersama soal dan hasil pengerjaannya. Yang tidak dicentang tetap ada tetapi dilepas dari program. '
                'Bila masih terbit dan belum ditutup, tryout itu kembali menjadi draf supaya tidak terbuka untuk semua akun.',
              ),
              for (final t in tryout)
                CheckboxListTile(
                  value: _dipilih.contains(t.ujianId),
                  onChanged: (v) => setState(() => v == true ? _dipilih.add(t.ujianId) : _dipilih.remove(t.ujianId)),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.judul.isEmpty ? t.ujianId : t.judul),
                  subtitle: Text('${t.jumlahSoal} soal'),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Warna.salah), onPressed: () => Navigator.pop(context, _dipilih.toList()), child: const Text('Lanjut')),
      ],
    );
  }
}
