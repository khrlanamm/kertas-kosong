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
import 'widget_program.dart' show KepalaLangkah, programBacaSaja;

/// Langkah "Pendaftar": daftar pendaftar per peran dengan pencarian dan saringan, panel detail, keputusan tunggal dan massal,
/// pembagian kelas otomatis, dan ekspor CSV. Program seminar menampilkan satu daftar.
///
/// Pendaftar dibaca dua kueri terpisah (kontrak bagian 11). Daftar utama berisi pendaftar AKTIF (menunggu dan diterima; paling
/// banyak 3000), yang dihitung kuota. Pendaftar yang ditolak tidak dibatasi kuota dan bisa banyak, jadi hanya dimuat (paling
/// banyak 300) saat saringan "Tidak diterima" dibuka. Hasil yang memenuhi batas berarti sisanya tidak terbaca; spanduk memberi tahu.
class LangkahPendaftar extends ConsumerStatefulWidget {
  const LangkahPendaftar({super.key, required this.programId});

  final String programId;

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
    if (p == _peran) return;
    setState(() {
      _peran = p;
      _kelas = kelasSemua;
      _dipilih.clear();
      _hasil = null;
      _kabar = null;
    });
  }

  /// Bilah aksi massal akan muncul di dasar layar: tutup pesan yang sedang tampil di sana. Letak pesan ditentukan saat ditampilkan,
  /// jadi pesan hasil keputusan tadi menutupi tombolnya.
  void _tutupPesanDiDasar() {
    if (_kunciMassal.currentContext == null) ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  void _ubahPilihan(String uid) {
    if (_dipilih.contains(uid)) {
      setState(() => _dipilih.remove(uid));
      return;
    }
    if (_dipilih.length >= Kontrak.batasPutuskanMaks) {
      _pesan('Paling banyak ${Kontrak.batasPutuskanMaks} pendaftar sekali proses.', galat: true);
      return;
    }
    _tutupPesanDiDasar();
    setState(() => _dipilih.add(uid));
  }

  void _pilihSemua(List<PendaftarProgram> daftar, bool semua) {
    if (semua) _tutupPesanDiDasar();
    setState(() {
      if (!semua) {
        _dipilih.removeAll([for (final d in daftar) d.uid]);
        return;
      }
      for (final d in daftar) {
        if (_dipilih.length >= Kontrak.batasPutuskanMaks) break;
        _dipilih.add(d.uid);
      }
    });
    if (semua && daftar.length > Kontrak.batasPutuskanMaks) {
      _pesan('Yang dipilih hanya ${Kontrak.batasPutuskanMaks} pertama, batas sekali proses.');
    }
  }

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
      if (!mounted) return;
      setState(() {
        _kabar = GalatBimbel.dari(e).pesan;
        _kabarGalat = true;
      });
      _pesan(GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _terimaMassal(List<PendaftarProgram> semua, List<PendaftarProgram> sasaranTampil) async {
    final sasaran = [for (final d in sasaranTampil) if (d.status != StatusPendaftar.diterima) d];
    if (sasaran.isEmpty) {
      _pesan('Semua yang dipilih sudah diterima.');
      return;
    }
    final ya = await konfirmasi(
      context,
      judul: 'Terima ${sasaran.length} pendaftar?',
      isi: 'Mereka akan menjadi anggota program dan melihat statusnya saat membuka portal (portal tidak mengirim email). Kuota ikut diperiksa untuk yang sebelumnya ditolak.',
      ya: 'Terima',
    );
    if (!ya || !mounted) return;
    await _kirim('Terima', semua, [for (final d in sasaran) KeputusanPendaftar.terima(d.uid, dariStatus: d.status)]);
  }

  Future<void> _tolakMassal(List<PendaftarProgram> semua, List<PendaftarProgram> sasaranTampil) async {
    final sasaran = [for (final d in sasaranTampil) if (d.status != StatusPendaftar.ditolak) d];
    if (sasaran.isEmpty) {
      _pesan('Semua yang dipilih sudah ditolak.');
      return;
    }
    final ya = await konfirmasi(
      context,
      judul: 'Tolak ${sasaran.length} pendaftar?',
      isi: 'Mereka yang sudah diterima akan dikeluarkan dari kelas, peringkat, atau slot penempatan. Keputusan ini masih bisa diubah lagi.',
      ya: 'Tolak',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    await _kirim('Tolak', semua, [for (final d in sasaran) KeputusanPendaftar.tolak(d.uid, dariStatus: d.status)]);
  }

  Future<void> _kelasMassal(ProgramBimbel p, List<PendaftarProgram> semua, List<PendaftarProgram> sasaranTampil) async {
    final sasaran = [for (final d in sasaranTampil) if (d.status == StatusPendaftar.diterima && d.peran == PeranProgram.peserta) d];
    if (sasaran.isEmpty) {
      _pesan('Kelas hanya bisa ditentukan untuk peserta yang sudah diterima.', galat: true);
      return;
    }
    final kelas = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Tentukan kelas untuk ${sasaran.length} peserta'),
        children: [
          if (sasaran.length < sasaranTampil.length)
            Padding(
              padding: const EdgeInsets.fromLTRB(Jarak.s6, 0, Jarak.s6, Jarak.s2),
              child: Text('${sasaranTampil.length - sasaran.length} pilihan lain dilewati karena belum diterima.'),
            ),
          for (final k in p.kelas) SimpleDialogOption(onPressed: () => Navigator.pop(context, k), child: Text('Kelas $k')),
          SimpleDialogOption(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        ],
      ),
    );
    if (kelas == null || !mounted) return;
    await _kirim('Tentukan kelas', semua, [for (final d in sasaran) KeputusanPendaftar.terima(d.uid, kelas: kelas, dariStatus: d.status)]);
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
      if (!mounted) return;
      final pesan = GalatBimbel.dari(e).pesan;
      setState(() {
        _kabar = pesan;
        _kabarGalat = true;
      });
      _pesan(pesan, galat: true);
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

  Widget _tab(ProgramBimbel p, List<PendaftarProgram> semua) {
    return Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      children: [
        for (final r in PeranProgram.values)
          ChoiceChip(
            key: ValueKey('tab-peran-${r.nilai}'),
            label: Text('${r.label} (${semua.where((d) => d.peran == r).length})'),
            selected: r == _peran,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            onSelected: (_) => _pilihPeran(r),
          ),
      ],
    );
  }

  /// [dibaca] = pendaftar aktif ditambah yang ditolak bila daftar ditolak sudah dimuat. Jumlah "tidak diterima" hanya tampil
  /// bila daftar itu sudah dimuat (sebanyak batas berarti "N+"); selain itu jumlahnya tidak diketahui, bukan nol.
  Widget _hitungan(ProgramBimbel p, List<PendaftarProgram> dibaca, {required bool ditolakDimuat, bool ditolakTerpotong = false}) {
    final h = hitungPendaftar(dibaca);
    final kuota = p.aturan(_peran).kuota;
    final penuh = kuota > 0 && h.terpakai >= kuota;
    return Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Label('${h.total} pendaftar', warna: Warna.tintaTua),
        Label('${h.menunggu} menunggu', nada: Nada.peringatan),
        Label('${h.diterima} diterima', nada: Nada.sukses),
        if (ditolakDimuat) Label('${h.ditolak}${ditolakTerpotong ? '+' : ''} tidak diterima', nada: Nada.bahaya),
        Semantics(
          label: kuota > 0 ? 'Kuota terpakai ${h.terpakai} dari $kuota, dihitung dari diterima ditambah menunggu' : 'Kuota belum diatur',
          child: ExcludeSemantics(
            child: Label(kuota > 0 ? 'Kuota ${h.terpakai}/$kuota' : (p.bimbel ? 'Kuota belum diatur' : 'Tanpa batas kuota'), warna: Warna.tintaTua),
          ),
        ),
        if (penuh) const Label('Kuota penuh', nada: Nada.bahaya),
      ],
    );
  }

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
          anak: [
            DropdownButtonFormField<StatusPendaftar?>(
              style: Theme.of(context).textTheme.bodyLarge,
              key: const ValueKey('saring-status'),
              initialValue: _status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Status'),
              items: [
                // Tanpa saringan = pendaftar aktif. Yang tidak diterima dibaca terpisah, hanya saat dipilih di sini.
                const DropdownMenuItem<StatusPendaftar?>(value: null, child: Text('Menunggu dan diterima')),
                for (final s in StatusPendaftar.values) DropdownMenuItem<StatusPendaftar?>(value: s, child: Text(teksStatusPendaftar(s))),
              ],
              onChanged: (v) => setState(() => _status = v),
            ),
            if (p.bimbel && _peran == PeranProgram.peserta)
              DropdownButtonFormField<String>(
                style: Theme.of(context).textTheme.bodyLarge,
                key: const ValueKey('saring-kelas'),
                initialValue: _kelas,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Kelas'),
                items: [
                  const DropdownMenuItem(value: kelasSemua, child: Text('Semua kelas')),
                  const DropdownMenuItem(value: kelasBelumDibagi, child: Text('Belum dibagi')),
                  for (final k in p.kelas) DropdownMenuItem(value: k, child: Text('Kelas $k')),
                ],
                onChanged: (v) => setState(() => _kelas = v ?? kelasSemua),
              ),
            DropdownButtonFormField<UrutanPendaftar>(
              style: Theme.of(context).textTheme.bodyLarge,
              key: const ValueKey('saring-urutan'),
              initialValue: _urutan,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Urutan'),
              items: [for (final u in UrutanPendaftar.values) DropdownMenuItem(value: u, child: Text(u.label))],
              onChanged: (v) => setState(() => _urutan = v ?? UrutanPendaftar.terlama),
            ),
          ],
        ),
      ],
    );
  }

  Widget _spandukHasil(ProgramBimbel p) {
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
        aksi: r.galat.isEmpty ? tutup : Wrap(spacing: Jarak.s2, crossAxisAlignment: WrapCrossAlignment.center, children: [const Text('Yang gagal tetap terpilih supaya bisa dicoba lagi.'), tutup]),
      ),
    );
  }

  /// Centang "Pilih semua yang tampil". Aksinya ada di [_bilahMassal].
  Widget _pilihSemuaBaris(List<PendaftarProgram> daftar, bool bacaSaja) {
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
              onTap: _sibuk ? null : () => _pilihSemua(daftar, !semuaTerpilih),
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

  /// Aksi untuk baris yang dipilih, menempel di bawah daftar supaya tetap terjangkau saat daftar panjang digulir.
  Widget _bilahMassal(ProgramBimbel p, List<PendaftarProgram> semua, List<PendaftarProgram> sasaran) {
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
          Flexible(child: Text('${sasaran.length} dipilih', style: Theme.of(context).textTheme.titleSmall)),
        ],
      ),
      aksi: [
        TextButton(onPressed: _sibuk ? null : () => setState(_dipilih.clear), child: const Text('Kosongkan pilihan')),
        if (p.bimbel && _peran == PeranProgram.peserta)
          OutlinedButton.icon(onPressed: aktif ? () => _kelasMassal(p, semua, sasaran) : null, icon: const Icon(Icons.class_outlined), label: const Text('Tentukan kelas')),
        OutlinedButton.icon(
          onPressed: aktif ? () => _tolakMassal(semua, sasaran) : null,
          style: OutlinedButton.styleFrom(foregroundColor: Warna.salah),
          icon: const Icon(Icons.close),
          label: const Text('Tolak'),
        ),
        FilledButton.icon(onPressed: aktif ? () => _terimaMassal(semua, sasaran) : null, icon: const Icon(Icons.check), label: const Text('Terima')),
      ],
    );
  }

  Widget _kepala(ProgramBimbel p, _Bacaan bacaan, List<PendaftarProgram> peranIni, List<PendaftarProgram> daftar, bool bacaSaja) {
    final aktif = !bacaSaja && !_sibuk;
    final peserta = p.bimbel && _peran == PeranProgram.peserta;
    final dibaca = bacaan.dibaca;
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
        if (p.bimbel) ...[const SizedBox(height: Jarak.s1), _tab(p, dibaca), const SizedBox(height: Jarak.s4)],
        _hitungan(
          p,
          [for (final d in dibaca) if (!p.bimbel || d.peran == _peran) d],
          ditolakDimuat: bacaan.ditolakDimuat,
          ditolakTerpotong: bacaan.ditolakTerpotong,
        ),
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
        _spandukHasil(p),
        _pilihSemuaBaris(daftar, bacaSaja),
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
    final daftar = saringPendaftar(
      sumber,
      peran: p.bimbel ? _peran : null,
      status: _status,
      kelas: p.bimbel && _peran == PeranProgram.peserta ? _kelas : kelasSemua,
      kelasProgram: p.kelas,
      cari: _cariCtl.text,
      urutan: _urutan,
    );
    final urutanUid = [for (final d in daftar) d.uid];
    final tampilKelas = p.bimbel && _peran == PeranProgram.peserta;
    final ditolakDibuka = _status == StatusPendaftar.ditolak;
    final sasaran = bacaSaja ? const <PendaftarProgram>[] : [for (final d in daftar) if (_dipilih.contains(d.uid)) d];
    final isi = ListView.builder(
      padding: const EdgeInsets.only(bottom: Jarak.s8),
      itemCount: 2 + daftar.length,
      itemBuilder: (context, i) {
        if (i == 0) return _kolom(_kepala(p, bacaan, peranIni, daftar, bacaSaja));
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
            padaPilih: () => _ubahPilihan(d.uid),
            padaBuka: () => bukaPanelDetail(context, programId: widget.programId, uid: d.uid, urutan: urutanUid),
          ),
        );
      },
    );
    return Column(
      children: [
        Expanded(child: isi),
        if (sasaran.isNotEmpty) KeyedSubtree(key: _kunciMassal, child: _bilahMassal(p, bacaan.dibaca, sasaran)),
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

  /// Semua pendaftar yang termuat, aktif dan ditolak: dasar tab peran, hitungan, dan nama pada hasil keputusan.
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
