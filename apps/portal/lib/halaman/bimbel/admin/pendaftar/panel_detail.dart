import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_anggota.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../data/model.dart' show StatusPendaftar;
import '../../../../layanan/bimbel/fungsi_bimbel.dart' show KeputusanPendaftar;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/sebutan_id.dart';
import '../../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../../util/waktu.dart';
import '../../../../widget/bimbel/berkas_pendaftaran.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart';
import '../jadwal/kesiapan_provider.dart' show penyegarKesiapan;
import '../widget_program.dart' show programBacaSaja;
import 'bagian_detail.dart';
import 'chip_status.dart';
import 'dialog_hapus.dart';
import 'editor_catatan.dart';
import 'foto_pendaftar.dart';
import 'providers_pendaftar.dart';
import 'ringkasan_keputusan.dart';
import 'saring.dart';

/// Buka panel detail satu pendaftar. [urutan] = uid menurut tampilan daftar, dipakai oleh "Terima & berikutnya".
Future<void> bukaPanelDetail(BuildContext context, {required String programId, required String uid, required List<String> urutan}) =>
    showDialog<void>(
      context: context,
      builder: (_) => PanelDetailPendaftar(programId: programId, uidAwal: uid, urutan: urutan),
    );

/// Dialog detail pendaftar: semua data menurut peran, foto (dimuat atas permintaan), catatan, keputusan, dan hapus.
class PanelDetailPendaftar extends ConsumerStatefulWidget {
  const PanelDetailPendaftar({super.key, required this.programId, required this.uidAwal, required this.urutan});

  final String programId;
  final String uidAwal;
  final List<String> urutan;

  @override
  ConsumerState<PanelDetailPendaftar> createState() => _PanelDetailPendaftarState();
}

class _PanelDetailPendaftarState extends ConsumerState<PanelDetailPendaftar> with LaporIsianDialog {
  late String _uid = widget.uidAwal;
  String? _kelasPilihan;
  String? _uidKelas;
  bool _sibuk = false;
  String? _info;
  bool _infoGalat = false;

  /// [_info] menyuruh memilih tulisan catatan yang bentrok; dihapus begitu bentroknya dijawab.
  bool _infoBentrok = false;
  final PengendaliCatatan _catatanPendaftar = PengendaliCatatan();
  final PengendaliCatatan _catatanTim = PengendaliCatatan();

  bool get _adaCatatanBelumDisimpan => _catatanPendaftar.kotor || _catatanTim.kotor;

  /// Judul catatan yang perubahan admin lainnya belum dijawab; null bila tidak ada.
  String? get _judulBentrok => _catatanPendaftar.judulBentrok ?? _catatanTim.judulBentrok;

  @override
  void initState() {
    super.initState();
    _catatanPendaftar.addListener(_perbarui);
    _catatanTim.addListener(_perbarui);
  }

  void _perbarui() {
    if (!mounted) return;
    setState(() {
      if (_infoBentrok && _judulBentrok == null) _info = null;
    });
  }

  @override
  void dispose() {
    _catatanPendaftar.dispose();
    _catatanTim.dispose();
    super.dispose();
  }

  Future<void> _tutup() async {
    // Setiap [EditorCatatan] melapor sendiri ke penjaga rute; panel ini hanya bertanya.
    if (_adaCatatanBelumDisimpan && !await tanyaBuangIsian(judul: 'Buang catatan?', isi: 'Catatan yang belum disimpan akan hilang.')) return;
    if (mounted) tutupIsian();
  }

  PendaftarProgram? _cari(List<PendaftarProgram> semua, String uid) {
    for (final d in semua) {
      if (d.uid == uid) return d;
    }
    return null;
  }

  void _kabar(String pesan, {bool galat = false, bool bentrok = false}) {
    if (!mounted) return;
    setState(() {
      _info = pesan;
      _infoGalat = galat;
      _infoBentrok = bentrok;
    });
  }

