import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show StatusPendaftar;
import '../../../data/providers.dart' show AkunIni, penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_aksi.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show GalatSebaris, JudulBagian;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/kartu_bagian.dart';
import '../../../widget/konten.dart';
import '../../../widget/latar.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../sertifikat/halaman_sertifikat.dart' show SertifikatProgramSaya;
import 'form/baris_peran.dart';
import 'form/batal_daftar.dart';
import 'form/kartu_status.dart';
import 'form/penyedia_daftar.dart';

/// Halaman satu program (rute /program/:id), bimbel atau seminar: deskripsi, struktur, kartu peran dengan info dan
/// jendela pendaftaran, panduan peran, status pendaftaran sendiri, dan tombol daftar atau ubah data. Program draf hanya bisa dibuka admin:
/// halamannya menjadi pratinjau, dengan keadaan peran menurut tanggalnya dan tombol daftar yang mati.
class HalamanProgram extends ConsumerStatefulWidget {
  const HalamanProgram({super.key, required this.programId});

  final String programId;

  @override
  ConsumerState<HalamanProgram> createState() => _HalamanProgramState();
}

class _HalamanProgramState extends ConsumerState<HalamanProgram> {
  bool _membatalkan = false;

  /// Judul bagian "Peran dan pendaftaran", tujuan tombol **Pilih peran** di bilah bawah ponsel.
  final _kunciPeran = GlobalKey();

  void _kembali() => context.canPop() ? context.pop() : context.go(Rute.daftar);

