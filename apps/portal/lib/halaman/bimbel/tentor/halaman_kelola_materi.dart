import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart' show Fase, ProgramBimbel, StatusProgram;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart' show penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_materi.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/waktu.dart' show formatTanggalSingkat;
import '../../../widget/bimbel/bersama/komponen_umum.dart' show bukaDenganCadangan;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/konten.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../fasilitator/kendali_qr_absen.dart' show MemuatDiam;
import '../fasilitator/penyedia_fasilitator.dart' show slotDari;
import 'form_materi.dart';
import 'providers_tentor.dart';

/// `/pertemuan/<programId>/<id>/materi`: [HalamanKelolaMateri] untuk tentor slot pertemuan itu dan admin. Akun lain, juga yang
/// membuka alamatnya langsung, diarahkan ke halaman pertemuan.
class HalamanMateriPertemuan extends ConsumerWidget {
  const HalamanMateriPertemuan({super.key, required this.programId, required this.pertemuanId});

  final String programId;
  final String pertemuanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semua = ref.watch(pertemuanProgramProvider(programId));
    final program = ref.watch(programBimbelProvider(programId));

    final Widget badan;
    if (semua.hasError) {
      badan = PesanGalat(GalatBimbel.dari(semua.error!).pesan, ulangi: () => ref.invalidate(pertemuanProgramProvider(programId)));
    } else if (program.hasError) {
      badan = PesanGalat(GalatBimbel.dari(program.error!).pesan, ulangi: () => ref.invalidate(programBimbelProvider(programId)));
    } else if (!semua.hasValue || !program.hasValue) {
      badan = const MemuatDiam('Memuat pertemuan...');
    } else {
      final p = semua.requireValue.where((x) => x.id == pertemuanId).firstOrNull;
      final pr = program.value;
      if (p == null || pr == null) {
        badan = const _Pengganti(
          Kosong(ikon: Icons.event_busy_outlined, judul: 'Pertemuan tidak ditemukan', pesan: 'Periksa kembali alamat halaman atau kembali ke beranda.'),
        );
      } else {
        final akses = ref.watch(aksesMateriProvider((programId: programId, slotId: slotDari(p))));
        if (akses.hasError) {
          badan = PesanGalat(
            GalatBimbel.dari(akses.error!).pesan,
            ulangi: () {
              ref.invalidate(keanggotaanSayaProvider);
              ref.invalidate(programBimbelProvider(programId));
              ref.invalidate(slotProgramProvider(programId));
            },
          );
        } else if (!akses.hasValue) {
          badan = const MemuatDiam('Memeriksa akses...');
        } else if (!akses.requireValue) {
          badan = _Pengganti(
            Kosong(
              ikon: Icons.lock_outline,
              judul: 'Hanya tentor kelas ini',
              pesan: 'Materi pertemuan ini dikelola tentornya. Kamu bisa membacanya di halaman pertemuan.',
              aksi: FilledButton(onPressed: () => context.go(Rute.pertemuan(programId, pertemuanId)), child: const Text('Buka pertemuan')),
            ),
          );
        } else {
          return _kelola(ref, pr, p);
        }
      }
    }
    return Scaffold(appBar: AppBar(title: const Text('Kelola materi')), body: badan);
  }

  Widget _kelola(WidgetRef ref, ProgramBimbel program, Pertemuan p) {
    final admin = ref.watch(penggunaProvider).value?.admin ?? false;
    final slot = ref.watch(slotProgramProvider(programId)).value?.where((s) => s.id == slotDari(p)).firstOrNull;
    return HalamanKelolaMateri(
      programId: programId,
      pertemuanId: pertemuanId,
      judulPertemuan: 'Kelas ${p.kelas} · ${program.namaMapel(p.mapel)} · ${Fase.label(p.fase, program.faseNomor(p.fase)?.nama ?? '')}',
      uid: ref.watch(uidAktifProvider) ?? '',
      penulis: penulisDariSlot(slot),
      admin: admin,
      // Sama dengan firestore.rules: tentor hanya selama program berjalan, admin juga sesudahnya (mis. menghapus materi yang diminta turun).
      bacaSaja: admin ? program.status == StatusProgram.dihapus : program.sudahBerakhir(ref.watch(sekarangMenitProvider)),
    );
  }
}

/// Pengganti isi halaman; bisa digulir di layar pendek.
class _Pengganti extends StatelessWidget {
  const _Pengganti(this.isi);

  final Widget isi;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(padding: const EdgeInsets.all(Jarak.s5), child: isi);
}

