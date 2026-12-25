import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_anggota.dart' show PendaftarProgram;
import '../../data/bimbel/model_program.dart';
import '../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider, programAdminProvider;
import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/batas_tulis.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../tema.dart';
import '../../util/admin/data_pengguna.dart';
import '../../util/admin/ekspor_pengguna.dart';
import '../../util/profil.dart' show instansi, labelJenjang;
import '../../widget/bilah_atas.dart';
import '../../widget/saringan.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';
import '../bimbel/admin/kabar/hasil_kabar.dart' show pengunduhByteProvider;
import 'pengguna/detail_pengguna.dart';
import 'pengguna/filter_pengguna.dart';
import 'pengguna/penyedia_pengguna.dart';

/// Daftar semua akun portal (rute /admin/pengguna, A-182): Foto Profil terbaru, pendaftaran di semua program, cari, filter
/// (peran akun, program atau jenisnya, peran di program, status pendaftaran, status pendidikan, jenis kelamin, foto) dalam
/// satu baris chip ([BarisFilterPengguna]); detail lengkap per akun; ekspor hasil filter ke Excel beserta folder foto
/// (ZIP); dan ubah peran.
class HalamanDaftarPengguna extends ConsumerStatefulWidget {
  const HalamanDaftarPengguna({super.key});

  @override
  ConsumerState<HalamanDaftarPengguna> createState() => _HalamanDaftarPenggunaState();
}

class _HalamanDaftarPenggunaState extends ConsumerState<HalamanDaftarPengguna> {
  late final TextEditingController _cari;
  bool _filterBuka = false;

