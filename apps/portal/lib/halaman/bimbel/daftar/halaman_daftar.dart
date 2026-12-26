import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/bimbel/providers_kabar.dart' show pendaftaranKabarSayaProvider;
import '../../../data/model.dart' show JenisProgram, Pendaftar, StatusPendaftar;
import '../../../data/providers.dart' show AkunIni, penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../rute_bimbel/tentukan_redirect.dart' show layak;
import '../../../tema.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show GalatSebaris;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/kartu_bagian.dart';
import '../../../widget/keluar_akun.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/tautan_instagram.dart';
import '../../../widget/umum.dart';
import 'bagian_seminar.dart';
import 'form/baris_peran.dart';
import 'form/kartu_status.dart';
import 'form/penyedia_daftar.dart';

/// Beranda akun yang belum menjadi anggota program, dan daftar program bagi yang lain (rute /daftar). Urutannya: penjelasan bila orangnya
/// dialihkan dari halaman khusus anggota ([ke]), spanduk absen seminar, program bimbel yang didaftar sendiri (hasil pendaftarannya),
/// kartu Seminar ([BagianSeminar]), program bimbel lain yang pendaftarannya terbuka, lalu program yang pernah diikuti. Tiap kartu
/// bimbel menunjukkan keadaan pendaftaran tiga peran; bila akun sudah mendaftar, kartu menampilkan statusnya.
class HalamanDaftar extends ConsumerWidget {
  const HalamanDaftar({super.key, this.ke});

  /// Halaman khusus anggota yang diminta orangnya sebelum dialihkan ke sini (`/daftar?ke=`), atau null.
  final String? ke;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = ref.watch(programTerbitBimbelProvider);
    // Jam menit: jendela pendaftaran tidak butuh detik, dan seluruh daftar tidak perlu dibangun ulang tiap detik.
    final sekarang = ref.watch(sekarangMenitProvider);
    final admin = ref.watch(penggunaProvider).value?.admin ?? false;
    final anggota = ref.watch(konteksSayaProvider.select((a) => a.value != null));
    final tanpaProgram = ref.watch(konteksSayaProvider.select((a) => a.hasValue && a.value == null));
    final seminar = ref.watch(seminarRumahProvider);
    final pendaftaran = ref.watch(pendaftaranKabarSayaProvider).akunIni;
    return Scaffold(
      // Bagi akun tanpa program halaman ini adalah berandanya sendiri; anggota dan admin mendapat jalan pulang bila tidak ada
      // halaman sebelumnya.
      appBar: AppBar(
        leading: anggota || admin ? tombolBerandaBilaPerlu(context) : null,
        title: Text(anggota || admin ? 'Daftar program' : 'Beranda'),
        actions: const [MenuAkun()],
      ),
      body: program.when(
        loading: () => const Memuat(pesan: 'Memuat program'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programTerbitBimbelProvider)),
        data: (semua) {
          final milik = {for (final d in pendaftaran.value ?? const <Pendaftar>[]) d.programId};
          final daftar = programBimbelTerbuka(semua, sekarang, sertakanUji: admin, milik: milik);
          final sendiri = [for (final p in daftar) if (milik.contains(p.id)) p];
          final lain = [for (final p in daftar) if (!milik.contains(p.id)) p];
          final pernah = programPernahDiikuti(semua, pendaftaran.value ?? const [], sekarang);
          final memuat = seminar.memuat || (!pendaftaran.hasValue && !pendaftaran.hasError);
          // Spanduk absen dan seminar yang sudah selesai bukan pendaftaran yang dibuka: keadaan kosong tetap tampil di bawahnya.
          final adaSeminar = seminar.daftar.any((s) => !s.program.sudahBerakhir(sekarang));
          Widget kartu(ProgramBimbel p) => Padding(
            padding: const EdgeInsets.only(bottom: Jarak.s4),
            child: _KartuProgram(program: p, sekarang: sekarang),
          );
          return ListView(
            children: [
              Lebar(
                maks: 760,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (tanpaProgram && !admin && layak(ke)) const _DialihkanKeSini(),
                    const BagianSeminar.spanduk(jarakBawah: Jarak.s4),
                    for (final p in sendiri) kartu(p),
                    const BagianSeminar(jarakBawah: Jarak.s4, spanduk: false),
                    if (lain.isNotEmpty) ...[
                      const KepalaHalaman(
                        judul: 'Pilih programmu',
                        keterangan: 'Pilih peran yang kamu minati. Satu akun hanya bisa terdaftar di satu program bimbel yang sedang berjalan.',
                      ),
                      for (final p in lain) kartu(p),
                    ] else if (memuat)
                      const Memuat(pesan: 'Memuat program')
                    else if (sendiri.isEmpty && !adaSeminar && !seminar.galat)
                      const Kosong(ikon: Icons.event_busy_outlined, judul: 'Belum ada pendaftaran yang dibuka.', aksi: TautanInstagram()),
                    if (pernah.isNotEmpty) _PernahDiikuti(daftar: pernah),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Penjelasan untuk orang yang membuka tautan halaman anggota (mis. pertemuan dari grup WhatsApp) dengan akun yang tidak terdaftar:
/// biasanya ia salah memilih akun, bukan belum mendaftar.
class _DialihkanKeSini extends ConsumerWidget {
  const _DialihkanKeSini();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(penggunaProvider).value?.email.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s4),
      child: Spanduk(
        ikon: Icons.lock_outline,
        judul: 'Halaman tadi hanya untuk peserta, tentor, dan fasilitator program',
        pesan: '${email.isEmpty ? '' : 'Kamu masuk sebagai $email. '}Bila kamu mendaftar dengan akun lain, ganti akun dulu.',
        aksi: OutlinedButton(onPressed: () => keluarAkun(context, ref, tetapKeTujuan: true), child: const Text('Ganti akun')),
      ),
    );
  }
}

/// Jalan ke program lama: keanggotaannya hilang begitu mendaftar di program berikutnya, tetapi peringkat akhir dan perpustakaannya
/// tetap terbuka dari halaman programnya (A-199).
class _PernahDiikuti extends StatelessWidget {
  const _PernahDiikuti({required this.daftar});

  final List<ProgramBimbel> daftar;

  @override
  Widget build(BuildContext context) => KartuBagian(
    judul: 'Program yang pernah kamu ikuti',
    ikon: Icons.history,
    keterangan: 'Peringkat akhir dan perpustakaannya masih bisa kamu buka.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, p) in daftar.indexed) ...[
          if (i > 0) const Divider(height: Jarak.s2),
          ListTile(
            key: ValueKey('pernah-${p.id}'),
            contentPadding: const EdgeInsets.symmetric(horizontal: Jarak.s2),
            title: Text(p.judul, style: Theme.of(context).textTheme.titleSmall),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Rute.program(p.id)),
          ),
        ],
      ],
    ),
  );
}