  Future<void> _batal(ProgramBimbel p, PeranProgram peran) async {
    final ya = await konfirmasiBatalDaftar(context, program: p, peran: peran, sekarang: ref.read(jamServerProvider).sekarang());
    if (!ya || !mounted) return;
    setState(() => _membatalkan = true);
    try {
      await ref.read(fungsiBimbelProvider).batalDaftarProgram(widget.programId);
      if (mounted) tampilkanPesan(context, 'Pendaftaran dibatalkan.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _membatalkan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programBimbelProvider(widget.programId));
    // Jam menit, bukan detik: yang butuh jam di sini hanya jendela pendaftaran dan program berakhir. Detak per detik
    // membangun ulang seluruh halaman tiap detik (termasuk markdown deskripsi) di ponsel ratusan calon peserta sekaligus.
    final sekarang = ref.watch(sekarangMenitProvider);
    final appBar = AppBar(
      leading: BackButton(onPressed: _kembali),
      title: const Text('Program'),
      actions: const [MenuAkun()],
    );
    Widget tidakAda() => Scaffold(
      appBar: appBar,
      body: ListView(
        children: [
          Lebar(
            maks: 640,
            child: Kosong(
              ikon: Icons.search_off,
              judul: 'Program tidak ditemukan',
              pesan: 'Program ini tidak ada atau belum dibuka.',
              aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program lain')),
            ),
          ),
        ],
      ),
    );

    return program.when(
      loading: () => Scaffold(appBar: appBar, body: const Memuat(pesan: 'Memuat program')),
      error: (e, _) => programTakTerbaca(e)
          ? tidakAda()
          : Scaffold(
              appBar: appBar,
              body: PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(widget.programId))),
            ),
      data: (p) {
        if (p == null) return tidakAda();
        final sayaAsync = ref.watch(pendaftarSayaProvider(p.id)).akunIni;
        final saya = sayaAsync.value;
        final aksiBawah = MediaQuery.sizeOf(context).width < 600 ? _aksiMenempel(context, p, saya, sekarang) : null;
        return Scaffold(
          appBar: appBar,
          // Ponsel: aksi utama halaman (pilih peran, daftar seminar, atau absen) menempel di bawah karena tombol aslinya jauh di
          // bawah deskripsi dan struktur.
          bottomNavigationBar: aksiBawah == null ? null : BilahAksi(aksi: [aksiBawah]),
          body: ListView(
            children: [
              Lebar(
                maks: 760,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (p.status == StatusProgram.draf) ...[
                      const Spanduk(
                        key: ValueKey('spanduk-draf'),
                        nada: Nada.peringatan,
                        judul: 'Draf. Siswa belum bisa melihat halaman ini.',
                        pesan: 'Keadaan pendaftaran di bawah mengikuti tanggal yang sudah disimpan. Tombol daftar aktif setelah program diterbitkan.',
                      ),
                      const SizedBox(height: Jarak.s4),
                    ],
                    ..._kepala(context, p, sekarang),
                    // Status pendaftaran yang gagal dimuat bukan "belum mendaftar": diberi tahu dengan "Coba lagi".
                    if (sayaAsync.hasError) ...[
                      const SizedBox(height: Jarak.s4),
                      GalatSebaris('Status pendaftaranmu belum bisa dimuat.', ulangi: () => ref.invalidate(pendaftarSayaProvider(p.id))),
                    ],
                    if (saya != null) ...[const SizedBox(height: Jarak.s4), _statusSaya(context, p, saya, sekarang)],
                    SertifikatProgramSaya(programId: p.id, jarakAtas: Jarak.s4),
                    const SizedBox(height: Jarak.s6),
                    if (p.bimbel) ..._isiBimbel(context, p, saya, sekarang) else ..._isiSeminar(context, p, saya, sekarang),
                    const SizedBox(height: Jarak.s10),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _kepala(BuildContext context, ProgramBimbel p, DateTime sekarang) {
    final tema = Theme.of(context);
    return [
      Wrap(
        spacing: Jarak.s2,
        runSpacing: Jarak.s1,
        children: [
          Label(p.jenis.label, nada: Nada.info),
          if (p.sudahBerakhir(sekarang)) const Label('Selesai', nada: Nada.info),
        ],
      ),
      const SizedBox(height: Jarak.s3),
      Semantics(header: true, child: TeksStabilo(p.judul, style: tema.textTheme.headlineSmall)),
      if (p.deskripsi.trim().isNotEmpty) ...[const SizedBox(height: Jarak.s3), _Deskripsi(teks: p.deskripsi)],
    ];
  }

  /// Tombol aksi utama untuk bilah bawah ponsel, atau null bila halaman ini tidak punya aksi yang bisa dilakukan sekarang.
  /// Labelnya berbeda dari tombol aslinya di halaman supaya keduanya tidak tertukar.
  Widget? _aksiMenempel(BuildContext context, ProgramBimbel p, PendaftarProgram? saya, DateTime sekarang) {
    final aktif = p.terbit && p.aktif(sekarang);
    if (!aktif) return null;
    final jenjang = ref.watch(penggunaProvider).value?.jenjang ?? '';
    if (p.bimbel) {
      final bisa = saya == null &&
          PeranProgram.values.any((peran) => keadaanPeran(p, peran, sekarang, baru: true) == KeadaanPeran.dibuka && alasanJenjang(p, peran, jenjang) == null);
      if (!bisa) return null;
      return FilledButton.icon(
        key: const ValueKey('aksi-bawah-pilih-peran'),
        onPressed: () => tunjukkanDiLayar(_kunciPeran.currentContext, posisi: 0),
        icon: const Icon(Icons.how_to_reg_outlined),
        label: const Text('Pilih peran'),
      );
    }
    final aturan = p.aturan(PeranProgram.peserta);
    final keadaan = keadaanPeran(p, PeranProgram.peserta, sekarang, baru: saya == null);
    final absenDibuka = p.absenSeminarTerbukaPada(sekarang);
    final diTempat = absenDibuka && keadaan != KeadaanPeran.dibuka && aturan.jenjang.isNotEmpty && !aturan.penuh(p.penghitung.untuk(PeranProgram.peserta));
    final bisaDaftar = saya == null && (keadaan == KeadaanPeran.dibuka || diTempat) && alasanJenjang(p, PeranProgram.peserta, jenjang) == null;
    if (bisaDaftar) {
      return FilledButton(
        key: const ValueKey('aksi-bawah-daftar'),
        onPressed: () => context.push(Rute.formDaftar(p.id, PeranProgram.peserta, ke: absenDibuka ? Rute.absen(programId: p.id) : null)),
        child: const Text('Daftar sekarang'),
      );
    }
    final bisaAbsen = absenDibuka && saya != null && saya.hadir == null && saya.status == StatusPendaftar.diterima;
    if (bisaAbsen) {
      return FilledButton.icon(
        key: const ValueKey('aksi-bawah-absen'),
        onPressed: () => context.push(Rute.absen(programId: p.id)),
        icon: const Icon(Icons.how_to_reg_outlined),
        label: const Text('Absen sekarang'),
      );
    }
    return null;
  }

  Widget _statusSaya(BuildContext context, ProgramBimbel p, PendaftarProgram saya, DateTime sekarang) {
    final aktif = p.terbit && p.aktif(sekarang);
    final dibuka = aktif && keadaanPeran(p, saya.peran, sekarang, baru: false) == KeadaanPeran.dibuka;
    final bisaUbah = dibuka && saya.status != StatusPendaftar.ditolak;
    final aturan = p.aturan(saya.peran);
    // Menunggu boleh dibatalkan kapan saja; peserta yang langsung diterima (seleksi otomatis) hanya selama pendaftaran dibuka.
    // Yang sudah tercatat hadir di seminar tidak bisa membatalkan (server menolak).
    final bisaBatal =
        aktif && saya.hadir == null && (saya.status == StatusPendaftar.menunggu || (saya.status == StatusPendaftar.diterima && !aturan.seleksiManual && dibuka));
    // Beranda menampilkan program keanggotaan. Sesudah pendaftaran di program berikutnya, keanggotaan tidak lagi menunjuk program lama
    // ini, juga bila pendaftaran barunya batal atau ditolak: yang tersisa peringkat akhir dan perpustakaannya.
    final keanggotaan = ref.watch(keanggotaanSayaProvider);
    final bukaBeranda = p.bimbel && saya.status != StatusPendaftar.ditolak && (!keanggotaan.hasValue || keanggotaan.value?.programId == p.id);
    final bukaArsip = p.bimbel && !bukaBeranda && saya.status == StatusPendaftar.diterima && p.sudahBerakhir(sekarang);
    return KartuStatusDaftar(
      saya: saya,
      jenis: p.jenis,
      selesai: p.sudahBerakhir(sekarang),
      aksi: (bukaBeranda || bukaArsip || bisaUbah || bisaBatal)
          ? Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                if (bukaBeranda) FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Buka beranda')),
                if (bukaArsip) ...[
                  FilledButton(onPressed: () => context.push(Rute.programPeringkat(p.id)), child: const Text('Peringkat akhir')),
                  OutlinedButton(onPressed: () => context.push(Rute.programPerpustakaan(p.id)), child: const Text('Perpustakaan')),
                ],
                if (bisaUbah)
                  OutlinedButton.icon(
                    onPressed: () => context.push(Rute.formDaftar(p.id, saya.peran)),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Ubah data'),
                  ),
                if (bisaBatal)
                  TextButton(
                    onPressed: _membatalkan ? null : () => _batal(p, saya.peran),
                    style: TextButton.styleFrom(foregroundColor: Warna.salah),
                    child: const Text('Batalkan pendaftaran'),
                  ),
              ],
            )
          : null,
    );
  }

  // ---------------------------------------------------------------------------------------------
  // Bimbel

  List<Widget> _isiBimbel(BuildContext context, ProgramBimbel p, PendaftarProgram? saya, DateTime sekarang) {
    final draf = p.status == StatusProgram.draf;
    final aktif = draf || p.terbit && p.aktif(sekarang);
    return [
      KartuBagian(judul: 'Struktur program', ikon: Icons.view_module_outlined, child: _Struktur(program: p)),
      const SizedBox(height: Jarak.s8),
      JudulBagian(
        key: _kunciPeran,
        'Peran dan pendaftaran',
        ikon: Icons.how_to_reg_outlined,
        keterangan: aktif
            ? 'Pilih satu peran. Satu akun hanya bisa terdaftar di satu program bimbel yang sedang berjalan. Peserta seminar tetap boleh ikut bimbel.'
            : 'Program ini sudah tidak membuka pendaftaran.',
      ),
      const SizedBox(height: Jarak.s4),
      for (final peran in PeranProgram.values)
        Padding(
          padding: const EdgeInsets.only(bottom: Jarak.s3),
          child: _KartuPeran(
            program: p,
            peran: peran,
            sekarang: sekarang,
            saya: saya,
            aktif: aktif,
            jenjang: ref.watch(penggunaProvider).value?.jenjang ?? '',
            padaDaftar: draf ? null : () => context.push(Rute.formDaftar(p.id, peran)),
            keProfil: () => context.push(Rute.profilKe(Rute.program(p.id))),
          ),
        ),
    ];
  }

  // ---------------------------------------------------------------------------------------------
  // Seminar

  List<Widget> _isiSeminar(BuildContext context, ProgramBimbel p, PendaftarProgram? saya, DateTime sekarang) {
    final draf = p.status == StatusProgram.draf;
    final aktif = draf || p.terbit && p.aktif(sekarang);
    final aturan = p.aturan(PeranProgram.peserta);
    final kuota = teksKuota(p, PeranProgram.peserta);
    final keadaan = keadaanPeran(p, PeranProgram.peserta, sekarang, baru: saya == null);
    final tema = Theme.of(context).textTheme;
    final untuk = teksUntukJenjang(p, PeranProgram.peserta);
    final alasan = saya == null && !draf ? alasanJenjang(p, PeranProgram.peserta, ref.watch(penggunaProvider).value?.jenjang ?? '') : null;
    // Absen dibuka: pendaftar baru boleh daftar di tempat walau periode pendaftaran sudah lewat (kuota tetap berlaku), lalu
    // langsung kembali ke halaman absen.
    final absenDibuka = aktif && !draf && p.absenSeminarTerbukaPada(sekarang);
    // Peran tanpa jenjang yang diterima tertutup, juga untuk daftar di tempat.
    final diTempat =
        saya == null &&
        absenDibuka &&
        keadaan != KeadaanPeran.dibuka &&
        aturan.jenjang.isNotEmpty &&
        !aturan.penuh(p.penghitung.untuk(PeranProgram.peserta));
    final bisaDaftar = saya == null && aktif && (keadaan == KeadaanPeran.dibuka || diTempat);
    final keAbsen = absenDibuka ? Rute.absen(programId: p.id) : null;
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s4, Jarak.s4, Jarak.s2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (p.waktuAcara.isNotEmpty) _Baris(Icons.event_outlined, p.waktuAcara),
              if (p.tempat.isNotEmpty) _Baris(Icons.place_outlined, p.tempat),
              if (aturan.periodeDiatur)
                _Baris(Icons.how_to_reg_outlined, 'Pendaftaran ${formatRentangSingkat(aturan.buka!, aturan.tutup!)}'),
              if (kuota.isNotEmpty && aktif) _Baris(Icons.groups_outlined, kuota),
            ],
          ),
        ),
      ),
      const SizedBox(height: Jarak.s3),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(Jarak.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const UbinPeran(PeranProgram.peserta),
                  const SizedBox(width: Jarak.s3),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: Jarak.s2),
                      child: JudulPeran(peran: PeranProgram.peserta, keadaan: aktif ? keadaan : KeadaanPeran.ditutup),
                    ),
                  ),
                ],
              ),
              if (untuk.isNotEmpty) ...[const SizedBox(height: Jarak.s3), Text(untuk, style: tema.titleSmall)],
              if (aturan.info.trim().isNotEmpty) ...[const SizedBox(height: Jarak.s3), Konten(aturan.info, style: tema.bodyMedium?.copyWith(height: 1.5))],
              const SizedBox(height: Jarak.s3),
              Text(
                diTempat
                    ? 'Pendaftaran sudah lewat, tetapi kamu masih bisa daftar di tempat selama absen dibuka.'
                    : (aktif ? teksKeadaanPeran(p, PeranProgram.peserta, sekarang, baru: saya == null) : 'Pendaftaran sudah ditutup.'),
                style: tema.bodyMedium,
              ),
              if (bisaDaftar && alasan != null) ...[
                const SizedBox(height: Jarak.s3),
                _TolakJenjang(alasan: alasan, keProfil: () => context.push(Rute.profilKe(Rute.program(p.id)))),
              ] else if (bisaDaftar) ...[
                const SizedBox(height: Jarak.s4),
                FilledButton(
                  onPressed: draf ? null : () => context.push(Rute.formDaftar(p.id, PeranProgram.peserta, ke: keAbsen)),
                  child: Text(diTempat ? 'Daftar di tempat' : 'Daftar seminar'),
                ),
              ],
            ],
          ),
        ),
      ),
      // Yang ditolak hanya melihat kartu statusnya, juga bila ia sempat tercatat hadir (A-212).
      if (saya != null && saya.status != StatusPendaftar.ditolak && (saya.hadir != null || absenDibuka)) ...[
        const SizedBox(height: Jarak.s3),
        _KartuAbsenSeminar(program: p, saya: saya, absenDibuka: absenDibuka),
      ],
    ];
  }
}

