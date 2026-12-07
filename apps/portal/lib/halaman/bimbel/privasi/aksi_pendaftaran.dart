import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show JenisProgram, StatusPendaftar;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/draf_form.dart';
import '../../../widget/umum.dart' show tampilkanPesan;
import 'dialog_ketik.dart';

/// Kata yang harus diketik untuk menghapus satu pendaftaran.
const String kataHapusPendaftaran = 'HAPUS';

/// Pendaftaran ini bisa dihapus pemiliknya dari sini: pendaftaran bimbel (peran apa pun dan status apa pun, termasuk yang
/// ditolak dan yang tanpa keanggotaan) lewat `keluarProgram`, dan pendaftaran seminar selama masih menunggu lewat
/// `batalDaftarProgram`. Seminar yang sudah diputuskan panitia ditolak server, jadi tidak ditawarkan.
bool bisaDihapusSendiri(PendaftarProgram p) => p.jenis == JenisProgram.bimbel || p.status == StatusPendaftar.menunggu;

/// Tombol "Hapus pendaftaran ini" untuk satu pendaftaran di "Pendaftaran di program lain" (Data saya). Pendaftar yang
/// ditolak tidak punya keanggotaan, jadi tombol "Keluar dari program" tidak ada untuknya; tanpa tombol ini ia hanya bisa
/// menghapus datanya (foto wajah, alamat, tanggal lahir, berkas) dengan menghapus seluruh akun (kontrak 8.2, A-76).
class AksiHapusPendaftaran extends ConsumerStatefulWidget {
  const AksiHapusPendaftaran({super.key, required this.pendaftar, this.program, this.padaSelesai});

  final PendaftarProgram pendaftar;
  final ProgramBimbel? program;

  /// Dipanggil sesudah server menghapus, untuk menyegarkan data di layar.
  final VoidCallback? padaSelesai;

  @override
  ConsumerState<AksiHapusPendaftaran> createState() => _AksiHapusPendaftaranState();
}

class _AksiHapusPendaftaranState extends ConsumerState<AksiHapusPendaftaran> {
  bool _sibuk = false;

  Future<void> _hapus() async {
    final p = widget.pendaftar;
    final seminar = p.jenis == JenisProgram.seminar;
    final judul = widget.program?.judul.trim() ?? '';
    final nama = judul.isEmpty ? 'program ini' : judul;
    final ya = await konfirmasiKetikGulir(
      context,
      judul: 'Hapus pendaftaran ini?',
      isi: seminar
          ? 'Pendaftaranmu di $nama dibatalkan dan datanya dihapus. Kamu bisa mendaftar lagi selama pendaftaran masih dibuka.'
          : 'Pendaftaranmu di $nama dan semua datanya di program itu (foto, alamat, nomor HP, tanggal lahir, jawaban dan berkas '
                'yang kamu unggah, dan lainnya) dihapus permanen dan tidak bisa dikembalikan. Akunmu dan data di profilmu tetap ada.',
      ya: 'Hapus pendaftaran',
      kata: kataHapusPendaftaran,
    );
    if (!ya || !mounted) return;
    // Diambil sebelum menunggu: layar ini bisa hilang begitu data di server berubah.
    final fungsi = ref.read(fungsiBimbelProvider);
    final draf = ref.read(penyimpanDrafProvider);
    setState(() => _sibuk = true);
    try {
      final berhasil = seminar ? await fungsi.batalDaftarProgram(p.programId) : await fungsi.keluarProgram(p.programId);
      if (!berhasil) throw const GalatBimbel(kode: 'unknown', pesan: 'Belum berhasil menghapus pendaftaran. Coba lagi.');
      // Draf formulir program ini di browser (semua peran) ikut dihapus: isinya data pribadi yang baru dihapus dari server.
      hapusDrafFormProgram(draf, uid: p.uid, programId: p.programId);
      if (mounted) tampilkanPesan(context, seminar ? 'Pendaftaran dibatalkan.' : 'Pendaftaranmu dan datanya di program ini sudah dihapus.');
      widget.padaSelesai?.call();
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!bisaDihapusSendiri(widget.pendaftar)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Jarak.s3),
      child: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: _sibuk ? null : _hapus,
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Warna.salah),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Hapus pendaftaran ini'),
        ),
      ),
    );
  }
}
