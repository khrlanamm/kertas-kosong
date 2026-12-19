import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_anggota.dart' show PendaftarProgram;
import '../../data/bimbel/model_program.dart';
import '../../data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider, programAdminProvider;
import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../tema.dart';
import '../../util/admin/data_pengguna.dart';
import '../../util/admin/ekspor_pengguna.dart';
import '../../util/profil.dart' show instansi, labelJenisKelamin, labelJenjang;
import '../../widget/bilah_atas.dart';
import '../../widget/saringan.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';
import '../bimbel/admin/kabar/hasil_kabar.dart' show pengunduhByteProvider;
import 'pengguna/detail_pengguna.dart';
import 'pengguna/penyedia_pengguna.dart';

/// Saringan peran akun di daftar pengguna.
enum _SaringPeran {
  semua('Semua'),
  siswa('Siswa'),
  admin('Admin');

  const _SaringPeran(this.label);

  final String label;

  Peran? get peran => switch (this) {
    semua => null,
    siswa => Peran.siswa,
    admin => Peran.admin,
  };
}

/// Daftar semua akun portal (rute /admin/pengguna, A-182): Foto Profil terbaru, pendaftaran di semua program, cari, saring
/// menurut peran akun, program, peran program, status pendaftaran, status pendidikan, jenis kelamin, dan foto; detail
/// lengkap per akun; ekspor hasil saringan ke Excel beserta folder foto (ZIP); dan ubah peran.
class HalamanDaftarPengguna extends ConsumerStatefulWidget {
  const HalamanDaftarPengguna({super.key});

  @override
  ConsumerState<HalamanDaftarPengguna> createState() => _HalamanDaftarPenggunaState();
}

