import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/bimbel/providers_kabar.dart' show pendaftaranKabarSayaProvider;
import '../../../data/model.dart' show Pendaftar, StatusPendaftar;
import '../../../data/providers.dart' show AkunIni, penggunaProvider;
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show GalatSebaris;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/kartu_bagian.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../../kabar/tombol_pesan_penerimaan.dart';
import 'form/penyedia_daftar.dart';

/// Seminar di beranda (`/daftar` dan beranda anggota, A-171): spanduk absen yang sedang dibuka, lalu kartu **Seminar** berisi
/// seminar yang didaftar sendiri (juga yang sudah selesai, bagi yang hadir) dan yang pendaftarannya terbuka atau akan dibuka
/// ([seminarRumah]). Mengetuk baris membuka halaman program, tempat mendaftar, mengubah data, absen, dan mengambil sertifikat. Tidak
/// tampil sama sekali (tanpa jarak) bila tidak ada isinya.
///
/// Kedua beranda memecahnya: [BagianSeminar.spanduk] paling atas (absen seminar mendesak) dan `BagianSeminar(spanduk: false)`
/// di tempat kartu Seminar biasa. Beberapa seminar yang absennya dibuka bersamaan digabung dalam satu spanduk.
class BagianSeminar extends ConsumerWidget {
  const BagianSeminar({super.key, this.jarakAtas = 0, this.jarakBawah = 0, this.spanduk = true}) : kartu = true;

  /// Hanya spanduk absen seminar yang sedang dibuka.
  const BagianSeminar.spanduk({super.key, this.jarakAtas = 0, this.jarakBawah = 0}) : spanduk = true, kartu = false;

  final double jarakAtas;
  final double jarakBawah;

  /// Tampilkan spanduk absen yang sedang dibuka.
  final bool spanduk;

  /// Tampilkan kartu Seminar (dan galat statusnya).
  final bool kartu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semua = ref.watch(programTerbitBimbelProvider).value ?? const <ProgramBimbel>[];
    final sekarang = ref.watch(sekarangMenitProvider);
    final admin = ref.watch(penggunaProvider).value?.admin ?? false;
    final seminar = ref.watch(seminarRumahProvider);
    final milik = {for (final s in seminar.daftar) if (s.status != null) s.program.id};
    // Yang sudah tercatat hadir tidak diajak absen lagi.
    final hadir = {
      for (final d in ref.watch(pendaftaranKabarSayaProvider).akunIni.value ?? const <Pendaftar>[])
        if (d.sudahHadir) d.programId,
    };
    final absen = [
      for (final p in seminarAbsenDibuka(semua, sekarang, sertakanUji: admin, milik: milik))
        if (!hadir.contains(p.id)) p,
    ];
    final isi = <Widget>[
      if (spanduk && absen.length == 1) _SpandukAbsenSeminar(program: absen.single, admin: admin),
      if (spanduk && absen.length > 1) _SpandukAbsenGabungan(daftar: absen, admin: admin),
      if (kartu && seminar.galat)
        GalatSebaris('Status pendaftaran seminarmu belum bisa dimuat.', ulangi: () => ref.invalidate(pendaftaranKabarSayaProvider)),
      if (kartu && seminar.daftar.isNotEmpty)
        KartuBagian(
          judul: 'Seminar',
          ikon: Icons.groups_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, s) in seminar.daftar.indexed) ...[
                if (i > 0) const Divider(height: Jarak.s2),
                _BarisSeminar(key: ValueKey('seminar-${s.program.id}'), seminar: s, sekarang: sekarang),
              ],
            ],
          ),
        ),
    ];
    if (isi.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: jarakAtas, bottom: jarakBawah),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, w) in isi.indexed) ...[if (i > 0) const SizedBox(height: Jarak.s4), w],
        ],
      ),
    );
  }
}

/// Admin di seminar asli tidak bisa absen; tempatnya di layar QR.
bool _keLayarQr(ProgramBimbel p, {required bool admin}) => admin && !p.uji;

const String _suruhPindai = 'Pindai QR di layar panitia, atau ketik kodenya di halaman absen.';
const String _suruhTampilkan = 'Tampilkan QR dan kodenya kepada peserta lewat layar QR.';

/// Tombol di spanduk absen seminar: **Absen** ke halaman absennya. Admin di seminar asli tidak bisa absen, jadi baginya
/// **Buka layar QR**.
class _TombolAbsenSeminar extends StatelessWidget {
  const _TombolAbsenSeminar({required this.program, required this.admin});

  final ProgramBimbel program;
  final bool admin;

  @override
  Widget build(BuildContext context) {
    final keLayarQr = _keLayarQr(program, admin: admin);
    return FilledButton.icon(
      onPressed: () => context.push(keLayarQr ? Rute.adminProgramQr(program.id) : Rute.absen(programId: program.id)),
      icon: Icon(keLayarQr ? Icons.qr_code_2 : Icons.how_to_reg_outlined),
      label: Text(keLayarQr ? 'Buka layar QR' : 'Absen'),
    );
  }
}

