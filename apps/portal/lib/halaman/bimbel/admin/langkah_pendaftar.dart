import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show StatusPendaftar;
import '../../../layanan/bimbel/fungsi_bimbel.dart' show KeputusanPendaftar;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/sebutan_id.dart';
import '../../../util/sebut.dart';
import '../../../widget/bilah_aksi.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show BarisFilter;
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'jadwal/kesiapan_provider.dart' show penyegarKesiapan;
import 'pendaftar/baris_pendaftar.dart';
import 'pendaftar/chip_status.dart';
import 'pendaftar/panel_detail.dart';
import 'pendaftar/providers_pendaftar.dart';
import 'pendaftar/ringkasan_keputusan.dart';
import 'pendaftar/saring.dart';
import 'widget_program.dart' show KepalaLangkah, PermintaanBagian, programBacaSaja;

/// Langkah "Pendaftar": daftar pendaftar per peran dengan pencarian dan saringan, panel detail, keputusan tunggal dan massal,
/// pembagian kelas otomatis, dan ekspor CSV. Program seminar menampilkan satu daftar.
///
/// Pendaftar dibaca dua kueri terpisah (kontrak bagian 11). Daftar utama berisi pendaftar AKTIF (menunggu dan diterima; paling
/// banyak 3000), yang dihitung kuota. Pendaftar yang ditolak tidak dibatasi kuota dan bisa banyak, jadi hanya dimuat (paling
/// banyak 300) saat saringan "Tidak diterima" dibuka. Hasil yang memenuhi batas berarti sisanya tidak terbaca; spanduk memberi tahu.
class LangkahPendaftar extends ConsumerStatefulWidget {
  const LangkahPendaftar({super.key, required this.programId, this.bagian});

  final String programId;

  /// Satu pendaftar yang diminta dibuka, `{peran}/{uid}` (dari detail akun di menu Pengguna); null bila tidak ada.
  final PermintaanBagian? bagian;

  @override
  ConsumerState<LangkahPendaftar> createState() => _LangkahPendaftarState();
}

class _LangkahPendaftarState extends ConsumerState<LangkahPendaftar> {
  /// Lebar daftar pendaftar dan bilah aksinya.
  static const double _lebarIsi = 1000;

  final TextEditingController _cariCtl = TextEditingController();
  PeranProgram _peran = PeranProgram.peserta;
  StatusPendaftar? _status;
  String _kelas = kelasSemua;
  UrutanPendaftar _urutan = UrutanPendaftar.terlama;
  final Set<String> _dipilih = {};
  bool _sibuk = false;

  RingkasanKeputusan? _hasil;
  String? _kabar;
  bool _kabarGalat = false;

  /// Bilah aksi massal di layar.
  final GlobalKey _kunciMassal = GlobalKey(debugLabel: 'bilah-massal');

  /// Pendaftar yang panelnya dibuka sekali begitu daftarnya termuat (lihat [LangkahPendaftar.bagian]).
  String? _bukaUid;

  @override
  void initState() {
    super.initState();
    _terapkanBagian();
  }

  @override
  void didUpdateWidget(LangkahPendaftar lama) {
    super.didUpdateWidget(lama);
    if (widget.bagian?.nomor != lama.bagian?.nomor) _terapkanBagian();
  }

  /// Pilih tab peran pendaftar yang ditunjuk alamat dan siapkan panelnya. Bentuk atau peran yang tidak dikenal diabaikan.
  void _terapkanBagian() {
    final bagian = widget.bagian?.bagian ?? '';
    for (final r in PeranProgram.values) {
      final awal = '${r.nilai}/';
      if (!bagian.startsWith(awal) || bagian.length == awal.length) continue;
      if (r != _peran) _gantiPeran(r);
      _bukaUid = bagian.substring(awal.length);
    }
  }

  @override
  void dispose() {
    _cariCtl.dispose();
    super.dispose();
  }