/// Nama penulis materi dari daftar tim slot; tanpa nama (akun sudah dihapus atau bukan tim) memakai kata umum.
Map<String, String> penulisDariSlot(Slot? slot) => {
  if (slot != null)
    for (final o in [...slot.tentor, ...slot.fasilitator])
      if (o.uid.isNotEmpty) o.uid: o.nama,
};

/// Kelola materi satu pertemuan: daftar materi, tambah tautan, catatan, atau berkas, serta ubah dan hapus materi milik sendiri
/// ([admin]: semua materi). [bacaSaja] (program selesai) menyembunyikan semua aksi tulis; unduh dan buka tetap ada.
class HalamanKelolaMateri extends ConsumerStatefulWidget {
  const HalamanKelolaMateri({
    super.key,
    required this.programId,
    required this.pertemuanId,
    required this.judulPertemuan,
    required this.uid,
    this.penulis = const {},
    this.admin = false,
    this.bacaSaja = false,
  });

  final String programId;
  final String pertemuanId;
  final String judulPertemuan;
  final String uid;
  final Map<String, String> penulis;
  final bool admin;
  final bool bacaSaja;

  @override
  ConsumerState<HalamanKelolaMateri> createState() => _HalamanKelolaMateriState();
}

class _HalamanKelolaMateriState extends ConsumerState<HalamanKelolaMateri> {
  final Set<String> _sibuk = {};

  /// Yang sedang dihapus; ada juga di [_sibuk].
  final Set<String> _menghapus = {};

  KunciPertemuan get _kunci => (programId: widget.programId, pertemuanId: widget.pertemuanId);

  Future<void> _tambah(ModeMateri mode) async {
    final ok = await tampilkanFormMateri(context, programId: widget.programId, pertemuanId: widget.pertemuanId, uid: widget.uid, mode: mode);
    if (ok && mounted) tampilkanPesan(context, mode == ModeMateri.berkas ? 'Berkas diunggah.' : 'Materi ditambahkan.');
  }

  Future<void> _ubah(Materi m) async {
    final ok = await tampilkanFormMateri(
      context,
      programId: widget.programId,
      pertemuanId: widget.pertemuanId,
      uid: widget.uid,
      mode: ModeMateri.dari(m.jenis),
      ubah: m,
    );
    if (ok && mounted) tampilkanPesan(context, 'Perubahan disimpan.');
  }

  Future<void> _hapus(Materi m) async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus materi ini?',
      isi: m.jenis == JenisMateri.berkas
          ? '"${m.judul}" beserta berkasnya akan dihapus dan tidak bisa dikembalikan.'
          : '"${m.judul}" akan dihapus dan tidak bisa dikembalikan.',
      ya: 'Hapus',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    setState(() {
      _sibuk.add(m.id);
      _menghapus.add(m.id);
    });
    try {
      await ref.read(tulisMateriProvider).hapus(widget.programId, m);
      if (mounted) tampilkanPesan(context, 'Materi dihapus.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) {
        setState(() {
          _sibuk.remove(m.id);
          _menghapus.remove(m.id);
        });
      }
    }
  }

  Future<void> _unduh(Materi m) async {
    setState(() => _sibuk.add(m.id));
    try {
      final url = await ref.read(tulisMateriProvider).urlUnduh(m.path);
      final uri = Uri.tryParse(url);
      if (uri == null || uri.scheme != 'https') throw const GalatBimbel(kode: 'unknown', pesan: 'Alamat unduhan tidak valid.');
      if (!mounted) return;
      final buka = ref.read(pembukaTautanProvider);
      bukaDenganCadangan(context, () => buka(uri));
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Berkas belum bisa diunduh. ${GalatBimbel.dari(e).pesan}', galat: true);
    } finally {
      if (mounted) setState(() => _sibuk.remove(m.id));
    }
  }

  Future<void> _bukaTautan(Materi m) async {
    final uri = Uri.tryParse(m.url);
    if (uri == null || !tautanMateriValid(m.url)) {
      tampilkanPesan(context, 'Tautan ini tidak valid dan tidak dibuka.', galat: true);
      return;
    }
    try {
      await ref.read(pembukaTautanProvider)(uri);
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Tautan tidak bisa dibuka.', galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final materi = ref.watch(materiTentorProvider(_kunci));
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola materi')),
      body: materi.when(
        loading: () => const Memuat(pesan: 'Memuat materi'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(materiTentorProvider(_kunci))),
        data: (daftar) => _Isi(
          daftar: daftar,
          uid: widget.uid,
          penulis: widget.penulis,
          judul: widget.judulPertemuan,
          admin: widget.admin,
          bacaSaja: widget.bacaSaja,
          sibuk: _sibuk,
          menghapus: _menghapus,
          onTambah: _tambah,
          onUbah: _ubah,
          onHapus: _hapus,
          onUnduh: _unduh,
          onBuka: _bukaTautan,
        ),
      ),
    );
  }
}