  Future<void> _putuskan(PendaftarProgram d, ProgramBimbel p, KeputusanPendaftar k, String aksi, {bool lanjut = false, String? berhasil}) async {
    setState(() {
      _sibuk = true;
      _info = null;
    });
    final segarkanKesiapan = penyegarKesiapan(context, widget.programId);
    try {
      // Alasan yang sudah diketik ikut tersimpan lebih dulu: setelah ditolak, pendaftar pindah daftar dan kotaknya dibangun ulang.
      // Bentrok dengan catatan admin lain diperiksa lebih dulu, supaya tidak ada satu pun yang terkirim sebelum dipilih.
      if (_judulBentrok != null || !await _catatanPendaftar.simpanBilaPerlu() || !await _catatanTim.simpanBilaPerlu()) {
        final judul = _judulBentrok;
        _kabar(
          judul != null
              ? 'Admin lain baru saja mengubah "$judul". Pilih dulu tulisan mana yang dipakai.'
              : 'Catatan belum bisa disimpan, jadi keputusan belum dikirim. Coba lagi.',
          galat: true,
          bentrok: judul != null,
        );
        return;
      }
      if (!mounted) return;
      final hasil = await ref.read(fungsiBimbelProvider).putuskan(widget.programId, [k]);
      final r = ringkasKeputusan(aksi, hasil, [d.uid], (_) => d.nama);
      if (r.galat.isEmpty) segarkanKesiapan();
      if (!mounted) return;
      if (r.galat.isNotEmpty) {
        _kabar(pesanRamah(r.galat.first.pesan, p), galat: true);
        return;
      }
      final catatan = r.peringatan.isEmpty ? '' : ' Catatan: ${pesanRamah(r.peringatan.first.pesan, p)}';
      _kabar('${berhasil ?? '$aksi: ${d.nama} berhasil.'}$catatan');
      if (lanjut) _lanjutKe(d.uid);
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      if (galat.jawabanHilang) segarkanKesiapan();
      _kabar(galat.pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  void _lanjutKe(String uid) {
    final semua = ref.read(pendaftarProgramProvider(widget.programId)).value ?? const <PendaftarProgram>[];
    final berikut = menungguBerikutnya(widget.urutan, uid, (u) => _cari(semua, u)?.status);
    if (berikut == null) {
      _kabar('Pendaftar ini sudah diterima. Tidak ada pendaftar menunggu lainnya.');
      return;
    }
    setState(() {
      _uid = berikut;
      _kelasPilihan = null;
      _uidKelas = null;
    });
  }

  Future<void> _terima(PendaftarProgram d, ProgramBimbel p, {bool lanjut = false}) {
    final pilih = d.peran == PeranProgram.peserta && p.bimbel ? (_uidKelas == d.uid ? _kelasPilihan : d.kelas) : null;
    final k = KeputusanPendaftar(
      uid: d.uid,
      status: StatusPendaftar.diterima,
      kelas: pilih,
      kosongkanKelas: pilih == null && d.kelas != null && d.peran == PeranProgram.peserta,
      dariStatus: d.status,
    );
    // Tombol Simpan kelas memakai keputusan yang sama, tetapi penerimaannya sudah lama.
    final hanyaKelas = d.status == StatusPendaftar.diterima;
    return _putuskan(
      d,
      p,
      k,
      'Terima',
      lanjut: lanjut,
      berhasil: !hanyaKelas ? null : (pilih == null ? '${d.nama} sekarang belum dibagi kelas.' : 'Kelas ${d.nama} diubah ke $pilih.'),
    );
  }

  /// Untuk dialog Tolak dan Kembalikan: kehadiran seminar yang sudah tercatat tidak ikut terhapus (A-115). Langkah Absen hanya
  /// memuat yang diterima, jadi jalan menghapusnya disebut hanya selama ia masih diterima.
  String? _kalimatHadir(PendaftarProgram d) {
    if (d.hadir == null) return null;
    const tersimpan = 'Ia sudah tercatat hadir. Catatan hadirnya tetap tersimpan';
    return d.status == StatusPendaftar.diterima ? '$tersimpan; bila ingin dihapus, lakukan dulu di langkah Absen sebelum melanjutkan.' : '$tersimpan.';
  }

  Future<void> _tolak(PendaftarProgram d, ProgramBimbel p) async {
    final akibat = d.status != StatusPendaftar.diterima
        ? '${d.nama} akan ditandai tidak diterima.'
        : '${d.nama} ${p.bimbel ? 'akan dikeluarkan dari ${d.peran == PeranProgram.peserta ? 'kelas dan peringkat' : 'slot penempatan'}' : 'tidak bisa lagi absen'} '
              'dan melihat status "tidak diterima" saat membuka portal (portal tidak mengirim email).';
    final ya = await konfirmasi(
      context,
      judul: 'Tolak ${d.nama}?',
      isi: [akibat, ?_kalimatHadir(d), penutupDialogTolak].join('\n\n'),
      ya: 'Tolak',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    await _putuskan(
      d,
      p,
      KeputusanPendaftar.tolak(d.uid, dariStatus: d.status),
      'Tolak',
      berhasil: '${d.nama} ditandai tidak diterima. Untuk melihatnya lagi, $petunjukFilterDitolak.',
    );
  }

  Future<void> _kembalikan(PendaftarProgram d, ProgramBimbel p) async {
    if (d.status == StatusPendaftar.diterima) {
      final ya = await konfirmasi(
        context,
        judul: 'Kembalikan ke menunggu?',
        isi: [
          !p.bimbel
              ? '${d.nama} tidak bisa absen sampai diterima lagi.'
              : d.peran == PeranProgram.peserta
              ? '${d.nama} kehilangan kelas dan aksesnya sampai diterima lagi.'
              : '${d.nama} dikeluarkan dari slot penempatan sampai diterima lagi.',
          ?_kalimatHadir(d),
        ].join('\n\n'),
        ya: 'Kembalikan',
        bahaya: true,
      );
      if (!ya || !mounted) return;
    }
    await _putuskan(d, p, KeputusanPendaftar.menunggu(d.uid, dariStatus: d.status), 'Kembalikan ke menunggu');
  }

  Future<void> _hapus(PendaftarProgram d, ProgramBimbel p) async {
    final soal = d.peran == PeranProgram.tentor
        ? 'Soalnya di bank soal yang masih draf atau perlu revisi ikut terhapus. Soal yang sudah diajukan atau disetujui dan materinya tetap ada tanpa namanya. '
        : '';
    final ya = await konfirmasiHapusPendaftar(
      context,
      judul: 'Hapus data ${d.nama}?',
      isi: p.bimbel
          ? 'Semua data ${d.nama} di program ini dihapus permanen: pendaftaran, foto, keanggotaan, absen, poin, dan sertifikat. ${soal}Ini tidak bisa dibatalkan.'
          : 'Semua data ${d.nama} di seminar ini dihapus permanen: pendaftaran beserta berkasnya, catatan hadir, jawaban formulir, dan sertifikat. Ini tidak bisa dibatalkan.',
    );
    if (!ya || !mounted) return;
    setState(() {
      _sibuk = true;
      _info = null;
    });
    final segarkanKesiapan = penyegarKesiapan(context, widget.programId);
    try {
      await ref.read(fungsiBimbelProvider).hapusPendaftar(widget.programId, d.uid);
      segarkanKesiapan();
      if (!mounted) return;
      final pesan = ScaffoldMessenger.of(context);
      tutupIsian();
      pesan
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Data ${d.nama} dihapus.'), behavior: SnackBarBehavior.floating));
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      if (galat.jawabanHilang) segarkanKesiapan();
      _kabar(galat.pesan, galat: true);
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<String?> _tulis(Future<void> Function() aksi, String berhasil) async {
    try {
      await aksi();
      _kabar(berhasil);
      return null;
    } catch (e) {
      return GalatBimbel.dari(e).pesan;
    }
  }

  Widget _keputusan(PendaftarProgram d, ProgramBimbel p, bool bacaSaja) {
    final aktif = !bacaSaja && !_sibuk;
    final peserta = d.peran == PeranProgram.peserta && p.bimbel && p.kelas.isNotEmpty;
    final kelasNilai = _uidKelas == d.uid ? _kelasPilihan : d.kelas;
    final tombol = <Widget>[
      if (d.status != StatusPendaftar.diterima)
        FilledButton.icon(onPressed: aktif ? () => _terima(d, p) : null, icon: const Icon(Icons.check), label: const Text('Terima')),
      if (d.status == StatusPendaftar.menunggu)
        FilledButton.tonalIcon(onPressed: aktif ? () => _terima(d, p, lanjut: true) : null, icon: const Icon(Icons.skip_next), label: const Text('Terima & berikutnya')),
      if (d.status != StatusPendaftar.menunggu)
        OutlinedButton.icon(onPressed: aktif ? () => _kembalikan(d, p) : null, icon: const Icon(Icons.undo), label: const Text('Kembalikan ke menunggu')),
      if (d.status != StatusPendaftar.ditolak)
        OutlinedButton.icon(
          onPressed: aktif ? () => _tolak(d, p) : null,
          style: OutlinedButton.styleFrom(foregroundColor: Warna.salah),
          icon: const Icon(Icons.close),
          label: const Text('Tolak'),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (bacaSaja)
          const Padding(
            padding: EdgeInsets.only(bottom: Jarak.s2),
            child: Spanduk(ikon: Icons.lock_outline, pesan: 'Program sudah selesai. Keputusan tidak bisa diubah lagi.'),
          ),
        if (peserta && d.status != StatusPendaftar.ditolak) ...[
          DropdownButtonFormField<String?>(
            style: Theme.of(context).textTheme.bodyLarge,
            key: ValueKey('kelas-${d.uid}-${d.kelas}'),
            initialValue: p.kelas.contains(kelasNilai) ? kelasNilai : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Kelas bimbel'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Belum dibagi')),
              for (final k in p.kelas) DropdownMenuItem<String?>(value: k, child: Text('Kelas $k')),
            ],
            onChanged: aktif
                ? (v) => setState(() {
                    _kelasPilihan = v;
                    _uidKelas = d.uid;
                  })
                : null,
          ),
          const SizedBox(height: Jarak.s2),
          // Tombolnya selalu ada, mati sampai kelasnya diganti. Bila baru muncul saat itu, tombol di bawahnya bergeser tepat saat menu
          // pilihannya menutup di atas dialog, dan Flutter membiarkan letak semantiknya yang lama: bagi pembaca layar, Kembalikan ke
          // menunggu menutupi Simpan kelas.
          if (d.status == StatusPendaftar.diterima)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(onPressed: aktif && kelasNilai != d.kelas ? () => _terima(d, p) : null, icon: const Icon(Icons.save_outlined), label: const Text('Simpan kelas')),
            ),
          const SizedBox(height: Jarak.s2),
        ],
        Wrap(spacing: Jarak.s2, runSpacing: Jarak.s2, children: tombol),
        if (_sibuk)
          const Padding(
            padding: EdgeInsets.only(top: Jarak.s3),
            child: Row(
              children: [
                SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: Jarak.s3),
                Flexible(child: Text('Memproses')),
              ],
            ),
          ),
      ],
    );
  }

  /// Kolom profil yang berubah sejak mendaftar (A-181). Tidak tampil selama memuat atau bila gagal dimuat.
  Widget? _profilTerbaru(PendaftarProgram d) {
    final p = ref.watch(profilTerbaruPendaftarProvider(d.uid)).value;
    if (p == null) return null;
    final b = bagianProfilTerbaru(d, p.isiProfil, emailTerbaru: p.email);
    return b == null ? null : _blokData(b, d);
  }

  Widget _blokData(BagianDetail b, PendaftarProgram d) => Padding(
    padding: const EdgeInsets.only(top: Jarak.s5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(b.judul, style: Theme.of(context).textTheme.titleSmall)),
        const SizedBox(height: Jarak.s2),
        for (final r in b.baris)
          Padding(
            padding: const EdgeInsets.only(bottom: Jarak.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.label, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600, color: Warna.teksRedup)),
                const SizedBox(height: 2),
                SelectableText(r.isi, semanticsLabel: r.isi, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teks)),
                if (r.berkas != null) ...[
                  const SizedBox(height: Jarak.s1),
                  TombolBerkasPendaftaran(programId: widget.programId, qid: r.berkas!, uid: d.uid, judul: r.label, pengirim: d.data.nama),
                ],
              ],
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final programAsync = ref.watch(programBimbelProvider(widget.programId));
    final aktifAsync = ref.watch(pendaftarProgramProvider(widget.programId));
    final program = programAsync.value;
    final dAktif = _cari(aktifAsync.value ?? const <PendaftarProgram>[], _uid);
    // Pendaftar yang baru ditolak keluar dari daftar aktif (kueri terpisah) dan masuk ke daftar ditolak, yang baru dimuat
    // saat dibutuhkan: dari saringan "Tidak diterima", atau tepat setelah admin menolak pendaftar di panel ini.
    final ditolakAsync = dAktif == null && aktifAsync.hasValue && !aktifAsync.hasError ? ref.watch(pendaftarDitolakProgramProvider(widget.programId)) : null;
    final dTermuat = dAktif ?? _cari(ditolakAsync?.value ?? const <PendaftarProgram>[], _uid);
    // Daftar yang mencapai batasnya tidak memuat semua orang: yang tidak ada di sana belum tentu dihapus, jadi dibaca langsung.
    final terpotong =
        (aktifAsync.value?.length ?? 0) >= Kontrak.kueriPendaftarAktif.limit || (ditolakAsync?.value?.length ?? 0) >= Kontrak.kueriPendaftarDitolak.limit;
    final kunciSatu = (programId: widget.programId, uid: _uid);
    final satuAsync = dTermuat == null && ditolakAsync?.value != null && terpotong ? ref.watch(satuPendaftarProvider(kunciSatu)) : null;
    final d = dTermuat ?? satuAsync?.value;
    final sempit = MediaQuery.sizeOf(context).width < 600;

