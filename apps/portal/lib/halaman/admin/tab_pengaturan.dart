import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/aliran_dokumen.dart' show samaIsi;
import '../../layanan/batas_tulis.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../util/bimbel/jam_server.dart' show jamServerProvider;
import '../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../util/waktu.dart';
import '../../widget/bilah_aksi.dart';
import '../../widget/bimbel/bersama/komponen_umum.dart' show GalatSebaris;
import '../../widget/konten.dart' show bantuanMarkdown, barisBantuanMarkdown;
import '../../widget/umum.dart';

class TabPengaturan extends ConsumerStatefulWidget {
  const TabPengaturan({super.key, required this.ujian});

  final Ujian ujian;

  @override
  ConsumerState<TabPengaturan> createState() => _TabPengaturanState();
}

/// Tetap hidup saat tab lain dibuka (keep-alive), jadi suntingan yang belum disimpan tidak hilang. Suntingan dilaporkan ke
/// [PenandaSuntingan] dengan lingkup rute editor tryout, supaya `onExit` rute itu bertanya sebelum membuangnya.
///
/// Isian yang tidak sedang disunting mengikuti tryout di server, dan Simpan hanya menulis kolom yang disunting. Tanpa itu halaman
/// yang lama terbuka mengembalikan perubahan admin lain, misalnya waktu tutup yang baru saja diperpanjang (A-220).
class _TabPengaturanState extends ConsumerState<TabPengaturan> with AutomaticKeepAliveClientMixin {
  late final _judul = TextEditingController(text: widget.ujian.judul);
  late final _deskripsi = TextEditingController(text: widget.ujian.deskripsi);
  late DateTime _buka = widget.ujian.buka;
  late DateTime _tutup = widget.ujian.tutup;
  late PengaturanUjian _atur = widget.ujian.pengaturan;
  late String? _programId = widget.ujian.programId;
  bool _sibuk = false;
  bool _menghapus = false;

  /// Isi simpanan yang belum dijawab server karena koneksinya putus. Tetap terkirim sendiri, juga sesudah halaman ini ditinggalkan.
  Json? _diantre;

  /// Kolom [_isian] yang disunting di sini dan belum tersimpan. Baru dilepas setelah server menerima simpanannya: aliran Firestore
  /// memancarkan tulisan lokal lebih dulu lalu kembali ke isi lama bila ditolak, dan suntingannya tidak boleh ikut hilang.
  final Set<String> _diubah = {};
  late final PenandaSuntingan _penanda;

  /// Bilah Simpan di dasar tab. Pesan dari tab ini tampil di atasnya, jadi tombolnya tetap bisa ditekan.
  final GlobalKey _kunciBilah = GlobalKey(debugLabel: 'bilah-simpan');

  /// Jam server saat tombol ditekan. `detakProvider` tidak punya nilai di sini, karena tab ini tidak memantaunya.
  DateTime get _sekarang => ref.read(jamServerProvider).sekarang();

  /// Peserta yang sedang mengerjakan tryout yang sedang buka; null bila belum terbaca.
  int? _mengerjakan;

  /// Waktu buka sampai tutup lebih pendek dari total durasi subtes: peserta yang mulai tepat waktu pun tidak sempat selesai.
  static bool _terpotong(Ujian u, DateTime buka, DateTime tutup) => tutup.difference(buka).inSeconds < u.totalDetik;