  @override
  void initState() {
    super.initState();
    _cari = TextEditingController(text: ref.read(filterPenggunaProvider).cari);
  }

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
          ? '${p.nama} (${p.email}) akan bisa melihat dan mengunduh data pribadi dan foto semua akun, mengelola semua program, pendaftar, '
                'tryout, bank soal, dan kabar, serta mengubah peran akun lain. Jadikan admin hanya panitia yang memerlukannya.'
          : '${p.nama} tidak lagi bisa membuka panel admin.${p.uid == saya ? ' Ini akun kamu sendiri.' : ''}',
      ya: 'Ubah peran',
      bahaya: p.uid == saya,
    );
    if (!ya) return;
    try {
      await ref.read(repoProvider).aturPeran(p.uid, peran);
      if (mounted) tampilkanPesan(context, 'Peran ${p.nama} diubah.');
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGagal('Gagal mengubah peran', e), galat: true);
    }
  }

  void _atur(FilterPengguna filter) => ref.read(filterPenggunaProvider.notifier).atur(filter);

  @override
  Widget build(BuildContext context) {
    final semua = ref.watch(semuaPenggunaProvider);
    // Kata cari yang berganti dari luar kolomnya: "Tampilkan semua", atau akun lain masuk.
    ref.listen(filterPenggunaProvider.select((f) => f.cari), (_, cari) {
      if (cari != _cari.text) _cari.text = cari;
    });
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
    final pendaftaranAsync = ref.watch(semuaPendaftaranAdminProvider);
    final programAsync = ref.watch(programAdminProvider);
    final pendaftar = pendaftaranAsync.value ?? const <PendaftarProgram>[];
    final program = programAsync.value ?? const <ProgramBimbel>[];
    final gabung = gabungPengguna(daftar, pendaftar, program);

    final filter = ref.watch(filterPenggunaProvider);
    // Selama pendaftarannya belum ada, semua akun tampak belum mendaftar: filter pendaftaran belum bisa dinilai.
    final belumBisaDinilai = (filter.adaFilterPendaftaran || filter.belumMendaftar) && !(pendaftaranAsync.hasValue && programAsync.hasValue);
    final hasil = belumBisaDinilai ? const <BarisPengguna>[] : filter.terapkan(gabung);

    final kepala = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KolomCari(
          key: const ValueKey('cari-pengguna'),
          controller: _cari,
          label: 'Cari nama, kontak, sekolah, kota',
          padaUbah: () => _atur(filter.denganCari(_cari.text)),
        ),
        const SizedBox(height: Jarak.s3),
        BarisFilterPengguna(
          filter: filter,
          semua: gabung,
          program: program,
          pendaftaranSiap: !pendaftaranAsync.isLoading && !programAsync.isLoading,
          programSiap: programAsync.hasValue,
          padaUbah: _atur,
          buka: _filterBuka,
          padaBuka: (v) => setState(() => _filterBuka = v),
        ),
        if (pendaftaranAsync.isLoading || programAsync.isLoading) ...[
          const SizedBox(height: Jarak.s2),
          const Text('Memuat pendaftaran program...', key: ValueKey('memuat-pendaftaran-pengguna')),
        ] else if (pendaftaranAsync.hasError || programAsync.hasError) ...[
          const SizedBox(height: Jarak.s2),
          Spanduk(
            nada: Nada.bahaya,
            ikon: Icons.error_outline,
            pesan: 'Pendaftaran program gagal dimuat: ${GalatBimbel.dari((pendaftaranAsync.error ?? programAsync.error)!).pesan}',
            aksi: TextButton(
              onPressed: () {
                if (pendaftaranAsync.hasError) ref.invalidate(semuaPendaftaranAdminProvider);
                if (programAsync.hasError) ref.invalidate(programAdminProvider);
              },
              child: const Text('Coba lagi')),
          ),
        ] else if (pendaftar.length >= Kontrak.batasPendaftarSemuaMaks) ...[
          const SizedBox(height: Jarak.s2),
          const Spanduk(
            nada: Nada.peringatan,
            ikon: Icons.warning_amber_outlined,
            pesan: 'Pendaftaran yang dimuat mencapai batas ${Kontrak.batasPendaftarSemuaMaks}. Sebagian pendaftaran mungkin tidak tampil.',
          ),
        ],
        if (!belumBisaDinilai) ...[
          const SizedBox(height: Jarak.s2),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Jarak.s2,
            runSpacing: Jarak.s2,
            children: [
              RingkasanSaring(tampil: hasil.length, total: daftar.length, satuan: 'pengguna'),
              FilledButton.tonalIcon(
                key: const ValueKey('ekspor-pengguna'),
                // Tanpa daftar program atau pendaftaran, lembar Pendaftaran akan kosong tanpa penjelasan.
                onPressed: hasil.isEmpty || !pendaftaranAsync.hasValue || !programAsync.hasValue || pendaftaranAsync.isLoading ? null : () => _ekspor(hasil, filter),
                icon: const Icon(Icons.download_outlined),
                label: Text('Ekspor (${hasil.length})'),
              ),
            ],
          ),
          const SizedBox(height: Jarak.s3),
          if (hasil.isEmpty) KosongSaring(padaReset: () => _atur(const FilterPengguna()), pesan: 'Coba kata lain atau hapus filter.'),
        ],
      ],
    );
    // Bisa ratusan akun: dibangun malas, satu kartu per pengguna; foto dimuat hanya untuk kartu yang tampil.
    return ListView.builder(
      itemCount: hasil.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return Lebar(padding: EdgeInsets.fromLTRB(tepi, tepi, tepi, hasil.isEmpty ? Jarak.s6 : 0), child: kepala);
        final b = hasil[i - 1];
        return Lebar(
          key: ValueKey('pengguna-${b.uid}'),
          padding: EdgeInsets.fromLTRB(tepi, 0, tepi, i == hasil.length ? Jarak.s6 : Jarak.s2),
          child: _KartuPengguna(
            baris: b,
            pendaftaran: filter.pendaftaranTampil(b),
            padaUbahPeran: (v) => _ubahPeran(b.pengguna, v),
            padaBuka: () => tampilkanDetailPengguna(context, b),
          ),
        );
      },
    );
  }

  Future<void> _ekspor(List<BarisPengguna> hasil, FilterPengguna filter) async {
    final denganFoto = hasil.where((b) => b.pengguna.adaFoto).map((b) => b.uid).toList();
    final kemajuan = ValueNotifier<(int, int)>((0, denganFoto.length));
    var batal = false;
    var dialogTerbuka = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        constraints: batasDialog,
        scrollable: true,
        title: const Text('Menyiapkan ekspor'),
        content: ValueListenableBuilder<(int, int)>(
          valueListenable: kemajuan,
          builder: (context, k, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(k.$2 == 0 ? 'Menyusun berkas Excel.' : 'Mengambil foto ${k.$1}/${k.$2}'),
              const SizedBox(height: Jarak.s3),
              LinearProgressIndicator(value: k.$2 == 0 ? null : k.$1 / k.$2),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              batal = true;
              Navigator.of(context).pop();
            },
            child: const Text('Batal'),
          ),
        ],
      ),
    ).then((_) => dialogTerbuka = false);

    void tutup() {
      if (dialogTerbuka && mounted) Navigator.of(context, rootNavigator: true).pop();
    }

    try {
      final foto = await ambilFotoEkspor(
        ref.read(fungsiBimbelProvider),
        denganFoto,
        kemajuan: (a, b) => kemajuan.value = (a, b),
        batal: () => batal,
      );
      if (batal || !mounted) return;
      final fileFoto = <String, String>{};
      final isiFoto = <String, Uint8List>{};
      for (var i = 0; i < hasil.length; i++) {
        final f = foto[hasil[i].uid];
        if (f == null) continue;
        final jalur = namaBerkasFotoEkspor(i + 1, hasil[i].pengguna.nama, f.tipe);
        fileFoto[hasil[i].uid] = jalur;
        isiFoto[jalur] = f.bytes;
      }
      final xlsx = buatXlsx(lembarEksporPengguna(hasil, filter, fileFoto: fileFoto));
      final zip = zipEksporPengguna(xlsx, isiFoto);
      tutup();
      await ref.read(pengunduhByteProvider)(namaBerkasEksporPengguna(DateTime.now()), zip, mime: 'application/zip');
      if (mounted) tampilkanPesan(context, 'Ekspor ${hasil.length} pengguna dengan ${isiFoto.length} foto siap diunduh.');
    } on UnsupportedError {
      tutup();
      if (mounted) tampilkanPesan(context, 'Unduh berkas hanya tersedia di versi web.', galat: true);
    } catch (e) {
      tutup();
      if (mounted && !batal) tampilkanPesan(context, 'Ekspor gagal: ${GalatBimbel.dari(e).pesan}', galat: true);
    } finally {
      kemajuan.dispose();
    }
  }
}

