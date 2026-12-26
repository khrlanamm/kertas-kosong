import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/model_sertifikat.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../data/bimbel/providers_sertifikat.dart';
import '../../../../data/model.dart' show Pengguna;
import '../../../../data/providers.dart' show repoProvider;
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../layanan/bimbel/hasil_fungsi.dart' show HasilDaftarSertifikat;
import '../../../../tema.dart';
import '../../../../util/bimbel/qr_sertifikat.dart';
import '../../../../util/bimbel/sertifikat.dart';
import '../../../../util/saring.dart';
import '../../../../widget/kartu_bagian.dart';
import '../../../../widget/saringan.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart';
import '../kabar/hasil_kabar.dart' show pengunduhByteProvider;
import '../pendaftar/providers_pendaftar.dart' show sekolahPendaftarProvider, unduhTeksProvider;
import '../widget_program.dart' show TombolTampilkanLagi, barisPerHalaman;
import 'dialog_sertifikat.dart';
import 'tambahan_sertifikat.dart' show bukaDialogPilihAkun;

/// Akun portal yang disambungkan ke sertifikat tambahan (A-157), dibaca per uid supaya panel tidak memuat semua akun.
final akunTersambungProvider = StreamProvider.autoDispose.family<Pengguna?, String>((ref, uid) => ref.watch(repoProvider).pantauPengguna(uid));

/// Bagian "Sertifikat yang sudah disiapkan" langkah Sertifikat (`sertifikatDaftar`): ringkasan, **Unduh CSV** untuk Canva
/// Bulk Create, **Unduh QR (ZIP)**, **Tempel tautan** berkas, dan per baris **Ubah** atau **Cabut**. Sertifikat tambahan
/// (A-157) mendapat lencana "Tambahan", **Sambungkan ke akun**, dan **Hapus**. Baris bisa dicari, dan disaring menurut keadaan
/// berkas, tambahan, dan dicabut; daftar panjang tampil [barisPerHalaman] baris dulu. Unduhan dan Tempel tautan tetap untuk semua.
class PanelDaftarSertifikat extends ConsumerStatefulWidget {
  const PanelDaftarSertifikat({super.key, required this.program, this.aktif = true});

  final ProgramBimbel program;
  final bool aktif;

  @override
  ConsumerState<PanelDaftarSertifikat> createState() => _PanelDaftarSertifikatState();
}

/// Saringan baris daftar sertifikat.
enum _Saring {
  semua('Semua'),
  tanpaBerkas('Belum ada berkas'),
  berkas('Berkas ada'),
  tambahan('Tambahan'),
  dicabut('Dicabut');

  const _Saring(this.label);
  final String label;

  bool cocok(SertifikatAdmin s) => switch (this) {
    semua => true,
    tanpaBerkas => s.aktif && !s.adaBerkas,
    berkas => s.aktif && s.adaBerkas,
    tambahan => s.tambahan,
    dicabut => !s.aktif,
  };
}

class _PanelDaftarSertifikatState extends ConsumerState<PanelDaftarSertifikat> {
  bool _sibuk = false;
  _Saring _saring = _Saring.semua;
  final TextEditingController _cari = TextEditingController();
  int _batas = barisPerHalaman;

  String get _pid => widget.program.id;

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  void _aturSaring([_Saring? saring]) => setState(() {
    _saring = saring ?? _saring;
    _batas = barisPerHalaman;
  });

  void _muatUlang() {
    ref.invalidate(daftarSertifikatProvider(_pid));
    ref.invalidate(calonSertifikatProvider(_pid));
  }

  /// Jalankan [aksi] dengan penanda sibuk, lalu tampilkan pesan yang dikembalikannya. Galatnya dikembalikan (null = berhasil).
  /// [dialog]: aksinya berasal dari dialog isian. Dialog itu dibuka lagi dengan galatnya di dalam, jadi galatnya tidak ditampilkan di
  /// bawah layar (tertutup dialog), dan daftarnya selalu dimuat ulang: sebagian isiannya bisa sudah tersimpan.
  Future<String?> _jalankan(Future<String?> Function() aksi, {bool dialog = false}) async {
    setState(() => _sibuk = true);
    try {
      final pesan = await aksi();
      if (pesan != null && mounted) tampilkanPesan(context, pesan);
      return null;
    } catch (e) {
      final pesan = e is UnsupportedError ? 'Unduhan hanya tersedia di versi web.' : GalatBimbel.dari(e).pesan;
      if (!dialog && mounted) tampilkanPesan(context, pesan, galat: true);
      return pesan;
    } finally {
      if (mounted) {
        if (dialog) _muatUlang();
        setState(() => _sibuk = false);
      }
    }
  }