  void _pesan(String teks, {bool galat = false, Duration? lama}) =>
      tampilkanPesan(context, teks, galat: galat, lama: lama, diAtas: _kunciBilah.currentContext?.size?.height ?? 0);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
  }

  @override
  void dispose() {
    _penanda.lepas(this);
    _judul.dispose();
    _deskripsi.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TabPengaturan lama) {
    super.didUpdateWidget(lama);
    final u = widget.ujian;
    bool ikut(String kolom) => !_diubah.contains(kolom);
    void samakan(TextEditingController kolom, String teks) {
      if (kolom.text.trim() != teks.trim()) kolom.value = TextEditingValue(text: teks, selection: TextSelection.collapsed(offset: teks.length));
    }

    if (ikut('judul')) samakan(_judul, u.judul);
    if (ikut('deskripsi')) samakan(_deskripsi, u.deskripsi);
    if (ikut('buka')) _buka = u.buka;
    if (ikut('tutup')) _tutup = u.tutup;
    if (ikut('programId')) _programId = u.programId;
    final disunting = _atur.keMap();
    _atur = PengaturanUjian.dariMap({
      for (final MapEntry(:key, :value) in u.pengaturan.keMap().entries) key: ikut('pengaturan.$key') ? value : disunting[key],
    });
  }

  bool get _berubah => _diubah.isNotEmpty;

  /// Ada suntingan yang hilang bila halaman ini ditinggalkan sekarang: yang belum disimpan, tanpa yang sudah diantre ([_diantre]).
  bool get _bisaHilang {
    final kini = _isian, diantre = _diantre;
    return _diubah.any((kolom) => diantre == null || !diantre.containsKey(kolom) || !samaIsi(kini[kolom], diantre[kolom]));
  }

  Json get _isian => _kolom(_judul.text.trim(), _deskripsi.text.trim(), _buka, _tutup, _programId, _atur);

  /// Isian tab ini sebagai kolom dokumen tryout. Tiap pengaturan berdiri sendiri (`pengaturan.acakSoal`), jadi dua admin hanya
  /// bertabrakan bila mengubah isian yang sama. Rilis pembahasan tidak termasuk: diatur di tab Hasil.
  static Json _kolom(String judul, String deskripsi, DateTime buka, DateTime tutup, String? programId, PengaturanUjian atur) => {
    'judul': judul,
    'deskripsi': deskripsi,
    'buka': Timestamp.fromDate(buka),
    'tutup': Timestamp.fromDate(tutup),
    'programId': programId,
    for (final MapEntry(:key, :value) in atur.keMap().entries)
      if (key != 'tampilkanPembahasan') 'pengaturan.$key': value,
  };

  /// Laporkan [_bisaHilang] ke penjaga rute. Lingkupnya `matchedLocation` rute editor tryout, jadi editor soal (rute anak) tidak
  /// ikut bertanya atas suntingan di sini.
  void _laporkan() => _penanda.atur(this, _bisaHilang, lingkup: Rute.adminUjianDetail(widget.ujian.id));

  /// Jalankan [ubah] (boleh kosong) dan tandai [kolom] disunting, kecuali isinya kembali sama dengan yang tersimpan.
  void _tandai(String kolom, [VoidCallback? ubah]) => setState(() {
    ubah?.call();
    final u = widget.ujian;
    final tersimpan = _kolom(u.judul, u.deskripsi, u.buka, u.tutup, u.programId, u.pengaturan);
    assert(tersimpan.containsKey(kolom), kolom);
    samaIsi(_isian[kolom], tersimpan[kolom]) ? _diubah.remove(kolom) : _diubah.add(kolom);
    _laporkan();
  });

  Future<DateTime?> _pilihWaktu(DateTime awal) async {
    final wib = keWib(awal);
    final tanggal = await showDatePicker(
      context: context,
      initialDate: DateTime(wib.year, wib.month, wib.day),
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
      helpText: 'Pilih tanggal',
      builder: pembungkusTanggal,
    );
    if (tanggal == null || !mounted) return null;
    final jam = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: wib.hour, minute: wib.minute),
      helpText: 'Pilih jam (WIB)',
      builder: pembungkusJam,
    );
    if (jam == null) return null;
    return dariWib(tanggal, jam);
  }

  /// Batas pelanggaran dinyalakan atau diturunkan dari [lama] ke [baru].
  static bool _lebihKetat(PengaturanUjian lama, PengaturanUjian baru) {
    int batas(PengaturanUjian p) => p.pengawasan ? p.batasPelanggaran : 0;
    return batas(baru) > 0 && (batas(lama) == 0 || batas(baru) < batas(lama));
  }

  Future<void> _simpan() async {
    if (_judul.text.trim().isEmpty) {
      _pesan('Judul tidak boleh kosong.', galat: true);
      return;
    }
    if (!_tutup.isAfter(_buka)) {
      _pesan('Waktu tutup harus setelah waktu buka.', galat: true);
      return;
    }
    final u = widget.ujian;
    final sekarang = _sekarang;
    final masihBuka = _tutup.isAfter(sekarang);
    if (u.terbit && u.sedangBuka(sekarang) && !masihBuka) {
      final mengerjakan = switch (_mengerjakan) {
        null => 'Peserta yang sedang mengerjakan tetap mendapat sisa waktu subtesnya.',
        0 => 'Tidak ada peserta yang sedang mengerjakan.',
        // Peserta yang menutup tabnya di tengah subtes tetap tercatat, juga sesudah waktunya habis.
        final n => '$n peserta tercatat sedang mengerjakan. Yang waktunya belum habis tetap mendapat sisa waktu subtesnya.',
      };
      final ya = await konfirmasi(
        context,
        judul: 'Tutup tryout sekarang?',
        isi: 'Peserta yang belum mulai tidak bisa mengerjakan lagi. $mengerjakan',
        ya: 'Tutup sekarang',
        bahaya: true,
      );
      if (!ya || !mounted) return;
    }
    // Server memakai batas yang berlaku saat subtesnya dilanjutkan, jadi batas yang diperketat juga mengenai catatan yang sudah ada.
    if (u.terbit && u.sedangBuka(sekarang) && _lebihKetat(u.pengaturan, _atur)) {
      final ya = await konfirmasi(
        context,
        judul: 'Perketat batas pelanggaran sekarang?',
        isi:
            'Tryout sedang berjalan. Subtes peserta yang catatannya sudah mencapai ${_atur.batasPelanggaran} pelanggaran langsung '
            'dikumpulkan saat dilanjutkan. Halaman soal yang sedang terbuka tetap memakai batas lama.',
        ya: 'Perketat batas',
        bahaya: true,
      );
      if (!ya || !mounted) return;
    }
    // Rilis pembahasan diatur di tab Hasil. Tryout yang (kembali) terbuka menarik rilisnya: tanpa ini kunci terbuka sendiri begitu
    // waktu tutup yang baru lewat.
    final tarikRilis = u.pengaturan.tampilkanPembahasan && masihBuka;
    final isian = _isian;
    final kiriman = {for (final kolom in _diubah) kolom: isian[kolom]};
    // Disusun sebelum menyimpan: sesudahnya [widget.ujian] sudah berisi jadwal yang baru.
    final akibat = [
      if (tarikRilis) 'Pembahasan ditarik karena tryout belum ditutup.',
      if (kiriman.containsKey('tutup') && masihBuka && u.skorDihitung != null)
        'Skor yang sudah dihitung disembunyikan selama tryout dibuka lagi. Sesudah ditutup, tekan Hitung ulang skor di tab Hasil.',
      if (u.terbit && u.sedangBuka(sekarang) && _tutup.isAfter(u.tutup))
        'Peserta yang sedang mengerjakan tetap memakai batas waktu lamanya. Tambah waktunya lewat Bantu peserta di tab Hasil.',
    ];
    setState(() => _sibuk = true);
    try {
      await tungguTulis(
        () => ref.read(repoProvider).perbaruiUjian(u.id, {...kiriman, if (tarikRilis) 'pengaturan.tampilkanPembahasan': false}),
        tertunda: () {
          if (!mounted) return;
          setState(() => _diantre = kiriman);
          // Yang sudah diantre tidak hilang bila halaman ini ditinggalkan. Yang disunting sesudah Simpan ditekan tetap ditandai.
          _laporkan();
          _pesan(galatTulisTertunda.pesan, galat: true);
        },
      );
      if (mounted) {
        setState(() {
          _diantre = null;
          // Yang disunting lagi selagi menyimpan tetap belum tersimpan.
          final kini = _isian;
          _diubah.removeWhere((kolom) => kiriman.containsKey(kolom) && samaIsi(kini[kolom], kiriman[kolom]));
          _laporkan();
        });
        _pesan(['Pengaturan tersimpan.', ...akibat].join(' '), lama: akibat.isEmpty ? null : const Duration(seconds: 10));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _diantre = null);
        _laporkan();
        _pesan(pesanGagal('Gagal menyimpan', e), galat: true);
      }
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  /// [dikerjakan]: sudah ada peserta yang mengerjakannya. Tryout seperti itu boleh diterbitkan lagi sesudah ditutup, supaya
  /// **Jadikan draf** bisa dibatalkan tanpa membuka tryoutnya lagi.
  List<String> _masalahTerbit({required bool dikerjakan}) {
    final u = widget.ujian;
    final program = ref.read(semuaProgramProvider).value?.where((p) => p.id == u.programId).firstOrNull;
    return [
      if (u.subtes.isEmpty) 'Belum ada subtes.',
      for (final s in u.subtes)
        if ((u.jumlahSoal[s.id] ?? 0) == 0) '${s.nama} belum memiliki soal.',
      for (final s in u.subtes)
        if (!durasiSubtesSah(s.durasiDetik)) 'Durasi ${s.nama} harus 1 sampai 240 menit.',
      if (!u.tutup.isAfter(u.buka))
        'Waktu tutup harus setelah waktu buka.'
      else if (u.sudahTutup(_sekarang) && !dikerjakan)
        'Waktu tutup sudah lewat. Ubah jadwalnya, lalu simpan.',
      if (program != null && program.jenis != JenisProgram.bimbel)
        'Tryout khusus program hanya untuk program bimbel. Ganti pilihannya di bagian Peserta.',
      if (_berubah) 'Simpan perubahan pengaturan terlebih dahulu.',
    ];
  }

  Future<void> _ubahStatus(bool terbit) async {
    final repo = ref.read(repoProvider);
    final u = widget.ujian;
    final tutup = u.sudahTutup(_sekarang);
    final bool dikerjakan;
    try {
      dikerjakan = (tutup || !terbit) && await repo.adaPeserta(u.id);
    } catch (e) {
      if (mounted) _pesan('Belum bisa memeriksa peserta. ${GalatBimbel.dari(e).pesan}', galat: true);
      return;
    }
    if (!mounted) return;
    if (terbit) {
      final masalah = _masalahTerbit(dikerjakan: dikerjakan);
      if (masalah.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            constraints: batasDialog,
            scrollable: true,
            title: const Text('Belum bisa diterbitkan'),
            content: Text(masalah.map((m) => '• $m').join('\n')),
            actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti'))],
          ),
        );
        return;
      }
      final kurang = [
        for (final s in u.subtes)
          if (s.targetSoal > 0 && (u.jumlahSoal[s.id] ?? 0) != s.targetSoal)
            '${s.singkatan.isEmpty ? s.nama : s.singkatan}: ${u.jumlahSoal[s.id] ?? 0}/${s.targetSoal}',
      ];
      final ya = await konfirmasi(
        context,
        judul: 'Terbitkan tryout?',
        isi: tutup
            ? 'Tryout ini sudah ditutup, jadi peserta tidak bisa mulai mengerjakan. '
                  'Yang sudah mengerjakan bisa melihat lagi hasil dan pembahasan yang sudah dirilis.'
            : [
                '${u.programId == null ? 'Peserta' : 'Peserta program ini'} akan melihat tryout ini dan bisa '
                    '${u.belumDibuka(_sekarang) ? 'mengerjakannya mulai ${formatTanggalJam(u.buka)}' : 'langsung mengerjakannya sampai ${formatTanggalJam(u.tutup)}'}.',
                if (_terpotong(u, u.buka, u.tutup))
                  'Jendela tryout ${formatJendela(u.tutup.difference(u.buka))} lebih pendek dari total durasi subtes ${formatDurasi(u.totalDetik)}. '
                      'Subtes terakhir akan terpotong saat tryout ditutup.',
                if (kurang.isNotEmpty) 'Jumlah soal belum sesuai target: ${kurang.join(', ')}.',
              ].join('\n\n'),
        ya: 'Terbitkan',
      );
      if (!ya) return;
    } else {
      final ya = await konfirmasi(
        context,
        judul: 'Jadikan draf?',
        isi: dikerjakan
            ? 'Sudah ada peserta yang mengerjakan. Tryout akan disembunyikan dari peserta, dan mereka tidak bisa melanjutkan.'
            : 'Tryout akan disembunyikan dari peserta.',
        ya: 'Jadikan draf',
        bahaya: dikerjakan,
      );
      if (!ya) return;
    }
    try {
      await repo.perbaruiUjian(u.id, {'status': terbit ? 'terbit' : 'draf'});
      if (mounted) _pesan(terbit ? 'Tryout diterbitkan.' : 'Tryout dijadikan draf.');
    } catch (e) {
      if (mounted) _pesan(pesanGagal(terbit ? 'Gagal menerbitkan' : 'Gagal menjadikan draf', e), galat: true);
    }
  }

  Future<void> _hapus() async {
    final repo = ref.read(repoProvider);
    final bool ada;
    try {
      ada = await repo.adaPeserta(widget.ujian.id);
    } catch (e) {
      if (mounted) _pesan('Belum bisa memeriksa peserta. ${GalatBimbel.dari(e).pesan}', galat: true);
      return;
    }
    if (ada) {
      if (mounted) _pesan('Tryout yang sudah dikerjakan peserta tidak bisa dihapus.', galat: true);
      return;
    }
    if (!mounted) return;
    final ya = await konfirmasi(
      context,
      judul: 'Hapus tryout?',
      isi: 'Tryout "${widget.ujian.judul}" beserta semua soal, bacaan, gambar, dan percobaan admin akan dihapus permanen.',
      ya: 'Hapus',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    // Aliran data tryout menjadi kosong lebih dulu dan melepas tab ini, jadi router dan pesan diambil sebelum menunggu.
    final id = widget.ujian.id;
    final router = GoRouter.of(context);
    final pesan = ScaffoldMessenger.of(context);
    setState(() => _menghapus = true);
    try {
      await ref.read(fungsiProvider).hapusTryout(id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _menghapus = false);
      _pesan(GalatBimbel.dari(e).pesan, galat: true);
      return;
    }
    // Tryout sudah dihapus: suntingannya tidak perlu ditanyakan lagi saat keluar.
    _penanda.lepas(this);
    if (!router.state.uri.path.startsWith('${Rute.adminUjian}/$id')) return;
    tampilkanPesanDi(pesan, 'Tryout dihapus.');
    router.go(Rute.adminUjian);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tema = Theme.of(context);
    final u = widget.ujian;
    // Dipantau sejak sebelum Simpan ditekan, supaya jumlah di pertanyaan "Tutup tryout sekarang?" benar saat itu juga.
    _mengerjakan = u.terbit && u.sedangBuka(_sekarang)
        ? ref.watch(sesiUjianProvider(u.id).select((s) => s.value?.where((s) => s.subtesAktif != null).length))
        : null;
    // Tombol Simpan di bilah bawah yang menempel: terlihat tanpa menggulir, juga di ponsel.
    return Column(
      children: [
        Expanded(child: _isi(tema, u)),
        BilahAksi(
          key: _kunciBilah,
          keterangan: Text(
            _diantre != null
                ? 'Menunggu koneksi. ${_bisaHilang ? 'Yang kamu ubah sesudah menekan Simpan belum tersimpan.' : 'Perubahan terkirim sendiri.'}'
                : _berubah
                ? 'Ada perubahan yang belum disimpan.'
                : 'Semua perubahan tersimpan.',
            style: tema.textTheme.bodySmall,
          ),
          aksi: [
            FilledButton(
              key: const ValueKey('simpan-pengaturan'),
              onPressed: _sibuk || !_berubah ? null : _simpan,
              child: _sibuk
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_berubah ? 'Simpan perubahan' : 'Tersimpan'),
            ),
          ],
        ),
      ],
    );
  }

  /// Total durasi subtes di samping jendela yang sedang diisi, supaya jadwal yang terlalu pendek terlihat sebelum diterbitkan.
  Widget _jendela(ThemeData tema, Ujian u) {
    final nada = _terpotong(u, _buka, _tutup) ? Nada.peringatan : null;
    return ListTile(
      leading: Icon(nada?.ikonBawaan ?? Icons.timer_outlined, color: nada?.ikon),
      title: Text(
        'Total durasi subtes ${formatDurasi(u.totalDetik)}. Jendela tryout ${formatJendela(_tutup.difference(_buka))}.'
        '${nada == null ? '' : ' Subtes terakhir akan terpotong saat tryout ditutup.'}',
        style: tema.textTheme.bodyMedium?.copyWith(color: nada?.teks),
      ),
    );
  }

  Widget _isi(ThemeData tema, Ujian u) {
    return ListView(
      children: [
        Lebar(
          maks: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: ListTile(
                  leading: Icon(u.terbit ? Icons.public : Icons.edit_document, color: u.terbit ? Warna.benar : Warna.teksRedup),
                  title: Text(u.terbit ? 'Terbit' : 'Draf'),
                  subtitle: Text(u.terbit ? 'Peserta bisa melihat tryout ini.' : 'Hanya admin yang bisa melihat tryout ini.'),
                  trailing: u.terbit
                      ? OutlinedButton(onPressed: () => _ubahStatus(false), child: const Text('Jadikan draf'))
                      : FilledButton(onPressed: () => _ubahStatus(true), child: const Text('Terbitkan')),
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _judul,
                decoration: const InputDecoration(labelText: 'Judul'),
                onChanged: (_) => _tandai('judul'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _deskripsi,
                minLines: 3,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Petunjuk tambahan (opsional)',
                  helperText: bantuanMarkdown,
                  helperMaxLines: barisBantuanMarkdown,
                  alignLabelWithHint: true,
                ),
                onChanged: (_) => _tandai('deskripsi'),
              ),
              const SizedBox(height: 20),
              Text('Jadwal (WIB)', style: tema.textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.lock_open),
                      title: const Text('Dibuka'),
                      subtitle: Text(formatTanggalJam(_buka)),
                      trailing: const Icon(Icons.edit_calendar),
                      onTap: () async {
                        final t = await _pilihWaktu(_buka);
                        if (t == null) return;
                        _tandai('buka', () => _buka = t);
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.lock_clock),
                      title: const Text('Ditutup'),
                      subtitle: Text(formatTanggalJam(_tutup)),
                      trailing: const Icon(Icons.edit_calendar),
                      onTap: () async {
                        final t = await _pilihWaktu(_tutup);
                        if (t == null) return;
                        _tandai('tutup', () => _tutup = t);
                      },
                    ),
                    if (u.totalDetik > 0 && _tutup.isAfter(_buka)) ...[const Divider(height: 1), _jendela(tema, u)],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Peserta bisa mulai kapan saja di antara kedua waktu ini. Subtes yang dimulai mendekati waktu tutup '
                'akan berakhir saat tryout ditutup. Memajukan waktu tutup tidak memotong subtes yang sudah berjalan.',
                style: tema.textTheme.bodySmall,
              ),
              const SizedBox(height: 20),
              Text('Aturan pengerjaan', style: tema.textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Acak urutan soal'),
                      subtitle: const Text('Setiap peserta mendapat urutan berbeda. Soal satu bacaan tetap berdampingan.'),
                      value: _atur.acakSoal,
                      onChanged: (v) => _tandai('pengaturan.acakSoal', () => _atur = _atur.salin(acakSoal: v)),
                    ),
                    SwitchListTile(
                      title: const Text('Acak urutan pilihan jawaban'),
                      subtitle: const Text('Untuk pilihan ganda dan pilihan ganda kompleks.'),
                      value: _atur.acakOpsi,
                      onChanged: (v) => _tandai('pengaturan.acakOpsi', () => _atur = _atur.salin(acakOpsi: v)),
                    ),
                    SwitchListTile(
                      title: const Text('Urutan subtes bebas'),
                      subtitle: const Text('Matikan agar subtes dikerjakan berurutan seperti UTBK.'),
                      value: _atur.urutanBebas,
                      onChanged: (v) => _tandai('pengaturan.urutanBebas', () => _atur = _atur.salin(urutanBebas: v)),
                    ),
                    SwitchListTile(
                      title: const Text('Tampilkan jumlah benar segera'),
                      subtitle: Text(
                        'Jika mati, jumlah benar baru ada setelah tryout ditutup dan admin '
                        '${_atur.metodeSkor == MetodeSkor.irt ? 'menerbitkan skor' : 'menekan Hitung skor'}. '
                        'Selama tryout berjalan, admin juga belum melihatnya.',
                      ),
                      value: _atur.hasilSegera,
                      onChanged: (v) => _tandai('pengaturan.tampilkanHasil', () => _atur = _atur.salin(hasilSegera: v)),
                    ),
                    const ListTile(
                      title: Text('Kunci dan pembahasan'),
                      subtitle: Text('Peserta baru bisa melihatnya setelah kamu merilisnya di tab Hasil, sesudah tryout ditutup.'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('Metode skor', style: tema.textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                child: RadioGroup<MetodeSkor>(
                  groupValue: _atur.metodeSkor,
                  onChanged: (v) {
                    if (v != null && v != _atur.metodeSkor) _tandai('pengaturan.metodeSkor', () => _atur = _atur.salin(metodeSkor: v));
                  },
                  child: Column(
                    children: [
                      for (final m in MetodeSkor.values)
                        RadioListTile<MetodeSkor>(
                          key: ValueKey('metode-skor-${m.name}'),
                          value: m,
                          title: Text(m.label),
                          subtitle: Text(switch (m) {
                            MetodeSkor.irt => 'Meniru penilaian UTBK: rata-rata 500, rentang 200-1000. Kamu memeriksa pratinjau dulu, lalu menerbitkannya. Perlu minimal 50 peserta per subtes.',
                            MetodeSkor.bobot => 'Skala 200-1000. Soal yang jarang dijawab benar bernilai lebih, dan skor langsung tampil ke peserta.',
                          }),
                        ),
                    ],
                  ),
                ),
              ),
              if (u.skorDihitung != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Skor yang sekarang tampil ke peserta memakai ${u.skorMetode.label}. Perubahan metode berlaku saat kamu menekan Hitung ulang skor di tab Hasil.',
                  style: tema.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 20),
              Text('Peserta', style: tema.textTheme.titleMedium),
              const SizedBox(height: 8),
              _PilihProgram(
                nilai: _programId,
                onUbah: (v) => _tandai('programId', () => _programId = v),
              ),
              const SizedBox(height: 20),
              Text('Pengawasan', style: tema.textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Aktifkan pengawasan'),
                      subtitle: const Text(
                        'Tanda air berisi nama dan email peserta, teks tidak bisa disalin, klik kanan dan cetak diblokir, '
                        'soal ditutup saat peserta meninggalkan halaman, dan setiap pelanggaran dicatat.',
                      ),
                      value: _atur.pengawasan,
                      onChanged: (v) => _tandai('pengaturan.pengawasan', () => _atur = _atur.salin(pengawasan: v)),
                    ),
                    if (_atur.pengawasan) ...[
                      SwitchListTile(
                        title: const Text('Wajib layar penuh'),
                        subtitle: const Text('Peserta diminta masuk layar penuh. Keluar dari layar penuh dicatat sebagai pelanggaran.'),
                        value: _atur.layarPenuh,
                        onChanged: (v) => _tandai('pengaturan.pengawasan', () => _atur = _atur.salin(layarPenuh: v)),
                      ),
                      LayoutBuilder(
                        builder: (context, batas) {
                          const keterangan = 'Subtes dikumpulkan otomatis jika pelanggaran mencapai batas ini.';
                          final sempit = batas.maxWidth < 600;
                          final pilihan = DropdownButton<int>(
                            isExpanded: sempit,
                            style: Theme.of(context).textTheme.bodyLarge,
                            value: [0, 3, 5, 10].contains(_atur.batasPelanggaran) ? _atur.batasPelanggaran : 0,
                            items: const [
                              DropdownMenuItem(value: 0, child: Text('Hanya dicatat')),
                              DropdownMenuItem(value: 3, child: Text('3 pelanggaran')),
                              DropdownMenuItem(value: 5, child: Text('5 pelanggaran')),
                              DropdownMenuItem(value: 10, child: Text('10 pelanggaran')),
                            ],
                            onChanged: (v) => _tandai('pengaturan.pengawasan', () => _atur = _atur.salin(batasPelanggaran: v ?? 0)),
                          );
                          // Di ponsel pilihan turun ke bawah keterangan: sebagai trailing ia memakan seluruh lebar baris
                          // saat teks diperbesar.
                          if (sempit) {
                            return ListTile(
                              title: const Text('Kumpulkan otomatis setelah'),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [const Text(keterangan), pilihan],
                              ),
                            );
                          }
                          return ListTile(
                            title: const Text('Kumpulkan otomatis setelah'),
                            subtitle: const Text(keterangan),
                            trailing: pilihan,
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Di browser, tangkapan layar tidak bisa diblokir sepenuhnya karena itu fitur sistem operasi. Pengawasan '
                'menyulitkan dan mencatat kecurangan, dan tanda air membuat bocoran soal bisa dilacak. Pemblokiran '
                'screenshot penuh tersedia di aplikasi Android nanti.',
                style: tema.textTheme.bodySmall,
              ),
              const SizedBox(height: 32),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _menghapus ? null : _hapus,
                  style: TextButton.styleFrom(foregroundColor: Warna.salah),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(_menghapus ? 'Menghapus tryout...' : 'Hapus tryout'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Pilihan peserta tryout: semua siswa, atau hanya peserta yang diterima di salah satu program bimbel. Halaman tryout peserta
/// hanya mengenal keanggotaan bimbel, jadi program seminar tidak ditawarkan (A-220).
class _PilihProgram extends ConsumerWidget {
  const _PilihProgram({required this.nilai, required this.onUbah});

  final String? nilai;
  final ValueChanged<String?> onUbah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final programAsync = ref.watch(semuaProgramProvider);
    // Tanpa daftar program, tryout yang dibatasi ke satu program akan tampil terbuka untuk semua siswa.
    if (!programAsync.hasValue) {
      return InputDecorator(
        decoration: const InputDecoration(labelText: 'Siapa yang boleh mengerjakan'),
        child: programAsync.hasError
            ? GalatSebaris('Daftar program belum bisa dimuat.', ulangi: () => ref.invalidate(semuaProgramProvider))
            : const Text('Memuat daftar program...'),
      );
    }
    final program = programAsync.requireValue;
    final bimbel = program.where((p) => p.jenis == JenisProgram.bimbel);
    final diLuarDaftar = nilai != null && !bimbel.any((p) => p.id == nilai);
    final lain = diLuarDaftar ? program.where((p) => p.id == nilai).firstOrNull : null;
    final pilihan = <String?, String>{
      null: 'Semua siswa yang punya akun',
      if (diLuarDaftar) nilai: lain == null ? 'Program yang sudah dihapus' : 'Tidak didukung: ${lain.judul}',
      for (final p in bimbel) p.id: 'Hanya peserta diterima: ${p.judul}${p.terbit ? '' : ' (belum terbit atau sudah selesai)'}',
    };
    // Judul program panjang: satu baris berelipsis di kolomnya supaya tidak melebar melewati layar ponsel, utuh di daftarnya.
    return DropdownButtonFormField<String?>(
      isExpanded: true,
      itemHeight: null,
      style: Theme.of(context).textTheme.bodyLarge,
      initialValue: nilai,
      decoration: InputDecoration(
        labelText: 'Siapa yang boleh mengerjakan',
        errorText: lain == null ? null : 'Peserta seminar tidak bisa melihat tryout khusus program. Pilih program bimbel atau semua siswa.',
      ),
      selectedItemBuilder: (context) => [for (final teks in pilihan.values) Text(teks, maxLines: 1, overflow: TextOverflow.ellipsis)],
      items: [
        for (final MapEntry(key: id, value: teks) in pilihan.entries)
          DropdownMenuItem<String?>(
            value: id,
            child: Padding(padding: const EdgeInsets.symmetric(vertical: Jarak.s2), child: Text(teks)),
          ),
      ],
      onChanged: onUbah,
    );
  }
}