/// Deskripsi program. Yang lebih panjang dari sekitar enam baris dipendekkan dengan tombol **Selengkapnya** (dan
/// **Sembunyikan** sesudah dibuka) supaya struktur dan kartu peran tidak tenggelam di bawahnya.
class _Deskripsi extends StatefulWidget {
  const _Deskripsi({required this.teks});

  final String teks;

  @override
  State<_Deskripsi> createState() => _DeskripsiState();
}

class _DeskripsiState extends State<_Deskripsi> {
  static const int _baris = 6;

  final _gulir = ScrollController();
  bool _terbuka = false;
  bool _terpotong = false;

  @override
  void initState() {
    super.initState();
    _periksaNanti();
  }

  @override
  void didUpdateWidget(_Deskripsi lama) {
    super.didUpdateWidget(lama);
    if (lama.teks != widget.teks) _periksaNanti();
  }

  @override
  void dispose() {
    _gulir.dispose();
    super.dispose();
  }

  /// Isi terpotong bila area gulir tersembunyi punya sisa; diperiksa sesudah tata letak (gambar yang dimuat belakangan juga).
  void _periksaNanti() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _terbuka || !_gulir.hasClients) return;
    final potong = _gulir.position.maxScrollExtent > 0.5;
    if (potong != _terpotong) setState(() => _terpotong = potong);
  });

  @override
  Widget build(BuildContext context) {
    final konten = Konten(widget.teks);
    final tombol = TextButton.icon(
      key: const ValueKey('deskripsi-lipat'),
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: Jarak.s2)),
      onPressed: () {
        setState(() => _terbuka = !_terbuka);
        if (!_terbuka) _periksaNanti();
      },
      icon: Icon(_terbuka ? Icons.expand_less : Icons.expand_more),
      label: Text(_terbuka ? 'Sembunyikan' : 'Selengkapnya'),
    );
    if (_terbuka) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [konten, tombol]);
    }
    final gaya = Theme.of(context).textTheme.bodyMedium;
    final tinggi = MediaQuery.textScalerOf(context).scale((gaya?.fontSize ?? 14) * (gaya?.height ?? 1.5)) * _baris;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            _periksaNanti();
            return false;
          },
          child: Stack(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: tinggi),
                // Tidak bisa digulir sendiri: roda tetikus dan sentuhan tetap menggulir halaman.
                child: SingleChildScrollView(controller: _gulir, physics: const NeverScrollableScrollPhysics(), child: konten),
              ),
              if (_terpotong)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: Jarak.s6,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0), Theme.of(context).scaffoldBackgroundColor],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_terpotong) tombol,
      ],
    );
  }
}