/// Spanduk seminar yang absennya sedang dibuka, dengan tombolnya ([_TombolAbsenSeminar]).
class _SpandukAbsenSeminar extends StatelessWidget {
  const _SpandukAbsenSeminar({required this.program, required this.admin});

  final ProgramBimbel program;
  final bool admin;

  @override
  Widget build(BuildContext context) {
    final sampai = program.absenSampai;
    return Spanduk(
      key: ValueKey('spanduk-absen-${program.id}'),
      nada: Nada.sukses,
      ikon: Icons.qr_code_2,
      judul: 'Absen ${program.judul.isEmpty ? 'seminar' : program.judul} sedang dibuka',
      pesan: '${sampai == null ? '' : 'Sampai ${formatJam(sampai)}. '}${_keLayarQr(program, admin: admin) ? _suruhTampilkan : _suruhPindai}',
      aksi: _TombolAbsenSeminar(program: program, admin: admin),
    );
  }
}

/// Satu spanduk untuk beberapa seminar yang absennya dibuka bersamaan: satu baris per seminar dengan tombolnya sendiri,
/// supaya beranda tidak dipenuhi spanduk hijau bertumpuk.
class _SpandukAbsenGabungan extends StatelessWidget {
  const _SpandukAbsenGabungan({required this.daftar, required this.admin});

  final List<ProgramBimbel> daftar;
  final bool admin;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final layarQr = daftar.where((p) => _keLayarQr(p, admin: admin)).length;
    return Spanduk(
      key: const ValueKey('spanduk-absen-gabungan'),
      nada: Nada.sukses,
      ikon: Icons.qr_code_2,
      judul: 'Absen ${daftar.length} seminar sedang dibuka',
      // Campuran seminar asli dan uji bagi admin: tombol tiap barisnya sudah cukup.
      pesan: layarQr == 0 ? _suruhPindai : (layarQr == daftar.length ? _suruhTampilkan : null),
      isi: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, p) in daftar.indexed) ...[
            if (i > 0) Divider(height: Jarak.s4, color: Nada.sukses.garis),
            Wrap(
              key: ValueKey('spanduk-absen-${p.id}'),
              spacing: Jarak.s3,
              runSpacing: Jarak.s2,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.judul.isEmpty ? 'Seminar' : p.judul, style: tema.titleSmall?.copyWith(color: Nada.sukses.teks)),
                    if (p.absenSampai case final sampai?)
                      Text('Sampai ${formatJam(sampai)}', style: tema.bodySmall?.copyWith(color: Nada.sukses.teks)),
                  ],
                ),
                _TombolAbsenSeminar(program: p, admin: admin),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Satu seminar: judul, waktu dan tempat acara, lalu status pendaftaran sendiri atau keadaan pendaftarannya. Seminar yang sudah selesai
/// (hanya yang dihadiri) mengantar ke sertifikatnya.
class _BarisSeminar extends StatelessWidget {
  const _BarisSeminar({super.key, required this.seminar, required this.sekarang});

  final SeminarRumah seminar;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final p = seminar.program;
    final status = seminar.status;
    final selesai = p.sudahBerakhir(sekarang);
    final acara = [p.waktuAcara, p.tempat].where((e) => e.isNotEmpty).join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Jarak.s2),
      title: Text(p.judul.isEmpty ? 'Seminar' : p.judul, style: tema.titleSmall),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (acara.isNotEmpty) Text(acara),
          const SizedBox(height: Jarak.s1),
          if (selesai) ...[
            const Label('Selesai', nada: Nada.info),
            const SizedBox(height: Jarak.s1),
            Text(
              p.sertifikat?.terbuka == true ? 'Acaranya sudah selesai. Buka untuk mengambil sertifikatmu.' : 'Acaranya sudah selesai.',
              style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
            ),
          ] else if (status == null)
            Text(teksKeadaanPeran(p, PeranProgram.peserta, sekarang), style: tema.bodySmall?.copyWith(color: Warna.teksRedup))
          else
            Label(
              status.label,
              nada: switch (status) {
                StatusPendaftar.diterima => Nada.sukses,
                StatusPendaftar.menunggu => Nada.peringatan,
                StatusPendaftar.ditolak => Nada.bahaya,
              },
            ),
          if (status == StatusPendaftar.diterima && !selesai) TombolPesanPenerimaan(programId: p.id, jarakAtas: Jarak.s2),
          // Konsultasi Jurusan (A-179): pendaftar diterima seminar yang membukanya.
          if (status == StatusPendaftar.diterima && p.konsultasiTerbuka) ...[
            const SizedBox(height: Jarak.s2),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: ValueKey('konsultasi-${p.id}'),
                onPressed: () => context.go(Rute.konsultasi),
                icon: const Icon(Icons.school_outlined),
                label: const Text('Konsultasi Jurusan'),
              ),
            ),
          ],
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Rute.program(p.id)),
    );
  }
}