class _Isi extends StatelessWidget {
  const _Isi({
    required this.judul,
    required this.daftar,
    required this.uid,
    required this.penulis,
    required this.admin,
    required this.bacaSaja,
    required this.sibuk,
    required this.menghapus,
    required this.onTambah,
    required this.onUbah,
    required this.onHapus,
    required this.onUnduh,
    required this.onBuka,
  });

  /// Nama pertemuan utuh: di bilah atas ponsel fasenya terpotong.
  final String judul;
  final List<Materi> daftar;
  final String uid;
  final Map<String, String> penulis;
  final bool admin;
  final bool bacaSaja;
  final Set<String> sibuk;
  final Set<String> menghapus;
  final void Function(ModeMateri) onTambah;
  final void Function(Materi) onUbah;
  final void Function(Materi) onHapus;
  final void Function(Materi) onUnduh;
  final void Function(Materi) onBuka;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final penuh = daftar.length >= Kontrak.batasMateriPerPertemuanMaks;
    return ListView(
      children: [
        Lebar(
          maks: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(judul, style: tema.titleMedium),
              const SizedBox(height: Jarak.s3),
              Semantics(header: true, child: Text('${daftar.length} dari ${Kontrak.batasMateriPerPertemuanMaks} materi', style: tema.titleMedium)),
              const SizedBox(height: Jarak.s1),
              Text(
                bacaSaja
                    ? 'Program sudah selesai, jadi materi hanya bisa dilihat.'
                    : 'Bagikan tautan, catatan, atau berkas untuk peserta pertemuan ini. '
                          '${admin ? 'Sebagai admin, kamu bisa mengubah dan menghapus semua materi.' : 'Untuk mengubah atau menghapus materi tentor lain, hubungi panitia.'}',
                style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
              ),
              if (!bacaSaja) ...[
                const SizedBox(height: Jarak.s4),
                Wrap(
                  spacing: Jarak.s2,
                  runSpacing: Jarak.s2,
                  children: [
                    for (final mode in ModeMateri.values)
                      FilledButton.tonalIcon(onPressed: penuh ? null : () => onTambah(mode), icon: Icon(mode.ikon), label: Text(mode.judul)),
                  ],
                ),
                if (penuh) ...[
                  const SizedBox(height: Jarak.s3),
                  Spanduk(
                    nada: Nada.peringatan,
                    pesan:
                        'Pertemuan ini sudah punya ${Kontrak.batasMateriPerPertemuanMaks} materi, batas maksimal. '
                        '${admin ? 'Hapus materi lama untuk menambah yang baru.' : 'Hapus materi lamamu untuk menambah yang baru, atau minta panitia menghapus materi tentor lain.'}',
                  ),
                ],
              ],
              const SizedBox(height: Jarak.s5),
              if (daftar.isEmpty)
                const Kosong(
                  ikon: Icons.folder_open_outlined,
                  judul: 'Belum ada materi',
                  pesan: 'Materi yang kamu tambahkan muncul di sini dan di halaman pertemuan peserta.',
                )
              else
                // Satu kartu berisi baris-baris materi yang dipisah garis tipis.
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, m) in daftar.indexed) ...[
                        if (i > 0) const Divider(height: 1),
                        _BarisMateri(
                          materi: m,
                          milikSaya: m.penulisUid == uid,
                          bolehUbah: (admin || m.penulisUid == uid) && !bacaSaja,
                          namaPenulis: m.penulisUid == null ? 'Akun penulis sudah dihapus' : (penulis[m.penulisUid] ?? (m.penulisUid == uid ? 'kamu' : 'tentor lain atau panitia')),
                          sibuk: sibuk.contains(m.id),
                          menghapus: menghapus.contains(m.id),
                          onUbah: () => onUbah(m),
                          onHapus: () => onHapus(m),
                          onUnduh: () => onUnduh(m),
                          onBuka: () => onBuka(m),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Satu baris materi di dalam kartu daftar: ubin ikon jenis, judul, keterangan penulis dan waktu, isi singkat, lalu aksi.
/// Bantalan tombol teks Ubah dan Hapus di baris materi: lebih rapat dari bawaan tema, tinggi sentuh tetap 48 dp.
const _bantalAksi = EdgeInsetsDirectional.fromSTEB(Jarak.s2, 0, Jarak.s3, 0);

class _BarisMateri extends StatelessWidget {
  const _BarisMateri({
    required this.materi,
    required this.milikSaya,
    required this.bolehUbah,
    required this.namaPenulis,
    required this.sibuk,
    required this.menghapus,
    required this.onUbah,
    required this.onHapus,
    required this.onUnduh,
    required this.onBuka,
  });

  final Materi materi;
  final bool milikSaya;
  final bool bolehUbah;
  final String namaPenulis;
  final bool sibuk;
  final bool menghapus;
  final VoidCallback onUbah;
  final VoidCallback onHapus;
  final VoidCallback onUnduh;
  final VoidCallback onBuka;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final m = materi;
    final ikon = switch (m.jenis) {
      JenisMateri.tautan => Icons.link,
      JenisMateri.berkas => Icons.insert_drive_file_outlined,
      JenisMateri.catatan => Icons.notes,
    };
    final judul = m.judul.isEmpty ? '(tanpa judul)' : m.judul;
    final menyiapkan = sibuk && !menghapus;
    final host = m.jenis == JenisMateri.tautan ? hostDari(m.url) : null;
    final waktu = m.diperbarui ?? m.dibuat;
    return Padding(
      padding: const EdgeInsets.all(Jarak.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UbinIkon(ikon),
              const SizedBox(width: Jarak.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(judul, style: tema.titleSmall),
                    const SizedBox(height: Jarak.s1),
                    Wrap(
                      spacing: Jarak.s2,
                      runSpacing: Jarak.s1,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Label(m.jenis.label, nada: Nada.info),
                        if (milikSaya) const Label('Buatanmu', nada: Nada.sukses),
                        Text('oleh $namaPenulis', style: tema.bodySmall),
                        if (waktu != null) Text(formatTanggalSingkat(waktu), style: tema.bodySmall),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Di layar lebar isi dan aksi sejajar dengan judul (di kanan ubin ikon); di ponsel memakai lebar penuh supaya
          // tombol muat sebaris.
          Padding(
            padding: EdgeInsetsDirectional.only(start: MediaQuery.sizeOf(context).width >= 600 ? 32 + Jarak.s3 : 0, top: Jarak.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                switch (m.jenis) {
                  JenisMateri.tautan => Text(host == null ? 'Tautan tidak valid.' : 'Tautan ke $host'),
                  JenisMateri.berkas => Text('${m.nama.isEmpty ? 'Berkas' : m.nama} (${formatUkuranBerkas(m.ukuran)})'),
                  JenisMateri.catatan => ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    dense: true,
                    title: Text('Lihat catatan', style: tema.titleSmall?.copyWith(color: Warna.tinta700)),
                    childrenPadding: const EdgeInsets.only(bottom: Jarak.s2),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [Konten(m.teks)],
                  ),
                },
                const SizedBox(height: Jarak.s2),
                // Jarak rapat dan tombol teks berbantalan kecil supaya tiga aksi muat sebaris di ponsel 390 dp.
                Wrap(
                  spacing: Jarak.s1,
                  runSpacing: Jarak.s1,
                  children: [
                    if (m.jenis == JenisMateri.tautan && host != null)
                      OutlinedButton.icon(onPressed: onBuka, icon: const Icon(Icons.open_in_new), label: Text('Buka tautan', semanticsLabel: 'Buka tautan $judul')),
                    if (m.jenis == JenisMateri.berkas && m.path.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: sibuk ? null : onUnduh,
                        icon: const Icon(Icons.download_outlined),
                        label: Text(menyiapkan ? 'Menyiapkan...' : 'Unduh', semanticsLabel: '${menyiapkan ? 'Menyiapkan' : 'Unduh'} $judul'),
                      ),
                    if (bolehUbah) ...[
                      TextButton.icon(
                        onPressed: sibuk ? null : onUbah,
                        style: TextButton.styleFrom(padding: _bantalAksi),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text('Ubah', semanticsLabel: 'Ubah $judul'),
                      ),
                      TextButton.icon(
                        onPressed: sibuk ? null : onHapus,
                        style: TextButton.styleFrom(foregroundColor: Warna.salah, padding: _bantalAksi),
                        icon: const Icon(Icons.delete_outline),
                        label: Text(menghapus ? 'Menghapus...' : 'Hapus', semanticsLabel: '${menghapus ? 'Menghapus' : 'Hapus'} $judul'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