/// Kartu absen seminar untuk pendaftar: sudah tercatat hadir (jamnya), atau tombol **Absen** selama absen dibuka. Pendaftar
/// yang masih menunggu diberi tahu untuk meminta bantuan panitia.
class _KartuAbsenSeminar extends StatelessWidget {
  const _KartuAbsenSeminar({required this.program, required this.saya, required this.absenDibuka});

  final ProgramBimbel program;
  final PendaftarProgram saya;
  final bool absenDibuka;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final hadir = saya.hadir;
    final menunggu = saya.status == StatusPendaftar.menunggu;
    final String teks;
    if (hadir != null) {
      teks = 'Kamu tercatat hadir pada ${formatTanggalSingkat(hadir.waktu)}.';
    } else if (menunggu) {
      teks = 'Absen sedang dibuka, tetapi pendaftaranmu belum diterima. Minta bantuan panitia di lokasi.';
    } else {
      final sampai = program.absenSampai;
      teks = 'Absen sedang dibuka${sampai == null ? '' : ' sampai ${formatJam(sampai)}'}. Pindai QR di layar panitia, atau ketik kodenya di sini.';
    }
    return Card(
      key: const ValueKey('kartu-absen-seminar'),
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Icon(hadir != null ? Icons.how_to_reg : Icons.qr_code_2, color: hadir != null ? Nada.sukses.ikon : Warna.tinta700)),
                const SizedBox(width: Jarak.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(header: true, child: Text('Absen seminar', style: tema.titleSmall)),
                      const SizedBox(height: Jarak.s1),
                      Text(teks, style: tema.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
            if (hadir == null && !menunggu && absenDibuka) ...[
              const SizedBox(height: Jarak.s3),
              FilledButton.icon(onPressed: () => context.push(Rute.absen(programId: program.id)), icon: const Icon(Icons.how_to_reg_outlined), label: const Text('Absen')),
            ],
          ],
        ),
      ),
    );
  }
}

