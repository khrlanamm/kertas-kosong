import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_alumni.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_alumni.dart';
import '../../../tema.dart';
import '../../../util/bimbel/saring_alumni.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'avatar_alumni.dart';
import 'form_alumni.dart';

/// Saringan jenis orang di daftar admin.
enum _Jenis {
  semua('Semua'),
  konselor('Konselor'),
  alumni('Alumni');

  const _Jenis(this.label);

  final String label;

  bool cocok(Alumni a) => switch (this) {
    _Jenis.semua => true,
    _Jenis.konselor => a.konselor,
    _Jenis.alumni => !a.konselor,
  };
}

/// Kelola direktori Konsultasi Jurusan (`/admin/alumni`): cari dan saring, tambah, ubah, dan hapus alumni serta konselor
/// jurusan. Direktori ini global; anggota diterima program bimbel yang mencentang Konsultasi Jurusan melihatnya.
class HalamanAlumniAdmin extends ConsumerStatefulWidget {
  const HalamanAlumniAdmin({super.key});

  @override
  ConsumerState<HalamanAlumniAdmin> createState() => _HalamanAlumniAdminState();
}

class _HalamanAlumniAdminState extends ConsumerState<HalamanAlumniAdmin> {
  final _cari = TextEditingController();
  _Jenis _jenis = _Jenis.semua;

  /// Id orang yang sedang dihapus.
  final Set<String> _sibuk = {};

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _tambah(List<Alumni> semua) async {
    final hasil = await tampilkanFormAlumni(context, semua: semua);
    if (hasil != null && mounted) _kabarSimpan(hasil, 'Alumni ditambahkan.');
  }

  Future<void> _ubah(Alumni a, List<Alumni> semua) async {
    final hasil = await tampilkanFormAlumni(context, ubah: a, semua: semua);
    if (hasil != null && mounted) _kabarSimpan(hasil, 'Perubahan disimpan.');
  }

  void _kabarSimpan(HasilSimpanAlumni hasil, String berhasil) {
    final p = hasil.peringatan;
    tampilkanPesan(context, p ?? berhasil, galat: p != null);
  }

  Future<void> _hapus(Alumni a) async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus dari daftar?',
      isi:
          '${a.nama.isEmpty ? 'Orang ini' : a.nama} akan dihapus dari daftar Konsultasi Jurusan${a.berfoto ? ' beserta fotonya' : ''} dan tidak bisa dikembalikan.',
      ya: 'Hapus',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    setState(() => _sibuk.add(a.id));
    try {
      final peringatan = await hapusAlumni(ref.read(tulisAlumniProvider), a);
      if (mounted) tampilkanPesan(context, peringatan ?? 'Data dihapus.', galat: peringatan != null);
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk.remove(a.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final alumni = ref.watch(alumniProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Alumni'), actions: const [MenuAkun()]),
      body: alumni.when(
        loading: () => const Memuat(pesan: 'Memuat daftar alumni'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(alumniProvider)),
        data: _isi,
      ),
    );
  }

  Widget _isi(List<Alumni> semua) {
    final tema = Theme.of(context).textTheme;
    final penuh = semua.length >= Kontrak.batasLimitAlumni;
    final cocokCari = [
      for (final a in semua)
        if (cocokCariAlumni(a, _cari.text)) a,
    ];
    final hasil = [
      for (final a in cocokCari)
        if (_jenis.cocok(a)) a,
    ];
    final tombolTambah = FilledButton.icon(
      onPressed: penuh ? null : () => _tambah(semua),
      icon: const Icon(Icons.person_add_alt_1_outlined),
      label: const Text('Tambah alumni'),
    );
    final kepala = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KepalaHalaman(
          judul: 'Konsultasi Jurusan',
          keterangan: 'Daftar alumni dan konselor jurusan yang tampil di bimbel dan seminar yang membuka Konsultasi Jurusan.',
          ringkas: true,
          aksi: [tombolTambah],
        ),
        if (penuh) ...[
          Spanduk(
            key: const ValueKey('alumni-penuh'),
            nada: Nada.peringatan,
            ikon: Icons.warning_amber_rounded,
            pesan:
                'Daftar sudah mencapai ${Kontrak.batasLimitAlumni} orang; data di atas batas ini tidak dimuat. Hapus data yang tidak dipakai sebelum menambah orang baru.',
          ),
          const SizedBox(height: Jarak.s4),
        ],
        if (semua.isEmpty)
          Kosong(
            ikon: Icons.school_outlined,
            judul: 'Belum ada alumni',
            pesan: 'Tambahkan alumni atau konselor jurusan yang bersedia dihubungi lewat WhatsApp, email, Instagram, atau TikTok. Mereka tampil untuk peserta bimbel dan seminar yang membuka Konsultasi Jurusan.',
            aksi: tombolTambah,
          )
        else ...[
          TextField(
            controller: _cari,
            decoration: InputDecoration(
              labelText: 'Cari nama, kampus, jurusan, atau label',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _cari.text.isEmpty
                  ? null
                  : IconButton(tooltip: 'Hapus pencarian', icon: const Icon(Icons.clear), onPressed: () => setState(_cari.clear)),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Jarak.s3),
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s1,
            children: [
              for (final j in _Jenis.values)
                ChoiceChip(
                  label: Text('${j.label} (${cocokCari.where(j.cocok).length})'),
                  selected: _jenis == j,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (_) => setState(() => _jenis = j),
                ),
            ],
          ),
          const SizedBox(height: Jarak.s4),
          if (hasil.isEmpty)
            Kosong(
              ikon: Icons.search_off,
              judul: 'Tidak ada yang cocok',
              pesan: _cari.text.trim().isEmpty ? 'Belum ada orang di kelompok ini.' : 'Coba kata lain atau pilih Semua.',
              aksi: OutlinedButton(
                onPressed: () => setState(() {
                  _cari.clear();
                  _jenis = _Jenis.semua;
                }),
                child: const Text('Tampilkan semua'),
              ),
            ),
        ],
      ],
    );
    // Sampai 300 baris: dibangun malas, satu kartu per orang, di dalam lebar konten yang sama dengan kepala halaman.
    final tepi = Jarak.tepi(context);
    final adaBaris = semua.isNotEmpty && hasil.isNotEmpty;
    return ListView.builder(
      itemCount: adaBaris ? hasil.length + 2 : 1,
      itemBuilder: (context, i) {
        if (i == 0) return Lebar(padding: EdgeInsets.fromLTRB(tepi, tepi, tepi, adaBaris ? 0 : Jarak.s6), child: kepala);
        if (i == hasil.length + 1) {
          return Lebar(
            padding: EdgeInsets.fromLTRB(tepi, Jarak.s1, tepi, Jarak.s6),
            child: Text('Menampilkan ${hasil.length} dari ${semua.length} orang.', style: tema.bodySmall),
          );
        }
        final a = hasil[i - 1];
        return Lebar(
          key: ValueKey('alumni-${a.id}'),
          padding: EdgeInsets.fromLTRB(tepi, 0, tepi, Jarak.s2),
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: _BarisAlumni(alumni: a, sibuk: _sibuk.contains(a.id), onUbah: () => _ubah(a, semua), onHapus: () => _hapus(a)),
          ),
        );
      },
    );
  }
}