    const judul = 'Detail pendaftar';
    Widget kerangka(Widget isi) => sempit
        ? Dialog.fullscreen(child: NamaDialog(judul: judul, child: LapisanDialog(tutup: _tutup, child: isi)))
        : Dialog(
            child: NamaDialog(
              judul: judul,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: isi),
            ),
          );

    if (program == null || d == null) {
      // Memuat dan galat dibedakan dari "tidak ditemukan": bacaan yang gagal bukan berarti datanya hilang.
      final Widget keadaan;
      if (aktifAsync.hasError) {
        keadaan = PesanGalat('Pendaftar belum bisa dimuat. ${GalatBimbel.dari(aktifAsync.error!).pesan}', ulangi: () => ref.invalidate(pendaftarProgramProvider(widget.programId)));
      } else if (!aktifAsync.hasValue || (ditolakAsync != null && !ditolakAsync.hasValue && !ditolakAsync.hasError)) {
        keadaan = const Memuat(pesan: 'Memuat pendaftar');
      } else if (ditolakAsync != null && ditolakAsync.hasError) {
        keadaan = PesanGalat(
          'Pendaftar yang tidak diterima belum bisa dimuat. ${GalatBimbel.dari(ditolakAsync.error!).pesan}',
          ulangi: () => ref.invalidate(pendaftarDitolakProgramProvider(widget.programId)),
        );
      } else if (satuAsync != null && satuAsync.hasError) {
        keadaan = PesanGalat('Pendaftar belum bisa dimuat. ${GalatBimbel.dari(satuAsync.error!).pesan}', ulangi: () => ref.invalidate(satuPendaftarProvider(kunciSatu)));
      } else if (satuAsync != null && !satuAsync.hasValue) {
        keadaan = const Memuat(pesan: 'Memuat pendaftar');
      } else if (programAsync.hasError) {
        keadaan = PesanGalat(GalatBimbel.dari(programAsync.error!).pesan, ulangi: () => ref.invalidate(programBimbelProvider(widget.programId)));
      } else if (!programAsync.hasValue) {
        keadaan = const Memuat(pesan: 'Memuat program');
      } else {
        keadaan = const Text('Pendaftar tidak ditemukan. Mungkin datanya sudah dihapus.');
      }
      return kerangka(
        Padding(
          padding: const EdgeInsets.all(Jarak.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              keadaan,
              const SizedBox(height: Jarak.s4),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tutup')),
            ],
          ),
        ),
      );
    }

    final bacaSaja = programBacaSaja(program);
    final dihapus = program.status == StatusProgram.dihapus;
    final bagian = bagianDetail(d, program);
    return PopScope(
      canPop: !_adaCatatanBelumDisimpan,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _tutup();
      },
      child: kerangka(
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Jarak.s5, Jarak.s3, Jarak.s2, Jarak.s2),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(d.nama.isEmpty ? '(tanpa nama)' : d.nama, style: Theme.of(context).textTheme.titleLarge, maxLines: 3, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  IconButton(tooltip: 'Tutup', constraints: const BoxConstraints(minWidth: 48, minHeight: 48), onPressed: _tutup, icon: const Icon(Icons.close)),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(Jarak.s5, Jarak.s4, Jarak.s5, Jarak.s6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: Jarak.s2,
                      runSpacing: Jarak.s2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChipStatusPendaftar(d.status),
                        Label(d.peran.label, warna: Warna.tintaTua),
                        if (d.kelas != null) Label('Kelas ${d.kelas}', warna: Warna.tintaTua),
                        if (d.hadir case final h?) Label('Hadir ${formatJam(h.waktu)}', nada: Nada.sukses),
                        if (d.dibuat != null) Text('Mendaftar ${formatTanggalSingkat(d.dibuat!)}', style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                    if (_info != null) ...[
                      const SizedBox(height: Jarak.s3),
                      Semantics(
                        liveRegion: true,
                        child: Spanduk(
                          ikon: _infoGalat ? Icons.error_outline : Icons.check_circle_outline,
                          nada: _infoGalat ? Nada.bahaya : Nada.sukses,
                          pesan: _info!,
                        ),
                      ),
                    ],
                    const SizedBox(height: Jarak.s4),
                    _keputusan(d, program, bacaSaja),
                    const SizedBox(height: Jarak.s5),
                    Semantics(header: true, child: Text('Foto', style: Theme.of(context).textTheme.titleSmall)),
                    const SizedBox(height: Jarak.s2),
                    FotoPendaftar(key: ValueKey('foto-${d.uid}'), programId: widget.programId, uid: d.uid, nama: d.nama, adaFoto: d.adaFoto),
                    ?_profilTerbaru(d),
                    for (final b in bagian) _blokData(b, d),
                    const SizedBox(height: Jarak.s6),
                    EditorCatatan(
                      key: ValueKey('catatan-admin-${d.uid}'),
                      pengendali: _catatanPendaftar,
                      judul: 'Catatan untuk pendaftar',
                      keterangan: program.bimbel
                          ? 'Terlihat oleh pendaftar di halaman programnya, dan di berandanya sampai ia mendapat kelas atau penempatan. '
                                'Portal tidak mengirim pemberitahuan, jadi kabari juga lewat WhatsApp.'
                          : 'Terlihat oleh pendaftar di halaman programnya. Portal tidak mengirim pemberitahuan, jadi kabari juga lewat WhatsApp.',
                      awal: d.catatanAdmin,
                      maks: Kontrak.batasCatatanAdminMaks,
                      aktif: !bacaSaja,
                      simpan: (teks) => _tulis(() => ref.read(repoBimbelProvider).tulisCatatanAdmin(widget.programId, d.uid, teks), 'Catatan untuk pendaftar disimpan.'),
                    ),
                    const SizedBox(height: Jarak.s6),
                    _catatanInternal(d, bacaSaja),
                    const SizedBox(height: Jarak.s6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: dihapus || _sibuk ? null : () => _hapus(d, program),
                        style: TextButton.styleFrom(foregroundColor: Warna.salah),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Hapus pendaftar'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _catatanInternal(PendaftarProgram d, bool bacaSaja) {
    final kunci = (programId: widget.programId, uid: d.uid);
    final catatan = ref.watch(catatanInternalPendaftarProvider(kunci));
    return catatan.when(
      loading: () => const Row(
        children: [
          SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: Jarak.s3),
          Flexible(child: Text('Memuat catatan internal')),
        ],
      ),
      error: (e, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Catatan internal belum bisa dimuat: ${GalatBimbel.dari(e).pesan}', style: const TextStyle(color: Warna.salah)),
          const SizedBox(height: Jarak.s2),
          OutlinedButton(onPressed: () => ref.invalidate(catatanInternalPendaftarProvider(kunci)), child: const Text('Coba lagi')),
        ],
      ),
      data: (c) => EditorCatatan(
        key: ValueKey('catatan-internal-${d.uid}'),
        pengendali: _catatanTim,
        judul: 'Catatan internal',
        keterangan: 'Hanya terlihat oleh admin. Pendaftar tidak bisa melihatnya.',
        awal: c?.teks ?? '',
        maks: Kontrak.batasCatatanInternalMaks,
        aktif: !bacaSaja,
        labelSimpan: 'Simpan catatan internal',
        simpan: (teks) => _tulis(() => ref.read(repoBimbelProvider).tulisCatatanInternal(widget.programId, d.uid, teks), 'Catatan internal disimpan.'),
      ),
    );
  }
}