class _Struktur extends StatelessWidget {
  const _Struktur({required this.program});

  final ProgramBimbel program;

  @override
  Widget build(BuildContext context) {
    final p = program;
    final tema = Theme.of(context).textTheme;
    Widget sub(String teks) => Padding(
      padding: const EdgeInsets.only(top: Jarak.s4, bottom: Jarak.s2),
      child: Text(teks, style: tema.titleSmall),
    );
    // Label, bukan Chip: hanya keterangan, tidak bisa ditekan, dan tidak terbaca sebagai kotak centang.
    Widget chip(String teks) => Label(teks, nada: Nada.info);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ringkasanStruktur(p).isNotEmpty) Text(ringkasanStruktur(p), style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
        if (p.kelas.isNotEmpty) ...[
          sub('Kelas'),
          Wrap(spacing: Jarak.s2, runSpacing: Jarak.s2, children: [for (final k in p.kelas) chip('Kelas $k')]),
        ],
        if (p.mapel.isNotEmpty) ...[
          sub('Mapel'),
          Wrap(spacing: Jarak.s2, runSpacing: Jarak.s2, children: [for (final m in p.mapel) chip(m.nama)]),
        ],
        if (p.fase.isNotEmpty) ...[
          sub('Fase'),
          for (final f in p.fase)
            _Baris(
              Icons.date_range_outlined,
              f.awal != null && f.akhir != null
                  ? '${f.nama.isEmpty ? 'Fase ${f.no}' : f.nama}: ${formatTanggal(f.awal!)} sampai ${formatTanggal(f.akhir!)}'
                  : (f.nama.isEmpty ? 'Fase ${f.no}' : f.nama),
            ),
        ],
        if (p.kelas.isEmpty && p.mapel.isEmpty && p.fase.isEmpty) const Text('Struktur program belum diumumkan.'),
      ],
    );
  }
}