  /// Isi daftar sesudah pemuatan yang sedang berjalan selesai; [lama] bila daftarnya gagal dimuat.
  Future<List<SertifikatAdmin>> _daftarTerbaru(List<SertifikatAdmin> lama) async {
    try {
      return (await ref.read(daftarSertifikatProvider(_pid).future)).sertifikat;
    } catch (_) {
      return lama;
    }
  }

  Future<void> _unduhCsv(List<SertifikatAdmin> daftar) => _jalankan(() async {
    await ref.read(unduhTeksProvider)(namaBerkasCsvSertifikat(widget.program.judul), csvSertifikat(daftar), mime: 'text/csv');
    return null;
  });

  Future<void> _unduhQr(List<SertifikatAdmin> daftar) => _jalankan(() async {
    // Beri satu bingkai supaya penanda sibuk tampil sebelum gambar dibuat.
    await Future<void>.delayed(Duration.zero);
    final zip = zipQrSertifikat(daftar);
    await ref.read(pengunduhByteProvider)(namaBerkasZipQr(widget.program.judul), zip, mime: 'application/zip');
    return null;
  });

  /// Simpan baris [urai] yang cocok. Mengembalikan catatan dan teks baris yang belum masuk untuk dialog lanjutan (yang tidak cocok
  /// dan yang dilewati server), dan baris kembar yang pasangannya baru saja tersimpan; teksnya kosong bila semuanya masuk.
  Future<({CatatanTempel catatan, String sisa, Set<PasanganTautan> tertahan})> _kirimTautan(HasilTempelTautan urai) async {
    final h = await ref.read(fungsiBimbelProvider).sertifikatTautanSemua([for (final c in urai.cocok) (kode: c.sertifikat.kode, url: c.url)]);
    final lewat = {for (final d in h.dilewati) d.id};
    final sisa = [
      for (final t in urai.tidakCocok) t.teks,
      for (final c in urai.cocok)
        if (lewat.contains(c.sertifikat.kode)) '${c.sertifikat.nomor},${c.url}',
    ];
    return (
      catatan: (
        pesan: '${h.disimpan} tautan disimpan.${sisa.isEmpty ? '' : ' ${sisa.length} baris di bawah ini belum masuk.'}',
        nada: h.disimpan == 0 ? Nada.peringatan : Nada.sukses,
      ),
      sisa: sisa.join('\n'),
      tertahan: {for (final k in urai.kembar) if (!lewat.contains(k.kode)) k},
    );
  }

  /// Dialognya terbuka lagi selama ada yang belum tersimpan: seluruh tempelannya bila kirimannya gagal, atau baris yang belum masuk
  /// bila sebagian sudah tersimpan.
  Future<void> _tempel(List<SertifikatAdmin> awal) async {
    var daftar = awal;
    var teks = '';
    CatatanTempel? catatan;
    final tertahan = <PasanganTautan>{};
    String? galat;
    while (true) {
      final h = await bukaDialogTempelTautan(context, daftar, awal: teks, catatan: catatan, tertahan: tertahan, galat: galat);
      if (h == null || !mounted) return;
      final hasil = <({CatatanTempel catatan, String sisa, Set<PasanganTautan> tertahan})>[];
      galat = await _jalankan(() async {
        hasil.add(await _kirimTautan(h.urai));
        return hasil.single.sisa.isEmpty ? hasil.single.catatan.pesan : null;
      }, dialog: true);
      if (hasil.isEmpty) {
        teks = h.teks;
      } else {
        if (hasil.single.sisa.isEmpty || !mounted) return;
        catatan = hasil.single.catatan;
        teks = hasil.single.sisa;
        tertahan.addAll(hasil.single.tertahan);
      }
      if (!mounted) return;
      setState(() => _sibuk = true);
      daftar = await _daftarTerbaru(daftar);
      if (!mounted) return;
      setState(() => _sibuk = false);
    }
  }

