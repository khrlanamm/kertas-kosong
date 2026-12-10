import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../tema.dart';
import '../../util/profil.dart' show instansi, labelJenjang;
import '../../util/saring.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/saringan.dart';
import '../../widget/umum.dart';

/// Saringan peran di daftar pengguna.
enum _SaringPeran {
  semua('Semua'),
  siswa('Siswa'),
  admin('Admin');

  const _SaringPeran(this.label);

  final String label;

  bool cocok(Pengguna p) => switch (this) {
    semua => true,
    siswa => !p.admin,
    admin => p.admin,
  };
}

/// Daftar semua akun portal (rute /admin/pengguna): cari, saring menurut peran, dan ubah peran.
class HalamanDaftarPengguna extends ConsumerStatefulWidget {
  const HalamanDaftarPengguna({super.key});

  @override
  ConsumerState<HalamanDaftarPengguna> createState() => _HalamanDaftarPenggunaState();
}

class _HalamanDaftarPenggunaState extends ConsumerState<HalamanDaftarPengguna> {
  final _cari = TextEditingController();
  _SaringPeran _peran = _SaringPeran.semua;

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _ubahPeran(Pengguna p, Peran peran) async {
    if (p.peran == peran) return;
    final saya = ref.read(authProvider).value?.uid;
    final ya = await konfirmasi(
      context,
      judul: peran == Peran.admin ? 'Jadikan admin?' : 'Jadikan siswa?',
      isi: peran == Peran.admin
          ? '${p.nama} akan bisa mengelola tryout, soal, hasil, dan peran pengguna lain.'
          : '${p.nama} tidak lagi bisa membuka panel admin.${p.uid == saya ? ' Ini akun kamu sendiri.' : ''}',
      ya: 'Ubah peran',
      bahaya: p.uid == saya,
    );
    if (!ya) return;
    try {
      await ref.read(repoProvider).aturPeran(p.uid, peran);
      if (mounted) tampilkanPesan(context, 'Peran ${p.nama} diubah.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Gagal mengubah peran: ${GalatBimbel.dari(e).pesan}', galat: true);
    }
  }

  void _reset() => setState(() {
    _cari.clear();
    _peran = _SaringPeran.semua;
  });

  @override
  Widget build(BuildContext context) {
    final semua = ref.watch(semuaPenggunaProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pengguna'), actions: const [MenuAkun()]),
      body: semua.when(
        loading: () => const Memuat(pesan: 'Memuat pengguna'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(semuaPenggunaProvider)),
        data: _isi,
      ),
    );
  }

  Widget _isi(List<Pengguna> daftar) {
    final tepi = Jarak.tepi(context);
    if (daftar.isEmpty) {
      return ListView(
        children: const [
          Lebar(child: Kosong(ikon: Icons.people_outline, judul: 'Belum ada pengguna', pesan: 'Akun yang mendaftar di portal tampil di sini.')),
        ],
      );
    }
    final cocok = [
      for (final p in daftar)
        if (cocokCari([p.nama, p.email, labelJenjang[p.jenjang], instansi(p.isiProfil), p.kota, p.negara, p.instagram], _cari.text)) p,
    ];
    final hasil = cocok.where(_peran.cocok).toList();
    final kepala = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KolomCari(
          key: const ValueKey('cari-pengguna'),
          controller: _cari,
          label: 'Cari nama, email, Instagram, status, sekolah, kampus, atau kota',
          padaUbah: () => setState(() {}),
        ),
        const SizedBox(height: Jarak.s3),
        ChipSaring<_SaringPeran>(
          awalanKunci: 'saring-pengguna',
          terpilih: _peran,
          padaPilih: (v) => setState(() => _peran = v),
          pilihan: [for (final r in _SaringPeran.values) PilihanSaring(r, r.label, jumlah: cocok.where(r.cocok).length, kunci: r.name)],
        ),
        const SizedBox(height: Jarak.s2),
        RingkasanSaring(tampil: hasil.length, total: daftar.length, satuan: 'pengguna'),
        const SizedBox(height: Jarak.s3),
        if (hasil.isEmpty) KosongSaring(padaReset: _reset),
      ],
    );
    // Bisa ratusan akun: dibangun malas, satu kartu per pengguna.
    return ListView.builder(
      itemCount: hasil.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return Lebar(padding: EdgeInsets.fromLTRB(tepi, tepi, tepi, hasil.isEmpty ? Jarak.s6 : 0), child: kepala);
        final p = hasil[i - 1];
        return Lebar(
          key: ValueKey('pengguna-${p.uid}'),
          padding: EdgeInsets.fromLTRB(tepi, 0, tepi, i == hasil.length ? Jarak.s6 : Jarak.s2),
          child: _KartuPengguna(pengguna: p, padaUbahPeran: (v) => _ubahPeran(p, v)),
        );
      },
    );
  }
}

/// Satu pengguna: inisial, nama, baris kontak (email, nomor HP, Instagram), baris profil (status, instansi, kelas, kota dan
/// negara), dan pilihan peran.
class _KartuPengguna extends StatelessWidget {
  const _KartuPengguna({required this.pengguna, required this.padaUbahPeran});

  final Pengguna pengguna;
  final ValueChanged<Peran> padaUbahPeran;

  @override
  Widget build(BuildContext context) {
    final p = pengguna;
    String gabung(List<String?> bagian) => [
      for (final b in bagian)
        if (b != null && b.trim().isNotEmpty) b.trim(),
    ].join(' · ');
    final kontak = gabung([p.email, p.noHp, if (p.instagram.isNotEmpty) '@${p.instagram}']);
    final tempat = [p.kota, p.negara].where((x) => x.trim().isNotEmpty).join(', ');
    final profil = gabung([labelJenjang[p.jenjang], instansi(p.isiProfil), if (p.kelas.isNotEmpty) 'Kelas ${p.kelas}', tempat]);
    return Card(
      child: ListTile(
        isThreeLine: kontak.isNotEmpty && profil.isNotEmpty,
        leading: CircleAvatar(
          backgroundColor: p.admin ? Warna.tinta : Warna.tintaMuda,
          child: Text(p.nama.isEmpty ? '?' : p.nama[0].toUpperCase(), style: TextStyle(color: p.admin ? Colors.white : Warna.tintaTua)),
        ),
        title: Text(p.nama),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (kontak.isNotEmpty) Text(kontak),
            if (profil.isNotEmpty) Text(profil),
          ],
        ),
        trailing: DropdownButton<Peran>(
          style: Theme.of(context).textTheme.bodyLarge,
          value: p.peran,
          underline: const SizedBox.shrink(),
          items: const [
            DropdownMenuItem(value: Peran.siswa, child: Text('Siswa')),
            DropdownMenuItem(value: Peran.admin, child: Text('Admin')),
          ],
          onChanged: (v) {
            if (v != null) padaUbahPeran(v);
          },
        ),
      ),
    );
  }
}