/// Kartu satu peran di halaman program: ubin ikon, nama dan label keadaan, info panitia, jendela pendaftaran, kuota,
/// panduan, dan tombol daftar atau ubah data. Kartu dengan tombol bisa diketuk di mana saja (tombolnya tetap satu-satunya
/// sasaran untuk pembaca layar dan keyboard).
class _KartuPeran extends StatelessWidget {
  const _KartuPeran({
    required this.program,
    required this.peran,
    required this.sekarang,
    required this.saya,
    required this.aktif,
    required this.jenjang,
    required this.padaDaftar,
    required this.keProfil,
  });

  final ProgramBimbel program;
  final PeranProgram peran;
  final DateTime sekarang;
  final PendaftarProgram? saya;
  final bool aktif;

  /// Status di profil akun ini.
  final String jenjang;

  /// Null pada pratinjau draf: tombolnya tampil mati, dan status di profil (milik admin) tidak diperiksa.
  final VoidCallback? padaDaftar;
  final VoidCallback keProfil;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final aturan = program.aturan(peran);
    final panduan = program.panduan(peran);
    final saya = this.saya;
    final milik = saya != null && saya.peran == peran;
    final keadaan = aktif ? keadaanPeran(program, peran, sekarang, baru: !milik) : KeadaanPeran.ditutup;
    final dibuka = aktif && keadaan == KeadaanPeran.dibuka;
    final alasan = dibuka && saya == null && padaDaftar != null ? alasanJenjang(program, peran, jenjang) : null;
    final daftar = dibuka && saya == null && alasan == null;
    final ubah = dibuka && milik && saya.status != StatusPendaftar.ditolak;
    final untuk = teksUntukJenjang(program, peran);
    final kuota = teksKuota(program, peran);
    final tepi = MediaQuery.sizeOf(context).width >= 600 ? Jarak.s5 : Jarak.s4;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: daftar || ubah ? padaDaftar : null,
        excludeFromSemantics: true,
        canRequestFocus: false,
        child: Padding(
          padding: EdgeInsets.all(tepi),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UbinPeran(peran),
                  const SizedBox(width: Jarak.s3),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: Jarak.s2),
                      child: JudulPeran(peran: peran, keadaan: keadaan),
                    ),
                  ),
                ],
              ),
              if (untuk.isNotEmpty && aktif) ...[const SizedBox(height: Jarak.s3), Text(untuk, style: tema.titleSmall)],
              if (aturan.info.trim().isNotEmpty) ...[const SizedBox(height: Jarak.s3), Konten(aturan.info, style: tema.bodyMedium?.copyWith(height: 1.5))],
              const SizedBox(height: Jarak.s3),
              if (aktif) Text(teksKeadaanPeran(program, peran, sekarang, baru: !milik), style: tema.bodyMedium) else const Text('Pendaftaran sudah ditutup.'),
              if (kuota.isNotEmpty && aktif) Text(kuota, style: tema.bodySmall),
              if (panduan.trim().isNotEmpty) ...[
                const SizedBox(height: Jarak.s2),
                const Divider(height: 1),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: Jarak.s2),
                  title: Text('Panduan ${peran.label.toLowerCase()}', style: tema.titleSmall),
                  children: [Align(alignment: Alignment.centerLeft, child: Konten(panduan, style: tema.bodyMedium?.copyWith(height: 1.5)))],
                ),
              ],
              if (alasan != null) ...[const SizedBox(height: Jarak.s3), _TolakJenjang(alasan: alasan, keProfil: keProfil)],
              if (daftar) ...[
                const SizedBox(height: Jarak.s2),
                Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: padaDaftar, child: Text('Daftar sebagai ${peran.label}'))),
              ],
              if (ubah) ...[
                const SizedBox(height: Jarak.s2),
                Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: padaDaftar, child: const Text('Ubah data'))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Alasan status di profil tidak bisa mendaftar, dengan tombol ke Profil.
class _TolakJenjang extends StatelessWidget {
  const _TolakJenjang({required this.alasan, required this.keProfil});

  final String alasan;
  final VoidCallback keProfil;

  @override
  Widget build(BuildContext context) => Spanduk(
    nada: Nada.peringatan,
    pesan: alasan,
    aksi: OutlinedButton.icon(onPressed: keProfil, icon: const Icon(Icons.person_outline), label: const Text('Buka profil')),
  );
}

class _Baris extends StatelessWidget {
  const _Baris(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: ExcludeSemantics(child: Icon(ikon, size: 18, color: Warna.tinta600)),
        ),
        const SizedBox(width: Jarak.s2),
        Expanded(child: Text(teks)),
      ],
    ),
  );
}