  /// Dialognya terbuka lagi dengan isian terakhir bila ditolak. Isian dan tautan dikirim lewat dua panggilan, jadi percobaan
  /// berikutnya dibandingkan dengan sertifikat terbaru: yang sudah tersimpan tidak dikirim lagi.
  Future<void> _ubah(SertifikatAdmin awal) async {
    var s = awal;
    HasilIsiSertifikat? terakhir;
    String? galat;
    while (true) {
      final daftar = ref.read(daftarSertifikatProvider(_pid)).value?.sertifikat ?? const [];
      final h = await bukaDialogIsiSertifikat(
        context,
        awal: terakhir?.isi ?? IsiSertifikat(uid: s.uid, nomor: s.nomor, nama: s.nama, peranLabel: s.peranLabel, keterangan: s.keterangan),
        judul: 'Ubah sertifikat ${s.nomor}',
        terbit: terakhir?.terbit ?? s.terbit,
        url: terakhir?.url ?? s.url,
        denganTautan: true,
        nomorDipakai: {for (final x in daftar) if (x.kode != s.kode) kunciNomorSertifikat(x.nomor)},
        galat: galat,
      );
      if (h == null || !mounted) return;
      if (terakhir != null) {
        setState(() => _sibuk = true);
        for (final x in await _daftarTerbaru(daftar)) {
          if (x.kode == s.kode) s = x;
        }
        if (!mounted) return;
      }
      final lama = s;
      final ulang = terakhir != null;
      galat = await _jalankan(() => _simpanUbahan(lama, h, ulang: ulang), dialog: true);
      if (galat == null || !mounted) return;
      terakhir = h;
    }
  }

  /// [ulang]: percobaan sebelumnya gagal. Semuanya bisa ternyata sudah tersimpan, dan itu tetap diberitahukan.
  Future<String?> _simpanUbahan(SertifikatAdmin s, HasilIsiSertifikat h, {required bool ulang}) async {
    final fungsi = ref.read(fungsiBimbelProvider);
    final isi = h.isi;
    final terbit = h.terbit ?? s.terbit;
    final isiBerubah = isi.nomor != s.nomor || isi.nama != s.nama || isi.peranLabel != s.peranLabel || isi.keterangan != s.keterangan || terbit != s.terbit;
    final urlBaru = (h.url ?? '').isEmpty ? null : h.url;
    if (isiBerubah) await fungsi.sertifikatUbah(kode: s.kode, isi: isi, terbit: terbit);
    if (urlBaru != s.url) await fungsi.sertifikatTautan([(kode: s.kode, url: urlBaru)]);
    return ulang || isiBerubah || urlBaru != s.url ? 'Sertifikat ${isi.nomor} diperbarui.' : null;
  }

  Future<void> _cabut(SertifikatAdmin s) async {
    var alasan = '';
    String? galat;
    while (true) {
      final a = await bukaDialogCabutSertifikat(context, s, sekolah: ref.read(sekolahPendaftarProvider(_pid))[s.uid], awal: alasan, galat: galat);
      if (a == null || !mounted) return;
      galat = await _jalankan(() async {
        await ref.read(fungsiBimbelProvider).sertifikatCabut(s.kode, a);
        return 'Sertifikat ${s.nomor} dicabut.';
      }, dialog: true);
      if (galat == null || !mounted) return;
      alasan = a;
    }
  }

  Future<void> _sambung(SertifikatAdmin s) async {
    final p = await bukaDialogPilihAkun(context, bisaPutus: s.tersambung);
    if (p == null || !mounted) return;
    await _jalankan(() async {
      final akun = p.akun;
      final berubah = await ref.read(fungsiBimbelProvider).sertifikatSambung(s.kode, akun?.uid);
      _muatUlang();
      if (!berubah) return null;
      return akun == null ? 'Sambungan sertifikat ${s.nomor} diputus.' : 'Sertifikat ${s.nomor} disambungkan ke ${akun.nama}.';
    });
  }