/// Satu pengguna: Foto Profil atau inisial, nama, baris kontak (email, nomor HP, Instagram), baris profil (status, instansi,
/// kelas, kota dan negara), pendaftaran (paling banyak tiga, sisanya "+n"), dan pilihan peran. Ketuk untuk detail.
class _KartuPengguna extends StatelessWidget {
  const _KartuPengguna({required this.baris, required this.pendaftaran, required this.padaUbahPeran, required this.padaBuka});

  final BarisPengguna baris;
  final List<PendaftaranPengguna> pendaftaran;
  final ValueChanged<Peran> padaUbahPeran;
  final VoidCallback padaBuka;

  @override
  Widget build(BuildContext context) {
    final p = baris.pengguna;
    String gabung(List<String?> bagian) => [
      for (final b in bagian)
        if (b != null && b.trim().isNotEmpty) b.trim(),
    ].join(' · ');
    final kontak = gabung([p.email, p.noHp, if (p.instagram.isNotEmpty) '@${p.instagram}']);
    // Yang tinggal di luar negeri: `kota` adalah kota asalnya di Indonesia.
    final tempat = [p.luarNegeri ? p.kotaLuar : p.kota, p.negara].where((x) => x.trim().isNotEmpty).join(', ');
    final profil = gabung([labelJenjang[p.jenjang], instansi(p.isiProfil), if (p.kelas.isNotEmpty) 'Kelas ${p.kelas}', tempat]);
    final tampil = pendaftaran.take(3).toList();
    final sisa = pendaftaran.length - tampil.length;
    final pilihanPeran = DropdownButton<Peran>(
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
    );
    // Di ponsel pilihan peran naik ke baris nama, supaya email dan data profil memakai seluruh lebar kartu.
    final sempit = MediaQuery.sizeOf(context).width < 600;
    return Card(
      child: ListTile(
        onTap: padaBuka,
        isThreeLine: kontak.isNotEmpty && profil.isNotEmpty,
        leading: AvatarPengguna(pengguna: p),
        title: sempit
            ? Row(
                children: [
                  Expanded(child: Text(p.nama)),
                  const SizedBox(width: Jarak.s2),
                  pilihanPeran,
                ],
              )
            : Text(p.nama),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (kontak.isNotEmpty) Text(kontak),
            if (profil.isNotEmpty) Text(profil),
            if (tampil.isNotEmpty) ...[
              const SizedBox(height: Jarak.s1),
              Wrap(
                spacing: Jarak.s1,
                runSpacing: Jarak.s1,
                children: [
                  for (final d in tampil) d.status == StatusPendaftar.diterima ? Label(d.ringkas, nada: Nada.sukses) : Label(d.ringkas, warna: Warna.tintaTua),
                  if (sisa > 0) Label('+$sisa lagi', warna: Warna.teksRedup),
                ],
              ),
            ],
          ],
        ),
        trailing: sempit ? null : pilihanPeran,
      ),
    );
  }
}