  /// Pesan di atas bilah aksi massal, supaya tombolnya tetap bisa ditekan. Ditampilkan sesudah frame: pilihan yang baru berubah
  /// memunculkan atau menghilangkan bilahnya dulu.
  void _pesan(String teks, {bool galat = false}) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) tampilkanPesan(context, teks, galat: galat, diAtas: _kunciMassal.currentContext?.size?.height ?? 0);
      })
      ..ensureVisualUpdate();
  }

  void _pilihPeran(PeranProgram p) {
    if (p != _peran) setState(() => _gantiPeran(p));
  }

  void _gantiPeran(PeranProgram p) {
    _peran = p;
    _kelas = kelasSemua;
    _dipilih.clear();
    _hasil = null;
    _kabar = null;
  }

  /// Ubah filter status atau kelas. Pilihannya dikosongkan seperti saat mengganti peran (A-212): centang yang di luar filter tidak
  /// ikut diproses, jadi tidak boleh memakan batasnya diam-diam. Pencarian tidak mengosongkannya (A-213): orang dari beberapa
  /// pencarian bisa dikumpulkan, dan bilahnya menyebut berapa yang sedang tidak tampil.
  void _saring(VoidCallback ubah) => setState(() {
    ubah();
    _dipilih.clear();
  });

  /// Bilah aksi massal akan muncul di dasar layar: tutup pesan yang sedang tampil di sana. Letak pesan ditentukan saat ditampilkan,
  /// jadi pesan hasil keputusan tadi menutupi tombolnya.
  void _tutupPesanDiDasar() {
    if (_kunciMassal.currentContext == null) ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  /// Centang atau lepas satu orang. [bisaDipilih] = semua yang lolos filter, juga yang sedang tidak tampil karena pencarian.
  void _ubahPilihan(String uid, List<PendaftarProgram> bisaDipilih) {
    if (_dipilih.contains(uid)) {
      setState(() => _dipilih.remove(uid));
      return;
    }
    // Yang sudah keluar dari daftar (mis. baru diputuskan admin lain) tidak ikut diproses, jadi tidak memakan batasnya.
    _dipilih.retainAll({for (final d in bisaDipilih) d.uid});
    if (_dipilih.length >= Kontrak.batasPutuskanMaks) {
      _pesan('Paling banyak ${Kontrak.batasPutuskanMaks} pendaftar sekali proses.', galat: true);
      return;
    }
    _tutupPesanDiDasar();
    setState(() => _dipilih.add(uid));
  }

  /// Centang ([semua]) atau lepas semua yang tampil di [daftar]. Pilihan yang sedang tidak tampil karena pencarian tidak berubah.
  void _pilihSemua(List<PendaftarProgram> daftar, List<PendaftarProgram> bisaDipilih, bool semua) {
    final tampil = [for (final d in daftar) d.uid];
    if (!semua) {
      setState(() => _dipilih.removeAll(tampil));
      return;
    }
    _tutupPesanDiDasar();
    _dipilih.retainAll({for (final d in bisaDipilih) d.uid});
    final baru = [for (final uid in tampil) if (!_dipilih.contains(uid)) uid];
    final masuk = baru.take(Kontrak.batasPutuskanMaks - _dipilih.length).toList();
    setState(() => _dipilih.addAll(masuk));
    if (baru.length > masuk.length) {
      _pesan('Batas sekali proses ${Kontrak.batasPutuskanMaks} pendaftar, jadi ${baru.length - masuk.length} yang tampil tidak ikut dipilih.');
    }
  }

  /// Untuk dialog keputusan massal: orang yang dipilih di pencarian sebelumnya ikut diproses.
  static String? _kalimatTidakTampil(int tidakTampil, int dipilih) => tidakTampil == 0 ? null : '$tidakTampil dari $dipilih yang dipilih tidak tampil di pencarian ini.';

  String _nama(List<PendaftarProgram> semua, String uid) {
    for (final d in semua) {
      if (d.uid == uid) return d.nama.isEmpty ? uid : d.nama;
    }
    return uid;
  }

  /// Kirim [keputusan] sekaligus dan tampilkan hasil per orang. Galat satu orang tidak membatalkan yang lain.
  Future<void> _kirim(String aksi, List<PendaftarProgram> semua, List<KeputusanPendaftar> keputusan) async {
    setState(() {
      _sibuk = true;
      _hasil = null;
      _kabar = null;
    });
    final segarkanKesiapan = penyegarKesiapan(context, widget.programId);
    try {
      final hasil = await ref.read(fungsiBimbelProvider).putuskan(widget.programId, keputusan);
      final r = ringkasKeputusan(aksi, hasil, [for (final k in keputusan) k.uid], (u) => _nama(semua, u));
      if (r.berhasil > 0) segarkanKesiapan();
      if (!mounted) return;
      setState(() {
        _hasil = r;
        _dipilih
          ..clear()
          ..addAll(r.uidGalat);
      });
      _pesan(r.kalimat, galat: !r.semuaBerhasil);
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      if (galat.jawabanHilang) segarkanKesiapan();
      if (!mounted) return;
      setState(() {
        _kabar = galat.pesan;
        _kabarGalat = true;
      });
      _pesan(galat.pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _terimaMassal(ProgramBimbel p, List<PendaftarProgram> semua, List<PendaftarProgram> terpilih, int tidakTampil) async {
    final sasaran = [for (final d in terpilih) if (d.status != StatusPendaftar.diterima) d];
    if (sasaran.isEmpty) {
      _pesan('Semua yang dipilih sudah diterima.');
      return;
    }
    final dilewati = terpilih.length - sasaran.length;
    final dariDitolak = sasaran.where((d) => d.status == StatusPendaftar.ditolak).length;
    final ya = await konfirmasi(
      context,
      judul: 'Terima ${sasaran.length} pendaftar?',
      isi: [
        'Mereka akan ${p.bimbel ? 'menjadi anggota program' : 'terdaftar sebagai peserta'} dan melihat statusnya saat membuka portal (portal tidak mengirim email).',
        ?_kalimatTidakTampil(tidakTampil, terpilih.length),
        if (dilewati > 0) '$dilewati dari ${terpilih.length} yang dipilih sudah diterima dan dilewati.',
        if (dariDitolak > 0) 'Kuota ikut diperiksa untuk $dariDitolak orang yang sebelumnya ditolak.',
      ].join('\n\n'),
      ya: 'Terima',
    );
    if (!ya || !mounted) return;
    await _kirim('Terima', semua, [for (final d in sasaran) KeputusanPendaftar.terima(d.uid, dariStatus: d.status)]);
  }

  Future<void> _tolakMassal(ProgramBimbel p, List<PendaftarProgram> semua, List<PendaftarProgram> terpilih, int tidakTampil) async {
    final sasaran = [for (final d in terpilih) if (d.status != StatusPendaftar.ditolak) d];
    if (sasaran.isEmpty) {
      _pesan('Semua yang dipilih sudah ditolak.');
      return;
    }
    // Yang sudah diterima kehilangan sesuatu, jadi disebut namanya: admin yang salah centang masih bisa membatalkan.
    const maksNama = 5;
    final diterima = [for (final d in sasaran) if (d.status == StatusPendaftar.diterima) d.nama.isEmpty ? '(tanpa nama)' : d.nama];
    final nama = sebutDaftar([...diterima.take(maksNama), if (diterima.length > maksNama) '${diterima.length - maksNama} lainnya']);
    final hadir = sasaran.where((d) => d.hadir != null).length;
    final dilewati = terpilih.length - sasaran.length;
    final ya = await konfirmasi(
      context,
      judul: 'Tolak ${sasaran.length} pendaftar?',
      isi: [
        ?_kalimatTidakTampil(tidakTampil, terpilih.length),
        if (diterima.isNotEmpty)
          '${diterima.length} di antaranya sudah diterima dan ${p.bimbel ? 'akan dikeluarkan dari kelas, peringkat, atau slot penempatan' : 'tidak bisa lagi absen'}: $nama.',
        if (hadir > 0) '$hadir di antaranya sudah tercatat hadir; catatan hadirnya tetap tersimpan.',
        if (dilewati > 0) '$dilewati dari ${terpilih.length} yang dipilih sudah ditolak dan dilewati.',
        penutupDialogTolak,
      ].join('\n\n'),
      ya: 'Tolak',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    await _kirim('Tolak', semua, [for (final d in sasaran) KeputusanPendaftar.tolak(d.uid, dariStatus: d.status)]);
  }

  Future<void> _kelasMassal(ProgramBimbel p, List<PendaftarProgram> semua, List<PendaftarProgram> terpilih, int tidakTampil) async {
    final sasaran = [for (final d in terpilih) if (d.status == StatusPendaftar.diterima && d.peran == PeranProgram.peserta) d];
    if (sasaran.isEmpty) {
      _pesan('Kelas hanya bisa ditentukan untuk peserta yang sudah diterima.', galat: true);
      return;
    }
    final berkelas = sasaran.where((d) => !belumBerkelas(d, p.kelas)).length;
    final dilewati = terpilih.length - sasaran.length;
    int isiKelas(String k) => semua.where((d) => d.peran == PeranProgram.peserta && d.status == StatusPendaftar.diterima && d.kelas == k).length;
    final kelas = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        constraints: batasDialog,
        scrollable: true,
        title: Text('Tentukan kelas untuk ${sasaran.length} peserta'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_kalimatTidakTampil(tidakTampil, terpilih.length) case final kalimat?) ...[Text(kalimat), const SizedBox(height: Jarak.s3)],
            if (berkelas > 0) ...[Text('$berkelas di antaranya sudah punya kelas. Memilih kelas lain akan memindahkannya.'), const SizedBox(height: Jarak.s3)],
            if (dilewati > 0) ...[Text('$dilewati pilihan lain dilewati karena belum diterima.'), const SizedBox(height: Jarak.s3)],
            for (final k in p.kelas)
              Padding(
                padding: const EdgeInsets.only(bottom: Jarak.s2),
                child: OutlinedButton(key: ValueKey('kelas-massal-$k'), onPressed: () => Navigator.pop(context, k), child: Text('Kelas $k · ${isiKelas(k)} peserta')),
              ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal'))],
      ),
    );
    if (kelas == null || !mounted) return;
    // Kelasnya bisa berubah selagi dialog terbuka (mis. admin lain membagi kelas), jadi dipakai yang terbaru.
    final terbaru = {for (final d in ref.read(pendaftarProgramProvider(widget.programId)).value ?? semua) d.uid: d};
    // Yang sudah di kelas itu tidak dikirim. Yang pindah dari kelas lain dikonfirmasi: pembagian lamanya tidak tersimpan.
    final kirim = [for (final d in sasaran) if ((terbaru[d.uid] ?? d) case final kini when kini.kelas != kelas) kini];
    if (kirim.isEmpty) {
      _pesan('Semua peserta yang dipilih sudah di Kelas $kelas.');
      return;
    }
    final pindah = [for (final d in kirim) if (!belumBerkelas(d, p.kelas)) d];
    if (pindah.isNotEmpty) {
      final baru = kirim.length - pindah.length;
      final asal = [
        for (final k in p.kelas)
          if (pindah.where((d) => d.kelas == k).length case final n when n > 0) '$n dari Kelas $k',
      ];
      final ya = await konfirmasi(
        context,
        judul: 'Pindahkan ${pindah.length} peserta ke Kelas $kelas?',
        isi: [
          '${sebutDaftar(asal)} akan pindah ke Kelas $kelas. Pembagian kelas sebelumnya tidak bisa dikembalikan otomatis.',
          if (baru > 0) '$baru peserta yang belum punya kelas ikut masuk ke Kelas $kelas. Untuk mengisi yang belum punya kelas saja, tekan Batal lalu pakai filter Kelas: Belum dibagi.',
        ].join('\n\n'),
        ya: 'Pindahkan',
        bahaya: true,
      );
      if (!ya || !mounted) return;
    }
    // Status yang dilihat saat dialognya dibuka: yang sudah dikeluarkan admin lain sesudah itu tidak diterima kembali (A-212).
    await _kirim('Tentukan kelas', semua, [for (final d in kirim) KeputusanPendaftar.terima(d.uid, kelas: kelas, dariStatus: StatusPendaftar.diterima)]);
  }

  Future<void> _bagiKelas(ProgramBimbel p, List<PendaftarProgram> semua) async {
    if (p.kelas.isEmpty) {
      _pesan('Tambahkan kelas di langkah Struktur terlebih dahulu.', galat: true);
      return;
    }
    final belum = [for (final d in semua) if (d.peran == PeranProgram.peserta && d.status == StatusPendaftar.diterima && belumBerkelas(d, p.kelas)) d];
    if (belum.isEmpty) {
      _pesan('Semua peserta yang diterima sudah punya kelas.');
      return;
    }
    final ya = await konfirmasi(
      context,
      judul: 'Bagi ${belum.length} peserta ke kelas?',
      isi:
          'Peserta diterima yang belum punya kelas dibagi seimbang ke Kelas ${p.kelas.join(', ')} menurut urutan mendaftar. '
          'Setelah itu kelas tiap peserta tetap bisa diubah satu per satu.',
      ya: 'Bagi kelas',
    );
    if (!ya || !mounted) return;
    setState(() {
      _sibuk = true;
      _hasil = null;
      _kabar = null;
    });
    final segarkanKesiapan = penyegarKesiapan(context, widget.programId);
    try {
      final dibagi = await ref.read(fungsiBimbelProvider).bagiKelas(widget.programId);
      segarkanKesiapan();
      if (!mounted) return;
      final pesan = dibagi == 0 ? 'Tidak ada peserta yang perlu dibagi.' : '$dibagi peserta dibagi ke kelas.';
      setState(() {
        _kabar = pesan;
        _kabarGalat = false;
      });
      _pesan(pesan);
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      if (galat.jawabanHilang) segarkanKesiapan();
      if (!mounted) return;
      setState(() {
        _kabar = galat.pesan;
        _kabarGalat = true;
      });
      _pesan(galat.pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _unduh(ProgramBimbel p, List<PendaftarProgram> daftar) async {
    try {
      final peran = p.bimbel ? _peran : PeranProgram.peserta;
      await ref.read(unduhTeksProvider)(namaBerkasCsv(p.judul, p.bimbel ? peran.label : null), csvPendaftar(daftar, program: p, peran: peran), mime: 'text/csv');
      if (mounted) _pesan('Berkas CSV diunduh (${daftar.length} baris).');
    } catch (_) {
      if (mounted) _pesan('Berkas CSV belum bisa diunduh di perangkat ini. Coba lewat browser.', galat: true);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  Widget _kolom(Widget anak) => Lebar(maks: _lebarIsi, padding: EdgeInsets.symmetric(horizontal: Jarak.tepi(context)), child: anak);

  /// Tab peran dengan jumlah pendaftar aktifnya, jadi angkanya sama di semua filter.
  Widget _tab(List<PendaftarProgram> aktif) {
    return Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      children: [
        for (final r in PeranProgram.values)
          ChoiceChip(
            key: ValueKey('tab-peran-${r.nilai}'),
            label: Text('${r.label} (${aktif.where((d) => d.peran == r).length})'),
            selected: r == _peran,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            onSelected: (_) => _pilihPeran(r),
          ),
      ],
    );
  }

  /// Hitungan peran yang sedang dibuka, dari pendaftar aktif saja: angkanya sama di semua filter (A-212). Jumlah "tidak diterima"
  /// berdiri sendiri dan hanya tampil bila daftarnya sudah dimuat (sebanyak batas berarti "N+"); selain itu jumlahnya tidak
  /// diketahui, bukan nol.
  Widget _hitungan(ProgramBimbel p, _Bacaan bacaan) {
    bool peranIni(PendaftarProgram d) => !p.bimbel || d.peran == _peran;
    final h = hitungPendaftar(bacaan.aktif.where(peranIni));
    final ditolak = bacaan.daftarDitolak.where(peranIni).length;
    final kuota = p.aturan(_peran).kuota;
    final penuh = kuota > 0 && h.terpakai >= kuota;
    final tanpaKuota = p.bimbel ? 'Kuota belum diatur' : 'Tanpa batas kuota';
    return Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Label('${h.total} pendaftar', warna: Warna.tintaTua),
        Label('${h.menunggu} menunggu', nada: Nada.peringatan),
        Label('${h.diterima} diterima', nada: Nada.sukses),
        if (bacaan.ditolakDimuat) Label('$ditolak${bacaan.ditolakTerpotong ? '+' : ''} tidak diterima', nada: Nada.bahaya),
        Semantics(
          label: kuota > 0 ? 'Kuota terpakai ${h.terpakai} dari $kuota, dihitung dari diterima ditambah menunggu' : tanpaKuota,
          child: ExcludeSemantics(child: Label(kuota > 0 ? 'Kuota ${h.terpakai}/$kuota' : tanpaKuota, warna: Warna.tintaTua)),
        ),
        if (penuh) const Label('Kuota penuh', nada: Nada.bahaya),
      ],
    );
  }

  /// Nilai filter, selalu satu baris: yang tidak muat berakhir elipsis, bukan kata yang hilang.
  static Widget _satuBaris(String teks) => Text(teks, maxLines: 1, overflow: TextOverflow.ellipsis);

  Widget _saringan(ProgramBimbel p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _cariCtl,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Cari nama, email, sekolah, atau kampus'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Jarak.s3),
        BarisFilter(
          // "Menunggu dan diterima" butuh kolom selebar ini; kolom bawaan memotongnya di layar tablet (A-212).
          lebarMin: 250,
          anak: [
            DropdownButtonFormField<StatusPendaftar?>(
              style: Theme.of(context).textTheme.bodyLarge,
              key: const ValueKey('saring-status'),
              initialValue: _status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Status'),
              items: [
                // Tanpa saringan = pendaftar aktif. Yang tidak diterima dibaca terpisah, hanya saat dipilih di sini.
                DropdownMenuItem<StatusPendaftar?>(value: null, child: _satuBaris('Menunggu dan diterima')),
                for (final s in StatusPendaftar.values) DropdownMenuItem<StatusPendaftar?>(value: s, child: _satuBaris(teksStatusPendaftar(s))),
              ],
              onChanged: (v) => _saring(() => _status = v),
            ),
            if (p.bimbel && _peran == PeranProgram.peserta)
              DropdownButtonFormField<String>(
                style: Theme.of(context).textTheme.bodyLarge,
                key: const ValueKey('saring-kelas'),
                initialValue: _kelas,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Kelas'),
                items: [
                  DropdownMenuItem(value: kelasSemua, child: _satuBaris('Semua kelas')),
                  DropdownMenuItem(value: kelasBelumDibagi, child: _satuBaris('Belum dibagi')),
                  for (final k in p.kelas) DropdownMenuItem(value: k, child: _satuBaris('Kelas $k')),
                ],
                onChanged: (v) => _saring(() => _kelas = v ?? kelasSemua),
              ),
            DropdownButtonFormField<UrutanPendaftar>(
              style: Theme.of(context).textTheme.bodyLarge,
              key: const ValueKey('saring-urutan'),
              initialValue: _urutan,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Urutan'),
              items: [for (final u in UrutanPendaftar.values) DropdownMenuItem(value: u, child: _satuBaris(u.label))],
              onChanged: (v) => setState(() => _urutan = v ?? UrutanPendaftar.terlama),
            ),
          ],
        ),
      ],
    );
  }

  Widget _spandukHasil(ProgramBimbel p, List<PendaftarProgram> bisaDipilih) {
    final r = _hasil;
    if (r == null && _kabar == null) return const SizedBox.shrink();
    final tutup = TextButton(
      onPressed: () => setState(() {
        _hasil = null;
        _kabar = null;
      }),
      child: const Text('Tutup'),
    );
    if (r == null) {
      return Semantics(
        liveRegion: true,
        child: Spanduk(ikon: _kabarGalat ? Icons.error_outline : Icons.check_circle_outline, nada: _kabarGalat ? Nada.bahaya : Nada.sukses, pesan: _kabar!, aksi: tutup),
      );
    }
    const batas = 20;
    // Pilihannya hilang begitu admin mengganti filter atau mengosongkannya.
    final gagal = r.uidGalat.toSet();
    final masihTerpilih = bisaDipilih.any((d) => gagal.contains(d.uid) && _dipilih.contains(d.uid));
    final baris = <String>[
      r.kalimat,
      for (final g in r.galat.take(batas)) '• ${g.nama}: ${pesanRamah(g.pesan, p)}',
      if (r.galat.length > batas) '… dan ${r.galat.length - batas} lainnya.',
      for (final g in r.peringatan.take(batas)) '• Catatan untuk ${g.nama}: ${pesanRamah(g.pesan, p)}',
    ];
    return Semantics(
      liveRegion: true,
      child: Spanduk(
        key: const ValueKey('hasil-massal'),
        ikon: r.semuaBerhasil ? Icons.check_circle_outline : Icons.warning_amber_rounded,
        nada: r.semuaBerhasil ? Nada.sukses : Nada.peringatan,
        pesan: baris.join('\n'),
        aksi: !masihTerpilih ? tutup : Wrap(spacing: Jarak.s2, crossAxisAlignment: WrapCrossAlignment.center, children: [const Text('Yang gagal tetap terpilih supaya bisa dicoba lagi.'), tutup]),
      ),
    );
  }

  /// Centang "Pilih semua yang tampil". Aksinya ada di [_bilahMassal].
  Widget _pilihSemuaBaris(List<PendaftarProgram> daftar, List<PendaftarProgram> bisaDipilih, bool bacaSaja) {
    final semuaTerpilih = daftar.isNotEmpty && daftar.every((d) => _dipilih.contains(d.uid));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!bacaSaja && daftar.isNotEmpty)
          Semantics(
            container: true,
            checked: semuaTerpilih,
            label: 'Pilih semua yang tampil',
            child: InkWell(
              key: const ValueKey('pilih-semua'),
              onTap: _sibuk ? null : () => _pilihSemua(daftar, bisaDipilih, !semuaTerpilih),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    ExcludeSemantics(child: IgnorePointer(child: Checkbox(value: semuaTerpilih, onChanged: (_) {}))),
                    const Expanded(child: ExcludeSemantics(child: Text('Pilih semua yang tampil'))),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Aksi untuk baris yang dipilih, menempel di bawah daftar supaya tetap terjangkau saat daftar panjang digulir. [tidakTampil] =
  /// yang dipilih di pencarian sebelumnya; mereka ikut diproses, jadi jumlahnya disebut.
  Widget _bilahMassal(ProgramBimbel p, List<PendaftarProgram> semua, List<PendaftarProgram> terpilih, int tidakTampil) {
    final aktif = !_sibuk;
    return BilahAksi(
      key: const ValueKey('batang-massal'),
      maks: _lebarIsi,
      sibuk: _sibuk,
      keterangan: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.checklist, size: 20, color: Warna.tinta700),
          const SizedBox(width: Jarak.s2),
          Flexible(child: Text('${terpilih.length} dipilih${tidakTampil == 0 ? '' : ', $tidakTampil tidak tampil'}', style: Theme.of(context).textTheme.titleSmall)),
        ],
      ),
      aksi: [
        TextButton(onPressed: _sibuk ? null : () => setState(_dipilih.clear), child: const Text('Kosongkan pilihan')),
        if (p.bimbel && _peran == PeranProgram.peserta)
          OutlinedButton.icon(onPressed: aktif ? () => _kelasMassal(p, semua, terpilih, tidakTampil) : null, icon: const Icon(Icons.class_outlined), label: const Text('Tentukan kelas')),
        OutlinedButton.icon(
          onPressed: aktif ? () => _tolakMassal(p, semua, terpilih, tidakTampil) : null,
          style: OutlinedButton.styleFrom(foregroundColor: Warna.salah),
          icon: const Icon(Icons.close),
          label: const Text('Tolak'),
        ),
        FilledButton.icon(onPressed: aktif ? () => _terimaMassal(p, semua, terpilih, tidakTampil) : null, icon: const Icon(Icons.check), label: const Text('Terima')),
      ],
    );
  }

  Widget _kepala(ProgramBimbel p, _Bacaan bacaan, List<PendaftarProgram> peranIni, List<PendaftarProgram> daftar, List<PendaftarProgram> bisaDipilih, bool bacaSaja) {
    final aktif = !bacaSaja && !_sibuk;
    final peserta = p.bimbel && _peran == PeranProgram.peserta;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: Jarak.tepi(context)),
        KepalaLangkah(
          judul: 'Pendaftar',
          keterangan: p.bimbel ? 'Pilih peran, baca pendaftarnya, lalu terima atau tolak. Ketuk satu baris untuk melihat semua datanya.' : 'Ketuk satu baris untuk melihat semua datanya, lalu terima atau tolak.',
        ),
        if (bacaSaja) ...[
          const Spanduk(ikon: Icons.lock_outline, pesan: 'Program ini sudah selesai. Daftar pendaftar hanya bisa dibaca, keputusan tidak bisa diubah lagi.'),
          const SizedBox(height: Jarak.s3),
        ],
        if (bacaan.aktifTerpotong) ...[
          Spanduk(
            key: const ValueKey('terpotong-aktif'),
            ikon: Icons.warning_amber_rounded,
            nada: Nada.peringatan,
            pesan: pesanPendaftarTerpotong,
          ),
          const SizedBox(height: Jarak.s3),
        ],
        if (bacaan.ditolakTerpotong) ...[
          Spanduk(
            key: const ValueKey('terpotong-ditolak'),
            ikon: Icons.warning_amber_rounded,
            nada: Nada.peringatan,
            pesan: 'Lebih dari ${Kontrak.kueriPendaftarDitolak.limit} pendaftar tidak diterima. Sebagian tidak tampil di sini, tidak menurut urutan daftar.',
          ),
          const SizedBox(height: Jarak.s3),
        ],
        if (p.bimbel) ...[const SizedBox(height: Jarak.s1), _tab(bacaan.aktif), const SizedBox(height: Jarak.s4)],
        _hitungan(p, bacaan),
        if (_status != StatusPendaftar.ditolak) ...[
          const SizedBox(height: Jarak.s2),
          Text('Pendaftar yang ditolak tidak dihitung di sini. Untuk melihatnya, $petunjukFilterDitolak.', style: Theme.of(context).textTheme.bodySmall),
        ],
        const SizedBox(height: Jarak.s4),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            if (peserta)
              OutlinedButton.icon(onPressed: aktif ? () => _bagiKelas(p, bacaan.aktif) : null, icon: const Icon(Icons.call_split), label: const Text('Bagi kelas otomatis')),
            OutlinedButton.icon(onPressed: daftar.isEmpty ? null : () => _unduh(p, daftar), icon: const Icon(Icons.download), label: Text('Unduh CSV (${daftar.length})')),
          ],
        ),
        const SizedBox(height: Jarak.s2),
        Text('CSV berisi data saat mendaftar. Untuk nama dan nomor WhatsApp terbaru, pakai Ekspor di menu Pengguna.', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: Jarak.s5),
        _saringan(p),
        const SizedBox(height: Jarak.s3),
        if (_sibuk)
          const Padding(
            padding: EdgeInsets.only(bottom: Jarak.s3),
            child: Row(
              children: [
                SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: Jarak.s3),
                Flexible(child: Text('Memproses')),
              ],
            ),
          ),
        _spandukHasil(p, bisaDipilih),
        _pilihSemuaBaris(daftar, bisaDipilih, bacaSaja),
        const SizedBox(height: Jarak.s2),
        Text('Menampilkan ${daftar.length} dari ${peranIni.length} pendaftar.', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: Jarak.s2),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programBimbelProvider(widget.programId));
    final pendaftar = ref.watch(pendaftarProgramProvider(widget.programId));
    // Pendaftar ditolak dibaca terpisah dan hanya dimuat selama saringan "Tidak diterima" dibuka.
    final ditolak = _status == StatusPendaftar.ditolak ? ref.watch(pendaftarDitolakProgramProvider(widget.programId)) : null;
    return program.when(
      loading: () => const Memuat(pesan: 'Memuat program'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(widget.programId))),
      data: (p) {
        if (p == null) return const PesanGalat('Program tidak ditemukan.');
        return pendaftar.when(
          loading: () => const Memuat(pesan: 'Memuat pendaftar'),
          error: (e, _) => PesanGalat('Pendaftar belum bisa dimuat. ${GalatBimbel.dari(e).pesan}', ulangi: () => ref.invalidate(pendaftarProgramProvider(widget.programId))),
          data: (aktif) => _isi(p, _Bacaan(aktif: aktif, ditolak: ditolak)),
        );
      },
    );
  }

  Widget _isi(ProgramBimbel p, _Bacaan bacaan) {
    final bacaSaja = programBacaSaja(p);
    // Daftar yang disaring dan ditampilkan: pendaftar aktif, atau yang ditolak bila saringan "Tidak diterima" dibuka.
    final sumber = bacaan.sumber;
    final peranIni = [for (final d in sumber) if (!p.bimbel || d.peran == _peran) d];
    List<PendaftarProgram> saring(String cari) => saringPendaftar(
      sumber,
      peran: p.bimbel ? _peran : null,
      status: _status,
      kelas: p.bimbel && _peran == PeranProgram.peserta ? _kelas : kelasSemua,
      kelasProgram: p.kelas,
      cari: cari,
      urutan: _urutan,
    );
    final daftar = saring(_cariCtl.text);
    // Pilihan bertahan selama mencari, jadi yang sedang tidak tampil tetap ikut dihitung dan diproses.
    final bisaDipilih = _dipilih.isEmpty || _cariCtl.text.trim().isEmpty ? daftar : saring('');
    final urutanUid = [for (final d in daftar) d.uid];
    if (_bukaUid case final uid?) {
      _bukaUid = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) bukaPanelDetail(context, programId: widget.programId, uid: uid, urutan: urutanUid);
      });
    }
    final tampilKelas = p.bimbel && _peran == PeranProgram.peserta;
    final ditolakDibuka = _status == StatusPendaftar.ditolak;
    final terpilih = bacaSaja ? const <PendaftarProgram>[] : [for (final d in bisaDipilih) if (_dipilih.contains(d.uid)) d];
    final tidakTampil = terpilih.length - daftar.where((d) => _dipilih.contains(d.uid)).length;
    final isi = ListView.builder(
      padding: const EdgeInsets.only(bottom: Jarak.s8),
      itemCount: 2 + daftar.length,
      itemBuilder: (context, i) {
        if (i == 0) return _kolom(_kepala(p, bacaan, peranIni, daftar, bisaDipilih, bacaSaja));
        if (i == 1) {
          // Daftar ditolak belum bisa tampil: dibedakan dari "tidak ada" (memuat, atau galat dengan Coba lagi).
          final ganti = bacaan.gantiDaftar(
            ulangi: () => ref.invalidate(pendaftarDitolakProgramProvider(widget.programId)),
            pesanGalat: (e) => 'Pendaftar yang tidak diterima belum bisa dimuat. ${GalatBimbel.dari(e).pesan}',
          );
          if (ganti != null) return _kolom(ganti);
          if (daftar.isNotEmpty) return const SizedBox.shrink();
          return _kolom(
            peranIni.isEmpty
                ? Kosong(
                    ikon: Icons.groups_outlined,
                    judul: ditolakDibuka ? 'Tidak ada yang tidak diterima' : 'Belum ada pendaftar',
                    pesan: ditolakDibuka
                        ? 'Pendaftar yang ditolak muncul di sini.'
                        : (p.bimbel ? 'Pendaftar ${_peran.label.toLowerCase()} muncul di sini setelah mereka mendaftar lewat portal.' : 'Pendaftar muncul di sini setelah siswa mendaftar lewat portal.'),
                  )
                : Kosong(
                    ikon: Icons.search_off,
                    judul: 'Tidak ada yang cocok',
                    pesan: _cariCtl.text.trim().isEmpty
                        ? 'Ubah kata kunci atau filter untuk melihat pendaftar lain.'
                        : 'Ubah kata kunci atau filter. Daftar ini memakai nama saat mendaftar; yang sudah ganti nama bisa dicari di menu Pengguna.',
                  ),
          );
        }
        final d = daftar[i - 2];
        return _kolom(
          BarisPendaftar(
            key: ValueKey('baris-${d.uid}'),
            pendaftar: d,
            dipilih: _dipilih.contains(d.uid),
            bisaPilih: !bacaSaja && !_sibuk,
            tampilKelas: tampilKelas,
            padaPilih: () => _ubahPilihan(d.uid, bisaDipilih),
            padaBuka: () => bukaPanelDetail(context, programId: widget.programId, uid: d.uid, urutan: urutanUid),
          ),
        );
      },
    );
    return Column(
      children: [
        Expanded(child: isi),
        if (terpilih.isNotEmpty) KeyedSubtree(key: _kunciMassal, child: _bilahMassal(p, bacaan.dibaca, terpilih, tidakTampil)),
      ],
    );
  }
}