class _HalamanDaftarPenggunaState extends ConsumerState<HalamanDaftarPengguna> {
  final _cari = TextEditingController();
  _SaringPeran _peran = _SaringPeran.semua;
  SaringanPengguna _saring = const SaringanPengguna();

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
    _saring = const SaringanPengguna();
  });

  SaringanPengguna get _saringPenuh => _saring.salin(cari: _cari.text, peranAkun: () => _peran.peran);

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
    final pendaftaranAsync = ref.watch(semuaPendaftaranAdminProvider);
    final programAsync = ref.watch(programAdminProvider);
    final pendaftar = pendaftaranAsync.value ?? const <PendaftarProgram>[];
    final program = programAsync.value ?? const <ProgramBimbel>[];
    final gabung = gabungPengguna(daftar, pendaftar, program);

    final tanpaPeran = _saring.salin(cari: _cari.text);
    final cocokTanpaPeran = tanpaPeran.terapkan(gabung);
    final saring = _saringPenuh;
    final hasil = saring.terapkan(gabung);

    final kepala = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KolomCari(
          key: const ValueKey('cari-pengguna'),
          controller: _cari,
          label: 'Cari nama, email, WhatsApp, Instagram, status, sekolah, kampus, atau kota',
          padaUbah: () => setState(() {}),
        ),
        const SizedBox(height: Jarak.s3),
        ChipSaring<_SaringPeran>(
          awalanKunci: 'saring-pengguna',
          terpilih: _peran,
          padaPilih: (v) => setState(() => _peran = v),
          pilihan: [
            for (final r in _SaringPeran.values)
              PilihanSaring(r, r.label, jumlah: cocokTanpaPeran.where((b) => r.peran == null || b.pengguna.peran == r.peran).length, kunci: r.name),
          ],
        ),
        const SizedBox(height: Jarak.s3),
        _saringanLanjutan(program),
        if (pendaftaranAsync.isLoading || programAsync.isLoading) ...[
          const SizedBox(height: Jarak.s2),
          const Text('Memuat pendaftaran program...', key: ValueKey('memuat-pendaftaran-pengguna')),
        ] else if (pendaftaranAsync.hasError) ...[
          const SizedBox(height: Jarak.s2),
          Spanduk(
            nada: Nada.bahaya,
            ikon: Icons.error_outline,
            pesan: 'Pendaftaran program gagal dimuat: ${GalatBimbel.dari(pendaftaranAsync.error!).pesan}',
            aksi: TextButton(onPressed: () => ref.invalidate(semuaPendaftaranAdminProvider), child: const Text('Coba lagi')),
          ),
        ] else if (pendaftar.length >= Kontrak.batasPendaftarSemuaMaks) ...[
          const SizedBox(height: Jarak.s2),
          const Spanduk(
            nada: Nada.peringatan,
            ikon: Icons.warning_amber_outlined,
            pesan: 'Pendaftaran yang dimuat mencapai batas ${Kontrak.batasPendaftarSemuaMaks}. Sebagian pendaftaran mungkin tidak tampil.',
          ),
        ],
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
              onPressed: hasil.isEmpty || pendaftaranAsync.isLoading ? null : () => _ekspor(hasil, saring),
              icon: const Icon(Icons.download_outlined),
              label: Text('Ekspor (${hasil.length})'),
            ),
          ],
        ),
        const SizedBox(height: Jarak.s3),
        if (hasil.isEmpty) KosongSaring(padaReset: _reset),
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
            pendaftaran: saring.pendaftaranTampil(b),
            padaUbahPeran: (v) => _ubahPeran(b.pengguna, v),
            padaBuka: () => tampilkanDetailPengguna(context, b),
          ),
        );
      },
    );
  }

  Widget _saringanLanjutan(List<ProgramBimbel> program) {
    final s = _saring;
    final urutProgram = [...program]..sort((a, b) => a.judul.toLowerCase().compareTo(b.judul.toLowerCase()));
    Widget pilih<T>({required String kunci, required String label, required T? nilai, required List<(T, String)> opsi, required ValueChanged<T?> ubah}) => SizedBox(
      width: 220,
      child: DropdownButtonFormField<T?>(
        key: ValueKey('saring-$kunci'),
        initialValue: nilai,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, isDense: true),
        items: [
          DropdownMenuItem<T?>(value: null, child: const Text('Semua')),
          for (final (v, l) in opsi) DropdownMenuItem<T?>(value: v, child: Text(l, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() => ubah(v)),
      ),
    );
    final aktif = s.jumlahAktif;
    return ExpansionTile(
      key: const ValueKey('saringan-lanjutan-pengguna'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: Jarak.s2),
      title: Text(aktif == 0 ? 'Saringan lanjutan' : 'Saringan lanjutan ($aktif aktif)'),
      subtitle: const Text('Program, peran, status pendaftaran, pendidikan, jenis kelamin, foto'),
      children: [
        Wrap(
          spacing: Jarak.s3,
          runSpacing: Jarak.s3,
          children: [
            pilih<String>(
              kunci: 'program',
              label: 'Program',
              nilai: s.programId,
              opsi: [for (final p in urutProgram) (p.id, '${p.judul} (${p.jenis.label})')],
              ubah: (v) => _saring = _saring.salin(programId: () => v),
            ),
            pilih<JenisProgram>(
              kunci: 'jenis',
              label: 'Jenis program',
              nilai: s.jenis,
              opsi: [for (final j in JenisProgram.values) (j, j.label)],
              ubah: (v) => _saring = _saring.salin(jenis: () => v),
            ),
            pilih<PeranProgram>(
              kunci: 'peran-program',
              label: 'Peran di program',
              nilai: s.peran,
              opsi: [for (final r in PeranProgram.values) (r, r.label)],
              ubah: (v) => _saring = _saring.salin(peran: () => v),
            ),
            pilih<StatusPendaftar>(
              kunci: 'status-pendaftaran',
              label: 'Status pendaftaran',
              nilai: s.status,
              opsi: [for (final st in StatusPendaftar.values) (st, st.label)],
              ubah: (v) => _saring = _saring.salin(status: () => v),
            ),
            pilih<String>(
              kunci: 'jenjang',
              label: 'Status pendidikan',
              nilai: s.jenjang,
              opsi: [for (final j in Kontrak.daftarJenjang) (j, labelJenjang[j] ?? j)],
              ubah: (v) => _saring = _saring.salin(jenjang: () => v),
            ),
            pilih<String>(
              kunci: 'jenis-kelamin',
              label: 'Jenis kelamin',
              nilai: s.jenisKelamin,
              opsi: [for (final j in Kontrak.daftarJenisKelamin) (j, labelJenisKelamin[j] ?? j)],
              ubah: (v) => _saring = _saring.salin(jenisKelamin: () => v),
            ),
            pilih<bool>(
              kunci: 'foto',
              label: 'Foto Profil',
              nilai: s.adaFoto,
              opsi: const [(true, 'Sudah ada'), (false, 'Belum ada')],
              ubah: (v) => _saring = _saring.salin(adaFoto: () => v),
            ),
          ],
        ),
        if (aktif > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(onPressed: () => setState(() => _saring = SaringanPengguna(cari: _saring.cari)), child: const Text('Hapus saringan lanjutan')),
          ),
      ],
    );
  }

  Future<void> _ekspor(List<BarisPengguna> hasil, SaringanPengguna saring) async {
    final denganFoto = hasil.where((b) => b.pengguna.adaFoto).map((b) => b.uid).toList();
    final kemajuan = ValueNotifier<(int, int)>((0, denganFoto.length));
    var batal = false;
    var dialogTerbuka = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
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
      final xlsx = buatXlsx(lembarEksporPengguna(hasil, saring, fileFoto: fileFoto));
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
    final tempat = [p.kota, p.negara].where((x) => x.trim().isNotEmpty).join(', ');
    final profil = gabung([labelJenjang[p.jenjang], instansi(p.isiProfil), if (p.kelas.isNotEmpty) 'Kelas ${p.kelas}', tempat]);
    final tampil = pendaftaran.take(3).toList();
    final sisa = pendaftaran.length - tampil.length;
    return Card(
      child: ListTile(
        onTap: padaBuka,
        isThreeLine: kontak.isNotEmpty && profil.isNotEmpty,
        leading: AvatarPengguna(pengguna: p),
        title: Text(p.nama),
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
                  for (final d in tampil) Label(d.ringkas, warna: d.status == StatusPendaftar.diterima ? Warna.benar : Warna.tintaTua),
                  if (sisa > 0) Label('+$sisa lagi', warna: Warna.teksRedup),
                ],
              ),
            ],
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