  Future<void> _hapus(SertifikatAdmin s) async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus sertifikat ${s.nomor}?',
      isi:
          'Sertifikat tambahan untuk ${s.nama} dihapus beserta halaman verifikasinya. Kode dan QR-nya tidak berlaku lagi, dan '
          'nomornya bisa dipakai lagi. Tindakan ini tidak bisa dibatalkan.',
      ya: 'Hapus sertifikat',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    await _jalankan(() async {
      await ref.read(fungsiBimbelProvider).sertifikatHapus(s.kode);
      _muatUlang();
      return 'Sertifikat ${s.nomor} dihapus.';
    });
  }

  Future<void> _salin(SertifikatAdmin s) async {
    await Clipboard.setData(ClipboardData(text: urlVerifikasiSertifikat(s.kode)));
    if (mounted) tampilkanPesan(context, 'Tautan verifikasi ${s.nomor} disalin.');
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(daftarSertifikatProvider(_pid));
    return KartuBagian(
      judul: 'Sertifikat yang sudah disiapkan',
      ikon: Icons.workspace_premium_outlined,
      keterangan: 'Unduh CSV dan QR untuk dibuat di Canva, unggah PDF ke Google Drive, lalu tempel tautannya di sini.',
      child: switch (data) {
        AsyncValue(:final value?) => _isi(value),
        AsyncValue(:final error?) => PesanGalat(GalatBimbel.dari(error).pesan, ulangi: _muatUlang),
        _ => const Padding(padding: EdgeInsets.all(Jarak.s4), child: Memuat(pesan: 'Memuat sertifikat', lambat: false)),
      },
    );
  }

  Widget _isi(HasilDaftarSertifikat h) {
    final daftar = h.sertifikat;
    final tema = Theme.of(context).textTheme;
    if (daftar.isEmpty) return Text('Belum ada sertifikat yang disiapkan.', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup));
    final sah = [for (final s in daftar) if (s.aktif) s];
    final tanpaBerkas = sah.where((s) => !s.adaBerkas).length;
    // Dicatat server saat pemiliknya pertama kali membuka berkasnya, ada survei wajib atau tidak.
    final dibuka = sah.where((s) => s.syaratTerpenuhi).length;
    final aktif = widget.aktif && !_sibuk;
    final saring = _saring == _Saring.semua || daftar.any(_saring.cocok) ? _saring : _Saring.semua;
    final tampil = [
      for (final s in daftar)
        if (saring.cocok(s) && cocokCari([s.nama, s.nomor, s.kode, formatKodeSertifikat(s.kode)], _cari.text)) s,
    ];
    final sekolah = ref.watch(sekolahPendaftarProvider(_pid));
    // Nama akun yang disambungkan ke sertifikat tambahan: hanya dokumen akun tersambung yang tampil yang dibaca.
    final akun = <String, Pengguna?>{
      for (final s in tampil.take(_batas))
        if (s.tambahan && s.tersambung) s.uid: ref.watch(akunTersambungProvider(s.uid)).value,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${sah.length} sah, ${daftar.length - sah.length} dicabut. $tanpaBerkas belum punya tautan berkas. $dibuka sudah dibuka pemiliknya.',
          style: tema.titleSmall,
        ),
        if (h.terpotong) ...[
          const SizedBox(height: Jarak.s3),
          const Spanduk(nada: Nada.peringatan, pesan: 'Sertifikat terlalu banyak; hanya 1000 pertama yang tampil.'),
        ],
        const SizedBox(height: Jarak.s3),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            OutlinedButton.icon(onPressed: aktif && sah.isNotEmpty ? () => _unduhCsv(daftar) : null, icon: const Icon(Icons.table_view_outlined), label: const Text('Unduh CSV')),
            OutlinedButton.icon(onPressed: aktif && sah.isNotEmpty ? () => _unduhQr(daftar) : null, icon: const Icon(Icons.qr_code_2), label: const Text('Unduh QR (ZIP)')),
            FilledButton.tonalIcon(onPressed: aktif && sah.isNotEmpty ? () => _tempel(daftar) : null, icon: const Icon(Icons.add_link), label: const Text('Tempel tautan')),
            if (_sibuk) const Padding(padding: EdgeInsets.all(Jarak.s2), child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))),
          ],
        ),
        const SizedBox(height: Jarak.s3),
        KolomCari(controller: _cari, label: 'Cari nama, nomor, atau kode', padaUbah: _aturSaring),
        const SizedBox(height: Jarak.s2),
        ChipSaring<_Saring>(
          awalanKunci: 'saring-sertifikat',
          pilihan: [
            for (final p in _Saring.values)
              // Tambahan dan Dicabut hanya bila ada isinya.
              if (p.index < _Saring.tambahan.index || daftar.any(p.cocok)) PilihanSaring(p, p.label, jumlah: daftar.where(p.cocok).length, kunci: p.name),
          ],
          terpilih: saring,
          padaPilih: _aturSaring,
        ),
        const SizedBox(height: Jarak.s2),
        if (tampil.isEmpty)
          KosongSaring(
            padaReset: () {
              _cari.clear();
              _aturSaring(_Saring.semua);
            },
          )
        else if (tampil.length < daftar.length)
          RingkasanSaring(tampil: tampil.length, total: daftar.length, satuan: 'sertifikat'),
        // Tiap baris simpul sendiri: tanpa ini teks semua sertifikat menyatu menjadi satu di pembaca layar.
        for (final s in tampil.take(_batas)) Semantics(container: true, child: _baris(s, aktif, akun, sekolah[s.uid])),
        if (tampil.length > _batas)
          TombolTampilkanLagi(key: const ValueKey('tampilkan-lagi-sertifikat'), sisa: tampil.length - _batas, padaTekan: () => setState(() => _batas += barisPerHalaman)),
      ],
    );
  }

  Widget _baris(SertifikatAdmin s, bool aktif, Map<String, Pengguna?> akun, String? sekolah) {
    final tema = Theme.of(context).textTheme;
    final pemilik = akun[s.uid];
    // Nama tombol menyebut sertifikatnya: di pembaca layar semua baris berbunyi sama tanpa ini.
    final sebutan = '${s.nomor}, ${s.nama}';
    final label = <Widget>[
      if (s.tambahan) const Label('Tambahan', nada: Nada.info),
      if (!s.aktif)
        const Label('Dicabut', nada: Nada.bahaya)
      else ...[
        s.adaBerkas ? const Label('Berkas ada', nada: Nada.sukses) : const Label('Belum ada berkas', nada: Nada.peringatan),
        if (s.syaratTerpenuhi) const Label('Sudah dibuka', nada: Nada.info),
      ],
    ];
    return Padding(
      key: ValueKey('sertifikat-${s.kode}'),
      padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${s.nomor}  ${s.nama}', style: tema.titleSmall),
                Text(
                  [?sekolah, s.peranLabel, if (s.kelas != null) 'kelas ${s.kelas}', formatKodeSertifikat(s.kode), if (s.keterangan.isNotEmpty) s.keterangan].join(', '),
                  style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
                ),
                if (s.tambahan)
                  Text(
                    !s.tersambung
                        ? 'Tanpa akun portal'
                        : pemilik == null
                        ? 'Tersambung ke akun portal'
                        : 'Tersambung ke akun ${pemilik.nama} (${pemilik.email})',
                    style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
                  ),
                if (!s.aktif && (s.alasanCabut ?? '').isNotEmpty) Text('Alasan: ${s.alasanCabut}', style: tema.bodySmall),
                const SizedBox(height: Jarak.s1),
                Wrap(spacing: Jarak.s1, runSpacing: Jarak.s1, children: label),
              ],
            ),
          ),
          IconButton(tooltip: 'Salin tautan verifikasi $sebutan', onPressed: () => unawaited(_salin(s)), icon: const Icon(Icons.link)),
          if (s.aktif) ...[
            IconButton(tooltip: 'Ubah sertifikat $sebutan', onPressed: aktif ? () => _ubah(s) : null, icon: const Icon(Icons.edit_outlined)),
            if (s.tambahan)
              IconButton(
                tooltip: s.tersambung ? 'Ganti atau putuskan akun sertifikat $sebutan' : 'Sambungkan sertifikat $sebutan ke akun',
                onPressed: aktif ? () => _sambung(s) : null,
                icon: Icon(s.tersambung ? Icons.manage_accounts_outlined : Icons.person_add_alt_outlined),
              ),
            IconButton(tooltip: 'Cabut sertifikat $sebutan', onPressed: aktif ? () => _cabut(s) : null, icon: const Icon(Icons.block, color: Warna.salah)),
          ],
          if (s.tambahan) IconButton(tooltip: 'Hapus sertifikat $sebutan', onPressed: aktif ? () => _hapus(s) : null, icon: const Icon(Icons.delete_outline, color: Warna.salah)),
        ],
      ),
    );
  }
}