class _KartuProgram extends ConsumerWidget {
  const _KartuProgram({required this.program, required this.sekarang});

  final ProgramBimbel program;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sayaAsync = ref.watch(pendaftarSayaProvider(program.id)).akunIni;
    final saya = sayaAsync.value;
    final tema = Theme.of(context).textTheme;
    final struktur = ringkasanStruktur(program);
    final rentang = rentangFase(program.fase);
    final tepi = MediaQuery.sizeOf(context).width >= 600 ? Jarak.s6 : Jarak.s4;
    return Card(
      child: Padding(
        padding: EdgeInsets.fromLTRB(tepi, tepi, tepi, Jarak.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(program.judul, style: tema.titleLarge)),
            // Hasil pendaftaran sendiri tepat di bawah judul, supaya terlihat tanpa menggulir di ponsel.
            if (saya != null) ...[
              const SizedBox(height: Jarak.s3),
              _StatusSaya(program: program, saya: saya, sekarang: sekarang),
              const SizedBox(height: Jarak.s2),
            ],
            if (struktur.isNotEmpty || rentang.isNotEmpty) const SizedBox(height: Jarak.s2),
            if (struktur.isNotEmpty) _Keterangan(Icons.view_module_outlined, struktur),
            if (rentang.isNotEmpty) _Keterangan(Icons.event_outlined, 'Kelas berlangsung $rentang.'),
            if (program.fase.isNotEmpty) ...[
              const SizedBox(height: Jarak.s2),
              Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s2,
                children: [for (final f in program.fase) Label(f.nama.isEmpty ? 'Fase ${f.no}' : f.nama, nada: Nada.info)],
              ),
            ],
            const SizedBox(height: Jarak.s4),
            // Status pendaftaran yang gagal dimuat bukan "belum mendaftar": diberi tahu dengan "Coba lagi".
            if (sayaAsync.hasError) ...[
              GalatSebaris('Status pendaftaranmu belum bisa dimuat.', ulangi: () => ref.invalidate(pendaftarSayaProvider(program.id))),
              const SizedBox(height: Jarak.s2),
            ],
            if (saya == null)
              for (final (i, peran) in PeranProgram.values.indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : Jarak.s2),
                  child: BarisPeranDaftar(
                    program: program,
                    peran: peran,
                    sekarang: sekarang,
                    padaDaftar: () => context.push(Rute.formDaftar(program.id, peran)),
                    jenjang: ref.watch(penggunaProvider).value?.jenjang,
                    keProfil: () => context.push(Rute.profilKe(Rute.daftar)),
                  ),
                ),
            const SizedBox(height: Jarak.s1),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => context.push(Rute.program(program.id)), child: const Text('Lihat detail program')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu baris keterangan program dengan ikon kecil di depannya.
class _Keterangan extends StatelessWidget {
  const _Keterangan(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s1),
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

class _StatusSaya extends StatelessWidget {
  const _StatusSaya({required this.program, required this.saya, required this.sekarang});

  final ProgramBimbel program;
  final PendaftarProgram saya;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final bisaUbah = saya.status != StatusPendaftar.ditolak && keadaanPeran(program, saya.peran, sekarang, baru: false) == KeadaanPeran.dibuka;
    return KartuStatusDaftar(
      saya: saya,
      jenis: JenisProgram.bimbel,
      aksi: saya.status == StatusPendaftar.ditolak
          ? null
          : Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Buka beranda')),
                if (bisaUbah)
                  OutlinedButton(onPressed: () => context.push(Rute.formDaftar(program.id, saya.peran)), child: const Text('Ubah data')),
              ],
            ),
    );
  }
}