/// Hasil pembacaan pendaftar untuk satu pembangunan layar: pendaftar aktif dan, selama saringan "Tidak diterima" dibuka,
/// keadaan pembacaan pendaftar ditolak.
class _Bacaan {
  const _Bacaan({required this.aktif, this.ditolak});

  /// Pendaftar aktif (menunggu dan diterima).
  final List<PendaftarProgram> aktif;

  /// Keadaan pembacaan pendaftar ditolak; null bila saringan "Tidak diterima" tidak dibuka.
  final AsyncValue<List<PendaftarProgram>>? ditolak;

  /// Daftar ditolak sudah termuat tanpa galat.
  bool get ditolakDimuat => ditolak != null && ditolak!.hasValue && !ditolak!.hasError;

  /// Pendaftar ditolak yang sudah termuat; kosong bila belum.
  List<PendaftarProgram> get daftarDitolak => ditolakDimuat ? ditolak!.requireValue : const <PendaftarProgram>[];

  /// Semua pendaftar yang termuat, aktif dan ditolak: dasar nama pada hasil keputusan.
  List<PendaftarProgram> get dibaca => [...aktif, ...daftarDitolak];

  /// Daftar yang disaring dan ditampilkan: pendaftar aktif, atau yang ditolak bila saringan "Tidak diterima" dibuka.
  List<PendaftarProgram> get sumber => ditolak != null ? daftarDitolak : aktif;

  /// Pendaftar aktif sebanyak batas kueri: sisanya tidak terbaca.
  bool get aktifTerpotong => aktif.length >= Kontrak.kueriPendaftarAktif.limit;

  /// Pendaftar ditolak sebanyak batas kueri: sisanya tidak terbaca.
  bool get ditolakTerpotong => ditolakDimuat && daftarDitolak.length >= Kontrak.kueriPendaftarDitolak.limit;

  /// Pengganti isi daftar selama daftar ditolak belum bisa tampil (memuat, atau galat dengan "Coba lagi"); null bila tidak perlu.
  Widget? gantiDaftar({required VoidCallback ulangi, required String Function(Object galat) pesanGalat}) {
    final d = ditolak;
    if (d == null || ditolakDimuat) return null;
    if (d.hasError) return PesanGalat(pesanGalat(d.error!), ulangi: ulangi);
    return const Memuat(pesan: 'Memuat pendaftar yang tidak diterima');
  }
}