/// Bantalan tombol teks Ubah dan Hapus: lebih rapat dari bawaan tema, tinggi sentuh tetap 48 dp.
const _bantalAksi = EdgeInsetsDirectional.fromSTEB(Jarak.s2, 0, Jarak.s3, 0);

/// Satu baris orang: avatar, nama, penanda konselor, jurusan dan prodi, fakultas dan kampus, label, kontak, lalu aksi.
class _BarisAlumni extends StatelessWidget {
  const _BarisAlumni({required this.alumni, required this.sibuk, required this.onUbah, required this.onHapus});

  final Alumni alumni;
  final bool sibuk;
  final VoidCallback onUbah;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final a = alumni;
    final redup = tema.bodySmall?.copyWith(color: Warna.teksRedup);
    final studi = [a.jurusan, a.prodi].where((s) => s.trim().isNotEmpty).join(' · ');
    final tempat = [a.fakultas, a.kampus].where((s) => s.trim().isNotEmpty).join(', ');
    return Padding(
      padding: const EdgeInsets.all(Jarak.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AvatarAlumni(nama: a.nama, fotoUrl: a.berfoto ? a.fotoUrl : null),
              const SizedBox(width: Jarak.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.nama.isEmpty ? '(tanpa nama)' : a.nama, style: tema.titleSmall),
                    if (a.konselor) ...[const SizedBox(height: Jarak.s1), const Label('Konselor jurusan', nada: Nada.sorot, ikon: Icons.verified_outlined)],
                    if (studi.isNotEmpty) ...[const SizedBox(height: Jarak.s1), Text(studi, style: tema.bodyMedium)],
                    if (tempat.isNotEmpty) Text(tempat, style: redup),
                    if (a.label.trim().isNotEmpty) Text(a.label, style: redup?.copyWith(fontStyle: FontStyle.italic)),
                    Text(ringkasKontakAlumni(a), style: redup),
                  ],
                ),
              ),
            ],
          ),
          // Di layar lebar aksi sejajar dengan teks (di kanan avatar); di ponsel memakai lebar penuh.
          Padding(
            padding: EdgeInsetsDirectional.only(start: MediaQuery.sizeOf(context).width >= 600 ? 48 + Jarak.s3 : 0, top: Jarak.s2),
            child: Wrap(
              spacing: Jarak.s1,
              runSpacing: Jarak.s1,
              children: [
                TextButton.icon(
                  onPressed: sibuk ? null : onUbah,
                  style: TextButton.styleFrom(padding: _bantalAksi),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Ubah'),
                ),
                TextButton.icon(
                  onPressed: sibuk ? null : onHapus,
                  style: TextButton.styleFrom(foregroundColor: Warna.salah, padding: _bantalAksi),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(sibuk ? 'Menghapus' : 'Hapus'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ringkasan kontak satu baris untuk admin: "WhatsApp 0812... · Email a@b.c · IG @nama · TikTok @nama", atau "Belum ada
/// kontak".
String ringkasKontakAlumni(Alumni a) {
  final bagian = [
    if (a.noWa.isNotEmpty) 'WhatsApp ${a.noWa}',
    if (a.email.isNotEmpty) 'Email ${a.email}',
    if (a.instagram.isNotEmpty) 'IG @${a.instagram}',
    if (a.tiktok.isNotEmpty) 'TikTok @${a.tiktok}',
  ];
  return bagian.isEmpty ? 'Belum ada kontak' : bagian.join(' · ');
}
